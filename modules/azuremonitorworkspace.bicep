@description('Base name for resource naming convention')
param basename string

@description('The Azure region where resources will be deployed')
param region string = resourceGroup().location

@description('Tags to apply to all resources')
param tags object = {}

// Variables
var azureMonitorWorkspaceName = '${basename}-CI-AMW'

// Azure Monitor Workspace for Prometheus
resource azureMonitorWorkspace 'Microsoft.Monitor/accounts@2023-04-03' = {
  name: azureMonitorWorkspaceName
  location: region
  tags: tags
  properties: {
    publicNetworkAccess: 'Enabled'
  }
}

// Outputs
output workspaceId string = azureMonitorWorkspace.id
output workspaceName string = azureMonitorWorkspace.name
output accountId string = azureMonitorWorkspace.properties.accountId
output defaultIngestionSettings object = azureMonitorWorkspace.properties.defaultIngestionSettings
output publicNetworkAccess string = azureMonitorWorkspace.properties.publicNetworkAccess
output metrics object = azureMonitorWorkspace.properties.metrics
