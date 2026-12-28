# Blobkin

A small menu bar friend for the Mac that watches your Claude Code and Codex sessions. Blobkin is the app, and Pip is the blob who lives in it, until you pick another name or turn it into a cat or a robot.

![Blobkin as a blob, a cat and a robot, in sun, rain and snow](docs/blobkin.png)

## Install

1. Download the `.dmg` from the [latest release](https://github.com/hailq/blobkin/releases/latest). It needs macOS 12 or newer and works on Apple silicon and Intel.
2. Open it and drag Blobkin into Applications.
3. Start Blobkin and look for the blob in the menu bar.

It is signed and checked by Apple. If you allow it, Blobkin tells you when there is a new version.

To remove it, first switch off the Claude helper in Settings, then delete the app.

## What it does

- Pip's face shows what is going on: calm, working, needs you, finished, low on cookies, out of cookies.
- Click it for sessions, limits (the 5-hour limit as cookies, the week as a bar) and tokens written this week. Claude is pink, Codex violet.
- Outfits: blob, cat or robot, five colors, a name, and hats that arrive with the days you spend together, never with tokens.
- Weather and air quality, if you pick a city. The scenery follows the real numbers: clouds make it gray, damp air misty, heat orange, frost pale, dirty air brownish, and the wind pushes clouds, rain and leaves. Pip dresses to match: umbrella, scarf, sunglasses, or a mask when the air is unhealthy (US index above 150).
- Desktop pet, if you let it out: drag it, or right-click for its menu. It tells you when a session needs you or is finished, how long that took, and takes you to that very session in the Claude and Codex apps. After a break it sums up what happened.
  - Click it, and it tells the most useful thing right now: a question, something finished, few cookies left, who is busy, or the weather. Keep clicking for the rest.
  - Double-click it to open the window next to it.
  - Head, tummy, face and hat each get their own reaction, and the blob, the cat and the robot react in their own way.
- Pip in your way? Shake the pointer over it, and it hops to the corner that covers least of your window ("Move Over" in its right-click menu does the same). Drag it to the left or right edge of the screen, or shake it twice, and it hides there and only looks out. It still tells you about finished sessions and low cookies from there, steps out for questions, and comes back with a click or when you drag it out.
- Feed Pip: right-click the desktop pet, choose "Give a Cookie" and drag the cookie to its mouth, or just click it. After three it is full for a while. These cookies are only for fun and never change your limits.
- Surprises: Pip dresses up for New Year, Lunar New Year, Valentine’s Day, Halloween, Christmas, 100 days together and its birthday (the day you met). A switch in Outfits turns that off. And too many quick clicks make it dizzy.
- Workouts: while a session runs commands, Pip runs on a treadmill. While it edits files, Pip lifts weights, and while it searches, Pip cycles. Every finished session of 10 minutes or more counts as a workout, up to three a day, and makes Pip stronger: soft, toned, strong, mighty. Tokens do not count. Each whole day without a workout costs one again (Pip says so when a build is at stake), and in Outfits you can keep Pip soft.
- Free time: when nothing works, Pip reads, waters a plant, plays with a yo-yo or dances, and late in the evening it dozes off. After a long session it catches its breath with a towel and a drink.
- Mute a project: click the small bell next to a session, and Pip ignores everything from that project: no news, no questions, no workouts. Tokens and cookies still count. "Unmute" is at the bottom of the same page.
- Sticker album: 32 stickers for moments together, like the first boop, a finished session, a first workout, a rainy day or a day off. An empty place tells you how to fill it. They never depend on tokens, none is ever lost, and the album stays on this Mac.
- Focus timer: right-click the menu bar icon or the desktop pet and choose 15, 25 or 50 minutes. Pip puts on its glasses, the menu bar counts down, and only questions get through. At the end Pip cheers.
- Updates: if you allow it, Blobkin looks for a new version once a day and tells you when there is one. It installs only after your click.
- It can send a notification when a session needs you.
- The first time, Pip says hello: a name and a color, then the Claude helper, notifications and opening at login. Nothing is on until you click it.

Blobkin works with files on this Mac. It has no account and no server. It goes online for two things, and only after you say so.

- **Weather and air quality**, once you pick a city: [Open-Meteo](https://open-meteo.com) gets the name you type and then the city's position, rounded to about 1 km. Its air quality data comes from the Copernicus Atmosphere Monitoring Service (CAMS).
- **Updates**, once you switch them on or choose "Check for Updates…": Blobkin reads a small list on its website, which GitHub hosts, and downloads a new version from GitHub. The request names Blobkin and its version, and nothing about you.

Nothing about your sessions ever leaves the Mac.

## The Claude helper

Claude Code's own logs do not say when it is waiting for an answer, so Blobkin offers a small helper. It is added only after "Yes, please", or with the switch in Settings, and the same switch takes it out again.

- It adds hooks and a status line to `~/.claude/settings.json`. Everything else in that file stays as it is, in the same order. If Blobkin cannot read the file it changes nothing.
- A status line you already have keeps working and looks the same.
- It notes the time, session id, project folder name, event, tool name and plan limits in `~/Library/Application Support/Blobkin`. Never prompts, commands, answers or full paths. Notes are cleared after a few days, limits after three weeks.
- It is a separate copy, so Claude Code is not affected when Blobkin is moved or deleted. Switch it off before deleting Blobkin to remove everything.
- Claude's limits need a session in the terminal now and then. The desktop app does not report them, so Blobkin estimates from your tokens in between.

## Website

The website is one page, `docs/index.html`, made for GitHub Pages. It has no build step and no trackers, and loads nothing from other sites. After a release, update the version in its two download links and in the line under the download button.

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
    swift run Blobkin --dump          # what Blobkin sees, as JSON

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

## Where the data comes from

| What | Source |
| --- | --- |
| Sessions, tokens | `~/.claude/projects` and `~/.codex/sessions`, last three weeks |
| Codex limits | the same Codex files |
| Questions and Claude limits | `~/Library/Application Support/Blobkin` (Blobkin's helper), or `~/.ai-cockpit` on a Mac with AI Cockpit |

Open-Meteo is free for non-commercial use only. A paid version of Blobkin would need their paid plan.

`Sources/BlobkinCore` reads the data and adds or removes the helper. `Sources/BlobkinNotes` and `Sources/blobkin-helper` are the helper itself. `Sources/Blobkin` is the drawing, the window and the menu bar.

Blobkin is an independent project. It is not made or endorsed by Anthropic, OpenAI or Open-Meteo. Claude and Codex are names of their owners' products.

## License

MIT, see [LICENSE](LICENSE).
