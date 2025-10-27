# Deploy-ApplicationInsights.ps1
# Deploys Application Insights with Azure Monitor Workspace integration

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-ApplicationInsightsDeployment function

# Import common functions
$commonFunctionsPath = Join-Path $PSScriptRoot "..\core\Common-Functions.ps1"
if (Test-Path $commonFunctionsPath) {
    . $commonFunctionsPath
} else {
    throw "Common-Functions.ps1 not found at: $commonFunctionsPath"
}

# Function to deploy Application Insights
function Invoke-ApplicationInsightsDeployment {
    param(
        [string]$BaseName,
        [string]$Region,
        [string]$ResourceGroupName,
        [switch]$SkipIfExists,
        [hashtable]$LogAnalyticsOutputs = @{},
        [hashtable]$AzureMonitorWorkspaceOutputs = @{},
        [bool]$ManualValidation = $true
    )
    
    # Check if Application Insights already exists
    Write-Host "Checking if Application Insights exists..." -ForegroundColor Gray
    $aiExists = Test-AppInsightsExists -BaseName $BaseName -ResourceGroupName $ResourceGroupName
    
    if ($SkipIfExists -and $aiExists) {
        Write-Host "Application Insights already exists and SkipIfExists is enabled. Retrieving existing properties..." -ForegroundColor Yellow
        $existingProperties = Get-ExistingAppInsightsProperties -BaseName $BaseName -ResourceGroupName $ResourceGroupName -Region $Region
        return $existingProperties
    }
    
    # Manual validation checkpoint
    if ($ManualValidation) {
        Wait-ForManualValidation "Starting Application Insights Deployment" "About to deploy Application Insights with Azure Monitor Workspace integration for OTLP support."
    }
    
    # Create parameters file for Application Insights deployment
    Write-Host "`n=== Creating Application Insights Parameters File ===" -ForegroundColor Cyan
    $appInsightsParametersFile = "modules\applicationinsights.parameters.json"
    
    # For this deployment, we'll always use managed workspaces
    # This forces Application Insights to create its own managed Log Analytics and Azure Monitor workspaces
    Write-Host "Using managed workspaces for Application Insights (automatic workspace creation)" -ForegroundColor Cyan
    
    $appInsightsParametersContent = @{
        '$schema' = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
        'contentVersion' = '1.0.0.0'
        'parameters' = @{
            'location' = @{ value = $Region }
            'applicationInsightsName' = @{ value = "$BaseName-ai" }
            'tags' = @{ 
                value = @{
                    'Project' = 'AzMon-Ignite-Demo'
                    'Environment' = 'Demo'
                    'Component' = 'Application-Insights'
                }
            }
        }
    } | ConvertTo-Json -Depth 4
    
    $appInsightsParametersContent | Out-File -FilePath $appInsightsParametersFile -Encoding UTF8
    Write-Host "Application Insights parameters file updated: $appInsightsParametersFile" -ForegroundColor Green
    
    # Deploy Application Insights
    Write-Host "`n=== Deploying Application Insights ===" -ForegroundColor Cyan
    $deploymentName = "$BaseName-applicationinsights-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    $deployCommand = "az deployment group create --resource-group '$ResourceGroupName' --name '$deploymentName' --template-file 'modules\applicationinsights.bicep' --parameters '$appInsightsParametersFile' --output table"
    Write-Host "Command: $deployCommand" -ForegroundColor Gray
    
    $deploymentSucceeded = Invoke-ResilientDeployment $deployCommand $deploymentName "Application Insights" "resourcegroup" $ResourceGroupName
    
    if ($deploymentSucceeded) {
        # Get Application Insights deployment outputs
        Write-Host "`n=== Retrieving Application Insights Deployment Outputs ===" -ForegroundColor Cyan
        try {
            $deploymentOutputsJson = az deployment group show --resource-group $ResourceGroupName --name $deploymentName --query "properties.outputs" --output json
            $script:appInsightsOutputs = $deploymentOutputsJson | ConvertFrom-Json
            Write-Host "Application Insights deployment outputs retrieved successfully" -ForegroundColor Green
        } catch {
            Write-Host "WARNING: Could not retrieve Application Insights deployment outputs: $($_.Exception.Message)" -ForegroundColor Yellow
            Write-Host "Attempting to get outputs from existing resource..." -ForegroundColor Yellow
            Get-ExistingAppInsightsProperties -BaseName $BaseName -ResourceGroupName $ResourceGroupName -Region $Region
        }
        
        if ($ManualValidation) {
            Wait-ForManualValidation "Application Insights Deployed" "Verify Application Insights in the portal. Check that OTLP endpoints are available."
        }
    } else {
        Write-Host "ERROR: Application Insights deployment failed!" -ForegroundColor Red
        throw "Application Insights deployment failed"
    }
    
    return $script:appInsightsOutputs
}

