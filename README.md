<p align="center">
  <img src="assets/icon.png" width="80" alt="ASMO logo" />
</p>

<h1 align="center">ASMO · 逐日</h1>

<p align="center">
  Write your day down. Your phone and agents keep up.<br/>
  A planner for macOS written like a document, synced both ways with Apple Calendar and Reminders,<br/>
  that Claude Code, Codex and any MCP app can use. Free, open source, no account.
</p>

<p align="center">
  <a href="README.zh.md">中文文档</a> · <a href="https://asmo.entropinia.com/">Website</a> · <a href="https://github.com/realAllenSong/ASMO/releases/latest">Download</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0-blue.svg" alt="AGPL-3.0 License" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2015%2B-brightgreen" alt="Platform: macOS 15 or later" />
  <a href="https://github.com/realAllenSong/ASMO/releases/latest"><img src="https://img.shields.io/github/v/release/realAllenSong/ASMO?color=orange" alt="Latest release" /></a>
  <a href="https://github.com/realAllenSong/ASMO/releases"><img src="https://img.shields.io/github/downloads/realAllenSong/ASMO/total?color=blue" alt="Downloads" /></a>
  <a href="https://www.opensourcealternatives.to"><img src="https://www.opensourcealternatives.to/badge-osa.svg" alt="As seen on Open Source Alternatives" height="20" /></a>
</p>

<p align="center">
  <img src="assets/demo.gif" width="800" alt="An agent conversation on the left; on the right ASMO's document updates as the agent adds a run, a call and a page of questions" />
  <br/><sub>The conversation panel is drawn for this clip; the app frames are real snapshots of ASMO taken as the same commands ran, with made-up items.</sub>
</p>

---

ASMO is one long page of days, laid out like a journal: the date in the margin, the day beside it. Every line you write is an item. A line with a time becomes an event in Apple Calendar, any other line a reminder, and through iCloud they are on your iPhone and watch. Check one off there and the page follows.

Agents work on the same page. Claude Code and Codex use the `asmo` command, other apps its MCP server: they read a day, add and move items, and write notes in Markdown, and `asmo undo` takes any of it back. The app itself runs no language model.

<p align="center">
  <img src="assets/document.png" width="800" alt="ASMO's document: today's items with times and repeat tags, a finished one struck through, then a page of notes with a checklist and a diagram, and the next days below; a month contents sidebar on the left" />
  <br/><sub>The document, with made-up items.</sub>
</p>

