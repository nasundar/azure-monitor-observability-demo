@description('Base name for resource naming convention')
param basename string

@description('The Azure region where resources will be deployed')
param region string = resourceGroup().location

@description('Tags to apply to all resources')
param tags object = {}

// Variables
var actionGroupName = '${basename}-AG'

resource actionGroup 'Microsoft.Insights/actionGroups@2024-10-01-preview' = {
  location: region
  name: actionGroupName
  tags: tags
  properties: {
    groupShortName: actionGroupName
    enabled: true
    emailReceivers: []
    smsReceivers: []
    webhookReceivers: []
    armRoleReceivers: []
    voiceReceivers: []
    azureAppPushReceivers: []
    automationRunbookReceivers: []
    logicAppReceivers: []
  }
}

// Outputs
output actionGroupId string = actionGroup.id
output actionGroupName string = actionGroup.name
