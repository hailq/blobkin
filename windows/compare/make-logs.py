"""Writes made-up logs of Claude Code, Codex and the helper: make-logs.py <folder> <seed>. Prints the moments to look at."""
import json, os, random, sys
from datetime import datetime, timezone

folder, seed = sys.argv[1], int(sys.argv[2])
r = random.Random(seed)
MIN, HOUR, DAY = 60_000, 3_600_000, 86_400_000
END = 1_798_000_000_000 + r.randrange(0, DAY, 1000)
START = END - 9 * DAY
MODELS = ["claude-opus-5-6", "claude-opus-4-8", "claude-fable-5-2", "claude-sonnet-5", "claude-sonnet-5-6", "claude-haiku-5-5", "claude-haiku-4-5", "claude-next-1", "<synthetic>"]
PLACES = ["/x/storefront", "/x/docs/", "/x/Café", "/x/shop/.claude/worktrees/kind-owl", "/a/scratch-workspaces/1/scratch-2026-12-22-bc7b71/sub", "/", "/x/日本 語"]
stamp = lambda t: datetime.fromtimestamp(t // 1000, timezone.utc).strftime("%Y-%m-%dT%H:%M:%S") + (f".{t % 1000:03d}Z" if t % 7 else "Z")

def write(path, lines):
    path = os.path.join(folder, path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        for l in lines: f.write((l if isinstance(l, str) else json.dumps(l, ensure_ascii=r.random() < 0.5, separators=(",", ":"))) + "\n")

for d in ("claude/projects", "codex/sessions", "own/events", "own/status", "cockpit/events", "cockpit/status"): os.makedirs(os.path.join(folder, d), exist_ok=True)

# Claude Code
sessions, replies = [], []
for n in range(r.randint(4, 14)):
    sid, cwd, entry = f"s{seed}-{n}", r.choice(PLACES), r.choice(["claude-desktop", "cli", "sdk", None])
    t = r.choice([START + r.randrange(8 * DAY), END - r.randrange(10 * HOUR), END - r.randrange(HOUR)])
    lines = []
    for turn in range(r.randint(1, 8)):
        base = {"sessionId": sid, "cwd": cwd, **({"entrypoint": entry} if entry else {})}
        lines.append({"type": "user", **base, "timestamp": stamp(t), "isMeta": r.random() < 0.1, "message": {"content": r.choice(["hi", "ünï \"quoted\" \n text", [{"type": "text", "text": "do it"}]])}})
        for step in range(r.randint(1, 6)):
            t += r.randrange(1000, 6 * MIN)
            if t > END: break
            model, write_tokens = r.choice(MODELS), r.randrange(200_000)
            usage = {"input_tokens": r.randrange(5000), "cache_read_input_tokens": r.randrange(300_000), "cache_creation_input_tokens": write_tokens, "output_tokens": r.randrange(9000)}
            if r.random() < 0.6: usage["cache_creation"] = {"ephemeral_1h_input_tokens": r.randrange(write_tokens + 1)}
            if r.random() < 0.2: usage["speed"] = "fast"
            reply = {"type": "assistant", **base, "timestamp": stamp(t), "isSidechain": r.random() < 0.15,
                     "message": {"id": f"m{sid}-{turn}-{step}", "model": model, "stop_reason": r.choice([None, "tool_use", "end_turn"]), "usage": usage}}
            lines.append(reply); replies.append((t, usage["output_tokens"]))
            if r.random() < 0.4: # the same reply again, with another figure
                lines.append({**reply, "message": {**reply["message"], "usage": {**usage, "output_tokens": r.randrange(9000)}}})
            if r.random() < 0.05: lines.append(reply | {"timestamp": stamp(t - 30 * MIN)}) # out of order
        if r.random() < 0.15: lines.append({"type": "user", **base, "timestamp": stamp(min(t, END)), "message": {"content": [{"type": "text", "text": "[Request interrupted by user for tool use]"}]}})
        t += r.randrange(1000, 3 * HOUR)
        if t > END: break
    if r.random() < 0.6: lines.append({"type": "ai-title", "sessionId": sid, "aiTitle": r.choice(["Fix the cart", "Größe ändern", ""])})
    if r.random() < 0.3: lines.insert(0, {"type": "custom-title", "sessionId": sid, "customTitle": "My " + sid})
    if r.random() < 0.3: lines.insert(r.randrange(len(lines) + 1), r.choice(['{"type":"user", broken', "", '[{"type":"assistant"}]', '{"type":"user"}', '{"type":"summary","x":"\\"type\\":\\"user\\""}']))
    write(f"claude/projects/p{n % 3}/{'sub/' if n % 4 == 0 else ''}{sid}.jsonl", lines)
    if r.random() < 0.3:
        with open(os.path.join(folder, f"claude/projects/p{n % 3}/half{n}.jsonl"), "w") as f: f.write('{"type":"user","sessionId":"half')
    sessions.append((sid, cwd))
write("claude/projects/p0/notes.txt", ["not a log"])

# Codex
shared = None
for n in range(r.randint(0, 6)):
    t = r.choice([START + r.randrange(8 * DAY), END - r.randrange(9 * HOUR), END - r.randrange(20 * MIN)])
    ev = lambda kind, **more: {"timestamp": stamp(t), "type": "event_msg", "payload": {"type": kind, **more}}
    lines = [{"timestamp": stamp(t), "type": "session_meta", "payload": {"id": f"c{seed}-{n}", "cwd": r.choice(PLACES), "originator": r.choice(["Codex Desktop", "codex_cli_rs"])}}] if r.random() < 0.9 else []
    if shared and r.random() < 0.5: lines += shared # forked
    total = {"input_tokens": 0, "cached_input_tokens": 0, "output_tokens": 0, "total_tokens": 0}
    for turn in range(r.randint(1, 5)):
        lines += [ev("task_started"), {"timestamp": stamp(t), "type": "turn_context", "payload": {"model": "gpt-x"}}]
        for step in range(r.randint(0, 5)):
            t += r.randrange(1000, 4 * MIN)
            if r.random() < 0.07: total = dict.fromkeys(total, 0) # started over
            out, inp = r.randrange(1, 4000), r.randrange(1, 9000)
            total = {"input_tokens": total["input_tokens"] + inp, "cached_input_tokens": total["cached_input_tokens"] + inp // 2, "output_tokens": total["output_tokens"] + out, "total_tokens": total["total_tokens"] + inp + out}
            limits = {"primary": {"used_percent": r.choice([0, 12.5, 81, 99.5, 100]), "window_minutes": r.choice([300, 299, 90, 10080]), "resets_at": (t + r.randrange(-HOUR, 5 * HOUR)) // 1000},
                      "secondary": r.choice([None, {"used_percent": r.uniform(0, 100), "window_minutes": r.choice([10080, 10079, 43200, 2160]), "resets_at": (t + r.randrange(6 * DAY)) // 1000}])}
            c = ev("token_count", info=r.choice([None] + [{"total_token_usage": total, "last_token_usage": {"output_tokens": out}}] * 6), rate_limits=r.choice([None, limits, limits]))
            lines += [c] * r.choice([1, 1, 2])
        t += r.randrange(1000, 20 * MIN)
        end = r.choice(["task_complete", "task_complete", "turn_aborted", None])
        if end: lines.append(ev(end))
        t += r.randrange(1000, 2 * HOUR)
        if t > END: break
    shared = lines[1:6]
    write(f"codex/sessions/2026/12/r{n}.jsonl", lines)

# The helper: events and limits, Blobkin's own or AI Cockpit's
own = seed % 2 == 0
if own:
    program = "'" + os.path.join(folder, "own") + "/bin/blobkin-helper'"
    write("claude/settings.json", [{"hooks": {"Stop": [{"hooks": [{"type": "command", "command": f"[ ! -x {program} ] || {program} hook"}]}]}}])
TOOLS = ["Bash", "Edit", "Write", "NotebookEdit", "Read", "Grep", "Glob", "WebSearch", "WebFetch", "Agent", "Task", "mcp__x__y", "AskUserQuestion", "ExitPlanMode", "Skill", None]
events = []
for sid, cwd in r.sample(sessions, r.randint(0, len(sessions))) + [("only-events", "/x/api")]:
    t = END - r.choice([r.randrange(14 * HOUR), r.randrange(HOUR), r.randrange(5 * MIN)])
    for _ in range(r.randint(1, 14)):
        kind = r.choice(["UserPromptSubmit", "UserPromptSubmit", "PreToolUse", "PermissionRequest", "PostToolUse", "PostToolUse", "PostToolUseFailure", "Notification", "Stop", "Stop", "StopFailure", "SessionStart"] + ["SessionEnd"] * (r.random() < 0.2))
        e = {"t": t, "e": kind, "s": sid, "p": "helper " + cwd.strip("/")[-4:]}
        if "Tool" in kind or kind == "PermissionRequest":
            tool = r.choice(TOOLS)
            if tool: e["tool"] = tool
        if kind == "Notification": e["nt"] = r.choice(["elicitation_dialog", "elicitation_url_dialog", "idle_prompt"])
        if kind == "StopFailure": e["err"] = r.choice(["rate_limit", "server_error"])
        events.append(e)
        t = min(END, t + r.randrange(100, 10 * MIN))
events.sort(key=lambda e: e["t"])
for i, where in enumerate(("own", "cockpit")):
    write(f"{where}/events/2026-12-23.jsonl", events[i::2] if r.random() < 0.3 else events)
    for n in range(r.randint(0, 7)):
        t = END - r.randrange(8 * DAY)
        limits = {"five_hour": {"used_percentage": r.choice([r.randrange(101), 100, 2]), "resets_at": (t + r.randrange(5 * HOUR)) // 1000}, "seven_day": {"used_percentage": r.randrange(101), "resets_at": (END + r.choice([-1, 0, 1]) * 7 * DAY + 2 * DAY + r.randrange(-20_000, 20_000)) // 1000}}
        if r.random() < 0.2: del limits[r.choice(list(limits))]
        write(f"{where}/status/n{n}.json", [r.choice([{"t": t, "api": 1, "rate_limits": limits}] * 9 + ["{broken"])])

print(*[int(END + x) for x in (-3 * DAY, -5 * HOUR, -20 * MIN, 0, 5000, 25_000, 11 * MIN, 40 * MIN, 3 * HOUR, 7 * HOUR, 30 * HOUR, 8 * DAY)])
