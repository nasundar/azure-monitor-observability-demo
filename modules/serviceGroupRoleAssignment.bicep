targetScope = 'subscription'

param serviceGroupName string
param msiPrincipalId string

var serviceGroupReaderRoleDefinitionId = '/providers/Microsoft.Authorization/roleDefinitions/de754d53-652d-4c75-a67f-1e48d8b49c97'

/* @description('This is the built-in Service Group Reader role. See https://learn.microsoft.com/azure/role-based-access-control/built-in-roles/management-and-governance#service-group-reader')
resource serviceGroupReaderRoleDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: tenant()
  name: 'de754d53-652d-4c75-a67f-1e48d8b49c97'
} */

resource serviceGroup 'Microsoft.Management/serviceGroups@2024-02-01-preview' existing = {
  scope: tenant()
  name: serviceGroupName
}

resource roleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(serviceGroupName, msiPrincipalId, serviceGroupReaderRoleDefinitionId)
  properties: {
    roleDefinitionId: '/providers/Microsoft.Authorization/roleDefinitions/de754d53-652d-4c75-a67f-1e48d8b49c97'
    principalId: msiPrincipalId
    principalType: 'ServicePrincipal'
  }
  scope: '/providers/Microsoft.Management/serviceGroups/${serviceGroupName}'
}
