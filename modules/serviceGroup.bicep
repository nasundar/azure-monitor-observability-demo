@description('Base name for resource naming convention')
param basename string

targetScope = 'subscription'

// Variables
var servcieGroupName = '${basename}-SG'
resource serviceGroup 'Microsoft.Management/serviceGroups@2024-02-01-preview' = {
  scope: tenant()
  kind: 'string'
  name: servcieGroupName
  properties: {
    displayName: servcieGroupName
  }
}

output serviceGroupId string = serviceGroup.id
