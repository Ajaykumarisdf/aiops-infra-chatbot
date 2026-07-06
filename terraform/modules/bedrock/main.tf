################################################################################
# Bedrock Module – Knowledge Base + S3 Data Source + OpenSearch Serverless
################################################################################

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

# ─── S3 Bucket for Knowledge Base documents ──────────────────────────────────

resource "aws_s3_bucket" "kb_docs" {
  bucket        = "${var.project_name}-kb-docs-${data.aws_caller_identity.current.account_id}"
  force_destroy = true

  tags = {
    Name = "${var.project_name}-kb-docs"
  }
}

resource "aws_s3_bucket_versioning" "kb_docs" {
  bucket = aws_s3_bucket.kb_docs.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "kb_docs" {
  bucket = aws_s3_bucket.kb_docs.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# ─── Upload sample runbooks to S3 ────────────────────────────────────────────

resource "aws_s3_object" "runbooks" {
  for_each = fileset("${path.module}/../../docs/sample-runbooks", "*.md")

  bucket = aws_s3_bucket.kb_docs.id
  key    = "runbooks/${each.value}"
  source = "${path.module}/../../docs/sample-runbooks/${each.value}"
  etag   = filemd5("${path.module}/../../docs/sample-runbooks/${each.value}")

  content_type = "text/markdown"
}

# ─── OpenSearch Serverless Collection (vector store) ─────────────────────────

resource "aws_opensearchserverless_security_policy" "encryption" {
  name = "${var.project_name}-enc"
  type = "encryption"
  policy = jsonencode({
    Rules = [
      {
        ResourceType = "collection"
        Resource     = ["collection/${var.project_name}-kb"]
      }
    ]
    AWSOwnedKey = true
  })
}

resource "aws_opensearchserverless_security_policy" "network" {
  name = "${var.project_name}-net"
  type = "network"
  policy = jsonencode([
    {
      Rules = [
        {
          ResourceType = "collection"
          Resource     = ["collection/${var.project_name}-kb"]
        },
        {
          ResourceType = "dashboard"
          Resource     = ["collection/${var.project_name}-kb"]
        }
      ]
      AllowFromPublic = true
    }
  ])
}

resource "aws_opensearchserverless_access_policy" "data" {
  name = "${var.project_name}-data"
  type = "data"
  policy = jsonencode([
    {
      Rules = [
        {
          ResourceType = "index"
          Resource     = ["index/${var.project_name}-kb/*"]
          Permission = [
            "aoss:CreateIndex",
            "aoss:UpdateIndex",
            "aoss:DescribeIndex",
            "aoss:ReadDocument",
            "aoss:WriteDocument"
          ]
        },
        {
          ResourceType = "collection"
          Resource     = ["collection/${var.project_name}-kb"]
          Permission = [
            "aoss:CreateCollectionItems",
            "aoss:DescribeCollectionItems",
            "aoss:UpdateCollectionItems"
          ]
        }
      ]
      Principal = [
        aws_iam_role.bedrock_kb.arn,
        data.aws_caller_identity.current.arn
      ]
    }
  ])
}

resource "aws_opensearchserverless_collection" "kb" {
  name = "${var.project_name}-kb"
  type = "VECTORSEARCH"

  depends_on = [
    aws_opensearchserverless_security_policy.encryption,
    aws_opensearchserverless_security_policy.network,
    aws_opensearchserverless_access_policy.data,
  ]

  tags = {
    Name = "${var.project_name}-kb-vector-store"
  }
}

# ─── Create OpenSearch Vector Index ──────────────────────────────────────────
# The collection is just a container; we must create the actual vector index
# via the OpenSearch API before Bedrock can reference it.

resource "null_resource" "opensearch_index" {
  depends_on = [
    aws_opensearchserverless_collection.kb,
    aws_opensearchserverless_access_policy.data,
  ]

  triggers = {
    collection_endpoint = aws_opensearchserverless_collection.kb.collection_endpoint
  }

  provisioner "local-exec" {
    command = <<-EOT
      # Wait for collection to be fully available
      sleep 10

      AWSCURL="$HOME/.local/bin/awscurl"
      if ! command -v "$AWSCURL" >/dev/null 2>&1; then
        pip3 install --user awscurl >/dev/null 2>&1
      fi

      # Create the vector index; ignore error if it already exists
      RESPONSE=$("$AWSCURL" --service aoss --region ${data.aws_region.current.name} \
        -X PUT "${aws_opensearchserverless_collection.kb.collection_endpoint}/bedrock-kb-index" \
        -H "Content-Type: application/json" \
        -d '{
          "settings": {
            "index": {
              "knn": true,
              "knn.algo_param.ef_search": 512
            }
          },
          "mappings": {
            "properties": {
              "embedding": {
                "type": "knn_vector",
                "dimension": 1024,
                "method": {
                  "engine": "faiss",
                  "name": "hnsw",
                  "parameters": {
                    "m": 16,
                    "ef_construction": 512
                  },
                  "space_type": "l2"
                }
              },
              "text": {
                "type": "text"
              },
              "metadata": {
                "type": "text"
              }
            }
          }
        }' 2>&1) || true

      echo "$RESPONSE"
      # Succeed if index was created or already exists
      echo "$RESPONSE" | grep -qE '"acknowledged"|"already_exists"|"resource_already_exists"' && exit 0
      # Also succeed on 400 "already exists" style errors
      echo "$RESPONSE" | grep -qi "already" && exit 0
      # If we got here, check if the index exists via GET
      "$AWSCURL" --service aoss --region ${data.aws_region.current.name} \
        "${aws_opensearchserverless_collection.kb.collection_endpoint}/bedrock-kb-index" 2>&1 | grep -q "bedrock-kb-index" && exit 0
      echo "ERROR: Failed to create or verify index" && exit 1
    EOT
  }
}

# ─── Bedrock Knowledge Base IAM Role ─────────────────────────────────────────

resource "aws_iam_role" "bedrock_kb" {
  name = "${var.project_name}-bedrock-kb-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "bedrock.amazonaws.com"
        }
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      }
    ]
  })

  tags = {
    Name = "${var.project_name}-bedrock-kb-role"
  }
}

