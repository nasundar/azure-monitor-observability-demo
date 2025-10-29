# Pre-Deployment Validation Script
# Validates environment and project files before deployment

param(
    [Parameter(Mandatory = $false)]
    [switch]$SkipAzureLogin,
    
    [Parameter(Mandatory = $false)]
    [switch]$Detailed
)

Write-Host "`n======================================" -ForegroundColor Cyan
Write-Host "  Azure Monitor Demo - Pre-Flight Check" -ForegroundColor Cyan
Write-Host "======================================`n" -ForegroundColor Cyan

$script:validationErrors = @()
$script:validationWarnings = @()
$script:validationPassed = @()

function Test-Requirement {
    param(
        [string]$Name,
        [scriptblock]$Test,
        [string]$InstallInstructions,
        [bool]$Critical = $true
    )
    
    Write-Host "Checking: $Name..." -NoNewline
    
    try {
        $result = & $Test
        if ($result) {
            Write-Host " ✓ PASS" -ForegroundColor Green
            $script:validationPassed += $Name
            return $true
        }
        else {
            if ($Critical) {
                Write-Host " ✗ FAIL" -ForegroundColor Red
                $script:validationErrors += @{
                    Name         = $Name
                    Instructions = $InstallInstructions
                }
            }
            else {
                Write-Host " ⚠ WARNING" -ForegroundColor Yellow
                $script:validationWarnings += @{
                    Name         = $Name
                    Instructions = $InstallInstructions
                }
            }
            return $false
        }
    }
    catch {
        if ($Critical) {
            Write-Host " ✗ FAIL (Exception)" -ForegroundColor Red
            $script:validationErrors += @{
                Name         = $Name
                Instructions = $InstallInstructions
                Error        = $_.Exception.Message
            }
        }
        else {
            Write-Host " ⚠ WARNING" -ForegroundColor Yellow
            $script:validationWarnings += @{
                Name         = $Name
                Instructions = $InstallInstructions
                Error        = $_.Exception.Message
            }
        }
        return $false
    }
}

# ============================================
# 1. Tool Version Checks
# ============================================
Write-Host "`n[1] TOOL PREREQUISITES" -ForegroundColor Magenta
Write-Host "========================" -ForegroundColor Magenta

Test-Requirement `
    -Name "PowerShell 7.0+" `
    -Test { $PSVersionTable.PSVersion.Major -ge 7 } `
    -InstallInstructions "Install: winget install Microsoft.PowerShell" `
    -Critical $true

Test-Requirement `
    -Name "Azure CLI 2.50.0+" `
    -Test { 
    $azVersion = (az version --output json 2>$null | ConvertFrom-Json).'azure-cli'
    if ($azVersion) {
        $version = [version]$azVersion
        return $version -ge [version]"2.50.0"
    }
    return $false
} `
    -InstallInstructions "Install: winget install Microsoft.AzureCLI" `
    -Critical $true

Test-Requirement `
    -Name "kubectl CLI" `
    -Test { 
    $null = kubectl version --client 2>$null
    return $LASTEXITCODE -eq 0
} `
    -InstallInstructions "Install: az aks install-cli" `
    -Critical $false

# ============================================
# 2. Azure Authentication
# ============================================
if (-not $SkipAzureLogin) {
    Write-Host "`n[2] AZURE AUTHENTICATION" -ForegroundColor Magenta
    Write-Host "==========================" -ForegroundColor Magenta
    
    Test-Requirement `
        -Name "Azure CLI login" `
        -Test { 
        $account = az account show 2>$null | ConvertFrom-Json
        return $null -ne $account
    } `
        -InstallInstructions "Run: az login" `
        -Critical $true
    
    if ($script:validationPassed -contains "Azure CLI login") {
        $account = az account show 2>$null | ConvertFrom-Json
        Write-Host "  → Logged in as: $($account.user.name)" -ForegroundColor Gray
        Write-Host "  → Subscription: $($account.name)" -ForegroundColor Gray
        Write-Host "  → Tenant: $($account.tenantId)" -ForegroundColor Gray
    }
}
else {
    Write-Host "`n[2] AZURE AUTHENTICATION - SKIPPED" -ForegroundColor Yellow
}

