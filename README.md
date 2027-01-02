<div align="center">

<img src="docs/icon.png" width="88" alt="">

# Blobkin

**A small Mac friend that works out while your AI works.**

It watches Claude Code and Codex, waves when Claude has a question, cheers when either one is done, and shows your limits as cookies.

[**Download for Mac**](https://github.com/hailq/blobkin/releases/latest) · [Website](https://blobkin.app) · [What it reads](#what-it-reads-and-what-it-doesnt)

Free and open source, for macOS 12 or newer, on Apple silicon and Intel

<img src="docs/pip.webp" width="900" alt="Pip, a mint green blob, next to a coding session. Pip lifts weights while files are edited, runs on a treadmill while commands run, rides a bike during a search, waves when there is a question, cheers when it is done, and then plays with a yo-yo.">

</div>

## Why Pip

- **You can look away.** Pip waves when a Claude session has a question and cheers when any session is done. "Show me" opens that very session in the Claude or Codex app.
- **Your limits are cookies.** Ten cookies are your 5-hour limit, a bar is your week, and Pip says when they come back.
- **It never rewards burning tokens.** Pip gets stronger from long sessions, hats come with the days you spend together, and there are no streaks.
- **It gets out of the way.** Shake the pointer over Pip and it hops aside. Drag it to the edge of the screen, and it only peeks out.
- **Nothing about your sessions leaves your Mac.** No account, no server, no tracking. The app is native and signed, and the download is about 4 MB.

![Blobkin as a blob with a question, a cat lifting weights in the rain, and a robot in the snow](docs/blobkin.png)

## Install

1. Download the `.dmg` from the [latest release](https://github.com/hailq/blobkin/releases/latest).
2. Open it and drag Blobkin into Applications.
3. Start Blobkin and look for the blob in the menu bar.

It is signed and checked by Apple. Unless you switch it off, Blobkin tells you when there is a new version.

To remove it, first right-click its menu bar icon and choose "Remove Claude Helper…", then delete the app.

## With Codex

There is nothing to set up. Start `codex` in a terminal, run `codex exec`, or use the Codex app, and Pip notices by itself. It reads the session files Codex keeps in `~/.codex/sessions`, and never changes anything in `~/.codex`.

- **Sessions:** Pip works out while Codex works, cheers when it is done, and tells you when a task takes long.
- **Limits:** ten cookies are your 5-hour limit, a bar is your week. Codex writes both down while it works, so they are its real numbers.
- **Show me:** opens that very thread in the Codex app. For a session in the terminal, it brings your terminal to the front.
- **Not yet:** Pip can't see when Codex waits for your approval. It thinks Codex is still working.

You can use Codex alone or together with Claude Code. Codex is violet in Pip's window, Claude is pink.

## Everything Pip can do

<details>
<summary>Moods, desktop pet, workouts, weather, stickers, focus timer and more</summary>

- Pip's face shows what is going on: calm, working, needs you, finished, low on cookies, out of cookies.
- Click it for sessions, limits (the 5-hour limit as cookies, the week as a bar) and tokens written this week. Claude is pink, Codex violet.
- Outfits: blob, cat or robot, five colors, a name, and hats that arrive with the days you spend together, never with tokens.
- Weather and air quality where you are, if you let macOS tell Pip, or for a city you type. The scenery follows the real numbers: clouds make it gray, damp air misty, heat orange, frost pale, dirty air brownish, and the wind pushes clouds, rain and leaves. Pip dresses to match: umbrella, scarf, sunglasses, or a mask when the air is unhealthy (US index above 150).
- Long tasks: when one runs for more than 10 minutes, Pip looks at its watch and tells you, and again after half an hour and every hour. It also asks if you want to look when a task has been silent for 10 minutes. Time asleep or waiting for you doesn't count. Choose 10, 20 or 30 minutes, or switch it off, in Settings.
- Sessions on another computer: when the Claude app runs one over SSH, Pip lists it, tells you when it takes long and when it is finished. It can’t hear questions from there.
- Desktop pet, if you let it out: drag it, or right-click for its menu. It tells you when a session needs you or is finished, how long that took, and takes you to that very session in the Claude and Codex apps. After a break it sums up what happened.
  - Click it, and it tells the most useful thing right now: a question, something finished, few cookies left, who is busy, or the weather. Keep clicking for the rest.
  - Double-click it to open the window next to it.
  - Head, tummy, face and hat each get their own reaction, and the blob, the cat and the robot react in their own way.
- Pip in your way? Shake the pointer over it, and it hops to the corner that covers least of your window ("Move Over" in its right-click menu does the same). Drag it to the left or right edge of the screen, or shake it twice, and it hides there and only looks out. It still tells you about finished sessions and low cookies from there, steps out for questions, and comes back with a click or when you drag it out.
- Feed Pip: right-click the desktop pet, choose "Give a Cookie" and drag the cookie to its mouth, or just click it. After three it is full for a while. These cookies are only for fun and never change your limits.
- Surprises: Pip dresses up for New Year, Lunar New Year, Valentine’s Day, Halloween, Christmas, 100 days together and its birthday (the day you met). Pip blows a horn on New Year’s Eve, throws confetti on January 1, and holds a red envelope with a wish on Lunar New Year. A switch in Outfits turns that off. And too many quick clicks make it dizzy.
- Workouts: while a session runs commands, Pip runs on a treadmill. While it edits files, Pip lifts weights, and while it searches, Pip cycles. Every finished session of 10 minutes or more counts as a workout, up to three a day, and makes Pip stronger: soft, toned, strong, mighty. Tokens do not count. Each whole day without a workout costs one again (Pip says so when a build is at stake), and in Outfits you can keep Pip soft.
- Free time: when nothing works, Pip reads, waters a plant, plays with a yo-yo or dances, and late in the evening it dozes off. After a long session it catches its breath with a towel and a drink.
- Mute a project: click the small bell next to a session, and Pip ignores everything from that project: no news, no questions, no workouts. Tokens and cookies still count. "Unmute" is at the bottom of the same page.
- Book of tricks: the little book in the window, or "What Can You Do?" in both menus, lists what Pip can do. Tricks you haven't tried are faded, and "Show me" makes Pip do one. After an update with new tricks, Pip has a present for you. What you have tried stays on this Mac.
- Letters: "Write a Letter…" in both menus, or "Write me" in Settings. Tell Pip what you love, what you miss or what is broken. Once, after about a week, Pip also asks if it is a good blob.
- Sticker album: 32 stickers for moments together, like the first boop, a finished session, a first workout, a rainy day or a day off. An empty place tells you how to fill it. They never depend on tokens, none is ever lost, and the album stays on this Mac.
- Focus timer: right-click the menu bar icon or the desktop pet and choose 15, 25 or 50 minutes. Pip puts on its glasses, the menu bar counts down, and only questions get through. At the end Pip cheers.
- Updates: unless you switch it off, Blobkin looks for a new version once a day and tells you when there is one. It installs only after your click.
- It can send a notification when a session needs you.
- The first time, Pip says hello: a name and a color, then the Claude helper, notifications and opening at login. Nothing is on until you click it, except the switch for updates: it starts on, and counts once you click "Let’s go".

</details>

## What it reads, and what it doesn't

Blobkin works with files on this Mac. It has no account and no server. It goes online for two things: updates, which start switched on and can be switched off, and weather, only if you want it.

- **Updates**: once a day Blobkin asks blobkin.app for the newest version and adds nothing about you or your sessions. GitHub and Cloudflare, who run the site, see what any web request shows: your IP address and the app's version.
- **Weather and air quality**, once you allow your location or pick a city. macOS asks you first, and you can say no.
  - With your location: Apple turns it into the name of the place (rounded to about 1 km), and [Open-Meteo](https://open-meteo.com) gets it rounded to about 10 km. It is looked up again every few hours, in case your Mac travels, and only the last place is kept, on this Mac.
  - With a typed city: Open-Meteo gets the name you type and then the city's position.
  - The air quality data comes from the Copernicus Atmosphere Monitoring Service (CAMS).
- **Updates**, once the welcome is over with that switch on, or when you choose "Check for Updates…": Blobkin reads a small list on its website, which GitHub hosts, and downloads a new version from GitHub. The request names Blobkin and its version, and nothing about you.

Letters are never sent by Blobkin. It opens your mail app or a form on GitHub with your words, and you press Send there. When something is broken it can add the versions of Blobkin and macOS and the kind of Mac. You see that first and can switch it off.

Nothing about your sessions ever leaves the Mac.

<details>
<summary>The Claude helper: what it adds to Claude Code's settings</summary>

Claude Code's own logs do not say when it is waiting for an answer, so Blobkin offers a small helper. It is added only after you say yes, and "Remove Claude Helper…" in the menu of the menu bar icon (right-click) takes it out again.

- It adds hooks and a status line to `~/.claude/settings.json`. Everything else in that file stays as it is, in the same order. If Blobkin cannot read the file it changes nothing.
- A status line you already have keeps working and looks the same.
- It notes the time, session id, project folder name, event, tool name and plan limits in `~/Library/Application Support/Blobkin`. Never prompts, commands, answers or full paths. Notes are cleared after a few days, limits after three weeks.
- It is a separate copy, so Claude Code is not affected when Blobkin is moved or deleted. To remove everything, choose "Remove Claude Helper…" before you delete Blobkin.
- Claude's limits need a session in the terminal now and then. The desktop app does not report them, so Blobkin estimates from your tokens in between.

</details>

<div align="center">

<img src="docs/follow/pip.svg" width="170" alt="Pip lifts a barbell">

### What should Pip train next?

Follow along, and tell Pip what to try.

<a href="https://www.instagram.com/blobkinapp/"><img src="docs/follow/instagram.svg" height="48" alt="Instagram"></a>&nbsp;
<a href="https://www.tiktok.com/@blobkinapp"><img src="docs/follow/tiktok.svg" height="48" alt="TikTok"></a>&nbsp;
<a href="https://www.threads.com/@blobkinapp"><img src="docs/follow/threads.svg" height="48" alt="Threads"></a>

</div>

## Take part

Ideas, bugs and drawings are welcome. [Tell Pip what you think](https://github.com/hailq/blobkin/issues/new/choose), or read [CONTRIBUTING.md](CONTRIBUTING.md) to build it yourself.

If Pip makes you smile, a star helps other people find it.

## License

MIT, see [LICENSE](LICENSE).

Blobkin is an independent project. It is not made or endorsed by Anthropic, OpenAI or Open-Meteo. Claude and Codex are names of their owners' products.
