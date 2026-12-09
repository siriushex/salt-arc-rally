import json
from pathlib import Path
import subprocess
import sys

project = Path(__file__).resolve().parents[1]
godot = "/Applications/Godot.app/Contents/MacOS/Godot"
commands = {
    "version": ["--version"],
    "import_project": ["--headless", "--editor", "--import"],
    "check_project": ["--headless", "--quit-after", "180", "--", "--alpine"],
}

def dispatch(request):
    method = request["method"]
    params = request.get("params", {})
    if method == "initialize":
        return {"protocolVersion": params.get("protocolVersion", "2024-11-05"),
                "capabilities": {"tools": {}},
                "serverInfo": {"name": "godot-salt-arc", "version": "1.0.0"}}
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [{"name": name, "inputSchema": {"type": "object",
                           "properties": {}, "additionalProperties": False}} for name in commands]}
    if method == "tools/call":
        args = commands[params["name"]]
        run = subprocess.run([godot, "--path", str(project), *args], timeout=90,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        return {"isError": bool(run.returncode or "SCRIPT ERROR" in run.stdout or "ERROR:" in run.stdout),
                "content": [{"type": "text", "text": run.stdout[-8000:]}]}
    raise ValueError(method)

for line in sys.stdin:
    request = json.loads(line)
    if "id" not in request:
        continue
    reply = {"jsonrpc": "2.0", "id": request["id"]}
    try:
        reply["result"] = dispatch(request)
    except (ValueError, KeyError, OSError, subprocess.TimeoutExpired) as exc:
        reply["error"] = {"code": -32000, "message": str(exc)}
    print(json.dumps(reply), flush=True)
