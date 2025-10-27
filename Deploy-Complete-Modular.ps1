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
    [switch]$ManualValidation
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

# Set default values
if ([string]::IsNullOrEmpty($Region) -or $Region -eq "True" -or $Region -eq "False") { 
    $Region = "southcentralus" 
    Write-Host "Region parameter was null, empty, or boolean - setting to default: $Region" -ForegroundColor Yellow
}
if ([string]::IsNullOrEmpty($OtelNamespace)) { 
    $OtelNamespace = "otel-demo" 
}

function Start-ModularDeployment {
    Write-Host "Azure Monitor Ignite Demo - Modular Deployment" -ForegroundColor Magenta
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
    
    try {
        $resourceGroupName = "$BaseName-rg"
        
        # Step 1: Prerequisites
        if (-not $SkipPrerequisites) {
            Write-Host "`n[STEP 1] PREREQUISITES SETUP" -ForegroundColor Magenta
            Write-Host "==============================" -ForegroundColor Magenta
            . "$coreModulesPath\Prerequisites.ps1" -SubscriptionId $SubscriptionId -WaitForFeatures $WaitForFeatures
            Write-Host "✅ Prerequisites completed successfully." -ForegroundColor Green
        } else {
            Write-Host "`n>> Skipping prerequisites setup as requested." -ForegroundColor Yellow
            Write-Host "Setting subscription context (required for deployment)..." -ForegroundColor Cyan
            Invoke-Command-Safe "az account set --subscription $SubscriptionId" "Set subscription context" $true
        }
        
        # Step 2: Resource Group
        Write-Host "`n[STEP 2A] RESOURCE GROUP SETUP" -ForegroundColor Magenta
        Write-Host "================================" -ForegroundColor Magenta
        $rgExists = az group exists --name $resourceGroupName --output tsv
        if ($rgExists -eq "false") {
            Write-Host "Creating resource group: $resourceGroupName" -ForegroundColor Yellow
            az group create --name $resourceGroupName --location $Region --output table
            Write-Host "✅ Resource group created successfully." -ForegroundColor Green
        } else {
            Write-Host "✅ Resource group '$resourceGroupName' already exists." -ForegroundColor Green
        }
        
        # Step 3: Log Analytics Workspace
        Write-Host "`n[STEP 2B] LOG ANALYTICS WORKSPACE" -ForegroundColor Magenta
        Write-Host "===================================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-LogAnalytics.ps1"
        $logAnalyticsResult = Invoke-LogAnalyticsDeployment -ResourceGroupName $resourceGroupName -Region $Region -BaseName $BaseName -SkipIfExists $SkipIfExists
        $script:logAnalyticsOutputs = ConvertTo-Hashtable $logAnalyticsResult
        Write-Host "✅ Log Analytics Workspace deployed successfully." -ForegroundColor Green
        
        # Step 4: Azure Monitor Workspace
        Write-Host "`n[STEP 2C] AZURE MONITOR WORKSPACE" -ForegroundColor Magenta
        Write-Host "===================================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-AzureMonitorWorkspace.ps1"
        $azureMonitorResult = Invoke-AzureMonitorWorkspaceDeployment -ResourceGroupName $resourceGroupName -Region $Region -BaseName $BaseName -SkipIfExists $SkipIfExists
        $script:azureMonitorWorkspaceOutputs = ConvertTo-Hashtable $azureMonitorResult
        Write-Host "✅ Azure Monitor Workspace deployed successfully." -ForegroundColor Green
        
        # Step 5: Application Insights
        Write-Host "`n[STEP 2D] APPLICATION INSIGHTS" -ForegroundColor Magenta
        Write-Host "================================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-ApplicationInsights.ps1"
        $appInsightsResult = Invoke-ApplicationInsightsDeployment -ResourceGroupName $resourceGroupName -Region $Region -BaseName $BaseName -SkipIfExists:$SkipIfExists -LogAnalyticsOutputs $script:logAnalyticsOutputs -AzureMonitorWorkspaceOutputs $script:azureMonitorWorkspaceOutputs
        $script:appInsightsOutputs = ConvertTo-Hashtable $appInsightsResult
        Write-Host "✅ Application Insights deployed successfully." -ForegroundColor Green
        
        # Step 6: Grafana
        Write-Host "`n[STEP 2E] GRAFANA DEPLOYMENT" -ForegroundColor Magenta
        Write-Host "==============================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-Grafana.ps1"
        $grafanaResult = Invoke-GrafanaDeployment -ResourceGroupName $resourceGroupName -Region $Region -BaseName $BaseName -SkipIfExists:$SkipIfExists -AzureMonitorWorkspaceOutputs $script:azureMonitorWorkspaceOutputs -AppInsightsOutputs $script:appInsightsOutputs -ManualValidation $ManualValidation
        $script:grafanaOutputs = ConvertTo-Hashtable $grafanaResult
        Write-Host "✅ Grafana deployed successfully." -ForegroundColor Green
        
        # Step 7: AKS Cluster
        Write-Host "`n[STEP 2F] AKS CLUSTER" -ForegroundColor Magenta
        Write-Host "======================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-AKS.ps1"
        $aksResult = Invoke-AKSDeployment -ResourceGroupName $resourceGroupName -Region $Region -BaseName $BaseName -SkipIfExists:$SkipIfExists -LogAnalyticsOutputs $script:logAnalyticsOutputs -AzureMonitorWorkspaceOutputs $script:azureMonitorWorkspaceOutputs -AppInsightsOutputs $script:appInsightsOutputs -ManualValidation $ManualValidation
        $script:aksOutputs = ConvertTo-Hashtable $aksResult
        Write-Host "✅ AKS cluster deployed successfully." -ForegroundColor Green
        
        # Step 7.5: Configure AKS Permissions for Azure Monitor Integration
        Write-Host "`n[STEP 2G] AKS PERMISSIONS CONFIGURATION" -ForegroundColor Magenta
        Write-Host "=========================================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Configure-AKSPermissions.ps1"
        $aksPermissionsResult = Invoke-AKSPermissionsConfiguration -BaseName $BaseName -ResourceGroupName $resourceGroupName -AksOutputs $script:aksOutputs -AppInsightsOutputs $script:appInsightsOutputs -ManualValidation $ManualValidation
        Write-Host "✅ AKS permissions configured successfully." -ForegroundColor Green
        
        # Combine all outputs for backward compatibility
        $script:deploymentOutputs = @{
            resourceGroupName = @{ value = $resourceGroupName }
            applicationInsightsName = if ($script:appInsightsOutputs.applicationInsightsName) { $script:appInsightsOutputs.applicationInsightsName } else { @{ value = "" } }
            logAnalyticsWorkspaceId = if ($script:appInsightsOutputs.logAnalyticsWorkspaceId) { $script:appInsightsOutputs.logAnalyticsWorkspaceId } else { @{ value = "" } }
            azureMonitorWorkspaceId = if ($script:appInsightsOutputs.azureMonitorWorkspaceId) { $script:appInsightsOutputs.azureMonitorWorkspaceId } else { @{ value = "" } }
            dataCollectionRuleResourceId = if ($script:appInsightsOutputs.dataCollectionRuleResourceId) { $script:appInsightsOutputs.dataCollectionRuleResourceId } else { @{ value = "" } }
            otlpMetricsEndpoint = if ($script:appInsightsOutputs.otlpMetricsEndpoint) { $script:appInsightsOutputs.otlpMetricsEndpoint } else { @{ value = "" } }
            otlpLogsEndpoint = if ($script:appInsightsOutputs.otlpLogsEndpoint) { $script:appInsightsOutputs.otlpLogsEndpoint } else { @{ value = "" } }
            otlpTracesEndpoint = if ($script:appInsightsOutputs.otlpTracesEndpoint) { $script:appInsightsOutputs.otlpTracesEndpoint } else { @{ value = "" } }
            aksClusterName = if ($script:aksOutputs.aksClusterName) { $script:aksOutputs.aksClusterName } else { @{ value = "" } }
            grafanaName = if ($script:grafanaOutputs.grafanaName) { $script:grafanaOutputs.grafanaName } else { @{ value = "" } }
            grafanaEndpoint = if ($script:grafanaOutputs.grafanaEndpoint) { $script:grafanaOutputs.grafanaEndpoint } else { @{ value = "" } }
        }
        
        # Step 8: OTEL Demo
        Write-Host "`n[STEP 3] OPENTELEMETRY DEMO" -ForegroundColor Magenta
        Write-Host "=============================" -ForegroundColor Magenta
        . "$deploymentModulesPath\Deploy-OTELDemo.ps1"
        $otelResult = Invoke-OTELDemoDeployment -ResourceGroupName $resourceGroupName -BaseName $BaseName -SkipOtelDemo:$SkipOtelDemo -DeploymentOutputs $script:deploymentOutputs -AppInsightsOutputs $script:appInsightsOutputs -AksOutputs $script:aksOutputs
        $script:otelOutputs = ConvertTo-Hashtable $otelResult
        Write-Host "✅ OpenTelemetry demo deployed successfully." -ForegroundColor Green
        
        # Final Summary
        Show-FinalSummary
        
        Write-Host "`n=== DEPLOYMENT COMPLETED SUCCESSFULLY ===" -ForegroundColor Green
        Write-Host "===========================================" -ForegroundColor Green
        
    } catch {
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
    } elseif ($script:otelOutputs -and $script:otelOutputs.portForwardCommand) {
        Write-Host "`nOpenTelemetry Demo Access (Port Forward):" -ForegroundColor Cyan
        Write-Host "Command: $($script:otelOutputs.portForwardCommand)" -ForegroundColor White
        Write-Host "Then access: http://localhost:8080/" -ForegroundColor White
    }
    
    Write-Host "`nMonitoring Integration:" -ForegroundColor Cyan
    Write-Host "✅ AKS Azure Monitor add-on automatically collects telemetry" -ForegroundColor White
    Write-Host "✅ View data in Azure Portal > Application Insights" -ForegroundColor White
    Write-Host "✅ The OTEL demo generates traces, metrics, and logs automatically" -ForegroundColor White
    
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
    $resourceStatus = Test-AllResourcesExist -BaseName $BaseName
    
    Write-Host "`nTo continue or retry deployment:" -ForegroundColor Cyan
    Write-Host "1. Fix any issues mentioned in the error above" -ForegroundColor White
    Write-Host "2. Re-run the script with -SkipIfExists `$true to skip existing resources" -ForegroundColor White
    Write-Host "3. Or manually delete failed resources and re-run without -SkipIfExists" -ForegroundColor White
}

# Main execution
Start-ModularDeployment
