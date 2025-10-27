# Resource Existence and Validation Utilities
# Functions to check if Azure resources exist and retrieve their properties

param(
    [Parameter(Mandatory = $false)]
    [string]$BaseName,
    
    [Parameter(Mandatory = $false)]
    [string]$SubscriptionId,
    
    [Parameter(Mandatory = $false)]
    [string]$Region
)

# Import common functions
$commonFunctionsPath = Join-Path $PSScriptRoot "..\core\Common-Functions.ps1"
if (Test-Path $commonFunctionsPath) {
    . $commonFunctionsPath
} else {
    Write-Warning "Common-Functions.ps1 not found at: $commonFunctionsPath"
}

# Function to check if Log Analytics workspace exists
function Test-LogAnalyticsExists {
    param(
        [string]$BaseName
    )
    
    $resourceGroupName = "$BaseName-rg"
    $workspaceName = "$BaseName-law"
    
    try {
        $rgExists = az group show --name $resourceGroupName --query "name" --output tsv 2>$null
        if (-not $rgExists) {
            return $false
        }
        
        $workspaceExists = az monitor log-analytics workspace show --workspace-name $workspaceName --resource-group $resourceGroupName --query "name" --output tsv 2>$null
        return [bool]$workspaceExists
    } catch {
        return $false
    }
}

# Function to check if Azure Monitor workspace exists
function Test-AzureMonitorWorkspaceExists {
    param(
        [string]$BaseName
    )
    
    $resourceGroupName = "$BaseName-rg"
    $workspaceName = "$BaseName-amw"
    
    try {
        $rgExists = az group show --name $resourceGroupName --query "name" --output tsv 2>$null
        if (-not $rgExists) {
            return $false
        }
        
        $workspaceExists = az monitor account show --name $workspaceName --resource-group $resourceGroupName --query "name" --output tsv 2>$null
        return [bool]$workspaceExists
    } catch {
        return $false
    }
}

