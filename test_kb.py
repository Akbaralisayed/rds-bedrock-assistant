"""Quick check that retrieval and the metadata filter work."""
from kb import retrieve_docs

question = "What causes high replica lag?"

for engine in [None, "postgres"]:
    print(f"\n===== Filter: {engine} =====")
    for d in retrieve_docs(question, engine=engine):
        print(f"{d['score']} | {d['engine']:8} | {d['title']}")
        print("    ", d["text"][:120].replace("\n", " "))
