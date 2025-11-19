# Contributing Guide

Thank you for contributing to the Azure Monitor Observability Demo! This guide will help you understand the project structure and development practices.

## 🏗️ Architecture Principles

### Modular Design
- **One script per component**: Each Azure resource has a dedicated deployment script
- **Independent execution**: Scripts can run standalone or orchestrated
- **Minimal dependencies**: Modules handle their own prerequisites
- **Clear contracts**: Well-defined inputs and outputs

### Agentic-Friendly
This project is designed for both human developers and AI assistants:
- **Predictable structure**: Consistent patterns across all scripts
- **Self-documenting**: Clear parameter definitions and examples
- **Error resilient**: Comprehensive error handling
- **Validation-first**: Built-in resource checks

## 📋 Development Guidelines

### PowerShell Script Standards

#### 1. Naming Conventions
```powershell
# Deployment modules
Deploy-<ResourceType>.ps1         # e.g., Deploy-LogAnalytics.ps1

# Configuration modules
Configure-<Purpose>.ps1           # e.g., Configure-AKSPermissions.ps1

# Utility modules
<Verb>-<Noun>.ps1                # e.g., Resource-Checks.ps1
```

#### 2. Parameter Validation
```powershell
param(
    [Parameter(Mandatory = $true)]
    [string]$SubscriptionId,
    
    [Parameter(Mandatory = $true)]
    [string]$BaseName,
    
    [Parameter(Mandatory = $false)]
    [string]$Region = "South Central US",
    
    [Parameter(Mandatory = $false)]
    [bool]$SkipIfExists = $false
)
```

#### 3. Error Handling
```powershell
try {
    # Deployment logic
    $result = az deployment group create ...
    
    if ($LASTEXITCODE -ne 0) {
        throw "Deployment failed"
    }
    
    Write-Host "✓ Deployment successful" -ForegroundColor Green
}
catch {
    Write-Host "✗ Error: $($_.Exception.Message)" -ForegroundColor Red
    throw
}
```

#### 4. Structured Outputs
```powershell
# Return hashtable with consistent structure
return @{
    Success = $true
    ResourceId = $resourceId
    Name = $resourceName
    Properties = @{
        # Additional properties
    }
}
```

#### 5. Skip-If-Exists Pattern
```powershell
# Check if resource exists
$existing = az resource show --ids $resourceId 2>$null

if ($existing -and $SkipIfExists) {
    Write-Host "⊘ Resource exists, skipping" -ForegroundColor Yellow
    return @{
        Success = $true
        Skipped = $true
        ResourceId = $resourceId
    }
}
```

### Code Quality

#### Validation Before Commit
```powershell
# Validate PowerShell syntax
Get-ChildItem -Recurse -Filter *.ps1 | ForEach-Object {
    $errors = @()
    $null = [System.Management.Automation.Language.Parser]::ParseFile(
        $_.FullName, [ref]$null, [ref]$errors
    )
    if ($errors.Count -gt 0) {
        Write-Host "✗ $($_.Name): $($errors.Count) error(s)" -ForegroundColor Red
        $errors | ForEach-Object { Write-Host "  $_" }
    }
}
```

#### Formatting Standards
- Use 4-space indentation
- Line length: 120 characters maximum
- Use verbose parameter names
- Include comments for complex logic

## 🧩 Adding New Components

### 1. Create Deployment Module

**File**: `scripts/deployment/Deploy-YourResource.ps1`

```powershell
<#
.SYNOPSIS
    Deploy YourResource component.

.DESCRIPTION
    Deploys YourResource with Azure Monitor integration.

.PARAMETER SubscriptionId
    Azure subscription ID.

.PARAMETER BaseName
    Base name for resource naming.

.PARAMETER Region
    Azure region (default: South Central US).

.PARAMETER SkipIfExists
    Skip deployment if resource exists.

.EXAMPLE
    .\Deploy-YourResource.ps1 -SubscriptionId "..." -BaseName "myapp"
#>

param(
    [Parameter(Mandatory = $true)]
    [string]$SubscriptionId,
    # ... other parameters
)

# Import common functions
. "$PSScriptRoot\..\core\Common-Functions.ps1"

Write-Host "`n=== Deploying YourResource ===" -ForegroundColor Cyan

