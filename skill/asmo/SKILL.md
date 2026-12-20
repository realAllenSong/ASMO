---
name: asmo
description: Read and change the user's 逐日 (ASMO) planner on this Mac with the `asmo` command — their to-dos, schedule, subtasks, repeating routines, important dates, and each day's page of notes (Markdown with pictures, tables, code and mermaid diagrams). Use when the user asks what is on today / this week, wants things planned, added, moved, rescheduled, checked off or deleted, wants a day or week laid out from a list or a conversation, or wants notes, a picture, a link, a table or a diagram put on a day, or mentions 逐日, ASMO, their to-do list, planner or schedule. 待办、日程、计划、今天要做什么、安排、改期、打卡、每日例行、笔记、插图、画图。
---

# asmo

`asmo` talks to the 逐日 (ASMO) app on this Mac. The app starts in the background if it isn't running, and open
windows update as you work. Answers are JSON. Run `asmo help` for the full list.
If `asmo` isn't on the PATH, use `/Applications/ASMO.app/Contents/Helpers/asmo`.

You do the thinking; the app stores exactly what you send. Work out dates and times yourself and pass them
explicitly — nothing is guessed from the title.

## Helping someone set up

`asmo doctor` says how 逐日 is set up and lists what is left for the person to do (`todo`): Calendar and Reminders
access, making 逐日 the default list and calendar (so things added on the phone come in), a notes folder, reopening
the Claude app. Tell them each step in plain words; access and default lists are theirs to change, in System
Settings and in Reminders / Calendar.

```bash
asmo doctor
asmo notes use ~/Documents/MyVault         # an Obsidian vault or any folder of Markdown, used as it is
asmo import notion ~/Downloads/Export.zip  # or evernote FILE.enex…, or apple-notes (see Notes)
```

