<p align="center">
  <img src="Assets/logo.png" width="340" alt="NotchUser">
</p>

<h3 align="center">Your MacBook's notch, finally useful. And now it talks back.</h3>

<p align="center">
  A Dynamic Island for your Mac: music, synced lyrics, a file shelf, live activities for your builds and AI agents, and <b>Nusy</b>, a tiny assistant that lives under the camera.<br>
  Native, featherweight, free and open source. No account, no tracking, no subscription.
</p>

<p align="center">
  <a href="../../releases/latest"><img src="https://img.shields.io/github/v/release/Magnumja/NotchUser?style=flat-square&label=version&color=8A5CF6" alt="Latest version"></a>
  <a href="../../releases"><img src="https://img.shields.io/github/downloads/Magnumja/NotchUser/total?style=flat-square&color=EA7A4E" alt="Downloads"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111111?style=flat-square&logo=apple" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-3A7BF0?style=flat-square" alt="Universal binary">
  <img src="https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/Magnumja/NotchUser?style=flat-square&color=2EA043" alt="MIT license"></a>
  <a href="../../stargazers"><img src="https://img.shields.io/github/stars/Magnumja/NotchUser?style=flat-square&color=F5C542" alt="Stars"></a>
</p>

<p align="center">
  <a href="../../releases/latest/download/NotchUser.zip"><b>⬇ Download NotchUser for Mac</b></a>
  &nbsp;·&nbsp;
  <a href="https://notchuserlp.vercel.app">Website</a>
  &nbsp;·&nbsp;
  <a href="README.pt-BR.md">Leia em português</a>
</p>

<p align="center">
  <img src="Assets/screens/hero.png" width="820" alt="NotchUser open under the notch, with a song playing">
</p>

<p align="center">
  <a href="https://notchuserlp.vercel.app/assets/beyond-the-notch.mp4"><img src="Assets/video/beyond-poster.jpg" width="640" alt="Play the film Beyond the Notch"></a>
  <br><sub>🎬 <a href="https://notchuserlp.vercel.app/assets/beyond-the-notch.mp4"><b>Watch <i>Beyond the Notch</i> (45 seconds)</b></a></sub>
</p>

---

## Meet Nusy, the assistant that lives in your notch

**New in 1.11.** The little creature with eyes in your notch now listens and gets things done. No window to open, no app to switch to: say **"Ei, Nusy"**, click it, or hit ✦ in the open notch, and ask the way you'd ask a friend.

> 🗣 "open Spotify and play jazz" · "timer 10 min" · "will it rain tomorrow?" … "and on Saturday?"
>
> 🗣 "remind me to call John at 3 pm" · "what do I have today?" · "tidy my Downloads" … "undo"

<p align="center">
  <img src="Assets/screens/nusy-jazz.gif" width="760" alt="Typing &quot;toca Miles Davis&quot; in the command bar under the notch; Nusy answers &quot;Playing: Blue in Green — Miles Davis&quot; in its bubble">
</p>

The answer shows up in a bubble right under the camera, then gets out of your way.

| Ask Nusy to… | What happens |
| --- | --- |
| 🎵 **Play, pause, skip, open apps** | Spotify, Music and your apps, without touching the mouse |
| ⏱ **Start a timer** | It counts down in the closed notch and chimes when it's up |
| 🌦 **Check the weather** | Today, tomorrow, the weekend, for your city or any other |
| 📅 **Remind you, plan your day** | Reminders and events go straight into macOS's own Reminders and Calendar, and it can move, cancel or check them off |
| 📂 **Find, bring and tidy files** | It shows what it will move before moving it, and **"undo" puts everything back**, keeping anything it couldn't return yet for another try |
| 🔁 **Run your routines** | Save several steps under one name ("focus mode") and run them with a word |
| 🧠 **Handle the rest** | Optional AI for what it doesn't understand on its own: Apple's on-device model, Ollama, or your own key |

**Why Nusy feels different:**

