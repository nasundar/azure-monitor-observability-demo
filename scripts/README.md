# Scripts Directory

Modular PowerShell scripts for Azure Monitor Observability Demo deployment.

## Structure

```
scripts/
├── core/                           # Shared utilities and prerequisite management
│   ├── Common-Functions.ps1
│   └── Prerequisites.ps1
├── deployment/                     # Modular deployment steps consumed by the orchestrator
│   ├── Deploy-LogAnalytics.ps1
│   ├── Deploy-AzureMonitorWorkspace.ps1
│   ├── Deploy-ApplicationInsights.ps1
│   ├── Deploy-Grafana.ps1
│   ├── Deploy-AKS.ps1
│   ├── Configure-AKSPermissions.ps1
│   ├── Deploy-ManagedIdentity.ps1
│   ├── Deploy-RoleAssignment.ps1
│   ├── Deploy-ActionGroup.ps1
│   ├── Deploy-ServiceGroup.ps1
│   ├── Deploy-ServiceGroupRoleAssignment.ps1
│   ├── Add-ServiceGroupMembers.ps1
│   ├── Deploy-HealthModel.ps1
│   └── Deploy-OTELDemo.ps1
├── utilities/                      # Supporting scripts and helper routines
│   ├── Resource-Checks.ps1
│   ├── Configure-ExistingAKSMonitoring.ps1
│   └── ConfigMap-Utilities.ps1
└── bicep/                          # Azure Resource Manager (Bicep) templates
    ├── aks.bicep
    ├── applicationinsights.bicep
    ├── azuremonitorworkspace.bicep
    ├── grafana.bicep
    ├── loganalytics.bicep
    └── healthModel.bicep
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
- Supports reusing an existing Azure Managed Grafana instance via `-ExistingGrafanaResourceId`
- Skips or runs Action Group, Service Group, and Health Model steps through `-SkipHealthSetup`
- Offers comprehensive error handling and partial deployment status reporting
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

# Include health setup (Action Group, Service Group, Health Model)
.\Deploy-Complete-Modular.ps1 -SubscriptionId "12345..." -BaseName "myproject" -SkipHealthSetup $false

# Reuse an existing Azure Managed Grafana workspace
.\Deploy-Complete-Modular.ps1 -SubscriptionId "12345..." -BaseName "myproject" -ExistingGrafanaResourceId "/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Dashboard/grafana/<name>"

# Switch OTEL instrumentation mode
.\Deploy-Complete-Modular.ps1 -SubscriptionId "12345..." -BaseName "myproject" -InstrumentationType "autoconfiguration"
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

```powershell
# Log Analytics only
.\scripts\deployment\Deploy-LogAnalytics.ps1 -BaseName "myproject" -Region "southcentralus" -ResourceGroupName "myproject-rg"