# Function to check if Application Insights exists (from original script)
function Test-AppInsightsExists {
    param([string]$BaseName)
    
    $resourceGroupName = "$BaseName-rg"
    $applicationInsightsName = "$BaseName-ai"
    
    Write-Host "Debug: Checking if App Insights exists..." -ForegroundColor Gray
    Write-Host "Debug: Resource Group = '$resourceGroupName'" -ForegroundColor Gray
    Write-Host "Debug: App Insights Name = '$applicationInsightsName'" -ForegroundColor Gray
    
    # First check if resource group exists
    $rgExists = az group show --name $resourceGroupName --query "name" --output tsv 2>$null
    Write-Host "Debug: Resource Group exists = '$rgExists'" -ForegroundColor Gray
    if (-not $rgExists) {
        Write-Host "Debug: Resource Group not found, returning false" -ForegroundColor Gray
        return $false
    }
    
    # Store original error action preference
    $originalErrorActionPreference = $ErrorActionPreference
    $ErrorActionPreference = "SilentlyContinue"
    
    try {
        # Method 1: Try direct App Insights query (suppress all output including warnings)
        Write-Host "Debug: Method 1 - Direct App Insights query" -ForegroundColor Gray
        $env:AZURE_CORE_ONLY_SHOW_ERRORS = "true"
        $process = Start-Process -FilePath "az" -ArgumentList @("monitor", "app-insights", "component", "show", "--app", $applicationInsightsName, "--resource-group", $resourceGroupName, "--query", "name", "--output", "tsv") -NoNewWindow -Wait -PassThru -RedirectStandardOutput "$env:TEMP\ai_check_stdout.txt" -RedirectStandardError "$env:TEMP\ai_check_stderr.txt"
        $aiResult = Get-Content -Path "$env:TEMP\ai_check_stdout.txt" -ErrorAction SilentlyContinue
        
        Write-Host "Debug: Method 1 process exit code = $($process.ExitCode)" -ForegroundColor Gray
        Write-Host "Debug: Method 1 result = '$aiResult'" -ForegroundColor Gray
        
        if ($process.ExitCode -eq 0 -and $aiResult -and $aiResult.Trim() -ne "") {
            Write-Host "Debug: Method 1 succeeded, App Insights exists" -ForegroundColor Gray
            Write-Host "✅ Application Insights '$applicationInsightsName' found in resource group '$resourceGroupName'" -ForegroundColor Green
            Remove-Item -Path "$env:TEMP\ai_check_stdout.txt", "$env:TEMP\ai_check_stderr.txt" -ErrorAction SilentlyContinue
            $env:AZURE_CORE_ONLY_SHOW_ERRORS = $null
            $ErrorActionPreference = $originalErrorActionPreference
            return $true
        }
        
        # Method 2: Try generic resource query 
        Write-Host "Debug: Method 2 - Generic resource query" -ForegroundColor Gray
        $process2 = Start-Process -FilePath "az" -ArgumentList @("resource", "show", "--name", $applicationInsightsName, "--resource-group", $resourceGroupName, "--resource-type", "Microsoft.Insights/components", "--query", "name", "--output", "tsv") -NoNewWindow -Wait -PassThru -RedirectStandardOutput "$env:TEMP\res_check_stdout.txt" -RedirectStandardError "$env:TEMP\res_check_stderr.txt"
        $resResult = Get-Content -Path "$env:TEMP\res_check_stdout.txt" -ErrorAction SilentlyContinue
        
        Write-Host "Debug: Method 2 process exit code = $($process2.ExitCode)" -ForegroundColor Gray
        Write-Host "Debug: Method 2 result = '$resResult'" -ForegroundColor Gray
        
        if ($process2.ExitCode -eq 0 -and $resResult -and $resResult.Trim() -ne "") {
            Write-Host "Debug: Method 2 succeeded, App Insights exists as generic resource" -ForegroundColor Gray
            Write-Host "✅ Application Insights '$applicationInsightsName' found in resource group '$resourceGroupName'" -ForegroundColor Green
            Remove-Item -Path "$env:TEMP\ai_check_stdout.txt", "$env:TEMP\ai_check_stderr.txt", "$env:TEMP\res_check_stdout.txt", "$env:TEMP\res_check_stderr.txt" -ErrorAction SilentlyContinue
            $env:AZURE_CORE_ONLY_SHOW_ERRORS = $null
            $ErrorActionPreference = $originalErrorActionPreference
            return $true
        }
        
        # Method 3: Try listing all Application Insights components
        Write-Host "Debug: Method 3 - List all App Insights components" -ForegroundColor Gray
        $process3 = Start-Process -FilePath "az" -ArgumentList @("resource", "list", "--resource-group", $resourceGroupName, "--resource-type", "Microsoft.Insights/components", "--query", "[].name", "--output", "tsv") -NoNewWindow -Wait -PassThru -RedirectStandardOutput "$env:TEMP\list_check_stdout.txt" -RedirectStandardError "$env:TEMP\list_check_stderr.txt"
        $listResult = Get-Content -Path "$env:TEMP\list_check_stdout.txt" -ErrorAction SilentlyContinue
        
        Write-Host "Debug: Method 3 process exit code = $($process3.ExitCode)" -ForegroundColor Gray
        Write-Host "Debug: Method 3 result = '$listResult'" -ForegroundColor Gray
        
        if ($process3.ExitCode -eq 0 -and $listResult -and $listResult -contains $applicationInsightsName) {
            Write-Host "Debug: Method 3 succeeded, App Insights found in list" -ForegroundColor Gray
            Write-Host "✅ Application Insights '$applicationInsightsName' found in resource group '$resourceGroupName'" -ForegroundColor Green
            Remove-Item -Path "$env:TEMP\ai_check_stdout.txt", "$env:TEMP\ai_check_stderr.txt", "$env:TEMP\res_check_stdout.txt", "$env:TEMP\res_check_stderr.txt", "$env:TEMP\list_check_stdout.txt", "$env:TEMP\list_check_stderr.txt" -ErrorAction SilentlyContinue
            $env:AZURE_CORE_ONLY_SHOW_ERRORS = $null
            $ErrorActionPreference = $originalErrorActionPreference
            return $true
        }
        
        Write-Host "Debug: All methods failed, App Insights does not exist" -ForegroundColor Gray
        Write-Host "❌ Application Insights '$applicationInsightsName' not found in resource group '$resourceGroupName'" -ForegroundColor Yellow
        
        # Clean up temp files
        Remove-Item -Path "$env:TEMP\ai_check_stdout.txt", "$env:TEMP\ai_check_stderr.txt", "$env:TEMP\res_check_stdout.txt", "$env:TEMP\res_check_stderr.txt", "$env:TEMP\list_check_stdout.txt", "$env:TEMP\list_check_stderr.txt" -ErrorAction SilentlyContinue
        
        return $false
        
    } catch {
        Write-Host "Debug: Exception occurred = $($_.Exception.Message)" -ForegroundColor Yellow
        Write-Host "❌ Error checking Application Insights existence, assuming it doesn't exist" -ForegroundColor Yellow
        return $false
    } finally {
        # Restore original settings
        $env:AZURE_CORE_ONLY_SHOW_ERRORS = $null
        $ErrorActionPreference = $originalErrorActionPreference
        # Clean up any remaining temp files
        Remove-Item -Path "$env:TEMP\ai_check_stdout.txt", "$env:TEMP\ai_check_stderr.txt", "$env:TEMP\res_check_stdout.txt", "$env:TEMP\res_check_stderr.txt", "$env:TEMP\list_check_stdout.txt", "$env:TEMP\list_check_stderr.txt" -ErrorAction SilentlyContinue
    }
}

