"""Offline regression check for project-local MCP catalog isolation.

Run with: python3 tools/check-agent-isolation.py
Uses the real shell launcher and MCP server, temporary catalogs, and dummy
credentials. It contacts only a loopback HTTP fixture and reads no user credentials.
"""
from concurrent.futures import ThreadPoolExecutor
import base64
import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
from threading import Thread
import json
import os
from pathlib import Path
import subprocess
import tempfile

REPO = Path(__file__).resolve().parents[1]
LAUNCHER = REPO / "plugins/morphix/scripts/morphix-mcp"
MCP_SOURCE = REPO / "packages/morphix_mcp"


def write_catalog(root: Path, name: str, unique_id: str) -> None:
    (root / "morphix.yaml").write_text(
        f"github: {name}\npreviews:\n  target: artifact\n", encoding="utf-8"
    )
    snapshot = root / ".dart_tool/morphix/agent"
    entries_dir = snapshot / "entries"
    entries_dir.mkdir(parents=True)
    source = {
        "origin": "workspace",
        "package": "fixture",
        "packages": ["fixture"],
        "revision": None,
        "dirty": None,
        "inputDigest": "0" * 64,
        "digestAlgorithm": "sha256",
    }
    entry = {
        "schemaVersion": 1,
        "status": "partial",
        "source": source,
        "id": unique_id,
        "name": name,
        "kind": "component",
        "title": name,
        "description": f"Catalog marker for {name}",
        "import": "package:fixture/fixture.dart",
        "diagnostics": [],
    }
    detail_path = f"entries/{unique_id}.json"
    encoded_detail = json.dumps(entry, separators=(",", ":"))
    (snapshot / detail_path).write_text(encoded_detail, encoding="utf-8")
    index_entry = {
        "id": unique_id,
        "kind": "component",
        "name": name,
        "title": name,
        "description": f"Catalog marker for {name}",
        "import": "package:fixture/fixture.dart",
        "detail": detail_path,
        "detailDigest": hashlib.sha256(encoded_detail.encode()).hexdigest(),
    }
    (snapshot / "catalog.json").write_text(json.dumps({
        "schemaVersion": 1,
        "status": "partial",
        "source": source,
        "entries": [index_entry],
    }), encoding="utf-8")


class ReviewFixture(BaseHTTPRequestHandler):
    """A local open request per project. Only its own fake token may read it."""

    def log_message(self, *args):
        pass

    def do_GET(self):
        path = self.path.split("?")[0]
        project = path.split("/")[3]
        repo = f"fixture/{project}"
        if self.headers.get("Authorization") != f"Bearer dummy-{project}-token":
            return self.send_error(403)
        head, base = "a" * 40, "b" * 40
        if path == f"/repos/{repo}/pulls/1":
            result = {"number": 1, "state": "open", "head": {"sha": head, "ref": "feature",
                      "repo": {"full_name": repo}}, "base": {"sha": base, "ref": "main"}}
        elif path == f"/repos/{repo}/issues/1/events":
            result = []
        elif path == f"/repos/{repo}/issues/1/comments":
            event = dict(repo=repo, pr=1, headSha=head, baseSha=base, kind="request",
                         text="Improve contrast", component="banner", story="light", side="head")
            marker = base64.b64encode(json.dumps(event).encode()).decode()
            result = [{"id": 100, "user": {"login": "fixture-bot"},
                       "created_at": "2026-12-14T10:00:00Z",
                       "body": f"<!-- morphix-review-v1:{marker} -->"}]
        else:
            return self.send_error(404)
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(json.dumps(result).encode())


