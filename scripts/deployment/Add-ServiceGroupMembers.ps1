# Add service group members deployment script

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-ServiceGroupMembersDeployment function

# Import common functions
. "$PSScriptRoot\..\core\Common-Functions.ps1"

# Function to deploy Service Group Role Assignment
function Invoke-ServiceGroupMembersDeployment {
    param(
        [string]$BaseName,
        [string]$ResourceGroupName
    )

    $sgName = "$BaseName-SG"

    $memberResourcesData = @(
        @{Suffix = '-AG'; ResourceType = 'microsoft.insights/actionGroups' }
        @{Suffix = '-MSI'; ResourceType = 'Microsoft.ManagedIdentity/userAssignedIdentities' }
        @{Suffix = '-HM'; ResourceType = 'Microsoft.CloudHealth/healthmodels' }
    )

    $requestPayload = "{ 'properties': { 'targetId': 'providers/microsoft.management/servicegroups/$sgName' } }"

    # Manual validation checkpoint
    Wait-ForManualValidation "Starting Service Group Member Add Deployment" "About to add members from resource group to the Service Group."

    foreach ($member in $memberResourcesData) {    
        # Get resource 
        # Temporarily disable strict error handling for resource existence check
        $previousErrorAction = $ErrorActionPreference
        $ErrorActionPreference = "SilentlyContinue"
        $resourceName = "$BaseName$($member.Suffix)"
        try {
            Write-Host "Checking existence of resource '$resourceName' of type '$($member.ResourceType)'" -ForegroundColor Gray
            $checkResult = az resource show --name $resourceName --resource-group $ResourceGroupName --resource-type $($member.ResourceType) --output json | ConvertFrom-Json
            if ($checkResult -and $checkResult -ne "null") {
                Write-Host "Resource '$resourceName' of type '$($member.ResourceType)' found" -ForegroundColor Green

                Write-Host "`n=== Adding Member '$resourceName' to Service Group '$sgName' ===" -ForegroundColor Gray
                $resourceId = $checkResult.id
                $apiUrl = "https://management.azure.com/$resourceId/providers/Microsoft.Relationships/serviceGroupMember/$resourceName-sgm-$sgName`?api-version=2023-09-01-preview"
                $response = az rest --method PUT --url $apiUrl --body $requestPayload --output json | ConvertFrom-Json
                Write-Host "`nSuccessfully added member '$resourceName' to Service Group '$sgName'" -ForegroundColor Green
            }
            else {
                Write-Host "Resource '$resourceName' of type '$($member.ResourceType)' not found" -ForegroundColor Red
                return $false
            }
        }
        catch {
            Write-Host "Resource '$resourceName' of type '$($member.ResourceType)' not found" -ForegroundColor Red
            return $false
        }
        finally {
            # Restore error handling
            $ErrorActionPreference = $previousErrorAction
        }
    }
}