# Health Model Deployment Script
# Deploys Health Model

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-HealthModelDeployment function

# Import common functions
. "$PSScriptRoot\..\core\Common-Functions.ps1"

# Function to deploy Health Model
function Invoke-HealthModelDeployment {
    param(
        [string]$BaseName,
        [string]$ResourceGroupName,
    )
    
    $msiName = "$BaseName-MSI"
    $serviceGroupName = "$BaseName-SG"
    
    # Ensure resource group exists
    $rgExists = az group exists --name $ResourceGroupName --output tsv
    if ($rgExists -eq "false") {
        Write-Host "ERROR: Resource group '$ResourceGroupName' does not exist. This should have been created earlier." -ForegroundColor Red
        Write-Host "Creating resource group now..." -ForegroundColor Yellow
        az group create --name $ResourceGroupName --location $Region --output table
    }
    else {
        Write-Host "Resource group '$ResourceGroupName' exists." -ForegroundColor Green
    }
    
    # Check if User Assigned Managed Identity already exists
    Write-Host "Checking if User Assigned Managed Identity exists..." -ForegroundColor Gray
    $uamiExists = $false
    
    # Temporarily disable strict error handling for resource existence check
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "SilentlyContinue"
    
    try {
        $checkResult = az identity show --name $msiName --resource-group $ResourceGroupName --output json 2>$null
        if ($LASTEXITCODE -eq 0 -and $checkResult -and $checkResult -ne "null") {
            $uamiExists = $true
            Write-Host "User Assigned Managed Identity '$msiName' found" -ForegroundColor Green
        }
        else {
            Write-Host "User Assigned Managed Identity '$msiName' not found" -ForegroundColor Red
            $uamiExists = $false
            return $false
        }
    }
    catch {
        Write-Host "User Assigned Managed Identity '$msiName' not found" -ForegroundColor Red
        $uamiExists = $false
        return $false
    }
    finally {
        # Restore error handling
        $ErrorActionPreference = $previousErrorAction
    }
    
    if ($uamiExists) {
        Write-Host "`n=== Fetching Managed Identity properties ===" -ForegroundColor Green
        
        # Get existing managed identity properties
        try {
            $existingUami = az identity show --name $msiName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
            $uamiOutputs = @{
                managedIdentityId   = $existingUami.id 
                managedIdentityName = $existingUami.name
                clientId            = $existingUami.clientId
                principalId         = $existingUami.principalId
            }
            Write-Host "Successfully retrieved existing User Assigned Managed Identity properties" -ForegroundColor Green
            Write-Host "   Managed Identity ID: $($uamiOutputs.managedIdentityId)" -ForegroundColor Gray
        }
        catch {
            Write-Host "ERROR: Failed to retrieve existing User Assigned Managed Identity properties: $($_.Exception.Message)" -ForegroundColor Red
            return $false
        }
    }
    
    # Manual validation checkpoint
    Wait-ForManualValidation "Starting Health Model Deployment" "About to deploy Health Model to the resource group."
    
    # Create parameters file for Role Assignment deployment
    Write-Host "`n=== Creating Health Model Parameters File ===" -ForegroundColor Cyan
    $parametersFile = "modules\healthModel.parameters.json"
    
    $parametersContent = @{
        '$schema'        = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
        'contentVersion' = '1.0.0.0'
        'parameters'     = @{
            'baseName'                  = @{ 'value' = $BaseName }
            'managedIdentityResourceId' = @{ 'value' = $uamiOutputs.managedIdentityId }
            'serviceGroupName'          = @{ 'value' = $serviceGroupName }
            'tags'                      = @{ 
                'value' = @{
                    'environment' = 'demo'
                    'project'     = 'azmon-ignite'
                }
            }
        }
    } | ConvertTo-Json -Depth 4
    
    $parametersContent | Out-File -FilePath $parametersFile -Encoding UTF8
    Write-Host "Health Model parameters file updated: $parametersFile" -ForegroundColor Green
    
    # Deploy Health Model
    Write-Host "`n=== Deploying Health Model ===" -ForegroundColor Cyan
    $deploymentName = "$BaseName-healthmodel-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    # $deployCommand = "az deployment group create --resource-group '$ResourceGroupName' --name '$deploymentName' --template-file 'modules\healthModel.bicep' --parameters '$parametersFile' --output table"
    $deployCommand = "New-AzResourceGroupDeployment -ResourceGroupName 'DemoApp-rg' -Name '$deploymentName' -TemplateFile 'modules\healthModel.bicep' -TemplateParameterFile '$parametersFile'"
    Write-Host "Command: $deployCommand" -ForegroundColor Gray
    
    $deploymentSucceeded = Invoke-ResilientDeployment $deployCommand $deploymentName "Health Model" "resourcegroup" $ResourceGroupName
    
    if ($deploymentSucceeded) {
        Write-Host "`nHealth Model deployment completed successfully!" -ForegroundColor Green
    }
    else {
        Write-Host "ERROR: Health Model deployment failed!" -ForegroundColor Red
    }
}