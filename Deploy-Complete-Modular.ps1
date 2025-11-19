# Deploy-Complete-Modular.ps1
# Modern modular orchestrator for Azure Monitor + AKS + OpenTelemetry demo deployment
# Uses separated modules for maintainability and better error handling

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, HelpMessage = "Azure subscription ID")]
    [string]$SubscriptionId,
    
    [Parameter(Mandatory = $false, HelpMessage = "Azure region for deployment")]
    [string]$Region = "southcentralus",
    
    [Parameter(Mandatory = $true, HelpMessage = "Base name for resources (will be used as prefix)")]
    [string]$BaseName,
    
    [Parameter(Mandatory = $false, HelpMessage = "Skip deployment if resources already exist")]
    [switch]$SkipIfExists,
    
    [Parameter(Mandatory = $false, HelpMessage = "Skip prerequisites setup")]
    [switch]$SkipPrerequisites,
    
    [Parameter(Mandatory = $false, HelpMessage = "Skip OTEL demo deployment")]
    [switch]$SkipOtelDemo,
    
    [Parameter(Mandatory = $false, HelpMessage = "Kubernetes namespace for OTEL demo")]
    [string]$OtelNamespace = "otel-demo",
    
    [Parameter(Mandatory = $false, HelpMessage = "Wait for Azure feature registrations")]
    [switch]$WaitForFeatures,
    
    [Parameter(Mandatory = $false, HelpMessage = "Enable manual validation checkpoints")]
    [switch]$ManualValidation,
    
    [Parameter(Mandatory = $false, HelpMessage = "Metrics temporality preference: delta or cumulative")]
    [ValidateSet("delta", "cumulative")]
    [string]$MetricsTemporalityPreference = "cumulative",
    
    [Parameter(Mandatory = $false, HelpMessage = "Metrics histogram aggregation type")]
    [ValidateSet("base2_exponential_bucket_histogram", "explicit_bucket_histogram")]
    [string]$MetricsDefaultHistogramAggregation = "explicit_bucket_histogram",
    
    [Parameter(Mandatory = $false, HelpMessage = "OpenTelemetry instrumentation type")]
    [ValidateSet("otelcollector", "autoconfiguration")]
    [string]$InstrumentationType = "autoconfiguration",
    
    [Parameter(Mandatory = $false, HelpMessage = "Existing Grafana resource ID to reuse (optional)")]
    [string]$ExistingGrafanaResourceId = "",

    [Parameter(Mandatory = $false, HelpMessage = "Skip action group, service group, and health model setup")]
    [bool]$SkipHealthSetup = $true
)

# Import core modules
$coreModulesPath = Join-Path $PSScriptRoot "scripts\core"
$deploymentModulesPath = Join-Path $PSScriptRoot "scripts\deployment"
$utilitiesModulesPath = Join-Path $PSScriptRoot "scripts\utilities"

# Verify module paths exist
if (-not (Test-Path $coreModulesPath)) { throw "Core modules path not found: $coreModulesPath" }
if (-not (Test-Path $deploymentModulesPath)) { throw "Deployment modules path not found: $deploymentModulesPath" }
if (-not (Test-Path $utilitiesModulesPath)) { throw "Utilities modules path not found: $utilitiesModulesPath" }

# Import common functions
. "$coreModulesPath\Common-Functions.ps1"

# Helper function to convert PSCustomObject to Hashtable
function ConvertTo-Hashtable {
    param(
        [Parameter(ValueFromPipeline)]
        $InputObject
    )
    
    if ($null -eq $InputObject) {
        return @{}
    }
    
    if ($InputObject -is [hashtable]) {
        return $InputObject
    }
    
    $hashtable = @{}
    if ($InputObject -is [PSCustomObject]) {
        $InputObject.PSObject.Properties | ForEach-Object {
            $hashtable[$_.Name] = $_.Value
        }
    }
    
    return $hashtable
}

# Script-level variables for outputs
$script:deploymentOutputs = @{}
$script:logAnalyticsOutputs = @{}
$script:azureMonitorWorkspaceOutputs = @{}
$script:appInsightsOutputs = @{}
$script:aksOutputs = @{}
$script:grafanaOutputs = @{}
$script:otelOutputs = @{}
$script:managedIdentityOutputs = @{}
$script:actionGroupOutputs = @{}
$script:serviceGroupOutputs = @{}
$script:healthModelOutputs = @{}