def mcp_catalog_search(project: Path, data_dir: Path, query: str, *, local=False, plugin=False) -> dict:
    env = {
        "PATH": os.environ["PATH"],
        "HOME": str(data_dir / "home"),
        "MORPHIX_DATA": str(data_dir),
        "MORPHIX_MCP_SOURCE": str(MCP_SOURCE),
        "MORPHIX_PROFILE": "dev,review",
        "GITHUB_API_URL": f"http://127.0.0.1:{api.server_port}",
        "MORPHIX_REVIEW_BOT": "fixture-bot",
        "MORPHIX_REPO": f"fixture/{project.name}",
        "MORPHIX_GITHUB_TOKEN": f"dummy-{project.name}-token",
        "GITHUB_TOKEN": "dummy-github-token",
        "GH_TOKEN": "dummy-gh-token",
    }
    Path(env["HOME"]).mkdir(parents=True, exist_ok=True)
    requests = [
        {
            "jsonrpc": "2.0", "id": 1, "method": "initialize",
            "params": {
                "protocolVersion": "2024-11-05",
                "capabilities": {},
                "clientInfo": {"name": "isolation-regression", "version": "1"},
            },
        },
        {"jsonrpc": "2.0", "method": "notifications/initialized", "params": {}},
        {
            "jsonrpc": "2.0", "id": 2, "method": "tools/call",
            "params": {
                "name": "morphix_catalog_search",
                "arguments": {"query": query, "limit": 10},
            },
        },
    ]
    requests.append({"jsonrpc": "2.0", "id": 5, "method": "tools/list", "params": {}})
    if local:
        del env["MORPHIX_REPO"]
        rejected = subprocess.run(
            ["sh", str(LAUNCHER), "--project", str(project)], cwd=project,
            env={**env, "MORPHIX_PROFILE": "review"}, input="", text=True,
            capture_output=True, timeout=30,
        )
        assert rejected.returncode == 65 and "MORPHIX_REPO" in rejected.stderr, rejected.stderr
    for i, (name, arguments) in enumerate([] if local else [
        ("morphix_review_threads", {"pr": "1", "status": "open"}),
        ("morphix_draft_review_reply", {"pr": "1", "target": "100", "kind": "fix",
                                         "text": "Contraste corrigido."}),
    ], 3):
        requests.append({"jsonrpc": "2.0", "id": i, "method": "tools/call",
                         "params": {"name": name, "arguments": arguments}})
    args = ["--project", str(project)]
    if plugin:
        env.update(COPILOT_SESSION_CWD=str(project), MORPHIX_ROOT=str(data_dir))
        args = ["--plugin"]
    with subprocess.Popen(
        ["sh", str(LAUNCHER), *args], cwd=LAUNCHER.parent.parent if plugin else project,
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=env,
    ) as process, ThreadPoolExecutor(max_workers=1) as pool:
        by_id = {}
        try:
            for request in requests:
                print(json.dumps(request), file=process.stdin, flush=True)
                if "id" not in request:
                    continue
                while request["id"] not in by_id:
                    line = pool.submit(process.stdout.readline).result(timeout=30)
                    assert line, "MCP exited before responding"
                    response = json.loads(line)
                    assert "error" not in response, response
                    by_id[response.get("id")] = response
            process.stdin.close()
            assert process.wait(timeout=10) == 0
        finally:
            if process.poll() is None:
                process.kill()
    response = by_id[2]
    names = {tool["name"] for tool in by_id[5]["result"]["tools"]}
    if local:
        assert names == {"morphix_catalog_search", "morphix_catalog_get"}, names
        return json.loads(response["result"]["content"][0]["text"])
    expected = {
        "morphix_analytics",
        "morphix_catalog_get",
        "morphix_catalog_search",
        "morphix_change_risk",
        "morphix_component",
        "morphix_dependents",
        "morphix_deprecated_usages",
        "morphix_draft_review_reply",
        "morphix_explain",
        "morphix_get_images",
        "morphix_governance",
        "morphix_impact_report",
        "morphix_pr_summary",
        "morphix_pr_todo",
        "morphix_review_requests",
        "morphix_review_threads",
        "morphix_test_plan",
        "morphix_what_changed",
    }
    assert names == expected, (expected - names, names - expected)
    threads = json.loads(by_id[3]["result"]["content"][0]["text"])
    assert threads["repo"] == env["MORPHIX_REPO"] and threads["counts"]["open"] == 1
    raw = by_id[4]["result"]["content"][0]["text"]
    prefix, checksum, payload = raw.split(":", 2)
    assert prefix == "morphix-review-v1" and checksum == hashlib.sha256(payload.encode()).hexdigest()
    draft = json.loads(payload)
    assert draft["repo"] == threads["repo"] and draft["target"] == draft["lastId"] == "100"
    assert draft["kind"] == "fix" and draft["text"] == "Contraste corrigido."
    contents = response["result"]["content"]
    return json.loads(contents[0]["text"])


with HTTPServer(("127.0.0.1", 0), ReviewFixture) as api, tempfile.TemporaryDirectory(prefix="morphix-isolation-") as temp:
    Thread(target=api.serve_forever, daemon=True).start()
    base = Path(temp)
    project_a = base / "project-a"
    project_b = base / "project-b"
    project_a.mkdir()
    project_b.mkdir()
    write_catalog(project_a, "AlphaCatalogWidget", "alpha_widget")
    write_catalog(project_b, "BetaCatalogWidget", "beta_widget")

    from_a = mcp_catalog_search(project_a, base / "data-a", "AlphaCatalogWidget")
    from_b = mcp_catalog_search(project_b, base / "data-b", "BetaCatalogWidget")
    assert from_a["status"] == "partial" and "AlphaCatalogWidget" in json.dumps(from_a)
    assert "BetaCatalogWidget" not in json.dumps(from_a), from_a
    assert from_b["status"] == "partial" and "BetaCatalogWidget" in json.dumps(from_b)
    assert "AlphaCatalogWidget" not in json.dumps(from_b), from_b

    assert mcp_catalog_search(project_a, base / "plugin", "AlphaCatalogWidget", plugin=True) == from_a
    assert mcp_catalog_search(project_b, base / "plugin", "BetaCatalogWidget", plugin=True) == from_b
    api.shutdown()
    offline = mcp_catalog_search(project_a, base / "data-a", "AlphaCatalogWidget", local=True)
    assert offline == from_a, offline
    mismatch = subprocess.run(
        ["sh", str(LAUNCHER), "--project", str(project_a)],
        cwd=project_b,
        capture_output=True,
        text=True,
        timeout=10,
        env={
            "PATH": os.environ["PATH"],
            "HOME": str(base / "mismatch-home"),
            "MORPHIX_DATA": str(base / "mismatch-data"),
            "MORPHIX_MCP_SOURCE": str(MCP_SOURCE),
            "GITHUB_TOKEN": "dummy-github-token",
        },
    )
    assert mismatch.returncode == 65, (mismatch.returncode, mismatch.stdout, mismatch.stderr)
    assert "difere do configurado" in mismatch.stderr, mismatch.stderr

print("Agent project/catalog isolation check passed (real launcher, local MCP, dummy credentials)")
