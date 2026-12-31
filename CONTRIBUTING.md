# Taking part

Thank you for looking after Pip!

## Report a bug or share an idea

Use the [forms](https://github.com/hailq/blobkin/issues/new/choose). Please leave out project names and anything private. Blobkin never needs your prompts or logs.

## Change something

You need a Mac with Xcode 15.3 or newer.

    scripts/build-app.sh && open build/Blobkin.app
    swift test

`swift run Blobkin --demo wave` shows Pip with made-up data, and [DEVELOPING.md](DEVELOPING.md) has many more ways to try it.

For anything bigger than a small fix, open an issue first, so nobody works for nothing.

## Good first things

- A new hat: `Sources/Blobkin/Outfits.swift`. Hats are drawn with short SVG paths.
- Something for Pip to do in its free time: `Sources/Blobkin/FreeTime.swift`.
- Better words. Pip is short, kind and never pushy.

## What Blobkin stays

- **Tokens never earn anything.** Rewards come from moments, long sessions and days together. No streaks, no guilt.
- **Nothing about your sessions leaves the Mac.** It goes online only for updates, which can be switched off, and for weather, if the person wants it.
- **It never gets in the way of Claude Code or Codex.** The helper always exits cleanly and can be taken out from the menu.
- It runs on macOS 12.
