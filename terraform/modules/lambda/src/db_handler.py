"""
Database Handler — PostgreSQL connection and CRUD operations for conversation history.
Uses psycopg2 with connection pooling.
"""

import os
import json
import logging
from datetime import datetime

logger = logging.getLogger()

try:
    import psycopg2
    import psycopg2.extras
    HAS_PSYCOPG2 = True
except ImportError:
    HAS_PSYCOPG2 = False
    logger.warning("psycopg2 not available — database operations will be skipped")


class DBHandler:
    """Manages PostgreSQL connections and conversation storage."""

    def __init__(self):
        self.host = os.getenv("DB_HOST", "")
        self.port = int(os.getenv("DB_PORT", "5432"))
        self.dbname = os.getenv("DB_NAME", "aiops_chatbot")
        self.user = os.getenv("DB_USER", "")
        self.password = os.getenv("DB_PASSWORD", "")
        self._conn = None

    def _get_connection(self):
        """Get or create a database connection (reused across invocations)."""
        if not HAS_PSYCOPG2:
            raise RuntimeError("psycopg2 is not installed")

        if not self.host:
            raise RuntimeError("DB_HOST not configured")

        if self._conn is None or self._conn.closed:
            self._conn = psycopg2.connect(
                host=self.host,
                port=self.port,
                dbname=self.dbname,
                user=self.user,
                password=self.password,
                connect_timeout=5
            )
            self._conn.autocommit = True
            self._ensure_tables()

        return self._conn

    def _ensure_tables(self):
        """Create tables if they don't exist."""
        conn = self._conn
        with conn.cursor() as cur:
            cur.execute("""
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

                CREATE TABLE IF NOT EXISTS incidents (
                    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
                    title VARCHAR(500),
                    severity VARCHAR(20) DEFAULT 'low',
                    description TEXT,
                    root_cause TEXT,
                    resolution TEXT,
                    status VARCHAR(20) DEFAULT 'open',
                    created_at TIMESTAMP DEFAULT NOW(),
                    resolved_at TIMESTAMP
                );
            """)
            logger.info("Database tables ensured")

    def save_conversation(self, user_id: str, question: str, promql_query: str,
                          prometheus_result: dict, bedrock_answer: str,
                          kb_context: str = "") -> None:
        """Save a conversation record to the database."""
        try:
            conn = self._get_connection()
            with conn.cursor() as cur:
                cur.execute("""
                    INSERT INTO conversations 
                        (user_id, question, promql_query, prometheus_result, bedrock_answer, kb_context)
                    VALUES (%s, %s, %s, %s, %s, %s)
                """, (
                    user_id,
                    question,
                    promql_query,
                    json.dumps(prometheus_result),
                    bedrock_answer,
                    kb_context
                ))
            logger.info(f"Conversation saved for user {user_id}")
        except Exception as e:
            logger.error(f"Failed to save conversation: {e}")
            raise

    def get_history(self, user_id: str = "anonymous", limit: int = 20) -> list:
        """Retrieve conversation history for a user."""
        try:
            conn = self._get_connection()
            with conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
                cur.execute("""
                    SELECT id::text, user_id, question, promql_query, 
                           bedrock_answer, kb_context,
                           created_at::text
                    FROM conversations
                    WHERE user_id = %s
                    ORDER BY created_at DESC
                    LIMIT %s
                """, (user_id, limit))
                rows = cur.fetchall()
                return [dict(row) for row in rows]
        except Exception as e:
            logger.error(f"Failed to get history: {e}")
            raise

    def health_check(self) -> bool:
        """Check database connectivity."""
        try:
            conn = self._get_connection()
            with conn.cursor() as cur:
                cur.execute("SELECT 1")
                return True
        except Exception as e:
            logger.error(f"DB health check failed: {e}")
            raise
