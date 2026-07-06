# High CPU Usage Runbook

## Alert: Pod/Node CPU Utilization > 80%

### Severity: Medium to High

### Description
This runbook covers diagnosis and remediation of high CPU usage in Kubernetes pods and nodes.

### Diagnosis Steps

1. **Identify the affected pod/node**
   ```bash
   kubectl top pods --all-namespaces --sort-by=cpu
   kubectl top nodes
   ```

2. **Check CPU requests and limits**
   ```bash
   kubectl describe pod <pod-name> -n <namespace> | grep -A 5 "Resources"
   ```

3. **Check for CPU throttling**
   ```promql
   sum(rate(container_cpu_cfs_throttled_seconds_total[5m])) by (pod, namespace)
   ```

4. **Review recent deployments**
   ```bash
   kubectl rollout history deployment/<deployment-name> -n <namespace>
   ```

### Remediation

1. **Immediate**: Scale horizontally if possible
   ```bash
   kubectl scale deployment/<deployment-name> --replicas=<count> -n <namespace>
   ```

2. **Short-term**: Increase CPU limits
   ```yaml
   resources:
     requests:
       cpu: "500m"
     limits:
       cpu: "1000m"
   ```

3. **Long-term**: Profile the application, optimize CPU-intensive code paths

### Escalation
- If CPU remains above 90% for more than 15 minutes after remediation, escalate to the application team
- If the node CPU is above 95%, consider adding nodes to the cluster