- **It follows the conversation.** "And tomorrow?" works without saying its name again.
- **It learns *your* way of calling it,** and you can teach it in five tries.
- **It never talks over you.** Answers are quiet, in a bubble, never out loud.
- **Private by design.** Listening for its name runs only on your Mac's own speech recognition. No sound is ever recorded or sent, and it stays **off until you turn it on** in **Settings → Nusy**.

## What sets NotchUser apart

- 🤖 **Approve your AI agents from the notch.** Claude Code, Codex and Copilot ask, you allow, deny or answer right there, with risky commands in red and buttons that wake up only after a moment so a stray click can't allow anything.
- 🗣 **A voice assistant that never leaves your Mac.** Nusy hears its name on-device, answers in silence, and does real work: reminders, calendar, files, routines.
- ↩️ **An undo that doesn't give up.** Tidy a folder, change your mind, and everything goes back. If a spot is taken, it keeps that move for the next "undo" instead of losing it.
- 🎯 **Nothing jumps under your cursor.** A new request never moves what you were about to click, and dragging into the notch names exactly where the item will land.
- 🪶 **Featherweight.** About 0.1% CPU and 30–50 MB with music playing, because the animations run inside macOS.
- 🔓 **Free, open source, no account.** Every line is in this repository.

## Why NotchUser

The notch is dead space in the middle of your menu bar. NotchUser turns it into the most useful spot on your screen, and it looks like Apple put it there.

> **In ten seconds:** hover the notch and your music, your files and your AI agents are right there. Say "Ei, Nusy" and ask for a timer, the weather or a reminder. Leave, and it melts back into the bezel.

- **Hover, and it opens.** Cover, progress and controls grow out of the notch and slip back in when you leave.
- **Your AI agents report to it.** Claude Code, Codex and Copilot show what they're doing, you **approve their commands or answer their questions right in the notch**, and when they finish it opens with **what they did**.
- **Your builds too.** `npm`, Xcode, `cargo`, `docker`, `git push`… show up on their own, with a check or a cross when they end.
- **A shelf for everything in transit.** Drop files, links or text on it, drag them out wherever they go.
- **Light enough to forget.** About **0.1% CPU and 30–50 MB** with music playing. The animations run in Core Animation, inside macOS.

## New in 1.14

**1.14.1:** updating is one click from anywhere. When a new version is out, a **purple arrow** shows at the top of the open notch, on every page: click it and the notch downloads it, checks it and reopens. The daily look for updates also keeps time while the Mac sleeps. And more agent commands get a second look before you allow them, like deleting folders or forcing a push.

**Out of the way, when you want it.** Press **–** in the open notch to minimize it: only the camera's black stays, and it comes back when the mouse gets there. Or keep it in sight and have it open **only with a click**. Both are in the notch menu (right click) and in **Settings → General**.

**YouTube Music.** Playing in the browser, it shows up with its cover and controls. And Nusy takes you there: "open YouTube Music" or "play Djavan on YouTube Music" opens the search ready for you to pick the song.

**Also:**

- **Covers that hold still.** Pausing or skipping no longer makes the cover blink, and one cover melts into the next, in all three players.
- **Nothing hides behind the camera.** The wave, the cover, clocks and the mic light keep clear of it at every size.
- **Small notch, honest about it.** At the smallest side pieces there's no room for Nusy, so it leaves the closed notch, and Settings tells you. It still hears and answers.

## New in 1.13

**1.13.1:** "Join the call" never lets a stranger's invitation go ahead of your own meeting. One you haven't answered is shown first, with the sender's address and where it opens, and only your click joins it. Nusy also understands more English: "move tomorrow's meeting to 4 pm", "push the meeting back 30 minutes", "what's 15% of 200".

**Your meetings, one click away.** When an event has a Meet, Zoom, Teams, Webex or FaceTime link, the notice before it comes with a **Join** button, and the closed notch counts down the last 10 minutes. Or just tell Nusy "join the call".

