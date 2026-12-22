"""Tests for the hook; mcp/_mnemosyne-env.nix runs them while building the scripts,
so a failure fails the build.

  python mnemosyne.test.py path/to/mnemosyne.py     (with the Python environment of mcp/_mnemosyne-env.nix)
"""

import http.server
import importlib.util
import json
import os
import sqlite3
import sys
import tempfile
import threading
from datetime import datetime, timedelta, timezone
from pathlib import Path

HOOK = Path(sys.argv[1]).resolve()
# mnemosyne.py shares its name with the `mnemosyne` package: keep its folder, and this one, off the import path.
sys.path = [p for p in sys.path if Path(p or ".").resolve() not in (HOOK.parent, Path(__file__).resolve().parent)]
sys.dont_write_bytecode = True


spec = importlib.util.spec_from_file_location("mnemosyne_hook", HOOK)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


def test_redact():
    for secret in ("sk-ant-api03-" + "a1B2" * 8, "ghp_" + "x" * 30, "password = hunter2secret", "https://u:hunter2@h/x",
                   "Authorization: Basic aHVudGVyMjpodW50ZXIy", "PrivateKey = hunter2secret=", "preshared_key: /hunter2+secret",
                   "DB_PASS=hunter2", "secret_key_base: hunter2hunter2", "passphrase = 'my hunter2 phrase'",
                   "curl -u me:hunter2 https://h", json.dumps({"command": 'export PASSWORD="hunter2 secret"'}),
                   "-----BEGIN PGP PRIVATE KEY BLOCK-----\nhunter2",
                   "-----BEGIN OPENSSH PRIVATE KEY-----\nhunter2", "<private>hunter2</private>"):
        out = m.redact(f"before {secret}")
        assert "hunter2" not in out and "a1B2a1B2" not in out and "aHVudGVy" not in out and "xxxxx" not in out, out
    for text in ("token: ${secretPath} and max_tokens 4096", "PASSWORD=$(cat x) TOKEN=$TOKEN", "password: null",
                 "1Password: Environments", "journalctl -u sshd.service"):
        assert m.redact(text) == text, m.redact(text)


WANT = 'USER: fix it\n\nTOOL Bash: {"command": "ls"}\n\nRESULT: a.nix'


def test_transcripts():
    claude = [
        {"type": "user", "message": {"content": "fix it<system-reminder>noise</system-reminder>"}},
        {"type": "attachment"}, {"type": "user", "isMeta": True, "message": {"content": "meta"}},
        {"type": "assistant", "message": {"content": [{"type": "thinking", "thinking": "hm"},
                                                      {"type": "tool_use", "name": "Bash", "input": {"command": "ls"}}]}},
        {"type": "user", "message": {"content": [{"type": "tool_result", "content": [{"type": "text", "text": "a.nix"}]}]}},
    ]
    agy = [
        {"type": "USER_INPUT", "content": "<USER_REQUEST>\nfix it\n</USER_REQUEST>\n<ADDITIONAL_METADATA>noise"},
        {"type": "PLANNER_RESPONSE", "tool_calls": [{"name": "Bash", "args": {"command": "ls"}}]},
        {"type": "GENERIC", "content": "a.nix"},
    ]
    for harness, rows in (("claude", claude), ("agy", agy)):
        with tempfile.NamedTemporaryFile("w", suffix=".jsonl") as f:
            f.write("not json\n" + "".join(json.dumps(r) + "\n" for r in rows))
            f.flush()
            size = os.path.getsize(f.name)
            f.write('{"type": "half-written')
            f.flush()
            assert list(m.chunks(m.read_lines(f.name, 0), m.RENDER[harness])) == [(size, WANT)], harness
            assert list(m.chunks(m.read_lines(f.name, size), m.RENDER[harness])) == []


def test_opencode_messages():
    opencode = [
        {"id": "msg_1", "type": "user", "text": "fix it"},
        {"id": "msg_2", "type": "assistant", "content": [{"type": "reasoning", "text": "hm"}, {"type": "tool", "name": "Bash", "state": {
            "status": "completed", "input": {"command": "ls"}, "content": [{"type": "text", "text": "a.nix"}]}}]},
    ]
    result = WANT.replace("\n\nRESULT", "\nRESULT")

    def after(last):
        return list(m.chunks(m.read_messages(opencode, last), m.render_opencode))

    assert after("") == [("msg_2", result)]
    assert after("msg_1") == [("msg_2", result.partition("\n\n")[2])]
    assert after("msg_2") == []
    assert after("msg_0") == [("msg_2", result)]
    assert list(m.read_messages(opencode[:1], "msg_2")) == []  # a stale snapshot reads nothing again


