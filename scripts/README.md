# Scripts Directory

Modular PowerShell scripts for Azure Monitor Ignite Demo deployment.

## Structure

```
scripts/
├── core/                    # Shared utilities and functions
│   ├── Common-Functions.ps1 # Utility functions used by all scripts
│   └── Prerequisites.ps1    # Azure CLI setup and feature registration
├── deployment/              # Component deployment scripts
│   ├── Deploy-LogAnalytics.ps1      # Log Analytics workspace
│   ├── Deploy-ApplicationInsights.ps1 # Application Insights with OTLP
│   ├── Deploy-AKS.ps1               # AKS cluster with monitoring
│   ├── Deploy-OTELDemo.ps1          # OpenTelemetry demo application
│   ├── Configure-AKSPermissions.ps1  # AKS managed identity setup
│   └── ConfigMap-Utilities.ps1      # Kubernetes ConfigMap utilities
└── bicep/                   # Azure Resource Manager templates
    ├── loganalytics.bicep   # Log Analytics workspace template
    ├── appinsights.bicep    # Application Insights template
    └── aks.bicep           # AKS cluster template
```

## Usage

### Individual Scripts
Each deployment script can be run independently:

```powershell
# Deploy specific components
.\deployment\Deploy-LogAnalytics.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
.\deployment\Deploy-ApplicationInsights.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
.\deployment\Deploy-AKS.ps1 -SubscriptionId "sub-id" -BaseName "myproject"  
.\deployment\Deploy-OTELDemo.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
```

### Orchestrated Deployment
Use the main orchestrator for complete deployment:

```powershell
# From project root
.\Deploy-Complete-Modular.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
```

## Key Features

- **Modular Design**: Each component is independently deployable
- **Error Handling**: Comprehensive error checking and recovery
- **Validation**: Built-in prerequisite and resource validation
- **Output Management**: Structured outputs for component integration
- **Troubleshooting**: Enhanced logging and debugging capabilities

## Dependencies

Scripts have minimal external dependencies:
- Azure CLI (authenticated)
- PowerShell 5.1+ or PowerShell Core
- kubectl (for AKS and OTEL demo scripts)

See main [README.md](../README.md) for complete setup instructions.

### ✅ Updated Orchestrator
The `Deploy-Complete-Modular.ps1` orchestrator now:
- Uses all new modular components
- Provides rich emoji-based progress indicators 🔧📁📊📈🔍🚢🎯
- Has comprehensive error handling and partial deployment status
- Maintains backward compatibility with existing parameter interfaces

## Benefits of Modular Approach

### ✅ Maintainability
- **Smaller files**: Each script is focused on a single responsibility (200-500 lines vs 1800+ lines)
- **Easier debugging**: Issues are isolated to specific modules
- **Better testing**: Individual components can be tested in isolation

### ✅ Syntax Reliability  
- **Reduced complexity**: Smaller files are less prone to syntax errors
- **Focused validation**: PowerShell validation tools work better on smaller scripts
- **Easier code generation**: AI tools generate more accurate code for focused modules

### ✅ Reusability
- **Independent execution**: Each deployment script can run standalone
- **Shared functions**: Common utilities are centralized in `Common-Functions.ps1`
- **Flexible orchestration**: Main script can skip or reorder deployment steps

### ✅ Development Efficiency
- **Parallel development**: Multiple team members can work on different modules
- **Faster iteration**: Changes to one component don't require full script validation
- **Clear interfaces**: Well-defined parameters and return values between modules

## Usage Examples

### Running the Complete Modular Deployment
```powershell
# Full deployment with new modular orchestrator
.\Deploy-Complete-Modular.ps1 -SubscriptionId "12345..." -BaseName "myproject" -Region "southcentralus"

# Skip existing resources
.\Deploy-Complete-Modular.ps1 -SubscriptionId "12345..." -BaseName "myproject" -SkipIfExists $true

# Skip OTEL demo
.\Deploy-Complete-Modular.ps1 -SubscriptionId "12345..." -BaseName "myproject" -SkipOtelDemo $true
```

### Running Individual Modules
```powershell
# Prerequisites only
.\scripts\core\Prerequisites.ps1 -SubscriptionId "12345..." -WaitForFeatures $true

# Just Application Insights
.\scripts\deployment\Deploy-ApplicationInsights.ps1 -ResourceGroupName "myproject-rg" -BaseName "myproject" -Region "southcentralus" -SubscriptionId "12345..."

# Just AKS (requires workspace outputs)
.\scripts\deployment\Deploy-AKS.ps1 -ResourceGroupName "myproject-rg" -BaseName "myproject" -Region "southcentralus" -LogAnalyticsOutputs $lawOutputs -AzureMonitorWorkspaceOutputs $amwOutputs -AppInsightsOutputs $aiOutputs

# Just OTEL Demo (requires deployment outputs)
.\scripts\deployment\Deploy-OTELDemo.ps1 -ResourceGroupName "myproject-rg" -BaseName "myproject" -DeploymentOutputs $deploymentOutputs
```

