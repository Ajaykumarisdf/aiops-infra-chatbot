-- ============================================================================
-- AIOps Infrastructure Chatbot — Database Schema
-- Run this after RDS is provisioned to initialize tables
-- ============================================================================

-- Conversation history
CREATE TABLE IF NOT EXISTS conversations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id VARCHAR(255) NOT NULL,
    question TEXT NOT NULL,
    promql_query TEXT,
    prometheus_result JSONB,
    bedrock_answer TEXT,
    kb_context TEXT,
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_conversations_user_id 
    ON conversations(user_id);
CREATE INDEX IF NOT EXISTS idx_conversations_created_at 
    ON conversations(created_at DESC);

-- Incident tracking
CREATE TABLE IF NOT EXISTS incidents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title VARCHAR(500),
    severity VARCHAR(20) DEFAULT 'low' CHECK (severity IN ('low', 'medium', 'high', 'critical')),
    description TEXT,
    root_cause TEXT,
    resolution TEXT,
    status VARCHAR(20) DEFAULT 'open' CHECK (status IN ('open', 'investigating', 'resolved', 'closed')),
    created_at TIMESTAMP DEFAULT NOW(),
    resolved_at TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_incidents_severity 
    ON incidents(severity);
CREATE INDEX IF NOT EXISTS idx_incidents_status 
    ON incidents(status);

-- Audit log
CREATE TABLE IF NOT EXISTS audit_log (
    id BIGSERIAL PRIMARY KEY,
    action VARCHAR(50) NOT NULL,
    user_id VARCHAR(255),
    details JSONB,
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_audit_log_created_at 
    ON audit_log(created_at DESC);
