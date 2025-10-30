@description('Base name for resource naming convention')
param basename string

@description('The Azure region where resources will be deployed')
param region string = resourceGroup().location

@description('Tags to apply to all resources')
param tags object = {}

// Variables
var managedIdentityName = '${basename}-MSI'

resource userAssignedIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2025-01-31-preview' = {
  location: region
  name: managedIdentityName
  tags: tags
}

// Outputs
output managedIdentityId string = userAssignedIdentity.id
output managedIdentityName string = userAssignedIdentity.name
output clientId string = userAssignedIdentity.properties.clientId
output principalId string = userAssignedIdentity.properties.principalId