# ============================================
# 3. Project Files
# ============================================
Write-Host "`n[3] PROJECT FILES" -ForegroundColor Magenta
Write-Host "==================" -ForegroundColor Magenta

$requiredFiles = @(
    @{ Path = "Deploy-Complete-Modular.ps1"; Type = "Orchestrator" },
    @{ Path = "scripts\core\Common-Functions.ps1"; Type = "Core" },
    @{ Path = "scripts\core\Prerequisites.ps1"; Type = "Core" },
    @{ Path = "scripts\deployment\Deploy-LogAnalytics.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\Deploy-AzureMonitorWorkspace.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\Deploy-ApplicationInsights.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\Deploy-AKS.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\Deploy-ManagedIdentity.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\Deploy-OTELDemo.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\Configure-AKSPermissions.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\Deploy-RoleAssignment.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\Deploy-ServiceGroup.ps1"; Type = "Deployment" }
    @{ Path = "scripts\deployment\Deploy-ServiceGroupRoleAssignment.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\Deploy-HealthModel.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\Deploy-ActionGroup.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\Add-ServiceGroupMembers.ps1"; Type = "Deployment" },
    @{ Path = "scripts\deployment\ConfigMap-Utilities.ps1"; Type = "Utility" },
    @{ Path = "scripts\utilities\Resource-Checks.ps1"; Type = "Utility" }
)

$filesMissing = 0
foreach ($file in $requiredFiles) {
    $fullPath = Join-Path $PSScriptRoot $file.Path
    if (Test-Path $fullPath) {
        Write-Host "  ✓ $($file.Type): $($file.Path)" -ForegroundColor Green
    }
    else {
        Write-Host "  ✗ MISSING: $($file.Path)" -ForegroundColor Red
        $filesMissing++
        $script:validationErrors += @{
            Name         = "File: $($file.Path)"
            Instructions = "File is missing from project structure"
        }
    }
}

if ($filesMissing -eq 0) {
    Write-Host "`n  All $($requiredFiles.Count) required files found ✓" -ForegroundColor Green
}

# ============================================
# 4. PowerShell Syntax Validation
# ============================================
Write-Host "`n[4] SCRIPT SYNTAX VALIDATION" -ForegroundColor Magenta
Write-Host "==============================" -ForegroundColor Magenta

$scriptFiles = Get-ChildItem -Path $PSScriptRoot -Recurse -Filter "*.ps1" | 
Where-Object { $_.FullName -notlike '*\.git\*' -and $_.FullName -notlike '*\tools\*' }

$syntaxErrors = 0
foreach ($script in $scriptFiles) {
    $errors = @()
    $null = [System.Management.Automation.Language.Parser]::ParseFile($script.FullName, [ref]$null, [ref]$errors)
    
    if ($errors.Count -eq 0) {
        if ($Detailed) {
            Write-Host "  ✓ $($script.Name)" -ForegroundColor Green
        }
    }
    else {
        Write-Host "  ✗ $($script.Name): $($errors.Count) error(s)" -ForegroundColor Red
        $syntaxErrors++
        if ($Detailed) {
            $errors | ForEach-Object {
                Write-Host "    Line $($_.Extent.StartLineNumber): $($_.Message)" -ForegroundColor Yellow
            }
        }
    }
}

if ($syntaxErrors -eq 0) {
    Write-Host "  All $($scriptFiles.Count) scripts passed syntax validation ✓" -ForegroundColor Green
}
else {
    Write-Host "  $syntaxErrors script(s) have syntax errors ✗" -ForegroundColor Red
    $script:validationErrors += @{
        Name         = "Script Syntax"
        Instructions = "Fix syntax errors before deployment. Use -Detailed flag for details."
    }
}

# ============================================
# 5. Bicep Templates
# ============================================
Write-Host "`n[5] BICEP TEMPLATES" -ForegroundColor Magenta
Write-Host "====================" -ForegroundColor Magenta

$bicepFiles = @(
    "modules\loganalytics.bicep",
    "modules\azuremonitorworkspace.bicep",
    "modules\applicationinsights.bicep",
    "modules\aks.bicep",
    "modules\grafana.bicep",
    "modules\userAssignedManagedIdentity.bicep",
    "modules\msiRoleAssignment.bicep",
    "modules\serviceGroup.bicep",
    "modules\serviceGroupRoleAssignment.json",
    "modules\healthModel.bicep",
    "modules\actiongroup.bicep"
)

