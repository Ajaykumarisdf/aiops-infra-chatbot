# AIOps Infrastructure Chatbot — Architecture & Testing Guide

## How It Works

```mermaid
flowchart LR
    User["👤 User"] -->|POST /chat| APIGW["API Gateway\n(HTTP API)"]
    APIGW --> Lambda["Lambda\n(Python 3.12)"]
    Lambda -->|"1. Translate question → PromQL"| Bedrock["Bedrock\n(Claude 3 Haiku)"]
    Lambda -->|"2. Query metrics"| Prometheus["Prometheus\n(ECS Fargate)"]
    Lambda -->|"3. Retrieve runbooks"| KB["Bedrock\nKnowledge Base"]
    KB --> OpenSearch["OpenSearch\nServerless"]
    KB --> S3["S3 Bucket\n(Runbook Docs)"]
    Lambda -->|"4. Generate answer"| Bedrock
    Lambda -->|"5. Save history"| RDS["RDS PostgreSQL"]
    Grafana["Grafana\n(ECS Fargate)"] --> Prometheus
```

## Request Flow (Step by Step)

When you send a question to `POST /chat`:

| Step | What Happens | Component |
|------|-------------|-----------|
| **1** | Your question is sent to **Bedrock (Claude)** to translate it into a **PromQL query** | `promql_translator.py` → Bedrock |
| **2** | The PromQL query is executed against **Prometheus** to fetch real metrics | Lambda → Prometheus |
| **3** | Your question is also sent to the **Bedrock Knowledge Base** (RAG) to retrieve relevant runbook/documentation context from S3 | Lambda → KB → OpenSearch + S3 |
| **4** | The original question + metrics data + KB context are combined and sent to **Bedrock** to generate a comprehensive answer | Lambda → Bedrock |
| **5** | The conversation (question + answer + metrics) is saved to **RDS PostgreSQL** for history | Lambda → RDS |
| **6** | The answer is returned to you | Lambda → API Gateway → User |

## Component Breakdown

### Core Services
- **API Gateway** — HTTP API with 3 routes: `POST /chat`, `GET /history`, `GET /health`
- **Lambda** — Python 3.12 function that orchestrates everything
- **Bedrock (Claude 3 Haiku)** — LLM for PromQL translation and answer generation
- **Bedrock Knowledge Base** — RAG system using OpenSearch Serverless as vector store and S3 for documents

### Data & Monitoring
- **RDS PostgreSQL** — Stores conversation history and incidents
- **Prometheus** (ECS Fargate) — Collects and serves infrastructure metrics
- **Grafana** (ECS Fargate) — Dashboard visualization for Prometheus metrics
- **CloudWatch** — Alarms for RDS CPU/storage, Lambda errors/duration

---

## Testing Guide

### 1. Health Check
```bash
curl -s https://quig68n2sk.execute-api.us-east-1.amazonaws.com/health | python3 -m json.tool
```

Expected: All components should show as connected/configured.

### 2. Ask About Infrastructure (Main Use Case)
```bash
curl -s -X POST https://quig68n2sk.execute-api.us-east-1.amazonaws.com/chat \
  -H "Content-Type: application/json" \
  -d '{"question": "What is the current CPU usage of our systems?", "user_id": "test-user"}' \
  | python3 -m json.tool
```

### 3. Ask About Runbooks (Tests Knowledge Base RAG)
```bash
curl -s -X POST https://quig68n2sk.execute-api.us-east-1.amazonaws.com/chat \
  -H "Content-Type: application/json" \
  -d '{"question": "What is the runbook for handling high memory usage?", "user_id": "test-user"}' \
  | python3 -m json.tool
```

### 4. Incident Troubleshooting
```bash
curl -s -X POST https://quig68n2sk.execute-api.us-east-1.amazonaws.com/chat \
  -H "Content-Type: application/json" \
  -d '{"question": "Our database connections are spiking. What should I check?", "user_id": "sre-oncall"}' \
  | python3 -m json.tool
```

### 5. View Conversation History
```bash
curl -s "https://quig68n2sk.execute-api.us-east-1.amazonaws.com/history?user_id=test-user&limit=5" \
  | python3 -m json.tool
```

### 6. Access Grafana Dashboard
Open in browser: `http://aiops-infra-chatbot-mon-alb-542406658.us-east-1.elb.amazonaws.com`

### 7. Access Prometheus
Open in browser: `http://aiops-infra-chatbot-mon-alb-542406658.us-east-1.elb.amazonaws.com/prometheus`

---

## Response Format

The `/chat` endpoint returns:

```json
{
  "answer": "The AI-generated answer with analysis and recommendations",
  "promql": "The PromQL query that was generated (if applicable)",
  "metrics_available": true,
  "kb_context_used": true
}
```

| Field | Meaning |
|-------|---------|
| `answer` | The AI's analysis and recommendations |
| `promql` | The Prometheus query generated from your question (empty if not metrics-related) |
| `metrics_available` | Whether live metrics were fetched from Prometheus |
| `kb_context_used` | Whether runbook/documentation context was retrieved from the Knowledge Base |
