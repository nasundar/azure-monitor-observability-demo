# Service Group Deployment Script
# Deploys Service Group at the tenant level

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-ServiceGroupDeployment function

# Import common functions
. "$PSScriptRoot\..\core\Common-Functions.ps1"

# Function to deploy Service Group
function Invoke-ServiceGroupDeployment {
    param(
        [string]$BaseName,
        [string]$Region
    )
    
    $sgName = "$BaseName-SG"
    
    # Service Group does not support Azure PS or Azure CLI currently. Bicep deployment is idempotent so we can run it multiple times.
    
    # Manual validation checkpoint
    Wait-ForManualValidation "Starting Service Group Deployment" "About to deploy Service Group to the resource group."
    
    # Create parameters file for Service Group deployment
    Write-Host "`n=== Creating Service Group Parameters File ===" -ForegroundColor Cyan
    $parametersFile = "modules\serviceGroup.parameters.json"
    
    $parametersContent = @{
        '$schema'        = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
        'contentVersion' = '1.0.0.0'
        'parameters'     = @{
            'name' = @{ 'value' = $sgName }
        }
    } | ConvertTo-Json -Depth 4
    
    $parametersContent | Out-File -FilePath $parametersFile -Encoding UTF8
    Write-Host "Service Group parameters file updated: $parametersFile" -ForegroundColor Green
    
    # Deploy Service Group
    Write-Host "`n=== Deploying Service Group ===" -ForegroundColor Cyan
    $deploymentName = "$BaseName-servicegroup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    $deployCommand = "az deployment sub create --name '$deploymentName' --location $Region --template-file 'modules\serviceGroup.bicep' --parameters '$parametersFile' --output table"
    Write-Host "Command: $deployCommand" -ForegroundColor Gray
    
    $deploymentSucceeded = Invoke-ResilientDeployment $deployCommand $deploymentName "Service Group" "subscription"
    
    if ($deploymentSucceeded) {
        Write-Host "`nService Group deployment completed successfully!" -ForegroundColor Green
    }
    else {
        Write-Host "ERROR: Service Group deployment failed!" -ForegroundColor Red
    }
}