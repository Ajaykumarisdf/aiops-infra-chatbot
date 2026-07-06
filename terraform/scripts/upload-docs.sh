#!/bin/bash
# ============================================================================
# Upload Knowledge Base documents to S3
# Usage: ./upload-docs.sh <s3-bucket-name> [docs-directory]
# ============================================================================

set -euo pipefail

BUCKET_NAME="${1:-}"
DOCS_DIR="${2:-../../docs/sample-runbooks}"

if [ -z "$BUCKET_NAME" ]; then
    echo "Usage: $0 <s3-bucket-name> [docs-directory]"
    echo ""
    echo "Example:"
    echo "  $0 aiops-infra-chatbot-kb-docs-123456789012"
    echo "  $0 aiops-infra-chatbot-kb-docs-123456789012 /path/to/my/docs"
    exit 1
fi

echo "📤 Uploading documents to s3://${BUCKET_NAME}/runbooks/ ..."

aws s3 sync "${DOCS_DIR}" "s3://${BUCKET_NAME}/runbooks/" \
    --exclude "*.git*" \
    --exclude "*.DS_Store" \
    --include "*.md" \
    --include "*.txt" \
    --include "*.pdf"

echo ""
echo "✅ Upload complete. Files in bucket:"
aws s3 ls "s3://${BUCKET_NAME}/runbooks/" --recursive

echo ""
echo "📝 Note: After uploading, sync the Bedrock Knowledge Base data source"
echo "   via the AWS Console or CLI:"
echo ""
echo "   aws bedrock-agent start-ingestion-job \\"
echo "     --knowledge-base-id <KB_ID> \\"
echo "     --data-source-id <DATA_SOURCE_ID>"
