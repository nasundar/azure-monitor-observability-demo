@description('Base name for resource naming convention')
param name string

targetScope = 'subscription'

resource serviceGroup 'Microsoft.Management/serviceGroups@2024-02-01-preview' = {
  scope: tenant()
  name: name
  properties: {
    displayName: name
    parent: {
      resourceId: '/providers/Microsoft.Management/serviceGroups/${tenant().tenantId}'
    }
  }
}

output serviceGroupId string = serviceGroup.id
output serviceGroupName string = serviceGroup.name
