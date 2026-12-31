"""Asks both apps about the same made-up logs: compare.py <mac program> <Blobkin.dll> [how many]."""
import json, os, subprocess, sys, tempfile
from collections import Counter
from concurrent.futures import ThreadPoolExecutor

mac, windows, count = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]), int(sys.argv[3]) if len(sys.argv) > 3 else 200
here = os.path.dirname(os.path.abspath(__file__))
ZONES = ["UTC", "Asia/Ho_Chi_Minh", "America/New_York", "Asia/Kolkata", "Pacific/Auckland"]

def differ(a, b, path=""):
    if isinstance(a, dict) and isinstance(b, dict): return [d for k in sorted(a.keys() | b.keys()) for d in differ(a.get(k), b.get(k), f"{path}.{k}")]
    if isinstance(a, list) and isinstance(b, list) and len(a) == len(b): return [d for i, (x, y) in enumerate(zip(a, b)) for d in differ(x, y, f"{path}[{i}]")]
    number = lambda x: isinstance(x, (int, float)) and not isinstance(x, bool)
    if number(a) and number(b): return [] if abs(a - b) <= 1e-9 * max(1, abs(a), abs(b)) else [f"{path}: Mac {a}, Windows {b}"]
    return [] if a == b and type(a) == type(b) else [f"{path}: Mac {a!r}, Windows {b!r}"]

def one(seed):
    with tempfile.TemporaryDirectory() as raw:
        folder = os.path.realpath(raw)
        times = subprocess.run([sys.executable, here + "/make-logs.py", folder, str(seed)], check=True, capture_output=True, text=True).stdout.split()
        env = os.environ | {"TZ": ZONES[seed % len(ZONES)], "CLAUDE_CONFIG_DIR": folder + "/claude", "CODEX_HOME": folder + "/codex", "BLOBKIN_HOME": folder + "/own", "COCKPIT_HOME": folder + "/cockpit"}
        ask = lambda command: [json.loads(l) for l in subprocess.run(command + times, check=True, capture_output=True, text=True, env=env).stdout.splitlines()]
        a, b = ask([mac]), ask(["dotnet", windows, "--dump"])
        assert len(a) == len(b) == len(times)
        return seed, [f"at {t}{d}" for t, x, y in zip(times, a, b) for d in differ(x, y)], a

bad, seen = 0, Counter()
with ThreadPoolExecutor(4) as pool:
    for seed, found, answers in pool.map(one, range(count)):
        for a in answers:
            seen["answers"] += 1; seen["mood " + a["mood"]] += 1; seen["sessions"] += len(a["sessions"]); seen["limits"] += len(a["limits"])
            seen["estimated limits"] += sum(l["estimated"] for l in a["limits"]); seen["facts"] += len(a["facts"])
            for s in a["sessions"]: seen["state " + s["state"]] += 1
        if found:
            bad += 1
            print(f"set {seed}: {len(found)} differences", *found[:4], sep="\n    ")
print(", ".join(f"{k}: {v}" for k, v in sorted(seen.items())))
print(f"{count - bad} of {count} sets of logs give the same answers")
sys.exit(bad > 0)