resource "aws_iam_role_policy" "bedrock_kb" {
  name = "${var.project_name}-bedrock-kb-policy"
  role = aws_iam_role.bedrock_kb.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3Access"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.kb_docs.arn,
          "${aws_s3_bucket.kb_docs.arn}/*"
        ]
      },
      {
        Sid    = "OpenSearchAccess"
        Effect = "Allow"
        Action = [
          "aoss:APIAccessAll"
        ]
        Resource = aws_opensearchserverless_collection.kb.arn
      },
      {
        Sid    = "BedrockEmbeddings"
        Effect = "Allow"
        Action = [
          "bedrock:InvokeModel"
        ]
        Resource = "arn:aws:bedrock:${data.aws_region.current.name}::foundation-model/amazon.titan-embed-text-v2:0"
      }
    ]
  })
}

# ─── Bedrock Knowledge Base ──────────────────────────────────────────────────

resource "aws_bedrockagent_knowledge_base" "main" {
  name     = "${var.project_name}-knowledge-base"
  role_arn = aws_iam_role.bedrock_kb.arn

  knowledge_base_configuration {
    type = "VECTOR"
    vector_knowledge_base_configuration {
      embedding_model_arn = "arn:aws:bedrock:${data.aws_region.current.name}::foundation-model/amazon.titan-embed-text-v2:0"
    }
  }

  storage_configuration {
    type = "OPENSEARCH_SERVERLESS"
    opensearch_serverless_configuration {
      collection_arn    = aws_opensearchserverless_collection.kb.arn
      vector_index_name = "bedrock-kb-index"
      field_mapping {
        vector_field   = "embedding"
        text_field     = "text"
        metadata_field = "metadata"
      }
    }
  }

  depends_on = [
    aws_iam_role_policy.bedrock_kb,
    aws_opensearchserverless_collection.kb,
    null_resource.opensearch_index
  ]

  tags = {
    Name = "${var.project_name}-knowledge-base"
  }
}

# ─── Knowledge Base Data Source (S3) ─────────────────────────────────────────

resource "aws_bedrockagent_data_source" "s3" {
  name              = "${var.project_name}-s3-source"
  knowledge_base_id = aws_bedrockagent_knowledge_base.main.id

  data_source_configuration {
    type = "S3"
    s3_configuration {
      bucket_arn = aws_s3_bucket.kb_docs.arn
    }
  }
}
