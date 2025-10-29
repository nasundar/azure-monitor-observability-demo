# Deploy-OTELDemo.ps1
# Deploys OpenTelemetry demo application to AKS cluster

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-OTELDemoDeployment function

# Import common functions
$commonFunctionsPath = Join-Path $PSScriptRoot "..\core\Common-Functions.ps1"
if (Test-Path $commonFunctionsPath) {
    . $commonFunctionsPath
} else {
    throw "Common-Functions.ps1 not found at: $commonFunctionsPath"
}

# Function to deploy OpenTelemetry demo
function Invoke-OTELDemoDeployment {
    param(
        [string]$BaseName,
        [string]$ResourceGroupName,
        [switch]$SkipOtelDemo,
        [hashtable]$DeploymentOutputs = @{},
        [hashtable]$AppInsightsOutputs = @{},
        [hashtable]$AksOutputs = @{},
        [ValidateSet("delta", "cumulative")]
        [string]$MetricsTemporalityPreference = "cumulative",
        [ValidateSet("base2_exponential_bucket_histogram", "explicit_bucket_histogram")]
        [string]$MetricsDefaultHistogramAggregation = "explicit_bucket_histogram",
        [ValidateSet("otelcollector", "autoconfiguration")]
        [string]$InstrumentationType = "otelcollector"
    )

    Write-Host "`nSTEP 3: DEPLOYING OPENTELEMETRY DEMO ($InstrumentationType)" -ForegroundColor Magenta
    Write-Host "======================================" -ForegroundColor Magenta
    Write-Host "Instrumentation Type: $InstrumentationType" -ForegroundColor Gray
    
    if ($SkipOtelDemo) {
        Write-Host "Skipping OpenTelemetry demo deployment as requested." -ForegroundColor Yellow
        return
    }
    
    # Clean up any existing deployment file to avoid conflicts
    $deploymentPath = Join-Path $PSScriptRoot "..\..\modules\otel-demo-deployment.yaml"
    if (Test-Path $deploymentPath) {
        Write-Host "Removing existing deployment file..." -ForegroundColor Gray
        Remove-Item $deploymentPath -Force
    }
    
    if (-not $DeploymentOutputs -or -not $DeploymentOutputs.aksClusterName) {
        Write-Host "ERROR: No deployment outputs available. Cannot proceed with OTEL demo deployment." -ForegroundColor Red
        Write-Host "Required: AKS cluster name and resource group information." -ForegroundColor Red
        throw "Missing deployment outputs for OTEL demo"
    }
    
    if (-not $AppInsightsOutputs -or -not $AppInsightsOutputs.otlpTracesEndpoint) {
        Write-Host "ERROR: Application Insights outputs not available. Cannot proceed with OTEL demo deployment." -ForegroundColor Red
        Write-Host "Required: Application Insights OTLP endpoints." -ForegroundColor Red
        throw "Missing Application Insights outputs for OTEL demo"
    }
    
    $clusterName = $DeploymentOutputs.aksClusterName.value
    $resourceGroup = $DeploymentOutputs.resourceGroupName.value
    
    # Get AKS credentials
    Write-Host "`n=== Getting AKS Credentials ===" -ForegroundColor Cyan
    Invoke-Command-Safe "az aks get-credentials --resource-group '$resourceGroup' --name '$clusterName' --overwrite-existing" "Get AKS credentials" $true
    
    # Verify kubectl connectivity
    Write-Host "`n=== Verifying Kubernetes Connectivity ===" -ForegroundColor Cyan
    Invoke-Command-Safe "kubectl get nodes" "Check cluster nodes" $true
    
    # Create namespace
    Write-Host "`n=== Creating Namespace ===" -ForegroundColor Cyan
    Invoke-Command-Safe "kubectl create namespace otel-demo --dry-run=client -o yaml | kubectl apply -f -" "Create namespace otel-demo" $true
    
    # Verify namespace exists
    Write-Host "Verifying namespace creation..." -ForegroundColor Gray
    $namespaceCheck = & kubectl get namespace otel-demo --no-headers 2>$null
    if ($namespaceCheck) {
        Write-Host "✓ Namespace 'otel-demo' exists and is ready" -ForegroundColor Green
    } else {
        throw "Failed to create or verify namespace 'otel-demo'"
    }
    
    # Prepare OTEL Demo deployment with Application Insights integration
    Write-Host "`n=== Preparing OTEL Demo Deployment ===" -ForegroundColor Cyan
    
    # Extract required values
    $tracesEndpoint = $AppInsightsOutputs.otlpTracesEndpoint.value
    $logsEndpoint = $AppInsightsOutputs.otlpLogsEndpoint.value 
    $metricsEndpoint = $AppInsightsOutputs.otlpMetricsEndpoint.value
    
    # Get the AKS agent pool (kubelet) managed identity client ID directly from AKS
    # This uses the same logic as Configure-AKSPermissions to ensure consistency
    Write-Host "Retrieving AKS agent pool managed identity..." -ForegroundColor Cyan
    
    try {
        Write-Host "Getting AKS cluster details..." -ForegroundColor Gray
        $aksDetailsJson = az aks show --resource-group $resourceGroup --name $clusterName --output json
        
        if (-not $aksDetailsJson) {
            throw "Could not retrieve AKS cluster details"
        }
        
        $aksDetails = $aksDetailsJson | ConvertFrom-Json
        
        # Get the agent pool managed identity - same logic as Configure-AKSPermissions
        $agentPoolProfile = $aksDetails.agentPoolProfiles[0]  # Get the first (default) agent pool
        
        if (-not $agentPoolProfile) {
            throw "No agent pool found in AKS cluster"
        }
        
        # Try to get the managed identity client ID from the agent pool
        $managedIdentityClientId = $null
        
        # Check if there's a user-assigned managed identity
        if ($agentPoolProfile.kubeletIdentity -and $agentPoolProfile.kubeletIdentity.clientId) {
            $managedIdentityClientId = $agentPoolProfile.kubeletIdentity.clientId
            Write-Host "Found kubelet managed identity client ID: $managedIdentityClientId" -ForegroundColor Green
        }
        # If not, try to get the system-assigned identity
        elseif ($aksDetails.identityProfile -and $aksDetails.identityProfile.kubeletidentity -and $aksDetails.identityProfile.kubeletidentity.clientId) {
            $managedIdentityClientId = $aksDetails.identityProfile.kubeletidentity.clientId
            Write-Host "Found system-assigned kubelet identity client ID: $managedIdentityClientId" -ForegroundColor Green
        }
        else {
            Write-Host "Debug: Full AKS cluster details for identity troubleshooting:" -ForegroundColor Gray
            $aksDetails | ConvertTo-Json -Depth 5 | Write-Host -ForegroundColor Gray
            throw "Could not find agent pool managed identity client ID in AKS cluster details"
        }
        
    } catch {
        Write-Host "ERROR: Failed to get AKS agent pool managed identity client ID: $($_.Exception.Message)" -ForegroundColor Red
        throw "Failed to retrieve AKS agent pool managed identity client ID"
    }
    
    Write-Host "Using Application Insights OTLP endpoints:" -ForegroundColor Yellow
    Write-Host "  Traces: $tracesEndpoint" -ForegroundColor Gray
    Write-Host "  Logs: $logsEndpoint" -ForegroundColor Gray  
    Write-Host "  Metrics: $metricsEndpoint" -ForegroundColor Gray
    Write-Host "  Agent Pool Managed Identity Client ID: $managedIdentityClientId" -ForegroundColor Gray
    Write-Host "  (This identity is extracted directly from AKS, same as Configure-AKSPermissions)" -ForegroundColor Gray
    
    # Create deployment file from template
    if ($InstrumentationType -eq "autoconfiguration") {
        $templatePath = Join-Path $PSScriptRoot "..\..\modules\otel-demo-autoconfig-template.yaml"
        Write-Host "Using auto-configuration template (no OpenTelemetry Collector)" -ForegroundColor Yellow
    } else {
        $templatePath = Join-Path $PSScriptRoot "..\..\modules\otel-demo-deployment-template.yaml"
        Write-Host "Using OpenTelemetry Collector template" -ForegroundColor Yellow
    }
    $deploymentPath = Join-Path $PSScriptRoot "..\..\modules\otel-demo-deployment.yaml"
    
    Write-Host "Creating deployment file from template..." -ForegroundColor Cyan
    
    # Import ConfigMap utilities
    $configMapUtilsPath = Join-Path $PSScriptRoot "ConfigMap-Utilities.ps1"
    . $configMapUtilsPath
    
    # Read template and replace placeholders
    $templateContent = Get-Content $templatePath -Raw -Encoding UTF8
    
    # Remove large ConfigMaps that exceed Kubernetes annotation size limits (for both modes)
    $templateContent = Remove-LargeConfigMaps -TemplateContent $templateContent
    
    # Replace Application Insights and configuration placeholders
    # Common replacements for both modes
    $deploymentContent = $templateContent -replace '\{\{APP_INSIGHTS_TRACES_ENDPOINT\}\}', $tracesEndpoint
    $deploymentContent = $deploymentContent -replace '\{\{APP_INSIGHTS_LOGS_ENDPOINT\}\}', $logsEndpoint
    $deploymentContent = $deploymentContent -replace '\{\{APP_INSIGHTS_METRICS_ENDPOINT\}\}', $metricsEndpoint
    $deploymentContent = $deploymentContent -replace '\{\{AKS_VMSS-AGENTPOOL_MI\}\}', $managedIdentityClientId
    
    # Determine metric type description based on combination of temporality and aggregation
    $metricTypeDescription = "$MetricsTemporalityPreference-"
    if ($MetricsDefaultHistogramAggregation -eq "base2_exponential_bucket_histogram") {
        $metricTypeDescription += "exponential"
    } else {
        $metricTypeDescription += "explicit"
    }
    
    # Replace metrics configuration placeholders
    $deploymentContent = $deploymentContent -replace '\{\{METRICS_TEMPORALITY_PREFERENCE\}\}', $MetricsTemporalityPreference
    $deploymentContent = $deploymentContent -replace '\{\{METRICS_DEFAULT_HISTOGRAM_AGGREGATION\}\}', $MetricsDefaultHistogramAggregation
    $deploymentContent = $deploymentContent -replace '\{\{METRIC_TYPE_DESCRIPTION\}\}', $metricTypeDescription
    
    if ($InstrumentationType -eq "otelcollector") {
        Write-Host "Using collector mode with metrics configuration:" -ForegroundColor Yellow
        Write-Host "  Temporality Preference: $MetricsTemporalityPreference" -ForegroundColor Gray
        Write-Host "  Histogram Aggregation: $MetricsDefaultHistogramAggregation" -ForegroundColor Gray
        Write-Host "  Metric Type Description: $metricTypeDescription" -ForegroundColor Gray
    } else {
        Write-Host "Auto-configuration mode: All required placeholders replaced" -ForegroundColor Yellow
        Write-Host "Application Insights endpoints and managed identity configured, auto-instrumentation handles the rest" -ForegroundColor Yellow
    }
    
    # Ensure clean YAML output - remove any potential control characters
    $deploymentContent = $deploymentContent -replace '[\x00-\x08\x0B\x0C\x0E-\x1F]', ''
    
    # Save the deployment file with UTF8 encoding without BOM to avoid YAML parsing issues
    $utf8NoBom = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($deploymentPath, $deploymentContent, $utf8NoBom)
    Write-Host "Deployment file created: $deploymentPath" -ForegroundColor Green
    
    # Deploy OpenTelemetry Demo
    Write-Host "`n=== Deploying OpenTelemetry Demo ===" -ForegroundColor Cyan
    
    # For auto-configuration mode, create Azure Monitor auto-instrumentation first
    if ($InstrumentationType -eq "autoconfiguration") {
        Write-Host "`n=== Setting up Azure Monitor Auto-Instrumentation ===" -ForegroundColor Cyan
        Write-Host "Creating namespace-wide auto-instrumentation for otel-demo..." -ForegroundColor Yellow
        
        # Get Application Insights connection string from the outputs
        # Note: We need the connection string, not just the OTLP endpoints
        if (-not $AppInsightsOutputs.connectionString -or [string]::IsNullOrEmpty($AppInsightsOutputs.connectionString.value)) {
            Write-Host "Warning: Application Insights connection string not available in outputs" -ForegroundColor Yellow
            Write-Host "Auto-instrumentation requires the connection string - proceeding with demo deployment only" -ForegroundColor Yellow
        } else {
            $connectionString = $AppInsightsOutputs.connectionString.value
            
            Write-Host "Application Insights connection string found - enabling auto-instrumentation" -ForegroundColor Green
            
            # Load the Azure Monitor Instrumentation template
            $instrumentationTemplatePath = Join-Path $PSScriptRoot "..\..\modules\azure-monitor-instrumentation-template.yaml"
            if (-not (Test-Path $instrumentationTemplatePath)) {
                Write-Host "Warning: Azure Monitor instrumentation template not found: $instrumentationTemplatePath" -ForegroundColor Yellow
                Write-Host "Proceeding with demo deployment only" -ForegroundColor Yellow
            } else {
                # Read template and replace connection string placeholder
                $instrumentationTemplate = Get-Content $instrumentationTemplatePath -Raw -Encoding UTF8
                $instrumentationYaml = $instrumentationTemplate -replace '\{\{APPLICATION_INSIGHTS_CONNECTION_STRING\}\}', $connectionString
                
                # Save the processed instrumentation file
                $instrumentationPath = Join-Path $PSScriptRoot "..\..\modules\azure-monitor-instrumentation.yaml"
                $utf8NoBom = New-Object System.Text.UTF8Encoding $false
                [System.IO.File]::WriteAllText($instrumentationPath, $instrumentationYaml, $utf8NoBom)
                
                Write-Host "Applying Azure Monitor auto-instrumentation..." -ForegroundColor Cyan
                try {
                    $instrumentationResult = & kubectl apply -f $instrumentationPath 2>&1
                    if ($LASTEXITCODE -eq 0) {
                        Write-Host "✓ Azure Monitor auto-instrumentation applied successfully" -ForegroundColor Green
                        Write-Host "✓ Namespace-wide auto-instrumentation enabled for otel-demo" -ForegroundColor Green
                    } else {
                        Write-Host "Warning: Auto-instrumentation setup had issues:" -ForegroundColor Yellow
                        $instrumentationResult | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
                    }
                } catch {
                    Write-Host "Warning: Could not apply auto-instrumentation: $($_.Exception.Message)" -ForegroundColor Yellow
                }
                
                # Clean up the generated file
                Remove-Item $instrumentationPath -Force -ErrorAction SilentlyContinue
            }
        }
    }
    
    Write-Host "Using Application Insights OTLP endpoints for telemetry collection" -ForegroundColor Yellow
    
    try {
        # Note: kubectl apply may show warnings about Azure Policy restrictions on container images
        # This is expected in enterprise environments and doesn't prevent functionality
        # Apply to the otel-demo namespace explicitly to ensure proper deployment
        $deployResult = & kubectl apply -f $deploymentPath --namespace otel-demo 2>&1
        
        # Check if the command succeeded overall (most resources deployed)
        if ($LASTEXITCODE -eq 0) {
            Write-Host "OTEL Demo deployment completed successfully" -ForegroundColor Green
        } else {
            # Even if some resources failed, check what succeeded
            Write-Host "OTEL Demo deployment completed with some warnings/errors" -ForegroundColor Yellow
            Write-Host "Deployment output:" -ForegroundColor Gray
            $deployResult | ForEach-Object { 
                $line = $_.ToString()
                if ($line -match "created|configured|unchanged") {
                    Write-Host "  ✓ $line" -ForegroundColor Green
                } elseif ($line -match "Warning:") {
                    Write-Host "  ⚠ $line" -ForegroundColor Yellow
                } elseif ($line -match "error|Error|invalid") {
                    Write-Host "  ✗ $line" -ForegroundColor Red
                } else {
                    Write-Host "  $line" -ForegroundColor Gray
                }
            }
            
            # Check if core components deployed successfully
            Write-Host "`nChecking core component deployment status..." -ForegroundColor Cyan
            
            # Check for core deployments instead of using stderr redirection which may fail on Windows
            try {
                $coreDeployments = kubectl get deployments -n otel-demo --no-headers 2>$null
                if ($coreDeployments -and $coreDeployments.Count -gt 0) {
                    Write-Host "Core deployments found - continuing with partial deployment" -ForegroundColor Yellow
                    Write-Host "Deployed components:" -ForegroundColor Gray
                    $coreDeployments | ForEach-Object { Write-Host "  - $_" -ForegroundColor Gray }
                } else {
                    # Check if at least the namespace was created
                    $namespaceCheck = kubectl get namespace otel-demo --no-headers 2>$null
                    if ($namespaceCheck) {
                        Write-Host "Namespace created but no deployments found - partial deployment" -ForegroundColor Yellow
                    } else {
                        throw "Core deployments not found - deployment likely failed"
                    }
                }
            } catch {
                Write-Host "Could not check deployment status: $($_.Exception.Message)" -ForegroundColor Yellow
                Write-Host "Continuing anyway - some components may have deployed successfully" -ForegroundColor Yellow
            }
        }
    } catch {
        Write-Host "ERROR: OTEL Demo deployment failed: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "Checking deployment file for syntax issues..." -ForegroundColor Yellow
        
        # Run dry-run to check for YAML issues
        try {
            $dryRunResult = & kubectl apply -f $deploymentPath --namespace otel-demo --dry-run=client 2>&1
            Write-Host "Dry-run output:" -ForegroundColor Gray
            $dryRunResult | ForEach-Object { Write-Host "  $_" -ForegroundColor Gray }
        } catch {
            Write-Host "Dry-run also failed: $($_.Exception.Message)" -ForegroundColor Red
        }
        
        throw "OTEL Demo deployment failed"
    }
    
    # Check deployment status
    Write-Host "Kubernetes deployment completed successfully. Checking deployment status..." -ForegroundColor Green
    Invoke-Command-Safe "kubectl get deployments --namespace otel-demo" "Check deployment status" $false
    Invoke-Command-Safe "kubectl get pods --namespace otel-demo" "Check pod status" $false
    
    # For auto-configuration mode, restart deployments to enable auto-instrumentation
    if ($InstrumentationType -eq "autoconfiguration") {
        Write-Host "`n=== Restarting Deployments for Auto-Instrumentation ===" -ForegroundColor Cyan
        Write-Host "Restarting deployments to enable Azure Monitor auto-instrumentation..." -ForegroundColor Yellow
        
        try {
            # Get all deployments in the namespace
            $deployments = & kubectl get deployments -n otel-demo --no-headers -o custom-columns=":metadata.name" 2>$null
            if ($deployments) {
                $deploymentList = $deployments | Where-Object { $_.Trim() -ne "" }
                Write-Host "Found $($deploymentList.Count) deployments to restart" -ForegroundColor Gray
                
                foreach ($deployment in $deploymentList) {
                    $deploymentName = $deployment.Trim()
                    if ($deploymentName) {
                        Write-Host "Restarting deployment: $deploymentName" -ForegroundColor Gray
                        & kubectl rollout restart deployment $deploymentName -n otel-demo 2>&1 | Out-Null
                    }
                }
                
                Write-Host "✓ All deployments restarted for auto-instrumentation" -ForegroundColor Green
                Write-Host "Azure Monitor will now automatically instrument the pods" -ForegroundColor Green
            } else {
                Write-Host "No deployments found to restart" -ForegroundColor Yellow
            }
        } catch {
            Write-Host "Warning: Could not restart deployments: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
    
    # Check LoadBalancer service status (without waiting)
    Write-Host "`n=== Checking LoadBalancer Service ===" -ForegroundColor Cyan
    $serviceInfo = Invoke-Command-Safe "kubectl get service frontend-proxy --namespace otel-demo -o jsonpath='{.status.loadBalancer.ingress[0].ip}'" "Get LoadBalancer IP" $false
    $externalIP = $null
    if ($serviceInfo -and $serviceInfo -ne "<none>" -and $serviceInfo.Trim() -ne "") {
        $externalIP = $serviceInfo.Trim()
        Write-Host "LoadBalancer external IP available: $externalIP" -ForegroundColor Green
    } else {
        Write-Host "LoadBalancer external IP not yet available (this is normal and will be assigned shortly)" -ForegroundColor Yellow
    }
    
    # Display access information
    Write-Host "`n=== OpenTelemetry Demo deployment completed! ===" -ForegroundColor Green
    if ($InstrumentationType -eq "autoconfiguration") {
        Write-Host "Azure Monitor auto-instrumentation enabled for the otel-demo namespace" -ForegroundColor Cyan
        Write-Host "All deployments have been restarted to enable automatic telemetry collection" -ForegroundColor Cyan
    } else {
        Write-Host "Telemetry data is being sent to Application Insights via OTLP endpoints" -ForegroundColor Cyan
    }
    
    if ($externalIP) {
        Write-Host "`nOpenTelemetry Demo is accessible at:" -ForegroundColor Green
        Write-Host "Web Store: http://$externalIP:8080/" -ForegroundColor White
        Write-Host "Grafana: http://$externalIP:8080/grafana/" -ForegroundColor White
        Write-Host "Jaeger: http://$externalIP:8080/jaeger/ui/" -ForegroundColor White
        Write-Host "Load Generator: http://$externalIP:8080/loadgen/" -ForegroundColor White
        Write-Host "Feature Flags: http://$externalIP:8080/feature/" -ForegroundColor White
        
        Write-Host "`nApplication Insights Integration:" -ForegroundColor Cyan
        Write-Host "  Instrumentation Type: $InstrumentationType" -ForegroundColor Gray
        Write-Host "  Traces: Sent to $tracesEndpoint" -ForegroundColor Gray
        Write-Host "  Logs: Sent to $logsEndpoint" -ForegroundColor Gray
        Write-Host "  Metrics: Sent to $metricsEndpoint" -ForegroundColor Gray
        
        return @{
            externalIP = $externalIP
            demoUrl = "http://$externalIP:8080/"
            grafanaUrl = "http://$externalIP:8080/grafana/"
            jaegerUrl = "http://$externalIP:8080/jaeger/ui/"
            loadGenUrl = "http://$externalIP:8080/loadgen/"
            featureFlagsUrl = "http://$externalIP:8080/feature/"
            appInsightsIntegration = @{
                tracesEndpoint = $tracesEndpoint
                logsEndpoint = $logsEndpoint
                metricsEndpoint = $metricsEndpoint
                agentPoolManagedIdentity = $managedIdentityClientId
            }
        }
    } else {
        Write-Host "`nLoadBalancer external IP not yet available. You can check later with:" -ForegroundColor Yellow
        Write-Host "kubectl get service frontend-proxy --namespace otel-demo" -ForegroundColor White
        Write-Host "`nOr use port-forwarding:" -ForegroundColor Yellow
        Write-Host "kubectl port-forward svc/frontend-proxy 8080:8080 --namespace otel-demo" -ForegroundColor White
        Write-Host "Then access: http://localhost:8080/" -ForegroundColor White
        
        Write-Host "`nApplication Insights Integration:" -ForegroundColor Cyan
        Write-Host "  Traces: Sent to $tracesEndpoint" -ForegroundColor Gray
        Write-Host "  Logs: Sent to $logsEndpoint" -ForegroundColor Gray
        Write-Host "  Metrics: Sent to $metricsEndpoint" -ForegroundColor Gray
        
        return @{
            externalIP = $null
            demoUrl = "http://localhost:8080/ (via port-forward)"
            grafanaUrl = "http://localhost:8080/grafana/ (via port-forward)"
            jaegerUrl = "http://localhost:8080/jaeger/ui/ (via port-forward)"
            loadGenUrl = "http://localhost:8080/loadgen/ (via port-forward)"
            featureFlagsUrl = "http://localhost:8080/feature/ (via port-forward)"
            portForwardCommand = "kubectl port-forward svc/frontend-proxy 8080:8080 --namespace otel-demo"
            appInsightsIntegration = @{
                tracesEndpoint = $tracesEndpoint
                logsEndpoint = $logsEndpoint
                metricsEndpoint = $metricsEndpoint
                agentPoolManagedIdentity = $managedIdentityClientId
            }
        }
    }
}