# Azure Monitor Workspace only
.\scripts\deployment\Deploy-AzureMonitorWorkspace.ps1 -BaseName "myproject" -Region "southcentralus" -ResourceGroupName "myproject-rg"
```

### Running Complete Orchestrated Deployment
The orchestrator commands above cover the most common scenarios. Combine the following switches as needed:

- `-SkipPrerequisites`: Bypass feature registration after the first run.
- `-SkipOtelDemo`: Deploy infrastructure only.
- `-SkipHealthSetup $false`: Opt in to Action Group, Service Group, and Health Model provisioning.
- `-ExistingGrafanaResourceId`: Reuse an existing Azure Managed Grafana workspace.
- `-InstrumentationType`: Choose between `otelcollector` (default) and `autoconfiguration` modes.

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

#### `Deploy-ApplicationInsights.ps1`
**Purpose**: Provision Application Insights connected to the Azure Monitor Workspace
**Features**:
- Generates the required parameter file on each run (ignored by Git)
- Configures OTLP endpoints for traces, metrics, and logs
- Returns instrumentation keys and workspace references for later modules

#### `Deploy-Grafana.ps1`
**Purpose**: Deploy or reuse an Azure Managed Grafana instance and integrate it with Azure Monitor
**Features**:
- Accepts `-ExistingGrafanaResourceId` to reuse an existing workspace
- Assigns managed identity permissions to required resource groups
- Adds Azure Monitor Workspace integrations with retry and validation logic

#### `Deploy-AKS.ps1`
**Purpose**: Deploy the AKS cluster with Azure Monitor integration
**Features**:
- Enables Container Insights and Prometheus scraping
- Outputs cluster connection details for subsequent modules
- Supports `-SkipIfExists` to reuse an existing cluster

#### `Configure-AKSPermissions.ps1`
**Purpose**: Grant AKS permissions needed by the OpenTelemetry collector instrumentation mode
**Features**:
- Assigns required roles to the AKS managed identity
- Runs only when `-InstrumentationType` is `otelcollector`

#### `Deploy-ManagedIdentity.ps1`
**Purpose**: Create the user assigned managed identity used by health and alerting components
**Features**:
- Safely reuses existing identities when `-SkipIfExists` is specified
- Surfaces identity IDs and principals for RBAC stages

#### `Deploy-RoleAssignment.ps1`
**Purpose**: Apply resource group level RBAC for the managed identity
**Features**:
- Grants monitoring and reader roles required by subsequent modules
- Skips creation when assignments already exist

#### `Deploy-ActionGroup.ps1`
**Purpose**: Configure the Azure Monitor Action Group for alert delivery
**Features**:
- Supports `-SkipIfExists` to avoid recreating alert receivers
- Outputs Action Group identifiers consumed by the health model

#### `Deploy-ServiceGroup.ps1`
**Purpose**: Create the Service Group that represents the monitored workload
**Features**:
- Establishes the logical grouping for health roll-ups
- Returns identifiers used by membership and health model steps

#### `Deploy-ServiceGroupRoleAssignment.ps1`
**Purpose**: Assign the managed identity the permissions required to manage the Service Group
**Features**:
- Grants Contributor permissions on the Service Group resource
- Validates existing assignments before creating new ones

#### `Add-ServiceGroupMembers.ps1`
**Purpose**: Register deployed resources as Service Group members
**Features**:
- Adds AKS, Application Insights, Log Analytics, and Grafana resources to the group
- Skips resources that are already registered

#### `Deploy-HealthModel.ps1`
**Purpose**: Publish the Azure Monitor health model linked to the Service Group
**Features**:
- Generates a parameters file describing the service topology
- Deploys the health model and reports success or failure status

#### `Deploy-OTELDemo.ps1`
**Purpose**: Deploy the sample OpenTelemetry demo workload
**Features**:
- Installs Helm charts and supporting Kubernetes resources
- Supports both `otelcollector` and `autoconfiguration` instrumentation modes
- Can be skipped entirely with `-SkipOtelDemo`

### Utility Modules

#### `Resource-Checks.ps1`
**Purpose**: Resource existence validation and property retrieval
**Features**:
- Application Insights existence checking
- AKS cluster existence checking
- Resource group validation
- Existing resource property extraction

#### `ConfigMap-Utilities.ps1`
**Purpose**: Helper functions for working with Kubernetes ConfigMaps during deployment
**Features**:
- Creates, updates, and cleans ConfigMaps used by the OTEL demo
- Handles size constraints by trimming dashboard payloads when required

## Migration Status

### ✅ Completed Modules
- Core common functions and prerequisite bootstrap
- Log Analytics and Azure Monitor Workspace deployments
- Application Insights with OTLP integration
- Azure Managed Grafana deployment and reuse logic
- AKS cluster provisioning with optional permissions configuration
- User assigned managed identity creation and RBAC assignment
- Azure Monitor Action Group and Service Group deployments
- Service Group membership and health model publishing
- OpenTelemetry demo installation (switchable instrumentation modes)
- Resource validation utilities and full orchestrator workflow

### 🚧 In Progress / TODO
- Additional unit and integration test coverage for PowerShell modules
- Expanded CI/CD examples (GitHub Actions, Azure DevOps)
- Optional teardown scripts and automated clean-up helpers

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
