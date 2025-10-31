@description('Name of the Application Insights resource')
param applicationInsightsName string

@description('The Azure region where the Application Insights will be deployed')
param location string = resourceGroup().location

@description('Application type')
param applicationType string = 'web'

@description('Request source')
param requestSource string = 'rest'

@description('Tags to apply to the Application Insights resource')
param tags object = {}

// Application Insights resource with optional workspace configuration
resource applicationInsights 'Microsoft.Insights/components@2025-01-23-preview' = {
  name: applicationInsightsName
  location: location
  tags: tags
  properties: {
    ApplicationId: applicationInsightsName
    Application_Type: applicationType
    Flow_Type: 'Redfield'
    AzureMonitorWorkspaceIngestionMode: 'Enabled'
    Request_Source: requestSource
    WorkspaceResourceId: null
    AzureMonitorWorkspaceResourceId: null
  }
}

// Outputs
output applicationInsightsId string = applicationInsights.id
output applicationInsightsName string = applicationInsights.name
output instrumentationKey string = applicationInsights.properties.InstrumentationKey
output connectionString string = applicationInsights.properties.ConnectionString
output appId string = applicationInsights.properties.AppId
output logAnalyticsWorkspaceId string = applicationInsights.properties.WorkspaceResourceId
output azureMonitorWorkspaceId string = applicationInsights.properties.AzureMonitorWorkspaceResourceId
output dataCollectionRuleResourceId string = applicationInsights.properties.DataCollectionRuleResourceId

// OTLP endpoints (direct from Application Insights properties)
output otlpMetricsEndpoint string = applicationInsights.properties.OTLPMetricsEndpoint
output otlpLogsEndpoint string = applicationInsights.properties.OTLPLogsEndpoint
output otlpTracesEndpoint string = applicationInsights.properties.OTLPTracesEndpoint