**Contents:** [The details](#the-details) · [What's new](#whats-new-in-2182) · [Features](#features) · [Compared with other planners](#compared-with-other-planners) · [What it leaves out](#what-it-leaves-out) · [Install](#install) · [Use it from an agent](#use-it-from-an-agent) · [Privacy](#privacy) · [FAQ](#faq) · [Troubleshooting](#troubleshooting)

## The details

You open a planner every day, so small mistakes add up. These are the ones ASMO takes care of.

**When you write**

- **It knows which nine thirty you mean.** "9:30-10 read" written at seven in the evening goes in at 21:30; at eight in the morning it means 9:30. "2-3pm", "2-3点" and "二到三点" are read anywhere in the line, and "buy 3 apples" is not a time. The [tests](Tests/TimeRangeFormsTests.swift) hold 85 lines like these.
- **Only a time can move a line.** Timed lines stand first, in order. The rest stay where you put them, in your words, and ⌘Z undoes like in any editor.
- **Chinese input is left alone.** While you are still choosing characters, the page puts off its redraws and an agent's change waits its turn.

**On your phone**

- **The phone shows each thing once.** A to-do you didn't get to moves on to today and takes its reminder with it. An appointment whose time has passed stays on its day.
- **Reminders understands you too.** Type "2-3pm lunch with Mei" into the 逐日 list on the phone and it arrives as an event from 14:00 to 15:00. A tick made there counts here, even if the day has turned over in between.
- **It removes only what it wrote.** ASMO keeps to a calendar and a list of its own, so a fresh install can't empty the ones you have.

**With family and agents**

- **Birthdays start where the person lives.** A birthday in China on the 22nd shows up in New York at 11:00 on the 21st, the moment the day begins there. Chinese lunar birthdays come back on the right date each year.
- **One note, several hands.** When you and an agent change the same note, the [lines are joined](ASMO/Domain/TextMerge.swift) and both are kept, yours first.
- **Private notes ask first.** An agent that asks ASMO for a private note needs your yes, which lasts half an hour, and search hides those lines from it. (An agent allowed to open the folder itself can still read the file.)

**When something goes wrong**

- **Agents can be undone.** `asmo undo` takes back the last change, then the one before it, up to a hundred, until ASMO restarts.
- **A bad update undoes itself.** After Restart to Update, the new version has 90 seconds to open properly. If it doesn't, the old one comes back by itself and that version isn't offered again.
- **A new Mac picks up where you were.** Your days are backed up beside your notes about half a minute after a change. Choose that folder on a new Mac, or your private GitHub repository, and they are back.

## What's new in 2.18.6

- **Agents can't take it down:** ASMO keeps running when an agent's command is cut off before its answer.
- **Both sides of a note:** changed somewhere else at the moment ASMO saves it, a note keeps both, and the open note shows the change at once.
- **Diagrams you can read:** Gantt charts, timelines and journeys are drawn up to twice as large.
- **Calendar events come back:** one button in Settings brings back every event you took off ASMO and the first choice of calendars. What you wrote stays as it is.
- **The page holds still:** it no longer slides down while you write, even with events that last several days in your calendar.
- **Times wait for you:** a time is read when you leave the line, never while you are still writing it.
- **The free half of the day:** "8:00-10:00" on a day whose morning is taken goes in at 20:00.
- **One key takes it back:** ⌫ after a time removes it, and ⌘Z brings back the words you typed.
- **A bullet on every empty day:** click and write.
- **Install with one double-click:** ASMO moves itself to Applications and opens. Nothing to drag.
- **A new welcome:** your language first, then new or returning. New: calendars connected in place, and an example page you can edit.
- **Coming back:** pick where your backup is (Obsidian vault, any folder, GitHub) and everything returns, one backup per Mac.
- **One look, the dark one:** diagrams and drawings included.

Earlier versions: [CHANGELOG](CHANGELOG.md) · [Releases](https://github.com/realAllenSong/ASMO/releases)

## Features

**Days**

- **One page:** today first, and it runs on as you scroll, past and future. A sidebar lists the months, two years ahead included.
- **Long-term goals:** your goals and their steps above today's list, folded to one line or open in columns, edited in place.
- **Repeats:** a button makes a line daily, weekdays, weekly or monthly. Skip one day without stopping the rest.
- **Important dates:** birthdays, anniversaries and holidays every year, Gregorian or Chinese lunar, each in its own time zone, with an alert in Apple Calendar.
- **Subtasks and formatting:** Tab nests a line under the one above. Bold, colours, checkboxes, links, pictures, tables and mermaid diagrams on any day.

**Calendar, Reminders and the phone**

- **Both ways:** from today on, items with a time are events and the rest are reminders. What you change, delete or add there comes back.
- **Repeats on the phone:** written a week ahead, one for each day, so checking one off marks that day done.

**Notes**

- **A folder of Markdown files:** an Obsidian vault works as it is, and both apps can edit it. `[[links]]`, tables edited in the cell, callouts, code, footnotes, formulas (KaTeX) and mermaid, all drawn on your Mac.
- **Joined to your days:** type `#` in a line to link it to a note, or make a new one. A `[[note]]` in a day opens in a small window right there.
- **Drawings:** Excalidraw is built in and saves the way Obsidian's plugin does.
- **Search:** ⌘P finds a note, a line in any note, or a to-do on any day. A search over 800 notes takes about 10 ms.
- **Import:** Notion, Apple Notes and Evernote exports become Markdown, with their pictures; nothing in the other app changes. Logseq, Bear, Typora and iA Writer folders open directly.
- **Git:** a folder that is a repository is pulled every ten minutes and pushed two minutes after you write. A pull that would conflict is called off, so no note is left half merged.

**Agents**

- **Set up by the app:** the `asmo` command, a skill for Claude Code and Codex, and an MCP server with 36 tools for the Claude desktop app.
- **Live:** what an agent writes appears in the page or note you have open.
- **A tab for their work (⌘3):** who is at work, what each session left for you, and a button that opens that very session. Your days stay yours.

**The app**

- **Small and native:** Swift, about 9 MB to download and 17 MB installed.
- **English and Chinese:** the interface follows your Mac, or pick one in Settings. What you write is never translated.
- **Quiet updates:** downloaded in the background, checked against the published SHA-256 and the developer's signature, installed when you choose or when you quit.

<p align="center">
  <img src="assets/notes-home.png" width="800" alt="The notes' home page in ASMO: a search box for notes and days, cards of the notes to go on with, a few lines from older notes to read again, and every folder with its notes" />
  <br/><sub>The notes' home page: what to go on with, a few lines from before, every folder at a glance.</sub>
</p>

<p align="center">
  <img src="assets/notes.png" width="800" alt="A note open in ASMO: its contents beside the text, a callout, a table drawn as a table, an inline formula and a formula block, and a mermaid diagram" />
  <br/><sub>A note: tables, callouts, formulas and diagrams drawn in place, all of it plain Markdown that Obsidian opens too.</sub>
</p>

## Compared with other planners

| | ASMO | NotePlan | Things 3 | Todoist |
| --- | --- | --- | --- | --- |
| Price | Free | $12 a month or $99 a year | $49.99 once for the Mac | Free plan; Pro from $5 a month |
| Source code | Open, AGPL-3.0 | Closed | Closed | Closed |
| Calendar and Reminders | Every to-do, both ways: timed lines are events, the rest are reminders | Time blocks become events with Create Events; tasks you send to Reminders sync both ways | Shows your events; to-dos are not sent to Calendar | Connects to Google or Outlook Calendar |
| Coding agents | A command line and an MCP server on your Mac, set up by the app | An MCP server on your Mac, plus a remote one | An MCP server on your Mac (beta), plus a cloud one that adds to-dos | An MCP server at Todoist, plus a command line |
| On the phone | In Apple's Calendar and Reminders; no app of its own | iPhone and iPad apps, and the web | iPhone, iPad and Watch apps, sold separately | Apps for iPhone, Android and more |

Checked on 24 December 2026 on each product's own pages. NotePlan: [price](https://noteplan.co/pricing), [reminders](https://help.noteplan.co/article/282-reminder-task-sync), [events](https://help.noteplan.co/article/217-sync-timeblocks-with-your-calendar), [MCP](https://help.noteplan.co/article/277-how-to-install-the-noteplan-mcp-server). Things: [price and apps](https://apps.apple.com/us/app/things-3/id904280696?mt=12), [calendar](https://culturedcode.com/things/support/articles/2803583/), [MCP](https://culturedcode.com/things/support/articles/8842121/). Todoist: [price](https://www.todoist.com/pricing), [calendar](https://www.todoist.com/help/articles/use-the-calendar-integration-rCqwLCt3G), [MCP](https://www.todoist.com/help/todoist/todoist-and-ai/use-todoist-in-claude-code-b1USJ4HB3), [apps](https://www.todoist.com/downloads).

Pick **NotePlan** or **Things** if you want a full app on the iPhone or iPad, **NotePlan** if you plan by dragging blocks on a timeline or by week and month, and **Todoist** if you also use Windows or Android. More comparisons are in the [guides](https://asmo.entropinia.com/guides/).

## What it leaves out

- An iPhone app to download. On the phone you use Apple's Calendar and Reminders.
- Windows, Android, Intel Macs, and macOS before 15.
- Shared lists for a team, and time tracking.
- Dragging blocks on a timeline, and weekly or monthly notes.
- A light theme.

## Install

You need a Mac with Apple silicon and macOS 15 or later.

With Homebrew:

```sh
brew install --cask realallensong/tap/asmo
```

(If Homebrew says the tap isn't trusted, run `brew trust realallensong/tap` once, then the line above.) Homebrew installs the same notarized app; it updates itself from then on.

Or by hand:

1. Download `ASMO-v….dmg` from the [website](https://asmo.entropinia.com/) (ModelScope in mainland China, dl.entropinia.com elsewhere) or [Releases](https://github.com/realAllenSong/ASMO/releases/latest). It is signed with a Developer ID and notarized by Apple.
2. Open it and double-click **ASMO**: it moves itself to Applications and opens. That's all.

When it opens, ASMO connects the assistants on your Mac by itself: it puts the `asmo` command in `~/.local/bin`, gives Claude Code and Codex the skill (when they are installed), and registers its MCP server with the Claude desktop app (when it is installed; restart that app once to load it). **Settings ▸ AI assistants** shows what is connected.

## Updates

ASMO checks for a new version shortly after it opens and every four hours, from our mirrors in mainland China (ModelScope, then dl.entropinia.com) and from GitHub Releases elsewhere (each the other's fallback). A newer version is downloaded in the background and checked: the same SHA-256 as published, and signed by the same developer. Then **重启以更新** (Restart to Update) appears at the top right; click it to restart into the new version now, or just keep working and it is installed when you quit. **Settings ▸ Updates** has **Check for Updates**. Your data stays in `~/Library/Application Support/ASMO` and is not touched by an update.

### Build from source

With Xcode 26:

```bash
git clone https://github.com/realAllenSong/ASMO.git
cd ASMO
script/install.sh      # builds, replaces /Applications/ASMO.app, installs asmo, the skill and the MCP entry
```

`script/release.sh` builds the signed, notarized disk image and zip (it needs a Developer ID certificate and a notarytool profile); once the release is published, `script/update-cask.sh <version>` points the Homebrew cask at it. An iPhone app builds from the same source (`script/install-iphone.sh`, with your own Apple developer team), but the agent features are Mac-only for now. Until the phone app syncs directly, use Calendar and Reminders on the phone.

## Use it from an agent

After installing, open a new Claude Code or Codex session anywhere and say what you want:

> I'm running from 9 to 10 tonight, and tomorrow at 3 I have a call with Li about the lease. Put the lease questions on tomorrow's page as a checklist.

The agent finds the `asmo` skill, reads the days involved, and writes the changes. You can also run the command yourself:

```bash
asmo today                                   # tasks with subtasks, routines, dates and the page
asmo add "Call Li about the lease" --day tomorrow --time 15:00 --end 15:30
asmo set 3f9a --time 16:00                   # ids can be shortened to 4+ characters
asmo done 3f9a
asmo list today +7 --open                    # what is still open this week
asmo routine add "Pay rent" --on monthly:1   # daily, weekdays, mon,thu, monthly…
asmo mirror                                  # sync with Calendar and Reminders now
asmo undo
```

Several items at once, with subtasks, as JSON on stdin:

```bash
asmo add --json --day today <<'EOF'
[{"title": "Ship the release", "time": "10:00", "end": "12:00",
  "subtasks": [{"title": "Run the tests"}, {"title": "Write the notes"}]},
 {"title": "Gym", "time": "18:30"}]
EOF
```

A day's page, in Markdown:

````bash
asmo page write today <<'MD'
## Release plan

Shipping **v1.0** today.

```mermaid
graph LR
  Tests --> Changelog --> Tag --> Ship
```

| Step | Owner |
| --- | --- |
| Tests | Mei |

![mock-up](~/Desktop/mock.png)
MD
asmo page today                # the page as blocks b1, b2, … each with its Markdown
asmo page set today b2 <<< "Shipping **v1.0** on Monday."
asmo attach ~/Desktop/photo.jpg --day today --caption "whiteboard"
````

Notes work the same way:

```bash
asmo notes                                   # every note, by path
asmo note 'Launch plan'                      # its Markdown
asmo note write Ideas --append <<< "- A new idea"
asmo note search pricing
```

`asmo help` lists everything, including routines and important dates.

### MCP

`asmo mcp` is an MCP server on stdin and stdout with the same abilities as tools (`day`, `add_tasks`, `update_task`, `write_page`, `undo` and others). ASMO registers it with the Claude desktop app by itself; for any other MCP client, add:

```json
{ "mcpServers": { "asmo": { "command": "/Users/you/.local/bin/asmo", "args": ["mcp"] } } }
```

### The Agents view

What agents are doing has a tab of its own (⌘3). It opens with one sentence of who is at work; each session shows what you last said there, what it left for you, and a button that opens that very session. ASMO reads Claude Code's and Codex's own session files on your Mac, and nothing is ever sent to an agent. To show another source or hide the sessions, see [The Agents view](reference/agents-view.md).

## System requirements

- A Mac with Apple silicon (M1 or later) and macOS 15 Sequoia or later. About 17 MB on disk.
- To have your items on the iPhone: Calendar and Reminders turned on for iCloud, on the Mac and the phone. Without iCloud, everything still works on the Mac.
- For agents: Claude Code, Codex or the Claude desktop app, if you want them to plan with you. ASMO itself needs no account and runs no model.
- To build it yourself: Xcode 26.

## How it works

- The app listens on a Unix socket in `~/Library/Application Support/ASMO`. `asmo` sends one JSON request and prints the JSON answer; if the app isn't running, it is started in the background first.
- The app is the only writer of its data, so nothing is changed behind its back and open windows stay current.
- Pages are stored as the same rich text the editor produces, so what an agent writes stays editable by hand. A diagram's source is kept inside its picture, so the page reads back as Markdown.
- If you build the app under your own bundle identifier, tell the command with `ASMO_BUNDLE_ID=com.you.asmo`.

## Privacy

ASMO has no server of its own, and your days are a local file. The app goes online for the update check (GitHub Releases and our mirrors dl.entropinia.com and modelscope.cn; the mirror also tells it which country the network is in, to pick the nearest download), for the preview and pictures when you paste a link or part of a web page, and, if your notes folder is a Git repository, for syncing with your own remote. Calendar and Reminders sync goes through macOS (EventKit) to whatever account holds the 逐日 calendar and list, normally your iCloud; you can turn it off with `asmo mirror off`. Pictures referenced by URL in a page are downloaded by the `asmo` command on your Mac. Whatever your agent sends to its own provider is between you and that agent; ASMO only receives the commands.

## FAQ

**Can I keep using Obsidian?** Yes. Point ASMO at your vault and both apps edit the same Markdown files. Drawings open on both sides.

**Does the app use AI?** No. The agent you already use does the understanding, and ASMO stores what it is told. Lines you write by hand are read by date and time rules.

**Is there an iPhone app?** Not one you can download. Your items are in Apple's Calendar and Reminders on the phone, and changes made there come back.

**Is it really free?** Yes, under the AGPL-3.0, with no account, subscription or usage limit. Using the code in a closed-source product needs a [commercial licence](#license).

## Troubleshooting

### Something I added on the phone never shows up

Only what goes into the 逐日 list and calendar comes in. A reminder or event made without choosing a list goes to your default one, so make 逐日 the default:
- iPhone: **Settings ▸ Apps ▸ Reminders ▸ Default List** and **Settings ▸ Apps ▸ Calendar ▸ Default Calendar**.
- Mac: **Reminders ▸ Settings ▸ Default List** and **Calendar ▸ Settings ▸ General ▸ Default Calendar**.

`asmo mirror` runs a sync now and shows where new reminders and events go (`newRemindersGoTo`, `newEventsGoTo`). iCloud itself can take a minute to bring a change from the phone; ASMO asks for it every minute and whenever you switch to it.

### ASMO can't see my calendars or reminders

Open **System Settings ▸ Privacy & Security ▸ Calendars** (and **Reminders**) and give ASMO full access. Then quit and reopen ASMO.

### macOS keeps asking whether ASMO may open a folder

ASMO reads your notes folder in place. If it is on the Desktop or in Documents, macOS asks once; allow it. If it asks again after every update, you're on a build that isn't from Releases or Homebrew (those are signed the same way each time, so the answer is kept).

### `asmo: command not found`

The command is put in `~/.local/bin`. Open a new terminal; if it's still not found, add `~/.local/bin` to your PATH, or see **Settings ▸ AI assistants**, which reconnects everything.

### The Claude desktop app doesn't list ASMO's tools

ASMO registers its MCP server when it opens. Quit the Claude app completely and open it again; it reads its MCP list only when it starts.

### Homebrew says the tap isn't trusted

Run `brew trust realallensong/tap` once, then `brew install --cask realallensong/tap/asmo` again.

## Development

```bash
swift test                     # the date, parsing and planning rules
script/demo-gif.sh             # records assets/demo.gif from the demo store
script/build_and_run.sh        # Debug build
script/run_test_store.sh       # Debug build on a separate test store
asmo ping --test               # talk to the test store instead of your real data
```

The app is Swift, SwiftUI and SwiftData, with an AppKit text view for the day page. The command in `CLI/` has no dependencies. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[GNU AGPL v3](LICENSE), with the attribution terms in [NOTICE](NOTICE). You can use, study, change and share ASMO. If you distribute it or a work based on it, or let people use it over a network, publish your source under the same licence and keep the credit required by [NOTICE](NOTICE).

**Commercial licence:** to use ASMO in a closed-source product or service, or on terms other than the AGPL, [contact us](mailto:song@entropinia.com).

## Acknowledgments

Diagrams are drawn with [mermaid](https://github.com/mermaid-js/mermaid) (MIT), formulas with [KaTeX](https://github.com/KaTeX/KaTeX) (MIT), and drawings with [Excalidraw](https://github.com/excalidraw/excalidraw) (MIT), which run on [React](https://github.com/facebook/react) (MIT) and [lz-string](https://github.com/pieroxy/lz-string) (MIT); all of them ship inside the app.
