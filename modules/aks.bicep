@description('Base name for resource naming convention')
param basename string

@description('The Azure region where resources will be deployed')
param region string = resourceGroup().location

@description('Tags to apply to all resources')
param tags object = {}

@description('The version of Kubernetes (leave empty for latest supported version)')
param kubernetesVersion string = ''

@description('The number of nodes for the cluster')
param agentCount int = 3

@description('The size of the Virtual Machine')
param agentVMSize string = 'Standard_DS2_v2'

@description('Auto upgrade channel for the cluster')
@allowed(['none', 'patch', 'rapid', 'stable', 'node-image'])
param upgradeChannel string = 'stable'

@description('Auto upgrade channel for node OS')
@allowed(['None', 'Unmanaged', 'SecurityPatch', 'NodeImage'])
param nodeOSUpgradeChannel string = 'NodeImage'

@description('Log Analytics workspace resource ID for Container Insights')
param logAnalyticsWorkspaceResourceId string

@description('Azure Monitor workspace resource ID for Prometheus metrics')
param azureMonitorWorkspaceResourceId string

// Variables derived from parameters
var aksClusterName = '${basename}-aks'
var dnsPrefix = aksClusterName

// AKS Cluster - Resource Group Level Deployment with Container Insights
resource aksCluster 'Microsoft.ContainerService/managedClusters@2025-08-02-preview' = {
  name: aksClusterName
  location: region
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    dnsPrefix: dnsPrefix
    kubernetesVersion: kubernetesVersion != '' ? kubernetesVersion : null
    autoUpgradeProfile: {
      upgradeChannel: upgradeChannel
      nodeOSUpgradeChannel: nodeOSUpgradeChannel
    }
    oidcIssuerProfile: {
      enabled: true
    }
    securityProfile: {
      workloadIdentity: {
        enabled: true
      }
    }
    agentPoolProfiles: [
      {
        name: 'agentpool'
        count: agentCount
        vmSize: agentVMSize
        osType: 'Linux'
        mode: 'System'
        enableAutoScaling: true
        minCount: 1
        maxCount: 5
      }
    ]
    azureMonitorProfile: {
      appMonitoring: {
        autoInstrumentation: {
          enabled: true
        }
        openTelemetryLogs: {
          enabled: true
          port: 28330
        }
        openTelemetryMetrics: {
          enabled: true
          port: 28331
        }
      }
      containerInsights: {
        disableCustomMetrics: false
        disablePrometheusMetricsScraping: false
        enabled: false
        logAnalyticsWorkspaceResourceId: null
        syslogPort: 28330
      }
      metrics: {
        enabled: false
        kubeStateMetrics: {
          metricAnnotationsAllowList: ''
          metricLabelsAllowlist: ''
        }
      }
    }
    addonProfiles: {
      azureKeyvaultSecretsProvider: {
        enabled: false
      }
      azurepolicy: {
        enabled: false
      }
    }
    networkProfile: {
      networkPlugin: 'kubenet'
      loadBalancerSku: 'standard'
    }
  }
}

// Outputs
output controlPlaneFQDN string = aksCluster.properties.fqdn
output aksClusterName string = aksCluster.name
output resourceId string = aksCluster.id
output systemAssignedPrincipalId string = aksCluster.identity.principalId
output kubeletIdentity object = aksCluster.properties.identityProfile.kubeletidentity
output oidcIssuerUrl string = aksCluster.properties.oidcIssuerProfile.issuerURL
output azureMonitorProfileEnabled bool = true
output openTelemetryLogsPort int = 28330
output openTelemetryMetricsPort int = 28331
output azureMonitorWorkspaceResourceId string = azureMonitorWorkspaceResourceId
