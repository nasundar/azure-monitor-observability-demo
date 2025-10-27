# Contributing to Azure Monitor Ignite Demo

Thank you for your interest in contributing to the Azure Monitor Ignite Demo project! This guide will help you understand the project architecture, maintain modularity, and follow best practices.

## 🏗️ Project Architecture

### Overview
This project follows a **modular, agentic-friendly** architecture designed for:
- **Maintainability**: Each component is independently deployable
- **Scalability**: Easy to add new components or modify existing ones
- **Reliability**: Comprehensive error handling and validation
- **AI-Friendly**: Clear structure for automated workflows and AI assistants

### Directory Structure

```
├── Deploy-Complete-Modular.ps1     # Main orchestrator script
├── Validate-Environment.ps1         # Pre-deployment validation
├── README.md                        # Project documentation
├── scripts/
│   ├── core/                       # Shared utilities and functions
│   │   ├── Common-Functions.ps1    # Reusable utility functions
│   │   └── Prerequisites.ps1       # Azure CLI setup and prerequisites
│   ├── deployment/                 # Component deployment modules
│   │   ├── Deploy-LogAnalytics.ps1           # Log Analytics workspace
│   │   ├── Deploy-AzureMonitorWorkspace.ps1  # Azure Monitor workspace
│   │   ├── Deploy-ApplicationInsights.ps1    # Application Insights with OTLP
│   │   ├── Deploy-Grafana.ps1               # Grafana deployment
│   │   ├── Deploy-AKS.ps1                   # AKS cluster with monitoring
│   │   ├── Deploy-OTELDemo.ps1              # OpenTelemetry demo application
│   │   ├── Configure-AKSPermissions.ps1      # AKS managed identity setup
│   │   └── ConfigMap-Utilities.ps1          # Kubernetes ConfigMap utilities
│   └── utilities/                  # Helper and validation scripts
│       └── Resource-Checks.ps1     # Resource existence validation
├── modules/                        # Azure Resource Manager templates
│   ├── *.bicep                     # Bicep templates for Azure resources
│   ├── *.parameters.json           # Parameter files for templates
│   └── otel-demo-deployment-template.yaml  # Kubernetes manifest template
└── docs/                          # Additional documentation
    ├── TROUBLESHOOTING.md          # Comprehensive troubleshooting guide
    └── AKS-Monitoring-Configuration.md  # Advanced monitoring setup
```

## 🧩 Modularity Principles

### Core Design Principles

1. **Single Responsibility**: Each script handles one specific component or function
2. **Independence**: Scripts can be run individually without dependencies on others
3. **Idempotency**: Scripts can be run multiple times safely
4. **Error Isolation**: Failures in one component don't affect others
5. **Output Consistency**: All scripts return structured outputs for integration

### Module Categories

#### 🔧 Core Modules (`scripts/core/`)
- **Purpose**: Shared functionality used across all deployment scripts
- **Guidelines**:
  - Keep functions generic and reusable
  - Avoid component-specific logic
  - Focus on utilities, validation, and common operations
  - Maintain backward compatibility

#### 🚀 Deployment Modules (`scripts/deployment/`)
- **Purpose**: Individual component deployment logic
- **Guidelines**:
  - One script per Azure service or component
  - Follow the naming convention: `Deploy-<ComponentName>.ps1`
  - Include validation, deployment, and output generation
  - Handle both new deployments and updates

#### 🛠️ Utility Modules (`scripts/utilities/`)
- **Purpose**: Helper functions and validation tools
- **Guidelines**:
  - Support functions that don't fit in core or deployment
  - Resource checking, cleanup, and diagnostic tools
  - Independent operations that can be called standalone

## 📋 Development Guidelines

### Adding a New Component

1. **Create the deployment script** in `scripts/deployment/`:
   ```powershell
   # Deploy-NewComponent.ps1
   function Invoke-NewComponentDeployment {
       param(
           [string]$ResourceGroupName,
           [string]$Region,
           [string]$BaseName,
           [switch]$SkipIfExists,
           [hashtable]$Dependencies = @{}
       )
       
       # Implementation here
       
       return @{
           componentName = @{ value = $componentName }
           componentEndpoint = @{ value = $endpoint }
           # Other outputs...
       }
   }
   ```

2. **Create Bicep template** in `modules/`:
   ```bicep
   // newcomponent.bicep
   @description('Base name for resources')
   param baseName string
   
   @description('Azure region')
   param location string = resourceGroup().location
   
   // Resource definitions here
   ```

3. **Add to orchestrator** in `Deploy-Complete-Modular.ps1`:
   ```powershell
   # Step X: New Component
   Write-Host "`n[STEP X] NEW COMPONENT" -ForegroundColor Magenta
   . "$deploymentModulesPath\Deploy-NewComponent.ps1"
   $newComponentResult = Invoke-NewComponentDeployment -ResourceGroupName $resourceGroupName -Region $Region -BaseName $BaseName
   $script:newComponentOutputs = ConvertTo-Hashtable $newComponentResult
   ```

4. **Update validation** in `Validate-Environment.ps1`:
   ```powershell
   @{ Path = "scripts\deployment\Deploy-NewComponent.ps1"; Type = "Deployment" },
   ```

### Script Structure Template

Every deployment script should follow this structure:

```powershell
# Deploy-ComponentName.ps1
# Description of what this component deploys

# Import common functions
$commonFunctionsPath = Join-Path $PSScriptRoot "..\core\Common-Functions.ps1"
if (Test-Path $commonFunctionsPath) {
    . $commonFunctionsPath
} else {
    throw "Common-Functions.ps1 not found at: $commonFunctionsPath"
}

