# Deploy-AKS.ps1
# Simplified AKS deployment using az aks create with Azure Monitor integration

# Import common functions
$commonFunctionsPath = Join-Path $PSScriptRoot "..\core\Common-Functions.ps1"
if (Test-Path $commonFunctionsPath) {
    . $commonFunctionsPath
} else {
    throw "Common-Functions.ps1 not found at: $commonFunctionsPath"
}

# Function to deploy AKS cluster
function Invoke-AKSDeployment {
    param(
        [string]$BaseName,
        [string]$Region,
        [string]$ResourceGroupName,
        [switch]$SkipIfExists,
        [hashtable]$LogAnalyticsOutputs = @{},
        [hashtable]$AzureMonitorWorkspaceOutputs = @{},
        [hashtable]$AppInsightsOutputs = @{}
    )
    
    $clusterName = "${BaseName}-aks"
    
    # Check if AKS exists and skip if requested
    if ($SkipIfExists -and (Test-AksExists -ClusterName $clusterName -ResourceGroupName $ResourceGroupName)) {
        Write-Host "AKS cluster '$clusterName' already exists and SkipIfExists is enabled." -ForegroundColor Yellow
        
        # Create outputs for existing cluster
        $script:aksOutputs = @{
            aksClusterName = @{ value = $clusterName }
            resourceGroupName = @{ value = $ResourceGroupName }
        }
        
        return $script:aksOutputs
    }
    
    # Ensure we have workspace outputs
    if (-not $LogAnalyticsOutputs -or -not $AzureMonitorWorkspaceOutputs) {
        Write-Host "ERROR: Log Analytics and Azure Monitor Workspace outputs are required for AKS deployment." -ForegroundColor Red
        throw "Required workspace outputs not available"
    }
    
    Write-Host "`n=== Azure Monitor Configuration ===" -ForegroundColor Cyan
    Write-Host "Using dedicated Azure Monitor workspaces:" -ForegroundColor Green
    Write-Host "  Log Analytics Workspace: $($LogAnalyticsOutputs.workspaceName.value)" -ForegroundColor Gray
    Write-Host "  Azure Monitor Workspace: $($AzureMonitorWorkspaceOutputs.workspaceName.value)" -ForegroundColor Gray
    
    # Deploy AKS cluster
    $aksResult = Deploy-AKSCluster -ClusterName $clusterName -Region $Region -ResourceGroupName $ResourceGroupName -LogAnalyticsWorkspaceId $LogAnalyticsOutputs.workspaceId.value -AzureMonitorWorkspaceId $AzureMonitorWorkspaceOutputs.workspaceId.value
    
    if (-not $aksResult) {
        Write-Host "ERROR: AKS deployment failed!" -ForegroundColor Red
        throw "AKS deployment failed"
    }
    
    return $script:aksOutputs
}