def test_parse_and_normalise():
    assert m.parse_reply('```json\n{"observations": []}\n```') == {"observations": []}
    assert m.parse_reply('{"observations": null} Note: {x}') == {"observations": None}
    home = str(Path.home())
    assert m.normalise("claude", {"session_id": "a/../b", "cwd": "/x"})["session"] == "a____b"
    assert m.normalise("claude", {"session_id": "a", "cwd": f"{home}/.claude-mem/observer-sessions"}) is None
    assert m.normalise("agy", {"conversationId": "a", "rootConversationId": "b", "cwd": "/x"}) is None


SCRATCH = tempfile.TemporaryDirectory(ignore_cleanup_errors=True)  # every test database
# Inside Mnemosyne's default 7-day working-memory TTL so writes do not prune earlier test rows.
DAY = (datetime.now(timezone.utc) - timedelta(days=1)).strftime("%Y-%m-%d")


def fresh():
    """Point the hook and Mnemosyne at an empty database."""
    assert os.environ.get("MNEMOSYNE_DEFAULT_SCOPE") == "global", "run with the settings of mcp/_mnemosyne-env.nix"
    path = tempfile.mkdtemp(dir=SCRATCH.name)
    m.DATA, m.STATE = Path(path), Path(path) / "hooks"
    os.environ.update(MNEMOSYNE_DATA_DIR=path, MNEMOSYNE_NO_EMBEDDINGS="true")


def rows(where, data_dir=None):
    conn = sqlite3.connect(Path(data_dir or m.DATA) / "mnemosyne.db")
    conn.row_factory = sqlite3.Row
    try:
        return conn.execute(f"SELECT * FROM working_memory WHERE {where} ORDER BY timestamp").fetchall()
    finally:
        conn.close()


def summaries(session, data_dir=None):
    return rows(f"session_id = 'claude-{session}' AND json_extract(metadata_json, '$.type') = 'session_summary'", data_dir)


def batch(at, titles, summary, session="s", project="p"):
    return {"session": f"claude-{session}", "harness": "claude", "project": project, "at": at, "summary": summary, "subagent": False,
            "observations": [{"type": "decision", "title": t, "text": f"[decision] {t}"} for t in titles]}


def test_store():
    """Runs the Mnemosyne internals the hook uses, so a version bump that breaks them fails the build."""
    fresh()
    from mnemosyne.core import local_llm

    assert callable(local_llm._call_remote_llm) and callable(local_llm.last_llm_failure)

    def save(reply, hour):
        b = m.make_batch({"harness": "claude", "session": "t"}, "p", reply, f"{DAY}T{hour:02}:00:00")
        m.save_batch(b)
        return b

    save({"observations": [{"type": "decision", "title": "Use zsh"}], "summary": {"request": "one"}}, 10)
    # Wrong field types from the model must neither raise (the chunk would be retried forever) nor be garbled.
    odd = {"type": ["x"], "title": "Odd", "narrative": ["n"], "facts": "one fact", "files": "base.nix"}
    b = save({"observations": [odd]}, 11)
    row = rows("content LIKE '%Odd%'")[0]["content"]
    assert "- one fact" in row and "Files: base.nix" in row and [o["title"] for o in b["observations"]] == ["Odd"], row
    save({"observations": None, "summary": {"request": "two"}}, 12)
    assert [r["content"] for r in summaries("t")] == ["[session_summary]\nRequest: two"]
    memory = m.open_memory("s", "p", "claude")
    memory.remember("x", source="t", scope="global")
    memory.conn.execute("UPDATE working_memory SET content = '' WHERE content = 'x'")
    memory.conn.commit()
    text = m.context("p")
    assert "[decision] Use zsh" in text and "Request: two" in text and "Request: one" not in text, text

    # A write the filter vetoes returns None and must not lose the summary row.
    real = m.open_memory

    def vetoing(*args, **kwargs):
        memory = real(*args, **kwargs)
        memory.update = memory.remember = lambda *a, **k: None
        return memory

    m.open_memory = vetoing
    try:
        save({"summary": {"request": "three"}}, 13)
    finally:
        m.open_memory = real
    assert [r["content"] for r in summaries("t")] == ["[session_summary]\nRequest: two"]


