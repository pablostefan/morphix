"""Offline POSIX smoke test. Run with python3 tools/check-agent-plugin.py."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import tomllib
from textwrap import dedent

repo = Path(__file__).resolve().parents[1]
plugin = repo / "plugins/morphix"
scripts = plugin / "scripts"
for path in [repo / ".github/plugin/marketplace.json", repo / ".agents/plugins/marketplace.json",
             repo / ".claude-plugin/marketplace.json", *plugin.rglob("*.json")]:
    json.loads(path.read_text())

# A consumer cannot resolve annotations imported from lib/ via dev_dependencies.
setup = (plugin / "skills/morphix-setup/SKILL.md").read_text()
example = dedent(setup.split("```yaml\n", 1)[1].split("```", 1)[0])
assert "dependencies:\n  morphix_annotations:" in example.split("dev_dependencies:")[0]
assert "dev_dependencies:\n  morphix:" in example

config = json.loads((plugin / ".claude-plugin/plugin.json").read_text())["userConfig"]
bindings = json.loads((plugin / ".mcp.json").read_text())["mcpServers"]["morphix"]["env"]
assert config["profile"]["type"] == "string" and "options" not in config["profile"]
assert not config["review_bot"].get("default") and not config["review_bot"].get("required")
for key in ("profile", "review_bot"):
    assert bindings["MORPHIX_" + key.upper()] == "${user_config." + key + "}"

with tempfile.TemporaryDirectory() as tmp:
    project = Path(tmp).resolve() / 'demo "app"'
    project.mkdir()
    dart = project / "dart"
    dart.write_text("""#!/bin/sh
case "$1" in
  --version) echo 'Dart SDK version: 3.11.0' ;;
  run) if [ "$2" = morphix ]; then
         [ -z "$GITHUB_TOKEN" ] || exit 1
         echo "$REPORT"
       else
         echo "bot=$MORPHIX_REVIEW_BOT"
         printf '%s\\n' "$@"
       fi ;;
  *) exit 1 ;;
esac
""")
    dart.chmod(0o700)
    env = dict(HOME=tmp, PATH=f"{project}:{os.environ['PATH']}",
               MORPHIX_TOOL_DART=str(dart), MORPHIX_MCP_SOURCE=str(project),
               MORPHIX_TOKEN_HOOK="true", GITHUB_TOKEN="fixture")

    def run(script, *args, code=0, payload="", **extra):
        result = subprocess.run(["sh", scripts / script, *args], cwd=project,
                                input=payload, capture_output=True, text=True,
                                timeout=10, env={**env, **extra})
        assert result.returncode == code, (script, result)
        return result.stdout

    review = ("--profile", "dev,review", "--review-bot", "reviewer[bot]")
    run("install.sh", "--client", "opencode", "--profile", "dev,invalid", code=64)
    run("install.sh", "--client", "opencode", "--review-bot", "--force", code=64)
    assert not (project / ".opencode").exists()
    run("install.sh", "--client", "opencode", *review)
    config = project / "opencode.json"
    server = json.loads(config.read_text())["mcp"]["servers"]["morphix"]
    expected = {"MORPHIX_PROFILE": "dev,review", "MORPHIX_REVIEW_BOT": "reviewer[bot]",
                "MORPHIX_MCP_SOURCE": str(project)}
    assert server["environment"] == expected
    assert server["command"] == ["sh", str(scripts / "morphix-mcp"), "--project", str(project)]
    installed = project / ".opencode/skills"
    expected_skills = {p.parent.name for p in (plugin / "skills").glob("*/SKILL.md")}
    assert len(expected_skills) >= 11 and "morphix-integration-audit" in expected_skills
    assert {p.parent.name for p in installed.glob("*/SKILL.md")} == expected_skills
    for guide in (
        "morphix-setup/references/adocao.md",
        "morphix-teams/references/teams.md",
        "morphix-integration-audit/SKILL.md",
        "morphix-integration-audit/references/checklist.md",
        "morphix-integration-audit/references/report-template.md",
    ):
        assert (installed / guide).read_bytes() == (plugin / "skills" / guide).read_bytes()
    config.unlink()
    existing = project / "opencode.jsonc"
    existing.write_text("// keep")
    run("install.sh", "--client", "opencode")
    assert existing.read_text() == "// keep" and not config.exists()

    # Managed, unmodified skills update; edited and symlinked skills stay intact.
    skill = project / ".opencode/skills/morphix"
    reference = project / ".opencode/.morphix-baseline/morphix"
    (skill / "SKILL.md").write_text("old managed version")
    (reference / "SKILL.md").write_text("old managed version")
    run("install.sh", "--client", "opencode")
    assert (skill / "SKILL.md").read_text() == (plugin / "skills/morphix/SKILL.md").read_text()
    (skill / "SKILL.md").write_text("local edit")
    run("install.sh", "--client", "opencode")
    assert (skill / "SKILL.md").read_text() == "local edit"
    external = project / "external"
    external.mkdir()
    (external / "keep").write_text("safe")
    (skill / "linked").symlink_to(external, target_is_directory=True)
    run("install.sh", "--client", "opencode", "--force")
    assert (external / "keep").read_text() == "safe"
    assert (skill / "linked").is_symlink()

    run("morphix-mcp", "--check", code=65)
    (project / "morphix.yaml").touch()
    other = project.parent / "outro projeto"
    other.mkdir()
    (other / "morphix.yaml").touch()
    native = json.loads((plugin / "mcp.json").read_text())["mcpServers"]["morphix"]
    assert native == {"type": "stdio", "command": "sh",
                      "args": ["${PLUGIN_ROOT}/scripts/morphix-mcp", "--plugin"]}
    copilot = project / "copilot"
    copilot.write_text("""#!/bin/sh
