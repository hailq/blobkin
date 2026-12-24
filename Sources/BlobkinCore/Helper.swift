import Foundation
import JavaScriptCore
import BlobkinNotes

/// Adds Blobkin's helper to Claude Code's settings and takes it out again. Only ever called from a button or switch in the window.
public struct Helper {
    public enum Problem: Error { case settings, changed, missing }

    private let folder: String, settings: String
    public init(_ places: Engine.Places) { folder = places.own; settings = places.settings }

    var program: String { folder + "/bin/blobkin-helper" }

    /// Claude Code has been used on this Mac.
    public var possible: Bool { FileManager.default.fileExists(atPath: (settings as NSString).deletingLastPathComponent) }

    public var isOn: Bool {
        guard let data = FileManager.default.contents(atPath: settings), let all = (try? JSONSerialization.jsonObject(with: data)) as? JSON else { return false }
        return (all.object("hooks") ?? [:]).values.contains { groups in
            (groups as? [JSON] ?? []).contains { ($0["hooks"] as? [JSON] ?? []).contains { $0.text("command")?.contains(Self.quote(program)) == true } }
        }
    }
    /// The helper has written something since it was added.
    public var heard: Bool { !((try? FileManager.default.contentsOfDirectory(atPath: Notes(folder: folder).events)) ?? []).isEmpty }

    public func add(from source: String) throws {
        try copy(from: source)
        do { try edit(on: true) } catch { if !isOn { clear() }; throw error }
    }

    public func remove() throws {
        try edit(on: false)
        clear()
    }

    /// After an update of Blobkin: the same helper in its new version. Leaves the settings alone.
    public func update(from source: String) {
        if isOn, FileManager.default.contents(atPath: source) != FileManager.default.contents(atPath: program) { try? copy(from: source) }
    }

    /// A copy outside the app, so moving or deleting Blobkin never leaves Claude Code calling a program that is gone.
    private func copy(from source: String) throws {
        guard let data = FileManager.default.contents(atPath: source) else { throw Problem.missing }
        for d in ["/bin", "/events", "/status"] {
            try FileManager.default.createDirectory(atPath: folder + d, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try Self.replace(program, with: data, mode: 0o700)
    }

    private func clear() {
        for d in ["/bin", "/events", "/status"] { try? FileManager.default.removeItem(atPath: folder + d) }
        rmdir(folder) // only works when nothing else is in it
    }

    private func edit(on: Bool) throws {
        // Many people keep this file elsewhere and link to it. Write to the real one.
        let file = URL(fileURLWithPath: settings).resolvingSymlinksInPath().path
        let exists = FileManager.default.fileExists(atPath: file), before = FileManager.default.contents(atPath: file)
        if exists && before == nil { throw Problem.settings }
        if !exists && !on { return }
        guard let text = String(data: before ?? Data(), encoding: .utf8), let js = JSContext() else { throw Problem.settings }
        js.evaluateScript(Self.script)
        guard let out = js.objectForKeyedSubscript("edit")?.call(withArguments: [text, Self.quote(program), on]), js.exception == nil, out.isString,
              let after = out.toString() else { throw Problem.settings }
        if after == text { return }
        guard FileManager.default.contents(atPath: file) == before else { throw Problem.changed }
        let mode = (try? FileManager.default.attributesOfItem(atPath: file))?[.posixPermissions] as? Int
        try Self.replace(file, with: Data(after.utf8), mode: mode ?? 0o600)
    }

    /// Swaps the whole file in one step, so nobody ever reads half of it.
    private static func replace(_ file: String, with data: Data, mode: Int) throws {
        let new = file + ".blobkin-\(getpid())"
        guard FileManager.default.createFile(atPath: new, contents: data, attributes: [.posixPermissions: mode]), rename(new, file) == 0 else {
            unlink(new)
            throw Problem.settings
        }
    }

    static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: #"'\''"#) + "'" }

    /// JavaScript, because it keeps the order of the person's own settings. Swift's JSON would shuffle them.
    private static let script = #"""
    function edit(text, program, on) {
      const s = text.trim() ? JSON.parse(text) : {};
      const plain = (o) => o !== null && typeof o === 'object' && !Array.isArray(o);
      if (!plain(s) || (s.hooks !== undefined && !plain(s.hooks))) throw 'unexpected';

      // Take out whatever Blobkin added before.
      for (const [event, groups] of Object.entries(s.hooks ?? {})) {
        if (!Array.isArray(groups)) throw 'unexpected';
        const mine = (h) => typeof h?.command === 'string' && h.command.includes(program);
        if (!groups.some((g) => g?.hooks?.some?.(mine))) continue;
        for (const g of groups) if (g?.hooks?.some?.(mine)) { g.hooks = g.hooks.filter((h) => !mine(h)); g.empty = !g.hooks.length; }
        s.hooks[event] = groups.filter((g) => !g?.empty);
        for (const g of s.hooks[event]) if (plain(g)) delete g.empty;
        if (!s.hooks[event].length) delete s.hooks[event];
        if (!Object.keys(s.hooks).length) delete s.hooks;
      }
      // If the helper is ever missing, the person's own status line still works.
      const before = `{ if [ -x ${program} ]; then ${program} pass; else cat; fi; } | (`, after = '\n)', own = `[ ! -x ${program} ] || ${program} status`;
      const line = s.statusLine?.command;
      if (line === own) delete s.statusLine;
      else if (typeof line === 'string' && line.startsWith(before) && line.endsWith(after)) s.statusLine.command = line.slice(before.length, -after.length);

      if (on) {
        const run = { type: 'command', command: `[ ! -x ${program} ] || ${program} hook`, timeout: 5 }, later = { ...run, async: true };
        const add = (event, hook, matcher) => ((s.hooks ??= {})[event] ??= []).push({ ...(matcher && { matcher }), hooks: [hook] });
        for (const e of ['SessionStart', 'UserPromptSubmit', 'PermissionRequest', 'Stop', 'StopFailure', 'SessionEnd']) add(e, run);
        add('PreToolUse', run, 'AskUserQuestion|ExitPlanMode');
        add('Notification', run, 'elicitation_dialog|elicitation_url_dialog');
        for (const e of ['PostToolUse', 'PostToolUseFailure']) add(e, later);
        const now = s.statusLine?.command;
        if (s.statusLine === undefined) s.statusLine = { type: 'command', command: own };
        // AI Cockpit's line already saves the limits, and Blobkin reads those too.
        else if (typeof now === 'string' && !now.includes('/.ai-cockpit/')) s.statusLine.command = before + now + after;
      }
      const indent = /\n([ \t]+)"/.exec(text)?.[1] ?? '  ';
      return JSON.stringify(s, null, indent) + (/\S$/.test(text) ? '' : '\n');
    }
    """#
}
