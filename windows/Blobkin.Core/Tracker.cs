using System.Text.Json;

namespace Blobkin.Core;

/// <summary>Follows sessions through the small events the Claude Code helper writes down.</summary>
sealed class Tracker
{
    sealed class Entry { public required Session Session; public string? Pending; public double? Asked; }
    readonly Dictionary<string, Entry> entries = [];

    /// <summary>On Windows, Claude can run commands with either of these.</summary>
    static bool Shell(string? tool) => tool is "Bash" or "PowerShell";
    static bool Connector(string? tool) => tool?.StartsWith("mcp__", StringComparison.Ordinal) == true;

    static string Doing(string? tool) => tool switch
    {
        "Edit" or "Write" or "NotebookEdit" => "Editing files",
        "Read" => "Reading files",
        "Grep" or "Glob" => "Searching",
        "WebSearch" => "Searching the web",
        "WebFetch" => "Reading the web",
        "Agent" or "Task" => "Using a subagent",
        _ => Shell(tool) ? "Running commands" : Connector(tool) ? "Using a connector" : "Working",
    };
    static string? Asks(string? tool) => tool switch { "AskUserQuestion" => "Has a question for you", "ExitPlanMode" => "Wants you to approve a plan", _ => null };

    public bool Knows(string id) => entries.ContainsKey(id);

    public void Apply(JsonElement? e)
    {
        var t = e.Number("t");
        if (e.Text("s") is not { } id || e.Text("e") is not { } name || t <= 0) return;
        var tool = e.Text("tool");
        if (name == "SessionEnd") { entries.Remove(id); return; }
        if (!entries.TryGetValue(id, out var entry))
            entries[id] = entry = new Entry { Session = new(id, Provider.Claude, e.Text("p") ?? "Unknown", State.Idle, "Open", t, t) };
        entry.Session = entry.Session with { Last = Math.Max(entry.Session.Last, t) };

        void Set(State state, string detail, string? pending = null, bool limit = false)
        {
            var s = entry.Session;
            entry.Session = s with
            {
                Since = s.State != state || state == State.Needs ? t : s.Since,
                State = state, Detail = detail, LimitReached = limit, Took = state == State.Finished ? s.Took : null,
            };
            entry.Pending = pending;
        }

        switch (name)
        {
            case "UserPromptSubmit":
                // More words while it works belong to the same work.
                if (entry.Asked is null || entry.Session.State != State.Working) entry.Asked = t;
                Set(State.Working, "Thinking");
                break;
            case "PreToolUse":
                if (Asks(tool) is { } ask) Set(State.Needs, ask, tool);
                break;
            case "PermissionRequest":
                Set(State.Needs, Asks(tool) ?? (Shell(tool) ? "Wants to run a command" : Connector(tool) ? "Wants to use a connector" : "Asks for permission"), tool);
                break;
            case "PostToolUse" or "PostToolUseFailure":
                // Another tool finishing in parallel does not answer the pending question.
                if (entry.Session.State == State.Needs && entry.Pending is { } pending && pending != tool) return;
                Set(State.Working, Doing(tool));
                break;
            case "Notification":
                if (e.Text("nt") is "elicitation_dialog" or "elicitation_url_dialog") Set(State.Needs, "A connector needs your input");
                break;
            case "Stop":
                Set(State.Finished, "Finished");
                if (entry.Asked is { } asked) { entry.Session = entry.Session with { Took = t - asked }; entry.Asked = null; }
                break;
            case "StopFailure":
                var limit = e.Text("err") == "rate_limit";
                Set(State.Needs, limit ? "Out of cookies" : "Stopped by an error", limit: limit);
                break;
        }
    }

    /// <summary>Claude Code reports nothing when the user interrupts, so that comes from the logs.</summary>
    public void Interrupted(string id, double t)
    {
        if (!entries.TryGetValue(id, out var e) || e.Session.State == State.Idle || t < e.Session.Last - 2000) return;
        e.Session = e.Session with { State = State.Idle, Detail = "Interrupted", Since = t, LimitReached = false, Took = null };
        e.Pending = null; e.Asked = null;
    }

    public IEnumerable<Session> List(double now) =>
        entries.Values.Select(e => e.Session).Where(s => now - s.Last < (s.State == State.Working ? 2 : 12) * Time.Hour);
}
