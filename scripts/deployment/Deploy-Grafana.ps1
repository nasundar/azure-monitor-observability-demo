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
        [string]$AksSystemAssignedPrincipalId = "",
        [string]$ExistingGrafanaResourceId = ""
    )
    
    # Check if we should reuse an existing Grafana instance
    if (-not [string]::IsNullOrEmpty($ExistingGrafanaResourceId)) {
        Write-Host "Using existing Grafana instance: $ExistingGrafanaResourceId" -ForegroundColor Cyan
        
        # Parse the resource ID to get Grafana name and resource group
        $resourceIdParts = $ExistingGrafanaResourceId -split '/'
        if ($resourceIdParts.Length -ge 9) {
            $existingGrafanaRG = $resourceIdParts[4]  # Resource group name
            $existingGrafanaName = $resourceIdParts[8]  # Grafana name
            
            Write-Host "Grafana Name: $existingGrafanaName" -ForegroundColor Gray
            Write-Host "Grafana Resource Group: $existingGrafanaRG" -ForegroundColor Gray
            
            # Configure existing Grafana with Azure Monitor Workspaces and permissions
            return Set-ExistingGrafanaConfiguration -GrafanaName $existingGrafanaName -GrafanaResourceGroup $existingGrafanaRG -ResourceGroupName $ResourceGroupName -AzureMonitorWorkspaceOutputs $AzureMonitorWorkspaceOutputs -AppInsightsOutputs $AppInsightsOutputs
        } else {
            Write-Host "ERROR: Invalid Grafana resource ID format: $ExistingGrafanaResourceId" -ForegroundColor Red
            throw "Invalid Grafana resource ID format"
        }
    }
    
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

# Helper function to create consistent Grafana outputs
function New-GrafanaOutputs {
    param(
        [string]$GrafanaName,
        [string]$GrafanaResourceGroup,
        [string]$GrafanaUrl
    )
    
    return @{
        grafanaName = @{ value = $GrafanaName }
        grafanaResourceGroup = @{ value = $GrafanaResourceGroup }
        grafanaUrl = @{ value = $GrafanaUrl }
        endpoint = @{ value = $GrafanaUrl }
    }
}

# Helper function to get workspaces that need to be integrated
function Get-WorkspacesToIntegrate {
    param(
        [hashtable]$AzureMonitorWorkspaceOutputs,
        [hashtable]$AppInsightsOutputs
    )
    
    $workspaces = @()
    
    # Add Container Insights AMW if available (uses azureMonitorWorkspaceId property)
    if ($AzureMonitorWorkspaceOutputs.azureMonitorWorkspaceId -and $AzureMonitorWorkspaceOutputs.azureMonitorWorkspaceId.value) {
        $workspaces += @{
            Name = "Container Insights AMW"
            ResourceId = $AzureMonitorWorkspaceOutputs.azureMonitorWorkspaceId.value
        }
    }
    
    # Add Application Insights AMW if available and different from Container Insights AMW
    if ($AppInsightsOutputs.azureMonitorWorkspaceId -and $AppInsightsOutputs.azureMonitorWorkspaceId.value) {
        $appInsightsAMW = $AppInsightsOutputs.azureMonitorWorkspaceId.value
        $containerInsightsAMW = if ($AzureMonitorWorkspaceOutputs.azureMonitorWorkspaceId) { $AzureMonitorWorkspaceOutputs.azureMonitorWorkspaceId.value } else { "" }
        
        if ($appInsightsAMW -ne $containerInsightsAMW) {
            $workspaces += @{
                Name = "Application Insights AMW"
                ResourceId = $appInsightsAMW
            }
        }
    }
    
    return $workspaces
}

# Helper function to set Grafana permissions on resource groups
function Set-GrafanaPermissions {
    param(
        [string]$GrafanaManagedIdentityId,
        [array]$ResourceGroups
    )
    
    foreach ($rgName in $ResourceGroups) {
        Write-Host "`nAssigning permissions to resource group: $rgName" -ForegroundColor Yellow
        
        # Assign Monitoring Reader role for Grafana to read Azure Monitor data
        Write-Host "Assigning 'Monitoring Reader' role..." -ForegroundColor Gray
        az role assignment create --assignee $GrafanaManagedIdentityId --role "Monitoring Reader" --scope "/subscriptions/$((az account show --query id -o tsv))/resourceGroups/$rgName" --output none 2>$null
        
        # Assign Grafana Admin role for dashboard management
        Write-Host "Assigning 'Grafana Admin' role..." -ForegroundColor Gray
        az role assignment create --assignee $GrafanaManagedIdentityId --role "Grafana Admin" --scope "/subscriptions/$((az account show --query id -o tsv))/resourceGroups/$rgName" --output none 2>$null
        
        Write-Host "Permissions assigned to $rgName" -ForegroundColor Green
    }
}