def test_save_batch():
    fresh()
    b = batch(at=f"{DAY}T10:00:00", titles=["Use zsh"], summary="Request: one")
    m.save_batch(b); m.save_batch(b)
    assert len(rows("content LIKE '%Use zsh%'")) == 1                   # sent twice, stored once
    assert rows("content LIKE '%Use zsh%'")[0]["timestamp"].startswith(f"{DAY}T10:00")
    m.save_batch(batch(at=f"{DAY}T11:00:00", titles=[], summary="Request: two"))
    assert [r["content"] for r in summaries("s")] == ["[session_summary]\nRequest: two"]  # one per session


def test_entities():
    """Names reach the table search reads, but no facts: search ranks any note with a matching fact far too high."""
    fresh()
    m.save_batch(batch(at=f"{DAY}T10:00:00", titles=["Moved the relay to Deimos"], summary=""))
    conn = sqlite3.connect(m.DATA / "mnemosyne.db")
    found = set(conn.execute("SELECT kind, value FROM annotations WHERE kind IN ('mentions', 'fact')"))
    conn.close()
    assert any("Deimos" in value for _, value in found) and all(kind == "mentions" for kind, _ in found), found


def test_lone_surrogate():
    """Half an emoji in a model reply cannot be written to SQLite; it must not fail every retry."""
    fresh()
    reply = {"observations": [{"type": "decision", "title": "Bad \ud83d title", "narrative": "n \ud83d"}],
             "summary": {"request": "r \ud83d"}}
    b = m.make_batch({"harness": "claude", "session": "t"}, "p \ud83d", reply, f"{DAY}T10:00:00")
    assert b["project"] == "p ?"
    json.dumps(b, ensure_ascii=False).encode()  # raises UnicodeEncodeError if a lone surrogate is left
    m.save_batch(b)
    assert len(rows("1 = 1")) == 2 and len(summaries("t")) == 1


def test_failed_save_leaves_nothing():
    """A retry after a failure part-way must not find half the notes already there."""
    fresh()
    real = m.open_memory

    def flaky(*args, **kwargs):
        memory = real(*args, **kwargs)
        remember = memory.remember

        def fail_on_second(content, **kw):
            if "Second" in content:
                raise OSError("disk full")
            return remember(content, **kw)

        memory.remember = fail_on_second
        return memory

    b = batch(at=f"{DAY}T10:00:00", titles=["First", "Second"], summary="Request: one")
    m.open_memory = flaky
    try:
        m.save_batch(b)
        raise AssertionError("the failure was swallowed")
    except OSError:
        pass
    finally:
        m.open_memory = real
    assert rows("1 = 1") == []
    m.save_batch(b); m.save_batch(b)
    assert len(rows("content LIKE '%First%'")) == 1 and len(rows("content LIKE '%Second%'")) == 1


def test_capture_opens_database_before_the_llm():
    """A locked database must fail the turn before the model call, or the reply is paid for and lost."""
    fresh()
    from mnemosyne.core import local_llm

    asked, real, opener = [], local_llm._call_remote_llm, m.open_memory

    def locked(*args, **kwargs):
        raise sqlite3.OperationalError("database is locked")

    local_llm._call_remote_llm = lambda prompt, temperature=0.0: asked.append(prompt) or "{}"
    m.open_memory = locked
    try:
        m.capture({"harness": "opencode", "session": "o3", "cwd": "/x/proj", "path": "",
                   "messages": [{"id": "msg_1", "type": "user", "text": "fix it"}]})
        raise AssertionError("the locked database was swallowed")
    except sqlite3.OperationalError:
        pass
    finally:
        local_llm._call_remote_llm, m.open_memory = real, opener
    assert asked == []


