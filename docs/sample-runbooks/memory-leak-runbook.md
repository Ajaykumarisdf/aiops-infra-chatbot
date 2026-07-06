# Memory Leak Investigation Runbook

## Alert: Container Memory Usage Continuously Growing

### Severity: High

### Description
This runbook covers diagnosis and remediation when container memory usage is growing unbounded, indicating a potential memory leak.

### Diagnosis Steps

1. **Identify pods with high memory usage**
   ```promql
   topk(10, container_memory_working_set_bytes{container!=""}) / 1024 / 1024
   ```

2. **Check memory growth trend (last 1 hour)**
   ```promql
   deriv(container_memory_working_set_bytes{pod="<pod-name>"}[1h])
   ```

3. **Check OOMKilled events**
   ```bash
   kubectl get events --all-namespaces --field-selector reason=OOMKilling --sort-by='.lastTimestamp'
   ```

4. **Review container memory limits**
   ```bash
   kubectl describe pod <pod-name> -n <namespace> | grep -A 10 "Resources"
   ```

5. **Check for restart loops due to OOM**
   ```promql
   sum(kube_pod_container_status_restarts_total) by (pod, namespace)
   ```

### Remediation

1. **Immediate**: Restart the affected pod
   ```bash
   kubectl delete pod <pod-name> -n <namespace>
   ```

2. **Short-term**: Increase memory limits to buy time
   ```yaml
   resources:
     requests:
       memory: "256Mi"
     limits:
       memory: "512Mi"
   ```

3. **Long-term**: 
   - Enable heap profiling in the application
   - Use tools like `pprof` (Go), `jmap` (Java), or memory profilers
   - Fix the root cause of the memory leak

### Escalation
- If memory usage exceeds 90% of the node, cordone the node and drain pods
- Engage the development team to investigate the leak with heap dumps
