<p align="center">
  <img src="assets/icon.png" width="80" alt="ASMO logo" />
</p>

<h1 align="center">ASMO · 逐日</h1>

<p align="center">
  A planner for macOS written like a document, that your coding agent can use.<br/>
  Write your days in one long page; to-dos go to Apple Calendar and Reminders, and from there to your phone.<br/>
  Free and open source. No account, no server of its own, no model inside the app.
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

ASMO is one long document of your days, laid out like a journal: each day's date sits in the margin, its things to do beside it. Under each date, every line is a bulleted item, kept exactly as you wrote it, and Tab nests it under the one above. A line with a time goes on your schedule, the time read however it's written ("2-3点", "二到三点", "2pm-3pm", at the start of the line or the end), and timed items stand first, in time order. That is the only thing ASMO moves. Headings and quotes stay notes. Strike a line or click its bullet to check it off.

Your items are kept in Apple Calendar (the ones with a time) and Reminders (the rest), in a calendar and a list named 逐日. That is how they reach your iPhone, watch and anything else signed in to iCloud. It works both ways: check something off, move it, delete it or add one on the phone, and the document follows within seconds.

The `asmo` command is the other way in. Any agent that can run a shell command (Claude Code, Codex) can read your days and change them: add and move items, check things off, and write a day's page in Markdown with pictures, tables and diagrams. Apps without a shell, such as the Claude desktop app, get the same thing through an MCP server. The app itself runs no language model: the agent you already use does the thinking, and ASMO stores exactly what it is told.

<p align="center">
  <img src="assets/document.png" width="800" alt="ASMO's document: today's items with times and repeat tags, a finished one struck through, then a page of notes with a checklist and a diagram, and the next days below; a month contents sidebar on the left" />
  <br/><sub>The document, with made-up items.</sub>
</p>

<p align="center">
  <img src="assets/notes-home.png" width="800" alt="The notes' home page in ASMO: a search box for notes and days, cards of the notes to go on with, a few lines from older notes to read again, and every folder with its notes" />
  <br/><sub>The notes' home page: what to go on with, a few lines from before, every folder at a glance.</sub>
</p>

<p align="center">
  <img src="assets/notes.png" width="800" alt="A note open in ASMO: its contents beside the text, a callout, a table drawn as a table, an inline formula and a formula block, and a mermaid diagram" />
  <br/><sub>A note: tables, callouts, formulas and diagrams drawn in place, all of it plain Markdown that Obsidian opens too.</sub>
</p>

## What's new in 2.18.2

- **Install with one double-click:** ASMO moves itself to Applications and opens. Nothing to drag.
- **A new welcome:** nothing flashes, and the words change in place. Your language first, then new or returning. New: calendars connected in place, and an example page you can edit at the end.
- **Coming back:** pick where your backup is (Obsidian vault, any folder, GitHub) and everything returns, one backup per Mac, from the welcome or later from Settings.
- **One look, the dark one:** diagrams and drawings included.
- **长期目标 at the top of today (2.15):** your long-term goals and their steps above each day's to-dos, folded to one line or opened in even columns, written in place with a click.

2.17 made the window work at half a screen and on every MacBook; 2.16 shows what's new after an update; 2.15 brought quiet background updates; 2.14 planner backups, restore on a new Mac and note tabs; 2.13 focus writing, private notes and ⌘F find. All changes: [CHANGELOG](CHANGELOG.md) · [Releases](https://github.com/realAllenSong/ASMO/releases)

## Features

