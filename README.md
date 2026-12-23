# Pip

A small menu bar friend for the Mac that watches your Claude Code and Codex sessions. "Pip" is a working name.

- Pip's face shows what is going on: calm, working, needs you, finished, low on cookies, out of cookies.
- Click it for sessions, limits (the 5-hour limit as cookies, the week as a bar) and tokens written this week.
- It can send a notification when a session needs you.

Pip only reads files on this Mac. It has no account, no server and no network code.

## Build and try

    scripts/build-app.sh && open build/Pip.app
    swift test
    swift run Pip --demo wave     # made-up data: happy, focus, wave, cheer, hungry, nap
    swift run Pip --dump          # what Pip sees, as JSON

## Where the data comes from

| What | Source |
| --- | --- |
| Sessions, tokens | `~/.claude/projects` and `~/.codex/sessions`, last three weeks |
| Codex limits | the same Codex files |
| Questions and Claude limits | `~/.ai-cockpit` (written by AI Cockpit's helper) |

## Before other people can use it

- Its own Claude Code helper, added only with permission and easy to remove. Without it Pip shows no questions and no Claude limits.
- First run, weather, outfits and the desktop pet from the prototype.
- A final name, a Developer ID signature and notarization.

`Sources/PipCore` reads the data and has the tests. `Sources/Pip` is the drawing, the window and the menu bar.
