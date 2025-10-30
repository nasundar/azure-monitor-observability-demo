# Role Assignment Deployment Script
# Deploys Role Assignment to give Managed Identity Monitoring Reader on the resource group

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-RoleAssignmentDeployment function

# Import common functions
. "$PSScriptRoot\..\core\Common-Functions.ps1"

# Function to deploy Role Assignment
function Invoke-RoleAssignmentDeployment {
    param(
        [string]$BaseName,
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

    # Get resource group id
    $existingRg = az group show --name $ResourceGroupName --output json | ConvertFrom-Json
    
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
        } else {
            Write-Host "User Assigned Managed Identity '$msiName' not found" -ForegroundColor Red
            $uamiExists = $false
            return $false
        }
    } catch {
        Write-Host "User Assigned Managed Identity '$msiName' not found" -ForegroundColor Red
        $uamiExists = $false
        return $false
    } finally {
        # Restore error handling
        $ErrorActionPreference = $previousErrorAction
    }
    
    if ($uamiExists) {
        Write-Host "`n=== Fetching Managed Identity properties ===" -ForegroundColor Green
        
        # Get existing managed identity properties
        try {
            $existingUami = az identity show --name $msiName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
            $uamiOutputs = @{
                managedIdentityId = $existingUami.id 
                managedIdentityName = $existingUami.name
                clientId = $existingUami.clientId
                principalId = $existingUami.principalId
            }
            Write-Host "Successfully retrieved existing User Assigned Managed Identity properties" -ForegroundColor Green
            Write-Host "   Managed Identity ID: $($uamiOutputs.managedIdentityId)" -ForegroundColor Gray
        } catch {
            Write-Host "ERROR: Failed to retrieve existing User Assigned Managed Identity properties: $($_.Exception.Message)" -ForegroundColor Red
            return $false
        }
    }
    
    # Manual validation checkpoint
    Wait-ForManualValidation "Starting Role Assignment Deployment" "About to deploy Role Assignment to the resource group."
    
    # Create parameters file for Role Assignment deployment
    Write-Host "`n=== Creating Role Assignment Parameters File ===" -ForegroundColor Cyan
    $parametersFile = "modules\msiRoleAssignment.parameters.json"
    
    $parametersContent = @{
        '$schema' = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
        'contentVersion' = '1.0.0.0'
        'parameters' = @{
            'resourceGroupId' = @{ 'value' = $existingRg.id }
            'msiPrincipalId' = @{ 'value' = $uamiOutputs.principalId }
        }
    } | ConvertTo-Json -Depth 4
    
    $parametersContent | Out-File -FilePath $parametersFile -Encoding UTF8
    Write-Host "Role Assignment parameters file updated: $parametersFile" -ForegroundColor Green
    
    # Deploy Role Assignment
    Write-Host "`n=== Deploying Role Assignment ===" -ForegroundColor Cyan
    $deploymentName = "$BaseName-roleassignment-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    $deployCommand = "az deployment group create --resource-group '$ResourceGroupName' --name '$deploymentName' --template-file 'modules\msiRoleAssignment.bicep' --parameters '$parametersFile' --output table"
    Write-Host "Command: $deployCommand" -ForegroundColor Gray
    
    $deploymentSucceeded = Invoke-ResilientDeployment $deployCommand $deploymentName "Role Assignment" "resourcegroup" $ResourceGroupName
    
    if ($deploymentSucceeded) {
        Write-Host "`nRole Assignment deployment completed successfully!" -ForegroundColor Green
    } else {
        Write-Host "ERROR: Role Assignment deployment failed!" -ForegroundColor Red
    }
}