function Invoke-ComponentNameDeployment {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ResourceGroupName,
        
        [Parameter(Mandatory = $true)]
        [string]$Region,
        
        [Parameter(Mandatory = $true)]
        [string]$BaseName,
        
        [Parameter(Mandatory = $false)]
        [switch]$SkipIfExists,
        
        [Parameter(Mandatory = $false)]
        [hashtable]$Dependencies = @{}
    )

    Write-Host "`nDEPLOYING COMPONENT NAME" -ForegroundColor Magenta
    Write-Host "========================" -ForegroundColor Magenta
    
    try {
        # 1. Validation
        # 2. Check if exists (if SkipIfExists)
        # 3. Deploy
        # 4. Validate deployment
        # 5. Return outputs
        
        return @{
            componentName = @{ value = $componentName }
            # Other outputs...
        }
    }
    catch {
        Write-Host "ERROR: Component deployment failed: $($_.Exception.Message)" -ForegroundColor Red
        throw
    }
}
```

### Error Handling Standards

1. **Use try-catch blocks** for all major operations
2. **Provide clear error messages** with context
3. **Use `Invoke-Command-Safe`** for external commands
4. **Return structured error information**
5. **Don't fail silently** - always log errors

### Output Standards

All deployment scripts must return a hashtable with:
```powershell
@{
    componentName = @{ value = "actual-component-name" }
    componentId = @{ value = "/subscriptions/.../resourceGroups/.../..." }
    endpoints = @{ value = "https://component-endpoint" }
    # Component-specific outputs...
}
```

### Testing Guidelines

1. **Test scripts individually** before integration
2. **Use `-SkipIfExists`** for rapid testing
3. **Validate with `Validate-Environment.ps1`**
4. **Test error scenarios** and recovery
5. **Verify outputs** are correctly structured

## 🔄 Integration Guidelines

### Adding to the Orchestrator

When adding a new component to the main orchestrator:

1. **Choose the right sequence** - consider dependencies
2. **Use consistent variable naming**: `$script:componentNameOutputs`
3. **Add to the combined outputs** for backward compatibility
4. **Update the final summary** to include new component info
5. **Test the full deployment flow**

### Dependency Management

- **Pass outputs** between scripts using hashtables
- **Validate dependencies** before starting deployment
- **Use dependency injection** pattern in function parameters
- **Document dependencies** clearly in script headers

## 📝 Documentation Standards

### Script Documentation

Each script should include:
```powershell
# Deploy-ComponentName.ps1
# Deploys [Component] to Azure with [specific features]
#
# Dependencies:
#   - [List of required components]
#   - [External tools/permissions needed]
#
# Outputs:
#   - componentName: The name of the deployed component
#   - componentId: The Azure resource ID
#
# Example:
#   $result = Invoke-ComponentNameDeployment -ResourceGroupName "rg" -Region "eastus" -BaseName "demo"
```

### Function Documentation

```powershell
function Invoke-ComponentNameDeployment {
    <#
    .SYNOPSIS
        Deploys [Component] to Azure
    
    .DESCRIPTION
        [Detailed description of what the function does]
    
    .PARAMETER ResourceGroupName
        Name of the Azure resource group
    
    .PARAMETER Region
        Azure region for deployment
    
    .EXAMPLE
        Invoke-ComponentNameDeployment -ResourceGroupName "my-rg" -Region "eastus" -BaseName "demo"
    #>
    # Implementation...
}
```

## 🚀 Best Practices

### PowerShell Best Practices

1. **Use approved verbs** for function names
2. **Follow PascalCase** for functions and variables
3. **Use parameter validation** with attributes
4. **Include comprehensive help** with examples
5. **Use write-verbose** for debug information

### Azure Deployment Best Practices

1. **Use Bicep templates** for resource definitions
2. **Parameterize everything** that might change
3. **Include resource tags** for organization
4. **Use managed identities** where possible
5. **Follow least privilege** principle

### Kubernetes Best Practices

1. **Use namespaces** for resource isolation
2. **Apply resource quotas** and limits
3. **Use ConfigMaps and Secrets** appropriately
4. **Include readiness and liveness probes**
5. **Follow security best practices**

## 🧪 Testing and Validation

### Before Submitting

1. **Run `Validate-Environment.ps1`** to check syntax
2. **Test individual scripts** in isolation
3. **Test full deployment flow** end-to-end
4. **Verify cleanup procedures** work correctly
5. **Test error scenarios** and recovery

### Continuous Integration

- All scripts must pass syntax validation
- Integration tests should cover common scenarios
- Documentation must be updated with changes
- Examples should be tested and verified

## 🤝 Collaboration Guidelines

### Making Changes

1. **Keep changes focused** - one component per change
2. **Maintain backward compatibility** where possible
3. **Update documentation** alongside code changes
4. **Test thoroughly** before submitting
5. **Follow the established patterns** and conventions

### Review Checklist

- [ ] Script follows the standard structure template
- [ ] Error handling is comprehensive and clear
- [ ] Outputs follow the standard format
- [ ] Documentation is complete and accurate
- [ ] Integration with orchestrator is correct
- [ ] Validation script is updated if needed
- [ ] Testing has been performed

## 📞 Getting Help

If you need assistance:

1. **Check existing documentation** in `/docs/`
2. **Review similar components** for patterns
3. **Test with `Validate-Environment.ps1`** first
4. **Use the troubleshooting guide** in `/docs/TROUBLESHOOTING.md`

## 🎯 Project Goals

Remember that this project aims to be:
- **Educational**: Clear examples of Azure Monitor integration
- **Production-Ready**: Robust error handling and validation
- **Agentic-Friendly**: Easy for AI assistants to understand and modify
- **Modular**: Each component stands alone but integrates well
- **Maintainable**: Easy to update and extend over time

Thank you for contributing to making this project better! 🚀