# Function to check if AKS exists
function Test-AksExists {
    param([string]$BaseName)
    
    $resourceGroupName = "$BaseName-rg"
    $aksClusterName = "$BaseName-aks"
    
    try {
        $rgExists = az group show --name $resourceGroupName --query "name" --output tsv 2>$null
        if (-not $rgExists) {
            return $false
        }
        
        $aksExists = az aks show --name $aksClusterName --resource-group $resourceGroupName --query "name" --output tsv 2>$null
        return [bool]$aksExists
    } catch {
        return $false
    }
}

# Function to check if Grafana exists
function Test-GrafanaExists {
    param([string]$BaseName)
    
    $resourceGroupName = "$BaseName-rg"
    
    # The Grafana name is truncated to fit the 23 character limit
    $maxGrafanaNameLength = 23
    $grafanaSuffix = '-grafana'
    $maxBasenameLength = $maxGrafanaNameLength - $grafanaSuffix.Length
    $truncatedBasename = if ($BaseName.Length -gt $maxBasenameLength) { $BaseName.Substring(0, $maxBasenameLength) } else { $BaseName }
    $grafanaName = "$truncatedBasename$grafanaSuffix"
    
    try {
        $rgExists = az group show --name $resourceGroupName --query "name" --output tsv 2>$null
        if (-not $rgExists) {
            return $false
        }
        
        $grafanaExists = az grafana show --name $grafanaName --resource-group $resourceGroupName --query "name" --output tsv 2>$null
        return [bool]$grafanaExists
    } catch {
        return $false
    }
}

# Function to perform comprehensive resource existence check
function Test-AllResourcesExist {
    param(
        [string]$BaseName
    )
    
    Write-Host "`n=== Comprehensive Resource Existence Check ===" -ForegroundColor Cyan
    Write-Host "Checking for existing Azure Monitor demo resources..." -ForegroundColor Gray
    
    $results = @{
        ResourceGroup = $false
        LogAnalytics = $false
        AzureMonitorWorkspace = $false
        ApplicationInsights = $false
        AKS = $false
        Grafana = $false
    }
    
    $resourceGroupName = "$BaseName-rg"
    
    # Check resource group
    $rgExists = az group exists --name $resourceGroupName --output tsv
    $results.ResourceGroup = ($rgExists -eq "true")
    Write-Host "Resource Group ($resourceGroupName): $(if ($results.ResourceGroup) { '✅ EXISTS' } else { '❌ NOT FOUND' })" -ForegroundColor $(if ($results.ResourceGroup) { 'Green' } else { 'Gray' })
    
    if ($results.ResourceGroup) {
        # Check Log Analytics
        $results.LogAnalytics = Test-LogAnalyticsExists -BaseName $BaseName
        Write-Host "Log Analytics Workspace: $(if ($results.LogAnalytics) { '✅ EXISTS' } else { '❌ NOT FOUND' })" -ForegroundColor $(if ($results.LogAnalytics) { 'Green' } else { 'Gray' })
        
        # Check Azure Monitor Workspace
        $results.AzureMonitorWorkspace = Test-AzureMonitorWorkspaceExists -BaseName $BaseName
        Write-Host "Azure Monitor Workspace: $(if ($results.AzureMonitorWorkspace) { '✅ EXISTS' } else { '❌ NOT FOUND' })" -ForegroundColor $(if ($results.AzureMonitorWorkspace) { 'Green' } else { 'Gray' })
        
        # Check Application Insights
        $results.ApplicationInsights = Test-AppInsightsExists -BaseName $BaseName
        Write-Host "Application Insights: $(if ($results.ApplicationInsights) { '✅ EXISTS' } else { '❌ NOT FOUND' })" -ForegroundColor $(if ($results.ApplicationInsights) { 'Green' } else { 'Gray' })
        
        # Check AKS
        $results.AKS = Test-AksExists -BaseName $BaseName
        Write-Host "AKS Cluster: $(if ($results.AKS) { '✅ EXISTS' } else { '❌ NOT FOUND' })" -ForegroundColor $(if ($results.AKS) { 'Green' } else { 'Gray' })
        
        # Check Grafana
        $results.Grafana = Test-GrafanaExists -BaseName $BaseName
        Write-Host "Grafana Workspace: $(if ($results.Grafana) { '✅ EXISTS' } else { '❌ NOT FOUND' })" -ForegroundColor $(if ($results.Grafana) { 'Green' } else { 'Gray' })
    }
    
    # Summary
    $existingCount = ($results.Values | Where-Object { $_ -eq $true }).Count
    $totalCount = $results.Count
    
    Write-Host "`nResource Summary: $existingCount/$totalCount resources exist" -ForegroundColor Cyan
    
    return $results
}

# Functions are automatically available when this script is dot-sourced
