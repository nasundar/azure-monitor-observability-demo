# Azure Monitor Observability Demo

A **complete, production-ready** deployment solution for Azure Kubernetes Service (AKS) with comprehensive Azure Monitor integration, OpenTelemetry demo application, and Application Insights OTLP support.

## 🚀 Quick Start

### Prerequisites (2 minutes)
- **Azure CLI**: `winget install Microsoft.AzureCLI` 
- **PowerShell 7+**: `winget install Microsoft.PowerShell`
- **kubectl**: Download from [Kubernetes releases](https://kubernetes.io/docs/tasks/tools/install-kubectl-windows/)
- **Azure subscription** with Contributor access

### Validation (1 minute)
```powershell
# Quick environment check
az --version           # Need: 2.50.0+
$PSVersionTable.PSVersion  # Need: 7.0.0+  
kubectl version --client   # Need: 1.25.0+
az account show       # Verify subscription access
```

### Parameter Configuration (Optional)
For advanced scenarios, you can customize Bicep parameters:
```powershell
# Copy template parameters to local files
Copy-Item "modules\*.parameters.json" -Destination { $_.Name -replace '\.parameters\.json$', '.parameters.local.json' }
# Edit .local.json files with your specific values
# See PARAMETER_FILES_GUIDE.md for details
```

### One-Command Deployment (2 minutes)

```powershell
.\Deploy-Complete-Modular.ps1 -SubscriptionId "your-subscription-id" -BaseName "azmon-demo"
```

This deploys:
- ✅ Resource Group
- ✅ Log Analytics Workspace  
- ✅ Application Insights with OTLP endpoints
- ✅ AKS cluster with monitoring enabled
- ✅ OpenTelemetry demo application
- ✅ All required permissions and identities

## 🏗️ Architecture

### Components Deployed
- **AKS Cluster**: Container monitoring, node monitoring, managed identity
- **Application Insights**: OTLP traces/logs/metrics endpoints, telemetry collection
- **Log Analytics**: Container insights, resource logs, query workspace
- **OpenTelemetry Demo**: Multi-service microservices app with telemetry generation

### Key Features
- **OTLP Integration**: Application Insights receives OpenTelemetry data directly
- **Managed Identity**: AKS uses managed identity for Application Insights authentication
- **Modular Design**: Each component can be deployed independently
- **Production Ready**: Proper RBAC, networking, and monitoring configuration

## 📋 Deployment Options

### Complete Deployment
```powershell
# Deploy everything with defaults
.\Deploy-Complete-Modular.ps1 -SubscriptionId "sub-id" -BaseName "myproject"

# Custom region
.\Deploy-Complete-Modular.ps1 -SubscriptionId "sub-id" -BaseName "myproject" -Location "East US"

# Skip OTEL demo
.\Deploy-Complete-Modular.ps1 -SubscriptionId "sub-id" -BaseName "myproject" -SkipOtelDemo
```

### Individual Components
```powershell
# Deploy specific components
.\scripts\deployment\Deploy-LogAnalytics.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
.\scripts\deployment\Deploy-ApplicationInsights.ps1 -SubscriptionId "sub-id" -BaseName "myproject"  
.\scripts\deployment\Deploy-AKS.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
.\scripts\deployment\Deploy-OTELDemo.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
```

## 🔧 Configuration

### Environment Validation
```powershell
# Check prerequisites and configuration
.\Validate-Environment.ps1
```

### Manual Steps (if needed)
```powershell
# Configure AKS permissions manually
.\scripts\deployment\Configure-AKSPermissions.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
```

## 🌐 Accessing the Demo

After deployment completes:

### OpenTelemetry Demo Application
- **Web Store**: http://[external-ip]:8080/
- **Grafana**: http://[external-ip]:8080/grafana/
- **Jaeger UI**: http://[external-ip]:8080/jaeger/ui/
- **Load Generator**: http://[external-ip]:8080/loadgen/

### Azure Portal
- **Application Insights**: View traces, logs, and metrics
- **Log Analytics**: Query container and application logs  
- **AKS**: Monitor cluster health and workloads

## 📊 Monitoring & Telemetry

### Application Insights Integration
- **Traces**: Distributed tracing via OTLP
- **Logs**: Application and container logs
- **Metrics**: Custom and system metrics
- **Authentication**: AKS managed identity

### Key Queries
```kusto
// View OpenTelemetry traces
traces
| where timestamp > ago(1h)
| project timestamp, message, severityLevel

// Container insights
ContainerLog
| where TimeGenerated > ago(1h)
| project TimeGenerated, Computer, ContainerID, LogEntry
```

## 🛠️ Troubleshooting

### Common Issues

**YAML Control Characters Error**
- ✅ **Fixed**: Enhanced UTF-8 encoding without BOM
- Clean character removal regex implemented

**ConfigMap Size Limit**  
- ✅ **Fixed**: Large ConfigMaps automatically reduced
- Grafana dashboards minimized to fit Kubernetes limits

**Namespace Deployment**
- ✅ **Fixed**: Explicit namespace targeting in kubectl commands
- All resources deployed to `otel-demo` namespace

**Managed Identity Issues**
- ✅ **Fixed**: Consistent identity extraction from AKS agent pool
- Automatic RBAC configuration

### Validation Commands
```bash
# Check AKS cluster
kubectl get nodes

# Check OTEL demo
kubectl get pods -n otel-demo
kubectl get services -n otel-demo

# Check Application Insights connectivity
kubectl logs -n otel-demo deployment/otel-collector
```

### AI-Friendly Commands
```powershell
# Validate all PowerShell scripts
Get-ChildItem -Recurse -Filter *.ps1 | ForEach-Object {
    $errors = @()
    $null = [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$null, [ref]$errors)
    if ($errors.Count -eq 0) {
        Write-Host "✓ $($_.Name)" -ForegroundColor Green
    } else {
        Write-Host "✗ $($_.Name): $($errors.Count) error(s)" -ForegroundColor Red
    }
}

# Complete environment validation
.\Validate-Environment.ps1
```

## 📁 Project Structure

```
├── scripts/
│   ├── core/                       # Shared utilities and prerequisite orchestration
│   │   ├── Common-Functions.ps1
│   │   └── Prerequisites.ps1
│   ├── deployment/                 # Component deployment modules (invoked by the orchestrator)
│   │   ├── Deploy-LogAnalytics.ps1
│   │   ├── Deploy-AzureMonitorWorkspace.ps1
│   │   ├── Deploy-ApplicationInsights.ps1
│   │   ├── Deploy-Grafana.ps1
│   │   ├── Deploy-AKS.ps1
│   │   ├── Configure-AKSPermissions.ps1
│   │   ├── Deploy-ManagedIdentity.ps1
│   │   ├── Deploy-RoleAssignment.ps1
│   │   ├── Deploy-ActionGroup.ps1
│   │   ├── Deploy-ServiceGroup.ps1
│   │   ├── Deploy-ServiceGroupRoleAssignment.ps1
│   │   ├── Add-ServiceGroupMembers.ps1
│   │   ├── Deploy-HealthModel.ps1
│   │   └── Deploy-OTELDemo.ps1
│   ├── utilities/                  # Supporting scripts and helpers
│   │   ├── Resource-Checks.ps1
│   │   ├── Configure-ExistingAKSMonitoring.ps1
│   │   └── ConfigMap-Utilities.ps1
│   └── bicep/                      # ARM/Bicep templates used by deployment modules
│       ├── aks.bicep
│       ├── applicationinsights.bicep
│       ├── azuremonitorworkspace.bicep
│       ├── grafana.bicep
│       ├── loganalytics.bicep
│       └── healthModel.bicep
├── modules/                        # Parameter files (generated) and supporting manifests
│   ├── *.parameters.json           # Generated during deployment (ignored by Git)
│   ├── grafana-dashboards-minimal.yaml
│   └── otel-demo-deployment-template.yaml
├── Deploy-Complete-Modular.ps1     # Main orchestrator script
├── Validate-Environment.ps1        # Environment checker
└── README.md                       # This file
```

## 🔒 Security & Permissions

### Azure RBAC
- **AKS Cluster**: Managed identity with Monitoring Metrics Publisher role
- **Application Insights**: OTLP endpoint access via managed identity
- **Log Analytics**: Container insights and query permissions

### Kubernetes RBAC  
- Service accounts for each component
- Cluster roles for monitoring and telemetry collection
- Network policies (optional, can be enabled)

## 🚀 Advanced Usage

### Custom Configuration
```powershell
# Use existing Log Analytics workspace
.\Deploy-Complete-Modular.ps1 -SubscriptionId "sub-id" -BaseName "myproject" -ExistingWorkspaceId "/subscriptions/.../workspaces/existing"

# Custom AKS node configuration
# Edit scripts/bicep/aks.bicep before deployment
```

### Integration with CI/CD
```yaml
# Azure DevOps Pipeline example
- task: AzurePowerShell@5
  inputs:
    azureSubscription: 'service-connection'
    ScriptType: 'FilePath'
    ScriptPath: 'Deploy-Complete-Modular.ps1'
    ScriptArguments: '-SubscriptionId $(subscriptionId) -BaseName $(baseName)'
```

## 📝 Recent Updates

- ✅ **YAML Control Characters**: Fixed encoding issues in Kubernetes manifests
- ✅ **ConfigMap Size Limits**: Implemented automatic size reduction for large ConfigMaps  
- ✅ **Namespace Consistency**: Explicit namespace targeting for all deployments
- ✅ **Managed Identity**: Robust identity extraction and RBAC configuration
- ✅ **Error Handling**: Enhanced error reporting and partial deployment support
- ✅ **Existing Grafana Support**: Reuse an Azure Managed Grafana instance without redeployment
- ✅ **Health Setup Toggle**: Control Action Group, Service Group, and Health Model steps via `-SkipHealthSetup`

## 🤝 Contributing

This project is designed to be **agentic-friendly** for AI assistants and automated workflows:

- **Modular script design** for independent component deployment
- **Comprehensive error handling** and validation
- **Clear parameter documentation** and examples  
- **Consistent output formatting** for automation parsing

See **[CONTRIBUTING.md](CONTRIBUTING.md)** for detailed guidelines on:
- 🏗️ Project architecture and modularity principles
- 📋 Development guidelines and best practices
- 🧩 Adding new components and maintaining structure
- 🔄 Integration patterns and dependency management

## 📚 Additional Documentation

- **[Contributing Guide](CONTRIBUTING.md)** - Development guidelines and architecture
- **[Troubleshooting Guide](docs/TROUBLESHOOTING.md)** - Common issues and solutions
- **[AKS Monitoring Configuration](docs/AKS-Monitoring-Configuration.md)** - Advanced monitoring setup
- [Azure Monitor Documentation](https://docs.microsoft.com/en-us/azure/azure-monitor/)
- [Azure Kubernetes Service Documentation](https://docs.microsoft.com/en-us/azure/aks/)
- [OpenTelemetry Documentation](https://opentelemetry.io/docs/)
- [Application Insights OTLP Support](https://docs.microsoft.com/en-us/azure/azure-monitor/app/opentelemetry-overview)

## 📋 Prerequisites

- Azure CLI installed and configured
- PowerShell 7.0+ (PowerShell Core recommended)
- kubectl CLI tool
- An Azure subscription with appropriate permissions (Contributor or Owner)

## 📂 Project Structure

```
azure-monitor-observability-demo/
├── Deploy-Complete-Modular.ps1          # Main orchestrator for complete deployment
├── Validate-Environment.ps1             # Environment validation script  
├── README.md                            # This documentation
├── CONTRIBUTING.md                      # Development guidelines
├── modules/                             # Bicep infrastructure templates
│   ├── aks.bicep                        # AKS cluster template
│   ├── aks.parameters.json              # AKS parameters
│   ├── applicationinsights.bicep        # Application Insights template
│   ├── applicationinsights.parameters.json  # App Insights parameters
│   ├── grafana.bicep                    # Grafana workspace template
│   ├── grafana.parameters.json          # Grafana parameters
│   ├── otel-demo-deployment-template.yaml     # OTEL demo deployment
│   ├── azure-monitor-instrumentation-template.yaml  # Azure Monitor config
│   └── otel-demo-autoconfig-template.yaml     # OTEL auto-configuration
├── scripts/
│   ├── core/                            # Core functionality
│   │   ├── Common-Functions.ps1         # Shared utilities
│   │   └── Prerequisites.ps1            # Prerequisites setup
│   ├── deployment/                      # Modular deployment scripts
│   │   ├── Deploy-LogAnalytics.ps1      # Log Analytics deployment
│   │   ├── Deploy-AzureMonitorWorkspace.ps1  # Azure Monitor workspace
│   │   ├── Deploy-ApplicationInsights.ps1    # Application Insights
│   │   ├── Deploy-Grafana.ps1           # Grafana deployment
│   │   ├── Deploy-AKS.ps1               # AKS cluster deployment
│   │   ├── Deploy-OTELDemo.ps1          # OpenTelemetry demo
│   │   ├── Configure-AKSPermissions.ps1 # AKS permissions configuration
│   │   └── ConfigMap-Utilities.ps1      # Kubernetes ConfigMap utilities
│   ├── utilities/                       # Helper scripts
│   │   ├── Configure-ExistingAKSMonitoring.ps1  # Existing AKS setup
│   │   └── Resource-Checks.ps1          # Resource validation
│   └── README.md                        # Scripts documentation
└── docs/
    ├── TROUBLESHOOTING.md               # Common issues and solutions
    └── AKS-Monitoring-Configuration.md  # Advanced monitoring setup
```

## 🏗️ Key Design Principles

### Modular Architecture
- **One script per component**: Each Azure resource has a dedicated deployment script
- **Independent execution**: Scripts can run standalone or orchestrated
- **Minimal dependencies**: Each module handles its own prerequisites
- **Clear boundaries**: Explicit input/output contracts between modules

### Agentic-Friendly Design
- **Predictable structure**: Consistent patterns across all scripts
- **Self-documenting**: Clear parameter definitions and usage examples
- **Error resilient**: Comprehensive error handling and retry logic
- **Validation-first**: Built-in resource checks before deployment

### Best Practices
- **Resource Group level deployment**: Optimal performance and reliability
- **Managed workspaces**: Application Insights auto-provisions dependencies
- **Deployment order**: Log Analytics → Azure Monitor Workspace → App Insights → AKS → OTEL Demo
- **Full observability stack**: Container Insights, Prometheus, Application Insights, and Grafana

## 🔧 Architecture

### Modular Deployment Flow

```mermaid
flowchart TD
  P["1. Prerequisites & Subscription Context<br/>(optional)"] --> RG["2. Resource Group Provisioning"]
  RG --> LA["3. Log Analytics Workspace"]
  LA --> AMW["4. Azure Monitor Workspace"]
  AMW --> AI["5. Application Insights"]
  AI --> G["6. Grafana Workspace<br/>(new or existing)"]
  G --> AKS["7. AKS Cluster"]
  AKS --> AKSP{8. AKS Permissions?<br/>(conditional)}
  AKSP --> UAMI["9. User Assigned Managed Identity"]
  AKS --> UAMI
  UAMI --> UAMIRBAC["10. Managed Identity RBAC"]
  UAMIRBAC --> AG["11a. Action Group<br/>(SkipHealthSetup=false)"]
  AG --> SG["11b. Service Group"]
  SG --> SGRBAC["11c. Service Group RBAC"]
  SGRBAC --> SGM["11d. Service Group Members"]
  SGM --> HM["12. Health Model<br/>(SkipHealthSetup=false)"]
  HM --> OTEL["13. OpenTelemetry Demo<br/>(optional)"]
  UAMIRBAC --> OTEL
  AKSP -->|otelcollector| OTEL
```

Steps 11a–11d and 12 execute only when you opt into health setup (`-SkipHealthSetup $false`). Leave the switch at its default (`$true`) to bypass Action Group, Service Group, and Health Model provisioning. The AKS permissions branch (step 8) runs exclusively for the `otelcollector` instrumentation mode; select `-InstrumentationType autoconfiguration` to skip the additional permission configuration.

### Benefits of Modular Architecture

- **Resilience**: Component failures are isolated; retry individual modules
- **Flexibility**: Deploy only what you need, skip what you don't
- **Maintainability**: Single responsibility per script
- **Debugging**: Clear boundaries make troubleshooting easier
- **Reusability**: Scripts can be composed for different scenarios
- **AI/Agent-Friendly**: Predictable patterns, clear contracts

### Monitoring Stack

This solution provides a complete observability stack:

1. **Application Insights**: APM, distributed tracing, custom metrics
2. **Container Insights**: Container logs, performance, inventory
3. **Prometheus**: Metrics scraping and storage in Azure Monitor Workspace
4. **Azure Monitor Workspace**: Managed Prometheus-compatible storage
5. **Log Analytics**: Centralized log aggregation and querying
6. **OTLP Support**: Native OpenTelemetry protocol endpoints
7. **Auto-Instrumentation**: Automatic SDK injection for applications

### Health & Service Reliability Components

When you enable health setup (`-SkipHealthSetup $false`), the deployment adds:

- **Action Group**: Routes Azure Monitor alerts to email, SMS, webhooks, or other receivers.
- **Service Group**: Groups related resources so that Azure Monitor can track composite health.
- **Service Group RBAC**: Assigns the managed identity permissions to manage the Service Group.
- **Service Group Membership**: Registers the deployed resources as members of the Service Group.
- **Health Model**: Publishes a service health definition that maps dependencies and surfaces outage signals.

These components rely on the user assigned managed identity created earlier in the deployment and provide production-ready alerting and health roll-ups when you need them.

## 📝 Common Parameters

All deployment scripts accept standard parameters:

- **`-SubscriptionId`** (required): Azure subscription ID
- **`-BaseName`** (required): Base name for resource naming convention
- **`-Region`** (optional): Azure region (default: "South Central US")

### Orchestrator-Specific Parameters

The `Deploy-Complete-Modular.ps1` orchestrator provides additional options:

- **`-SkipIfExists`**: Skip deployment if resources already exist
- **`-SkipPrerequisites`**: Skip prerequisites setup (extensions, feature registration)
- **`-SkipOtelDemo`**: Skip OpenTelemetry demo deployment
- **`-SkipHealthSetup`**: Skip Action Group, Service Group, and Health Model setup (default: `$true`)
- **`-OtelNamespace`**: Custom Kubernetes namespace for OTEL demo (default: "otel-demo")
- **`-WaitForFeatures`**: Wait for Azure feature registration (default: true)
- **`-ManualValidation`**: Pause between steps for manual verification
- **`-InstrumentationType`**: Choose `otelcollector` (default) or `autoconfiguration` instrumentation mode
- **`-ExistingGrafanaResourceId`**: Reuse an existing Azure Managed Grafana instance instead of deploying a new one

### OpenTelemetry Metrics Configuration Parameters

Control how the OpenTelemetry demo application exports metrics:

- **`-MetricsTemporalityPreference`**: Metrics temporality type (default: "cumulative")
  - `"cumulative"`: Aggregated values since the start of the process
  - `"delta"`: Values since the last collection interval
- **`-MetricsDefaultHistogramAggregation`**: Histogram aggregation type (default: "explicit_bucket_histogram")
  - `"explicit_bucket_histogram"`: Traditional explicit bucket histograms
  - `"base2_exponential_bucket_histogram"`: Exponential histograms with base-2 exponential buckets

The `metric.type.description` is automatically set based on the combination:
- `cumulative` + `explicit_bucket_histogram` → `cumulative-explicit`
- `cumulative` + `base2_exponential_bucket_histogram` → `cumulative-exponential`
- `delta` + `explicit_bucket_histogram` → `delta-explicit`
- `delta` + `base2_exponential_bucket_histogram` → `delta-exponential`

## 💡 Usage Examples

### Complete Deployment (Recommended for First-Time Setup)

Deploy everything with the orchestrator:

```powershell
# Full deployment with all components (uses default region: southcentralus)
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject"

# Specify a different region
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -Region "East US"

# Skip prerequisites if already configured
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -SkipPrerequisites

# Deploy without OTEL demo
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -SkipOtelDemo

# Skip deployment if resources exist
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -SkipIfExists

# Manual validation mode (debugging)
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -ManualValidation

# Run health and alerting setup (disabled by default)
.\Deploy-Complete-Modular.ps1 `
  -SubscriptionId "12345678-1234-1234-1234-123456789012" `
  -BaseName "myproject" `
  -SkipHealthSetup $false

# Reuse an existing Azure Managed Grafana workspace
.\Deploy-Complete-Modular.ps1 `
  -SubscriptionId "12345678-1234-1234-1234-123456789012" `
  -BaseName "myproject" `
  -ExistingGrafanaResourceId "/subscriptions/<subId>/resourceGroups/<rg>/providers/Microsoft.Dashboard/grafana/<name>"
```

### OpenTelemetry Metrics Configuration Examples

Configure different metrics export behaviors:

```powershell
# Default configuration (cumulative + explicit buckets)
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject"

# Use delta temporality for reduced bandwidth
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -MetricsTemporalityPreference "delta"

# Use exponential histograms for better precision
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -MetricsDefaultHistogramAggregation "base2_exponential_bucket_histogram"

# Combine delta temporality with exponential histograms
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -MetricsTemporalityPreference "delta" `
    -MetricsDefaultHistogramAggregation "base2_exponential_bucket_histogram"
```

### Modular Deployment (Advanced)

Deploy components individually in sequence:

```powershell
# Step 1: Deploy Log Analytics Workspace
.\scripts\deployment\Deploy-LogAnalytics.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -Region "East US"

# Step 2: Deploy Azure Monitor Workspace
.\scripts\deployment\Deploy-AzureMonitorWorkspace.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -Region "East US"

# Step 3: Deploy Application Insights
.\scripts\deployment\Deploy-ApplicationInsights.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -Region "East US"

# Step 4: Deploy AKS Cluster
.\scripts\deployment\Deploy-AKS.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -Region "East US"

# Step 5: Deploy OTEL Demo (optional)
.\scripts\deployment\Deploy-OTELDemo.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject" `
    -Region "East US" `
    -Namespace "otel-demo"
```

### Selective Deployment

Deploy only specific components:

```powershell
# Deploy only monitoring infrastructure (no AKS)
.\scripts\deployment\Deploy-LogAnalytics.ps1 -SubscriptionId "sub-id" -BaseName "myproject" -Region "East US"
.\scripts\deployment\Deploy-AzureMonitorWorkspace.ps1 -SubscriptionId "sub-id" -BaseName "myproject" -Region "East US"
.\scripts\deployment\Deploy-ApplicationInsights.ps1 -SubscriptionId "sub-id" -BaseName "myproject" -Region "East US"

# Deploy only AKS (assumes monitoring resources exist)
.\scripts\deployment\Deploy-AKS.ps1 -SubscriptionId "sub-id" -BaseName "myproject" -Region "East US"

# Add OTEL demo to existing AKS cluster
.\scripts\deployment\Deploy-OTELDemo.ps1 -SubscriptionId "sub-id" -BaseName "myproject" -Region "East US"
```

## 🚀 What Gets Deployed

### Azure Resources

| Resource | Name Pattern | Description |
|----------|-------------|-------------|
| **Resource Group** | `{basename}-rg` | Container for all resources |
| **Log Analytics Workspace** | `{basename}-law` | Central log storage and querying |
| **Azure Monitor Workspace** | `{basename}-amw` | Managed Prometheus metrics storage |
| **Application Insights** | `{basename}-ai` | APM, distributed tracing, OTLP endpoints |
| **AKS Cluster** | `{basename}-aks` | Kubernetes cluster with Azure Monitor integration |

### AKS Cluster Configuration

- **Identity**: System-assigned managed identity
- **Kubernetes Version**: Latest stable (1.28.0+)
- **Node Pool**: Auto-scaling (1-5 nodes)
- **VM Size**: Standard_DS2_v2
- **Monitoring**: 
  - Container Insights enabled
  - Prometheus metrics collection
  - Application Insights integration
  - OTLP endpoints configured
  - Auto-instrumentation support

### OpenTelemetry Demo Components

When deployed, the OTEL demo includes:

- 🌐 **Frontend Web Store**: E-commerce application
- 🛒 **Cart Service**: Shopping cart microservice
- � **Checkout Service**: Payment processing
- 📧 **Email Service**: Email notifications
- 💰 **Payment Service**: Payment gateway
- 📦 **Product Catalog Service**: Product management
- 🚚 **Shipping Service**: Shipping calculations
- 📊 **Grafana**: Metrics dashboards
- 🔍 **Jaeger**: Distributed tracing UI
- ⚡ **Load Generator**: Automatic traffic generation
- 🚩 **Feature Flag Service**: Dynamic feature management

## 🎛️ Monitoring Features

### Enabled by Default

✅ **Container Insights**: Full monitoring of AKS containers and nodes  
✅ **Application Insights**: APM with auto-instrumentation  
✅ **Prometheus Metrics**: Native Prometheus scraping via Azure Monitor Workspace  
✅ **OTLP Support**: OpenTelemetry protocol endpoints for logs, metrics, and traces  
✅ **Distributed Tracing**: End-to-end transaction visibility  
✅ **Auto-Scaling**: Dynamic node scaling based on demand  
✅ **Log Analytics Integration**: Centralized log aggregation  
✅ **Custom Metrics**: Support for application-specific metrics  
✅ **Alerting**: Native Azure Monitor alerts and action groups  

### OTLP Endpoints

The AKS cluster exposes the following OTLP endpoints:

| Endpoint | Port | Protocol | Purpose |
|----------|------|----------|---------|
| **Logs & Traces** | 28331 | OTLP/gRPC | OpenTelemetry logs and traces |
| **Metrics** | 28333 | OTLP/gRPC | OpenTelemetry metrics |
| **Container Insights** | 28330 | Syslog | Container logs and events |

## 🛠️ Validation and Troubleshooting

### Pre-Deployment Validation

Use the built-in resource checks before deployment:

```powershell
# Check if resources exist
.\scripts\utilities\Resource-Checks.ps1 `
    -SubscriptionId "12345678-1234-1234-1234-123456789012" `
    -BaseName "myproject"
```

### Code Validation Tools

Validate PowerShell scripts before making changes:

```powershell
# Test syntax of all PowerShell files
.\tools\powershell-validation\Test-PowerShellSyntax.ps1 -Directory .\scripts

# Check for missing braces
.\tools\powershell-validation\Find-MissingBraces.ps1 -Directory .\scripts

# Validate try/catch blocks
.\tools\powershell-validation\Validate-TryCatch.ps1 -Directory .\scripts

# Format PowerShell code
.\tools\powershell-validation\Format-PowerShellCode.ps1 -FilePath .\scripts\deployment\Deploy-AKS.ps1
```

### Common Issues and Solutions

#### 1. Feature Registration Taking Too Long
**Symptom**: Feature registrations hang or take over 15 minutes  
**Solution**:
```powershell
# Skip waiting for features (use with caution)
.\Deploy-Complete-Modular.ps1 -SubscriptionId "sub-id" -BaseName "myproject" -WaitForFeatures:$false
```

#### 2. Deployment Validation Fails
**Symptom**: Bicep validation errors or permission issues  
**Solution**:
- Ensure all required feature flags are registered:
  ```powershell
  az feature list --namespace Microsoft.ContainerService --query "[?contains(name, 'AzureMonitor')].{Name:name, State:properties.state}"
  ```
- Verify you have Contributor or Owner role on the subscription

#### 3. Permission Errors
**Symptom**: "Authorization failed" or "Insufficient permissions"  
**Solution**:
- Check your Azure role assignments:
  ```powershell
  az role assignment list --assignee $(az ad signed-in-user show --query id -o tsv) --scope "/subscriptions/{subscription-id}"
  ```
- Required roles: Contributor or Owner

#### 4. AKS Version Issues
**Symptom**: Kubernetes version not available in region  
**Solution**:
- Check available versions:
  ```powershell
  az aks get-versions --location "East US" --output table
  ```
- Update `modules/aks.bicep` with a compatible version

#### 5. kubectl Context Issues
**Symptom**: kubectl commands fail after AKS deployment  
**Solution**:
- Refresh AKS credentials:
  ```powershell
  az aks get-credentials --resource-group myproject-rg --name myproject-aks --overwrite-existing
  ```

#### 6. OTEL Demo Deployment Fails
**Symptom**: Helm installation errors or timeout  
**Solution**:
- Verify kubectl connectivity:
  ```powershell
  kubectl get nodes
  ```
- Check AKS cluster status:
  ```powershell
  az aks show --resource-group myproject-rg --name myproject-aks --query provisioningState
  ```
- Retry OTEL demo deployment:
  ```powershell
  .\scripts\deployment\Deploy-OTELDemo.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
  ```

#### 7. Region Parameter Issues
**Symptom**: "True" appears instead of region name in errors  
**Solution**:
- Always use quotes for region names:
  ```powershell
  -Region "East US"  # Correct
  -Region eastus     # Also correct
  -Region            # Incorrect (missing value)
  ```

#### 8. Bicep API Version Warnings
**Symptom**: Warnings about preview API versions  
**Solution**:
- These warnings are **expected and safe** when using cutting-edge features
- Example warning:
  ```
  WARNING: Resource type "Microsoft.ContainerService/managedClusters@2025-08-02-preview" does not have types available
  ```
- Deployment will continue successfully despite the warning

### Manual Validation Mode

For debugging, use manual validation to pause between steps:

```powershell
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "sub-id" `
    -BaseName "myproject" `
    -ManualValidation
```

This will pause after each major step and prompt you to continue.

### Checking Deployment Status

```powershell
# Check resource group
az group show --name myproject-rg

# Check AKS cluster
az aks show --resource-group myproject-rg --name myproject-aks

# Check Application Insights
az monitor app-insights component show --app myproject-ai --resource-group myproject-rg

# Check Log Analytics workspace
az monitor log-analytics workspace show --workspace-name myproject-law --resource-group myproject-rg

# Check Azure Monitor workspace
az monitor account show --name myproject-amw --resource-group myproject-rg
```

## 🗑️ Clean Up

### Remove All Resources

To delete all deployed resources:

```powershell
# Delete the resource group (removes all contained resources)
az group delete --name myproject-rg --yes --no-wait
```

### Remove Individual Components

Remove specific components while keeping others:

```powershell
# Remove OTEL demo only
kubectl delete namespace otel-demo

# Remove AKS cluster only
az aks delete --resource-group myproject-rg --name myproject-aks --yes --no-wait

# Remove Application Insights only
az monitor app-insights component delete --app myproject-ai --resource-group myproject-rg

# Remove Log Analytics workspace only
az monitor log-analytics workspace delete --workspace-name myproject-law --resource-group myproject-rg --yes

# Remove Azure Monitor workspace only
az monitor account delete --name myproject-amw --resource-group myproject-rg --yes
```

### Verify Deletion

```powershell
# Check if resource group exists
az group show --name myproject-rg

# List all resources in subscription (to verify cleanup)
az resource list --query "[?resourceGroup=='myproject-rg']" --output table
```

## 📚 Additional Documentation

- **[Modular Architecture Deep-Dive](./MODULAR_ARCHITECTURE_COMPLETE.md)**: Complete architecture overview, design decisions, and benefits analysis
- **[Project Status Report](./PROJECT_STATUS.md)**: Comprehensive project metrics, file inventory, and completion status
- **[Scripts Documentation](./scripts/README.md)**: Detailed guide to all deployment scripts, utilities, and workflows
- **[Validation Tools](./tools/README.md)**: PowerShell validation and linting tools documentation

### Technical References

- **[Azure Monitor Workspaces Architecture](./AZURE_MONITOR_WORKSPACES.md)**: Detailed workspace integration and architecture
- **[Dual Workspace Integration](./DUAL_WORKSPACE_INTEGRATION.md)**: Grafana integration with multiple Azure Monitor Workspaces

## 🤝 Contributing

### Code Quality Standards

All PowerShell scripts must pass validation:

```powershell
# Run all validation checks
.\tools\powershell-validation\Test-PowerShellSyntax.ps1 -Directory .\scripts
.\tools\powershell-validation\Find-MissingBraces.ps1 -Directory .\scripts
.\tools\powershell-validation\Validate-TryCatch.ps1 -Directory .\scripts
```

### Script Development Guidelines

1. **Modular Design**: One script per component/resource
2. **Error Handling**: Comprehensive try/catch blocks
3. **Parameter Validation**: Use `[Parameter]` attributes
4. **Documentation**: Clear comments and usage examples
5. **Logging**: Informative Write-Host messages with status indicators
6. **Idempotency**: Scripts should be safe to run multiple times

## 📄 License

This project is provided as-is for demonstration and educational purposes.

## 🔗 Related Resources

- [Azure Monitor Documentation](https://docs.microsoft.com/azure/azure-monitor/)
- [Azure Kubernetes Service Documentation](https://docs.microsoft.com/azure/aks/)
- [Application Insights Documentation](https://docs.microsoft.com/azure/azure-monitor/app/app-insights-overview)
- [OpenTelemetry Documentation](https://opentelemetry.io/docs/)
- [Bicep Documentation](https://docs.microsoft.com/azure/azure-resource-manager/bicep/)

---

**Built with ❤️ for Azure Monitor Observability Demo**
