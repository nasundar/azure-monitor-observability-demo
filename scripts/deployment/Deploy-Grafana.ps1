# Deploy-Grafana.ps1
# Simplified Azure Managed Grafana deployment using az grafana create

# Import common functions
$commonFunctionsPath = Join-Path $PSScriptRoot "..\core\Common-Functions.ps1"
if (Test-Path $commonFunctionsPath) {
    . $commonFunctionsPath
} else {
    throw "Common-Functions.ps1 not found at: $commonFunctionsPath"
}

# Function to deploy Grafana
function Invoke-GrafanaDeployment {
    param(
        [string]$BaseName,
        [string]$Region,
        [string]$ResourceGroupName,
        [switch]$SkipIfExists,
        [hashtable]$AzureMonitorWorkspaceOutputs = @{},
        [hashtable]$AppInsightsOutputs = @{},
        [string]$AksSystemAssignedPrincipalId = ""
    )
    
    $grafanaName = "$BaseName-grafana"
    
    # Ensure Grafana name is within 23 character limit
    if ($grafanaName.Length -gt 23) {
        # Truncate the base name to fit within the limit
        $maxBaseLength = 23 - "-grafana".Length  # 15 characters for base name
        $truncatedBase = $BaseName.Substring(0, [Math]::Min($BaseName.Length, $maxBaseLength))
        $grafanaName = "$truncatedBase-grafana"
        Write-Host "Grafana name truncated to fit 23 character limit: $grafanaName" -ForegroundColor Yellow
    }
    
    # Check if Grafana already exists
    if ($SkipIfExists -and (Test-GrafanaExists -GrafanaName $grafanaName -ResourceGroupName $ResourceGroupName)) {
        Write-Host "Azure Managed Grafana '$grafanaName' already exists and SkipIfExists is enabled." -ForegroundColor Yellow
        return Get-ExistingGrafanaProperties -GrafanaName $grafanaName -ResourceGroupName $ResourceGroupName -AzureMonitorWorkspaceOutputs $AzureMonitorWorkspaceOutputs -AppInsightsOutputs $AppInsightsOutputs
    }
    
    # Deploy Azure Managed Grafana
    $grafanaResult = Deploy-AzureManagedGrafana -GrafanaName $grafanaName -Region $Region -ResourceGroupName $ResourceGroupName -AzureMonitorWorkspaceOutputs $AzureMonitorWorkspaceOutputs -AppInsightsOutputs $AppInsightsOutputs
    
    if (-not $grafanaResult) {
        Write-Host "ERROR: Azure Managed Grafana deployment failed!" -ForegroundColor Red
        throw "Azure Managed Grafana deployment failed"
    }
    
    return $script:grafanaOutputs
}

