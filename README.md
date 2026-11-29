# RDS Troubleshooting Assistant (Amazon Bedrock + Aurora pgvector)

A learning project: a chatbot that answers Amazon RDS questions by **reading the official AWS RDS documentation** (RAG) instead of answering from memory. Every answer shows its sources.

Built step by step to learn Amazon Bedrock: Converse API, streaming, chat memory, Knowledge Bases, embeddings, vector search with pgvector, and metadata filtering.

![Flow diagram](assets/flow-diagram.png)

## How it works

**One-time setup (indexing)**

```
AWS RDS docs (public)  --download_docs.py-->  kb_docs/*.txt + .metadata.json
        --aws s3 sync-->  S3 bucket
        --Knowledge Base Sync-->  chunks (300 tokens, 20% overlap)
        --Titan Text Embeddings V2-->  1024-dim vectors
        --RDS Data API-->  Aurora PostgreSQL (pgvector, HNSW index)
```

**Every question**

```
User (Streamlit)  ->  retrieve top 5 chunks from Knowledge Base (optional engine filter)
                  ->  chunks + question sent to Claude (Converse Stream API)
                  ->  streamed answer + token usage + source links
```

## Tech stack

| Part | Service |
|---|---|
| LLM | Amazon Bedrock: Claude Haiku 4.5 (inference profile) |
| Embeddings | Amazon Titan Text Embeddings V2 (1024 dims) |
| RAG | Amazon Bedrock Knowledge Bases |
| Vector store | Aurora PostgreSQL Serverless v2 + pgvector (0-2 ACU, auto-pause) |
| Docs storage | Amazon S3 (private) |
| DB credentials | AWS Secrets Manager (least-privilege `bedrock_user`) |
| UI | Streamlit (runs locally) |

## Project structure

```
app.py                  Streamlit chat UI (sources box, engine filter)
bedrock_chat.py         RAG: retrieve + build prompt + stream from Claude
kb.py                   Knowledge Base retrieve (with metadata filter)
config.py               Settings from environment variables
hello_bedrock.py        Step 1: first Converse API call
test_kb.py              Retrieval test
download_docs.py        Downloads public AWS docs + creates metadata files
sql/pgvector_setup.sql  Schema, user, vector table, HNSW/GIN indexes
sql/vector_distance_demo.sql  Cosine distance demo with 3-dim vectors
scripts/                Aurora, secret, Knowledge Base, sync, cleanup scripts
LEARNING-NOTES.txt      Detailed step-by-step learning journal (Hinglish)
```

## Prerequisites

- An AWS account you own (personal / sandbox). Set an AWS Budgets alert first.
- AWS CLI v2 configured, region `us-east-1`
- Python 3.12
- Bedrock access to Claude Haiku 4.5 and Titan Text Embeddings V2

## Setup

```bash
python3.12 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env          # fill in values as you go
chmod +x scripts/*.sh
```

### 1. Try Bedrock

```bash
python hello_bedrock.py
```

### 2. Download docs and upload to S3

```bash
python download_docs.py
export BUCKET=<your-unique-bucket-name>
aws s3 mb s3://$BUCKET --region us-east-1
aws s3api get-public-access-block --bucket $BUCKET    # all four must be true
aws s3 sync kb_docs/ s3://$BUCKET/
```

### 3. Aurora PostgreSQL + pgvector

```bash
ENGINE_VERSION=<version with MinCapacity 0.0> ./scripts/create_aurora.sh

openssl rand -base64 24 | tr -d '/+='     # password for bedrock_user
./scripts/create_bedrock_user_secret.sh
```

Open **RDS Query Editor**, connect as `postgres`, and run `sql/pgvector_setup.sql` block by block (use the same `bedrock_user` password).

### 4. Knowledge Base + Sync

```bash
./scripts/create_knowledge_base.sh       # prints KB_ID
export KB_ID=<printed id>
./scripts/sync_kb.sh
python test_kb.py
```

### 5. Run the app

```bash
streamlit run app.py --server.address localhost
```

`--server.address localhost` keeps the app private to your machine, since it calls Bedrock with your AWS credentials.

## Things learned

- The model is **stateless**: chat memory means re-sending recent history, so input tokens grow every turn.
- **Aurora auto-pause** saves money but causes a cold start: the first Bedrock call can fail with *"resuming after being auto-paused"*. `scripts/wake_aurora.sh` handles it.
- **Data quality decides answer quality**: with only overview pages for PostgreSQL, a PostgreSQL-filtered search still returned mostly MySQL replication content from a generic doc.
- Metadata is per document, not per section, so a doc tagged `all` can still contain engine-specific text.
- Only the latest question is searched, so follow-ups like *"how do I fix it?"* retrieve poorly (needs query rewriting).

## Cost (us-east-1, approximate)

| Item | Cost |
|---|---|
| Claude Haiku 4.5 | ~$1 / 1M input tokens, ~$5 / 1M output tokens |
| Titan Embeddings V2 | ~$0.02 / 1M tokens |
| Aurora Serverless v2 | ~$0.12 per ACU-hour while running; $0 compute when paused |
| Secrets Manager | ~$0.40 per secret / month |
| S3, Knowledge Base | negligible / no charge |

## Cleanup

```bash
KB_ID=<id> BUCKET=<bucket> ./scripts/cleanup.sh
```

This permanently deletes the Knowledge Base, IAM role, Aurora cluster (no final snapshot), secret and bucket.

## Roadmap

- [ ] Tools / agent loop (instance status, CloudWatch CPU)
- [ ] Bedrock Guardrails (PII masking, denied topics)
- [ ] Evaluation set and query rewriting for follow-up questions
- [ ] Invocation logging and cost per question

## Disclaimer

Personal learning project, not an official AWS project. Uses only public AWS documentation, fetched at run time (not stored in this repo).
