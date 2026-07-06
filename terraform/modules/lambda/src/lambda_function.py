"""
AIOps Infrastructure Chatbot — Lambda Handler
Endpoints:
  POST /chat    → Ask a question about infrastructure metrics
  GET  /history → Retrieve conversation history
  GET  /health  → Health check
"""

import json
import os
import logging

from promql_translator import translate_to_promql
from db_handler import DBHandler

import boto3
import urllib.request
import urllib.parse

# ─── Configuration ───────────────────────────────────────────────────────────

logger = logging.getLogger()
logger.setLevel(logging.INFO)

BEDROCK_MODEL_ID = os.getenv("BEDROCK_MODEL_ID", "anthropic.claude-3-haiku-20240307-v1:0")
PROMETHEUS_URL = os.getenv("PROMETHEUS_URL", "")
KB_ID = os.getenv("KB_ID", "")
AWS_REGION = os.getenv("AWS_REGION_NAME", "us-east-1")

bedrock_runtime = boto3.client("bedrock-runtime", region_name=AWS_REGION)
bedrock_agent = boto3.client("bedrock-agent-runtime", region_name=AWS_REGION)

db = DBHandler()

# ─── Prometheus Query ────────────────────────────────────────────────────────

def query_prometheus(promql: str) -> dict:
    """Execute a PromQL query against Prometheus."""
    if not PROMETHEUS_URL:
        return {"error": "PROMETHEUS_URL not configured"}
    try:
        url = f"{PROMETHEUS_URL}/api/v1/query?query={urllib.parse.quote(promql)}"
        req = urllib.request.Request(url)
        with urllib.request.urlopen(req, timeout=10) as resp:
            return json.load(resp)
    except Exception as e:
        logger.error(f"Prometheus query failed: {e}")
        return {"error": str(e)}


# ─── Bedrock Knowledge Base RAG ──────────────────────────────────────────────

def query_knowledge_base(question: str) -> str:
    """Retrieve relevant context from the Bedrock Knowledge Base."""
    if not KB_ID:
        return ""
    try:
        response = bedrock_agent.retrieve(
            knowledgeBaseId=KB_ID,
            retrievalQuery={"text": question},
            retrievalConfiguration={
                "vectorSearchConfiguration": {
                    "numberOfResults": 3
                }
            }
        )
        results = response.get("retrievalResults", [])
        context_parts = []
        for r in results:
            text = r.get("content", {}).get("text", "")
            if text:
                context_parts.append(text)
        return "\n\n---\n\n".join(context_parts)
    except Exception as e:
        logger.error(f"Knowledge Base query failed: {e}")
        return ""


# ─── Bedrock LLM Call ────────────────────────────────────────────────────────

def call_bedrock(question: str, metrics_result: dict, kb_context: str = "") -> str:
    """Send question + metrics + KB context to Bedrock and get an answer."""

    system_prompt = """You are an expert SRE / AIOps assistant. You help engineers 
understand infrastructure metrics, diagnose issues, and follow operational runbooks.

When answering:
1. Be concise but thorough
2. If metrics data is provided, analyze it and highlight anomalies
3. If runbook context is provided, reference specific steps
4. Suggest actionable next steps
5. Format your response with markdown for readability"""

    user_content = f"**Question:** {question}\n\n"

    if metrics_result and "error" not in metrics_result:
        user_content += f"**Prometheus Metrics (JSON):**\n```json\n{json.dumps(metrics_result, indent=2)}\n```\n\n"
    elif metrics_result and "error" in metrics_result:
        user_content += f"**Note:** Could not fetch Prometheus metrics: {metrics_result['error']}\n\n"

    if kb_context:
        user_content += f"**Relevant Runbook/Documentation Context:**\n{kb_context}\n\n"

    user_content += "Please provide a helpful, actionable answer."

    body = json.dumps({
        "anthropic_version": "bedrock-2023-05-31",
        "max_tokens": 1024,
        "system": system_prompt,
        "messages": [
            {"role": "user", "content": user_content}
        ],
        "temperature": 0.3,
        "top_p": 0.9
    })

    try:
        response = bedrock_runtime.invoke_model(
            modelId=BEDROCK_MODEL_ID,
            body=body,
            contentType="application/json",
            accept="application/json"
        )
        result = json.loads(response["body"].read())
        # Claude 3 response format
        return result.get("content", [{}])[0].get("text", "No answer generated.")
    except Exception as e:
        logger.error(f"Bedrock call failed: {e}")
        return f"Error generating answer: {str(e)}"


