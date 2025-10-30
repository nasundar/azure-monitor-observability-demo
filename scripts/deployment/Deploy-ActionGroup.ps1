# Action Group Deployment Script

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-ActionGroupDeployment function

# Import common functions
. "$PSScriptRoot\..\core\Common-Functions.ps1"

# Function to deploy Action Group
function Invoke-ActionGroupDeployment {
    param(
        [string]$BaseName,
        [string]$Region,
        [string]$ResourceGroupName,
        [switch]$SkipIfExists
    )
    
    $resourceName = "$BaseName-AG"
    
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
    
    # Check if Action Group already exists
    Write-Host "Checking if Action Group exists..." -ForegroundColor Gray
    $actionGroupExists = $false
    
    # Temporarily disable strict error handling for resource existence check
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "SilentlyContinue"
    
    try {
        $checkResult = az monitor action-group show --name $resourceName --resource-group $ResourceGroupName --query "name" --output tsv 2>$null
        if ($LASTEXITCODE -eq 0 -and $checkResult -and $checkResult.Trim() -ne "") {
            $actionGroupExists = $true
            Write-Host "Action Group '$resourceName' found" -ForegroundColor Green
        }
        else {
            Write-Host "Action Group '$resourceName' not found (will create)" -ForegroundColor Gray
            $actionGroupExists = $false
        }
    }
    catch {
        Write-Host "Action Group '$resourceName' not found (will create)" -ForegroundColor Gray
        $actionGroupExists = $false
    }
    finally {
        # Restore error handling
        $ErrorActionPreference = $previousErrorAction
    }
    
    if ($SkipIfExists -and $actionGroupExists) {
        Write-Host "`n=== Action Group Already Exists - Skipping Deployment ===" -ForegroundColor Green
        
        # Get existing identity properties
        try {
            $existingActionGroup = az monitor action-group show --name $resourceName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
            $actionGroupOutputs = @{
                actionGroupId   = $existingActionGroup.id 
                actionGroupName = $existingActionGroup.name
            }
            Write-Host "Successfully retrieved existing Action Group properties" -ForegroundColor Green
            Write-Host "   Action Group ID: $($actionGroupOutputs.actionGroupId)" -ForegroundColor Gray
            return $actionGroupOutputs
        }
        catch {
            Write-Host "ERROR: Failed to retrieve existing Action Group properties: $($_.Exception.Message)" -ForegroundColor Red
            return $false
        }
    }
    
    # Manual validation checkpoint
    Wait-ForManualValidation "Starting Action Group Deployment" "About to deploy Action Group."
    
    # Create parameters file for Action Group deployment
    Write-Host "`n=== Creating Action Group Parameters File ===" -ForegroundColor Cyan
    $parametersFile = "modules\actionGroup.parameters.json"
    
    $parametersContent = @{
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
    
    $parametersContent | Out-File -FilePath $parametersFile -Encoding UTF8
    Write-Host "Action Group parameters file updated: $parametersFile" -ForegroundColor Green
    
    # Deploy Action Group
    Write-Host "`n=== Deploying Action Group ===" -ForegroundColor Cyan
    $deploymentName = "$BaseName-actiongroup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    $deployCommand = "az deployment group create --resource-group '$ResourceGroupName' --name '$deploymentName' --template-file 'modules\actiongroup.bicep' --parameters '$parametersFile' --output table"
    Write-Host "Command: $deployCommand" -ForegroundColor Gray
    
    $deploymentSucceeded = Invoke-ResilientDeployment $deployCommand $deploymentName "Action Group" "resourcegroup" $ResourceGroupName
    
    if ($deploymentSucceeded) {
        Write-Host "`nAction Group deployment completed successfully!" -ForegroundColor Green
        
        # Get newly created resource
        try {
            $existingActionGroup = az monitor action-group show --name $resourceName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
            $actionGroupOutputs = @{
                actionGroupId   = $existingActionGroup.id 
                actionGroupName = $existingActionGroup.name
            }
            Write-Host "Action Group retrieved successfully" -ForegroundColor Green
            Write-Host "   Action Group ID: $($actionGroupOutputs.actionGroupId)" -ForegroundColor Gray
            
            Wait-ForManualValidation "Action Group Deployed" "Verify Action Group in the portal."
            return $actionGroupOutputs
        }
        catch {
            Write-Host "ERROR: Failed to retrieve Action Group: $($_.Exception.Message)" -ForegroundColor Red
            return $false
        }
    }
    else {
        Write-Host "ERROR: Action Group deployment failed!" -ForegroundColor Red
        return $false
    }
}