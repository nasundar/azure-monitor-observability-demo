# Log Analytics Workspace Deployment Script
# Deploys Log Analytics workspace for Container Insights

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-LogAnalyticsDeployment function

# Import common functions
. "$PSScriptRoot\..\core\Common-Functions.ps1"

# Function to deploy Log Analytics Workspace
function Invoke-LogAnalyticsDeployment {
    param(
        [string]$BaseName,
        [string]$Region,
        [string]$ResourceGroupName,
        [switch]$SkipIfExists
    )
    
    $logAnalyticsWorkspaceName = "$BaseName-CI-LAW"
    
    # Ensure resource group exists
    $rgExists = az group exists --name $ResourceGroupName --output tsv
    if ($rgExists -eq "false") {
        Write-Host "ERROR: Resource group '$ResourceGroupName' does not exist. This should have been created earlier." -ForegroundColor Red
        Write-Host "Creating resource group now..." -ForegroundColor Yellow
        az group create --name $ResourceGroupName --location $Region --output table
    }
    
    # Check if Log Analytics workspace already exists
    Write-Host "Checking if Log Analytics workspace exists..." -ForegroundColor Gray
    $lawExists = $false
    
    # Temporarily disable strict error handling for resource existence check
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "SilentlyContinue"
    
    try {
        $checkResult = az monitor log-analytics workspace show --workspace-name $logAnalyticsWorkspaceName --resource-group $ResourceGroupName --output json 2>$null
        if ($LASTEXITCODE -eq 0 -and $checkResult -and $checkResult -ne "null") {
            $lawExists = $true
            Write-Host "Log Analytics workspace '$logAnalyticsWorkspaceName' found" -ForegroundColor Green
        } else {
            Write-Host "Log Analytics workspace '$logAnalyticsWorkspaceName' not found (will create)" -ForegroundColor Gray
            $lawExists = $false
        }
    } catch {
        Write-Host "Log Analytics workspace '$logAnalyticsWorkspaceName' not found (will create)" -ForegroundColor Gray
        $lawExists = $false
    } finally {
        # Restore error handling
        $ErrorActionPreference = $previousErrorAction
    }
    
    if ($SkipIfExists -and $lawExists) {
        Write-Host "`n=== Log Analytics Workspace Already Exists - Skipping Deployment ===" -ForegroundColor Green
        
        # Get existing workspace properties
        try {
            $existingLaw = az monitor log-analytics workspace show --workspace-name $logAnalyticsWorkspaceName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
            $logAnalyticsOutputs = @{
                workspaceId = @{ value = $existingLaw.id }
                workspaceName = @{ value = $existingLaw.name }
                customerId = @{ value = $existingLaw.customerId }
            }
            Write-Host "Successfully retrieved existing Log Analytics Workspace properties" -ForegroundColor Green
            Write-Host "   Workspace ID: $($logAnalyticsOutputs.workspaceId.value)" -ForegroundColor Gray
            return $logAnalyticsOutputs
        } catch {
            Write-Host "ERROR: Failed to retrieve existing Log Analytics Workspace properties: $($_.Exception.Message)" -ForegroundColor Red
            exit 1
        }
    }
    
    # Manual validation checkpoint
    Wait-ForManualValidation "Starting Log Analytics Deployment" "About to deploy Log Analytics Workspace for Container Insights."
    
    # Create parameters file for Log Analytics deployment
    Write-Host "`n=== Creating Log Analytics Parameters File ===" -ForegroundColor Cyan
    $lawParametersFile = "modules\loganalytics.parameters.json"
    
    $lawParametersContent = @{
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
            'retentionInDays' = @{ 'value' = 30 }
            'sku' = @{ 'value' = 'PerGB2018' }
        }
    } | ConvertTo-Json -Depth 4
    
    $lawParametersContent | Out-File -FilePath $lawParametersFile -Encoding UTF8
    Write-Host "Log Analytics parameters file updated: $lawParametersFile" -ForegroundColor Green
    
    # Deploy Log Analytics Workspace
    Write-Host "`n=== Deploying Log Analytics Workspace ===" -ForegroundColor Cyan
    $deploymentName = "$BaseName-loganalytics-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    
    $deployCommand = "az deployment group create --resource-group '$ResourceGroupName' --name '$deploymentName' --template-file 'modules\loganalytics.bicep' --parameters '$lawParametersFile' --output table"
    Write-Host "Command: $deployCommand" -ForegroundColor Gray
    
    $deploymentSucceeded = Invoke-ResilientDeployment $deployCommand $deploymentName "Log Analytics Workspace" "resourcegroup" $ResourceGroupName
    
    if ($deploymentSucceeded) {
        Write-Host "`nLog Analytics Workspace deployment completed successfully!" -ForegroundColor Green
        
        # Get deployment outputs
        try {
            $logAnalyticsOutputs = az deployment group show --resource-group $ResourceGroupName --name $deploymentName --query "properties.outputs" --output json | ConvertFrom-Json
            Write-Host "Log Analytics deployment outputs retrieved successfully" -ForegroundColor Green
            Write-Host "   Workspace ID: $($logAnalyticsOutputs.workspaceId.value)" -ForegroundColor Gray
            
            Wait-ForManualValidation "Log Analytics Workspace Deployed" "Verify Log Analytics Workspace in the portal."
            return $logAnalyticsOutputs
        } catch {
            Write-Host "ERROR: Failed to retrieve Log Analytics deployment outputs: $($_.Exception.Message)" -ForegroundColor Red
            exit 1
        }
    } else {
        Write-Host "ERROR: Log Analytics Workspace deployment failed!" -ForegroundColor Red
        exit 1
    }
}
