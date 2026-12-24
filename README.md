# Pip

A small menu bar friend for the Mac that watches your Claude Code and Codex sessions. "Pip" is a working name.

- Pip's face shows what is going on: calm, working, needs you, finished, low on cookies, out of cookies.
- Click it for sessions, limits (the 5-hour limit as cookies, the week as a bar) and tokens written this week.
- It can send a notification when a session needs you.
- The first time, Pip says hello: a name and a color, then the Claude helper, notifications and opening at login. Nothing is on until you click it.

Pip works with files on this Mac. It has no account, no server and no network code.

## The Claude helper

Claude Code's own logs do not say when it is waiting for an answer, so Pip offers a small helper. It is added only after "Yes, please", or with the switch in Settings, and the same switch takes it out again.

- It adds hooks and a status line to `~/.claude/settings.json`. Everything else in that file stays as it is, in the same order. If Pip cannot read the file it changes nothing.
- A status line you already have keeps working and looks the same.
- It notes the time, session id, project folder name, event, tool name and plan limits in `~/Library/Application Support/Pip`. Never prompts, commands, answers or full paths. Notes are cleared after a few days, limits after three weeks.
- It is a separate copy, so Claude Code is not affected when Pip is moved or deleted. Switch it off before deleting Pip to remove everything.
- Claude's limits need a session in the terminal now and then. The desktop app does not report them, so Pip estimates from your tokens in between.

## Build and try

    scripts/build-app.sh && open build/Pip.app
    swift test
    swift run Pip --demo wave     # made-up data: happy, focus, wave, cheer, hungry, nap
    defaults delete app.pip.menubar   # start over with the first run (quit Pip before)
    swift run Pip --dump          # what Pip sees, as JSON

## Where the data comes from

| What | Source |
| --- | --- |
| Sessions, tokens | `~/.claude/projects` and `~/.codex/sessions`, last three weeks |
| Codex limits | the same Codex files |
| Questions and Claude limits | `~/Library/Application Support/Pip` (Pip's helper), or `~/.ai-cockpit` on a Mac with AI Cockpit |

## Before other people can use it

- Weather, outfits and the desktop pet from the prototype.
- A final name, a Developer ID signature and notarization.

`Sources/PipCore` reads the data and adds or removes the helper. `Sources/PipNotes` and `Sources/pip-helper` are the helper itself. `Sources/Pip` is the drawing, the window and the menu bar.

## License

MIT, see [LICENSE](LICENSE).
