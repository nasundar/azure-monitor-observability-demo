# Deploy-Grafana.ps1
# Deploys Azure Managed Grafana with Azure Monitor Workspace integration

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-GrafanaDeployment function

# Import common functions
$commonFunctionsPath = Join-Path $PSScriptRoot "..\core\Common-Functions.ps1"
if (Test-Path $commonFunctionsPath) {
    . $commonFunctionsPath
} else {
    throw "Common-Functions.ps1 not found at: $commonFunctionsPath"
}

# Function to deploy Grafana
function Invoke-GrafanaDeployment {
    param(
        [string]$BaseName,
        [string]$Region,
        [string]$ResourceGroupName,
        [switch]$SkipIfExists,
        [hashtable]$AzureMonitorWorkspaceOutputs = @{},
        [hashtable]$AppInsightsOutputs = @{},
        [bool]$ManualValidation = $true,
        [string]$AksSystemAssignedPrincipalId = ""
    )
    
    # Check if Grafana already exists
    Write-Host "Checking if Grafana exists..." -ForegroundColor Gray
    $grafanaExists = Test-GrafanaExists -BaseName $BaseName -ResourceGroupName $ResourceGroupName
    
    if ($SkipIfExists -and $grafanaExists) {
        Write-Host "Grafana already exists and SkipIfExists is enabled. Retrieving existing properties..." -ForegroundColor Yellow
        Get-ExistingGrafanaProperties -BaseName $BaseName -ResourceGroupName $ResourceGroupName -Region $Region
        return $script:grafanaOutputs
    }
    
    # Manual validation checkpoint
    if ($ManualValidation) {
        Wait-ForManualValidation "Starting Grafana Deployment" "About to deploy Azure Managed Grafana integrated with both Azure Monitor Workspaces (CI and AI)."
    }

    Write-Host "`n=== Deploying Azure Managed Grafana ===" -ForegroundColor Cyan
    $grafanaParametersFile = "modules\grafana.parameters.json"
    
    # Create parameters for Grafana deployment with correct parameter names
    $azureMonitorWorkspaceResourceIds = @()
    
    # Add CI Azure Monitor Workspace ID
    if ($AzureMonitorWorkspaceOutputs -and $AzureMonitorWorkspaceOutputs.workspaceId -and $AzureMonitorWorkspaceOutputs.workspaceId.value) {
        $azureMonitorWorkspaceResourceIds += $AzureMonitorWorkspaceOutputs.workspaceId.value
        Write-Host "Added CI Azure Monitor Workspace: $($AzureMonitorWorkspaceOutputs.workspaceId.value)" -ForegroundColor Gray
    }
    
    # Add AI Azure Monitor Workspace ID
    if ($AppInsightsOutputs -and $AppInsightsOutputs.azureMonitorWorkspaceId -and $AppInsightsOutputs.azureMonitorWorkspaceId.value) {
        $azureMonitorWorkspaceResourceIds += $AppInsightsOutputs.azureMonitorWorkspaceId.value
        Write-Host "Added AI Azure Monitor Workspace: $($AppInsightsOutputs.azureMonitorWorkspaceId.value)" -ForegroundColor Gray
    }
    
    if ($azureMonitorWorkspaceResourceIds.Count -eq 0) {
        Write-Host "WARNING: No Azure Monitor Workspace IDs found. Grafana will be deployed without workspace integration." -ForegroundColor Yellow
    }
    
    $grafanaParametersContent = @{
        '$schema' = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
        'contentVersion' = '1.0.0.0'
        'parameters' = @{
            'basename' = @{ value = $BaseName }
            'region' = @{ value = $Region }
            'azureMonitorWorkspaceResourceIds' = @{ value = $azureMonitorWorkspaceResourceIds }
            'aksSystemAssignedPrincipalId' = @{ value = $AksSystemAssignedPrincipalId }
            'tags' = @{ 
                value = @{
                    'Project' = 'AzMon-Ignite-Demo'
                    'Environment' = 'Demo'
                    'Component' = 'Grafana'
                }
            }
        }
    } | ConvertTo-Json -Depth 4
    
    $grafanaParametersContent | Out-File -FilePath $grafanaParametersFile -Encoding UTF8
    Write-Host "Grafana parameters file updated: $grafanaParametersFile" -ForegroundColor Green
    
    # Validate Grafana deployment
    Write-Host "`n=== Validating Grafana Deployment ===" -ForegroundColor Cyan
    $grafanaTemplateFile = "modules\grafana.bicep"
    Write-Host "Using template: $grafanaTemplateFile (with dual Azure Monitor Workspace integration)" -ForegroundColor Gray
    
    $grafanaValidationResult = az deployment group validate --resource-group $ResourceGroupName --template-file $grafanaTemplateFile --parameters $grafanaParametersFile --output json | ConvertFrom-Json
    
    if ($grafanaValidationResult.error) {
        Write-Host "ERROR: Grafana deployment validation failed:" -ForegroundColor Red
        Write-Host $grafanaValidationResult.error.message -ForegroundColor Red
        throw "Grafana validation failed"
    } else {
        Write-Host "Grafana deployment validation passed!" -ForegroundColor Green
    }
    
    # Deploy Grafana
    $grafanaDeploymentName = "$BaseName-grafana-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    Write-Host "Grafana deployment name: $grafanaDeploymentName" -ForegroundColor Yellow
    Write-Host "This may take 5-10 minutes..." -ForegroundColor Yellow
    
    $grafanaDeployCommand = "az deployment group create --resource-group '$ResourceGroupName' --name '$grafanaDeploymentName' --template-file '$grafanaTemplateFile' --parameters '$grafanaParametersFile' --output table"
    Write-Host "Command: $grafanaDeployCommand" -ForegroundColor Gray
    
    # Use resilient deployment function for Grafana
    $grafanaDeploymentSucceeded = Invoke-ResilientDeployment $grafanaDeployCommand $grafanaDeploymentName "Grafana" "resourcegroup" $ResourceGroupName
    
    if ($grafanaDeploymentSucceeded) {
        Write-Host "`nGrafana deployment completed successfully!" -ForegroundColor Green
        
        # Get Grafana deployment outputs
        Write-Host "`n=== Retrieving Grafana Deployment Outputs ===" -ForegroundColor Cyan
        try {
            $deploymentOutputsJson = az deployment group show --resource-group $ResourceGroupName --name $grafanaDeploymentName --query "properties.outputs" --output json
            $script:grafanaOutputs = $deploymentOutputsJson | ConvertFrom-Json
            Write-Host "Grafana deployment outputs retrieved successfully" -ForegroundColor Green
            Write-Host "   Integrated with Azure Monitor Workspaces: $($azureMonitorWorkspaceResourceIds.Count) workspace(s)" -ForegroundColor Gray
        } catch {
            Write-Host "WARNING: Could not retrieve Grafana deployment outputs: $($_.Exception.Message)" -ForegroundColor Yellow
            # Create minimal outputs
            $script:grafanaOutputs = @{
                grafanaName = @{ value = "$BaseName-grafana" }
                resourceGroupName = @{ value = $ResourceGroupName }
            }
        }
        
        if ($ManualValidation) {
            Wait-ForManualValidation "Grafana Deployed" "Verify Grafana in the portal. Check that workspace integration is working."
        }
        
        return $script:grafanaOutputs
    } else {
        Write-Host "ERROR: Grafana deployment failed!" -ForegroundColor Red
        throw "Grafana deployment failed"
    }
}

