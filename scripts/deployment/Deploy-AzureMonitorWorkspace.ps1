# Deploy-AzureMonitorWorkspace.ps1
# Simplified Azure Monitor Workspace deployment using az monitor account create

# Import common functions
$commonFunctionsPath = Join-Path $PSScriptRoot "..\core\Common-Functions.ps1"
if (Test-Path $commonFunctionsPath) {
    . $commonFunctionsPath
} else {
    throw "Common-Functions.ps1 not found at: $commonFunctionsPath"
}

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
    if ($SkipIfExists -and (Test-AzureMonitorWorkspaceExists -WorkspaceName $azureMonitorWorkspaceName -ResourceGroupName $ResourceGroupName)) {
        Write-Host "Azure Monitor Workspace '$azureMonitorWorkspaceName' already exists and SkipIfExists is enabled." -ForegroundColor Yellow
        return Get-ExistingAzureMonitorWorkspaceProperties -WorkspaceName $azureMonitorWorkspaceName -ResourceGroupName $ResourceGroupName
    }    # Deploy Azure Monitor Workspace
    $amwResult = Deploy-AzureMonitorWorkspace -WorkspaceName $azureMonitorWorkspaceName -Region $Region -ResourceGroupName $ResourceGroupName
    
    if (-not $amwResult) {
        Write-Host "ERROR: Azure Monitor Workspace deployment failed!" -ForegroundColor Red
        throw "Azure Monitor Workspace deployment failed"
    }
    
    return $script:azureMonitorWorkspaceOutputs
}

function Deploy-AzureMonitorWorkspace {
    param(
        [string]$WorkspaceName,
        [string]$Region,
        [string]$ResourceGroupName
    )
    
    Write-Host "`n=== Deploying Azure Monitor Workspace ===" -ForegroundColor Cyan
    Write-Host "Workspace Name: $WorkspaceName" -ForegroundColor Gray
    Write-Host "Region: $Region" -ForegroundColor Gray
    Write-Host "Resource Group: $ResourceGroupName" -ForegroundColor Gray
    
    try {
        Write-Host "`nCreating Azure Monitor Workspace..." -ForegroundColor Yellow
        
        # Create Azure Monitor Workspace with az command
        $createCommand = @(
            "az", "monitor", "account", "create",
            "--resource-group", $ResourceGroupName,
            "--name", $WorkspaceName,
            "--location", $Region,
            "--tags", "Project=AzMon-Observability-Demo", "Environment=Demo", "Component=AzureMonitorWorkspace",
            "--output", "json"
        )
        
        Write-Host "Executing: $($createCommand -join ' ')" -ForegroundColor Gray
        
        $result = & $createCommand[0] $createCommand[1..($createCommand.Length-1)]
        
        if ($LASTEXITCODE -ne 0) {
            throw "Azure Monitor Workspace creation failed with exit code: $LASTEXITCODE"
        }
        
        # Parse the result to get workspace properties
        $workspaceDetails = $result | ConvertFrom-Json
        
        Write-Host "`nAzure Monitor Workspace created successfully!" -ForegroundColor Green
        
        # Create outputs
        $script:azureMonitorWorkspaceOutputs = @{
            workspaceId = @{ value = $workspaceDetails.id }
            workspaceName = @{ value = $workspaceDetails.name }
            queryEndpoint = @{ value = $workspaceDetails.metrics.prometheusQueryEndpoint }
        }
        
        Write-Host "   Workspace ID: $($script:azureMonitorWorkspaceOutputs.workspaceId.value)" -ForegroundColor Gray
        Write-Host "   Query Endpoint: $($script:azureMonitorWorkspaceOutputs.queryEndpoint.value)" -ForegroundColor Gray
        
        return $true
        
    } catch {
        Write-Host "ERROR: Failed to create Azure Monitor Workspace: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

function Test-AzureMonitorWorkspaceExists {
    param(
        [string]$WorkspaceName,
        [string]$ResourceGroupName
    )
    
    try {
        # Check if Azure Monitor Workspace exists
        $checkResult = az monitor account show --name $WorkspaceName --resource-group $ResourceGroupName --query "name" --output tsv 2>$null
        
        if ($LASTEXITCODE -eq 0 -and $checkResult -and $checkResult.Trim() -ne "") {
            Write-Host "Azure Monitor Workspace '$WorkspaceName' found in resource group '$ResourceGroupName'" -ForegroundColor Green
            return $true
        } else {
            Write-Host "Azure Monitor Workspace '$WorkspaceName' not found in resource group '$ResourceGroupName'" -ForegroundColor Gray
            return $false
        }
        
    } catch {
        return $false
    }
}

function Get-ExistingAzureMonitorWorkspaceProperties {
    param(
        [string]$WorkspaceName,
        [string]$ResourceGroupName
    )
    
    Write-Host "Retrieving existing Azure Monitor Workspace properties..." -ForegroundColor Cyan
    
    try {
        # Get existing workspace details
        $existingWorkspace = az monitor account show --name $WorkspaceName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
        
        # Create outputs
        $script:azureMonitorWorkspaceOutputs = @{
            workspaceId = @{ value = $existingWorkspace.id }
            workspaceName = @{ value = $existingWorkspace.name }
            queryEndpoint = @{ value = $existingWorkspace.metrics.prometheusQueryEndpoint }
        }
        
        Write-Host "Successfully retrieved existing Azure Monitor Workspace properties" -ForegroundColor Green
        Write-Host "   Workspace ID: $($script:azureMonitorWorkspaceOutputs.workspaceId.value)" -ForegroundColor Gray
        Write-Host "   Query Endpoint: $($script:azureMonitorWorkspaceOutputs.queryEndpoint.value)" -ForegroundColor Gray
        
        return $script:azureMonitorWorkspaceOutputs
        
    } catch {
        Write-Host "ERROR: Failed to retrieve existing Azure Monitor Workspace properties: $($_.Exception.Message)" -ForegroundColor Red
        throw "Failed to retrieve Azure Monitor Workspace properties"
    }
}
