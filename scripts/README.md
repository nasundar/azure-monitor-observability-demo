# Scripts Directory

Modular PowerShell deployment scripts for Azure Monitor Observability Demo.

## 📁 Structure

```
scripts/
├── core/                    # Shared utilities
│   ├── Common-Functions.ps1 # Reusable functions for all scripts
│   └── Prerequisites.ps1    # Azure feature registration & setup
├── deployment/              # Deployment modules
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
└── utilities/               # Helper scripts
    ├── Resource-Checks.ps1
    ├── Configure-ExistingAKSMonitoring.ps1
    └── ConfigMap-Utilities.ps1
```

## 🚀 Usage

### Orchestrated Deployment (Recommended)
```powershell
# From project root - deploys everything
.\Deploy-Complete-Modular.ps1 -SubscriptionId "sub-id" -BaseName "myproject"

# With options
.\Deploy-Complete-Modular.ps1 `
    -SubscriptionId "sub-id" `
    -BaseName "myproject" `
    -SkipHealthSetup $false `
    -ExistingGrafanaResourceId "/subscriptions/..."
```

### Individual Module Deployment
```powershell
# Deploy specific components (order matters)
.\scripts\deployment\Deploy-LogAnalytics.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
.\scripts\deployment\Deploy-AzureMonitorWorkspace.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
.\scripts\deployment\Deploy-ApplicationInsights.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
.\scripts\deployment\Deploy-AKS.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
```

## 📦 Core Modules

### Deployment Modules

#### Infrastructure Components
- **Deploy-LogAnalytics.ps1** - Log Analytics workspace for Container Insights
- **Deploy-AzureMonitorWorkspace.ps1** - Prometheus-compatible metrics storage
- **Deploy-ApplicationInsights.ps1** - APM with OTLP endpoints
- **Deploy-Grafana.ps1** - Dashboard workspace (new or existing)
- **Deploy-AKS.ps1** - Kubernetes cluster with monitoring

#### Identity & Permissions
- **Deploy-ManagedIdentity.ps1** - User assigned managed identity
- **Deploy-RoleAssignment.ps1** - Resource group RBAC
- **Configure-AKSPermissions.ps1** - AKS-specific permissions (otelcollector mode)

#### Health & Alerting (Optional)
- **Deploy-ActionGroup.ps1** - Alert routing
- **Deploy-ServiceGroup.ps1** - Resource health grouping
- **Deploy-ServiceGroupRoleAssignment.ps1** - Service Group RBAC
- **Add-ServiceGroupMembers.ps1** - Resource registration
- **Deploy-HealthModel.ps1** - Service health topology

#### Application Workload
- **Deploy-OTELDemo.ps1** - OpenTelemetry demo application

### Utility Modules
- **Resource-Checks.ps1** - Validate resource existence
- **Configure-ExistingAKSMonitoring.ps1** - Add monitoring to existing clusters
- **ConfigMap-Utilities.ps1** - Kubernetes ConfigMap helpers

## 🔧 Module Design Principles

### Modularity
- One script per component
- Independent execution capability
- Clear input/output contracts
- Minimal cross-dependencies

### Reliability
- Comprehensive error handling
- Resource existence checking
- Skip-if-exists logic
- Retry mechanisms for transient failures

### Maintainability
- Consistent naming conventions
- Shared common functions
- Structured logging
- Parameter validation

## � Common Parameters

All deployment modules accept:
- `-SubscriptionId` (required) - Azure subscription
- `-BaseName` (required) - Resource naming prefix
- `-Region` (optional) - Azure region (default: "South Central US")
- `-SkipIfExists` (optional) - Skip if resource exists

## 🧪 Validation

Test scripts before deployment:

```powershell
# Validate PowerShell syntax
Get-ChildItem -Recurse -Filter *.ps1 | ForEach-Object {
    $errors = @()
    $null = [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$null, [ref]$errors)
    if ($errors.Count -eq 0) {
        Write-Host "✓ $($_.Name)" -ForegroundColor Green
    } else {
        Write-Host "✗ $($_.Name): $($errors.Count) error(s)" -ForegroundColor Red
    }
}
```

## 🤝 Contributing

When adding new modules:

1. Follow naming convention: `Deploy-<ResourceType>.ps1`
2. Use functions from `Common-Functions.ps1`
3. Include `[Parameter(Mandatory = $true)]` attributes
4. Support `-SkipIfExists` logic
5. Return structured outputs (hashtables)
6. Document parameters and examples
7. Validate syntax before committing

See [CONTRIBUTING.md](../CONTRIBUTING.md) for full guidelines.
