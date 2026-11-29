"""Streamlit chat UI. Run with: streamlit run app.py --server.address localhost"""
import streamlit as st

from bedrock_chat import stream_bedrock

st.set_page_config(page_title="RDS Assistant", page_icon="🛢️")
st.title("🛢️ RDS Troubleshooting Assistant")

ENGINES = {"All engines": None, "PostgreSQL": "postgres", "MySQL": "mysql"}

if "messages" not in st.session_state:
    st.session_state.messages = []

with st.sidebar:
    engine_label = st.selectbox("Engine", list(ENGINES.keys()))
    if st.button("🧹 New chat"):
        st.session_state.messages = []
        st.rerun()


def show_sources(sources):
    with st.expander(f"📚 Sources ({len(sources)})"):
        for i, d in enumerate(sources, 1):
            st.markdown(f"**[{i}] {d['title']}** (score {d['score']})  \n{d['url']}")


for msg in st.session_state.messages:
    with st.chat_message(msg["role"]):
        st.markdown(msg["text"])
        if "caption" in msg:
            st.caption(msg["caption"])
        if msg.get("sources"):
            show_sources(msg["sources"])

question = st.chat_input("Ask an RDS question...")

if question:
    st.session_state.messages.append({"role": "user", "text": question})
    with st.chat_message("user"):
        st.markdown(question)

    with st.chat_message("assistant"):
        stats = {}
        try:
            answer = st.write_stream(
                stream_bedrock(st.session_state.messages, stats, ENGINES[engine_label])
            )
        except Exception as e:
            st.session_state.messages.pop()   # drop the failed question
            st.error(f"Error: {e}")
            st.stop()

        usage = stats.get("usage", {})
        caption = (
            f"Tokens: input {usage.get('inputTokens')} | "
            f"output {usage.get('outputTokens')} | "
            f"{stats.get('latency')} ms | stop: {stats.get('stopReason')}"
        )
        st.caption(caption)
        show_sources(stats.get("sources", []))

    st.session_state.messages.append({
        "role": "assistant", "text": answer,
        "caption": caption, "sources": stats.get("sources", []),
    })
