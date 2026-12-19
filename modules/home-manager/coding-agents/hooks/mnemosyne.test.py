"""Tests for mnemosyne.py; hooks/mnemosyne.nix runs them while building the hook, so a failure fails the build.

  python mnemosyne.test.py [path/to/mnemosyne.py]     (through programs.mnemosyne.runner, for the Mnemosyne package)
"""

import importlib.util
import json
import os
import sys
import tempfile
from pathlib import Path

HOOK = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).with_name("mnemosyne.py")).resolve()
# The hook shares its name with the `mnemosyne` package: keep its folder off the import path.
sys.path = [p for p in sys.path if Path(p or ".").resolve() != HOOK.parent]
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


def test_store():
    """Runs the Mnemosyne internals the hook uses, so a version bump that breaks them fails the build."""
    with tempfile.TemporaryDirectory() as tmp:
        m.DATA = Path(tmp)
        os.environ.update(MNEMOSYNE_DATA_DIR=tmp, MNEMOSYNE_NO_EMBEDDINGS="true")
        from mnemosyne.core import local_llm

        assert callable(local_llm._call_remote_llm) and callable(local_llm.last_llm_failure)
        memory = m.open_memory("s", "p", "claude")
        state = {"summary_id": None, "summary": "", "titles": []}
        m.store(memory, "p", state, {"observations": [{"type": "decision", "title": "Use zsh"}], "summary": {"request": "one"}})
        first = state["summary_id"]
        # Wrong field types from the model must neither raise (the chunk would be retried forever) nor be garbled.
        odd = {"type": ["x"], "title": "Odd", "narrative": ["n"], "facts": "one fact", "files": "base.nix"}
        saves = []
        m.store(memory, "p", state, {"observations": [odd]}, lambda: saves.append(state["titles"][-1]))
        row = memory.conn.execute("SELECT content FROM working_memory WHERE content LIKE '%Odd%'").fetchone()[0]
        assert "- one fact" in row and "Files: base.nix" in row and saves == ["Odd"], row
        m.store(memory, "p", state, {"observations": None, "summary": {"request": "two"}})
        assert first and state["summary_id"] == first
        assert memory.beam.remember_batch([{"content": "x", "source": "t", "importance": 0.5, "metadata": {}}], veracity="imported")
        memory.conn.execute("UPDATE working_memory SET content = '' , scope = 'global' WHERE content = 'x'")
        memory.conn.commit()
        text = m.context("p")
        assert "[decision] Use zsh" in text and "Request: two" in text and "Request: one" not in text, text

        # A write the filter vetoes returns None and must not lose the summary row.
        memory.update = memory.remember = lambda *a, **k: None
        m.store(memory, "p", state, {"summary": {"request": "three"}})
        assert state["summary_id"] == first


if __name__ == "__main__":
    tests = [f for name, f in list(globals().items()) if name.startswith("test_")]
    for test in tests:
        test()
        print("ok", test.__name__)
