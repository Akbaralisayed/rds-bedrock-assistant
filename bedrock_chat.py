"""RAG chat: retrieve chunks from the Knowledge Base, then stream an answer from Claude."""
import boto3

from config import AWS_REGION, MODEL_ID
from kb import retrieve_docs

client = boto3.client("bedrock-runtime", region_name=AWS_REGION)

SYSTEM_PROMPT = """You are an AWS RDS troubleshooting assistant.
For RDS facts, use ONLY the documents inside <documents>.
If the documents do not contain the answer, say: "I could not find this in the docs." Do not guess.
For things the user told you earlier in the chat (like a database name), use the chat history.
Explain in simple words with clear steps.
At the end, write which documents you used, like: Sources: [1], [3]"""

MAX_HISTORY = 10   # how many recent messages are sent to the model


def to_bedrock_messages(history):
    recent = history[-MAX_HISTORY:]
    # Bedrock requires the conversation to start with a user message
    while recent and recent[0]["role"] != "user":
        recent = recent[1:]
    return [
        {"role": m["role"], "content": [{"text": m["text"]}]}
        for m in recent
    ]


def build_context(docs):
    parts = [
        f"<doc id='{i}' title='{d['title']}'>\n{d['text']}\n</doc>"
        for i, d in enumerate(docs, 1)
    ]
    return "<documents>\n" + "\n".join(parts) + "\n</documents>"


def stream_bedrock(history, stats, engine=None):
    question = history[-1]["text"]

    # 1. Retrieve relevant chunks
    docs = retrieve_docs(question, engine)
    stats["sources"] = docs

    # 2. Attach docs only to the latest question (not stored in history, saves tokens)
    messages = to_bedrock_messages(history)
    messages[-1]["content"] = [
        {"text": f"{build_context(docs)}\n\nQuestion: {question}"}
    ]

    # 3. Stream the answer
    response = client.converse_stream(
        modelId=MODEL_ID,
        system=[{"text": SYSTEM_PROMPT}],
        messages=messages,
        inferenceConfig={"maxTokens": 800, "temperature": 0.2},
    )

    for event in response["stream"]:
        if "contentBlockDelta" in event:
            yield event["contentBlockDelta"]["delta"].get("text", "")
        elif "messageStop" in event:
            stats["stopReason"] = event["messageStop"]["stopReason"]
        elif "metadata" in event:
            stats["usage"] = event["metadata"]["usage"]
            stats["latency"] = event["metadata"]["metrics"]["latencyMs"]
