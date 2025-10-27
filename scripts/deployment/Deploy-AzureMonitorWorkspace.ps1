# Azure Monitor Workspace Deployment Script
# Deploys Azure Monitor workspace for Prometheus metrics

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-AzureMonitorWorkspaceDeployment function

# Import common functions
. "$PSScriptRoot\..\core\Common-Functions.ps1"

# Function to deploy Azure Monitor Workspace
function Invoke-AzureMonitorWorkspaceDeployment {
    param(
        [string]$BaseName,
        [string]$Region,
        [string]$ResourceGroupName,
        [switch]$SkipIfExists
    )
    
    $azureMonitorWorkspaceName = "$BaseName-CI-AMW"
    
    # Check if Azure Monitor Workspace already exists
    Write-Host "Checking if Azure Monitor workspace exists..." -ForegroundColor Gray
    $amwExists = $false
    
    # Temporarily disable strict error handling for resource existence check
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "SilentlyContinue"
    
    try {
        $checkResult = az monitor account show --name $azureMonitorWorkspaceName --resource-group $ResourceGroupName --output json 2>$null
        if ($LASTEXITCODE -eq 0 -and $checkResult -and $checkResult -ne "null") {
            $amwExists = $true
            Write-Host "Azure Monitor workspace '$azureMonitorWorkspaceName' found" -ForegroundColor Green
        } else {
            Write-Host "Azure Monitor workspace '$azureMonitorWorkspaceName' not found (will create)" -ForegroundColor Gray
            $amwExists = $false
        }
    } catch {
        Write-Host "Azure Monitor workspace '$azureMonitorWorkspaceName' not found (will create)" -ForegroundColor Gray
        $amwExists = $false
    } finally {
        # Restore error handling
        $ErrorActionPreference = $previousErrorAction
    }
    
    if ($SkipIfExists -and $amwExists) {
        Write-Host "`n=== Azure Monitor Workspace Already Exists - Skipping Deployment ===" -ForegroundColor Green
        
        # Get existing workspace properties
        try {
            $existingAmw = az monitor account show --name $azureMonitorWorkspaceName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
            $azureMonitorWorkspaceOutputs = @{
                workspaceId = @{ value = $existingAmw.id }
                workspaceName = @{ value = $existingAmw.name }
                queryEndpoint = @{ value = $existingAmw.metrics.prometheusQueryEndpoint }
            }
            Write-Host "Successfully retrieved existing Azure Monitor Workspace properties" -ForegroundColor Green
            Write-Host "   Workspace ID: $($azureMonitorWorkspaceOutputs.workspaceId.value)" -ForegroundColor Gray
            return $azureMonitorWorkspaceOutputs
        } catch {
            Write-Host "ERROR: Failed to retrieve existing Azure Monitor Workspace properties: $($_.Exception.Message)" -ForegroundColor Red
            exit 1
        }
    }
    
    # Manual validation checkpoint
    Wait-ForManualValidation "Starting Azure Monitor Workspace Deployment" "About to deploy Azure Monitor Workspace for Prometheus metrics."
    
    # Create parameters file for Azure Monitor Workspace deployment
    Write-Host "`n=== Creating Azure Monitor Workspace Parameters File ===" -ForegroundColor Cyan
    $amwParametersFile = "modules\azuremonitorworkspace.parameters.json"
    
    $amwParametersContent = @{
        '$schema' = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
        'contentVersion' = '1.0.0.0'
        'parameters' = @{
            'basename' = @{ 'value' = $BaseName }
            'region' = @{ 'value' = $Region }
            'tags' = @{ 
                'value' = @{
                    'environment' = 'demo'
                    'project' = 'azmon-ignite'
                }
            }
        }
    } | ConvertTo-Json -Depth 4
    
    $amwParametersContent | Out-File -FilePath $amwParametersFile -Encoding UTF8
    Write-Host "Azure Monitor Workspace parameters file updated: $amwParametersFile" -ForegroundColor Green
    
    # Deploy Azure Monitor Workspace
    Write-Host "`n=== Deploying Azure Monitor Workspace ===" -ForegroundColor Cyan
    $deploymentName = "$BaseName-azuremonitorworkspace-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    $deployCommand = "az deployment group create --resource-group '$ResourceGroupName' --name '$deploymentName' --template-file 'modules\azuremonitorworkspace.bicep' --parameters '$amwParametersFile' --output table"
    Write-Host "Command: $deployCommand" -ForegroundColor Gray
    
    $deploymentSucceeded = Invoke-ResilientDeployment $deployCommand $deploymentName "Azure Monitor Workspace" "resourcegroup" $ResourceGroupName
    
    if ($deploymentSucceeded) {
        Write-Host "`nAzure Monitor Workspace deployment completed successfully!" -ForegroundColor Green
        
        # Get deployment outputs
        try {
            $azureMonitorWorkspaceOutputs = az deployment group show --resource-group $ResourceGroupName --name $deploymentName --query "properties.outputs" --output json | ConvertFrom-Json
            Write-Host "Azure Monitor Workspace deployment outputs retrieved successfully" -ForegroundColor Green
            Write-Host "   Workspace ID: $($azureMonitorWorkspaceOutputs.workspaceId.value)" -ForegroundColor Gray
            
            Wait-ForManualValidation "Azure Monitor Workspace Deployed" "Verify Azure Monitor Workspace in the portal."
            return $azureMonitorWorkspaceOutputs
        } catch {
            Write-Host "ERROR: Failed to retrieve Azure Monitor Workspace deployment outputs: $($_.Exception.Message)" -ForegroundColor Red
            exit 1
        }
    } else {
        Write-Host "ERROR: Azure Monitor Workspace deployment failed!" -ForegroundColor Red
        exit 1
    }
}

