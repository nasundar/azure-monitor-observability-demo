# Deploy-LogAnalytics.ps1
# Simplified Log Analytics workspace deployment using az monitor log-analytics workspace create

# Import common functions
$commonFunctionsPath = Join-Path $PSScriptRoot "..\core\Common-Functions.ps1"
if (Test-Path $commonFunctionsPath) {
    . $commonFunctionsPath
} else {
    throw "Common-Functions.ps1 not found at: $commonFunctionsPath"
}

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
        Write-Host "ERROR: Resource group '$ResourceGroupName' does not exist. Creating it now..." -ForegroundColor Yellow
        az group create --name $ResourceGroupName --location $Region --output table
        
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to create resource group '$ResourceGroupName'"
        }
        Write-Host "Resource group '$ResourceGroupName' created successfully" -ForegroundColor Green
    }
    
    # Check if Log Analytics workspace already exists
    if ($SkipIfExists -and (Test-LogAnalyticsExists -WorkspaceName $logAnalyticsWorkspaceName -ResourceGroupName $ResourceGroupName)) {
        Write-Host "Log Analytics workspace '$logAnalyticsWorkspaceName' already exists and SkipIfExists is enabled." -ForegroundColor Yellow
        return Get-ExistingLogAnalyticsProperties -WorkspaceName $logAnalyticsWorkspaceName -ResourceGroupName $ResourceGroupName
    }
    
    # Deploy Log Analytics Workspace
    $lawResult = Deploy-LogAnalyticsWorkspace -WorkspaceName $logAnalyticsWorkspaceName -Region $Region -ResourceGroupName $ResourceGroupName
    
    if (-not $lawResult) {
        Write-Host "ERROR: Log Analytics Workspace deployment failed!" -ForegroundColor Red
        throw "Log Analytics Workspace deployment failed"
    }
    
    return $script:logAnalyticsOutputs
}

function Deploy-LogAnalyticsWorkspace {
    param(
        [string]$WorkspaceName,
        [string]$Region,
        [string]$ResourceGroupName
    )
    
    Write-Host "`n=== Deploying Log Analytics Workspace ===" -ForegroundColor Cyan
    Write-Host "Workspace Name: $WorkspaceName" -ForegroundColor Gray
    Write-Host "Region: $Region" -ForegroundColor Gray
    Write-Host "Resource Group: $ResourceGroupName" -ForegroundColor Gray
    
    try {
        Write-Host "`nCreating Log Analytics workspace..." -ForegroundColor Yellow
        
        # Create Log Analytics workspace with az command
        $createCommand = @(
            "az", "monitor", "log-analytics", "workspace", "create",
            "--resource-group", $ResourceGroupName,
            "--workspace-name", $WorkspaceName,
            "--location", $Region,
            "--sku", "PerGB2018",
            "--retention-time", "30",
            "--tags", "Project=AzMon-Observability-Demo", "Environment=Demo", "Component=LogAnalytics",
            "--output", "json"
        )
        
        Write-Host "Executing: $($createCommand -join ' ')" -ForegroundColor Gray
        
        $result = & $createCommand[0] $createCommand[1..($createCommand.Length-1)]
        
        if ($LASTEXITCODE -ne 0) {
            throw "Log Analytics workspace creation failed with exit code: $LASTEXITCODE"
        }
        
        # Parse the result to get workspace properties
        $workspaceDetails = $result | ConvertFrom-Json
        
        Write-Host "`nLog Analytics workspace created successfully!" -ForegroundColor Green
        
        # Create outputs
        $script:logAnalyticsOutputs = @{
            workspaceId = @{ value = $workspaceDetails.id }
            workspaceName = @{ value = $workspaceDetails.name }
            customerId = @{ value = $workspaceDetails.customerId }
        }
        
        Write-Host "   Workspace ID: $($script:logAnalyticsOutputs.workspaceId.value)" -ForegroundColor Gray
        Write-Host "   Customer ID: $($script:logAnalyticsOutputs.customerId.value)" -ForegroundColor Gray
        
        return $true
        
    } catch {
        Write-Host "ERROR: Failed to create Log Analytics workspace: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

function Test-LogAnalyticsExists {
    param(
        [string]$WorkspaceName,
        [string]$ResourceGroupName
    )
    
    try {
        # Check if Log Analytics workspace exists
        $checkResult = az monitor log-analytics workspace show --workspace-name $WorkspaceName --resource-group $ResourceGroupName --query "name" --output tsv 2>$null
        
        if ($LASTEXITCODE -eq 0 -and $checkResult -and $checkResult.Trim() -ne "") {
            Write-Host "Log Analytics workspace '$WorkspaceName' found in resource group '$ResourceGroupName'" -ForegroundColor Green
            return $true
        } else {
            Write-Host "Log Analytics workspace '$WorkspaceName' not found in resource group '$ResourceGroupName'" -ForegroundColor Gray
            return $false
        }
        
    } catch {
        return $false
    }
}

function Get-ExistingLogAnalyticsProperties {
    param(
        [string]$WorkspaceName,
        [string]$ResourceGroupName
    )
    
    Write-Host "Retrieving existing Log Analytics workspace properties..." -ForegroundColor Cyan
    
    try {
        # Get existing workspace details
        $existingWorkspace = az monitor log-analytics workspace show --workspace-name $WorkspaceName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
        
        # Create outputs
        $script:logAnalyticsOutputs = @{
            workspaceId = @{ value = $existingWorkspace.id }
            workspaceName = @{ value = $existingWorkspace.name }
            customerId = @{ value = $existingWorkspace.customerId }
        }
        
        Write-Host "Successfully retrieved existing Log Analytics workspace properties" -ForegroundColor Green
        Write-Host "   Workspace ID: $($script:logAnalyticsOutputs.workspaceId.value)" -ForegroundColor Gray
        Write-Host "   Customer ID: $($script:logAnalyticsOutputs.customerId.value)" -ForegroundColor Gray
        
        return $script:logAnalyticsOutputs
        
    } catch {
        Write-Host "ERROR: Failed to retrieve existing Log Analytics workspace properties: $($_.Exception.Message)" -ForegroundColor Red
        throw "Failed to retrieve Log Analytics workspace properties"
    }
}