**Nusy looks after your calendar.** "Cancel tomorrow's meeting", "move the dentist to Friday at 9 am", "mark call Ana as done". It shows you the event and asks before changing it, and **Undo** puts it back. Events with guests are left to Calendar, so nobody gets a surprise notice.

**Also:**

- **Pages in your order.** Line up Music, Files, Agents and Shortcuts in **Settings → General**.
- **Legible over any cover.** A bright cover steps back so the text on it stays readable.
- **It understands more of how you talk.** "Schedule a meeting tomorrow from 3 to 4 pm" keeps its end time, and "70 inches in cm", "keep awake for an hour" and "alarm 7:30" do what they say.
- **Sums you can trust.** Thousands and percentages are read right: 200 minus 15% is 170.
- **Fixes** in ZIPs with repeated names, links typed with capitals and lyrics from another version of the song.

## New in 1.12

**Two new players, pick the one you like.** **Studio**, the new default, puts the cover big on the left, with the progress drawn as a waveform you can click or drag to seek. **Cinematic** spreads the cover across the right side, melting into the black with no hard edge, with a big title and an ivory play button. The player you had stays as **Classic**. Choose in **Settings → Appearance → Player layout**: the notch opens to show it, and your music never stops.

<table align="center">
  <tr>
    <td align="center"><img src="Assets/screens/player-studio.png" width="400" alt="The Studio player: big cover on the left, title, artist, a waveform progress bar and the controls"><br><sub><b>Studio</b></sub></td>
    <td align="center"><img src="Assets/screens/player-cinematic.png" width="400" alt="The Cinematic player: big title on the left, the cover fading into the black on the right, a thin progress line and an ivory play button"><br><sub><b>Cinematic</b></sub></td>
  </tr>
</table>

<p align="center">
  <img src="Assets/screens/player-layouts.png" width="720" alt="Settings, Player layout: three cards with a small drawing of Studio, Cinematic and Classic">
</p>

**Also:**

- **Nusy shows its last answer again.** Missed the bubble? "Show the last answer", or Nusy's menu, brings it back for 15 minutes, read again without asking the AI or running anything twice. The result of a sum stands out in big digits.
- **"What can I ask?"** Type **?** in the command bar, or pick it in the notch menu, for three examples that fit what's playing right now.
- **Answer an agent from the keyboard:** ⌃⌥↩ allows and ⌃⌥⌫ denies the request the notch is showing, never another one.
- **Quiet in full screen.** While a movie or a game fills the screen, the notch stays black; hover it and it's all there.
- **A tidier Agents page.** Finished tasks clear themselves in about a minute and a half, the space below shows the plan's next steps, and only a failure waits for you to close it.
- **One rhythm everywhere.** Every movement in the notch follows your Motion setting; Minimal and Reduce Motion turn them into short fades. Switching tabs slides without a blur, and the tab highlight glides along.
- **Easier to read.** Frosted glass behind the text, brighter ✦ and ··· buttons on each side of the camera, Awake, Lock and Note spelled out, long titles that roll by on their own, and links on the shelf named after what they point to.
- **Lighter at rest.** The microphone light now waits for macOS to say something changed instead of asking every second, and it reacts faster.
- **The notch menu opens whole,** below the menu bar, instead of hiding its top behind a scroll arrow.

## Also new in 1.11

