# Troubleshooting Guide

This guide covers common issues and their solutions for the Azure Monitor Observability Demo deployment.

## 🚨 Common Deployment Issues

### YAML Control Characters Error
```
error parsing: error converting YAML to JSON: yaml: control characters are not allowed
```

**✅ RESOLVED**: Enhanced UTF-8 encoding handling
- Automatic control character removal
- Clean UTF-8 without BOM file generation
- Proper template processing pipeline

### ConfigMap Size Limit Exceeded
```
ConfigMap "grafana-dashboards" is invalid: metadata.annotations: Too long: may not be more than 262144 bytes
```

**✅ RESOLVED**: Automatic ConfigMap size reduction
- Large ConfigMaps automatically detected and minimized
- 69% size reduction while preserving functionality
- Kubernetes annotation limits respected

### Namespace Deployment Issues
```
Resources deployed to default namespace instead of otel-demo
```

**✅ RESOLVED**: Explicit namespace targeting
- All kubectl commands use `--namespace otel-demo`
- Namespace verification before deployment
- Consistent resource organization

### Managed Identity Authentication
```
Could not find agent pool managed identity client ID
```

**✅ RESOLVED**: Robust identity extraction
- Direct AKS agent pool identity retrieval
- Consistent logic with permission configuration
- Enhanced error handling and debugging

## 🔍 Validation Commands

### Check Deployment Status
```bash
# Verify namespace
kubectl get namespace otel-demo

# Check all resources
kubectl get all -n otel-demo

# Check specific components
kubectl get pods -n otel-demo
kubectl get services -n otel-demo
kubectl get deployments -n otel-demo
```

### Application Insights Integration
```bash
# Check OTEL collector logs
kubectl logs -n otel-demo deployment/otel-collector

# Verify service connectivity
kubectl describe service frontend-proxy -n otel-demo
```

### AKS Cluster Health
```bash
# Check nodes
kubectl get nodes

# Check system pods
kubectl get pods -n kube-system

# Check monitoring components
kubectl get pods -n kube-system | grep ama-
```

## 🛠️ Manual Resolution Steps

### If Deployment Fails Partially

1. **Check what deployed successfully**:
   ```bash
   kubectl get all -n otel-demo
   ```

2. **Remove failed deployment**:
   ```bash
   kubectl delete namespace otel-demo
   ```

3. **Retry deployment**:
   ```powershell
   .\Deploy-Complete-Modular.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
   ```

### If LoadBalancer IP is Pending

1. **Check service status**:
   ```bash
   kubectl get service frontend-proxy -n otel-demo
   ```

2. **Use port-forwarding as alternative**:
   ```bash
   kubectl port-forward svc/frontend-proxy 8080:8080 -n otel-demo
   ```

3. **Access via localhost**: http://localhost:8080/

### If Application Insights Shows No Data

1. **Verify OTLP endpoints**:
   - Check Application Insights resource in Azure Portal
   - Confirm OTLP ingestion endpoints are configured

2. **Check managed identity permissions**:
   ```powershell
   .\scripts\deployment\Configure-AKSPermissions.ps1 -SubscriptionId "sub-id" -BaseName "myproject"
   ```

3. **Verify OTEL collector configuration**:
   ```bash
   kubectl describe configmap otel-collector -n otel-demo
   ```

## 🚀 Performance Optimization

### Resource Limits
If pods are pending or failing due to resource constraints:

```yaml
# Edit resource requests/limits in otel-demo-deployment-template.yaml
resources:
  requests:
    memory: "64Mi"
    cpu: "50m"
  limits:
    memory: "128Mi"
    cpu: "100m"
```

### Node Scaling
For larger deployments:

```bash
# Scale AKS cluster nodes
az aks scale --resource-group rg-azmon-demo --name aks-azmon-demo --node-count 3
```

## 📊 Monitoring Deployment Health

### Key Metrics to Watch
- Pod restart counts
- Memory and CPU usage
- Application Insights ingestion rates
- LoadBalancer provisioning time

### Useful Queries
```kusto
// Application Insights - Check OTLP data ingestion
traces
| where timestamp > ago(1h)
| summarize count() by bin(timestamp, 5m)

// Log Analytics - Container health
ContainerLog
| where TimeGenerated > ago(1h)
| where LogEntry contains "error"
| project TimeGenerated, Computer, ContainerID, LogEntry
```

## 🔧 Environment Specific Issues

### Corporate Networks
- Ensure Azure CLI can reach Azure endpoints
- Verify kubectl can connect to AKS cluster
- Check for proxy configurations

### Azure Policy Restrictions
- Some container images may be blocked by Azure Policy
- Warnings about image policies are expected in enterprise environments
- Core functionality remains unaffected

### PowerShell Execution Policy
```powershell
# If scripts fail to run
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

## 📞 Getting Help

If issues persist after following this guide:

1. **Check deployment logs** in the terminal output
2. **Review Azure Activity Log** for resource deployment issues  
3. **Examine Kubernetes events**: `kubectl get events -n otel-demo`
4. **Validate prerequisites** with `.\Validate-Environment.ps1`

The deployment scripts include comprehensive error handling and should provide specific guidance for most issues.