$bicepMissing = 0
foreach ($bicep in $bicepFiles) {
    $fullPath = Join-Path $PSScriptRoot $bicep
    if (Test-Path $fullPath) {
        Write-Host "  ✓ $bicep" -ForegroundColor Green
    }
    else {
        Write-Host "  ✗ MISSING: $bicep" -ForegroundColor Red
        $bicepMissing++
    }
}

if ($bicepMissing -eq 0) {
    Write-Host "`n  All $($bicepFiles.Count) Bicep templates found ✓" -ForegroundColor Green
}
else {
    $script:validationWarnings += @{
        Name         = "Bicep Templates"
        Instructions = "$bicepMissing template(s) missing. Deployment may fail."
    }
}

# ============================================
# 6. Documentation
# ============================================
Write-Host "`n[6] DOCUMENTATION" -ForegroundColor Magenta
Write-Host "==================" -ForegroundColor Magenta

$docs = @(
    "README.md",
    "CONTRIBUTING.md",
    "scripts\README.md",
    "docs\TROUBLESHOOTING.md",
    "docs\AKS-Monitoring-Configuration.md"
)

$docsMissing = 0
foreach ($doc in $docs) {
    if (Test-Path (Join-Path $PSScriptRoot $doc)) {
        if ($Detailed) {
            Write-Host "  ✓ $doc" -ForegroundColor Green
        }
    }
    else {
        Write-Host "  ⚠ $doc not found" -ForegroundColor Yellow
        $docsMissing++
    }
}

Write-Host "  Found $($docs.Count - $docsMissing) of $($docs.Count) documentation files" -ForegroundColor Cyan

# ============================================
# FINAL REPORT
# ============================================
Write-Host "`n======================================" -ForegroundColor Cyan
Write-Host "  VALIDATION SUMMARY" -ForegroundColor Cyan
Write-Host "======================================" -ForegroundColor Cyan

Write-Host "`n✅ Passed: $($script:validationPassed.Count)" -ForegroundColor Green
if ($script:validationWarnings.Count -gt 0) {
    Write-Host "⚠️  Warnings: $($script:validationWarnings.Count)" -ForegroundColor Yellow
}
if ($script:validationErrors.Count -gt 0) {
    Write-Host "❌ Errors: $($script:validationErrors.Count)" -ForegroundColor Red
}

# Display Errors
if ($script:validationErrors.Count -gt 0) {
    Write-Host "`n❌ CRITICAL ERRORS (must fix before deployment):" -ForegroundColor Red
    foreach ($errorObject in $script:validationErrors) {
        Write-Host "  • $($errorObject.Name)" -ForegroundColor Red
        Write-Host "    $($errorObject.Instructions)" -ForegroundColor Yellow
        if ($errorObject.Error) {
            Write-Host "    Error: $($errorObject.Error)" -ForegroundColor Gray
        }
    }
}

# Display Warnings
if ($script:validationWarnings.Count -gt 0) {
    Write-Host "`n⚠️  WARNINGS (recommended to fix):" -ForegroundColor Yellow
    foreach ($warning in $script:validationWarnings) {
        Write-Host "  • $($warning.Name)" -ForegroundColor Yellow
        Write-Host "    $($warning.Instructions)" -ForegroundColor Gray
    }
}

# Final Status
Write-Host "`n======================================" -ForegroundColor Cyan
if ($script:validationErrors.Count -eq 0) {
    Write-Host "  ✅ READY FOR DEPLOYMENT" -ForegroundColor Green
    Write-Host "======================================" -ForegroundColor Cyan
    Write-Host "`nYou can now run:" -ForegroundColor White
    Write-Host "  .\Deploy-Complete-Modular.ps1 -SubscriptionId 'YOUR_SUB_ID' -BaseName 'azmon-demo'" -ForegroundColor Cyan
    Write-Host "`nSee README.md for detailed instructions." -ForegroundColor Gray
    exit 0
}
else {
    Write-Host "  ❌ NOT READY - FIX ERRORS FIRST" -ForegroundColor Red
    Write-Host "======================================" -ForegroundColor Cyan
    exit 1
}
