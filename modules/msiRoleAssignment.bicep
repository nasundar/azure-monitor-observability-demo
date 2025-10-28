@description('The resource group id where the role assignment will be applied')
param resourceGroupId string

@description('The principal ID of the managed identity to assign the role to')
param msiPrincipalId string

@description('This is the built-in Service Group Reader role. See https://learn.microsoft.com/azure/role-based-access-control/built-in-roles/management-and-governance#service-group-reader')
resource monitoringReaderRoleDefinition 'Microsoft.Authorization/roleDefinitions@2022-04-01' existing = {
  scope: subscription()
  name: '43d0d8ad-25c7-4714-9337-8ba259a9fe05'
}

resource roleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroupId, msiPrincipalId, monitoringReaderRoleDefinition.id)
  properties: {
    roleDefinitionId: monitoringReaderRoleDefinition.id
    principalId: msiPrincipalId
    principalType: 'ServicePrincipal'
  }
}
