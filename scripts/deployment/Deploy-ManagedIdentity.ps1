# User Assigned Managed Identity Deployment Script
# Deploys User Assigned Managed Identity (required by health model and investigation)

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-UserAssignedManagedIdentityDeployment function

# Import common functions
. "$PSScriptRoot\..\core\Common-Functions.ps1"

# Function to deploy User Assigned Managed Identity
function Invoke-UserAssignedManagedIdentityDeployment {
    param(
        [string]$BaseName,
        [string]$Region,
        [string]$ResourceGroupName,
        [switch]$SkipIfExists
    )
    
    $msiName = "$BaseName-MSI"
    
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
        $checkResult = az identity show --name $msiName --resource-group $ResourceGroupName --query "name" --output tsv 2>$null
        if ($LASTEXITCODE -eq 0 -and $checkResult -and $checkResult.Trim() -ne "") {
            $uamiExists = $true
            Write-Host "User Assigned Managed Identity '$msiName' found" -ForegroundColor Green
        }
        else {
            Write-Host "User Assigned Managed Identity '$msiName' not found (will create)" -ForegroundColor Gray
            $uamiExists = $false
        }
    }
    catch {
        Write-Host "User Assigned Managed Identity '$msiName' not found (will create)" -ForegroundColor Gray
        $uamiExists = $false
    }
    finally {
        # Restore error handling
        $ErrorActionPreference = $previousErrorAction
    }
    
    if ($SkipIfExists -and $uamiExists) {
        Write-Host "`n=== User Assigned Managed Identity Already Exists - Skipping Deployment ===" -ForegroundColor Green
        
        # Get existing identity properties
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
            return $uamiOutputs
        }
        catch {
            Write-Host "ERROR: Failed to retrieve existing User Assigned Managed Identity properties: $($_.Exception.Message)" -ForegroundColor Red
            return $false
        }
    }
    
    # Manual validation checkpoint
    Wait-ForManualValidation "Starting User Assigned Managed Identity Deployment" "About to deploy User Assigned Managed Identity."
    
    # Create parameters file for User Assigned Managed Identity deployment
    Write-Host "`n=== Creating User Assigned Managed Identity Parameters File ===" -ForegroundColor Cyan
    $uamiParametersFile = "modules\userAssignedManagedIdentity.parameters.json"
    
    $uamiParametersContent = @{
        '$schema'        = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
        'contentVersion' = '1.0.0.0'
        'parameters'     = @{
            'basename' = @{ 'value' = $BaseName }
            'region'   = @{ 'value' = $Region }
            'tags'     = @{ 
                'value' = @{
                    'environment' = 'demo'
                    'project'     = 'azmon-ignite'
                }
            }
        }
    } | ConvertTo-Json -Depth 4
    
    $uamiParametersContent | Out-File -FilePath $uamiParametersFile -Encoding UTF8
    Write-Host "User Assigned Managed Identity parameters file updated: $uamiParametersFile" -ForegroundColor Green
    
    # Deploy User Assigned Managed Identity
    Write-Host "`n=== Deploying User Assigned Managed Identity ===" -ForegroundColor Cyan
    $deploymentName = "$BaseName-managedidentity-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    $deployCommand = "az deployment group create --resource-group '$ResourceGroupName' --name '$deploymentName' --template-file 'modules\userAssignedManagedIdentity.bicep' --parameters '$uamiParametersFile' --output table"
    Write-Host "Command: $deployCommand" -ForegroundColor Gray
    
    $deploymentSucceeded = Invoke-ResilientDeployment $deployCommand $deploymentName "User Assigned Managed Identity" "resourcegroup" $ResourceGroupName
    
    if ($deploymentSucceeded) {
        Write-Host "`nUser Assigned Managed Identity deployment completed successfully!" -ForegroundColor Green
        
        # Get newly created resource
        try {
            $existingUami = az identity show --name $msiName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
            $uamiOutputs = @{
                managedIdentityId   = $existingUami.id 
                managedIdentityName = $existingUami.name
                clientId            = $existingUami.clientId
                principalId         = $existingUami.principalId
            }
            Write-Host "User Assigned Managed Identity retrieved successfully" -ForegroundColor Green
            Write-Host "   Managed Identity ID: $($uamiOutputs.managedIdentityId)" -ForegroundColor Gray
            
            Wait-ForManualValidation "User Assigned Managed Identity Deployed" "Verify User Assigned Managed Identity in the portal."
            return $uamiOutputs
        }
        catch {
            Write-Host "ERROR: Failed to retrieve User Assigned Managed Identity: $($_.Exception.Message)" -ForegroundColor Red
            return $false
        }
    }
    else {
        Write-Host "ERROR: User Assigned Managed Identity deployment failed!" -ForegroundColor Red
        return $false
    }
}