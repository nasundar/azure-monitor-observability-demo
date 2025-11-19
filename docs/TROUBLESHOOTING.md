# Troubleshooting Guide

Common issues and solutions for Azure Monitor Observability Demo deployment.

## 🚨 Deployment Issues

### YAML Control Characters
**Error**: `error parsing: error converting YAML to JSON: yaml: control characters are not allowed`

**Solution**: ✅ Fixed - Enhanced UTF-8 encoding automatically removes control characters

### ConfigMap Too Large
**Error**: `ConfigMap is invalid: metadata.annotations: Too long: may not be more than 262144 bytes`

**Solution**: ✅ Fixed - Large ConfigMaps automatically reduced (69% size reduction)

### Wrong Namespace
**Error**: Resources deployed to `default` instead of `otel-demo`

**Solution**: ✅ Fixed - All kubectl commands explicitly target `--namespace otel-demo`

### Managed Identity Not Found
**Error**: `Could not find agent pool managed identity client ID`

**Solution**: ✅ Fixed - Robust identity extraction from AKS agent pool

## 🔍 Validation

### Check Deployment Status
```bash
# Verify namespace
kubectl get namespace otel-demo

# Check all resources
kubectl get all -n otel-demo

# Check pods and services
kubectl get pods,svc -n otel-demo
```

### Verify Azure Resources
```bash
# AKS cluster
az aks show --resource-group myproject-rg --name myproject-aks

# Application Insights
az monitor app-insights component show --app myproject-ai -g myproject-rg

# Log Analytics
az monitor log-analytics workspace show --workspace-name myproject-law -g myproject-rg
```

### Check Application Insights Integration
```bash
# OTEL collector logs
kubectl logs -n otel-demo deployment/otel-collector

# Service connectivity
kubectl describe service frontend-proxy -n otel-demo
```

## 🛠️ Recovery Steps

### Partial Deployment Failure

1. **Check deployed resources**:
   ```bash
   kubectl get all -n otel-demo
   az resource list -g myproject-rg --output table
   ```

2. **Remove failed deployment**:
   ```bash
   kubectl delete namespace otel-demo
   ```

3. **Retry with orchestrator**:
   ```powershell
   .\Deploy-Complete-Modular.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
   ```

### LoadBalancer Pending

1. **Check service status**:
   ```bash
   kubectl get service frontend-proxy -n otel-demo
   ```

2. **Use port-forwarding**:
   ```bash
   kubectl port-forward svc/frontend-proxy 8080:8080 -n otel-demo
   # Access via http://localhost:8080/
   ```

### No Data in Application Insights

1. **Verify OTLP endpoints**:
   - Check Application Insights in Azure Portal
   - Confirm OTLP ingestion configured

2. **Check permissions**:
   ```powershell
   .\scripts\deployment\Configure-AKSPermissions.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
   ```

3. **Verify collector config**:
   ```bash
   kubectl describe configmap otel-collector -n otel-demo
   ```

## 🚀 Performance

### Resource Constraints
Edit `modules/otel-demo-deployment-template.yaml`:
```yaml
resources:
  requests:
    memory: "64Mi"
    cpu: "50m"
  limits:
    memory: "128Mi"
    cpu: "100m"
```

### Scale AKS Nodes
```bash
az aks scale --resource-group myproject-rg --name myproject-aks --node-count 3
```

## 📊 Monitoring Queries

### Application Insights
```kusto
// Check OTLP ingestion
traces
| where timestamp > ago(1h)
| summarize count() by bin(timestamp, 5m)
```

### Log Analytics
```kusto
// Container errors
ContainerLog
| where TimeGenerated > ago(1h)
| where LogEntry contains "error"
| project TimeGenerated, Computer, ContainerID, LogEntry
```

## 🔧 Environment-Specific

### Corporate Networks
- Verify Azure CLI connectivity
- Check kubectl cluster access
- Review proxy settings

### Azure Policy
- Some container images may be blocked
- Policy warnings expected in enterprise environments
- Core functionality unaffected

### PowerShell Execution
```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

## 📞 Additional Help

1. **Review logs** in terminal output
2. **Check Azure Activity Log** for resource issues
3. **Examine Kubernetes events**: `kubectl get events -n otel-demo`
4. **Run validation**: `.\Validate-Environment.ps1`

All scripts include comprehensive error messages to guide troubleshooting.

