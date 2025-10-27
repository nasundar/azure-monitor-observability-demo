# Configure-AKSPermissions.ps1
# Configures AKS managed identity permissions for Azure Monitor integration

# Note: This script is designed to be dot-sourced by the orchestrator
# Parameters are passed to the Invoke-AKSPermissionsConfiguration function

# Import common functions
$commonFunctionsPath = Join-Path $PSScriptRoot "..\core\Common-Functions.ps1"
if (Test-Path $commonFunctionsPath) {
    . $commonFunctionsPath
} else {
    throw "Common-Functions.ps1 not found at: $commonFunctionsPath"
}

# Function to configure AKS permissions for Azure Monitor integration
function Invoke-AKSPermissionsConfiguration {
    param(
        [string]$BaseName,
        [string]$ResourceGroupName,
        [hashtable]$AksOutputs = @{},
        [hashtable]$AppInsightsOutputs = @{},
        [bool]$ManualValidation = $true
    )
    
    Write-Host "`n=== CONFIGURING AKS PERMISSIONS ===" -ForegroundColor Magenta
    Write-Host "====================================" -ForegroundColor Magenta
    
    # Validate required inputs
    if (-not $AksOutputs -or -not $AksOutputs.aksClusterName) {
        Write-Host "ERROR: AKS deployment outputs not found. Cannot configure permissions." -ForegroundColor Red
        throw "Missing AKS deployment outputs"
    }
    
    if (-not $AppInsightsOutputs -or -not $AppInsightsOutputs.dataCollectionRuleResourceId -or $AppInsightsOutputs.dataCollectionRuleResourceId.value -eq "") {
        Write-Host "ERROR: Data Collection Rule Resource ID not found in Application Insights outputs." -ForegroundColor Red
        Write-Host "This is required for assigning Monitoring Metrics Publisher role to AKS agent pool identity." -ForegroundColor Red
        throw "Missing Data Collection Rule Resource ID"
    }
    
    $clusterName = $AksOutputs.aksClusterName.value
    $dcrResourceId = $AppInsightsOutputs.dataCollectionRuleResourceId.value
    
    Write-Host "AKS Cluster: $clusterName" -ForegroundColor Gray
    Write-Host "Resource Group: $ResourceGroupName" -ForegroundColor Gray
    Write-Host "DCR Resource ID: $dcrResourceId" -ForegroundColor Gray
    
    if ($ManualValidation) {
        Wait-ForManualValidation "Starting AKS Permissions Configuration" "About to assign Monitoring Metrics Publisher role to AKS agent pool managed identity on the Data Collection Rule."
    }
    
    # Get AKS agent pool managed identity
    Write-Host "`n=== Getting AKS Agent Pool Managed Identity ===" -ForegroundColor Cyan
    
    try {
        Write-Host "Retrieving AKS cluster details..." -ForegroundColor Gray
        $aksDetailsJson = az aks show --resource-group $ResourceGroupName --name $clusterName --output json
        
        if (-not $aksDetailsJson) {
            throw "Could not retrieve AKS cluster details"
        }
        
        $aksDetails = $aksDetailsJson | ConvertFrom-Json
        
        # Get the agent pool managed identity
        $agentPoolProfile = $aksDetails.agentPoolProfiles[0]  # Get the first (default) agent pool
        
        if (-not $agentPoolProfile) {
            throw "No agent pool found in AKS cluster"
        }
        
        # Try to get the managed identity from the agent pool
        $agentPoolIdentity = $null
        
        # Check if there's a user-assigned managed identity
        if ($agentPoolProfile.kubeletIdentity -and $agentPoolProfile.kubeletIdentity.objectId) {
            $agentPoolIdentity = $agentPoolProfile.kubeletIdentity.objectId
            Write-Host "Found kubelet managed identity: $agentPoolIdentity" -ForegroundColor Green
        }
        # If not, try to get the system-assigned identity
        elseif ($aksDetails.identityProfile -and $aksDetails.identityProfile.kubeletidentity -and $aksDetails.identityProfile.kubeletidentity.objectId) {
            $agentPoolIdentity = $aksDetails.identityProfile.kubeletidentity.objectId
            Write-Host "Found system-assigned kubelet identity: $agentPoolIdentity" -ForegroundColor Green
        }
        else {
            Write-Host "Debug: Full AKS cluster details for identity troubleshooting:" -ForegroundColor Gray
            $aksDetails | ConvertTo-Json -Depth 5 | Write-Host -ForegroundColor Gray
            throw "Could not find agent pool managed identity in AKS cluster details"
        }
        
    } catch {
        Write-Host "ERROR: Failed to get AKS agent pool managed identity: $($_.Exception.Message)" -ForegroundColor Red
        throw "Failed to retrieve AKS agent pool managed identity"
    }
    
    # Assign Monitoring Metrics Publisher role to the managed identity on the DCR
    Write-Host "`n=== Assigning Monitoring Metrics Publisher Role ===" -ForegroundColor Cyan
    
    try {
        Write-Host "Assigning role to managed identity..." -ForegroundColor Gray
        Write-Host "  Identity Object ID: $agentPoolIdentity" -ForegroundColor Gray
        Write-Host "  DCR Resource ID: $dcrResourceId" -ForegroundColor Gray
        Write-Host "  Role: Monitoring Metrics Publisher" -ForegroundColor Gray
        
        $roleAssignmentCommand = "az role assignment create --assignee-object-id '$agentPoolIdentity' --assignee-principal-type ServicePrincipal --role 'Monitoring Metrics Publisher' --scope '$dcrResourceId'"
        
        $assignmentResult = Invoke-Command-Safe $roleAssignmentCommand "Assign Monitoring Metrics Publisher role" $true
        
        Write-Host "Successfully assigned Monitoring Metrics Publisher role to AKS agent pool managed identity" -ForegroundColor Green
        
    } catch {
        Write-Host "ERROR: Failed to assign role: $($_.Exception.Message)" -ForegroundColor Red
        
        # Check if the role assignment already exists
        Write-Host "Checking if role assignment already exists..." -ForegroundColor Yellow
        
        try {
            $existingAssignmentCommand = "az role assignment list --assignee '$agentPoolIdentity' --scope '$dcrResourceId' --role 'Monitoring Metrics Publisher' --output json"
            $existingAssignments = az role assignment list --assignee $agentPoolIdentity --scope $dcrResourceId --role "Monitoring Metrics Publisher" --output json | ConvertFrom-Json
            
            if ($existingAssignments -and $existingAssignments.Count -gt 0) {
                Write-Host "Role assignment already exists - this is OK" -ForegroundColor Yellow
                Write-Host "Existing assignment ID: $($existingAssignments[0].id)" -ForegroundColor Gray
            } else {
                throw "Role assignment failed and no existing assignment found"
            }
        } catch {
            Write-Host "ERROR: Could not verify existing role assignments: $($_.Exception.Message)" -ForegroundColor Red
            throw "Failed to assign or verify Monitoring Metrics Publisher role"
        }
    }
    
    # Verify the role assignment
    Write-Host "`n=== Verifying Role Assignment ===" -ForegroundColor Cyan
    
    try {
        Write-Host "Verifying role assignment..." -ForegroundColor Gray
        $verifyCommand = "az role assignment list --assignee '$agentPoolIdentity' --scope '$dcrResourceId' --role 'Monitoring Metrics Publisher' --output table"
        $verificationResult = Invoke-Command-Safe $verifyCommand "Verify role assignment" $false
        
        Write-Host "Role assignment verification completed" -ForegroundColor Green
        
    } catch {
        Write-Host "WARNING: Could not verify role assignment, but assignment may have succeeded" -ForegroundColor Yellow
    }
    
    if ($ManualValidation) {
        Wait-ForManualValidation "AKS Permissions Configured" "AKS agent pool managed identity has been granted Monitoring Metrics Publisher role on the DCR. This enables OpenTelemetry metrics collection."
    }
    
    # Return configuration results
    return @{
        agentPoolIdentity = @{ value = $agentPoolIdentity }
        dcrResourceId = @{ value = $dcrResourceId }
        roleAssigned = @{ value = "Monitoring Metrics Publisher" }
        configurationCompleted = @{ value = $true }
    }
}
