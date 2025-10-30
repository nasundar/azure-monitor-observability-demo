@description('Base name for resource naming convention')
param basename string

@description('Tags to apply to all resources')
param tags object = {}

@description('User Assigned Managed Identity resource')
param managedIdentityResourceId string

@description('Service Group ID for the Health Model scope')
param serviceGroupName string

// Variables
var healthModelName = '${basename}-HM'

resource healthModel 'Microsoft.CloudHealth/healthmodels@2025-05-01-preview' = {
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${managedIdentityResourceId}': {}
    }
  }
  location: 'uksouth' // Health Models are only available in Canada Central or UK South
  name: healthModelName
  tags: tags
  properties: {
    discovery: {
      addRecommendedSignals: 'Enabled'
      identity: managedIdentityResourceId
      scope: '/providers/Microsoft.Management/serviceGroups/${serviceGroupName}'
    }
  }
}

// Outputs
output healthModelId string = healthModel.id
output healthModelName string = healthModel.name
