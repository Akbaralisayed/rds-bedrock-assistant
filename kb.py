"""Retrieve the most relevant document chunks from the Bedrock Knowledge Base."""
import boto3

from config import AWS_REGION, get_kb_id

agent_rt = boto3.client("bedrock-agent-runtime", region_name=AWS_REGION)


def retrieve_docs(question, engine=None, top_k=5):
    search = {"numberOfResults": top_k}

    # Only search docs tagged with this engine, plus docs that apply to all engines
    if engine:
        search["filter"] = {"in": {"key": "engine", "value": [engine, "all"]}}

    response = agent_rt.retrieve(
        knowledgeBaseId=get_kb_id(),
        retrievalQuery={"text": question},
        retrievalConfiguration={"vectorSearchConfiguration": search},
    )

    docs = []
    for r in response["retrievalResults"]:
        meta = r.get("metadata", {})
        docs.append({
            "text": r["content"]["text"],
            "score": round(r.get("score", 0), 3),
            "engine": meta.get("engine", ""),
            "title": meta.get("title", ""),
            "url": meta.get("source_url", ""),
        })
    return docs