# Function to test if Application Insights exists
function Test-AppInsightsExists {
    param(
        [string]$BaseName,
        [string]$ResourceGroupName
    )
    
    $applicationInsightsName = "$BaseName-ai"
    
    Write-Host "Debug: Checking if App Insights exists..." -ForegroundColor Gray
    Write-Host "Debug: Resource Group = '$ResourceGroupName'" -ForegroundColor Gray
    Write-Host "Debug: App Insights Name = '$applicationInsightsName'" -ForegroundColor Gray
    
    # First check if resource group exists
    $rgExists = az group show --name $ResourceGroupName --query "name" --output tsv 2>$null
    Write-Host "Debug: Resource Group exists = '$rgExists'" -ForegroundColor Gray
    if (-not $rgExists) {
        Write-Host "Debug: Resource Group not found, returning false" -ForegroundColor Gray
        return $false
    }
    
    # Store original error action preference
    $originalErrorActionPreference = $ErrorActionPreference
    $ErrorActionPreference = "SilentlyContinue"
    
    try {
        # Use Azure CLI to check if Application Insights exists (no API version needed for existence check)
        Write-Host "Debug: Checking Application Insights via Azure CLI..." -ForegroundColor Gray
        $env:AZURE_CORE_ONLY_SHOW_ERRORS = "true"
        
        $checkResult = az monitor app-insights component show --app $applicationInsightsName --resource-group $ResourceGroupName --query "name" --output tsv 2>$null
        
        Write-Host "Debug: Azure CLI exit code = '$LASTEXITCODE'" -ForegroundColor Gray
        Write-Host "Debug: Check result = '$checkResult'" -ForegroundColor Gray
        
        if ($LASTEXITCODE -eq 0 -and $checkResult -and $checkResult.Trim() -ne "") {
            Write-Host "Application Insights '$applicationInsightsName' found in resource group '$ResourceGroupName'" -ForegroundColor Green
            $env:AZURE_CORE_ONLY_SHOW_ERRORS = $null
            $ErrorActionPreference = $originalErrorActionPreference
            return $true
        } else {
            Write-Host "Application Insights '$applicationInsightsName' not found in resource group '$ResourceGroupName'" -ForegroundColor Yellow
            $env:AZURE_CORE_ONLY_SHOW_ERRORS = $null
            $ErrorActionPreference = $originalErrorActionPreference
            return $false
        }
        
    } catch {
        Write-Host "Error checking Application Insights existence: $($_.Exception.Message)" -ForegroundColor Yellow
        Write-Host "Assuming Application Insights does not exist" -ForegroundColor Yellow
        return $false
    } finally {
        # Restore original settings
        $env:AZURE_CORE_ONLY_SHOW_ERRORS = $null
        $ErrorActionPreference = $originalErrorActionPreference
    }
}

