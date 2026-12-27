# Changelog

Every release of ASMO (逐日), newest first. Downloads are on [GitHub Releases](https://github.com/realAllenSong/ASMO/releases). 中文版：[CHANGELOG.zh.md](CHANGELOG.zh.md)

## 2.18.6 · 2026-12-27

### Highlights
- ASMO keeps running when an agent's command is cut off before its answer. It could quit before.
- A note changed somewhere else at the moment ASMO saves it keeps both sides, and the open note shows the change at once.
- Wide diagrams (Gantt charts, timelines, journeys) are drawn up to twice as large, so their words can be read.

### Changes
- A command from an agent that could wait for an answer forever now gets one.
- A diagram that can't be finished stops after 12 seconds, and the next one is drawn as usual.
- A box in a flowchart can start with "1." or "-", and quadrant charts take Chinese axis names.
- A diagram already on a day keeps its size until it is written again. Diagrams in notes change by themselves.
- The bundled mermaid is now 11.17.2 and KaTeX 0.19.0, with security fixes from both.

## 2.18.5 · 2026-12-27

### Highlights
- One button in Settings brings back every event you took off ASMO and the first choice of calendars. What you wrote stays as it is.

### Changes
- It is in Settings, Apple Calendar, Show Everything Again, with Undo beside it. Apple Calendar itself doesn't change.

## 2.18.4 · 2026-12-27

### Highlights
- The page no longer slides down while you write, even with events that last several days in your calendar.
- Names from Contacts no longer show boxes around them.
- On macOS 15, 26 and 27, the app opens on today.

### Changes
- An event that lasts days has its own line on each of them. Delete one and the whole event leaves ASMO; ⌘Z brings all of it back.
- When your calendar syncs, or an agent adds to another day, the line you are writing stays where it is.
- With a mouse connected, or scroll bars always shown, the page keeps its line breaks.
- An event title with line breaks or tabs in it shows as one line. One without a title reads "Event".
- Moving down past the last day with the arrow keys keeps the cursor in the window.

## 2.18.3 · 2026-12-26

### Highlights
- A time is read when you leave the line, never while you are still writing it.
- "8:00-10:00" on a day whose morning is already taken goes in at 20:00.
- A time you don't want goes with one ⌫ or one ⌘Z.
- Every empty day starts with a bullet: click and write.

### Changes
- Press Return, click elsewhere or leave the app, and the line gets its time and its place. A pause in typing changes nothing.
- "9am", 早上 and 08:00 always mean the morning, whatever else is on the day.
- More ways to write hours: "下午3-5 上课", "晚上八到十", "9-11 备课". "3-5 个人来" stays as words.
- After ⌘Z the words stay as you typed them, until you change the time in them.
- Right-click a time to switch it between morning and evening, or to remove it.
- ⌫ at the start of a line moves a sub-item out one level, removes an empty line, or joins the line to the one above.
- A line that starts with 明天 moves to tomorrow once you leave it, and one ⌘Z brings it back.
- Fixed: ⌘Z after a line had been sorted could remove the next day's date and mix up items.

## 2.18.2 · 2026-12-23

### Highlights
- Nothing flashes during setup: ASMO opens straight on the welcome, and choosing a language changes the words in place.
- One backup per Mac when you restore. Earlier ones are a click away.

### Changes
- Choosing a language in the welcome no longer closes and reopens the app. The menu bar changes with it.
- Installing keeps its window until ASMO's own is on screen.
- A Mac keeps one backup folder, also after ASMO is removed and installed again. If you start fresh instead of restoring, the old backup is set aside, never overwritten.

## 2.18.1 · 2026-12-23

### Highlights
- Installing is one double-click: ASMO moves itself to Applications and opens.

### Changes
- The disk image holds one icon and nothing to drag. Double-click it: ASMO is copied to Applications, opens by itself, and the disk image is ejected. The extra Install button is gone there.

## 2.18 · 2026-12-23

### Highlights
- The welcome asks your language, then whether you've used ASMO before: pick where to restore from, or set up step by step.
- Set up as new by mistake? Settings can bring your earlier days back at any time.
- One look, the dark one. Diagrams and drawings are dark too.

### Changes
- The first screen is Chinese or English, and it takes effect at once. Each question goes on with one click, and you can always go back.
- Coming back: choose an Obsidian vault, a folder or GitHub, see what each backup holds, then restore. What's on this Mac now is saved first.
- Fixed: after restoring a backup, history you had imported is no longer written into the days a second time.
- The light look and its setting are gone. The picture files themselves don't change: a day's diagram copied elsewhere is still on white.
- Agents shows only for people who have lately used Claude Code or Codex on this Mac, or who have Rosetta.

## 2.17 · 2026-12-23

### Highlights
- Installing is a double-click: ASMO moves itself to Applications.
- A new welcome, one thing a screen. It connects your calendars in place and ends on an example page you can edit.
- Used ASMO before? The welcome finds your backup and puts everything back.
- The window works at half a screen and on every MacBook size.

### Changes
- There is a disk image to download, and ASMO opened from anywhere offers to move itself to Applications.
- The welcome fills the window and goes on by itself once a step is done. Birthdays are picked, in the Gregorian or the lunar calendar. The first day opens with example lines that show how the page works; one click clears them, and they never go to your phone.
- Coming back on a new or reinstalled Mac: the welcome looks for a planner backup in your Obsidian vaults, a notes folder you choose or GitHub, and shows what each one holds before you pick.
- A planner that was just set up again no longer removes events and reminders it didn't write from Apple Calendar and Reminders, and nothing syncs until the welcome is done.
- Lines that come from your calendar can be deleted like any other, and Return after one starts a normal bullet.
- Text on an empty page no longer overlaps. In a narrow window the top bar uses icons and the months fold away.

## 2.16 · 2026-12-22

### Highlights
- After an update, ASMO tells you once what's new, in a few lines, when you're not in the middle of writing.
- Settings ▸ Updates ▸ What's New shows them again any time.

### Changes
- The first launch of a newer version shows a small 「Updated to 2.16」 with the release's highlights, a link to the full changelog and one OK button. It waits while you're writing in focus mode or typing, shows once, and skipped versions are combined, newest first. A fresh install shows nothing. The lines are in the app's language and come with the app, so they show offline.
- An update keeps the version before it. If the new one doesn't start, the old one goes back by itself, says so in Settings, and that version isn't offered again (the next one is).

## 2.15.1 · 2026-12-21

### Highlights
- In mainland China, updates now come from ModelScope first, so they download faster.

### Changes
- Updates in mainland China come from ModelScope first, then the China mirror, then GitHub; everywhere else GitHub first. All three are asked and the newest version any of them has wins, and every download is still checked against its SHA-256 and the developer's signature.

## 2.15 · 2026-12-21

### Highlights
- Long-term goals (长期目标) sit at the top of today: open them with one click and edit right there.
- Updates download quietly in the background; click Restart to Update at the top right, or they install when you quit.
- To-dos added in Reminders have their times read the same way as lines written on the page.
- Long notes scroll smoothly to the end.

### Changes
- 长期目标 (long-term goals) sit at the top of today, above its date. Folded, they're one line of names; opened, each goal with its steps, in two even columns (three on a wide window), with a long goal folding past ten steps. Click any of it to write it right there, with bullets and Tab; click outside or press esc when done. They're kept in one note, 长期目标.md, which agents can read and change with `asmo note 长期目标`.
- Updates come like Claude's Mac app: a quiet check at launch and every four hours, the new version downloaded and checked in the background, then a 「重启以更新」 button at the top right. If you don't click it, it installs when you quit. The download comes from the China mirror in mainland China and from GitHub elsewhere, each the other's fallback, and is checked against the same SHA-256 either way.
- A to-do added in Reminders is read like a line written on the page, so 「2-3点 开会」 becomes 开会 from 14:00 to 15:00.
- Long notes scroll to the end in one fast swipe, and writing in a note no longer redraws the days on every save.

## 2.14.4 · 2026-12-19

- Lists in notes behave like a notes app's: Tab and ⇧Tab nest or lift the line wherever the caret is, Backspace after a bullet lifts it or makes it plain text, and Return on an empty nested item steps out. Bullets and boxes stay drawn on the line you're writing.
- Return in a note's name moves on to its first line of text.
- Right-click a tab or a note for 「复制笔记 ID」: a permanent id saved in the note's properties. `asmo note <id>` finds the note even after it is renamed or moved, so you can hand it to an agent.
- When an agent writes a note you have open, the tab shows the change at once, and if you are typing in it at that moment, both your words and the agent's are kept.

## 2.14.3 · 2026-12-15

- The days are a plain bullet editor. Every line is an item the moment you write it, Tab and ⇧Tab nest it at any depth, and ⌘Z undoes like any editor. The only thing that moves on its own is time: timed items go first, and a timed sub-item stays under its parent. Nothing is merged, re-filed or deleted, and the organize undo bar is gone.
- Edits made at the same moment by you, an agent and Reminders no longer overwrite each other: a deleted line on another day stays there, a time an agent set survives your rename, moved blocks keep their order, and a deleted repeating line comes back with ⌘Z.
- Agents wait while you are still choosing characters in an input method, and their page edits keep quotes and pictures in place.
- Searching notes no longer stalls typing: about 10 ms over 800 notes, instead of a second per key.

## 2.14.2 · 2026-12-11

- The logo is the focus switch: click it (or press ⌘\) to fold the sidebar away. Find moves to the top right, beside Copy Markdown.
- Callouts in notes are typography only: a quiet bold title over the lines, with no coloured box, and they stay drawn while you write in them.
- After undoing a table edit, the table stays a table and a click on a cell edits it again.

## 2.14.1 · 2026-12-10

- Tables in notes are edited right in the cell: click a cell and type, and the table stays a table. Tab, ↩ and the arrow keys move between cells, Tab in the last cell adds a row, right-click adds or removes rows and columns, and one undo takes back the whole edit.
- ⌘+ / ⌘- / ⌘0 zoom the whole page, in the days and in notes, and the size is kept between launches.

## 2.14 · 2026-12-08

- The planner is backed up into the notes folder's `.asmo`; if your notes sync with Git, it goes to your private repo with them. Backups run on their own after changes, or by hand from Settings or `asmo backup`.
- A new Mac can restore from GitHub in the welcome: it clones the notes repo and puts the planner back before any window opens.
- Notes open as tabs (⌘W closes, ⌘⇧[ ] switches); the notes' home lists recent notes with where they are and when you opened them.

## 2.13.1 · 2026-12-07

- ⌘F is now 逐日's own find bar: every match lit, a count, match case, replace and replace all, and the results follow the page as it changes.

## 2.13 · 2026-12-07

- Focus: the top-bar button or ⌘\ folds the sidebar away, leaving the toolbar and the page, with a note's contents in the margin.
- Private notes: an agent must ask you in Agents before reading a note in 个人 or marked `private: true`; a yes lasts half an hour, and search never returns their lines.
- ⌘F find in the page: works in the days and in notes (find, replace, next).

## 2.12.3 · 2026-12-07

- A sub-item you add stays under the item you wrote it under. Before, if you kept typing among the items, it could move to the bottom and attach to the day's last item.
- When an item or sub-item wraps, the second line lines up under its own text.

## 2.12.2 · 2026-11-30

- **Switching stays still.** Moving between the days, the notes and Agents no longer shifts the window: the top bar keeps one height whether the formatting bar shows or not, the sidebar stays put when Agents opens, both sidebars' headers line up, and the page in the middle crossfades.

## 2.12.1 · 2026-11-30

- **The whole app in English:** the welcome, the picture viewer, day links and parts of Settings showed Chinese in English mode; they are translated now.
- **Agents can help set up:** `asmo doctor` (MCP `setup_status`) says how 逐日 is set up (Calendar and Reminders access, where new reminders and events go, the notes folder, which agents are connected) and what is left for the person to do; `asmo notes use FOLDER` (MCP `use_notes_folder`) picks the notes folder.

## 2.12 · 2026-11-29

- **Bring your notes from other apps.** Settings ▸ Notes ▸ Import (also in the welcome, and `asmo import` / the `import_notes` MCP tool) brings a Notion export, everything in Apple Notes, or Evernote exports into 导入/<app> in your notes folder, as Markdown that Obsidian opens too. Notion's ids leave the file names, links between pages follow, databases become tables; Apple Notes and Evernote keep their pictures, folders, tags and dates. Nothing in the other app changes.
- **The welcome checks where new to-dos go.** If a reminder or event made without choosing a list goes somewhere other than 逐日 (so it would never show up here), the welcome and Settings say so and where to change it, on the Mac and on the iPhone. The 逐日 list and calendar are made right away so they can be picked.
- **The Agents tab without Rosetta.** 逐日 now reads Claude Code's and Codex's own session files when Rosetta isn't installed: who is at work, what you last said there, the app each runs in, and 去会话. Hand-offs and the memory review still come from Rosetta.
- Settings no longer says the reminders go to a list called ASMO.

## 2.11 · 2026-11-29

- **The Agents tab no longer counts at you.** It opens with one sentence of who is at work, and the rail button shows a small dot only when something new waits that you haven't seen; the Dock icon shows no number.
- **Sessions at work breathe**: a slow dot, what you last said there, the app it lives in, and 去会话, which opens that very session: in the Claude app or the Codex app by the app's own link, in its terminal tab, or resumed in a new terminal window once it has stopped.
- **Nothing to tick.** What a session left for you is a plain line under it (a click shows the note; 去处理 goes to the session). When it's done, the agent closes it and the line fades away. What sessions no longer running left you is folded under 早一些留下的 and goes by itself after three days; idle sessions are folded too.
- **What you add on the phone arrives sooner.** Every minute, and whenever 逐日 comes to the front, it asks iCloud for what's new in Calendar and Reminders instead of waiting for iCloud to send it; a change that arrived just as 逐日 was writing its own is no longer left for the next check. `asmo mirror` also says which list and calendar a new reminder or event goes to when none is chosen: only what goes into the 逐日 list and calendar comes in.
- Plans, done steps and 换计划时没再提 are gone from the tab. The questions agents ask (Rosetta's memory review) are still answered here.

## 2.10 · 2026-11-29

- **Everything your agents leave for you, in one tab of its own.** A new rail button (⌘3) opens it: one sentence of what is true ("1 session at work, 1 left work unfinished, 9 things wait for you"), then each project, its coding-agent sessions (Claude Code, Codex, Cursor, Antigravity, Gemini CLI), and under each session what it left for you and its plan: hand-offs to tick (a ticked one stays struck through for the day; tick again to take it back), yes/no questions to answer with ✓ or ✗, a question it ended its turn on, done steps, what it left unfinished (交给我 makes it a hand-off, 不用了 forgets it). Open a session where it runs (its Terminal or iTerm tab, or its app) or continue a stopped one in Terminal; copy its resume command. Nothing is sent to an agent, and nothing agents generate is put on your days. The sessions come from `rosetta sessions --json` when that is installed, or from any command or JSON file you name (see the README).
- **Agents' questions moved into that tab**, under the project and session that asked (`asmo ask --project --session`); questions with neither, such as Rosetta's memory review, are a group of their own at the top, with 全部按建议. The small window beside the planner is gone; the Dock icon still counts what waits.
- **Birthdays and other yearly dates sync both ways with the phone.** Each is one yearly event in the 逐日 calendar (all day, or from midnight where it is kept, such as a birthday kept in China): change its title or day on the phone and 逐日 takes it; delete it there and it goes here too; change it here and the phone follows. A birthday your Contacts' Birthdays calendar already shows that day isn't written a second time. Lunar dates, which fall on another day every year, are still written ahead one occurrence at a time.
- **Changes reach Calendar and Reminders at once.** 逐日 used to wait 4 seconds after a change before writing it out; now a change is committed within about half a second (`asmo mirror` shows how long the last one took, and which accounts the 逐日 calendar and list live in: only an account the phone also has reaches it).
- **No more "✦ New Event" or "✦ 奶奶生日" to-dos.** A birthday or calendar event drawn on a day could come back as a to-do, sometimes many at once dated a year ahead. Drawn lines are never filed as to-dos now.
- Test and screenshot runs of 逐日 never touch your Calendar and Reminders.
- **A slow notes folder no longer freezes 逐日.** The notes are read in the background, one reading at a time, so a folder that hangs (an iCloud-synced Desktop downloading, a slow disk) leaves the planner and every `asmo` command answering; the notes catch up when the folder does.

## 2.9.1 · 2026-11-27

- **Questions from your agents, answered with ✓ or ✗.** When an agent needs your decision (a rule it wants to remember, a draft to publish), it leaves a card in a small window beside the planner instead of a to-do: what to decide, why it asks, and what it suggests. Click ✓ or ✗, or 全部按建议 to take every suggestion; 撤销 takes an answer back. The window shows while 逐日 is in front and hides with it; the Dock icon counts what waits, and the rail button opens it again. Agents ask with `asmo ask` (or the `ask_user` MCP tool) and read your answers with `asmo answers`.

## 2.9 · 2026-11-26

- **A welcome for new users**, once, and again from Settings: what 逐日 is; Calendar and Reminders, asked for with the reason, and which of your own calendars to show; where your notes live (an Obsidian vault found on the Desktop, in Documents or in Obsidian's iCloud folder, used as it is, another folder, or a new one); birthdays and anniversaries; the keys worth knowing.
- **Your own calendars on their days**, read only: holidays, flights, invitations. 逐日's own calendar is never read back, so nothing shows twice.
- 逐日 doesn't open a notes folder or ask for Calendar before you've chosen to; people who used it before carry on as they were.

## 2.8.3 · 2026-11-26

- **Click a picture to open it, as on a phone:** a picture, diagram or formula opens large over the window, the rest dimmed. Pinch or ⌘+ / ⌘− to zoom, drag to move, double-click to zoom in or back; the bar below copies, saves, opens it in Preview or edits its source. Click beside it or press Esc to close.
- Diagrams in notes are drawn sharp at any zoom.

## 2.8.2 · 2026-11-26

- **A bar over every picture, diagram, formula and table:** move the pointer onto one for buttons to view it large, copy it, edit its source, and the rest of its menu. A click on a picture, diagram or formula no longer turns it back into its source.
- The dark look's vermilion is redder and calmer, closer to the icon.

## 2.8.1 · 2026-11-26

- **Colours from the new icon:** vermilion for times, today and the main buttons, warm paper in the light look and warm ink in the dark look (no longer a violet grey). The 标紫 colour for words stays violet.
- The website, guides and share card use the same colours.

## 2.8 · 2026-11-25

**A new icon, and notes that read well**

- **New icon:** a brush-stroke sun rising over a page.
- **Tables drawn as tables, however wide:** columns are sized to their words and cells wrap when the column is narrow; tables inside callouts too. Click a table to edit its source.
- **Pictures, diagrams, formulas and tables:** double-click to view them large (zoom, fit, actual size, copy, save, open in Preview). Right-click for copy, save, show in Finder, a size (small, medium, the column, written as `![[a.png|240]]` like Obsidian), or the source to edit or copy.
- **Lists, checkboxes and headings inside callouts and quotes**, and `> >` quotes inside quotes.
- **The note's contents sit beside its text:** the main sections, with the one you're reading opened.

## 2.7.1 · 2026-11-23

- No line is left behind above a struck-through line after selecting it and clicking elsewhere.

## 2.7 · 2026-11-22

**Days and notes, joined**

- **Type `#` in a line of the days** for a short menu: make the line repeat (daily, weekdays, weekly, monthly), keep it every year as a birthday or an anniversary, or join it to a note (an existing one, or a new one named after the line).
- **`[[note]]` links in the days.** A click opens the note in a small window by the line, to write in, with a button to open it full size among the notes. On the phone the line shows without the link, and the note's name is in its notes.
- **A time written over is read again.** Change "5点到7点" to "5点到7点半" in an item and it shows as 17:00–19:30 once you move on.
- **Travel.** Today follows the Mac's time zone, and items' Calendar events keep their time on the clock (14:00 stays 14:00 in Beijing). Birthdays still come at the moment their day begins where they're kept.
- Organizing waits a little longer after you stop typing (8 s).
- No highlight is left behind after striking through a selected line.
- "7-8 点" and "19:00点" no longer leave a 点 in the words.

## 2.6 · 2026-11-22

**Notes, all the way**

- **A home page for the notes.** What to go on with, a few lines written long ago to read again (new ones every day), and every folder with what's in it. A search box for notes and days at the top.
- **Paragraph styles in the toolbar.** Text and Heading 1–4 (⌥⌘0–4), like a word processor. The open note's headings are listed under it in the sidebar; click one to go there, and the one you're reading is marked.
- **Search everything.** ⌘P finds a note by name, a line in any note, or a to-do on any day, and opens it at that line.
- **Drawn in place:** tables as tables, callouts (`> [!tip]`), coloured code, footnotes, formulas (`$…$`, `$$`, KaTeX inside the app), mermaid diagrams, and other notes inside a note (`![[note]]`).
- **Excalidraw built in.** Open a drawing from the vault or start one from the toolbar. It's saved the way Obsidian's Excalidraw plugin saves it, and a note that embeds it shows it as a picture.
- The note's name now scrolls with the text, in the same column.

## 2.5 · 2026-11-22

### Notes, beside the days

逐日 now keeps notes too: a folder of Markdown files for everything that isn't tied to a day. It opens your Obsidian vault as it is (it finds one on the Desktop or in Documents), so nothing has to be moved or converted.

- **Markdown with a live preview.** The text you edit is the file itself. Headings, bold, highlights, lists and checklists show as a page; their marks appear only on the line you're on.
- **Links and pictures.** `[[links]]` suggest notes as you type and open on a click. `![[pictures]]` show under their line, and a pasted or dropped picture is saved to the vault's picture folder.
- **Find and organise.** A folder tree in the sidebar, the note's headings in the margin, and ⌘P to find a note by its name or by words in it. Renaming a note updates the links to it.
- **Git sync.** A vault that is a Git repository pulls on launch and every ten minutes, and commits and pushes two minutes after you write. Obsidian on the phone sees what you wrote. A conflict is never left half-merged; the sidebar says so instead.
- **For agents.** `asmo notes`, `asmo note PATH`, `asmo note write PATH [--append|--new]`, `asmo note search`, `asmo note mv`, `asmo note rm`, and the same as MCP tools.

Every note in a 67-note vault was checked to come back from the editor byte for byte.

Requires a Mac with Apple silicon and macOS 15 or later. Earlier 2.x versions offer this update by themselves. The first time it opens your notes, macOS may ask for access to the Desktop or Documents folder.

## 2.4 · 2026-11-22

### A journal layout

Each day's date now sits in a margin on the left, with the day's things to do beside it, starting on the same line. In the light look the page is white, the contents sidebar a quiet grey, and a hairline separates the days.

### Writing gets organized again, in time order

Lines you finish are organized again after a short pause (the line you're on is left alone). Each day's items stand in time order under the date: timed ones first, then the rest. A line written at the bottom with a time moves up into its place; a to-do you give a time later moves too.

Times are read however they're written, at the start of a line or at the end:

One to six o'clock without 上午 or 下午 is the afternoon, on any day. An eval of more than 60 phrasings now guards this.

### Fixes

- Editing the words of a timed item in the evening no longer turns its morning time into an evening one.
- An empty bullet left by one Return too many is no longer made into a to-do.
- A line weighing two dates ("1/15 或者 1/19") is no longer moved to the first of them.

Requires a Mac with Apple silicon and macOS 15 or later. Earlier 2.x versions offer this update by themselves.

## 2.3 · 2026-11-22

### Repeating items on the phone

Repeating items now go to Apple Calendar and Reminders like everything else: one for each day they repeat, a week ahead (an event if the routine has a time, a reminder if not). Check one off on the phone and that day is done in 逐日. A day you skip isn't written, and yesterday's, left undone, is cleared away.

### Every day is there

Days behind today all show, written on or not; an empty day is no longer skipped. A month opened from the sidebar shows every one of its days.

### Contents by year

The sidebar groups months under their year. Click a year to fold it; this year and the one on screen are open.

Requires a Mac with Apple silicon and macOS 15 or later. Earlier 2.x versions offer this update by themselves.

## 2.2 · 2026-11-22

### Fixed: small bullets after a repeating line

Pressing Return at the end of a repeating line (one with a small "# 每天" label) started the next bullet in the label's small type, and what you wrote on such a line could come out small too. New bullets and writing are now always in the page's own size, next to a label or a time. Lines that were already saved small are put right when the page is drawn.

Everything in 2.1 is included: one reminder per to-do, birthdays in their own time zone, and a document that runs on as you scroll.

Requires a Mac with Apple silicon and macOS 15 or later. Earlier 2.x versions offer this update by themselves.

## 2.1 · 2026-11-22

### Fixed: reminders piling up on the phone

In 2.0, a to-do rolled over to today got a new reminder each day while the old ones stayed behind as overdue. Now each to-do has one reminder, which moves with it. On first launch, 2.1 removes the duplicates and the leftover reminders of to-dos you have since deleted or rewritten. Finished ones are kept.

Checking off an overdue reminder on the phone now sticks, even if the Mac rolls the to-do over to today before it hears about it.

### Birthdays in their own time zone

Each important date is kept in a time zone (birthdays in China time unless you set another) and shows when its day begins there: a birthday on the 22nd in China is at 11:00 on the 21st in New York. It is also put in Apple Calendar at that moment, with an alert, so your phone tells you when to send wishes.

- A lunar date imported together with a Gregorian one now shows on both days.
- Click a date's time zone label in the document to change it.

### The document runs on

Every day ahead is there to write on: the document starts with six weeks and adds a month each time you scroll to the end. The contents sidebar lists the next two years.

### For agents

- `asmo date add … --zone Asia/Shanghai` and `asmo date set ID --zone … | --title … | --on MM-DD`.
- `asmo day` gives a date's local start as `"begins"` and `"dayThere"`.
- `--year` on a date means "only in that year"; the help said otherwise.

Requires a Mac with Apple silicon and macOS 15 or later. 2.0 offers this update by itself.

## 2.0 · 2026-11-17

### Write your days like a document

The month calendar is gone. ASMO is now one long page of days, today first. A line with a bullet is a to-do, a line with a time is on your schedule, everything else is notes. When you pause, or switch to another app, finished lines become items, with the time read from your words ("10" written at 7 pm is 10 pm). Strike a line or click its bullet to check it off.

- **Contents sidebar:** jump to any month; **This month** brings you back (⇧⌘T).
- **Repeat button:** daily, weekdays, weekly on that day, or monthly on that date, with no syntax to learn.
- **Formatting toolbar:** bold, italic, underline, strike, highlight, colours, headings, lists, checkboxes, links and pictures, or Markdown as you type.

### Apple Calendar and Reminders, both ways

From today on, items with a time become events in a calendar named 逐日, and the rest become reminders in a list named 逐日. Through iCloud they reach your iPhone and watch. Changes made there come back within seconds: checking off, moving, deleting, and new reminders or events added to the 逐日 list or calendar. Past days are left as they are. `asmo mirror off` turns it off.

### For agents

- `asmo pages` lists which days have a page.
- `asmo page import` writes many days at once from JSON, as one undoable change.
- `asmo routine add … --on monthly:15` adds monthly routines.
- `asmo mirror` syncs with Calendar and Reminders now.

### Upgrading

1.1 offers this update by itself. Your items and pages carry over. On first launch, macOS asks for full access to Calendar and Reminders; the sync needs both.

Requires a Mac with Apple silicon and macOS 15 or later.

## 1.1 · 2026-11-12

### Install in one step

Download `ASMO-v1.1-macOS.zip` below, unzip it, move **ASMO** to Applications and open it. That's all: ASMO now connects the assistants on your Mac by itself (the `asmo` command, the skill for Claude Code and Codex, and the MCP server for the Claude desktop app). **Settings ▸ AI assistants** shows what is connected.

### Updates itself

ASMO checks GitHub Releases after it opens and once a day. When a newer version is out it asks; **Update Now** downloads it, checks the signature, replaces the app and reopens it. **Settings ▸ Updates** has **Check for Updates**.

### Upgrading from 1.0

1.0 can't update itself, so download this one by hand. On first launch, 1.1 copies your data and settings to `~/Library/Application Support/ASMO`; the old copy is kept. macOS may ask for Calendar access once more.

Requires a Mac with Apple silicon and macOS 15 or later.

## 1.0 · 2026-11-12

The first release of ASMO (逐日): a calendar and to-do list for macOS that your coding agent can use.

### Install

1. Download `ASMO-v1.0-macOS.zip` below, unzip it and move **ASMO** to Applications. It is signed with a Developer ID and notarized by Apple.
2. Open it once, then set up the command in Terminal:

   ```bash
   /Applications/ASMO.app/Contents/Helpers/asmo setup
   ```

   This links `asmo` into `~/.local/bin`, gives Claude Code and Codex the skill, and registers the MCP server with the Claude desktop app.

Requires a Mac with Apple silicon and macOS 15 or later. See the [README](https://github.com/realAllenSong/ASMO#readme) for what it can do.
