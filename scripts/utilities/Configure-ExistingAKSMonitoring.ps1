# Configure-ExistingAKSMonitoring.ps1
# Standalone utility to configure Container Insights and Prometheus monitoring for existing AKS clusters

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$AKSClusterName,
    
    [Parameter(Mandatory = $true)]
    [string]$ResourceGroupName,
    
    [Parameter(Mandatory = $true)]
    [string]$LogAnalyticsWorkspaceResourceId,
    
    [Parameter(Mandatory = $true)]
    [string]$AzureMonitorWorkspaceResourceId,
    
    [switch]$Force,
    [switch]$WhatIf
)

# Import common functions
$scriptRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
. "$scriptRoot\scripts\core\Common-Functions.ps1"

function Test-AKSClusterExists {
    param(
        [string]$ClusterName,
        [string]$ResourceGroup
    )
    
    try {
        $clusterJson = az aks show --resource-group $ResourceGroup --name $ClusterName --output json 2>$null
        return ($LASTEXITCODE -eq 0 -and $clusterJson -and $clusterJson -ne "null")
    } catch {
        return $false
    }
}

function Test-WorkspaceExists {
    param(
        [string]$WorkspaceResourceId
    )
    
    try {
        $workspaceJson = az resource show --ids $WorkspaceResourceId --output json 2>$null
        return ($LASTEXITCODE -eq 0 -and $workspaceJson -and $workspaceJson -ne "null")
    } catch {
        return $false
    }
}

function Get-AKSMonitoringStatus {
    param(
        [string]$ClusterName,
        [string]$ResourceGroup
    )
    
    try {
        Write-Host "Checking current monitoring configuration..." -ForegroundColor Gray
        
        # Get addon profiles
        $addonsJson = az aks show --resource-group $ResourceGroup --name $ClusterName --query "addonProfiles" --output json
        $addons = $addonsJson | ConvertFrom-Json
        
        # Get Azure Monitor profile
        $profileJson = az aks show --resource-group $ResourceGroup --name $ClusterName --query "azureMonitorProfile" --output json
        $profile = if ($profileJson -and $profileJson -ne "null") { $profileJson | ConvertFrom-Json } else { $null }
        
        $status = @{
            ContainerInsights = @{
                Enabled = $false
                WorkspaceId = $null
            }
            PrometheusMetrics = @{
                Enabled = $false
                WorkspaceId = $null
            }
        }
        
        # Check Container Insights
        if ($addons.omsagent) {
            $status.ContainerInsights.Enabled = $addons.omsagent.enabled -eq $true
            $status.ContainerInsights.WorkspaceId = $addons.omsagent.config.logAnalyticsWorkspaceResourceID
        }
        
        # Check Prometheus metrics
        if ($profile -and $profile.metrics) {
            $status.PrometheusMetrics.Enabled = $profile.metrics.enabled -eq $true
            # Note: The workspace ID for Prometheus is stored differently, would need to query AMW association
        }
        
        return $status
    } catch {
        Write-Host "Error checking monitoring status: $($_.Exception.Message)" -ForegroundColor Red
        return $null
    }
}

function Show-MonitoringStatus {
    param($Status)
    
    Write-Host "`n=== Current Monitoring Status ===" -ForegroundColor Cyan
    Write-Host "Container Insights:" -ForegroundColor White
    Write-Host "  Enabled: $($Status.ContainerInsights.Enabled)" -ForegroundColor $(if ($Status.ContainerInsights.Enabled) { "Green" } else { "Red" })
    if ($Status.ContainerInsights.WorkspaceId) {
        Write-Host "  Workspace: $($Status.ContainerInsights.WorkspaceId)" -ForegroundColor Gray
    }
    
    Write-Host "Prometheus Metrics:" -ForegroundColor White
    Write-Host "  Enabled: $($Status.PrometheusMetrics.Enabled)" -ForegroundColor $(if ($Status.PrometheusMetrics.Enabled) { "Green" } else { "Red" })
}

