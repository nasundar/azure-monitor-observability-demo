function Remove-LargeConfigMaps {
    param(
        [string]$TemplateContent
    )
    
    Write-Host "Removing large ConfigMaps to avoid Kubernetes annotation size limits..." -ForegroundColor Yellow
    
    # Find and replace the large grafana-dashboards ConfigMap
    $startPattern = "# Source: opentelemetry-demo/templates/grafana-dashboards.yaml"
    $startIndex = $TemplateContent.IndexOf($startPattern)
    
    if ($startIndex -ge 0) {
        # Find the end of this ConfigMap (next --- separator)
        $endPattern = "`n---"
        $endIndex = $TemplateContent.IndexOf($endPattern, $startIndex)
        
        if ($endIndex -ge 0) {
            # Calculate the size
            $configMapSize = $endIndex - $startIndex
            Write-Host "Found large grafana-dashboards ConfigMap: $configMapSize characters" -ForegroundColor Gray
            
            # Create minimal replacement
            $minimalConfigMap = @"
# Source: opentelemetry-demo/templates/grafana-dashboards.yaml (MINIMAL VERSION)
# Original ConfigMap removed due to Kubernetes annotation size limits (262144 bytes)
apiVersion: v1
kind: ConfigMap
metadata:
  name: grafana-dashboards
  namespace: otel-demo
  labels:
    app.kubernetes.io/instance: opentelemetry-demo
    app.kubernetes.io/version: "2.0.2"
    app.kubernetes.io/part-of: opentelemetry-demo
data:
  # Minimal dashboard to avoid ConfigMap annotation size limits
  demo-dashboard.json: |-
    {
      "dashboard": {
        "id": 1,
        "title": "OpenTelemetry Demo - Simplified",
        "tags": ["opentelemetry", "demo"],
        "timezone": "browser",
        "panels": [
          {
            "id": 1,
            "title": "Application Insights Integration",
            "type": "text",
            "gridPos": {"h": 4, "w": 24, "x": 0, "y": 0},
            "options": {
              "content": "OpenTelemetry Demo with Azure Application Insights integration.\n\nTelemetry data is sent to:\n- Traces: {{APP_INSIGHTS_TRACES_ENDPOINT}}\n- Logs: {{APP_INSIGHTS_LOGS_ENDPOINT}}\n- Metrics: {{APP_INSIGHTS_METRICS_ENDPOINT}}\n\nUsing AKS Managed Identity: {{AKS_VMSS-AGENTPOOL_MI}}"
            }
          }
        ],
        "time": {"from": "now-15m", "to": "now"},
        "refresh": "30s",
        "version": 1
      }
    }
"@
            
            # Replace the large ConfigMap with minimal version
            $before = $TemplateContent.Substring(0, $startIndex)
            $after = $TemplateContent.Substring($endIndex)
            $result = $before + $minimalConfigMap + $after
            
            Write-Host "Replaced large ConfigMap with minimal version (saved $([math]::Round($configMapSize/1024, 2)) KB)" -ForegroundColor Green
            return $result
        }
    }
    
    Write-Host "No large ConfigMap found to replace" -ForegroundColor Gray
    return $TemplateContent
}