# Set default values
if ([string]::IsNullOrEmpty($Region) -or $Region -eq "True" -or $Region -eq "False") { 
    $Region = "southcentralus" 
    Write-Host "Region parameter was null, empty, or boolean - setting to default: $Region" -ForegroundColor Yellow
}
if ([string]::IsNullOrEmpty($OtelNamespace)) { 
    $OtelNamespace = "otel-demo" 
}

# Set global ManualValidation flag for Wait-ForManualValidation function
$global:ManualValidation = $ManualValidation

function Start-ModularDeployment {
    Write-Host "Azure Monitor Observability Demo - Modular Deployment" -ForegroundColor Magenta
    Write-Host "===============================================" -ForegroundColor Magenta
    Write-Host "Subscription ID: $SubscriptionId" -ForegroundColor Yellow
    Write-Host "Region: $Region" -ForegroundColor Yellow
    Write-Host "Base Name: $BaseName" -ForegroundColor Yellow
    Write-Host "Skip If Exists: $SkipIfExists" -ForegroundColor Yellow
    Write-Host "Skip Prerequisites: $SkipPrerequisites" -ForegroundColor Yellow
    Write-Host "Skip OTEL Demo: $SkipOtelDemo" -ForegroundColor Yellow
    Write-Host "OTEL Namespace: $OtelNamespace" -ForegroundColor Yellow
    Write-Host "Wait For Features: $WaitForFeatures" -ForegroundColor Yellow
    Write-Host "Manual Validation: $ManualValidation" -ForegroundColor Yellow
    Write-Host "Instrumentation Type: $InstrumentationType" -ForegroundColor Yellow
    if (-not [string]::IsNullOrEmpty($ExistingGrafanaResourceId)) {
        Write-Host "Existing Grafana Resource ID: $ExistingGrafanaResourceId" -ForegroundColor Yellow
    }
    Write-Host "Skip Health Setup: $SkipHealthSetup" -ForegroundColor Yellow
    
    try {
        $resourceGroupName = "$BaseName-rg"
        $stepNumber = 1

        # Step 1: Prerequisites
        if (-not $SkipPrerequisites) {
            Write-Host "`n[STEP $stepNumber] PREREQUISITES SETUP" -ForegroundColor Magenta
            Write-Host "==============================" -ForegroundColor Magenta
            . "$coreModulesPath\Prerequisites.ps1" -SubscriptionId $SubscriptionId -WaitForFeatures $WaitForFeatures
            Write-Host " Prerequisites completed successfully." -ForegroundColor Green
        }
        else {
            Write-Host "`n>> Skipping prerequisites setup as requested." -ForegroundColor Yellow
            Write-Host "Setting subscription context (required for deployment)..." -ForegroundColor Cyan
            Invoke-Command-Safe "az account set --subscription $SubscriptionId" "Set subscription context" $true
        }
        $stepNumber++
        
        # Step 2: Resource Group
        Write-Host "`n[STEP $stepNumber] RESOURCE GROUP SETUP" -ForegroundColor Magenta
        Write-Host "================================" -ForegroundColor Magenta
        $rgExists = az group exists --name $resourceGroupName --output tsv
        if ($rgExists -eq "false") {
            Write-Host "Creating resource group: $resourceGroupName" -ForegroundColor Yellow
            az group create --name $resourceGroupName --location $Region --output table
            Write-Host " Resource group created successfully." -ForegroundColor Green
        }
        else {
            Write-Host " Resource group '$resourceGroupName' already exists." -ForegroundColor Green
        }
        $stepNumber++

        # Step 3: Log Analytics Workspace
        if ($ManualValidation) {
            Wait-ForManualValidation "Starting Log Analytics Workspace Deployment" "About to deploy Log Analytics Workspace for Container Insights."
        }
        Write-Host "`n[STEP $stepNumber] LOG ANALYTICS WORKSPACE" -ForegroundColor Magenta
        Write-Host "===================================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-LogAnalytics.ps1"
        $logAnalyticsResult = Invoke-LogAnalyticsDeployment -ResourceGroupName $resourceGroupName -Region $Region -BaseName $BaseName -SkipIfExists $SkipIfExists
        $script:logAnalyticsOutputs = ConvertTo-Hashtable $logAnalyticsResult
        Write-Host " Log Analytics Workspace deployed successfully." -ForegroundColor Green
        
        # Step 4: Azure Monitor Workspace
        if ($ManualValidation) {
            Wait-ForManualValidation "Starting Azure Monitor Workspace Deployment" "About to deploy Azure Monitor Workspace for Prometheus metrics."
        }
        Write-Host "`n[STEP $stepNumber] AZURE MONITOR WORKSPACE" -ForegroundColor Magenta
        Write-Host "===================================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-AzureMonitorWorkspace.ps1"
        $azureMonitorResult = Invoke-AzureMonitorWorkspaceDeployment -ResourceGroupName $resourceGroupName -Region $Region -BaseName $BaseName -SkipIfExists $SkipIfExists
        $script:azureMonitorWorkspaceOutputs = ConvertTo-Hashtable $azureMonitorResult
        Write-Host " Azure Monitor Workspace deployed successfully." -ForegroundColor Green
        
        # Step 5: Application Insights
        if ($ManualValidation) {
            Wait-ForManualValidation "Starting Application Insights Deployment" "About to deploy Application Insights with Azure Monitor Workspace integration for OTLP support."
        }
        Write-Host "`n[STEP $stepNumber] APPLICATION INSIGHTS" -ForegroundColor Magenta
        Write-Host "================================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-ApplicationInsights.ps1"
        $appInsightsResult = Invoke-ApplicationInsightsDeployment -ResourceGroupName $resourceGroupName -Region $Region -BaseName $BaseName -SkipIfExists:$SkipIfExists -LogAnalyticsOutputs $script:logAnalyticsOutputs -AzureMonitorWorkspaceOutputs $script:azureMonitorWorkspaceOutputs
        $script:appInsightsOutputs = ConvertTo-Hashtable $appInsightsResult
        Write-Host " Application Insights deployed successfully." -ForegroundColor Green
        
        # Step 6: Grafana
        if ($ManualValidation) {
            Wait-ForManualValidation "Starting Grafana Deployment" "About to deploy Azure Managed Grafana integrated with Azure Monitor Workspaces."
        }
        Write-Host "`n[STEP $stepNumber] GRAFANA DEPLOYMENT" -ForegroundColor Magenta
        Write-Host "==============================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-Grafana.ps1"
        $grafanaResult = Invoke-GrafanaDeployment -ResourceGroupName $resourceGroupName -Region $Region -BaseName $BaseName -SkipIfExists:$SkipIfExists -AzureMonitorWorkspaceOutputs $script:azureMonitorWorkspaceOutputs -AppInsightsOutputs $script:appInsightsOutputs -ExistingGrafanaResourceId $ExistingGrafanaResourceId
        $script:grafanaOutputs = ConvertTo-Hashtable $grafanaResult
        Write-Host " Grafana deployed successfully." -ForegroundColor Green
        
        # Step 7: AKS Cluster
        if ($ManualValidation) {
            Wait-ForManualValidation "Starting AKS Deployment" "About to deploy AKS cluster with Azure Monitor integration. This will create billable resources and may take 10-15 minutes."
        }
        Write-Host "`n[STEP $stepNumber] AKS CLUSTER" -ForegroundColor Magenta
        Write-Host "======================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-AKS.ps1"
        $aksResult = Invoke-AKSDeployment -ResourceGroupName $resourceGroupName -Region $Region -BaseName $BaseName -SkipIfExists:$SkipIfExists -LogAnalyticsOutputs $script:logAnalyticsOutputs -AzureMonitorWorkspaceOutputs $script:azureMonitorWorkspaceOutputs -AppInsightsOutputs $script:appInsightsOutputs
        $script:aksOutputs = ConvertTo-Hashtable $aksResult
        Write-Host " AKS cluster deployed successfully." -ForegroundColor Green
        
        if ($ManualValidation) {
            Wait-ForManualValidation "AKS Cluster Deployed" "Verify AKS cluster in the Azure portal. Check that the cluster is running and monitoring is enabled."
        }        
        $stepNumber++

        # Step 7.5: Configure AKS Permissions for Azure Monitor Integration (only for otelcollector)
        if ($InstrumentationType -eq "otelcollector") {
            if ($ManualValidation) {
                Wait-ForManualValidation "Starting AKS Permissions Configuration" "About to configure AKS permissions for Azure Monitor integration (required for OpenTelemetry Collector)."
            }
            Write-Host "`n[STEP $stepNumber] AKS PERMISSIONS CONFIGURATION" -ForegroundColor Magenta
            Write-Host "=========================================" -ForegroundColor Magenta
            . "$deploymentModulesPath\Configure-AKSPermissions.ps1"
            $aksPermissionsResult = Invoke-AKSPermissionsConfiguration -BaseName $BaseName -ResourceGroupName $resourceGroupName -AksOutputs $script:aksOutputs -AppInsightsOutputs $script:appInsightsOutputs
            Write-Host " AKS permissions configured successfully." -ForegroundColor Green
        }
        else {
            Write-Host "`n[STEP 2G] SKIPPING AKS PERMISSIONS CONFIGURATION" -ForegroundColor Yellow
            Write-Host "=============================================" -ForegroundColor Yellow
            Write-Host "AKS permissions configuration is not required for auto-configuration instrumentation mode." -ForegroundColor Yellow
            $aksPermissionsResult = @{ configurationSkipped = @{ value = $true } }
        }
        $stepNumber++

        # Step 8: Managed Identity
        if ($ManualValidation) {
            Wait-ForManualValidation "Starting Managed Identity Deployment" "About to deploy User Assigned Managed Identity for monitoring access"
        }

        Write-Host "`n[STEP $stepNumber] MANAGED IDENTITY DEPLOYMENT" -ForegroundColor Magenta
        Write-Host "=================================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-ManagedIdentity.ps1"
        $managedIdentityResult = Invoke-UserAssignedManagedIdentityDeployment -ResourceGroupName $resourceGroupName -BaseName $BaseName -Region $Region -SkipIfExists:$SkipIfExists
        $script:managedIdentityOutputs = ConvertTo-Hashtable $managedIdentityResult
        Write-Host "Managed Identity deployed successfully." -ForegroundColor Green
        $stepNumber++

        # Step 9: RBAC deployment for Managed Identity on the resource group
        if ($ManualValidation) {
            Wait-ForManualValidation "Starting Managed Identity RBAC Configuration" "About to configure RBAC for User Assigned Managed Identity on the resource group."
        }
        Write-Host "`n[STEP $stepNumber] MANAGED IDENTITY RBAC CONFIGURATION" -ForegroundColor Magenta
        Write-Host "=====================================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-RoleAssignment.ps1"
        Invoke-RoleAssignmentDeployment -ResourceGroupName $resourceGroupName -BaseName $BaseName -SkipIfExists:$SkipIfExists
        Write-Host "Managed Identity RBAC configured successfully." -ForegroundColor Green
        $stepNumber++

        if (-not $SkipHealthSetup) {
            # Step 10: Action Group deployment
            if ($ManualValidation) {
                Wait-ForManualValidation "Starting Action Group Deployment" "About to deploy Action Group for alerting."
            }
            Write-Host "`n[STEP $stepNumber] ACTION GROUP DEPLOYMENT" -ForegroundColor Magenta
            Write-Host "==============================" -ForegroundColor Magenta
            . "$deploymentModulesPath\Deploy-ActionGroup.ps1"
            $actionGroupResult = Invoke-ActionGroupDeployment -BaseName $BaseName -ResourceGroupName $resourceGroupName -Region $Region -SkipIfExists:$SkipIfExists
            $script:actionGroupOutputs = ConvertTo-Hashtable $actionGroupResult
            Write-Host "Action Group deployed successfully." -ForegroundColor Green
            $stepNumber++

            # Step 11: Service Group deployment
            if ($ManualValidation) {
                Wait-ForManualValidation "Starting Service Group Deployment" "About to deploy Service Group for the created resources."
            }
            Write-Host "`n[STEP $stepNumber] SERVICE GROUP DEPLOYMENT" -ForegroundColor Magenta
            Write-Host "==============================" -ForegroundColor Magenta
            . "$deploymentModulesPath\Deploy-ServiceGroup.ps1"
            $serviceGroupResult = Invoke-ServiceGroupDeployment -BaseName $BaseName -Region $Region
            $script:serviceGroupOutputs = ConvertTo-Hashtable $serviceGroupResult
            Write-Host "Service Group deployed successfully." -ForegroundColor Green
            $stepNumber++

            # Step 12: Service Group RBAC
            if ($ManualValidation) {
                Wait-ForManualValidation "Starting Service Group RBAC Configuration" "About to configure RBAC for managed identity on the Service Group."
            }
            Write-Host "`n[STEP $stepNumber] SERVICE GROUP RBAC CONFIGURATION" -ForegroundColor Magenta
            Write-Host "=================================" -ForegroundColor Magenta
            . "$deploymentModulesPath\Deploy-ServiceGroupRoleAssignment.ps1"
            Invoke-ServiceGroupRoleAssignmentDeployment -BaseName $BaseName -ResourceGroupName $resourceGroupName -Region $Region
            Write-Host "Service Group RBAC configured successfully." -ForegroundColor Green
            $stepNumber++

            # Step 13: Add resources to Service Group
            if ($ManualValidation) {
                Wait-ForManualValidation "Starting Adding Resources to Service Group" "About to add deployed resources to the Service Group."
            }
            Write-Host "`n[STEP $stepNumber] ADDING RESOURCES TO SERVICE GROUP" -ForegroundColor Magenta
            Write-Host "===================================" -ForegroundColor Magenta
            . "$deploymentModulesPath\Add-ServiceGroupMembers.ps1"
            Invoke-AddServiceGroupMembersDeployment -BaseName $BaseName -ResourceGroupName $resourceGroupName
            Write-Host "Resources added to Service Group successfully." -ForegroundColor Green
            $stepNumber++

            # Step 14: Health Model deployment
            if ($ManualValidation) {
                Wait-ForManualValidation "Starting Health Model Deployment" "About to deploy Health Model for the Service Group."
            }
            Write-Host "`n[STEP $stepNumber] HEALTH MODEL DEPLOYMENT" -ForegroundColor Magenta
            Write-Host "==============================" -ForegroundColor Magenta
            . "$deploymentModulesPath\Deploy-HealthModel.ps1"
            $healthModelResult = Invoke-HealthModelDeployment -BaseName $BaseName -ResourceGroupName $resourceGroupName
            $script:healthModelOutputs = ConvertTo-Hashtable $healthModelResult
            Write-Host "Health Model deployed successfully." -ForegroundColor Green
            $stepNumber++
        }
        else {
            Write-Host "`n[STEP $stepNumber] SKIPPING HEALTH SETUP" -ForegroundColor Yellow
            Write-Host "==============================" -ForegroundColor Yellow
            Write-Host "Skipping Action Group, Service Group, RBAC, and Health Model setup as requested." -ForegroundColor Yellow
            $script:actionGroupOutputs = @{}
            $script:serviceGroupOutputs = @{}
            $script:healthModelOutputs = @{}
            $stepNumber += 5
        }

        # Combine all outputs for backward compatibility
        $script:deploymentOutputs = @{
            resourceGroupName            = @{ value = $resourceGroupName }
            applicationInsightsName      = if ($script:appInsightsOutputs.applicationInsightsName) { $script:appInsightsOutputs.applicationInsightsName } else { @{ value = "" } }
            logAnalyticsWorkspaceId      = if ($script:appInsightsOutputs.logAnalyticsWorkspaceId) { $script:appInsightsOutputs.logAnalyticsWorkspaceId } else { @{ value = "" } }
            azureMonitorWorkspaceId      = if ($script:appInsightsOutputs.azureMonitorWorkspaceId) { $script:appInsightsOutputs.azureMonitorWorkspaceId } else { @{ value = "" } }
            dataCollectionRuleResourceId = if ($script:appInsightsOutputs.dataCollectionRuleResourceId) { $script:appInsightsOutputs.dataCollectionRuleResourceId } else { @{ value = "" } }
            otlpMetricsEndpoint          = if ($script:appInsightsOutputs.otlpMetricsEndpoint) { $script:appInsightsOutputs.otlpMetricsEndpoint } else { @{ value = "" } }
            otlpLogsEndpoint             = if ($script:appInsightsOutputs.otlpLogsEndpoint) { $script:appInsightsOutputs.otlpLogsEndpoint } else { @{ value = "" } }
            otlpTracesEndpoint           = if ($script:appInsightsOutputs.otlpTracesEndpoint) { $script:appInsightsOutputs.otlpTracesEndpoint } else { @{ value = "" } }
            aksClusterName               = if ($script:aksOutputs.aksClusterName) { $script:aksOutputs.aksClusterName } else { @{ value = "" } }
            grafanaName                  = if ($script:grafanaOutputs.grafanaName) { $script:grafanaOutputs.grafanaName } else { @{ value = "" } }
            grafanaEndpoint              = if ($script:grafanaOutputs.grafanaEndpoint) { $script:grafanaOutputs.grafanaEndpoint } else { @{ value = "" } }
            managedIdentityName          = if ($script:managedIdentityOutputs.managedIdentityName) { $script:managedIdentityOutputs.managedIdentityName } else { @{ value = "" } }
            actionGroupName              = if ($script:actionGroupOutputs.actionGroupName) { $script:actionGroupOutputs.actionGroupName } else { @{ value = "" } }
            serviceGroupName             = if ($script:serviceGroupOutputs.serviceGroupName) { $script:serviceGroupOutputs.serviceGroupName } else { @{ value = "" } }
            healthModelName              = if ($script:healthModelOutputs.healthModelName) { $script:healthModelOutputs.healthModelName } else { @{ value = "" } }
        }
        
        # Step 15: OTEL Demo
        if ($ManualValidation) {
            $instrumentationDescription = if ($InstrumentationType -eq "otelcollector") {
                "About to deploy OpenTelemetry demo with OpenTelemetry Collector to AKS cluster. Verify that kubectl/helm are installed and AKS is accessible."
            }
            else {
                "About to deploy OpenTelemetry demo with auto-configuration to AKS cluster. Verify that kubectl/helm are installed and AKS is accessible."
            }
            Wait-ForManualValidation "Starting OTEL Demo Deployment" $instrumentationDescription
        }
        Write-Host "`n[STEP $stepName] OPENTELEMETRY DEMO ($InstrumentationType)" -ForegroundColor Magenta
        Write-Host "======================================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-OTELDemo.ps1"
        $otelResult = Invoke-OTELDemoDeployment -ResourceGroupName $resourceGroupName -BaseName $BaseName -SkipOtelDemo:$SkipOtelDemo -DeploymentOutputs $script:deploymentOutputs -AppInsightsOutputs $script:appInsightsOutputs -AksOutputs $script:aksOutputs -MetricsTemporalityPreference $MetricsTemporalityPreference -MetricsDefaultHistogramAggregation $MetricsDefaultHistogramAggregation -InstrumentationType $InstrumentationType
        $script:otelOutputs = ConvertTo-Hashtable $otelResult
        Write-Host " OpenTelemetry demo deployed successfully." -ForegroundColor Green
        
        if ($ManualValidation) {
            Wait-ForManualValidation "OTEL Demo Deployed" "Verify that OTEL demo pods are running. Check with 'kubectl get pods -n otel-demo' and 'kubectl get services -n otel-demo'."
        }
        
        # Final Summary
        Show-FinalSummary
        
        Write-Host "`n=== DEPLOYMENT COMPLETED SUCCESSFULLY ===" -ForegroundColor Green
        Write-Host "===========================================" -ForegroundColor Green
        
    }
    catch {
        Write-Host "`n*** DEPLOYMENT FAILED ***" -ForegroundColor Red
        Write-Host "===========================" -ForegroundColor Red
        Write-Host "Error Details: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "Script Location: $($_.InvocationInfo.ScriptName):$($_.InvocationInfo.ScriptLineNumber)" -ForegroundColor Red
        Write-Host "`nDeployment stopped due to error. Please check the logs above for details." -ForegroundColor Yellow
        
        # Show partial deployment status
        Show-PartialDeploymentStatus
        
        throw
    }
}

