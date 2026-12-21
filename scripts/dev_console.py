"""Run from the project root with python3 scripts/dev_console.py."""
import ast
import json
import subprocess
import sys
import traceback
import unittest
from datetime import datetime, timezone
from html import escape
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / ".console"
COMMAND = "python3 scripts/dev_console.py"
ARENA = "backend/modules/arena.lua"
ROUTE = [
    ("project.godot", 'run/main_scene="res://app.tscn"', "Godot starts the app scene."),
    ("app.tscn", 'path="res://app.gd"', "The scene loads the app script."),
    ("app.gd", 'preload("res://frontend/multiplayer/arena.gd")', "The app opens the arena for online play."),
    ("frontend/multiplayer/arena.gd", 'preload("res://frontend/multiplayer/nakama_arena.gd")', "The arena uses the Nakama client."),
    ("frontend/multiplayer/arena.gd", "transport.send(_url(), data)", "The client gets the selected server address and action."),
    ("frontend/multiplayer/nakama_arena.gd", '"id":"stackem_arena"', "Create, join and score requests use stackem_arena over a socket."),
    (ARENA, 'nk.register_rpc(arena_rpc, "stackem_arena")', "Nakama routes these requests to Lua."),
    (ARENA, 'nk.match_create("arena"', "Hosting creates a match. Nakama stores its ID under the room code."),
    (ARENA, "d.broadcast_message", "The server sends match updates back to players."),
    ("docker-compose.yml", "image: heroiclabs/nakama:", "Docker runs Nakama."),
    ("docker-compose.yml", "./backend/modules/arena.lua:/nakama/data/modules/arena.lua:ro", "Docker mounts the arena code into Nakama."),
    ("docker-compose.yml", "image: postgres:", "PostgreSQL stores Nakama data."),
]


class Evidence(unittest.TextTestResult):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.rows = []

    def record(self, test, status, err=None):
        # Assertion messages can contain the entire rendered Compose configuration.
        detail = ""
        if err:
            frames = traceback.extract_tb(err[2])
            locations = [f"{Path(f.filename).name} line {f.lineno}" for f in frames
                         if Path(f.filename).parent == ROOT / "tests"]
            detail = " ".join([err[0].__name__, *locations])
        name = test.id().split(" (")[0]
        row = dict(test=name, status=status, detail=detail)
        if hasattr(test, "validator"):
            row["validator"] = test.validator
            row["fps"] = test.fps
            row["detail"] = getattr(test, "observation", detail)
        self.rows.append(row)

    def addSuccess(self, test):
        super().addSuccess(test)
        self.record(test, "Passed")

    def addFailure(self, test, err):
        super().addFailure(test, err)
        self.record(test, "Failed", err)

    def addError(self, test, err):
        super().addError(test, err)
        self.record(test, "Error", err)

    def addSkip(self, test, reason):
        super().addSkip(test, reason)
        self.record(test, "Skipped")

    def addExpectedFailure(self, test, err):
        super().addExpectedFailure(test, err)
        self.record(test, "Expected failure", err)

    def addUnexpectedSuccess(self, test):
        super().addUnexpectedSuccess(test)
        self.record(test, "Unexpected success")

    def addSubTest(self, test, subtest, err):
        super().addSubTest(test, subtest, err)
        if err:
            self.record(test, "Failed subtest", err)


def link(path):
    return f'<a href="../{quote(path)}">{escape(path)}</a>'


def page(path, title, body, docs):
    (OUT / path).write_text(f"""<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title} | Stack'em</title>
<style>
body{{margin:auto;padding:5vw;max-width:760px;background:#faf9f5;color:#192f38;
font:17px/1.55 system-ui;overflow-wrap:anywhere}}
nav,header{{display:flex;gap:1rem;flex-wrap:wrap;justify-content:space-between}}
a{{color:#00665d;text-underline-offset:4px}}
h1,h2{{line-height:1.15;letter-spacing:-.03em;margin-top:1.4em}}
li,article{{padding:.65rem 0;border-bottom:1px solid #ccd5d1}}
small,code{{font-size:.85em}}summary{{cursor:pointer}}aside{{margin-top:1rem}}
strong{{color:#973420}}ol{{padding-left:1.6rem}}
</style><nav><b>Stack'em</b><a href="report.html">How it works</a>
<a href="tests.html">Tests</a><a href="md.html">Documents</a></nav>
<aside><details><summary>Markdown ({len(docs)})</summary>{'<br>'.join(docs)}</details></aside>
<main><h1>{title}</h1>{body}</main></html>""")


def inputs(file):
    """List repository paths declared as constants in the test module."""
    paths = []
    for node in ast.parse(file.read_text()).body:
        if not isinstance(node, ast.Assign):
            continue
        value = node.value
        parts = []
        while isinstance(value, ast.BinOp) and isinstance(value.op, ast.Div):
            if not isinstance(value.right, ast.Constant) or not isinstance(value.right.value, str):
                break
            parts.insert(0, value.right.value)
            value = value.left
        if isinstance(value, ast.Name) and value.id == "ROOT" and parts:
            path = Path(*parts)
            if path.suffix in {".gd", ".lua", ".tscn", ".yml", ".json"} and (ROOT/path).is_file():
                paths.append(link(str(path)))
    return paths


def passed(rows):
    return bool(rows) and all(row["status"] == "Passed" for row in rows)