function Configure-ContainerInsights {
    param(
        [string]$ClusterName,
        [string]$ResourceGroup,
        [string]$WorkspaceId,
        [object]$CurrentStatus
    )
    
    $needsConfiguration = $false
    
    if (-not $CurrentStatus.ContainerInsights.Enabled) {
        Write-Host "Container Insights is not enabled." -ForegroundColor Yellow
        $needsConfiguration = $true
    } elseif ($CurrentStatus.ContainerInsights.WorkspaceId -ne $WorkspaceId) {
        Write-Host "Container Insights is configured with wrong workspace." -ForegroundColor Yellow
        Write-Host "  Current: $($CurrentStatus.ContainerInsights.WorkspaceId)" -ForegroundColor Gray
        Write-Host "  Target: $WorkspaceId" -ForegroundColor Gray
        $needsConfiguration = $true
    } else {
        Write-Host "Container Insights is already correctly configured." -ForegroundColor Green
        return $true
    }
    
    if ($WhatIf) {
        Write-Host "WhatIf: Would configure Container Insights with workspace $WorkspaceId" -ForegroundColor Yellow
        return $true
    }
    
    if ($needsConfiguration -and ($Force -or (Read-Host "Configure Container Insights? (y/N)") -eq 'y')) {
        try {
            Write-Host "Configuring Container Insights..." -ForegroundColor Yellow
            
            $result = az aks enable-addons `
                --resource-group $ResourceGroup `
                --name $ClusterName `
                --addons monitoring `
                --workspace-resource-id $WorkspaceId `
                --enable-msi-auth-for-monitoring `
                --output json
            
            if ($LASTEXITCODE -eq 0) {
                Write-Host "Container Insights configured successfully!" -ForegroundColor Green
                return $true
            } else {
                throw "Azure CLI command failed with exit code $LASTEXITCODE"
            }
        } catch {
            Write-Host "Error configuring Container Insights: $($_.Exception.Message)" -ForegroundColor Red
            return $false
        }
    }
    
    return $false
}