# Helper function to check if Azure Monitor Workspace is already integrated
function Test-AzureMonitorWorkspaceIntegration {
    param(
        [string]$GrafanaName,
        [string]$GrafanaResourceGroup,
        [string]$MonitorName,
        [string]$MonitorResourceGroup
    )
    
    try {
        Write-Host "   Debug: Checking integrations for Grafana: $GrafanaName in RG: $GrafanaResourceGroup" -ForegroundColor DarkGray
        $integrationJson = az grafana integrations monitor list --name $GrafanaName --resource-group $GrafanaResourceGroup --output json 2>$null
        
        if ([string]::IsNullOrEmpty($integrationJson)) {
            Write-Host "   Debug: No existing integrations found" -ForegroundColor DarkGray
            return $false
        }
        
        $existingIntegrations = $integrationJson | ConvertFrom-Json
        Write-Host "   Debug: Found $($existingIntegrations.Count) existing integration(s)" -ForegroundColor DarkGray
        
        if ($existingIntegrations -and $existingIntegrations.Count -gt 0) {
            foreach ($integration in $existingIntegrations) {
                Write-Host "   Debug: Checking integration - Workspace: $($integration.azureMonitorWorkspace.workspaceName), RG: $($integration.azureMonitorWorkspace.resourceGroup)" -ForegroundColor DarkGray
                
                if ($integration.azureMonitorWorkspace.workspaceName -eq $MonitorName -and 
                    $integration.azureMonitorWorkspace.resourceGroup -eq $MonitorResourceGroup) {
                    Write-Host "   Debug: Found matching integration!" -ForegroundColor DarkGray
                    return $true
                }
            }
        }
        
        Write-Host "   Debug: No matching integration found" -ForegroundColor DarkGray
        return $false
    } catch {
        Write-Host "   Debug: Error checking integrations: $($_.Exception.Message)" -ForegroundColor DarkGray
        # If we can't check, assume it's not integrated and let the add command handle it
        return $false
    }
}

