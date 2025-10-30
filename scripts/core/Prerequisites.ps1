# Prerequisites Setup Script
# Handles Azure CLI extensions, feature registration, and resource provider setup

param(
    [Parameter(Mandatory = $true)]
    [string]$SubscriptionId,
    
    [Parameter(Mandatory = $false)]
    [bool]$WaitForFeatures = $true
)

# Import common functions
. "$PSScriptRoot\..\core\Common-Functions.ps1"

# Function to check feature registration status
function Wait-ForFeatureRegistration {
    param([int]$TimeoutMinutes = 15)
    
    Write-Host "`n=== Checking Feature Registration Status ===" -ForegroundColor Cyan
    
    $features = @(
        "Microsoft.ContainerService/AzureMonitorAppMonitoringPreview",
        "Microsoft.Insights/OtlpApplicationInsights",
        "Microsoft.Insights/testingLogsOtelManagedResourcesEnabled"
    )
    
    $timeout = (Get-Date).AddMinutes($TimeoutMinutes)
    $allRegistered = $false
    
    while ((Get-Date) -lt $timeout -and -not $allRegistered) {
        $allRegistered = $true
        
        foreach ($feature in $features) {
            $status = az feature show --name $feature.Split('/')[1] --namespace $feature.Split('/')[0] --query "properties.state" --output tsv 2>$null
            
            if ($status -ne "Registered") {
                Write-Host "Feature $feature is still $status" -ForegroundColor Yellow
                $allRegistered = $false
            }
            else {
                Write-Host "Feature $feature is Registered" -ForegroundColor Green
            }
        }
        
        if (-not $allRegistered) {
            Write-Host "Waiting 30 seconds before checking again..." -ForegroundColor Gray
            Start-Sleep -Seconds 30
        }
    }
    
    if ($allRegistered) {
        Write-Host "All required features are registered!" -ForegroundColor Green
        return $true
    }
    else {
        Write-Host "WARNING: Some features are still not registered after $TimeoutMinutes minutes." -ForegroundColor Yellow
        Write-Host "You can continue, but deployment might fail if features are not ready." -ForegroundColor Yellow
        
        $continue = Read-Host "Continue anyway? (y/N)"
        return ($continue -eq "y" -or $continue -eq "Y")
    }
}

# Function to run prerequisites
function Invoke-Prerequisites {
    Write-Host "`nSETTING UP PREREQUISITES" -ForegroundColor Magenta
    Write-Host "======================================" -ForegroundColor Magenta
    
    # Set subscription context
    Write-Host "`n=== Setting Subscription Context ===" -ForegroundColor Cyan
    Invoke-Command-Safe "az account set --subscription $SubscriptionId" "Set subscription context" $true
    
    # Install/update AKS preview extension (non-blocking - extension might already exist)
    Write-Host "`n=== Installing/Updating AKS Preview Extension ===" -ForegroundColor Cyan
    Invoke-Command-Safe "az extension add --name aks-preview --upgrade" "Install/upgrade AKS preview extension" $false
    
    # Register feature flags (non-blocking - might already be registered)
    Write-Host "`n=== Registering Azure Features ===" -ForegroundColor Cyan
    Invoke-Command-Safe "az feature register --namespace 'Microsoft.ContainerService' --name 'AzureMonitorAppMonitoringPreview'" "Register Azure Monitor App Monitoring Preview" $false
    Invoke-Command-Safe "az feature register --namespace 'Microsoft.Insights' --name 'OtlpApplicationInsights'" "Register OTLP Application Insights" $false
    Invoke-Command-Safe "az feature register --namespace 'Microsoft.Insights' --name 'testingLogsOtelManagedResourcesEnabled'" "Register OTLP Managed Resources" $false
    
    # Register resource providers (non-blocking - might already be registered)
    Write-Host "`n=== Registering Resource Providers ===" -ForegroundColor Cyan
    Invoke-Command-Safe "az provider register --namespace Microsoft.ContainerService" "Register ContainerService provider" $false
    Invoke-Command-Safe "az provider register --namespace Microsoft.Insights" "Register Insights provider" $false
    Invoke-Command-Safe "az provider register --namespace Microsoft.OperationalInsights" "Register OperationalInsights provider" $false
    Invoke-Command-Safe "az provider register --namespace Microsoft.ManagedIdentity" "Register Managed Identity provider" $false
    Invoke-Command-Safe "az provider register --namespace microsoft.monitor" "Register Monitor provider" $false
    Invoke-Command-Safe "az provider register --namespace Microsoft.CloudHealth" "Register Cloud Health provider" $false
    Invoke-Command-Safe "az provider register --namespace Microsoft.Management" "Register Management provider" $false
    Invoke-Command-Safe "az provider register --namespace microsoft.alertsmanagement" "Register Alerts Management provider" $false
    
    Write-Host "`nPrerequisites setup completed!" -ForegroundColor Green
    
    # Wait for feature registration if requested
    if ($WaitForFeatures) {
        if (-not (Wait-ForFeatureRegistration)) {
            Write-Host "ERROR: Feature registration timeout or user chose to exit." -ForegroundColor Red
            exit 1
        }
    }
    else {
        Write-Host "WARNING: Skipping feature registration wait. Deployment may fail if features are not ready." -ForegroundColor Yellow
    }
    
    Write-Host "Prerequisites completed successfully!" -ForegroundColor Green
}

# Main execution when script is called directly
if ($MyInvocation.InvocationName -eq '.') {
    Invoke-Prerequisites
}