function Configure-PrometheusMetrics {
    param(
        [string]$ClusterName,
        [string]$ResourceGroup,
        [string]$WorkspaceId,
        [object]$CurrentStatus
    )
    
    $needsConfiguration = -not $CurrentStatus.PrometheusMetrics.Enabled
    
    if ($needsConfiguration) {
        Write-Host "Prometheus metrics collection is not enabled." -ForegroundColor Yellow
    } else {
        Write-Host "Prometheus metrics collection is already enabled." -ForegroundColor Green
        return $true
    }
    
    if ($WhatIf) {
        Write-Host "WhatIf: Would configure Prometheus metrics with workspace $WorkspaceId" -ForegroundColor Yellow
        return $true
    }
    
    if ($needsConfiguration -and ($Force -or (Read-Host "Configure Prometheus metrics? (y/N)") -eq 'y')) {
        try {
            Write-Host "Configuring Prometheus metrics..." -ForegroundColor Yellow
            
            $result = az aks update `
                --resource-group $ResourceGroup `
                --name $ClusterName `
                --enable-azure-monitor-metrics `
                --azure-monitor-workspace-resource-id $WorkspaceId `
                --output json
            
            if ($LASTEXITCODE -eq 0) {
                Write-Host "Prometheus metrics configured successfully!" -ForegroundColor Green
                return $true
            } else {
                throw "Azure CLI command failed with exit code $LASTEXITCODE"
            }
        } catch {
            Write-Host "Error configuring Prometheus metrics: $($_.Exception.Message)" -ForegroundColor Red
            return $false
        }
    }
    
    return $false
}

# Main execution
Write-Host "=== AKS Monitoring Configuration Utility ===" -ForegroundColor Cyan
Write-Host "Cluster: $AKSClusterName" -ForegroundColor Gray
Write-Host "Resource Group: $ResourceGroupName" -ForegroundColor Gray
Write-Host "Log Analytics Workspace: $LogAnalyticsWorkspaceResourceId" -ForegroundColor Gray
Write-Host "Azure Monitor Workspace: $AzureMonitorWorkspaceResourceId" -ForegroundColor Gray

if ($WhatIf) {
    Write-Host "`nRunning in WhatIf mode - no changes will be made" -ForegroundColor Yellow
}

# Validate prerequisites
Write-Host "`n=== Validating Prerequisites ===" -ForegroundColor Cyan

if (-not (Test-AKSClusterExists -ClusterName $AKSClusterName -ResourceGroup $ResourceGroupName)) {
    Write-Host "ERROR: AKS cluster '$AKSClusterName' not found in resource group '$ResourceGroupName'" -ForegroundColor Red
    exit 1
}
Write-Host "AKS cluster exists: $AKSClusterName" -ForegroundColor Green

if (-not (Test-WorkspaceExists -WorkspaceResourceId $LogAnalyticsWorkspaceResourceId)) {
    Write-Host "ERROR: Log Analytics workspace not found: $LogAnalyticsWorkspaceResourceId" -ForegroundColor Red
    exit 1
}
Write-Host "Log Analytics workspace exists" -ForegroundColor Green

if (-not (Test-WorkspaceExists -WorkspaceResourceId $AzureMonitorWorkspaceResourceId)) {
    Write-Host "ERROR: Azure Monitor workspace not found: $AzureMonitorWorkspaceResourceId" -ForegroundColor Red
    exit 1
}
Write-Host "Azure Monitor workspace exists" -ForegroundColor Green

# Get current monitoring status
$currentStatus = Get-AKSMonitoringStatus -ClusterName $AKSClusterName -ResourceGroup $ResourceGroupName
if (-not $currentStatus) {
    Write-Host "ERROR: Failed to retrieve current monitoring status" -ForegroundColor Red
    exit 1
}

Show-MonitoringStatus -Status $currentStatus

# Configure monitoring components
Write-Host "`n=== Configuring Monitoring ===" -ForegroundColor Cyan

$containerInsightsSuccess = Configure-ContainerInsights -ClusterName $AKSClusterName -ResourceGroup $ResourceGroupName -WorkspaceId $LogAnalyticsWorkspaceResourceId -CurrentStatus $currentStatus

$prometheusSuccess = Configure-PrometheusMetrics -ClusterName $AKSClusterName -ResourceGroup $ResourceGroupName -WorkspaceId $AzureMonitorWorkspaceResourceId -CurrentStatus $currentStatus

# Final status check
if (-not $WhatIf) {
    Write-Host "`n=== Final Status Check ===" -ForegroundColor Cyan
    $finalStatus = Get-AKSMonitoringStatus -ClusterName $AKSClusterName -ResourceGroup $ResourceGroupName
    Show-MonitoringStatus -Status $finalStatus
}

# Summary
Write-Host "`n=== Configuration Summary ===" -ForegroundColor Cyan
if ($WhatIf) {
    Write-Host "WhatIf mode completed - no changes were made" -ForegroundColor Yellow
} else {
    Write-Host "Container Insights: $(if ($containerInsightsSuccess) { 'SUCCESS' } else { 'FAILED' })" -ForegroundColor $(if ($containerInsightsSuccess) { 'Green' } else { 'Red' })
    Write-Host "Prometheus Metrics: $(if ($prometheusSuccess) { 'SUCCESS' } else { 'FAILED' })" -ForegroundColor $(if ($prometheusSuccess) { 'Green' } else { 'Red' })
    
    if ($containerInsightsSuccess -and $prometheusSuccess) {
        Write-Host "`nAll monitoring components configured successfully!" -ForegroundColor Green
    } elseif ($containerInsightsSuccess -or $prometheusSuccess) {
        Write-Host "`nPartial configuration completed. Some components may need manual configuration." -ForegroundColor Yellow
    } else {
        Write-Host "`nConfiguration failed. Manual intervention may be required." -ForegroundColor Red
    }
}
