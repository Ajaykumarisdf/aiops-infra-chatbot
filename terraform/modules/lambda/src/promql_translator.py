"""
PromQL Translator — Uses Bedrock to convert natural language to PromQL queries.
Replaces the naive if/else approach with intelligent LLM-powered translation.
"""

import json
import logging

logger = logging.getLogger()


def translate_to_promql(question: str, bedrock_client, model_id: str) -> str:
    """
    Use Bedrock to translate a natural-language question into a PromQL query.
    Returns empty string if no valid PromQL can be generated.
    """

    prompt = """You are a PromQL expert. Convert the following natural-language question 
into a valid PromQL query. 

Available metrics (common Prometheus metrics):
- container_cpu_usage_seconds_total (labels: pod, namespace, container)
- container_memory_working_set_bytes (labels: pod, namespace, container)
- container_memory_usage_bytes (labels: pod, namespace, container)
- kube_pod_container_status_restarts_total (labels: pod, namespace, container)
- kube_pod_status_phase (labels: pod, namespace, phase)
- node_cpu_seconds_total (labels: cpu, mode, instance)
- node_memory_MemTotal_bytes (labels: instance)
- node_memory_MemAvailable_bytes (labels: instance)
- node_disk_io_time_seconds_total (labels: device, instance)
- node_filesystem_avail_bytes (labels: mountpoint, device, instance)
- up (labels: job, instance)
- http_requests_total (labels: method, status, handler)
- http_request_duration_seconds (labels: method, status, handler)

Rules:
1. Return ONLY the PromQL query — no explanation, no backticks, no markdown
2. If the question cannot be translated to PromQL, return exactly: NONE
3. Use appropriate aggregation functions (sum, avg, max, rate, etc.)
4. For rate calculations, use a 5m window by default
5. Always use the most relevant metric from the list above

Question: """ + question

    body = json.dumps({
        "anthropic_version": "bedrock-2023-05-31",
        "max_tokens": 256,
        "messages": [
            {"role": "user", "content": prompt}
        ],
        "temperature": 0.0,
        "top_p": 1.0
    })

    try:
        response = bedrock_client.invoke_model(
            modelId=model_id,
            body=body,
            contentType="application/json",
            accept="application/json"
        )
        result = json.loads(response["body"].read())
        answer = result.get("content", [{}])[0].get("text", "NONE").strip()

        # Clean up the response
        answer = answer.strip("`").strip()
        if answer.startswith("promql"):
            answer = answer[6:].strip()

        if answer.upper() == "NONE" or not answer:
            return ""

        logger.info(f"Translated '{question}' → '{answer}'")
        return answer

    except Exception as e:
        logger.error(f"PromQL translation failed: {e}")
        # Fallback to basic keyword matching
        return _fallback_translate(question)


def _fallback_translate(question: str) -> str:
    """Fallback keyword-based PromQL translation when Bedrock is unavailable."""
    q = question.lower()

    if "cpu" in q and ("most" in q or "highest" in q or "top" in q):
        return "topk(5, sum(rate(container_cpu_usage_seconds_total[5m])) by (pod))"
    if "memory" in q and ("most" in q or "highest" in q or "top" in q):
        return "topk(5, sum(container_memory_working_set_bytes) by (pod))"
    if "restart" in q:
        return "topk(10, sum(kube_pod_container_status_restarts_total) by (pod))"
    if "down" in q or "not running" in q:
        return 'kube_pod_status_phase{phase!="Running"}'
    if "disk" in q and ("full" in q or "space" in q or "usage" in q):
        return "1 - (node_filesystem_avail_bytes / node_filesystem_size_bytes)"
    if "node" in q and "cpu" in q:
        return '100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)'
    if "error" in q or "5xx" in q:
        return 'sum(rate(http_requests_total{status=~"5.."}[5m])) by (handler)'
    if "request" in q and ("rate" in q or "count" in q):
        return "sum(rate(http_requests_total[5m])) by (handler)"
    if "latency" in q or "duration" in q:
        return "histogram_quantile(0.95, sum(rate(http_request_duration_seconds_bucket[5m])) by (le, handler))"

    return ""