# Function to test if Grafana exists
function Test-GrafanaExists {
    param(
        [string]$BaseName,
        [string]$ResourceGroupName
    )
    
    # Grafana name calculation (matching the Bicep template logic)
    $maxGrafanaNameLength = 23
    $grafanaSuffix = '-grafana'
    $maxBasenameLength = $maxGrafanaNameLength - $grafanaSuffix.Length
    $truncatedBasename = if ($BaseName.Length -gt $maxBasenameLength) { $BaseName.Substring(0, $maxBasenameLength) } else { $BaseName }
    $grafanaName = "$truncatedBasename$grafanaSuffix"
    
    Write-Host "Debug: Checking if Grafana exists..." -ForegroundColor Gray
    Write-Host "Debug: Resource Group = '$ResourceGroupName'" -ForegroundColor Gray
    Write-Host "Debug: Grafana Name = '$grafanaName'" -ForegroundColor Gray
    
    try {
        $rgExists = az group show --name $ResourceGroupName --query "name" --output tsv 2>$null
        if (-not $rgExists) {
            Write-Host "Debug: Resource Group not found, returning false" -ForegroundColor Gray
            return $false
        }
        
        $grafanaExists = az grafana show --name $grafanaName --resource-group $ResourceGroupName --query "name" --output tsv 2>$null
        
        if ($LASTEXITCODE -eq 0 -and $grafanaExists -and $grafanaExists.Trim() -ne "") {
            Write-Host "Grafana '$grafanaName' found in resource group '$ResourceGroupName'" -ForegroundColor Green
            return $true
        } else {
            Write-Host "Grafana '$grafanaName' not found in resource group '$ResourceGroupName'" -ForegroundColor Yellow
            return $false
        }
    } catch {
        Write-Host "Error checking Grafana existence: $($_.Exception.Message)" -ForegroundColor Yellow
        return $false
    }
}

# Function to get existing Grafana properties
function Get-ExistingGrafanaProperties {
    param(
        [string]$BaseName,
        [string]$ResourceGroupName,
        [string]$Region
    )
    
    # Grafana name calculation (matching the Bicep template logic)
    $maxGrafanaNameLength = 23
    $grafanaSuffix = '-grafana'
    $maxBasenameLength = $maxGrafanaNameLength - $grafanaSuffix.Length
    $truncatedBasename = if ($BaseName.Length -gt $maxBasenameLength) { $BaseName.Substring(0, $maxBasenameLength) } else { $BaseName }
    $grafanaName = "$truncatedBasename$grafanaSuffix"
    
    Write-Host "Retrieving existing Grafana properties..." -ForegroundColor Cyan
    
    try {
        # Get Grafana details
        $grafanaDetails = az grafana show --name $grafanaName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
        
        # Create outputs object
        $script:grafanaOutputs = @{
            resourceGroupName = @{ value = $ResourceGroupName }
            grafanaName = @{ value = $grafanaName }
            grafanaEndpoint = @{ value = $grafanaDetails.properties.endpoint }
        }
        
        Write-Host "Successfully retrieved existing Grafana properties" -ForegroundColor Green
        Write-Host "   Grafana Name: $grafanaName" -ForegroundColor Gray
        Write-Host "   Endpoint: $($grafanaDetails.properties.endpoint)" -ForegroundColor Gray
        
    } catch {
        Write-Host "WARNING: Could not retrieve existing Grafana properties: $($_.Exception.Message)" -ForegroundColor Yellow
        # Create minimal outputs
        $script:grafanaOutputs = @{
            resourceGroupName = @{ value = $ResourceGroupName }
            grafanaName = @{ value = $grafanaName }
            grafanaEndpoint = @{ value = "" }
        }
    }
}