Backup and a new Mac: the planner (to-dos, the days' pages, routines, important dates) is backed up into the notes
folder, `.asmo/<this Mac>/`, half a minute after a change and on quitting; when the notes folder is a Git repository
with a remote, it goes to GitHub with the notes. `asmo backup` writes it now and says where and when (`doctor` shows
it too). On a new Mac the person installs 逐日 and picks 「从 GitHub 恢复」 in the welcome: the repository is cloned,
used as the notes folder, and the planner comes back from `.asmo`. Never edit files in `.asmo` by hand.

```bash
asmo backup
```

## Read first

```bash
asmo today                 # tasks (subtasks nested), routines, and the text of the day's page
asmo day 2026-11-14
asmo list today +7 --open  # unfinished tasks in a range
asmo search "report"
```

Look before you write: check the day for an item that already says the same thing, and change it instead of
adding a second one.

## Write

```bash
asmo add "Call Li about the lease" --day tomorrow --time 15:00 --end 15:30 --note "ask about the deposit"
asmo set 3f9a --time 16:00          # ids can be shortened to 4+ characters; a new start keeps the length
asmo set 3f9a --day +2 --time none  # move it, drop the time
asmo done 3f9a 81c2
asmo rm 3f9a                        # subtasks go with it
```

Several items, or anything with subtasks, in one call:

```bash
asmo add --json --day today <<'EOF'
[
  {"title": "Ship the release", "time": "10:00", "end": "12:00",
   "subtasks": [{"title": "Run the tests"}, {"title": "Write the notes"}]},
  {"title": "Gym", "time": "18:30"},
  {"title": "Renew the domain", "day": "2026-12"}
]
EOF
```

- Days: `YYYY-MM-DD`, `today`, `tomorrow`, `yesterday`, `+N` / `-N`, or `YYYY-MM` for "some time that month".
- Times: 24-hour `HH:MM`. An end earlier than the start means the next day.
- Titles are short and say the thing to do; keep the user's language. Detail goes in `--note`.
- Subtasks: up to three levels; they move with their parent.

## The day's page (notes, pictures, diagrams)

Every day has a free page under its items. Write it in Markdown; it shows up in the app as formatted text the user
can keep editing. Things to do belong in `asmo add`, not on the page.

````bash
asmo page today                       # the page as blocks b1, b2, … each with its Markdown
asmo page write today <<'MD'          # goes at the end; --replace rewrites the page; --after b2 | top places it
## Launch notes

Decided to ship **Friday**. Details in the [doc](https://example.com/doc).

| Step | Owner |
| --- | --- |
| Tests | Li |

```mermaid
graph LR
  Build --> Test --> Ship
```

![the mock-up](/Users/me/Desktop/mock.png)
MD
asmo page set today b3 <<< "Decided to ship **Monday**."   # replace one block
asmo page rm today b5 b6
asmo attach ~/Desktop/photo.jpg --day today --caption "whiteboard"
````

- Supported: headings, bold, italic, strike, `code`, links, bullet and numbered lists, `- [ ]` checkboxes, quotes,
  tables, fenced code, mermaid diagrams in a `mermaid` code fence (drawn as pictures; a mistake in the diagram
  comes back as an error to fix), and pictures by file path or URL.
- Block ids are positions: read the page right before `set` / `rm`.
- A picture already on the page reads back as `![…](asmo-image:N)`; keep that text to keep the picture.

Many days at once (a journal or an old planner being brought in): list what exists, then import in one go.

```bash
asmo pages 2021-01-01 2026-10-31        # which days have a page: day, length, first line
asmo page import --file pages.json      # {"YYYY-MM-DD": "Markdown", …}; only days with no page yet
asmo page import --replace --file pages.json   # rewrite those days (--append adds below instead)
```

- One save and one `asmo undo` for the whole import; check `asmo pages` before replacing anything.
- Plain text from elsewhere: escape Markdown characters (`\*`, `\_`, `\|`, `\#`, a leading `-` or `1.`) so it reads
  literally, and separate lines with a blank line.

## Important dates

```bash
asmo dates
asmo date add "Mum's birthday" --on 03-08 --lunar               # --kind birthday | anniversary | holiday
asmo date add "Li's birthday" --on 06-17 --zone America/New_York
asmo date set 4778 --zone Asia/Shanghai                         # also --title, --on, --kind, --lunar
asmo date rm 4778
```

- A date comes back every year. `--year YYYY` makes it a one-time date in that year only; it is not a birth year.
- `--zone` is where the day is counted (a time zone name, or `device` for wherever this Mac is). Birthdays are in
  China time unless set otherwise. A date kept in another zone shows on the local day and time it begins there:
  a birthday on the 22nd in China is at 11:00 on the 21st in New York. `asmo day` gives that as `"begins"` and
  `"dayThere"`. Each one is also put in Apple Calendar at that moment, with an alert.
- A lunar date imported together with a Gregorian one (`"also": "11-19"`) shows on both.

## Notes (the user's notes: Markdown files, an Obsidian vault)

Besides the days, 逐日 keeps the user's notes (accounts, spending, study notes, ideas) as Markdown files in a
folder. They use Obsidian syntax, and 逐日 draws all of it in place: `[[Note]]` links, `![[picture.png]]` pictures,
`![[Other note]]` / `![[Other note#Heading]]` embeds, `- [ ]` tasks, `## headings` (listed in the sidebar), tables,
callouts (`> [!tip] Title` then `> lines`), fenced code (coloured), `$x^2$` and `$$` blocks (KaTeX), ```` ```mermaid ````
diagrams, `[^1]` footnotes, `%%comments%%`. Drawings are Obsidian Excalidraw files (`name.excalidraw.md`, embedded as
`![[name.excalidraw]]`); don't write their JSON by hand, the user draws them in the app.

```bash
asmo notes                         # every note, by path inside the folder
asmo notes 个人                    # the notes in one folder
asmo note 账号                     # a note's Markdown, by name or by path ("个人/账号")
asmo note k7m29qxa4d               # …or by the permanent id the user copied (「复制笔记 ID」; `id:` in its properties)
asmo note 长期目标                  # the user's long-term goals (top-level lines) and their steps (nested), shown at the top of today and written there in place; a step put on today is an ordinary to-do
asmo note write 个人/想法 --new <<'MD'
## 一个想法
- [ ] 先做这个
MD
asmo note write 想法 --append <<< "- 再加一条"     # add at the end
asmo note search 选课               # names containing it, and lines that do
asmo note mv 想法 归档/旧想法         # rename / move; [[links]] to it follow
asmo note rm 归档/旧想法              # to the Trash
asmo import notion ~/Downloads/Export.zip   # a Notion "Markdown & CSV" export → 导入/Notion
asmo import evernote ~/Downloads/*.enex     # Evernote exports → 导入/印象笔记
asmo import apple-notes                     # everything in Apple Notes → 导入/Apple 备忘录 (macOS asks the user once)
```

- Private notes (in 个人/, or with `private: true` in their frontmatter) are read only with the user's OK: the
  first `asmo note` on one asks them in 逐日's Agents tab and fails; read it again after they allow it. Never open a
  private note's file directly (cat, an editor, a search over the folder) to get around this.
- Write the note as the whole Markdown file (`--append` to add, never rewrite a note to add one line).
- A schedule item belongs on a day (`asmo add`); a note is for what isn't tied to a day.
- To join a to-do to a note, put `[[Note name]]` in its title (`asmo add "Prepare the talk [[Talk outline]]"`): the
  user clicks it in the days to open the note. The phone shows the title without the link.
- The folder syncs with GitHub by itself (the phone reads it with Obsidian); nothing to do for that.

## Routines (repeating items)

```bash
asmo routines
asmo routine add "Stretch" --on weekdays --time 08:00     # daily | weekdays | weekends | mon,thu
asmo routine done 27f4 --day today                        # done | skip | clear, for one day
asmo routine stop 27f4                                    # ends it from today on
```

## Questions for the user (yes/no, not to-dos)

When your work needs the user's decision later ("keep this rule?", "publish this draft?"), don't put it on a day:
ask it, and it waits in 逐日's Agents tab (under your project and session when you pass `--project` and `--session`),
where the user answers ✓ / ✗ when they look.

```bash
asmo ask "把周报改成每周五发？" --id myapp:weekly --from MyApp --why "上周你说周一太赶" \
  --suggest yes --reason "周五有完整一周的数据" --tags 设置 --yes 改 --no 不改 --project MyApp
echo '[{"id":"myapp:a","title":"…","why":"…","suggest":"no","reason":"…"}]' | asmo ask --json --from MyApp
asmo answers --from MyApp       # answered ones, oldest first: "answer" is yes or no
asmo ask rm myapp:weekly        # after acting on the answer (or when it was settled some other way)
asmo questions --from MyApp     # still waiting
```

Write the title, why and reason in the user's language, plainly; give your suggestion. Same id = the same question
(updated in place). Read answers back, act on them, then `ask rm` them.

## Rules

- The days are the user's own: put there only what they wrote or asked you to put there. Anything you generate for
  them (a step only they can do, a question, your session's to-do list) goes to the Agents tab: questions with
  `asmo ask`, hand-offs with the session tool that feeds the tab (e.g. `rosetta handoff`), never `asmo add`.

- `asmo undo` takes back the last change made with asmo (repeat for earlier ones), until the app is restarted.
  Still, delete only what the user asked to remove.
- Items with `"appleCalendar": true` mirror Apple Calendar and can't be changed here.
- Stay in the background: use `asmo open` only when the user asks to see the app.
- After changing things, tell the user briefly what is now on which day (titles and times, not ids).
