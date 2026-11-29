-- Run as the master user (postgres) in RDS Query Editor, one block at a time.
-- Replace the password placeholder with the SAME password stored in the
-- Secrets Manager secret for bedrock_user (see scripts/create_bedrock_user_secret.sh).

-- Block 1: extension (needs pgvector 0.5.0+ for HNSW)
CREATE EXTENSION IF NOT EXISTS vector;
SELECT extversion FROM pg_extension WHERE extname = 'vector';

-- Block 2: schema and least-privilege user for Bedrock
CREATE SCHEMA IF NOT EXISTS bedrock_integration;
CREATE ROLE bedrock_user WITH LOGIN PASSWORD '<BEDROCK_USER_PASSWORD>';
GRANT USAGE ON SCHEMA bedrock_integration TO bedrock_user;

-- Block 3: vector table (1024 = Titan Text Embeddings V2 dimension)
CREATE TABLE IF NOT EXISTS bedrock_integration.bedrock_kb (
    id              uuid PRIMARY KEY,
    embedding       vector(1024),
    chunks          text,
    metadata        json,
    custom_metadata jsonb
);

GRANT SELECT, INSERT, UPDATE, DELETE
    ON bedrock_integration.bedrock_kb TO bedrock_user;

-- Block 4: indexes
CREATE INDEX IF NOT EXISTS bedrock_kb_embedding_hnsw
    ON bedrock_integration.bedrock_kb USING hnsw (embedding vector_cosine_ops);

CREATE INDEX IF NOT EXISTS bedrock_kb_chunks_gin
    ON bedrock_integration.bedrock_kb USING gin (to_tsvector('simple', chunks));

CREATE INDEX IF NOT EXISTS bedrock_kb_custom_metadata_gin
    ON bedrock_integration.bedrock_kb USING gin (custom_metadata);

-- Block 5: check (expect 4 indexes)
SELECT indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'bedrock_integration';