def render(run):
    full = any(r["test"].startswith("gameplay.") for r in run["results"])
    scope = "See Tests for live match results." if full else "Offline run. Use python3 scripts/dev_console.py --full for live matches and screenshots."
    files = subprocess.check_output(["git", "ls-files", "-co", "--exclude-standard", "-z"],
                                    cwd=ROOT).decode().split("\0")
    docs = [link(p) for p in sorted(set(files)) if p.lower().endswith(".md") and (ROOT/p).is_file()]
    page("md.html", "Documents", "<br>".join(docs), docs)
    steps = ""
    for file, marker, description in ROUTE:
        source = ROOT / file
        found = source.is_file() and marker in source.read_text()
        label = description if found else "<strong>Check this assumption</strong> " + description
        steps += f"<li>{label}<br><small>{link(file)}</small></li>"
    outcome = "Passed" if passed(run["results"]) else "Failed or incomplete"
    page("report.html", "How it works", f"""
<p><b>{outcome}</b> · <a href="tests.html">{run["count"]} checks</a></p>
<p>Source review at {run['time']}. The checks look for code and configuration.
The Tests page lists separate Godot runs, including a physics check. {scope}</p>
<h2>Online play</h2><ol>{steps}</ol>
<p>The separate {link('backend/modules/rooms.lua')} handles matchmaking.
Its tests alone cannot verify the menu route.</p>
<h2>Local play</h2><p>{link('app.gd')} loads the game scene.
{link('main.gd')} uses {link('scripts/solo_infinite.gd')} for Infinite play.
The app records personal bests in the local arena profile.</p>
<h2>What Python does</h2><p>Python runs checks and builds this report.
{link('scripts/verify_arena.py')} is a separate client for an isolated test server.
This report does not run it.</p>""", docs)
    body = f"""<header>{run['time']}<b>{run['count']} tests run</b></header>
<p><code>{escape(run["command"])}</code> · <a href="run.json">Run data</a></p>
<p>Most tests inspect source files. Godot checks run the game engine when available. The backend stack suite also renders
Docker Compose with synthetic credentials. {scope}
Open a test for its input and assertion source.</p>"""
    previous = None
    for row in sorted(run["results"], key=lambda r: (r["status"] == "Passed", r["test"])):
        module, _, method = row["test"].partition(".")
        file = f"tests/{module}.py"
        if module != previous:
            body += f"<h2>{escape(module.removeprefix('test_').replace('_',' ').capitalize())}</h2>"
            previous = module
            if module == "test_godot":
                body += """<p>Godot runs without a window at a fixed frame rate.
The arena test uses synthetic packets and captures outgoing messages.
The solo boundary test draws 301 pieces with seed 41 and checks opening-piece limits.
The two runner checks use synthetic logs.</p>"""
            elif module == "test_architecture":
                body += '<p>Each step on <a href="report.html">How it works</a> must have its expected code reference.</p>'
            elif module == "test_console":
                body += "<p>A synthetic suite fails once and skips once. The report must keep both outcomes and omit private messages.</p>"
            elif (ROOT/file).is_file():
                paths = inputs(ROOT/file)
                if paths:
                    body += "<small>Suite inputs<br>" + "<br>".join(paths) + "</small>"
        expected = method.split(".")[-1].removeprefix("test_").replace("_", " ")
        status = escape(row["status"])
        if status != "Passed":
            status = f"<strong>{status}</strong>"
        validator = row.get("validator")
        evidence = ""
        if validator:
            evidence = f"<br>{link(validator)}<br><code>godot --headless --fixed-fps {row['fps']} --path . --script res://{escape(validator)}</code>"
        if "directory" in row:
            folder = OUT / "gameplay" / row["directory"]
            log = folder / (method + ".log")
            if log.exists():
                evidence = f'<br><a href="{log.relative_to(OUT)}">Run log</a>'
            if method in ("replay", "campaign_navigation"):
                for png in sorted(folder.glob("*.png")):
                    if png.name.startswith(("victory", "loss")) == (method == "campaign_navigation"):
                        src = png.relative_to(OUT)
                        evidence += f'<a href="{src}"><img width="240" alt="{escape(png.name)}" src="{src}"></a>'
        body += f"""<article><details><summary>{status} · {escape(expected)}</summary>
<code>{escape(row['test'])}</code><br>{escape(row['detail'])}{evidence}
<br>Inputs and assertions in {link(file) if (ROOT/file).is_file() else 'suite setup'}</details></article>"""
    page("tests.html", "Tests", body, docs)


if __name__ == "__main__":
    sys.path.insert(0, str(ROOT))
    OUT.mkdir(exist_ok=True)
    (OUT / "browser.html").unlink(missing_ok=True)
    suite = unittest.defaultTestLoader.discover(str(ROOT / "tests"))
    result = unittest.TextTestRunner(resultclass=Evidence).run(suite)
    full = "--full" in sys.argv
    extra = []
    if full:
        from scripts.gameplay import run_full
        extra = run_full()
    run = dict(time=datetime.now(timezone.utc).isoformat(timespec="seconds"),
               command=COMMAND + (" --full" if full else ""), count=result.testsRun + len(extra), results=result.rows + extra)
    (OUT / "run.json").write_text(json.dumps(run, indent=2))
    render(run)
    print((OUT / "report.html").as_uri())
    success = passed(run["results"])
    print("Passed" if success else "Failed or incomplete", run["count"], "checks")
    sys.exit(not success)