def test_capture_local():
    """The whole local path with a fake LLM, on a state file written by the version before batches."""
    fresh()
    from mnemosyne.core import local_llm

    m.STATE.mkdir(parents=True)
    (m.STATE / "o1.json").write_text(json.dumps({"offset": "", "summary_id": "gone", "summary": "", "titles": [], "bad_replies": 0}))
    reply = {"observations": [{"type": "decision", "title": "Use zsh", "narrative": "Faster."}], "summary": {"request": "one"}}
    real = local_llm._call_remote_llm, local_llm.last_llm_failure
    local_llm._call_remote_llm, local_llm.last_llm_failure = (lambda prompt, temperature=0.0: json.dumps(reply)), (lambda: "")
    try:
        for session in ("o1", "o2"):
            m.capture({"harness": "opencode", "session": session, "cwd": "/x/proj", "path": "",
                       "messages": [{"id": "msg_1", "type": "user", "text": "fix it"}]})
    finally:
        local_llm._call_remote_llm, local_llm.last_llm_failure = real
    note = rows("content LIKE '%Use zsh%' AND session_id = 'opencode-o1'")
    assert len(note) == 1 and (note[0]["session_id"], note[0]["channel_id"], note[0]["author_id"]) == ("opencode-o1", "proj", "opencode"), note
    assert json.loads(note[0]["metadata_json"]) == {"type": "decision", "title": "Use zsh", "project": "proj"}
    assert [r["content"] for r in rows("session_id = 'opencode-o1' AND content LIKE '[session_summary]%'")] == ["[session_summary]\nRequest: one"]
    summary = rows("session_id = 'opencode-o1' AND content LIKE '[session_summary]%'")[0]
    assert json.loads(summary["metadata_json"]) == {"type": "session_summary", "project": "proj"}
    state = json.loads((m.STATE / "o1.json").read_text())
    assert (state["offset"], state["titles"]) == ("msg_1", ["Use zsh"]) and "Request: one" in state["summary"], state
    # The version before batches reads summary_id directly: new state files keep it until the rollout is done.
    assert json.loads((m.STATE / "o2.json").read_text())["summary_id"] is None


def test_subagent():
    """A subagent has its own transcript. Its notes are searchable, but stay out of the session start and have no summary."""
    fresh()
    from mnemosyne.core import local_llm

    path = m.DATA / "agent-a1.jsonl"
    path.write_text(json.dumps({"type": "user", "isSidechain": True, "message": {"content": "check the relay"}}) + "\n")
    raw = {"session_id": "s", "transcript_path": "/main.jsonl", "cwd": "/x/proj"}
    event = m.normalise("claude", {**raw, "agent_id": "a1", "agent_transcript_path": str(path)})
    assert (event["session"], event["path"]) == ("s-a1", str(path)), event  # its own read position
    assert m.normalise("claude", raw)["path"] == "/main.jsonl"
    asked, real = [], (local_llm._call_remote_llm, local_llm.last_llm_failure)
    reply = {"observations": [{"type": "gotcha", "title": "Relay needs a key"}], "summary": {"request": "one"}}
    local_llm._call_remote_llm = lambda prompt, temperature=0.0: asked.append(prompt) or json.dumps(reply)
    local_llm.last_llm_failure = lambda: ""
    try:
        m.capture(event)
    finally:
        local_llm._call_remote_llm, local_llm.last_llm_failure = real
    assert len(asked) == 1 and "check the relay" in asked[0], asked
    assert [r["content"] for r in rows("1 = 1")] == ["[gotcha] Relay needs a key"]
    assert m.context("proj") == ""


def test_capture_skips_cut_off_replies():
    """A reply cut off at the token limit counts as unusable. Taken for an outage, its chunk would be retried forever."""
    fresh()
    from mnemosyne.core import local_llm

    os.environ.pop("SSL_CERT_FILE", None)  # Nix builds point it at a missing file, which the HTTP client opens even for http://

    class Gateway(http.server.BaseHTTPRequestHandler):
        def do_POST(self):
            self.rfile.read(int(self.headers["Content-Length"]))
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b'{"choices": [{"finish_reason": "length", "message": {"content": "{\\"observations\\": ["}}]}')

        def log_message(self, *args):
            pass

    server = http.server.HTTPServer(("127.0.0.1", 0), Gateway)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    real, local_llm.LLM_BASE_URL = local_llm.LLM_BASE_URL, f"http://127.0.0.1:{server.server_port}/v1"
    failed = 0
    try:
        for _ in range(3):
            try:
                m.capture({"harness": "opencode", "session": "o4", "cwd": "/x/proj", "path": "",
                           "messages": [{"id": "msg_1", "type": "user", "text": "fix it"}]})
            except ValueError:
                failed += 1
    finally:
        local_llm.LLM_BASE_URL = real
        server.shutdown()
    state = json.loads((m.STATE / "o4.json").read_text())
    assert (failed, state["offset"], state["bad_replies"]) == (2, "msg_1", 0), (failed, state)


if __name__ == "__main__":
    tests = [f for name, f in list(globals().items()) if name.startswith("test_")]
    for test in tests:
        test()
        print("ok", test.__name__)
