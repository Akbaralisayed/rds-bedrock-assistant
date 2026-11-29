"""Step 1: first call to Amazon Bedrock using the Converse API."""
import boto3

from config import AWS_REGION, MODEL_ID

client = boto3.client("bedrock-runtime", region_name=AWS_REGION)

response = client.converse(
    modelId=MODEL_ID,
    system=[{"text": "You are an AWS RDS expert. Answer simply in 3-4 lines."}],
    messages=[
        {"role": "user", "content": [{"text": "What is Amazon RDS Multi-AZ?"}]}
    ],
    inferenceConfig={"maxTokens": 300, "temperature": 0.3},
)

answer = response["output"]["message"]["content"][0]["text"]
usage = response["usage"]

print("Answer:\n", answer)
print("\nInput tokens :", usage["inputTokens"])
print("Output tokens:", usage["outputTokens"])
print("Time (ms)    :", response["metrics"]["latencyMs"])
print("Stop reason  :", response["stopReason"])