# Function to get existing Application Insights properties
function Get-ExistingAppInsightsProperties {
    param(
        [string]$BaseName,
        [string]$ResourceGroupName,
        [string]$Region
    )
    
    $applicationInsightsName = "$BaseName-ai"
    
    Write-Host "Retrieving existing Application Insights properties..." -ForegroundColor Cyan
    
    try {
        # Use Azure REST API with preview API version to get Application Insights details including OTLP endpoints
        Write-Host "Getting Application Insights details via Azure REST API (using 2025-01-23-preview API)..." -ForegroundColor Gray
        
        # First get the resource ID using standard Azure CLI
        $aiResourceId = az monitor app-insights component show --app $applicationInsightsName --resource-group $ResourceGroupName --query "id" --output tsv 2>$null
        
        if (-not $aiResourceId -or $LASTEXITCODE -ne 0) {
            throw "Could not retrieve Application Insights resource ID"
        }
        
        Write-Host "Debug: Application Insights Resource ID: $aiResourceId" -ForegroundColor Gray
        
        # Use Azure REST API to get details with preview API version
        $aiDetailsJson = az rest --method GET --url "$aiResourceId" --url-parameters "api-version=2025-01-23-preview" --output json
        
        if (-not $aiDetailsJson) {
            throw "Could not retrieve Application Insights details"
        }
        
        Write-Host "Debug: Raw Application Insights response received" -ForegroundColor Gray
        
        $aiDetails = $aiDetailsJson | ConvertFrom-Json
        
        if (-not $aiDetails) {
            throw "Could not parse Application Insights JSON response"
        }
        
        Write-Host "Debug: Application Insights JSON parsed successfully" -ForegroundColor Gray
        $memberNames = ($aiDetails | Get-Member -MemberType NoteProperty | Select-Object -ExpandProperty Name) -join ', '
        Write-Host "Debug: Available properties in response: $memberNames" -ForegroundColor Gray
        
        $properties = $aiDetails.properties
        
        if (-not $properties) {
            Write-Host "Debug: No 'properties' object found in response. Checking for direct properties..." -ForegroundColor Yellow
            
            # Try to extract properties directly from the root object
            $instrumentationKey = $aiDetails.InstrumentationKey
            $appId = $aiDetails.AppId
            $workspaceId = $aiDetails.WorkspaceResourceId
            $azureMonitorWorkspaceId = $aiDetails.AzureMonitorWorkspaceResourceId
            
            if (-not $instrumentationKey -and -not $appId) {
                Write-Host "Debug: Full Application Insights response structure:" -ForegroundColor Gray
                $aiDetails | ConvertTo-Json -Depth 5 | Write-Host -ForegroundColor Gray
                throw "No valid Application Insights properties found in response"
            }
        } else {
            Write-Host "Debug: Properties object found, extracting values..." -ForegroundColor Gray
            
            # Extract properties from the properties object
            $workspaceId = $properties.WorkspaceResourceId
            $azureMonitorWorkspaceId = $properties.AzureMonitorWorkspaceResourceId
            $dataCollectionRuleId = $properties.DataCollectionRuleResourceId
            $otlpMetricsEndpoint = $properties.OTLPMetricsEndpoint
            $otlpLogsEndpoint = $properties.OTLPLogsEndpoint
            $otlpTracesEndpoint = $properties.OTLPTracesEndpoint
            $instrumentationKey = $properties.InstrumentationKey
            $appId = $properties.AppId
        }
        
        # Verify that OTLP endpoints are present - these are required for modern Application Insights
        if ([string]::IsNullOrEmpty($otlpMetricsEndpoint) -or [string]::IsNullOrEmpty($otlpLogsEndpoint) -or [string]::IsNullOrEmpty($otlpTracesEndpoint)) {
            Write-Host "ERROR: OTLP endpoints not found in Application Insights resource!" -ForegroundColor Red
            Write-Host "This indicates the Application Insights resource was created with an older API version." -ForegroundColor Red
            Write-Host "Modern OpenTelemetry support requires OTLP endpoints to be present." -ForegroundColor Red
            Write-Host "" -ForegroundColor Red
            Write-Host "Full Application Insights response:" -ForegroundColor Red
            $aiDetails | ConvertTo-Json -Depth 10 | Write-Host -ForegroundColor Gray
            Write-Host "" -ForegroundColor Red
            Write-Host "Please delete and recreate the Application Insights resource with the latest API version," -ForegroundColor Red
            Write-Host "or deploy a new Application Insights resource using the deployment script." -ForegroundColor Red
            throw "Application Insights resource lacks required OTLP endpoints - created with older API version"
        }
        
        # Create outputs object with all properties
        $script:appInsightsOutputs = @{
            resourceGroupName = @{ value = $ResourceGroupName }
            applicationInsightsName = @{ value = $applicationInsightsName }
            applicationInsightsId = @{ value = if ($aiDetails.id) { $aiDetails.id } else { "" } }
            instrumentationKey = @{ value = if ($instrumentationKey) { $instrumentationKey } else { "" } }
            appId = @{ value = if ($appId) { $appId } else { "" } }
            logAnalyticsWorkspaceId = @{ value = if ($workspaceId) { $workspaceId } else { "" } }
            azureMonitorWorkspaceId = @{ value = if ($azureMonitorWorkspaceId) { $azureMonitorWorkspaceId } else { "" } }
            dataCollectionRuleResourceId = @{ value = if ($dataCollectionRuleId) { $dataCollectionRuleId } else { "" } }
            otlpMetricsEndpoint = @{ value = $otlpMetricsEndpoint }
            otlpLogsEndpoint = @{ value = $otlpLogsEndpoint }
            otlpTracesEndpoint = @{ value = $otlpTracesEndpoint }
        }
        
        Write-Host "Successfully retrieved existing Application Insights properties" -ForegroundColor Green
        Write-Host "   Resource Group: $ResourceGroupName" -ForegroundColor Gray
        Write-Host "   Application Insights: $applicationInsightsName" -ForegroundColor Gray
        Write-Host "   Application Insights ID: $($aiDetails.id)" -ForegroundColor Gray
        Write-Host "   Instrumentation Key: $(if ($instrumentationKey) { $instrumentationKey.Substring(0, [Math]::Min(8, $instrumentationKey.Length)) + '...' } else { 'Not found' })" -ForegroundColor Gray
        Write-Host "   App ID: $(if ($appId) { $appId } else { 'Not found' })" -ForegroundColor Gray
        Write-Host "   Log Analytics Workspace: $(if ($workspaceId) { $workspaceId } else { 'Not found' })" -ForegroundColor Gray
        Write-Host "   Azure Monitor Workspace: $(if ($azureMonitorWorkspaceId) { $azureMonitorWorkspaceId } else { 'Not found' })" -ForegroundColor Gray
        Write-Host "   Data Collection Rule: $(if ($dataCollectionRuleId) { $dataCollectionRuleId } else { 'Not found' })" -ForegroundColor Gray
        Write-Host "   OTLP Metrics Endpoint: $otlpMetricsEndpoint" -ForegroundColor Gray
        Write-Host "   OTLP Logs Endpoint: $otlpLogsEndpoint" -ForegroundColor Gray
        Write-Host "   OTLP Traces Endpoint: $otlpTracesEndpoint" -ForegroundColor Gray
        
        # Verify that we have the essential properties
        if ([string]::IsNullOrEmpty($instrumentationKey) -and [string]::IsNullOrEmpty($appId)) {
            Write-Host "WARNING: Neither Instrumentation Key nor App ID found - this may not be a valid Application Insights resource" -ForegroundColor Yellow
        }
        
        if ([string]::IsNullOrEmpty($workspaceId)) {
            Write-Host "WARNING: Log Analytics workspace ID is empty - AKS deployment may use managed workspace instead" -ForegroundColor Yellow
        }
        
        if ([string]::IsNullOrEmpty($azureMonitorWorkspaceId)) {
            Write-Host "WARNING: Azure Monitor workspace ID is empty - some monitoring features may not work optimally" -ForegroundColor Yellow
        }
        
        return $script:appInsightsOutputs
        
    } catch {
        Write-Host "ERROR: Could not retrieve existing Application Insights properties: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "This may indicate the Application Insights resource doesn't exist or you don't have permissions." -ForegroundColor Yellow
        
        # Create minimal fallback outputs
        $script:appInsightsOutputs = @{
            resourceGroupName = @{ value = $ResourceGroupName }
            applicationInsightsName = @{ value = $applicationInsightsName }
            applicationInsightsId = @{ value = "" }
            instrumentationKey = @{ value = "" }
            appId = @{ value = "" }
            logAnalyticsWorkspaceId = @{ value = "" }
            azureMonitorWorkspaceId = @{ value = "" }
            dataCollectionRuleResourceId = @{ value = "" }
            otlpMetricsEndpoint = @{ value = "" }
            otlpLogsEndpoint = @{ value = "" }
            otlpTracesEndpoint = @{ value = "" }
        }
        
        throw "Failed to retrieve Application Insights properties"
    }
}

