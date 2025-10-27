@description('Base name for resource naming convention')
param basename string

@description('The Azure region where resources will be deployed')
param region string = resourceGroup().location

@description('Tags to apply to all resources')
param tags object = {}

@description('Azure Monitor workspace resource IDs for integration (CI and AI workspaces)')
param azureMonitorWorkspaceResourceIds array

@description('AKS system assigned principal ID for role assignments (optional)')
param aksSystemAssignedPrincipalId string = ''

// Variables derived from parameters
// Grafana workspace names must be between 2 to 23 characters long
var maxGrafanaNameLength = 23
var grafanaSuffix = '-grafana'
var maxBasenameLength = maxGrafanaNameLength - length(grafanaSuffix)
var truncatedBasename = length(basename) > maxBasenameLength ? substring(basename, 0, maxBasenameLength) : basename
var grafanaName = '${truncatedBasename}${grafanaSuffix}'

// Azure Managed Grafana
resource managedGrafana 'Microsoft.Dashboard/grafana@2023-09-01' = {
  name: grafanaName
  location: region
  tags: tags
  sku: {
    name: 'Standard'
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    zoneRedundancy: 'Disabled'
    apiKey: 'Enabled'
    deterministicOutboundIP: 'Disabled'
    publicNetworkAccess: 'Enabled'
    grafanaIntegrations: {
      azureMonitorWorkspaceIntegrations: [for workspaceId in azureMonitorWorkspaceResourceIds: {
        azureMonitorWorkspaceResourceId: workspaceId
      }]
    }
  }
}

// Role assignment to allow Grafana to read monitoring data (only in local resource group for now)
resource grafanaMonitoringReaderRole 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (length(azureMonitorWorkspaceResourceIds) > 0) {
  name: guid(managedGrafana.id, resourceGroup().id, 'Monitoring Reader')
  scope: resourceGroup()
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '43d0d8ad-25c7-4714-9337-8ba259a9fe05') // Monitoring Reader
    principalId: managedGrafana.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

// Note: Cross-resource group role assignments will be handled separately via script or manual configuration

// Outputs
output grafanaName string = managedGrafana.name
output grafanaResourceId string = managedGrafana.id
output grafanaEndpoint string = managedGrafana.properties.endpoint
output grafanaPrincipalId string = managedGrafana.identity.principalId
output grafanaVersion string = managedGrafana.properties.grafanaVersion