try {
    # 1. Check if resource exists
    # 2. Generate parameters if needed
    # 3. Deploy with Bicep
    # 4. Validate deployment
    # 5. Return structured output
    
    return @{
        Success = $true
        ResourceId = $resourceId
        # ... other properties
    }
}
catch {
    Write-Host "✗ Deployment failed: $($_.Exception.Message)" -ForegroundColor Red
    throw
}
```

### 2. Create Bicep Template

**File**: `modules/yourresource.bicep`

```bicep
@description('Base name for resources')
param baseName string

@description('Azure region')
param location string = resourceGroup().location

resource yourResource 'Microsoft.YourProvider/yourType@2024-01-01' = {
  name: '${baseName}-yourresource'
  location: location
  properties: {
    // Resource properties
  }
}

output resourceId string = yourResource.id
output name string = yourResource.name
```

### 3. Update Orchestrator

Add your module to `Deploy-Complete-Modular.ps1`:

```powershell
# Deploy YourResource
Write-Host "`n=== Step X: Deploying YourResource ===" -ForegroundColor Cyan
$yourResourceResult = & "$PSScriptRoot\scripts\deployment\Deploy-YourResource.ps1" `
    -SubscriptionId $SubscriptionId `
    -BaseName $BaseName `
    -Region $Region `
    -SkipIfExists:$SkipIfExists

if (-not $yourResourceResult.Success) {
    throw "YourResource deployment failed"
}
```

### 4. Update Documentation

- Add module description to `scripts/README.md`
- Update architecture diagram in `README.md`
- Add usage examples

## 🧪 Testing

### Local Testing
```powershell
# Test individual module
.\scripts\deployment\Deploy-YourResource.ps1 `
    -SubscriptionId "test-sub-id" `
    -BaseName "test" `
    -Region "East US"

# Test with orchestrator
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "test-sub-id" `
    -BaseName "test" `
    -ManualValidation  # Pause between steps
```

### Validation Checklist
- [ ] Script passes PowerShell syntax validation
- [ ] Parameters have proper validation attributes
- [ ] Error handling covers all failure paths
- [ ] Logging provides clear status messages
- [ ] Skip-if-exists logic works correctly
- [ ] Returns structured output
- [ ] Documentation updated
- [ ] Examples provided

## 🔄 Git Workflow

### Branch Strategy
```bash
# Create feature branch
git checkout -b feature/your-component

# Make changes and commit
git add .
git commit -m "Add YourResource deployment module"

# Push and create PR
git push origin feature/your-component
```

### Commit Messages
Follow conventional commits:
- `feat:` New features
- `fix:` Bug fixes
- `docs:` Documentation updates
- `refactor:` Code refactoring
- `test:` Test additions/updates

Example:
```
feat: add Deploy-AppConfiguration module

- Creates App Configuration store
- Integrates with existing monitoring
- Supports skip-if-exists pattern
```

## 📚 Resources

### Azure Documentation
- [Azure Monitor](https://docs.microsoft.com/azure/azure-monitor/)
- [AKS Monitoring](https://docs.microsoft.com/azure/aks/monitor-aks)
- [Bicep Language](https://docs.microsoft.com/azure/azure-resource-manager/bicep/)

### Project Documentation
- [Main README](README.md) - Project overview
- [Scripts README](scripts/README.md) - Module documentation
- [Troubleshooting](docs/TROUBLESHOOTING.md) - Common issues

## 💬 Getting Help

- Review existing scripts for patterns
- Check documentation for similar components
- Test thoroughly before submitting PR
- Ask questions in PR comments

## 📄 License

This project is provided as-is for demonstration and educational purposes.

---

**Thank you for contributing!** Your work helps make Azure monitoring accessible to everyone.
