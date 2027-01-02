"""Exercise the signed local bundle using temporary data and a loopback provider."""
import json
import re
import subprocess
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread

binary = Path(__file__).resolve().parent / "dist/FixLang.app/Contents/MacOS/FixLang"
requests = []


class Fixture(BaseHTTPRequestHandler):
    def respond(self, obj):
        body = json.dumps(obj).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        assert self.path == "/v1/models"
        self.respond({"data": [{"id": "fixture"}]})

    def do_POST(self):
        assert self.path == "/v1/chat/completions"
        data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        assert data["model"] == "fixture"
        user = data["messages"][-1]["content"]
        if user.startswith("What does it mean?"):
            assert data["messages"][0]["content"].startswith("Explain the selected text.")
        requests.append(user)
        assert "abcdefghijklmnopqrstuvw" not in json.dumps(data)
        mask = re.search(r"\[\[FIXLANG_SECRET_[^\]]+\]\]", user)
        reply = mask[0] if mask else f"Output {len(requests)}"
        if "Text before the caret:" in user:
            reply = json.dumps({"suggestion": " does it mean?"})
        self.respond({"model": "fixture", "choices": [{"message": {"content": reply}}],
                      "usage": {"prompt_tokens": 12, "completion_tokens": 3}})


def run_harness(directory, name, *sources, arguments=()):
    harness = str(Path(directory, name))
    subprocess.run(["/usr/bin/clang", "-fobjc-arc", "-Wall", "-Wextra", "-Werror",
                    f"tests/{name}.m", *sources, "-framework", "Cocoa", "-framework", "QuartzCore",
                    "-framework", "UniformTypeIdentifiers", "-framework", "Security", "-framework", "LocalAuthentication", "-framework", "Carbon", "-framework", "ScreenCaptureKit", "-framework", "Vision", "-lsqlite3", "-o", harness],
                   cwd=Path(__file__).resolve().parent, check=True)
    subprocess.run([harness, *arguments], timeout=30, check=True)


with TemporaryDirectory() as tmp:
    run_harness(tmp, "updater")
    run_harness(tmp, "inline-target")
    run_harness(tmp, "inline-context", "FLInlineTarget.m")
    run_harness(tmp, "edits", "FLInlineContext.m", "FLInline.m", "FLInlineTarget.m", "FLInlineInference.m", "segments.m", "FLSelect.m", "charts.m", "shortcuts.m", "legacy-preferences.m",
                "migration.m", "legacy-secrets.m", "updater.m")
    print("Pending prompts, keys and endpoints commit before tray and shortcut actions.")

with TemporaryDirectory() as tmp, HTTPServer(("127.0.0.1", 0), Fixture) as server:
    Thread(target=server.serve_forever, daemon=True).start()
    subprocess.run([str(Path(sys.argv[1]).resolve() if len(sys.argv)>1 else binary),
                    "--smoke", tmp, str(server.server_port)], timeout=150, check=True)
    assert len(requests) == 5 and "FIXLANG_SECRET_" in requests[0]
    assert "Output 2" in requests[2] and "Output 3" in requests[3]
    assert requests[4].startswith("What does it mean?\n\n----- context -----\nSelection\n----- end context -----")
    run_harness(tmp, "inline", "FLInlineContext.m", "FLInlineTarget.m", arguments=[str(server.server_port)])
    assert len(requests) == 6 and requests[-1].endswith("Synthetic draft")
    assert b"abcdefghijklmnopqrstuvw" not in Path(tmp, "history.sqlite").read_bytes()
    for locale in ("en", "ja"):
        for section in ("context", "instructions", "apple"):
            assert Path(tmp, f"{section}-light-{locale}.png").stat().st_size > 1024
    assert len(list(Path(tmp).glob("*.png"))) == 54
    print("Discovery, masking, combos, inline suggestions, custom input, SQLite, preferences and 54 UI crops passed.")