case "$*" in
  "plugin marketplace list --json") echo "${MARKETS:-[]}" ;;
  *) echo "$*" ;;
esac
""")
    copilot.chmod(0o700)
    install = ("install.sh", "--client", "copilot")
    output = run(*install, *review)
    assert "plugin marketplace add pablostefan/morphix" in output
    assert "plugin install morphix@morphix" in output
    run(*install, MARKETS='[{"name":"morphix","source":"Local: /other"}]', code=65)
    run(*install, "--project", external, "--profile", "dev,review")
    assert not (project / ".copilot").exists()
    run("morphix-mcp", "--plugin", "--check", code=65)
    for target, profile in [(external, "dev,review"), (other, "all")]:
        session = dict(COPILOT_SESSION_CWD=str(target), MORPHIX_ROOT=str(other))
        check = run("morphix-mcp", "--plugin", "--check", **session)
        assert f"Perfil: {profile}" in check and str(project if target == external else other) in check
        result = run("morphix-mcp", "--plugin", **session)
        assert ("bot=reviewer[bot]" in result) == (target == external)
    for target in (project, other):
        run("install.sh", "--client", "codex", "--project", target, *review)
        path = target / ".codex/config.toml"
        data = path.read_text()
        assert "fixture" not in data
        entry = tomllib.loads(data)["mcp_servers"]["morphix"]
        assert entry["args"] == [str(scripts / "morphix-mcp"), "--project", str(target)]
        assert entry["env"] == expected
        path.write_text("# preserve")
        run("install.sh", "--client", "codex", "--project", target, "--force")
        assert path.read_text() == "# preserve"
    run("morphix-mcp", "--project", other, "--check", code=65)
    assert str(project) in run("morphix-mcp", "--project", project, "--check",
                               MORPHIX_ROOT=str(other))
    assert run("morphix-mcp", "one argument").splitlines()[-1] == "one argument"
    run("morphix-mcp", "--check", MORPHIX_MCP_SOURCE="", code=1)
    assert not list(Path(tmp).rglob("morphix_mcp.ref"))
    cache = Path(tmp) / "cache"
    lock = cache / "pub-cache/global_packages/morphix_mcp/pubspec.lock"
    lock.parent.mkdir(parents=True)
    lock.write_text('packages:\n  other:\n      resolved-ref: other\n'
                    '  morphix_mcp:\n    description:\n      resolved-ref: "abc123"\n')
    stamp = cache / "morphix_mcp.ref"
    stamp.write_text("main")
    options = dict(MORPHIX_MCP_SOURCE="", MORPHIX_DATA=str(cache))
    assert "commit: abc123" in run("morphix-mcp", "--check", **options)
    run("morphix-mcp", "--update", "--check", code=1, **options)
    assert stamp.read_text() == "main"
    original = dart.read_text()
    for name in ("curl", "dart"):
        stub = project / name
        stub.write_text("#!/bin/sh\nexit 1\n")
        stub.chmod(0o700)
    run("morphix-mcp", "--check", MORPHIX_TOOL_DART="", code=1)
    assert not list(Path(tmp).rglob("dart-install.*"))
    dart.write_text(original)
    (project / "pubspec.yaml").write_text("dev_dependencies:\n  morphix: any\n")
    (project / "sample.dart").touch()
    event = json.dumps({"tool_input": {"file_path": "sample.dart"}})
    for report, code in [('{"status":"ok"}', 0), ('invalid', 2),
                         ('{"status":"no_changes"}', 0), ('{"status":"no_tokens"}', 2),
                         ('{"status":"incomplete"}', 2),
                         ('{"status":"findings","findings":[{"line":1,"message":"test"}]}', 2)]:
        run("token-hook.sh", payload=event, code=code, REPORT=report)
print("Plugin smoke test passed")