# ─── Route Handlers ──────────────────────────────────────────────────────────

def handle_chat(event: dict) -> dict:
    """Handle POST /chat — main chatbot endpoint."""
    body = event.get("body", "{}")
    if isinstance(body, str):
        payload = json.loads(body)
    else:
        payload = body or {}

    question = payload.get("question", "").strip()
    user_id = payload.get("user_id", "anonymous")

    if not question:
        return {
            "statusCode": 400,
            "body": json.dumps({"error": "question is required"})
        }

    logger.info(f"Chat request from {user_id}: {question}")

    # Step 1: Translate question to PromQL using Bedrock
    promql = translate_to_promql(question, bedrock_runtime, BEDROCK_MODEL_ID)
    logger.info(f"Generated PromQL: {promql}")

    # Step 2: Query Prometheus
    prom_result = {}
    if promql:
        prom_result = query_prometheus(promql)
    else:
        prom_result = {"info": "No PromQL query could be derived — answering from knowledge base only"}

    # Step 3: Get context from Knowledge Base
    kb_context = query_knowledge_base(question)

    # Step 4: Generate answer with Bedrock
    answer = call_bedrock(question, prom_result, kb_context)

    # Step 5: Store conversation in RDS
    try:
        db.save_conversation(
            user_id=user_id,
            question=question,
            promql_query=promql,
            prometheus_result=prom_result,
            bedrock_answer=answer,
            kb_context=kb_context[:500] if kb_context else ""
        )
    except Exception as e:
        logger.warning(f"Failed to save conversation: {e}")

    return {
        "statusCode": 200,
        "body": json.dumps({
            "answer": answer,
            "promql": promql,
            "metrics_available": bool(promql and "error" not in prom_result),
            "kb_context_used": bool(kb_context)
        })
    }


def handle_history(event: dict) -> dict:
    """Handle GET /history — retrieve conversation history."""
    params = event.get("queryStringParameters") or {}
    user_id = params.get("user_id", "anonymous")
    limit = int(params.get("limit", "20"))

    try:
        history = db.get_history(user_id=user_id, limit=limit)
        return {
            "statusCode": 200,
            "body": json.dumps({"history": history})
        }
    except Exception as e:
        logger.error(f"History retrieval failed: {e}")
        return {
            "statusCode": 500,
            "body": json.dumps({"error": str(e)})
        }


def handle_health(event: dict) -> dict:
    """Handle GET /health — health check."""
    checks = {
        "status": "healthy",
        "prometheus_configured": bool(PROMETHEUS_URL),
        "knowledge_base_configured": bool(KB_ID),
        "bedrock_model": BEDROCK_MODEL_ID,
    }

    # Check DB connectivity
    try:
        db.health_check()
        checks["database"] = "connected"
    except Exception as e:
        checks["database"] = f"error: {str(e)}"
        checks["status"] = "degraded"

    status_code = 200 if checks["status"] == "healthy" else 503
    return {
        "statusCode": status_code,
        "body": json.dumps(checks)
    }


# ─── Lambda Entry Point ─────────────────────────────────────────────────────

def lambda_handler(event, context):
    """Main Lambda handler — routes requests based on HTTP method + path."""
    logger.info(f"Event: {json.dumps(event)}")

    # API Gateway v2 format
    route_key = event.get("routeKey", "")
    http_method = event.get("requestContext", {}).get("http", {}).get("method", "")
    path = event.get("rawPath", "")

    # Add CORS headers to all responses
    headers = {
        "Content-Type": "application/json",
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
        "Access-Control-Allow-Headers": "Content-Type"
    }

    try:
        if route_key == "POST /chat" or (http_method == "POST" and "/chat" in path):
            response = handle_chat(event)
        elif route_key == "GET /history" or (http_method == "GET" and "/history" in path):
            response = handle_history(event)
        elif route_key == "GET /health" or (http_method == "GET" and "/health" in path):
            response = handle_health(event)
        else:
            response = {
                "statusCode": 404,
                "body": json.dumps({
                    "error": "Not found",
                    "available_routes": [
                        "POST /chat",
                        "GET /history",
                        "GET /health"
                    ]
                })
            }

        response["headers"] = headers
        return response

    except Exception as e:
        logger.error(f"Unhandled error: {e}", exc_info=True)
        return {
            "statusCode": 500,
            "headers": headers,
            "body": json.dumps({"error": str(e)})
        }
