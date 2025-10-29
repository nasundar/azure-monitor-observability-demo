# AKS Monitoring Configuration Guide

This guide explains how to configure Container Insights and Prometheus monitoring for both new and existing AKS clusters in the Azure Monitor Observability Demo.

## Overview

The deployment scripts now support:
- **New AKS clusters**: Automatic monitoring configuration during deployment
- **Existing AKS clusters**: Detection and configuration of missing monitoring components
- **Reconfiguration**: Fixing incorrectly configured monitoring for existing clusters

## Monitoring Components

### Container Insights
- **Purpose**: Collects container logs, performance metrics, and Kubernetes events
- **Storage**: Log Analytics Workspace
- **Features**: Live logs, container performance, node and pod monitoring

### Prometheus Metrics
- **Purpose**: Collects custom metrics and Kubernetes metrics
- **Storage**: Azure Monitor Workspace
- **Features**: Custom metrics, Prometheus-compatible scraping, Grafana integration

## Automatic Configuration

### During New Deployment

When deploying a new AKS cluster using `Deploy-AKS.ps1`, monitoring is automatically configured:

```powershell
# Deploy new AKS cluster with monitoring
.\scripts\deployment\Deploy-AKS.ps1 -BaseName "myapp" -ResourceGroupName "rg-monitoring" -Region "East US"
```

The script will:
1. Deploy the AKS cluster using Bicep
2. Configure Container Insights with the specified Log Analytics workspace
3. Enable Prometheus metrics collection with the specified Azure Monitor workspace
4. Verify the configuration

### For Existing Clusters

When running `Deploy-AKS.ps1` with `-SkipIfExists` on an existing cluster:

```powershell
# Check and configure existing AKS cluster
.\scripts\deployment\Deploy-AKS.ps1 -BaseName "myapp" -ResourceGroupName "rg-monitoring" -Region "East US" -SkipIfExists
```

The script will:
1. Detect that the cluster already exists
2. Check the current monitoring configuration
3. Configure any missing or incorrect monitoring components
4. Skip already correctly configured components

## Manual Configuration

### Using the Standalone Utility

For existing clusters not deployed through our scripts, use the standalone configuration utility:

```powershell
# Configure monitoring for any existing AKS cluster
.\scripts\utilities\Configure-ExistingAKSMonitoring.ps1 `
    -AKSClusterName "my-existing-cluster" `
    -ResourceGroupName "my-rg" `
    -LogAnalyticsWorkspaceResourceId "/subscriptions/.../providers/Microsoft.OperationalInsights/workspaces/my-law" `
    -AzureMonitorWorkspaceResourceId "/subscriptions/.../providers/microsoft.monitor/accounts/my-amw"
```

### Parameters

- **AKSClusterName**: Name of the existing AKS cluster
- **ResourceGroupName**: Resource group containing the AKS cluster
- **LogAnalyticsWorkspaceResourceId**: Full resource ID of the Log Analytics workspace
- **AzureMonitorWorkspaceResourceId**: Full resource ID of the Azure Monitor workspace
- **-Force**: Skip confirmation prompts (useful for automation)
- **-WhatIf**: Show what would be configured without making changes

### Interactive Mode

By default, the utility runs interactively:

```powershell
# Interactive configuration
.\scripts\utilities\Configure-ExistingAKSMonitoring.ps1 -AKSClusterName "my-cluster" -ResourceGroupName "my-rg" -LogAnalyticsWorkspaceResourceId "..." -AzureMonitorWorkspaceResourceId "..."

# Example output:
# === Current Monitoring Status ===
# Container Insights:
#   Enabled: False
# Prometheus Metrics:
#   Enabled: False
# 
# === Configuring Monitoring ===
# Container Insights is not enabled.
# Configure Container Insights? (y/N): y
# Configuring Container Insights...
# Container Insights configured successfully!
```

### Automated Mode

For automation scenarios, use the `-Force` switch:

```powershell
# Automated configuration
.\scripts\utilities\Configure-ExistingAKSMonitoring.ps1 `
    -AKSClusterName "my-cluster" `
    -ResourceGroupName "my-rg" `
    -LogAnalyticsWorkspaceResourceId "..." `
    -AzureMonitorWorkspaceResourceId "..." `
    -Force
```

### Preview Mode

To see what would be configured without making changes:

```powershell
# Preview what would be configured
.\scripts\utilities\Configure-ExistingAKSMonitoring.ps1 `
    -AKSClusterName "my-cluster" `
    -ResourceGroupName "my-rg" `
    -LogAnalyticsWorkspaceResourceId "..." `
    -AzureMonitorWorkspaceResourceId "..." `
    -WhatIf
```

## Configuration Scenarios

### Scenario 1: Completely Unconfigured Cluster

**Situation**: AKS cluster with no monitoring configured

**Action**: Both Container Insights and Prometheus metrics will be configured

**Result**: Full monitoring setup with both log collection and metrics collection

### Scenario 2: Partially Configured Cluster

**Situation**: AKS cluster with Container Insights but no Prometheus metrics

**Action**: Only Prometheus metrics will be configured

**Result**: Complete monitoring setup without disrupting existing Container Insights

### Scenario 3: Incorrectly Configured Cluster

**Situation**: AKS cluster with Container Insights pointing to wrong Log Analytics workspace

**Action**: Container Insights will be reconfigured with correct workspace

**Result**: Monitoring data flows to the intended workspace

### Scenario 4: Fully Configured Cluster

**Situation**: AKS cluster with both monitoring components correctly configured

**Action**: No changes made

**Result**: Existing configuration preserved

## Verification

After configuration, the scripts automatically verify the setup:

```
=== Verifying Monitoring Configuration ===
Container Insights Status:
  Enabled: True
  Workspace: /subscriptions/.../providers/Microsoft.OperationalInsights/workspaces/law-myapp-eastus
Prometheus Metrics Status:
  Enabled: True

Monitoring configuration completed successfully!
  Container Insights: Logs and performance metrics
  Prometheus Metrics: Custom metrics collection
  Managed Identity: MSI authentication enabled
```

## Troubleshooting

### Common Issues

1. **Permission Errors**
   - Ensure you have `Azure Kubernetes Service Cluster Admin Role` on the AKS cluster
   - Ensure you have `Contributor` role on the Log Analytics and Azure Monitor workspaces

2. **Workspace Not Found**
   - Verify the workspace resource IDs are correct and the workspaces exist
   - Check that you have access to the workspaces

3. **Configuration Fails**
   - Check that the AKS cluster is in a `Succeeded` state
   - Ensure Azure CLI is logged in with sufficient permissions
   - Review the error messages for specific Azure CLI command failures

### Manual Verification

You can manually verify the configuration using Azure CLI:

```bash
# Check Container Insights addon
az aks show --resource-group "my-rg" --name "my-cluster" --query "addonProfiles.omsagent"

# Check Prometheus metrics
az aks show --resource-group "my-rg" --name "my-cluster" --query "azureMonitorProfile.metrics"
```

### Reverting Configuration

To disable monitoring (if needed):

```bash
# Disable Container Insights
az aks disable-addons --resource-group "my-rg" --name "my-cluster" --addons monitoring

# Disable Prometheus metrics
az aks update --resource-group "my-rg" --name "my-cluster" --disable-azure-monitor-metrics
```

## Integration with Deployment Pipeline

The enhanced monitoring configuration integrates seamlessly with the deployment pipeline:

1. **Deploy-Complete-Modular.ps1** → Orchestrates full deployment
2. **Deploy-LogAnalytics.ps1** → Creates Log Analytics workspace
3. **Deploy-AzureMonitorWorkspace.ps1** → Creates Azure Monitor workspace
4. **Deploy-AKS.ps1** → Deploys AKS and configures monitoring
5. **Deploy-Grafana.ps1** → Deploys Grafana with workspace integration
6. **Deploy-OTELDemo.ps1** → Deploys demo application with telemetry

Each step validates prerequisites and handles both new deployments and updates to existing resources.
