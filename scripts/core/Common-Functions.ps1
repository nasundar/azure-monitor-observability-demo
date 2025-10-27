# Common Functions for Azure Monitor Demo Deployment
# This module contains shared utility functions used across all deployment scripts

# Function to prompt for manual validation
function Wait-ForManualValidation {
    param(
        [string]$StepName,
        [string]$Description = ""
    )
    
    if ($global:ManualValidation) {
        Write-Host "`nMANUAL VALIDATION POINT" -ForegroundColor Yellow
        Write-Host "=========================" -ForegroundColor Yellow
        Write-Host "Step: $StepName" -ForegroundColor White
        if ($Description) {
            Write-Host "Description: $Description" -ForegroundColor Gray
        }
        Write-Host "`nPlease verify the previous step completed successfully." -ForegroundColor Yellow
        Write-Host "Check Azure Portal, logs, or run any validation commands you need." -ForegroundColor Yellow
        Write-Host "`nPress any key to continue with the next step, or Ctrl+C to abort..." -ForegroundColor Cyan
        
        $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        Write-Host "`nContinuing with deployment..." -ForegroundColor Green
    }
}

# Function to execute commands with error handling
function Invoke-Command-Safe {
    param(
        [string]$Command, 
        [string]$Description,
        [bool]$ExitOnError = $true
    )
    
    Write-Host "Executing: $Description" -ForegroundColor Cyan
    Write-Host "Command: $Command" -ForegroundColor Gray
    
    try {
        # Reset last exit code
        $global:LASTEXITCODE = 0
        
        # Execute command and capture output
        $result = Invoke-Expression $Command 2>&1
        $exitCode = $global:LASTEXITCODE
        
        # Check for success
        if ($exitCode -eq 0) {
            # Additional check for explicit error messages (only if there is output)
            # Exclude Bicep warnings which start with "WARNING:" but contain "Error:"
            if ($result -and 
                ($result -match "^ERROR:" -or $result -match "^FATAL:" -or $result -match "^error:") -and
                ($result -notmatch "^WARNING:.*Error:")) {
                Write-Host "Failed: $Description (Exit Code: $exitCode, Error detected in output)" -ForegroundColor Red
                Write-Host "Error Output:" -ForegroundColor Red
                $result | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
                
                if ($ExitOnError) {
                    Write-Host "Stopping deployment due to error in: $Description" -ForegroundColor Red
                    exit 1
                }
                return $null
            } else {
                # Show warnings separately but don't fail
                if ($result -and $result -match "WARNING:") {
                    Write-Host "Warning detected in: $Description" -ForegroundColor Yellow
                    $result | Where-Object { $_ -match "WARNING:" } | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
                }
                Write-Host "Success: $Description" -ForegroundColor Green
                return $result
            }
        } else {
            Write-Host "Failed: $Description (Exit Code: $exitCode)" -ForegroundColor Red
            Write-Host "Error Output:" -ForegroundColor Red
            $result | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
            
            if ($ExitOnError) {
                Write-Host "Stopping deployment due to error in: $Description" -ForegroundColor Red
                exit 1
            }
            return $null
        }
    } catch {
        Write-Host "Exception during: $Description" -ForegroundColor Red
        Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
        
        if ($ExitOnError) {
            Write-Host "Stopping deployment due to exception in: $Description" -ForegroundColor Red
            exit 1
        }
        return $null
    }
}

# Function to handle resilient deployment with better error handling
function Invoke-ResilientDeployment {
    param(
        [string]$deployCommand,
        [string]$deploymentName,
        [string]$resourceType,
        [string]$deploymentScope = "subscription", # "subscription" or "resourcegroup"
        [string]$resourceGroupName = ""
    )
    
    # Temporarily disable strict error handling for deployment command
    $previousErrorActionPreference = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    
    try {
        $global:LASTEXITCODE = 0
        $deployResult = Invoke-Expression $deployCommand 2>&1
        $exitCode = $global:LASTEXITCODE
    } finally {
        # Restore strict error handling
        $ErrorActionPreference = $previousErrorActionPreference
    }
    
    # Show any warnings
    if ($deployResult -and $deployResult -match "WARNING:") {
        Write-Host "$resourceType deployment warnings (this is normal for preview API versions):" -ForegroundColor Yellow
        $deployResult | Where-Object { $_ -match "WARNING:" } | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }
    }
    
    # Check actual deployment status by querying Azure
    Write-Host "Checking $resourceType deployment status..." -ForegroundColor Cyan
    
    if ($deploymentScope -eq "resourcegroup") {
        $deploymentStatus = az deployment group show --resource-group $resourceGroupName --name $deploymentName --query "properties.provisioningState" --output tsv 2>$null
    } else {
        $deploymentStatus = az deployment sub show --name $deploymentName --query "properties.provisioningState" --output tsv 2>$null
    }
    
    if ($deploymentStatus -eq "Succeeded") {
        Write-Host "Success: Deploy $resourceType (Status: $deploymentStatus)" -ForegroundColor Green
        return $true
    } elseif ($deploymentStatus -eq "Running" -or $deploymentStatus -eq "Accepted") {
        Write-Host "$resourceType deployment is still in progress (Status: $deploymentStatus). Waiting..." -ForegroundColor Yellow
        # Wait for deployment to complete
        do {
            Start-Sleep -Seconds 30
            if ($deploymentScope -eq "resourcegroup") {
                $deploymentStatus = az deployment group show --resource-group $resourceGroupName --name $deploymentName --query "properties.provisioningState" --output tsv 2>$null
            } else {
                $deploymentStatus = az deployment sub show --name $deploymentName --query "properties.provisioningState" --output tsv 2>$null
            }
            Write-Host "$resourceType deployment status: $deploymentStatus" -ForegroundColor Gray
        } while ($deploymentStatus -eq "Running" -or $deploymentStatus -eq "Accepted")
        
        if ($deploymentStatus -eq "Succeeded") {
            Write-Host "Success: Deploy $resourceType (Status: $deploymentStatus)" -ForegroundColor Green
            return $true
        } else {
            Write-Host "Failed: Deploy $resourceType (Status: $deploymentStatus)" -ForegroundColor Red
            return $false
        }
    } else {
        Write-Host "Failed: Deploy $resourceType (Status: $deploymentStatus)" -ForegroundColor Red
        Write-Host "Deployment output:" -ForegroundColor Red
        $deployResult | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
        return $false
    }
}

# Functions are automatically available when this script is dot-sourced