function Deploy-AzureManagedGrafana {
    param(
        [string]$GrafanaName,
        [string]$Region,
        [string]$ResourceGroupName,
        [hashtable]$AzureMonitorWorkspaceOutputs,
        [hashtable]$AppInsightsOutputs = @{}
    )
    
    Write-Host "`n=== Deploying Azure Managed Grafana ===" -ForegroundColor Cyan
    Write-Host "Grafana Name: $GrafanaName" -ForegroundColor Gray
    Write-Host "Region: $Region" -ForegroundColor Gray
    Write-Host "Resource Group: $ResourceGroupName" -ForegroundColor Gray
    
    try {
        Write-Host "`nCreating Azure Managed Grafana..." -ForegroundColor Yellow
        
        # Build the create command
        $createCommand = @(
            "az", "grafana", "create",
            "--name", $GrafanaName,
            "--resource-group", $ResourceGroupName,
            "--location", $Region,
            "--sku", "Standard",
            "--tags", "Project=AzMon-Observability-Demo", "Environment=Demo", "Component=Grafana",
            "--output", "json"
        )
        
        Write-Host "Executing: $($createCommand -join ' ')" -ForegroundColor Gray
        
        $result = & $createCommand[0] $createCommand[1..($createCommand.Length-1)]
        
        if ($LASTEXITCODE -ne 0) {
            throw "Azure Managed Grafana creation failed with exit code: $LASTEXITCODE"
        }
        
        # Parse the result to get Grafana properties
        $grafanaDetails = $result | ConvertFrom-Json
        
        Write-Host "`nAzure Managed Grafana created successfully!" -ForegroundColor Green
        
        # Configure Azure Monitor Workspace integrations after creation if available
        $workspacesToIntegrate = @()
        
        # Add Container Insights AMW (from Azure Monitor Workspace deployment)
        if ($AzureMonitorWorkspaceOutputs -and $AzureMonitorWorkspaceOutputs.workspaceId -and $AzureMonitorWorkspaceOutputs.workspaceId.value) {
            $workspacesToIntegrate += @{
                Name = "Container Insights AMW"
                ResourceId = $AzureMonitorWorkspaceOutputs.workspaceId.value
            }
        }
        
        # Add Application Insights AMW (from Application Insights deployment)
        if ($AppInsightsOutputs -and $AppInsightsOutputs.azureMonitorWorkspaceId -and $AppInsightsOutputs.azureMonitorWorkspaceId.value) {
            $workspacesToIntegrate += @{
                Name = "Application Insights AMW"
                ResourceId = $AppInsightsOutputs.azureMonitorWorkspaceId.value
            }
        }
        
        if ($workspacesToIntegrate.Count -gt 0) {
            Write-Host "`nConfiguring Azure Monitor Workspace integrations..." -ForegroundColor Yellow
            Write-Host "Found $($workspacesToIntegrate.Count) workspace(s) to integrate" -ForegroundColor Gray
            
            foreach ($workspace in $workspacesToIntegrate) {
                $workspaceName = $workspace.Name
                $workspaceResourceId = $workspace.ResourceId
                
                Write-Host "`nConfiguring integration for: $workspaceName" -ForegroundColor Yellow
                Write-Host "   Workspace ID: $workspaceResourceId" -ForegroundColor Gray
                
                try {
                    # Parse the Azure Monitor Workspace resource ID to get name and resource group
                    # Format: /subscriptions/{sub}/resourcegroups/{rg}/providers/microsoft.monitor/accounts/{name}
                    $resourceIdParts = $workspaceResourceId -split '/'
                    
                    if ($resourceIdParts.Length -ge 9) {
                        $monitorResourceGroup = $resourceIdParts[4]  # Resource group name
                        $monitorName = $resourceIdParts[8]           # Monitor workspace name
                        
                        Write-Host "   Parsed details:" -ForegroundColor Gray
                        Write-Host "     Monitor Name: $monitorName" -ForegroundColor Gray
                        Write-Host "     Monitor Resource Group: $monitorResourceGroup" -ForegroundColor Gray
                        
                        # Add Azure Monitor integration using the correct CLI command
                        $integrationCommand = @(
                            "az", "grafana", "integrations", "monitor", "add",
                            "--name", $GrafanaName,
                            "--resource-group", $ResourceGroupName,
                            "--monitor-name", $monitorName,
                            "--monitor-resource-group-name", $monitorResourceGroup
                        )
                        
                        Write-Host "   Executing: $($integrationCommand -join ' ')" -ForegroundColor Gray
                        $null = & $integrationCommand[0] $integrationCommand[1..($integrationCommand.Length-1)]
                        
                        if ($LASTEXITCODE -eq 0) {
                            Write-Host "   ✓ $workspaceName integration configured successfully" -ForegroundColor Green
                        } else {
                            Write-Host "   Warning: $workspaceName integration failed, but continuing deployment" -ForegroundColor Yellow
                            Write-Host "   You can manually configure the integration later using:" -ForegroundColor Gray
                            Write-Host "   az grafana integrations monitor add --name $GrafanaName --resource-group $ResourceGroupName --monitor-name $monitorName --monitor-resource-group-name $monitorResourceGroup" -ForegroundColor Gray
                        }
                    } else {
                        Write-Host "   Warning: Could not parse Azure Monitor Workspace resource ID: $workspaceResourceId" -ForegroundColor Yellow
                        Write-Host "   You can manually configure the integration using the Grafana UI" -ForegroundColor Gray
                    }
                } catch {
                    Write-Host "   Warning: Could not automatically configure $workspaceName integration: $($_.Exception.Message)" -ForegroundColor Yellow
                    Write-Host "   You can manually configure the integration using the Grafana UI or Azure CLI" -ForegroundColor Gray
                }
            }
        } else {
            Write-Host "`nNo Azure Monitor Workspaces found for integration" -ForegroundColor Yellow
        }
        
        # Create outputs
        $script:grafanaOutputs = @{
            grafanaName = @{ value = $grafanaDetails.name }
            grafanaId = @{ value = $grafanaDetails.id }
            grafanaUrl = @{ value = "https://$($grafanaDetails.name).grafana.azure.com" }
            endpoint = @{ value = "https://$($grafanaDetails.name).grafana.azure.com" }
        }
        
        Write-Host "   Grafana Name: $($script:grafanaOutputs.grafanaName.value)" -ForegroundColor Gray
        Write-Host "   Grafana URL: $($script:grafanaOutputs.grafanaUrl.value)" -ForegroundColor Gray
        Write-Host "   Grafana ID: $($script:grafanaOutputs.grafanaId.value)" -ForegroundColor Gray
        
        return $true
        
    } catch {
        Write-Host "ERROR: Failed to create Azure Managed Grafana: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

function Test-GrafanaExists {
    param(
        [string]$GrafanaName,
        [string]$ResourceGroupName
    )
    
    try {
        # Check if Azure Managed Grafana exists
        $checkResult = az grafana show --name $GrafanaName --resource-group $ResourceGroupName --query "name" --output tsv 2>$null
        
        if ($LASTEXITCODE -eq 0 -and $checkResult -and $checkResult.Trim() -ne "") {
            Write-Host "Azure Managed Grafana '$GrafanaName' found in resource group '$ResourceGroupName'" -ForegroundColor Green
            return $true
        } else {
            Write-Host "Azure Managed Grafana '$GrafanaName' not found in resource group '$ResourceGroupName'" -ForegroundColor Gray
            return $false
        }
        
    } catch {
        return $false
    }
}

function Get-ExistingGrafanaProperties {
    param(
        [string]$GrafanaName,
        [string]$ResourceGroupName,
        [hashtable]$AzureMonitorWorkspaceOutputs = @{},
        [hashtable]$AppInsightsOutputs = @{}
    )
    
    Write-Host "Retrieving existing Azure Managed Grafana properties..." -ForegroundColor Cyan
    
    try {
        # Get existing Grafana details
        $existingGrafana = az grafana show --name $GrafanaName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
        
        # Create outputs
        $script:grafanaOutputs = @{
            grafanaName = @{ value = $existingGrafana.name }
            grafanaId = @{ value = $existingGrafana.id }
            grafanaUrl = @{ value = "https://$($existingGrafana.name).grafana.azure.com" }
            endpoint = @{ value = "https://$($existingGrafana.name).grafana.azure.com" }
        }
        
        Write-Host "Successfully retrieved existing Azure Managed Grafana properties" -ForegroundColor Green
        Write-Host "   Grafana Name: $($script:grafanaOutputs.grafanaName.value)" -ForegroundColor Gray
        Write-Host "   Grafana URL: $($script:grafanaOutputs.grafanaUrl.value)" -ForegroundColor Gray
        Write-Host "   Grafana ID: $($script:grafanaOutputs.grafanaId.value)" -ForegroundColor Gray
        
        # Check and configure Azure Monitor Workspace integrations if needed
        $workspacesToIntegrate = @()
        
        # Add Container Insights AMW (from Azure Monitor Workspace deployment)
        if ($AzureMonitorWorkspaceOutputs -and $AzureMonitorWorkspaceOutputs.workspaceId -and $AzureMonitorWorkspaceOutputs.workspaceId.value) {
            $workspacesToIntegrate += @{
                Name = "Container Insights AMW"
                ResourceId = $AzureMonitorWorkspaceOutputs.workspaceId.value
            }
        }
        
        # Add Application Insights AMW (from Application Insights deployment)
        if ($AppInsightsOutputs -and $AppInsightsOutputs.azureMonitorWorkspaceId -and $AppInsightsOutputs.azureMonitorWorkspaceId.value) {
            $workspacesToIntegrate += @{
                Name = "Application Insights AMW"
                ResourceId = $AppInsightsOutputs.azureMonitorWorkspaceId.value
            }
        }
        
        if ($workspacesToIntegrate.Count -gt 0) {
            Write-Host "`nChecking Azure Monitor Workspace integrations..." -ForegroundColor Cyan
            Write-Host "Found $($workspacesToIntegrate.Count) workspace(s) to integrate" -ForegroundColor Gray
            
            try {
                # Check existing integrations
                $existingIntegrations = az grafana integrations monitor list --name $GrafanaName --resource-group $ResourceGroupName --output json | ConvertFrom-Json
                
                foreach ($workspace in $workspacesToIntegrate) {
                    $targetWorkspaceId = $workspace.ResourceId
                    $workspaceName = $workspace.Name
                    $integrationExists = $false
                    
                    Write-Host "`nChecking integration for: $workspaceName" -ForegroundColor Yellow
                    Write-Host "   Workspace ID: $targetWorkspaceId" -ForegroundColor Gray
                    
                    if ($existingIntegrations -and $existingIntegrations.Count -gt 0) {
                        foreach ($integration in $existingIntegrations) {
                            if ($integration.azureMonitorWorkspace -eq $targetWorkspaceId) {
                                $integrationExists = $true
                                break
                            }
                        }
                    }
                    
                    if ($integrationExists) {
                        Write-Host "✓ $workspaceName integration already exists" -ForegroundColor Green
                    } else {
                        Write-Host "$workspaceName integration not found, adding it..." -ForegroundColor Yellow
                        
                        # Parse the Azure Monitor Workspace resource ID to get name and resource group
                        # Format: /subscriptions/{sub}/resourcegroups/{rg}/providers/microsoft.monitor/accounts/{name}
                        $workspaceResourceId = $targetWorkspaceId
                        $resourceIdParts = $workspaceResourceId -split '/'
                        
                        if ($resourceIdParts.Length -ge 9) {
                            $monitorResourceGroup = $resourceIdParts[4]  # Resource group name
                            $monitorName = $resourceIdParts[8]           # Monitor workspace name
                            
                            Write-Host "   Parsed details:" -ForegroundColor Gray
                            Write-Host "     Monitor Name: $monitorName" -ForegroundColor Gray
                            Write-Host "     Monitor Resource Group: $monitorResourceGroup" -ForegroundColor Gray
                            
                            # Add the missing integration with correct parameters
                            $integrationCommand = @(
                                "az", "grafana", "integrations", "monitor", "add",
                                "--name", $GrafanaName,
                                "--resource-group", $ResourceGroupName,
                                "--monitor-name", $monitorName,
                                "--monitor-resource-group-name", $monitorResourceGroup
                            )
                            
                            Write-Host "   Executing: $($integrationCommand -join ' ')" -ForegroundColor Gray
                            $null = & $integrationCommand[0] $integrationCommand[1..($integrationCommand.Length-1)]
                            
                            if ($LASTEXITCODE -eq 0) {
                                Write-Host "   ✓ $workspaceName integration added successfully" -ForegroundColor Green
                            } else {
                                Write-Host "   Warning: Failed to add $workspaceName integration" -ForegroundColor Yellow
                                Write-Host "   You can manually add it using:" -ForegroundColor Gray
                                Write-Host "   az grafana integrations monitor add --name $GrafanaName --resource-group $ResourceGroupName --monitor-name $monitorName --monitor-resource-group-name $monitorResourceGroup" -ForegroundColor Gray
                            }
                        } else {
                            Write-Host "   Warning: Could not parse Azure Monitor Workspace resource ID: $workspaceResourceId" -ForegroundColor Yellow
                            Write-Host "   You can manually add the integration using the Grafana UI or correct CLI parameters" -ForegroundColor Gray
                        }
                    }
                }
                
            } catch {
                Write-Host "Warning: Could not check/configure Azure Monitor Workspace integrations: $($_.Exception.Message)" -ForegroundColor Yellow
                Write-Host "You can manually check integrations using:" -ForegroundColor Gray
                Write-Host "az grafana integrations monitor list --name $GrafanaName --resource-group $ResourceGroupName" -ForegroundColor Gray
            }
        } else {
            Write-Host "`nNo Azure Monitor Workspaces found for integration" -ForegroundColor Yellow
        }
        
        return $script:grafanaOutputs
        
    } catch {
        Write-Host "ERROR: Failed to retrieve existing Azure Managed Grafana properties: $($_.Exception.Message)" -ForegroundColor Red
        throw "Failed to retrieve Azure Managed Grafana properties"
    }
}

function Import-GrafanaDashboards {
    param(
        [string]$GrafanaName,
        [string]$ResourceGroupName
    )
    
    Write-Host "Skipping dashboard import - minimal dashboards not needed" -ForegroundColor Gray
    Write-Host "You can configure dashboards directly in the Grafana UI" -ForegroundColor Gray
}
