# Service Group Role Assignment Deployment Script
# Deploys Service Group Role Assignment to give Managed Identity Monitoring Reader on the service group

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-ServiceGroupRoleAssignmentDeployment function

# Import common functions
. "$PSScriptRoot\..\core\Common-Functions.ps1"

# Function to deploy Service Group Role Assignment
function Invoke-ServiceGroupRoleAssignmentDeployment {
    param(
        [string]$BaseName,
        [string]$ResourceGroupName,
        [string]$Region,
        [switch]$SkipIfExists
    )
    
    $msiName = "$BaseName-MSI"
    $sgName = "$BaseName-SG"

    # Ensure resource group exists
    $rgExists = az group exists --name $ResourceGroupName --output tsv
    if ($rgExists -eq "false") {
        Write-Host "ERROR: Resource group '$ResourceGroupName' does not exist. This should have been created earlier." -ForegroundColor Red
        return $false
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
    Wait-ForManualValidation "Starting Service Group Role Assignment Deployment" "About to deploy Service Group Role Assignment to the service group."
    
    # Create parameters file for Role Assignment deployment
    Write-Host "`n=== Creating Service Group Role Assignment Parameters File ===" -ForegroundColor Cyan
    $parametersFile = "modules\serviceGroupRoleAssignment.parameters.json"
    
    $parametersContent = @{
        '$schema'        = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'
        'contentVersion' = '1.0.0.0'
        'parameters'     = @{
            'serviceGroupName' = @{ 'value' = $sgName }
            'msiPrincipalId'   = @{ 'value' = $uamiOutputs.principalId }
        }
    } | ConvertTo-Json -Depth 4
    
    $parametersContent | Out-File -FilePath $parametersFile -Encoding UTF8
    Write-Host "Service Group Role Assignment parameters file updated: $parametersFile" -ForegroundColor Green
    
    # Deploy Service Group Role Assignment
    Write-Host "`n=== Deploying Service Group Role Assignment ===" -ForegroundColor Cyan
    $deploymentName = "$BaseName-servicegroup-roleassignment-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    # Service Group role assignment does not work with Bicep yet. Using ARM template instead.
    $deployCommand = "az deployment sub create --name '$deploymentName' --location $Region --template-file 'modules\serviceGroupRoleAssignment.json' --parameters '$parametersFile' --output table"
    Write-Host "Command: $deployCommand" -ForegroundColor Gray
    
    $deploymentSucceeded = Invoke-ResilientDeployment $deployCommand $deploymentName "Service Group Role Assignment" "subscription"
    
    if ($deploymentSucceeded) {
        Write-Host "`nService Group Role Assignment deployment completed successfully!" -ForegroundColor Green
    }
    else {
        Write-Host "ERROR: Service Group Role Assignment deployment failed!" -ForegroundColor Red
    }
}