# Log Analytics only
.\scripts\deployment\Deploy-LogAnalytics.ps1 -BaseName "myproject" -Region "southcentralus" -ResourceGroupName "myproject-rg"

# Azure Monitor Workspace only  
.\scripts\deployment\Deploy-AzureMonitorWorkspace.ps1 -BaseName "myproject" -Region "southcentralus" -ResourceGroupName "myproject-rg"
```

### Running Complete Orchestrated Deployment
```powershell
# Full deployment using modular orchestrator
.\Deploy-Complete-Modular.ps1 -SubscriptionId "12345..." -BaseName "myproject" -Region "southcentralus"

# Skip existing resources
.\Deploy-Complete-Modular.ps1 -SubscriptionId "12345..." -BaseName "myproject" -SkipIfExists

# Skip prerequisites (if already done)
.\Deploy-Complete-Modular.ps1 -SubscriptionId "12345..." -BaseName "myproject" -SkipPrerequisites
```

## Module Details

### Core Modules

#### `Common-Functions.ps1`
**Purpose**: Shared utility functions used across all deployment scripts
**Key Functions**:
- `Wait-ForManualValidation`: Interactive validation checkpoints
- `Invoke-Command-Safe`: Robust command execution with error handling
- `Invoke-ResilientDeployment`: Azure deployment with retry logic and status checking

#### `Prerequisites.ps1`
**Purpose**: Azure environment setup and feature registration
**Features**:
- Azure CLI extension management
- Feature flag registration
- Resource provider registration
- Feature registration status monitoring

### Deployment Modules

#### `Deploy-LogAnalytics.ps1`
**Purpose**: Deploy Log Analytics workspace for Container Insights
**Features**:
- Existence checking with skip-if-exists logic
- Parameter file generation
- Deployment validation and status monitoring
- Output capture for downstream dependencies

#### `Deploy-AzureMonitorWorkspace.ps1`
**Purpose**: Deploy Azure Monitor workspace for Prometheus metrics
**Features**:
- Existence checking with skip-if-exists logic
- Parameter file generation
- Deployment validation and status monitoring
- Output capture for downstream dependencies

### Utility Modules

#### `Resource-Checks.ps1`
**Purpose**: Resource existence validation and property retrieval
**Features**:
- Application Insights existence checking
- AKS cluster existence checking
- Resource group validation
- Existing resource property extraction

## Migration Status

### ✅ Completed Modules
- Core common functions
- Prerequisites setup
- Log Analytics deployment
- Azure Monitor Workspace deployment
- Resource existence checks
- Basic orchestrator framework

### 🚧 In Progress / TODO
- Application Insights deployment module
- AKS cluster deployment module
- Grafana deployment module
- OTEL demo deployment module
- Application Insights property retrieval utilities
- Complete orchestrator integration

### 🎯 Future Enhancements
- Module dependency management
- Configuration file support
- Parallel deployment execution
- Enhanced error recovery
- Automated rollback capabilities

## Validation and Testing

All modules are designed to work with the existing PowerShell validation tools in `tools/powershell-validation/`:

```powershell
# Validate individual modules
.\tools\powershell-validation\Test-PowerShellSyntax.ps1 -FilePath "scripts\core\Common-Functions.ps1"
.\tools\powershell-validation\Quick-Fix.ps1 -FilePath "scripts\deployment\Deploy-LogAnalytics.ps1"

# Validate main orchestrator
.\tools\powershell-validation\Quick-Fix.ps1 -FilePath "Deploy-Complete-Modular.ps1"
```

## Contributing

When adding new modules:

1. **Follow naming conventions**: `Deploy-<ResourceType>.ps1` for deployment modules
2. **Use common functions**: Import and use functions from `Common-Functions.ps1`
3. **Include parameter validation**: Use `[Parameter(Mandatory = $true)]` attributes
4. **Support skip-if-exists**: Include logic to skip deployment if resources exist
5. **Return structured outputs**: Use hashtables with consistent property naming
6. **Add documentation**: Update this README with new module information
7. **Validate syntax**: Run PowerShell validation tools before committing

This modular approach ensures the deployment system remains maintainable and reliable as it grows in complexity.