function Show-FinalSummary {
    Write-Host "`n=== DEPLOYMENT SUMMARY ===" -ForegroundColor Magenta
    Write-Host "===========================" -ForegroundColor Magenta
    
    if ($script:deploymentOutputs) {
        Write-Host "`nAzure Resources:" -ForegroundColor Cyan
        Write-Host "Resource Group: $($script:deploymentOutputs.resourceGroupName.value)" -ForegroundColor White
        Write-Host "AKS Cluster: $($script:deploymentOutputs.aksClusterName.value)" -ForegroundColor White
        Write-Host "Application Insights: $($script:deploymentOutputs.applicationInsightsName.value)" -ForegroundColor White
        
        if ($script:deploymentOutputs.grafanaName) {
            Write-Host "Grafana: $($script:deploymentOutputs.grafanaName.value)" -ForegroundColor White
        }
        
        if ($script:deploymentOutputs.otlpTracesEndpoint) {
            Write-Host "`nOTLP Endpoints:" -ForegroundColor Cyan
            Write-Host "OTLP Traces: $($script:deploymentOutputs.otlpTracesEndpoint.value)" -ForegroundColor White
            Write-Host "OTLP Metrics: $($script:deploymentOutputs.otlpMetricsEndpoint.value)" -ForegroundColor White
            Write-Host "OTLP Logs: $($script:deploymentOutputs.otlpLogsEndpoint.value)" -ForegroundColor White
        }
    }
    
    if ($script:otelOutputs -and $script:otelOutputs.externalIP) {
        Write-Host "`nOpenTelemetry Demo Access:" -ForegroundColor Cyan
        Write-Host "Web Store: $($script:otelOutputs.demoUrl)" -ForegroundColor White
        Write-Host "Grafana: $($script:otelOutputs.grafanaUrl)" -ForegroundColor White
        Write-Host "Jaeger: $($script:otelOutputs.jaegerUrl)" -ForegroundColor White
        Write-Host "Load Generator: $($script:otelOutputs.loadGenUrl)" -ForegroundColor White
        Write-Host "Feature Flags: $($script:otelOutputs.featureFlagsUrl)" -ForegroundColor White
    }
    elseif ($script:otelOutputs -and $script:otelOutputs.portForwardCommand) {
        Write-Host "`nOpenTelemetry Demo Access (Port Forward):" -ForegroundColor Cyan
        Write-Host "Command: $($script:otelOutputs.portForwardCommand)" -ForegroundColor White
        Write-Host "Then access: http://localhost:8080/" -ForegroundColor White
    }
    
    Write-Host "`nMonitoring Integration:" -ForegroundColor Cyan
    Write-Host " AKS Azure Monitor add-on automatically collects telemetry" -ForegroundColor White
    Write-Host " View data in Azure Portal > Application Insights" -ForegroundColor White
    Write-Host " The OTEL demo generates traces, metrics, and logs automatically" -ForegroundColor White
    if ($InstrumentationType -eq "otelcollector") {
        Write-Host " OpenTelemetry Collector deployed for advanced telemetry processing" -ForegroundColor White
    }
    else {
        Write-Host " Auto-configuration instrumentation enabled for simplified setup" -ForegroundColor White
    }
    
    Write-Host "`nUseful Commands:" -ForegroundColor Cyan
    if ($script:deploymentOutputs) {
        Write-Host "Connect to AKS: az aks get-credentials --resource-group $($script:deploymentOutputs.resourceGroupName.value) --name $($script:deploymentOutputs.aksClusterName.value)" -ForegroundColor White
    }
    Write-Host "Check OTEL pods: kubectl get pods --namespace $OtelNamespace" -ForegroundColor White
    Write-Host "Check services: kubectl get services --namespace $OtelNamespace" -ForegroundColor White
    Write-Host "Uninstall demo: helm uninstall otel-demo --namespace $OtelNamespace" -ForegroundColor White
    
    Write-Host "`nYour Azure Monitor + AKS + OpenTelemetry demo environment is ready!" -ForegroundColor Green
}

function Show-PartialDeploymentStatus {
    Write-Host "`n*** PARTIAL DEPLOYMENT STATUS ***" -ForegroundColor Yellow
    Write-Host "===================================" -ForegroundColor Yellow
    
    # Check which components were successfully deployed
    . "$utilitiesModulesPath\Resource-Checks.ps1"
    Test-AllResourcesExist -BaseName $BaseName
    
    Write-Host "`nTo continue or retry deployment:" -ForegroundColor Cyan
    Write-Host "1. Fix any issues mentioned in the error above" -ForegroundColor White
    Write-Host "2. Re-run the script with -SkipIfExists `$true to skip existing resources" -ForegroundColor White
    Write-Host "3. Or manually delete failed resources and re-run without -SkipIfExists" -ForegroundColor White
}

# Main execution
Start-ModularDeployment