# Helper function to configure Azure Monitor Workspace integrations
function Set-AzureMonitorWorkspaceIntegrations {
    param(
        [string]$GrafanaName,
        [string]$GrafanaResourceGroup,
        [array]$WorkspacesToIntegrate
    )
    
    if ($WorkspacesToIntegrate.Count -eq 0) {
        Write-Host "No Azure Monitor Workspaces to integrate" -ForegroundColor Gray
        return
    }
    
    Write-Host "`nConfiguring Azure Monitor Workspace integrations..." -ForegroundColor Yellow
    Write-Host "Found $($WorkspacesToIntegrate.Count) workspace(s) to integrate" -ForegroundColor Gray
    
    for ($i = 0; $i -lt $WorkspacesToIntegrate.Count; $i++) {
        $workspace = $WorkspacesToIntegrate[$i]
        $workspaceName = $workspace.Name
        $workspaceResourceId = $workspace.ResourceId
        
        Write-Host "`nConfiguring integration for: $workspaceName ($($i + 1)/$($WorkspacesToIntegrate.Count))" -ForegroundColor Cyan
        Write-Host "   Workspace ID: $workspaceResourceId" -ForegroundColor Gray
        
        # Add delay between integrations to prevent conflicts
        if ($i -gt 0) {
            Write-Host "   Waiting for Grafana to be ready for next integration..." -ForegroundColor Gray
            $ready = Wait-ForGrafanaReady -GrafanaName $GrafanaName -GrafanaResourceGroup $GrafanaResourceGroup
            if (-not $ready) {
                Write-Host "   Skipping $workspaceName integration due to Grafana not being ready" -ForegroundColor Yellow
                continue
            }
        }
        
        try {
            # Parse the Azure Monitor Workspace resource ID to get name and resource group
            $resourceIdParts = $workspaceResourceId -split '/'
            
            if ($resourceIdParts.Length -ge 9) {
                $monitorResourceGroup = $resourceIdParts[4]
                $monitorName = $resourceIdParts[8]
                
                Write-Host "   Monitor Name: $monitorName" -ForegroundColor Gray
                Write-Host "   Monitor Resource Group: $monitorResourceGroup" -ForegroundColor Gray
                
                # Check if this workspace is already integrated
                Write-Host "   Checking if workspace is already integrated..." -ForegroundColor Gray
                $isAlreadyIntegrated = Test-AzureMonitorWorkspaceIntegration -GrafanaName $GrafanaName -GrafanaResourceGroup $GrafanaResourceGroup -MonitorName $monitorName -MonitorResourceGroup $monitorResourceGroup
                
                if ($isAlreadyIntegrated) {
                    Write-Host "   Workspace is already integrated, skipping" -ForegroundColor Green
                    continue
                }
                
                # Add Azure Monitor Workspace integration
                $integrationCommand = @(
                    "az", "grafana", "integrations", "monitor", "add",
                    "--name", $GrafanaName,
                    "--resource-group", $GrafanaResourceGroup,
                    "--monitor-name", $monitorName,
                    "--monitor-resource-group", $monitorResourceGroup,
                    "--output", "none"
                )
                
                Write-Host "   Executing: $($integrationCommand -join ' ')" -ForegroundColor Gray
                
                # Retry the integration command up to 3 times if it fails due to resource state
                $maxRetries = 3
                $success = $false
                
                for ($retry = 1; $retry -le $maxRetries; $retry++) {
                    $output = & $integrationCommand[0] $integrationCommand[1..($integrationCommand.Length-1)] 2>&1
                    
                    if ($LASTEXITCODE -eq 0) {
                        Write-Host "   Integration configured for $workspaceName" -ForegroundColor Green
                        $success = $true
                        # Add a small delay after successful integration to prevent conflicts
                        if ($i -lt ($WorkspacesToIntegrate.Count - 1)) {
                            Start-Sleep -Seconds 10
                        }
                        break
                    } else {
                        # Check if the error is because the workspace is already linked
                        $errorMessage = $output -join " "
                        if ($errorMessage -match "already linked" -or $errorMessage -match "already integrated") {
                            Write-Host "   Workspace is already integrated (detected from error message)" -ForegroundColor Green
                            $success = $true
                            break
                        }
                        
                        if ($retry -lt $maxRetries) {
                            Write-Host "   Integration attempt $retry failed, waiting 30 seconds before retry..." -ForegroundColor Yellow
                            Start-Sleep -Seconds 30
                        } else {
                            Write-Host "   Integration failed after $maxRetries attempts for $workspaceName" -ForegroundColor Yellow
                        }
                    }
                }
            } else {
                Write-Host "   Warning: Invalid workspace resource ID format: $workspaceResourceId" -ForegroundColor Yellow
            }
        } catch {
            Write-Host "   Warning: Could not configure integration for $workspaceName`: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
}

# Helper function to wait for Grafana to be ready for operations
function Wait-ForGrafanaReady {
    param(
        [string]$GrafanaName,
        [string]$GrafanaResourceGroup,
        [int]$MaxWaitMinutes = 5
    )
    
    $maxWaitSeconds = $MaxWaitMinutes * 60
    $waitSeconds = 0
    $checkInterval = 30
    
    Write-Host "   Waiting for Grafana to be ready (max $MaxWaitMinutes minutes)..." -ForegroundColor Gray
    
    while ($waitSeconds -lt $maxWaitSeconds) {
        try {
            $grafana = az grafana show --name $GrafanaName --resource-group $GrafanaResourceGroup --output json | ConvertFrom-Json
            if ($grafana -and $grafana.provisioningState -eq "Succeeded") {
                Write-Host "   Grafana is ready" -ForegroundColor Green
                return $true
            }
        } catch {
            # Continue waiting if there's an error checking status
        }
        
        Start-Sleep -Seconds $checkInterval
        $waitSeconds += $checkInterval
        Write-Host "   Still waiting... ($waitSeconds/$maxWaitSeconds seconds)" -ForegroundColor Gray
    }
    
    Write-Host "   Grafana readiness check timed out after $MaxWaitMinutes minutes" -ForegroundColor Yellow
    return $false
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
        
        # Get Grafana managed identity for permissions
        $grafanaManagedIdentityId = $grafanaDetails.identity.principalId
        Write-Host "Grafana Managed Identity ID: $grafanaManagedIdentityId" -ForegroundColor Gray
        
        # Set up permissions
        $resourceGroups = @($ResourceGroupName)
        Set-GrafanaPermissions -GrafanaManagedIdentityId $grafanaManagedIdentityId -ResourceGroups $resourceGroups
        
        # Get workspaces to integrate
        $workspacesToIntegrate = Get-WorkspacesToIntegrate -AzureMonitorWorkspaceOutputs $AzureMonitorWorkspaceOutputs -AppInsightsOutputs $AppInsightsOutputs
        
        # Configure Azure Monitor Workspace integrations
        Set-AzureMonitorWorkspaceIntegrations -GrafanaName $GrafanaName -GrafanaResourceGroup $ResourceGroupName -WorkspacesToIntegrate $workspacesToIntegrate
        
        # Return outputs using helper function
        $grafanaUrl = "https://$($grafanaDetails.properties.endpoint)"
        $script:grafanaOutputs = New-GrafanaOutputs -GrafanaName $GrafanaName -GrafanaResourceGroup $ResourceGroupName -GrafanaUrl $grafanaUrl
        # Return outputs using helper function
        $grafanaUrl = "https://$($grafanaDetails.properties.endpoint)"
        $script:grafanaOutputs = New-GrafanaOutputs -GrafanaName $GrafanaName -GrafanaResourceGroup $ResourceGroupName -GrafanaUrl $grafanaUrl
        
        Write-Host "   Grafana Name: $($script:grafanaOutputs.grafanaName.value)" -ForegroundColor Gray
        Write-Host "   Grafana URL: $($script:grafanaOutputs.grafanaUrl.value)" -ForegroundColor Gray
        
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
        $script:grafanaOutputs = New-GrafanaOutputs -GrafanaName $existingGrafana.name -GrafanaResourceGroup $ResourceGroupName -GrafanaUrl "https://$($existingGrafana.name).grafana.azure.com"
        
        Write-Host "Successfully retrieved existing Azure Managed Grafana properties" -ForegroundColor Green
        Write-Host "   Grafana Name: $($script:grafanaOutputs.grafanaName.value)" -ForegroundColor Gray
        Write-Host "   Grafana URL: $($script:grafanaOutputs.grafanaUrl.value)" -ForegroundColor Gray
        
        # Get Grafana managed identity for permissions
        $grafanaManagedIdentityId = $existingGrafana.identity.principalId
        Write-Host "Grafana Managed Identity ID: $grafanaManagedIdentityId" -ForegroundColor Gray
        
        # Set up permissions if needed
        $resourceGroups = @($ResourceGroupName)
        Set-GrafanaPermissions -GrafanaManagedIdentityId $grafanaManagedIdentityId -ResourceGroups $resourceGroups
        
        # Get workspaces to integrate
        $workspacesToIntegrate = Get-WorkspacesToIntegrate -AzureMonitorWorkspaceOutputs $AzureMonitorWorkspaceOutputs -AppInsightsOutputs $AppInsightsOutputs
        
        # Configure Azure Monitor Workspace integrations
        Set-AzureMonitorWorkspaceIntegrations -GrafanaName $GrafanaName -GrafanaResourceGroup $ResourceGroupName -WorkspacesToIntegrate $workspacesToIntegrate
        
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

# Function to configure existing Grafana instance with Azure Monitor Workspaces
function Set-ExistingGrafanaConfiguration {
    param(
        [string]$GrafanaName,
        [string]$GrafanaResourceGroup,
        [string]$ResourceGroupName,
        [hashtable]$AzureMonitorWorkspaceOutputs = @{},
        [hashtable]$AppInsightsOutputs = @{}
    )
    
    Write-Host "`nConfiguring existing Grafana instance: $GrafanaName" -ForegroundColor Yellow
    
    try {
        # Get Grafana managed identity
        $grafana = az grafana show --name $GrafanaName --resource-group $GrafanaResourceGroup --output json | ConvertFrom-Json
        if (-not $grafana) {
            throw "Could not retrieve Grafana instance: $GrafanaName"
        }
        
        $grafanaManagedIdentityId = $grafana.identity.principalId
        Write-Host "Grafana Managed Identity ID: $grafanaManagedIdentityId" -ForegroundColor Gray
        
        # Set up permissions for both resource groups
        $resourceGroups = @($ResourceGroupName, $GrafanaResourceGroup)
        Set-GrafanaPermissions -GrafanaManagedIdentityId $grafanaManagedIdentityId -ResourceGroups $resourceGroups
        
        # Get workspaces to integrate
        $workspacesToIntegrate = Get-WorkspacesToIntegrate -AzureMonitorWorkspaceOutputs $AzureMonitorWorkspaceOutputs -AppInsightsOutputs $AppInsightsOutputs
        
        # Configure Azure Monitor Workspace integrations
        Set-AzureMonitorWorkspaceIntegrations -GrafanaName $GrafanaName -GrafanaResourceGroup $GrafanaResourceGroup -WorkspacesToIntegrate $workspacesToIntegrate
        
        # Return Grafana outputs
        return New-GrafanaOutputs -GrafanaName $GrafanaName -GrafanaResourceGroup $GrafanaResourceGroup -GrafanaUrl "https://$($GrafanaName).grafana.azure.com"
        
    } catch {
        Write-Host "ERROR: Failed to configure existing Grafana instance: $($_.Exception.Message)" -ForegroundColor Red
        throw
    }
}


