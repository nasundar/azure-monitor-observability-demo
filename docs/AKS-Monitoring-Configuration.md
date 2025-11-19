# AKS Monitoring Configuration

Guide for configuring Container Insights and Prometheus monitoring on new and existing AKS clusters.

## Overview

The deployment supports:
- **New clusters**: Automatic monitoring during deployment
- **Existing clusters**: Detection and configuration of missing components
- **Reconfiguration**: Fixing incorrect monitoring setup

## Monitoring Components

### Container Insights
- Collects container logs, performance metrics, Kubernetes events
- Storage: Log Analytics Workspace
- Features: Live logs, performance monitoring, pod/node insights

### Prometheus Metrics
- Collects custom and Kubernetes metrics
- Storage: Azure Monitor Workspace
- Features: Prometheus-compatible scraping, Grafana integration

## Automatic Configuration

### New AKS Cluster
```powershell
# Deploy with monitoring
.\scripts\deployment\Deploy-AKS.ps1 `
    -BaseName "myapp" `
    -ResourceGroupName "rg-monitoring" `
    -Region "East US"
```

The script:
1. Deploys AKS cluster via Bicep
2. Configures Container Insights with Log Analytics
3. Enables Prometheus with Azure Monitor Workspace
4. Verifies configuration

### Existing Cluster
```powershell
# Check and configure existing cluster
.\scripts\deployment\Deploy-AKS.ps1 `
    -BaseName "myapp" `
    -ResourceGroupName "rg-monitoring" `
    -Region "East US" `
    -SkipIfExists
```

The script:
1. Detects existing cluster
2. Checks current monitoring
3. Configures missing components
4. Skips correct configurations

## Manual Configuration

### Standalone Utility
For clusters not deployed through our scripts:

```powershell
.\scripts\utilities\Configure-ExistingAKSMonitoring.ps1 `
    -AKSClusterName "my-cluster" `
    -ResourceGroupName "my-rg" `
    -LogAnalyticsWorkspaceResourceId "/subscriptions/.../workspaces/my-law" `
    -AzureMonitorWorkspaceResourceId "/subscriptions/.../accounts/my-amw"
```

### Parameters
- `AKSClusterName` - Existing cluster name
- `ResourceGroupName` - Resource group name
- `LogAnalyticsWorkspaceResourceId` - Full Log Analytics resource ID
- `AzureMonitorWorkspaceResourceId` - Full Azure Monitor workspace ID
- `-Force` - Skip confirmation prompts (automation)
- `-WhatIf` - Preview changes without applying

### Interactive Mode
```powershell
.\scripts\utilities\Configure-ExistingAKSMonitoring.ps1 `
    -AKSClusterName "my-cluster" `
    -ResourceGroupName "my-rg" `
    -LogAnalyticsWorkspaceResourceId "..." `
    -AzureMonitorWorkspaceResourceId "..."

# Output:
# === Current Monitoring Status ===
# Container Insights: False
# Prometheus Metrics: False
# 
# Configure Container Insights? (y/N): y
# Configuring...
# ✓ Container Insights configured successfully!
```

### Automated Mode
```powershell
.\scripts\utilities\Configure-ExistingAKSMonitoring.ps1 `
    -AKSClusterName "my-cluster" `
    -ResourceGroupName "my-rg" `
    -LogAnalyticsWorkspaceResourceId "..." `
    -AzureMonitorWorkspaceResourceId "..." `
    -Force
```

### Preview Mode
```powershell
.\scripts\utilities\Configure-ExistingAKSMonitoring.ps1 `
    -AKSClusterName "my-cluster" `
    -ResourceGroupName "my-rg" `
    -LogAnalyticsWorkspaceResourceId "..." `
    -AzureMonitorWorkspaceResourceId "..." `
    -WhatIf
```

## Configuration Scenarios

| Scenario | Current State | Action | Result |
|----------|---------------|--------|--------|
| Unconfigured | No monitoring | Configure both | Full setup |
| Partial | Container Insights only | Add Prometheus | Complete monitoring |
| Incorrect | Wrong workspace | Reconfigure | Correct workspace |
| Configured | Both correct | No changes | Preserved |

## Verification

After configuration:
```
=== Monitoring Configuration Complete ===
Container Insights:
  Enabled: True
  Workspace: /subscriptions/.../workspaces/law-myapp

Prometheus Metrics:
  Enabled: True
  Workspace: /subscriptions/.../accounts/amw-myapp

✓ Monitoring configured successfully!
```

## Troubleshooting

### Permission Errors
- Require `Azure Kubernetes Service Cluster Admin` on AKS
- Require `Contributor` on workspaces

### Workspace Not Found
- Verify resource IDs are correct
- Confirm workspaces exist
- Check access permissions

### Configuration Fails
- Verify AKS cluster is in `Succeeded` state
- Ensure Azure CLI authentication
- Review error messages

### Manual Verification
```bash
# Check Container Insights
az aks show -g "my-rg" -n "my-cluster" --query "addonProfiles.omsagent"

# Check Prometheus
az aks show -g "my-rg" -n "my-cluster" --query "azureMonitorProfile.metrics"
```

### Disable Monitoring
```bash
# Disable Container Insights
az aks disable-addons -g "my-rg" -n "my-cluster" --addons monitoring

# Disable Prometheus
az aks update -g "my-rg" -n "my-cluster" --disable-azure-monitor-metrics
```

## Integration Flow

```
Deploy-Complete-Modular.ps1
  ↓
Deploy-LogAnalytics.ps1
  ↓
Deploy-AzureMonitorWorkspace.ps1
  ↓
Deploy-AKS.ps1 (configures monitoring)
  ↓
Deploy-Grafana.ps1
  ↓
Deploy-OTELDemo.ps1
```

Each step validates prerequisites and handles both new and existing resources.