Besides [Nusy](#meet-nusy-the-assistant-that-lives-in-your-notch):

- **Your next event in the notch,** about 10 minutes before, and **recently copied** texts and links in the notch menu (off unless you turn it on, only in memory).
- **New Settings,** all black with an aurora behind and living icons. The welcome, the command bar and the quick note have the same look.
- **✦ opens Nusy from the open notch:** the notch closes and the typing bubble grows out of it.
- **Calm by design.** A request from an agent never moves what you were about to click, dragging into the notch tells you exactly where the item lands, and the cover's color stays behind the music.

## New in 1.10.1

**See what your agent is doing.** Claude Code's row shows the action of the moment ("Editing main.swift", "Running the tests"), how many helpers are working, and when it compacts the conversation. When it's waiting for your next message, the notch tells you.

<p align="center">
  <img src="Assets/screens/agents.png" width="720" alt="The notch with a Codex request to allow or deny, Claude Code editing a file with two helpers, and the music">
</p>

**The music dips while an agent waits for you.** When Claude Code, Codex or Copilot asks for approval, Spotify or Music drops to about a third and comes back gently once you answer. Turn it off in **Settings → Agents**.

**Drag to add, pull away to remove.** Drop a link or an app on "Make a shortcut", beside the shelf. To remove one, hold its icon and pull it away.

<p align="center">
  <img src="Assets/screens/drop.png" width="720" alt="An item over the shortcut target, beside the shelf">
</p>

**Also:**

- **A new welcome**, and the agents in a Settings pane of their own.
- **⌘V and the other edit shortcuts** work in text fields.
- **The quick note** opens in the top right corner and no longer covers the notch.
- **Icons for sites that turn apps away too** (LinkedIn, Crunchyroll…).
- **Lighter with the notch open:** a long title rolls three times and rests.
- **Hooks never hold an agent up:** an update that takes more than 1.5 s is skipped.

## New in 1.10

<p align="center">
  <img src="Assets/screens/favorites.png" width="720" alt="The music with favorites and quick buttons below">
</p>

- **Your sites and apps in the notch.** Up to 8 favorites as glossy icons that tilt toward the mouse and glow in their own color. They're bigger on a page of their own and compact when everything is stacked.
- **Quick buttons.** Keep the Mac awake (until you stop it, or 1, 2 or 4 hours from the menu), lock the screen, a quick note, and up to 6 of your own Shortcuts.
- **AirDrop from the shelf.** One button sends what's on it.
- **A tidier menu**, and a timer with "Other…" and "Again".

<details>
<summary><b>New in earlier versions (1.6 to 1.9)</b></summary>

### New in 1.9

- **See what the agent is doing.** Click a running Claude Code activity and the notch shows its plan: what's done, the step it's on, and what's left. The row itself reads "2/5 · Running the tests".
- **A timer of its own.** Right-click the notch → Timer, or `notch timer 25m "Tea"`. It counts down in the closed notch, survives sleep and a restart, and chimes when it's up. No other app needed.
- **Battery and charger notes.** A short note when the charger goes in or out, at 20% and 10%, and when it's full. Nothing is polled.
- **Open it from the keyboard.** Turn on ⌃⌥N in the add-ons to open and close the notch without the mouse.
- **Lighter still.** A paused Spotify or Music is no longer asked for news every two seconds.

### New in 1.8

- **Make it yours.** Album, pure black or a slow Aurora behind the notch. A highlight color that follows the album or stays the one you pick. Choose what the closed notch shows on each side (cover, waves, clock) and how round its corners are.
- **Light that means something.** An amber glow while something waits for you, and a light that runs around the notch when it finishes.
- **Safer approvals.** Each request gets its own answer, buttons wake up after a moment so a stray click can't allow anything, risky commands turn red, and long commands roll by so you can read them.
- **Faster approvals.** ⌃⌥↩ allows and ⌃⌥⌫ denies. Always allow an exact command in a folder, and remove it whenever you like.
- **One-click updates.** A purple arrow at the top of the open notch when a new version is out: the notch downloads it, checks it and reopens. With Homebrew, it points you to `brew upgrade`.
- **Agents that keep working.** Connections survive moving the app, **Check agents** tests and repairs them, and private mode keeps your prompts off the screen.
- **More builds found.** Your own `build.sh`, `swiftc`, `tsc`, `vite build`, `jest`, `dotnet`, `flutter` and more. `notch run` shows why a command failed.

### New in 1.7

When Claude Code or Codex finishes, the notch opens with its logo, what you asked and a short summary of what it did. One click takes you back to the app.

**1.7.1:** the notch tells you when a new version is out, so you never miss an update. Also installable with Homebrew.

### New in 1.6

| | |
| --- | --- |
| 🤖 **AI agents in the notch** | Claude Code, Codex and Copilot: working, waiting for you, finished. Allow or deny a command, or pick an answer to a question, while the music keeps playing. One click to connect each one. |
| 🔨 **Live activities** | Builds, tests, installs and deploys appear by themselves, wherever they were started. `notch run <command>` follows anything else. |
| 🎤 **Synced lyrics** | A lyrics button in the player: the words scroll beside it, the line being sung lit up, the album's color behind. Optional, and also in the closed notch if you want it. |
| 🔊 **Volume and pages** | A volume slider that opens under the mouse. When the notch fills up, music, shelf and activities turn into pages with dots. |
| ✨ **Motion** | The notch oozes out of the bezel and back in. Pick Minimal, Calm, Fluid or Lively, the speed, and the size. |
| 🧰 **More add-ons** | Gestures for volume and songs, mic indicator and global mute (⌃⌥M), pause when the lid is lowered, haptic pulses, a glow at the screen edges, quick actions on the shelf. |

</details>

## Three styles

<p align="center">
  <img src="Assets/screens/styles.png" width="900" alt="The three styles side by side: Basic, Elevated and Glass">
</p>

**Basic** is pure black, like part of the hardware. **Elevated** adds depth, a glow in the album's color and a cover that tilts toward the mouse. **Glass** is Apple's Liquid Glass (macOS 26+) with waves that follow the music.

<p align="center">
  <img src="Assets/screens/make-it-yours.gif" width="640" alt="Changing the notch's background and style">
</p>

## Everything it does

**Music:** Spotify, Apple Music and anything playing in the browser. Scrubbable progress, controls, volume, synced lyrics, switching between sources.

**Shelf:** files, links and text with thumbnails, multi-select drag out, AirDrop, and quick actions (convert to JPEG/PNG, half size, text from an image, compress a video, ZIP).

<p align="center">
  <img src="Assets/screens/shelf.gif" width="640" alt="Dragging a file into the notch shelf and out into another folder">
</p>

**AI agents and dev work:** Claude Code, Codex (app and CLI) and Copilot (VS Code and CLI) connect from **Settings → Agents**. Builds are detected automatically. From the Terminal:

```bash
notch run npm test              # follow any command until it ends
notch notify "Deploy ok"        # a short message
notch timer 25m "Tea"           # a countdown in the notch
notch progress build 40         # your own activity, with progress
```

<p align="center">
  <img src="Assets/screens/agents-demo.gif" width="640" alt="Answering a question and allowing a command right in the notch">
</p>

<p align="center">
  <img src="Assets/screens/plan.png" width="720" alt="The agent's plan in the notch: steps done, the current one and what's left">
</p>

**Optional add-ons** (off until you turn them on): copy text from the screen (⌘⇧2), camera mirror, Bluetooth headphones in high quality, gestures on the notch, mic indicator and mute, pause on lid close, synced lyrics.

**And also:** a pill on external displays, English / Português / Español, and a welcome tour that sets everything up in one go.

<p align="center">
  <img src="Assets/screens/closed.png" width="820" alt="The closed notch showing the album cover and bars in the album's color">
</p>

## Install

**With Homebrew** (recommended, updates with `brew upgrade`):

```bash
brew install --cask magnumja/tap/notchuser
```

**Or by hand:**

1. Download **[NotchUser.zip](../../releases/latest/download/NotchUser.zip)**, unzip it, and drag **NotchUser.app** to **Applications**.
2. It isn't signed with a paid Apple account, so the first time: **right-click the app → Open → Open** (or **System Settings → Privacy & Security → Open Anyway**). If macOS says it's "damaged":
   ```bash
   xattr -dr com.apple.quarantine /Applications/NotchUser.app
   ```
3. The welcome tour does the rest.

Requires **macOS 14 Sonoma or later**, Apple Silicon or Intel.

## Privacy

- **No account, no analytics, no tracking.**
- Network requests: the Spotify cover art (from Spotify); once a day, the latest version number from GitHub, to tell you when an update is out (turn it off in **Settings → General**), and the new version itself from GitHub if you click to install it; and, only if you turn lyrics on and open them, the song's title, artist and length to [LRCLIB](https://lrclib.net), a free lyrics database.
- Sites you add to the notch: their icon, fetched once from the site itself and kept on your Mac. Only when a site turns the app away (LinkedIn, Crunchyroll…) is just its name sent to Google's or DuckDuckGo's icon service.
- Agents and activities stay on your Mac: they talk to the notch through local files. Connecting an agent only adds NotchUser's hooks to its settings, after a backup. Private mode keeps your prompts and the agents' answers out of the notch.
- Recently copied (off unless you turn it on) keeps the last 10 texts and links only in memory, never on disk, and skips what password managers mark as secret. Your next event is read from macOS's Calendar on your Mac.
- Spotify: only if you connect your own Spotify app in Settings → Add-ons, liking, shuffle and repeat go through Spotify's Web API, and only to Spotify's own hosts.
- Nusy: listening for "Ei, Nusy" uses only on-device recognition, and no sound is ever recorded or sent. Only when you ask about the weather does the city's name go to [Open-Meteo](https://open-meteo.com). Reminders and events stay in macOS. The optional AI sends your request only to what you set up (Ollama on your Mac, or your own Anthropic, OpenAI or DeepSeek key, kept sealed to this Mac).
- Text recognition runs on your Mac and the image is deleted right away. Every permission is asked only by the feature that needs it.

## Performance

| With music playing | Notch closed | Notch open |
| --- | --- | --- |
| CPU | ~0.1% | only what's on screen updates |
| Memory | 30–50 MB | — |

The bars, waves and spinners are played by Core Animation, lyrics wait for the next line instead of ticking, and the mouse is checked 4 times a second when it's far from the notch.

## Also for Linux and Windows

- **Ubuntu and other GNOME distros:** [NotchUser-Linux](https://github.com/Magnumja/NotchUser-Linux)
- **Windows 10/11:** [NotchUser-Windows](https://github.com/Magnumja/NotchUser-Windows)

## Build from source

Only the Xcode Command Line Tools are needed (`xcode-select --install`).

```bash
zsh build.sh            # build, install into /Applications and open
zsh build.sh release    # build dist/NotchUser.zip
```

The app is the Swift files at the top of the repository, most of it in `main.swift`; `helper.m` reads the system's Now Playing, and `Tools/notch` is the Terminal command.

**About browser music:** since macOS 15.4 only Apple's apps may read "Now Playing". Like other notch apps, NotchUser does it through a small helper loaded by Apple's `/usr/bin/perl`. It changes no system setting, but Apple could close the path in an update; Spotify and Apple Music would keep working.

## FAQ

**Is it safe? Why does macOS warn me the first time?**
NotchUser is open source and every release is built from this repository. The warning appears because the app isn't notarized with a paid Apple developer account, not because of anything in the app. You can read every line here, or build it yourself.

**My Mac doesn't have a notch.**
It works on any Mac with macOS 14 or later: without a notch, NotchUser shows as a small pill at the top of the screen, and the same goes for external displays.

**Does it cost anything?**
No. No paid tier, no account, no ads. If it helps you, you can [sponsor the project](https://github.com/sponsors/Magnumja) or just leave a star.

**Which AI agents work?**
Claude Code (app and CLI), Codex (app and CLI) and GitHub Copilot (VS Code and CLI). Connect them in **Settings → Agents**; nothing is sent anywhere, they talk to the notch through local files.

## Contributing

Issues and pull requests are welcome: bugs, ideas, translations. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

If NotchUser made your notch useful, **a ⭐ helps other people find it**, and telling a friend helps even more.

## License

[MIT](LICENSE). Use it, change it, share it.
