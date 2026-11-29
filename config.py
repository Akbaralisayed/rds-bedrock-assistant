"""Central settings. Everything account-specific comes from environment variables."""
import os

AWS_REGION = os.environ.get("AWS_REGION", "us-east-1")

# Claude Haiku 4.5 cross-region inference profile (cheap and fast for learning)
MODEL_ID = os.environ.get("MODEL_ID", "us.anthropic.claude-haiku-4-5-20251001-v1:0")


def get_kb_id():
    kb_id = os.environ.get("KB_ID", "").strip()
    if not kb_id:
        raise RuntimeError(
            "KB_ID environment variable is not set. "
            "Run: export KB_ID=<your knowledge base id>  (see README)"
        )
    return kb_id
