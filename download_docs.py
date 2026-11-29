"""Download public AWS RDS documentation pages as clean text + Bedrock KB metadata files.

Output goes to kb_docs/ (git-ignored). Upload it with:
    aws s3 sync kb_docs/ s3://$BUCKET/
"""
import json
import re
import time
from pathlib import Path

import requests
from bs4 import BeautifulSoup

# Pages to download and their metadata labels (engine: postgres / mysql / oracle / all)
DOCS = [
    {"name": "rds-multi-az", "engine": "all", "topic": "ha",
     "url": "https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Concepts.MultiAZ.html"},
    {"name": "rds-read-replicas", "engine": "all", "topic": "replication",
     "url": "https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_ReadRepl.html"},
    {"name": "rds-best-practices", "engine": "all", "topic": "best-practices",
     "url": "https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_BestPractices.html"},
    {"name": "rds-troubleshooting", "engine": "all", "topic": "troubleshooting",
     "url": "https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_Troubleshooting.html"},
    {"name": "rds-performance-insights", "engine": "all", "topic": "performance",
     "url": "https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_PerfInsights.html"},
    {"name": "rds-postgres-overview", "engine": "postgres", "topic": "overview",
     "url": "https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_PostgreSQL.html"},
    {"name": "rds-mysql-overview", "engine": "mysql", "topic": "overview",
     "url": "https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_MySQL.html"},
]

OUT_DIR = Path("kb_docs")
HEADERS = {"User-Agent": "rds-assistant-learning-project"}


def extract_text(html):
    soup = BeautifulSoup(html, "html.parser")
    title = soup.title.get_text(strip=True) if soup.title else ""

    # Remove menus, scripts and footers
    for tag in soup(["script", "style", "nav", "header", "footer", "noscript"]):
        tag.decompose()

    # AWS docs main content; fall back to <main>, then <body>
    main = soup.select_one("#main-col-body") or soup.find("main") or soup.body
    text = main.get_text("\n", strip=True)
    text = re.sub(r"[ \t]+", " ", text)   # collapse extra spaces/tabs
    return title, text


def save_doc(doc):
    response = requests.get(doc["url"], headers=HEADERS, timeout=30)
    response.raise_for_status()
    title, text = extract_text(response.text)

    folder = OUT_DIR / ("general" if doc["engine"] == "all" else doc["engine"])
    folder.mkdir(parents=True, exist_ok=True)

    doc_file = folder / f"{doc['name']}.txt"
    doc_file.write_text(f"Title: {title}\nSource: {doc['url']}\n\n{text}", encoding="utf-8")

    # Bedrock KB rule: metadata file name = document file name + ".metadata.json"
    metadata = {
        "metadataAttributes": {
            "engine": doc["engine"],
            "topic": doc["topic"],
            "source_url": doc["url"],
            "title": title,
        }
    }
    meta_file = folder / f"{doc['name']}.txt.metadata.json"
    meta_file.write_text(json.dumps(metadata, indent=2), encoding="utf-8")
    return doc_file, len(text)


if __name__ == "__main__":
    for doc in DOCS:
        try:
            path, size = save_doc(doc)
            print(f"OK   {path}  ({size} characters)")
        except Exception as e:
            print(f"FAIL {doc['name']}: {e}")
        time.sleep(1)   # be polite to the docs website