function Deploy-AKSCluster {
    param(
        [string]$ClusterName,
        [string]$Region,
        [string]$ResourceGroupName,
        [string]$LogAnalyticsWorkspaceId,
        [string]$AzureMonitorWorkspaceId
    )
    
    Write-Host "`n=== Deploying AKS Cluster ===" -ForegroundColor Cyan
    Write-Host "Cluster Name: $ClusterName" -ForegroundColor Gray
    Write-Host "Region: $Region" -ForegroundColor Gray
    Write-Host "Resource Group: $ResourceGroupName" -ForegroundColor Gray
    Write-Host "Log Analytics Workspace: $LogAnalyticsWorkspaceId" -ForegroundColor Gray
    Write-Host "Azure Monitor Workspace: $AzureMonitorWorkspaceId" -ForegroundColor Gray
    
    # Note: Container logs and Kubernetes events are automatically collected when Azure Monitor
    # logging is enabled with --enable-azure-monitor-logs and --workspace-resource-id.
    # The --enable-container-logs and --enable-kubernetes-events flags do not exist in Azure CLI.
    # Syslog collection is explicitly enabled with --enable-syslog.
    
    try {
        Write-Host "`nCreating AKS cluster with Azure Monitor integration..." -ForegroundColor Yellow
        Write-Host "This may take 10-15 minutes..." -ForegroundColor Yellow
        
        # Create AKS cluster with all Azure Monitor features enabled
        $createCommand = @(
            "az", "aks", "create",
            "--resource-group", $ResourceGroupName,
            "--name", $ClusterName,
            "--location", $Region,
            "--enable-azure-monitor-app-monitoring",
            "--enable-azure-monitor-logs", 
            "--enable-azure-monitor-metrics",
            "--enable-opentelemetry-logs",
            "--enable-opentelemetry-metrics",
            "--enable-syslog",
            "--workspace-resource-id", $LogAnalyticsWorkspaceId,
            "--azure-monitor-workspace-resource-id", $AzureMonitorWorkspaceId,
            "--enable-managed-identity",
            "--node-count", "2",
            "--node-vm-size", "Standard_DS2_v2",
            "--generate-ssh-keys",
            "--tags", "Project=AzMon-Observability-Demo", "Environment=Demo", "Component=AKS",
            "--output", "json"
        )
        
        Write-Host "Executing: $($createCommand -join ' ')" -ForegroundColor Gray
        
        & $createCommand[0] $createCommand[1..($createCommand.Length-1)]
        
        if ($LASTEXITCODE -ne 0) {
            throw "AKS creation failed with exit code: $LASTEXITCODE"
        }
        
        Write-Host "`nAKS cluster created successfully!" -ForegroundColor Green
        
        # Create outputs
        $script:aksOutputs = @{
            aksClusterName = @{ value = $ClusterName }
            resourceGroupName = @{ value = $ResourceGroupName }
        }
        
        # Verify monitoring configuration
        Write-Host "`n=== Verifying Monitoring Configuration ===" -ForegroundColor Cyan
        Test-MonitoringConfiguration -ClusterName $ClusterName -ResourceGroupName $ResourceGroupName
        
        return $true
        
    } catch {
        Write-Host "ERROR: Failed to create AKS cluster: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

function Test-AksExists {
    param(
        [string]$ClusterName,
        [string]$ResourceGroupName
    )
    
    try {
        # Check if resource group exists
        $rgExists = az group show --name $ResourceGroupName --query "name" --output tsv 2>$null
        if (-not $rgExists) {
            return $false
        }
        
        # Check if AKS cluster exists
        $aksExists = az aks show --name $ClusterName --resource-group $ResourceGroupName --query "name" --output tsv 2>$null
        return [bool]$aksExists
        
    } catch {
        return $false
    }
}

function Test-MonitoringConfiguration {
    param(
        [string]$ClusterName,
        [string]$ResourceGroupName
    )
    
    try {
        Write-Host "Verifying Azure Monitor integration..." -ForegroundColor Gray
        
        # Check Container Insights (logs)
        $addonsJson = az aks show --resource-group $ResourceGroupName --name $ClusterName --query "addonProfiles.omsagent" --output json
        if ($addonsJson -and $addonsJson -ne "null") {
            $addon = $addonsJson | ConvertFrom-Json
            if ($addon.enabled -eq $true) {
                Write-Host "✓ Container Insights (Logs): Enabled" -ForegroundColor Green
                Write-Host "  Workspace: $($addon.config.logAnalyticsWorkspaceResourceID)" -ForegroundColor Gray
            } else {
                Write-Host "✗ Container Insights (Logs): Disabled" -ForegroundColor Red
            }
        } else {
            Write-Host "✗ Container Insights (Logs): Not configured" -ForegroundColor Red
        }
        
        # Check Prometheus monitoring (metrics)
        $profileJson = az aks show --resource-group $ResourceGroupName --name $ClusterName --query "azureMonitorProfile.metrics" --output json
        if ($profileJson -and $profileJson -ne "null") {
            $metricsProfile = $profileJson | ConvertFrom-Json
            if ($metricsProfile.enabled -eq $true) {
                Write-Host "✓ Prometheus Metrics: Enabled" -ForegroundColor Green
            } else {
                Write-Host "✗ Prometheus Metrics: Disabled" -ForegroundColor Red
            }
        } else {
            Write-Host "✗ Prometheus Metrics: Not configured" -ForegroundColor Red
        }
        
        # Check OpenTelemetry configuration
        $otelJson = az aks show --resource-group $ResourceGroupName --name $ClusterName --query "azureMonitorProfile.appMonitoring" --output json
        if ($otelJson -and $otelJson -ne "null") {
            $otel = $otelJson | ConvertFrom-Json
            if ($otel.enabled -eq $true) {
                Write-Host "✓ OpenTelemetry Application Monitoring: Enabled" -ForegroundColor Green
            } else {
                Write-Host "✗ OpenTelemetry Application Monitoring: Disabled" -ForegroundColor Red
            }
        } else {
            Write-Host "✗ OpenTelemetry Application Monitoring: Not configured" -ForegroundColor Red
        }
        
        # Check syslog configuration
        $syslogJson = az aks show --resource-group $ResourceGroupName --name $ClusterName --query "azureMonitorProfile.logs.syslog" --output json
        if ($syslogJson -and $syslogJson -ne "null") {
            $syslog = $syslogJson | ConvertFrom-Json
            if ($syslog.enabled -eq $true) {
                Write-Host "✓ Syslog Collection: Enabled" -ForegroundColor Green
            } else {
                Write-Host "✗ Syslog Collection: Disabled" -ForegroundColor Red
            }
        } else {
            Write-Host "✗ Syslog Collection: Not configured" -ForegroundColor Red
        }
        
        # Check container logs configuration
        $containerLogsJson = az aks show --resource-group $ResourceGroupName --name $ClusterName --query "azureMonitorProfile.logs.containerLogs" --output json
        if ($containerLogsJson -and $containerLogsJson -ne "null") {
            $containerLogs = $containerLogsJson | ConvertFrom-Json
            if ($containerLogs.enabled -eq $true) {
                Write-Host "✓ Container Logs: Enabled" -ForegroundColor Green
            } else {
                Write-Host "✗ Container Logs: Disabled" -ForegroundColor Red
            }
        } else {
            Write-Host "✗ Container Logs: Not configured" -ForegroundColor Red
        }
        
        # Check Kubernetes events configuration
        $kubernetesEventsJson = az aks show --resource-group $ResourceGroupName --name $ClusterName --query "azureMonitorProfile.logs.kubernetesEvents" --output json
        if ($kubernetesEventsJson -and $kubernetesEventsJson -ne "null") {
            $kubernetesEvents = $kubernetesEventsJson | ConvertFrom-Json
            if ($kubernetesEvents.enabled -eq $true) {
                Write-Host "✓ Kubernetes Events: Enabled" -ForegroundColor Green
            } else {
                Write-Host "✗ Kubernetes Events: Disabled" -ForegroundColor Red
            }
        } else {
            Write-Host "✗ Kubernetes Events: Not configured" -ForegroundColor Red
        }
        
        Write-Host "`nMonitoring verification completed!" -ForegroundColor Green
        
    } catch {
        Write-Host "WARNING: Could not verify monitoring configuration: $($_.Exception.Message)" -ForegroundColor Yellow
    }
}
