# Building and releasing Blobkin

How to build it, try every mood, and make a release. What Blobkin does is in the [README](README.md).

## Build and try

    scripts/build-app.sh && open build/Blobkin.app
    swift test
    swift run Blobkin --demo wave     # made-up data: happy, focus, wave, cheer, hungry, nap
    defaults delete io.github.hailq.blobkin   # start over with the first run (quit Blobkin before)
    swift run Blobkin --demo cheer --weather snow --air 160 --days 30 -hat wizard -friend cat -pet YES   # weather: sun, cloud, fog, rain, storm, snow, also rain-night; plus --feels 36 --humidity 90 --cover 60 --wind 45 --strength 1
    swift run Blobkin --demo wave -pet YES --watch-pet   # does the desktop pet move and answer a click?
    swift run Blobkin --demo hungry -pet YES --focus 0.1   # a focus timer with 6 seconds left
    swift run Blobkin --demo happy -pet YES --date 2026-10-31   # pretend it is Halloween; --days 366 is the first birthday
    swift run Blobkin --demo wave -pet YES --selfie pet.png --boop 75,105/75,25/75,55,2   # click the pet's head and tummy, double-click its face, and print what it says
    swift run Blobkin --demo happy --first-run -welcome 5 --here ok   # pretend macOS tells the place: ok, no, lost, slow
    swift run Blobkin --demo happy --long -pet YES --selfie pet.png --shoo long   # a task that takes long; also silent, many
    swift run Blobkin --demo happy --present -welcome 9 -pet YES --selfie pet.png --shoo wait/box   # the present after an update; try-edge shows a trick, --tricks boop,shake are known
    swift run Blobkin --demo happy --every-row --look light --selfie settings.png --click 290,20   # Settings with every row; --look dark, --helper on, off or other, --updates on or off
    swift run Blobkin --demo happy --page letter --kind broken --letter "Oops" --selfie letter.png   # a letter: love, wish, broken. The demo prints the address instead of opening it
    swift run Blobkin --demo happy --opinion --days 10 -pet YES --selfie pet.png --shoo wait   # "Am I a good blob?"
    swift run Blobkin --dump          # what Blobkin sees, as JSON

## Where the data comes from

| What | Source |
| --- | --- |
| Sessions, tokens | `~/.claude/projects` and `~/.codex/sessions`, last three weeks |
| Sessions on another computer (SSH) | the Claude app's records in `~/Library/Application Support/Claude/claude-code-sessions`. Not documented by Anthropic, so they may change |
| Codex limits | the same Codex files |
| Questions and Claude limits | `~/Library/Application Support/Blobkin` (Blobkin's helper) |

Open-Meteo is free for non-commercial use only. A paid version of Blobkin would need their paid plan.

`Sources/BlobkinCore` reads the data and adds or removes the helper. `Sources/BlobkinNotes` and `Sources/blobkin-helper` are the helper itself. `Sources/Blobkin` is the drawing, the window and the menu bar.

## Tricks

Everything Pip can do is a case in `Sources/BlobkinCore/Tricks.swift`. A new feature gets one there, with the version it comes with in `since`: after that update Pip brings it as a present, up to three at a time. Give it a picture in `Sources/Blobkin/Tricks.swift`.

## The moving picture

`scripts/movie.sh` draws the film at the top of the README again. It uses the app's own drawings, so run it when Pip changes. The text and the shots are in `Sources/Blobkin/Movie.swift`.

## Website

The website is one page, `docs/index.html`, made for GitHub Pages. It has no build step and no trackers, and loads nothing from other sites. `scripts/screens.sh` takes its pictures of the window again, and the ones for the README and link previews. After a release, update the version in its two download links and in the line under the download button.

## Updates

[Sparkle](https://sparkle-project.org) looks for new versions and installs them. It accepts only an update list and a download signed with the "blobkin" key, which lives in the keychain of the Mac that makes the releases. The public half is in `scripts/build-app.sh`.

Keep a backup of that key in a safe place, never in this repository. This writes it to a file, to move into a password manager and then delete:

    .build/artifacts/sparkle/Sparkle/bin/generate_keys --account blobkin -x blobkin-update-key

## Release for other people

1. Write what is new in `notes/<version>.md`. People see it before they update. Commit it.
2. Run the script below. It also writes the signed list, `docs/appcast.xml`.
3. Publish the installer as a GitHub release named `v<version>`.
4. Commit and push `docs/appcast.xml`. From then on installed copies find the new version.

    scripts/release.sh 0.6 --no-send   # build and sign build/Blobkin-0.6.dmg, to try it
    scripts/release.sh 0.6             # the same, then have Apple check it (notarization)

It needs a "Developer ID Application" certificate in the keychain and one sign-in for Apple's notary service, explained at the top of the script. The name on the certificate is what people see as the developer.
