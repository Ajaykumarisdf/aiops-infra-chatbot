# 🤖 AIOps Infrastructure Chatbot

> AI-Powered Infrastructure Operations Chatbot using AWS Bedrock, Knowledge Base, Lambda, API Gateway, RDS PostgreSQL, ECS Fargate (Prometheus + Grafana), and CloudWatch — fully provisioned via **Terraform**.

## Architecture

```
┌──────────────┐     ┌───────────────┐     ┌──────────────────┐
│   User /     │────▶│  API Gateway  │────▶│     Lambda       │
│   Curl /     │     │  HTTP API v2  │     │  Python 3.12     │
│   ChatOps    │◀────│  POST /chat   │◀────│                  │
└──────────────┘     └───────────────┘     └────────┬─────────┘
                                                    │
                     ┌──────────────────────────────┼──────────────────────────┐
                     │                              │                          │
              ┌──────▼──────┐              ┌────────▼────────┐        ┌────────▼────────┐
              │   Bedrock   │              │   Prometheus    │        │  RDS PostgreSQL │
              │ Claude 3 +  │              │   (ECS Fargate) │        │  Conversations  │
              │ Knowledge   │              │   Port 9090     │        │  + Incidents    │
              │ Base (RAG)  │              └─────────────────┘        └─────────────────┘
              └─────────────┘                      │
                                            ┌──────▼──────┐
                                            │   Grafana   │
                                            │ (ECS Fargate)│
                                            │  Port 3000  │
                                            └─────────────┘
```

## Tech Stack

| Component | Technology |
|-----------|-----------|
| **AI/LLM** | AWS Bedrock (Claude 3 Haiku) |
| **RAG/Context** | Bedrock Knowledge Base + OpenSearch Serverless |
| **API** | API Gateway HTTP API v2 |
| **Compute** | AWS Lambda (Python 3.12) |
| **Database** | RDS PostgreSQL 15 |
| **Monitoring** | Prometheus + Grafana on ECS Fargate |
| **Observability** | CloudWatch Dashboards + Alarms + SNS |
| **IaC** | Terraform (~7 modules) |

## Prerequisites

- AWS Account with admin access
- Terraform v1.5+ installed
- AWS CLI configured (`aws configure`)
- Bedrock model access enabled (Claude 3 Haiku + Titan Embeddings)

## Quick Start

### 1. Clone & Configure

```bash
cd aiops-infra-chatbot/terraform

# Copy and edit the variables file
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values (db_username, db_password, etc.)
```

### 2. Build Lambda Layer

```bash
# Create the psycopg2 Lambda layer
mkdir -p modules/lambda/layers
cd modules/lambda/layers

# Build dependencies
pip install psycopg2-binary requests -t python/
zip -r dependencies.zip python/
rm -rf python/

cd ../../../
```

### 3. Deploy

```bash
terraform init
terraform validate
terraform plan
terraform apply
```

### 4. Test the Chatbot

```bash
# Get the API URL from outputs
API_URL=$(terraform output -raw chat_endpoint)

# Ask a question
curl -X POST "$API_URL" \
  -H "Content-Type: application/json" \
  -d '{"question": "Which pods are using the most CPU?"}'

# Health check
curl $(terraform output -raw health_endpoint)

# View conversation history
curl "$(terraform output -raw api_gateway_url)/history?user_id=anonymous"
```

### 5. Access Dashboards

```bash
# Grafana (admin / your-password)
echo "Grafana: $(terraform output -raw grafana_url)"

# Prometheus
echo "Prometheus: $(terraform output -raw prometheus_url)"

# CloudWatch Dashboard
echo "Dashboard: $(terraform output -raw cloudwatch_dashboard)"
```

### 6. Upload Custom Runbooks

```bash
# Upload your own runbooks to the Knowledge Base S3 bucket
BUCKET=$(terraform output -raw kb_s3_bucket)
aws s3 cp my-runbook.md "s3://${BUCKET}/runbooks/"

# Then sync the Knowledge Base (via Console or CLI)
```

## Project Structure

```
aiops-infra-chatbot/
├── terraform/
│   ├── main.tf                     # Root module
│   ├── variables.tf                # Root variables
│   ├── outputs.tf                  # Root outputs
│   ├── terraform.tfvars.example    # Example config
│   ├── modules/
│   │   ├── networking/             # VPC, subnets, SGs, NAT
│   │   ├── rds/                    # PostgreSQL 15
│   │   ├── lambda/                 # Lambda + IAM + app code
│   │   ├── api_gateway/            # HTTP API v2
│   │   ├── bedrock/                # Knowledge Base + OpenSearch
│   │   ├── ecs/                    # Prometheus + Grafana on Fargate
│   │   └── monitoring/             # CloudWatch dashboards + alarms
│   └── scripts/
│       ├── init-db.sql             # DB schema
│       └── upload-docs.sh          # S3 upload helper
├── docker/
│   ├── prometheus/                 # Prometheus config + Dockerfile
│   └── grafana/                    # Grafana config + dashboards
├── docs/
│   └── sample-runbooks/            # SRE runbooks for Knowledge Base
├── .gitignore
└── README.md
```

## API Endpoints

| Method | Path | Description |
|--------|------|-------------|
| `POST` | `/chat` | Ask a question about infrastructure |
| `GET` | `/history` | Get conversation history |
| `GET` | `/health` | Service health check |

### POST /chat

```json
{
  "question": "Which pods have restarted the most in the last hour?",
  "user_id": "engineer-1"
}
```

Response:
```json
{
  "answer": "Based on the Prometheus metrics, the following pods have the highest restart counts...",
  "promql": "topk(10, sum(kube_pod_container_status_restarts_total) by (pod))",
  "metrics_available": true,
  "kb_context_used": true
}
```

## Cost Estimate (us-east-1)

| Service | Monthly Cost |
|---------|-------------|
| RDS db.t3.micro | ~$15 |
| ECS Fargate (2 tasks) | ~$15-20 |
| NAT Gateway | ~$32 |
| OpenSearch Serverless | ~$20 (2 OCU minimum) |
| Bedrock (pay-per-token) | ~$1-5 |
| API Gateway | ~$1 |
| CloudWatch | ~$3 |
| **Total** | **~$87-96/month** |

> ⚠️ Run `terraform destroy` when not in use to avoid ongoing charges.

## Cleanup

```bash
terraform destroy
```

## License

MIT — feel free to fork and customize.
