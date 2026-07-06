# Pod Restart Loop Runbook

## Alert: Pod Restart Count Increasing

### Severity: Medium

### Description
This runbook covers diagnosis and remediation when Kubernetes pods are restarting frequently, often due to CrashLoopBackOff.

### Diagnosis Steps

1. **Identify pods with high restart counts**
   ```promql
   topk(10, sum(kube_pod_container_status_restarts_total) by (pod, namespace))
   ```

2. **Check pod status and events**
   ```bash
   kubectl get pods --all-namespaces | grep -E 'CrashLoopBackOff|Error|OOMKilled'
   kubectl describe pod <pod-name> -n <namespace>
   ```

3. **Check pod logs (current and previous)**
   ```bash
   kubectl logs <pod-name> -n <namespace>
   kubectl logs <pod-name> -n <namespace> --previous
   ```

4. **Check resource constraints**
   ```promql
   container_memory_working_set_bytes{pod="<pod-name>"} / container_spec_memory_limit_bytes{pod="<pod-name>"}
   ```

5. **Check liveness/readiness probe failures**
   ```bash
   kubectl describe pod <pod-name> -n <namespace> | grep -A 20 "Events"
   ```

### Common Causes

| Cause | Indicator | Fix |
|-------|-----------|-----|
| OOMKilled | Exit code 137 | Increase memory limits |
| Application crash | Exit code 1 | Check application logs |
| Misconfigured probes | Probe failures in events | Adjust probe settings |
| Missing config/secrets | Mount errors | Fix ConfigMap/Secret refs |
| Bad image | ImagePullBackOff | Fix image tag/registry |

### Remediation

1. **OOMKilled**: Increase memory limits in pod spec
2. **Application crash**: Review logs, fix application bug, rollback if needed
   ```bash
   kubectl rollout undo deployment/<deployment-name> -n <namespace>
   ```
3. **Probe failures**: Adjust initialDelaySeconds, increase timeoutSeconds
4. **Missing dependencies**: Ensure ConfigMaps, Secrets, and PVCs exist

### Escalation
- If restarts exceed 50 in an hour, page the on-call engineer
- If multiple pods across different deployments restart, investigate node health