- **One document:** days follow each other in one scrolling page, today first, and it runs on as you scroll: every day ahead is there to write on. Days behind today are all there too, written on or not. A sidebar lists the months by year (a year folds away), two years ahead included, and **This month** brings you back.
- **A plain bullet editor:** every line is an item the moment you write it, Tab and ⇧Tab nest it at any depth, and ⌘Z undoes like any editor. Only times move things: timed items go first in time order, and a timed sub-item stays under its parent. Nothing is merged, re-filed or reworded; headings, quotes and pictures stay as written. A time without morning or evening reads the way it's said: one to six is the afternoon, and today a morning hour already gone by is the evening ("10" written at 7 pm is 10 pm).
- **Notes:** a folder of Markdown files beside the days, for everything that isn't tied to a day, so an Obsidian vault works as it is. Their home page shows the notes to go on with, a few lines written long ago to read again (new ones every day), and every folder with what's in it. A note is edited as Markdown with a live preview (the marks show on the line you're on): Text and Heading 1–4 from the toolbar, like a word processor, with the open note's headings listed under it in the sidebar to jump to; `[[links]]` with suggestions as you type, `![[pictures]]` (paste or drop one in), checklists, highlights, tables drawn as tables, callouts (`> [!tip]`), coloured code, footnotes, formulas (`$…$` and `$$`, drawn by a copy of KaTeX in the app), mermaid diagrams, and other notes shown inside a note (`![[note]]`).
- **Bring your notes:** any folder of Markdown works as it is (Obsidian, Logseq, Bear's export, Typora, iA Writer). From other apps, **Settings ▸ Notes ▸ Import** (or the welcome, or `asmo import`) brings them in as Markdown, into 导入/<app>: a Notion export ("Markdown & CSV": the ids Notion puts on every name go, links between pages follow, each database becomes a table), everything in Apple Notes (macOS asks once; locked notes are left out), and Evernote exports (.enex, with their pictures and tags). Nothing in the other app changes. 石墨, Feishu and Yuque have no bulk Markdown export: export a page as Markdown and drop it in the folder.
- **Drawings:** Excalidraw is built in. Open a drawing from the vault or start one from the toolbar, and it's saved the way Obsidian's Excalidraw plugin saves it, so the same file opens there; a note that embeds it shows it as a picture.
- **Days and notes, joined:** type `#` in a line of the days for a short menu: make it repeat (daily, weekdays, weekly, monthly), keep it every year as a birthday or an anniversary, or join it to a note, an existing one or a new one named after the line. A `[[note]]` in a line opens the note in a small window right there, to write in, with a button to open it full size. On the phone the line shows without the link, and the note's name is in its notes.
- **Search everything:** ⌘P finds a note by name, a line in any note, or a to-do on any day, and opens it at that line.
- **Notes sync through Git:** a folder that's a Git repository is committed, pulled and pushed by itself, so Obsidian on the phone sees what you wrote. The days never go there; they go to Apple Calendar and Reminders.
- **Formatting:** on the days, bold, italic, underline, strike, highlight, colours, headings, lists, checkboxes, links and pictures from the toolbar, or Markdown as you type. In a note, the toolbar writes Markdown: paragraph styles, lists, quotes, callouts, tables, formulas, code, drawings.
- **Repeats without syntax:** the repeat button turns the line into a routine: daily, weekdays, weekly on that day, or monthly on that date. Routines can be skipped for one day.
- **Subtasks:** items nest up to three levels; an indented line belongs to the one above.
- **Important dates, in their own time zone:** birthdays, anniversaries and holidays come back every year, in the Gregorian or the Chinese lunar calendar. Each is kept in a time zone and shown when its day begins there: a birthday in China on the 22nd is at 11:00 on the 21st in New York. It is put in Apple Calendar at that moment, with an alert.
- **Apple Calendar and Reminders, both ways:** from today on, items with a time are events and the rest are reminders. Repeating items are there too, a week ahead, one for each day: check one off on the phone and that day is done here. Changes made there come back, including new ones added to the 逐日 list or calendar. A to-do left undone rolls over to today and takes its reminder with it, so the phone shows each thing once. Finished items are kept as completed.
- **The `asmo` command:** everything above from the command line, with JSON answers, including importing years of pages at once (`asmo page import`). Open windows update while the agent works.
- **Markdown pages:** agents write notes as Markdown: headings, emphasis, links, lists, checkboxes, quotes, tables, code blocks, pictures by file path or URL, and mermaid diagrams drawn by a copy of mermaid that ships in the app.
- **Undo:** `asmo undo` takes back the last change an agent made, and the one before it, until the app is restarted.
- **Updates itself:** a new version is one click: ASMO checks our mirrors in mainland China and GitHub Releases elsewhere, then swaps itself in place.
- **English and Chinese:** the interface follows your Mac, or pick a language in Settings. What you write is never translated.
- **Private:** your data is a local file on your Mac. ASMO has no server or account; what reaches your other devices goes through your own iCloud Calendar and Reminders.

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

`asmo mcp` is an MCP server on stdin and stdout with the same abilities as tools (`day`, `add_tasks`, `update_task`, `write_page`, `undo` and others). The install script registers it with the Claude desktop app; for any other MCP client, add:

```json
{ "mcpServers": { "asmo": { "command": "/Users/you/.local/bin/asmo", "args": ["mcp"] } } }
```

### The Agents view

Everything agents generate for you lives in a tab of its own (the speech-bubble button in the rail, or ⌘3), never on the planner's days, which stay yours. Nothing in it counts at you: it opens with one sentence of who is at work ("ASMO, Rosetta and Open-Jarvis are at work."), and the rail button shows a small dot only when something new waits that you haven't seen.

- **At work**: each session at work, with a breathing dot, what you last said there, the app it lives in, and 去会话, which takes you into that very session: in the Claude app or the Codex app by the app's own link, in a terminal to its tab, or, once it has stopped, a new terminal window that resumes it.
- Under each session, what it left for you (things only you can do: install, grant a permission, review, decide) as plain lines; a click shows the note, 去处理 goes to the session. There is nothing to tick: when it's done, the agent closes it and the line fades away.
- **Stopped, waiting for you**: a session that ended its turn on a question to you, or stopped with work left.
- **Left earlier**, folded: what sessions no longer running left you. What nobody picks up goes by itself after three days.
- **Idle sessions**, folded.
- Questions agents asked with `asmo ask` (Rosetta's memory review) are the only thing answered here, with the two buttons the question gives.

Nothing is ever sent to an agent.

Without Rosetta, 逐日 reads Claude Code's and Codex's own session files on this Mac (the newest of the last seven days, and only their first line and last part): who is at work, what you last said there and which app each runs in, with 去会话. Hand-offs and the memory review come from Rosetta. With Rosetta, or another source, 逐日 runs a command that prints the sessions as JSON (`rosetta sessions --json`) or reads a JSON file, off the main thread with a 20-second limit: when the tab opens, every minute while it shows, and every five minutes once you have opened it. To name another source, or to hide the sessions, set it once:

```bash
defaults write com.realallensong.asmo agentsSource "my-sessions --json"     # a command
defaults write com.realallensong.asmo agentsSource ~/state/sessions.json    # a file
defaults write com.realallensong.asmo agentsSource off                      # no sessions
```

The JSON (every field but `sessions` and each session's `id` may be left out):

```json
{
  "days": 7,
  "sessions": [{
    "id": "d3ff75cb-…", "client": "claude", "project": "my-app", "cwd": "/Users/you/Code/my-app",
    "title": "Agents view", "state": "working", "last_active": "2026-11-28T21:13:26",
    "todos": [{"text": "Write the view", "status": "in_progress"}],
    "open": [], "replaced": [], "dropped": false, "waiting": "", "needs_you": [], "interrupted": false,
    "pid": 29036, "doing": "what you last said there", "app": "claude-desktop"
  }],
  "handoffs": [{"id": "aa1f88d0", "text": "Review the README", "note": "README.md", "project": "my-app",
                "session": "d3ff75cb-…", "done": false, "created_at": "2026-11-28T20:00:04"}],
  "handoff_done": ["/path/to/tool", "handoff", "--done", "{id}"],
  "handoff_undo": ["/path/to/tool", "handoff", "--undo", "{id}"],
  "handoff_add": ["/path/to/tool", "handoff", "{text}", "--project", "{project}", "--session", "{session}", "--cwd", "{cwd}"],
  "errors": {"cursor": "database is locked"}
}
```

`state` is `working`, `idle` or `ended`; `last_active` is local time or ISO 8601; `open` lists steps still open when a session stopped, `replaced` steps a later plan dropped, `dropped` says it stopped with either, `waiting` (non-empty) that it ended its turn on a question to you, and `pid` its live process (used only to bring its window forward). `resume` may give the command that continues a session. A hand-off sits under the session it names, else at the top of its project. A source that ranks its hand-offs sets `"handoffs_ranked": true` and puts what it ranked past its cap in `handoffs_more`: those fold under one 「其余 N 条」 line, and 逐日 then hides nothing by age (without it, a hand-off nobody picks up goes after three days). The `handoff_*` commands are how 逐日 ticks one off, takes the tick back, or makes a leftover a hand-off; each is run directly with its arguments filled in, never through a shell, and without them hand-offs are shown read-only. A question asked with `asmo ask --project P --session ID` shows under that project and session; one without goes under a project named after its asker.

## System requirements

- A Mac with Apple silicon (M1 or later) and macOS 15 Sequoia or later. About 22 MB on disk.
- To have your items on the iPhone: Calendar and Reminders turned on for iCloud, on the Mac and the phone. Without iCloud, everything still works on the Mac.
- For agents: Claude Code, Codex or the Claude desktop app, if you want them to plan with you. ASMO itself needs no account and runs no model.
- To build it yourself: Xcode 26.

## How it works

- The app listens on a Unix socket in `~/Library/Application Support/ASMO`. `asmo` sends one JSON request and prints the JSON answer; if the app isn't running, it is started in the background first.
- The app is the only writer of its data, so nothing is changed behind its back and open windows stay current.
- Pages are stored as the same rich text the editor produces, so what an agent writes stays editable by hand. A diagram's source is kept inside its picture, so the page reads back as Markdown.
- If you build the app under your own bundle identifier, tell the command with `ASMO_BUNDLE_ID=com.you.asmo`.

## Privacy

ASMO makes two kinds of network requests of its own: the update check (GitHub Releases and our mirrors dl.entropinia.com and modelscope.cn), and a preview when you paste a link. Calendar and Reminders sync goes through macOS (EventKit) to whatever account holds the 逐日 calendar and list, normally your iCloud; you can turn it off with `asmo mirror off`. Pictures referenced by URL in a page are downloaded by the `asmo` command on your Mac. Whatever your agent sends to its own provider is between you and that agent; ASMO only receives the commands.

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
