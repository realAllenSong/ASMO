"""The comparison guides on asmo.entropinia.com. build.py turns each into a page in docs/.

Facts about other apps come from their own pages, listed in `sources`; check them again when `updated` moves.
"""

ASMO = ("https://asmo.entropinia.com/", "ASMO")
REPO = ("https://github.com/realAllenSong/ASMO", "ASMO README")
REPO_ZH = ("https://github.com/realAllenSong/ASMO/blob/main/README.zh.md", "逐日 README")
NP_PRICE = "https://noteplan.co/pricing"
NP_MCP = "https://help.noteplan.co/article/277-how-to-install-the-noteplan-mcp-server"
NP_REMIND = "https://help.noteplan.co/article/282-reminder-task-sync"
NP_EVENTS = "https://help.noteplan.co/article/217-sync-timeblocks-with-your-calendar"
NP_REMOTE = "https://help.noteplan.co/article/283-use-noteplan-in-claude-on-iphone-ipad-and-the-web-remote-connector"
THINGS_MCP = "https://culturedcode.com/things/support/articles/8842121/"
THINGS_CAL = "https://culturedcode.com/things/support/articles/2803583/"
THINGS_APP = "https://apps.apple.com/us/app/things-3/id904280696?mt=12"
TODOIST = "https://www.todoist.com/pricing"
TODOIST_CC = "https://www.todoist.com/help/todoist/todoist-and-ai/use-todoist-in-claude-code-b1USJ4HB3"
SUNSAMA = "https://www.sunsama.com/pricing"
SUNSAMA_MCP = "https://help.sunsama.com/docs/ai/mcp/"
OPENS = "https://opensunsama.com/"
OPENS_GH = "https://github.com/kaijiabo/open-sunsama"
THISDAY = "https://this-day.app/llms-full.txt"
DIDA = "https://help.dida365.com/articles/7438132116019216384"
SP = "https://github.com/super-productivity/super-productivity"
VIK = "https://vikunja.io/pricing/"
VIK_GH = "https://github.com/go-vikunja/vikunja"
ODP = "https://github.com/ivan-lednev/obsidian-day-planner"
AP_LUNAR = "https://support.apple.com/guide/calendar/icl263c22bef/mac"
AP_LUNAR_ZH = "https://support.apple.com/zh-cn/guide/calendar/icl263c22bef/mac"
AP_BDAY = "https://support.apple.com/guide/contacts/adrbk1453/mac"
AP_BDAY_ZH = "https://support.apple.com/zh-cn/guide/contacts/adrbk1453/mac"

GUIDES = [
# ---------------------------------------------------------------- planners with an MCP server
dict(slug="planner-with-mcp-mac", lang="en", updated="2026-12-24", published="2026-12-23",
  kicker="Planners for coding agents",
  h1="Mac planners with an MCP server, compared",
  title="Mac planners with an MCP server, compared (December 2026) | ASMO",
  blurb="ASMO, NotePlan, Things, Todoist, Sunsama, Open Sunsama and ThisDay: where each server runs, and what it costs.",
  desc="Which Mac planners and to-do apps can Claude Code, Codex or Claude use? ASMO, NotePlan, Things, Todoist, Sunsama, Open Sunsama and ThisDay compared on where the MCP server runs, Apple Calendar sync and price.",
  answer="<p>These seven Mac planners each have an official MCP server. Four run it on your Mac: <strong>ASMO</strong>, <strong>NotePlan</strong>, <strong>Things</strong> and <strong>ThisDay</strong>. <strong>Todoist</strong>, <strong>Sunsama</strong> and <strong>Open Sunsama</strong> host theirs, so an agent signs in to your account over the internet. For a free, open-source one that keeps the days on your Mac and syncs both ways with Apple Calendar and Reminders, use ASMO. I make ASMO, so it comes first in the table.</p>",
  head=["", "Where the MCP server runs", "Apple Calendar and Reminders", "Price (US)", "Source code"],
  rows=[
    ["ASMO", "On your Mac. Claude Code and Codex use the <code>asmo</code> command instead", "Both ways: timed items are events, the rest are reminders", "Free", "Open, AGPL-3.0"],
    ["NotePlan", "On your Mac (3.22 and later), plus a remote one for the phone and web", "Time blocks can become events; tasks you send to Reminders sync both ways", "$12 a month or $99 a year", "Closed"],
    ["Things", "On your Mac (3.26 and later, beta), plus a cloud one that adds to-dos", "Shows events; does not send to-dos to Calendar", "$49.99 once for the Mac", "Closed"],
    ["ThisDay", "On your Mac, off until you turn it on", "Shows calendars and Reminders lists; can write tasks to Reminders", "$34.99 once for the Mac, after a trial", "Closed"],
    ["Todoist", "Todoist's server, plus a command line", "Calendars connect through your Todoist account", "Free plan; Pro from $5 a month", "Closed"],
    ["Sunsama", "Sunsama's server", "Works on the calendars connected to your account", "From $17 a month", "Closed"],
    ["Open Sunsama", "Its hosted server, or one you run", "Syncs with iCloud, Google and Outlook calendars", "Free to self-host for personal use", "Public, non-commercial licence"],
  ],
  body="""
<h2>Which one to choose</h2>
<ul>
<li><strong>You work in Claude Code or Codex on one Mac:</strong> ASMO. It installs its command and skill the first time it opens, and <code>asmo undo</code> takes back what an agent changed.</li>
<li><strong>You want full apps on the iPhone and iPad too:</strong> NotePlan, Things or ThisDay. ASMO reaches the phone through Apple's Calendar and Reminders; it has no iPhone app to download.</li>
<li><strong>You also use Windows or Android:</strong> Todoist or Sunsama. ASMO is Mac only.</li>
<li><strong>You want to ask from claude.ai or your phone:</strong> one with a hosted server (Todoist, Sunsama, Open Sunsama, or NotePlan's remote connector). A server on your Mac answers only on your Mac.</li>
</ul>
<h2>On your Mac or on a server</h2>
<p>With a local server the agent starts a program on your Mac and reads the planner there. With a hosted one it signs in to the vendor's copy of your tasks. In both cases, what the agent reads goes to its own model provider as part of the conversation.</p>
<h2>What an agent can do in ASMO</h2>
<p>ASMO 2.18.2 has 36 MCP tools: read a day, add and move to-dos, check them off, write the day's page in Markdown, set routines and yearly dates, search notes, and undo. The same things work from a shell:</p>
<p><code>asmo add "Call Li about the lease" --day tomorrow --time 15:00 --end 15:30</code></p>
<h2>If you only need your calendar</h2>
<p>You can skip the planner. Google has an official Calendar MCP server, and open-source servers such as <a href="https://github.com/FradSer/mcp-server-apple-events" rel="noopener">mcp-server-apple-events</a> give an agent Apple Calendar and Reminders directly.</p>
""",
  faq=[
    ("Which Mac planner works with Claude Code?", "ASMO, NotePlan, Things, Todoist, Sunsama, Open Sunsama and ThisDay all do. ASMO sets itself up for Claude Code the first time it opens; the others are added with a command or a config entry."),
    ("Which of them are free?", "ASMO is free and open source with no account. Todoist has a free plan that includes its MCP server. Open Sunsama can be self-hosted free for personal use."),
    ("Does a planner with an MCP server need its own AI?", "No. The model is the agent you already use. ASMO runs no model at all and stores what it is told."),
  ],
  sources=[REPO, (NP_MCP, "NotePlan: install the MCP server"), (NP_REMIND, "NotePlan: reminders and tasks"), (NP_EVENTS, "NotePlan: time blocks as events"), (NP_PRICE, "NotePlan pricing"), (THINGS_MCP, "Things: using AI apps"), (THINGS_CAL, "Things: connecting your calendars"), (THINGS_APP, "Things 3 on the Mac App Store"), (THISDAY, "ThisDay facts"), (TODOIST, "Todoist pricing"), (TODOIST_CC, "Todoist in Claude Code"), (SUNSAMA, "Sunsama pricing"), (SUNSAMA_MCP, "Sunsama MCP"), (OPENS, "Open Sunsama"), (OPENS_GH, "Open Sunsama on GitHub")]),

dict(slug="planner-with-mcp-mac", lang="zh", updated="2026-12-24", published="2026-12-23",
  kicker="给 agent 用的日程",
  h1="能接 Claude Code 的 Mac 待办和日程软件，对比",
  title="能接 Claude Code 的 Mac 待办和日程软件对比（2026 年 12 月）| 逐日 ASMO",
  blurb="逐日、滴答清单、NotePlan、Things、Todoist、Sunsama：MCP 跑在哪里，和苹果日历怎么同步，多少钱。",
  desc="想让 Claude Code 或 Codex 帮你排日程，用哪个 Mac 软件？逐日、滴答清单、NotePlan、Things、Todoist、Sunsama 对比：MCP 跑在哪里，能不能和苹果日历、提醒事项双向同步，多少钱。",
  answer="<p>这几款都有官方 MCP，Claude Code 和 Codex 都能接。<strong>逐日</strong>、<strong>NotePlan</strong> 和 <strong>Things</strong> 的 MCP 跑在你自己的 Mac 上；<strong>滴答清单</strong>、<strong>Todoist</strong> 和 <strong>Sunsama</strong> 的在他们的服务器上，agent 要登录你的账号。想要免费、开源、不用注册，还能和苹果日历、提醒事项双向同步的，用逐日。逐日是我做的，所以排在表格第一行。</p>",
  head=["", "MCP 跑在哪里", "苹果日历和提醒事项", "价格", "源码"],
  rows=[
    ["逐日", "你的 Mac 上；Claude Code 和 Codex 直接用 <code>asmo</code> 命令", "双向同步：有时间的进日历，其余进提醒事项", "免费", "开源，AGPL-3.0"],
    ["滴答清单", "滴答清单的服务器", "数据在滴答清单账号里", "有免费版，高级会员另付费", "不开源"],
    ["NotePlan", "你的 Mac 上（3.22 起），另有给手机和网页用的远程版", "时间块可以变成日程；发到提醒事项的任务双向同步", "每月 12 美元，或每年 99 美元", "不开源"],
    ["Things", "你的 Mac 上（3.26 起，测试版），另有只能添加待办的云端版", "能显示日程，待办不会写进日历", "Mac 版 49.99 美元，买断（美区）", "不开源"],
    ["Todoist", "Todoist 的服务器，另有命令行工具", "在 Todoist 账号里连接日历", "有免费版；Pro 每月 5 美元起", "不开源"],
    ["Sunsama", "Sunsama 的服务器", "用账号里连接的日历", "每月 17 美元起", "不开源"],
  ],
  body="""
<h2>怎么选</h2>
<ul>
<li><strong>平时就在 Mac 上用 Claude Code 或 Codex：</strong>逐日。第一次打开就把命令和技能装好，agent 改错了，<code>asmo undo</code> 撤回。</li>
<li><strong>手机上也要一个完整的 App：</strong>滴答清单、Things 或 NotePlan。逐日的待办是通过苹果日历和提醒事项到手机上的，目前没有可以下载的 iPhone 版。</li>
<li><strong>还要用 Windows 或安卓：</strong>滴答清单或 Todoist。逐日只有 Mac 版。</li>
<li><strong>想在手机或网页上问 Claude：</strong>选 MCP 在服务器上的。跑在 Mac 上的，只有那台 Mac 能用。</li>
</ul>
<h2>跑在本地和跑在服务器上，差在哪</h2>
<p>跑在本地，agent 在你的 Mac 上启动一个程序，直接读那里的日程。跑在服务器上，agent 登录的是厂商那边保存的数据。两种情况下，agent 读到的内容都会作为对话的一部分，发给它自己的模型服务商。</p>
<h2>agent 在逐日里能做什么</h2>
<p>逐日 2.18.2 有 36 个 MCP 工具：读某一天，加待办、挪时间、勾掉，用 Markdown 写当天的页面，设每天要做的事和每年的日子，搜笔记，撤回。在命令行里也一样：</p>
<p><code>asmo add "和李总谈租约" --day tomorrow --time 15:00 --end 15:30</code></p>
<h2>只想让 agent 读日历</h2>
<p>那可以不装日程软件。Google 有官方的日历 MCP；苹果这边有开源的 <a href="https://github.com/FradSer/mcp-server-apple-events" rel="noopener">mcp-server-apple-events</a>，让 agent 直接读写系统日历和提醒事项。</p>
""",
  faq=[
    ("Claude Code 能接哪些 Mac 日程软件？", "逐日、滴答清单、NotePlan、Things、Todoist 和 Sunsama 都有官方 MCP。逐日第一次打开时会自己给 Claude Code 装好，其余的要加一条命令或者一段配置。"),
    ("哪些是免费的？", "逐日免费开源，不用注册。滴答清单和 Todoist 有免费版。"),
    ("有 MCP 的日程软件，自己要带 AI 吗？", "不用。模型就是你已经在用的 agent。逐日自己不运行任何模型，只按收到的内容保存。"),
  ],
  sources=[REPO_ZH, (DIDA, "滴答清单 MCP"), (NP_MCP, "NotePlan：安装 MCP"), (NP_REMIND, "NotePlan：任务和提醒事项"), (NP_EVENTS, "NotePlan：时间块变成日程"), (NP_PRICE, "NotePlan 价格"), (THINGS_MCP, "Things：接入 AI 应用"), (THINGS_CAL, "Things：连接日历"), (THINGS_APP, "Things 3，Mac App Store"), (TODOIST, "Todoist 价格"), (TODOIST_CC, "在 Claude Code 里用 Todoist"), (SUNSAMA, "Sunsama 价格"), (SUNSAMA_MCP, "Sunsama MCP")]),

# ---------------------------------------------------------------- open source
dict(slug="open-source-planner-mac", lang="en", updated="2026-12-23",
  kicker="Open source on the Mac",
  h1="Open-source planners for Mac, compared",
  title="Open-source planners for Mac, compared (December 2026) | ASMO",
  blurb="ASMO, Super Productivity, Vikunja, Open Sunsama and Obsidian with Day Planner, by licence, account and calendar.",
  desc="Five open or source-available planners that run on a Mac: ASMO, Super Productivity, Vikunja, Open Sunsama and Obsidian with Day Planner. Compared on licence, account, calendar sync, notes and platforms.",
  answer="<p>For a native Mac planner that syncs both ways with Apple Calendar and Reminders, use <strong>ASMO</strong>. For time tracking and focus sessions on any system, <strong>Super Productivity</strong>. For a shared task server you host yourself, <strong>Vikunja</strong>. For a Sunsama-style board, <strong>Open Sunsama</strong>, whose code is public under a non-commercial licence. If you already live in Obsidian, its <strong>Day Planner</strong> plugin adds a timeline. I make ASMO, so it comes first in the table.</p>",
  head=["", "Licence", "Account or server", "Calendars", "Runs on"],
  rows=[
    ["ASMO", "AGPL-3.0", "None", "Apple Calendar and Reminders, both ways", "Mac (Apple silicon, macOS 15 or later)"],
    ["Super Productivity", "MIT", "None", "Shows calendar events on the schedule; basic CalDAV", "Mac, Windows, Linux, iOS, Android, browser"],
    ["Vikunja", "AGPL-3.0", "Your own server, or theirs from €4 a month", "CalDAV", "Browser, with a desktop app"],
    ["Open Sunsama", "Non-commercial licence, code public", "Account, or your own server", "Google, Outlook and iCloud", "Browser, Mac, Windows, Linux"],
    ["Obsidian + Day Planner", "Plugin MIT; Obsidian itself is closed", "None", "Shows internet calendars from an ICS link", "Wherever Obsidian runs"],
  ],
  body="""
<h2>What each is best at</h2>
<ul>
<li><strong>ASMO</strong> is one long page of days, written like a document. A line with a time becomes a calendar event and the rest become reminders, so they reach the phone with no app of its own. Notes are a folder of Markdown files, and an Obsidian vault opens as it is. Claude Code and Codex can drive it through a command line.</li>
<li><strong>Super Productivity</strong> tracks the time each task takes, runs Pomodoro and Flowtime sessions, and pulls in issues from Jira, GitHub, GitLab and others.</li>
<li><strong>Vikunja</strong> is for lists you share: projects, teams, Kanban and Gantt views. Self-hosting is free for any number of users.</li>
<li><strong>Open Sunsama</strong> has a daily board, time blocks and a focus timer, and an MCP server for agents.</li>
<li><strong>Day Planner</strong> keeps the day as plain text in your daily note and draws it as a timeline.</li>
</ul>
<h2>Where ASMO is not the one</h2>
<p>It is Mac only, needs Apple silicon and macOS 15, and has no teams or shared lists. It does not track time.</p>
<h2>Install ASMO</h2>
<p>Download the disk image and double-click ASMO, or run <code>brew install --cask realallensong/tap/asmo</code>. It is signed and notarized by Apple.</p>
""",
  faq=[
    ("Is there an open-source planner that syncs with Apple Calendar?", "Yes. ASMO syncs both ways with Apple Calendar and Reminders: items with a time are events, the rest are reminders, and changes made on the phone come back."),
    ("Is Open Sunsama open source?", "Its code is public, under a licence that allows personal use and asks companies for a commercial one."),
    ("Which of these need no account?", "ASMO, Super Productivity and Obsidian with Day Planner."),
  ],
  sources=[REPO, (SP, "Super Productivity on GitHub"), (VIK, "Vikunja pricing and features"), (VIK_GH, "Vikunja on GitHub"), (OPENS_GH, "Open Sunsama on GitHub"), (ODP, "Obsidian Day Planner on GitHub")]),

dict(slug="open-source-planner-mac", lang="zh", updated="2026-12-23",
  kicker="Mac 上的开源日程",
  h1="Mac 上的开源待办和日程软件，对比",
  title="Mac 上的开源待办和日程软件对比（2026 年 12 月）| 逐日 ASMO",
  blurb="逐日、Super Productivity、Vikunja、Obsidian 加 Day Planner：协议、账号、日历同步。",
  desc="Mac 上能用的开源待办和日程软件：逐日、Super Productivity、Vikunja、Open Sunsama、Obsidian 加 Day Planner。对比开源协议、要不要账号、和日历怎么同步、支持哪些系统。",
  answer="<p>想要原生的 Mac 软件，和苹果日历、提醒事项双向同步，用<strong>逐日</strong>。想记录每件事花了多少时间，用 <strong>Super Productivity</strong>。想自己架服务器，和别人共用清单，用 <strong>Vikunja</strong>。想要 Sunsama 那样的看板，有 <strong>Open Sunsama</strong>，源码公开，但不许商用。已经在用 Obsidian 的，装个 <strong>Day Planner</strong> 插件就有时间线。逐日是我做的，所以排在表格第一行。</p>",
  head=["", "协议", "账号或服务器", "日历", "系统"],
  rows=[
    ["逐日", "AGPL-3.0", "不需要", "苹果日历和提醒事项，双向同步", "Mac（Apple 芯片，macOS 15 起）"],
    ["Super Productivity", "MIT", "不需要", "日程表里能看到日历，基础的 CalDAV", "Mac、Windows、Linux、iOS、安卓、浏览器"],
    ["Vikunja", "AGPL-3.0", "自己架，或用官方的，每月 4 欧元起", "CalDAV", "浏览器，另有桌面版"],
    ["Open Sunsama", "源码公开，不许商用", "要账号，或自己架", "Google、Outlook、iCloud", "浏览器、Mac、Windows、Linux"],
    ["Obsidian + Day Planner", "插件是 MIT，Obsidian 本身不开源", "不需要", "用 ICS 链接显示网络日历", "Obsidian 能装的地方"],
  ],
  body="""
<h2>各自擅长什么</h2>
<ul>
<li><strong>逐日</strong>是一页长长的文档，一天接着一天往下写。写了时间的那行进日历，其余进提醒事项，手机上不用另装 App 就能看到。笔记是一个 Markdown 文件夹，Obsidian 的库直接打开。Claude Code 和 Codex 可以用命令行操作它。</li>
<li><strong>Super Productivity</strong> 会记每个任务用了多久，有番茄钟，还能从 Jira、GitHub、GitLab 导入任务。</li>
<li><strong>Vikunja</strong> 适合多人共用：项目、团队、看板和甘特图都有。自己架不限人数，免费。</li>
<li><strong>Open Sunsama</strong> 有每日看板、时间块和专注计时，也有给 agent 用的 MCP。</li>
<li><strong>Day Planner</strong> 把一天写成日记里的几行字，再画成时间线。</li>
</ul>
<h2>什么时候别选逐日</h2>
<p>它只有 Mac 版，要 Apple 芯片和 macOS 15。没有团队和共享清单，也不计时。</p>
<h2>安装逐日</h2>
<p>下载磁盘映像，双击逐日就装好了；也可以运行 <code>brew install --cask realallensong/tap/asmo</code>。已签名，并通过 Apple 公证。国内从魔搭下载。</p>
""",
  faq=[
    ("有能和苹果日历同步的开源日程软件吗？", "有。逐日和苹果日历、提醒事项双向同步：有时间的是日程，其余是提醒，在手机上改了也会回来。"),
    ("Open Sunsama 是开源的吗？", "源码公开，个人可以免费用，公司使用要另外买商业授权。"),
    ("哪几个不用注册账号？", "逐日、Super Productivity，还有 Obsidian 加 Day Planner。"),
  ],
  sources=[REPO_ZH, (SP, "Super Productivity，GitHub"), (VIK, "Vikunja 价格和功能"), (VIK_GH, "Vikunja，GitHub"), (OPENS_GH, "Open Sunsama，GitHub"), (ODP, "Obsidian Day Planner，GitHub")]),

# ---------------------------------------------------------------- NotePlan
dict(slug="noteplan-alternative", lang="en", updated="2026-12-24", published="2026-12-23",
  kicker="NotePlan alternative",
  h1="A free, open-source alternative to NotePlan",
  title="A free, open-source alternative to NotePlan for Mac | ASMO",
  blurb="Daily pages, Markdown notes and Apple Calendar in both apps. What each has that the other lacks.",
  desc="ASMO is a free, open-source Mac planner with a page for every day, Markdown notes and two-way Apple Calendar and Reminders sync. How it compares with NotePlan on price, sync, notes and AI agents.",
  answer="<p><strong>ASMO</strong> does the core of what NotePlan does on a Mac: a page for every day, to-dos beside your calendar, and Markdown notes in a folder. It is free, open source and needs no account. <strong>NotePlan</strong> costs $12 a month or $99 a year, and has what ASMO lacks: iPhone and iPad apps, a web version, a time-blocking view and plugins. If you plan on a Mac and only check the day on your phone, ASMO covers it.</p>",
  head=["", "ASMO", "NotePlan"],
  rows=[
    ["Price", "Free", "$12 a month or $99 a year"],
    ["Source code", "Open, AGPL-3.0", "Closed"],
    ["Days", "One continuous document, a day after another", "One note per day, plus weekly, monthly and yearly notes"],
    ["Apple Calendar", "Lines with a time become events, both ways", "Events shown beside the note; time blocks become events with Create Events"],
    ["Apple Reminders", "Every other to-do is a reminder, both ways", "A task you send with <code>@remind</code> or the menu, then both ways"],
    ["Notes", "Any Markdown folder; an Obsidian vault opens as it is", "Plain Markdown files in NotePlan's folder"],
    ["Phone", "Through Calendar and Reminders, no app of its own", "iPhone and iPad apps, and the web"],
    ["AI agents", "Command line and local MCP server, with undo", "Local MCP server, plus a remote one for the phone and web"],
  ],
  body="""
<h2>Reasons to pick ASMO</h2>
<ul>
<li><strong>Every to-do reaches the phone by itself.</strong> Each line is a real event or reminder in iCloud as soon as you write it, with nothing to send and nothing to install on the phone.</li>
<li><strong>You write lines, and times are read from them.</strong> "Call Li 3pm" goes on the schedule. “2-3点” works as well.</li>
<li><strong>Your vault stays put.</strong> Point ASMO at an Obsidian folder and both apps edit the same files.</li>
<li><strong>It keeps Chinese lunar dates.</strong> Birthdays by the lunar calendar come back every year, in the person's own time zone.</li>
</ul>
<h2>Reasons to stay with NotePlan</h2>
<ul>
<li>You write long notes on an iPhone or iPad.</li>
<li>You plan by dragging tasks onto a timeline, or by week and month.</li>
<li>You depend on its plugins, templates or shared Spaces.</li>
<li>Your Mac has an Intel chip or runs something older than macOS 15.</li>
</ul>
<h2>Trying it</h2>
<p>ASMO puts its items in a calendar and a list of its own, both named 逐日, so your other calendars are not touched. Notes saved as <code>.md</code> files open as they are. There is no importer for NotePlan tasks.</p>
""",
  faq=[
    ("Is there a free alternative to NotePlan?", "ASMO is free and open source for Mac. It has daily pages, Markdown notes and two-way sync with Apple Calendar and Reminders."),
    ("Does ASMO have an iPhone app?", "Not one you can download. Your to-dos appear in Apple's Calendar and Reminders on the phone, and changes made there come back to the Mac."),
    ("Can Claude Code use both?", "Yes. ASMO installs a command and a skill for Claude Code by itself. NotePlan 3.22 and later has a built-in MCP server you add with a command."),
  ],
  sources=[REPO, (NP_PRICE, "NotePlan pricing"), ("https://noteplan.co/", "NotePlan website"), (NP_MCP, "NotePlan: install the MCP server"), (NP_REMOTE, "NotePlan: remote connector"), (NP_REMIND, "NotePlan: reminders and tasks"), (NP_EVENTS, "NotePlan: time blocks as events")]),

dict(slug="noteplan-alternative", lang="zh", updated="2026-12-24", published="2026-12-23",
  kicker="NotePlan 替代",
  h1="NotePlan 的免费开源替代",
  title="NotePlan 的免费开源替代：Mac 上的逐日 ASMO",
  blurb="都是每天一页、Markdown 笔记、接苹果日历。各自有什么，缺什么。",
  desc="逐日是免费开源的 Mac 日程软件：每天一页，Markdown 笔记，和苹果日历、提醒事项双向同步。和 NotePlan 对比价格、同步、笔记和 AI agent。",
  answer="<p>NotePlan 在 Mac 上的基本用法，<strong>逐日</strong>也有：每天一页，待办和日历放在一起，笔记是文件夹里的 Markdown。逐日免费、开源、不用注册。<strong>NotePlan</strong> 每月 12 美元或每年 99 美元，多出来的是 iPhone 和 iPad 版、网页版、拖动排时间块，还有插件。如果你在 Mac 上写，手机上只是看一眼、勾一下，逐日就够了。</p>",
  head=["", "逐日", "NotePlan"],
  rows=[
    ["价格", "免费", "每月 12 美元，或每年 99 美元"],
    ["源码", "开源，AGPL-3.0", "不开源"],
    ["每一天", "一页长文档，一天接着一天", "每天一篇笔记，另有周、月、年笔记"],
    ["苹果日历", "写了时间的行就是日程，双向同步", "日程显示在笔记旁边；打开 Create Events 后，时间块会变成日程"],
    ["提醒事项", "其余待办都是提醒，双向同步", "用 <code>@remind</code> 或菜单发过去的任务，之后双向同步"],
    ["笔记", "任何 Markdown 文件夹，Obsidian 的库直接打开", "NotePlan 文件夹里的 Markdown 文件"],
    ["手机", "通过系统日历和提醒事项，没有单独的 App", "有 iPhone、iPad 版和网页版"],
    ["AI agent", "命令行和本地 MCP，能撤回", "本地 MCP，另有给手机和网页用的远程版"],
  ],
  body="""
<h2>选逐日的理由</h2>
<ul>
<li><strong>待办自己到手机上。</strong>写下一行，就是 iCloud 里真正的日程或提醒，不用一条条发过去，手机上也不用装什么。</li>
<li><strong>写一行就行，时间它自己认。</strong>“下午3点给李总打电话”进日程，“2-3点”、“二到三点”也认得。</li>
<li><strong>笔记不用搬。</strong>让逐日打开你的 Obsidian 文件夹，两边改的是同一份文件。</li>
<li><strong>认得农历。</strong>农历生日每年都会出现，按对方的时区提醒。</li>
</ul>
<h2>继续用 NotePlan 的理由</h2>
<ul>
<li>你常在 iPhone 或 iPad 上写长笔记。</li>
<li>你习惯把任务拖到时间线上，或者按周、按月做计划。</li>
<li>你离不开它的插件、模板或共享空间。</li>
<li>你的 Mac 是 Intel 芯片，或者系统早于 macOS 15。</li>
</ul>
<h2>想试一下</h2>
<p>逐日的内容放在它自己的日历和列表里，都叫“逐日”，不会动你别的日历。存成 <code>.md</code> 的笔记直接能打开。NotePlan 里的任务没有一键导入。</p>
""",
  faq=[
    ("NotePlan 有免费的替代吗？", "Mac 上可以用逐日，免费开源。每天一页，Markdown 笔记，和苹果日历、提醒事项双向同步。"),
    ("逐日有 iPhone 版吗？", "目前没有可以下载的。待办会出现在手机的系统日历和提醒事项里，在那边改了，Mac 上也会跟着变。"),
    ("Claude Code 两个都能用吗？", "都能。逐日会自己给 Claude Code 装好命令和技能；NotePlan 3.22 起自带 MCP，用一条命令添加。"),
  ],
  sources=[REPO_ZH, (NP_PRICE, "NotePlan 价格"), ("https://noteplan.co/", "NotePlan 官网"), (NP_MCP, "NotePlan：安装 MCP"), (NP_REMOTE, "NotePlan：远程连接"), (NP_REMIND, "NotePlan：任务和提醒事项"), (NP_EVENTS, "NotePlan：时间块变成日程")]),

# ---------------------------------------------------------------- lunar birthdays
dict(slug="lunar-birthday-reminder-mac", lang="en", updated="2026-12-23",
  kicker="Dates that follow the moon",
  h1="Chinese lunar birthday reminders on a Mac",
  title="Chinese lunar birthday reminders on a Mac, in the right time zone | ASMO",
  blurb="Apple's own way, and ASMO's, which counts the day in the time zone where the person lives.",
  desc="How to get a yearly reminder for a Chinese lunar birthday on a Mac: with Apple Contacts and Calendar, or with ASMO, which also counts the day in the person's own time zone.",
  answer="<p>There are two free ways. Apple's <strong>Contacts</strong> has a Lunar Birthday field, and Calendar shows it every year. <strong>ASMO</strong> keeps lunar birthdays too, each in a time zone, so family in China is remembered when the day begins <em>there</em>: a birthday on the 22nd appears at 11:00 on the 21st in New York (noon in summer). If everyone lives where you do, Apple's way is enough.</p>",
  head=["", "ASMO", "Apple Contacts and Calendar"],
  rows=[
    ["Repeats by the lunar calendar", "Yes", "Yes, with the Lunar Birthday field"],
    ["Counts the day where the person lives", "Yes; birthdays are in China time unless you change it", "No such setting in Apple's guide"],
    ["Reaches the phone", "Written to Apple Calendar with an alert", "Birthdays calendar, through iCloud"],
    ["Needs a contact card", "No", "Yes"],
    ["Price", "Free, open source", "Free, built in"],
  ],
  body="""
<h2>With Apple's apps</h2>
<ol>
<li>In Contacts, open the person's card, click <strong>+</strong>, choose <strong>More Fields</strong>, then <strong>Lunar Birthday</strong>, and enter the date.</li>
<li>In Calendar, open Settings, then General, and turn on <strong>Show Birthdays calendar</strong>.</li>
</ol>
<p>Turning on "Show alternate calendar" in the same place only labels days with their lunar date. It does not make an event repeat by the lunar calendar.</p>
<h2>With ASMO</h2>
<p>On any day, type <code>#</code> in a line and choose to keep it every year, or add it from the command line. This one is the 15th of the eighth lunar month:</p>
<p><code>asmo date add "Mum's birthday" --on 08-15 --lunar --zone Asia/Shanghai</code></p>
<p>Your agent can do it for you: "My mother's birthday is the 15th of the eighth lunar month. Remember it every year."</p>
<h2>Two odd cases</h2>
<ul>
<li><strong>The 30th of a lunar month.</strong> Some lunar months have 29 days. ASMO moves the birthday to the last day of that month.</li>
<li><strong>Leap months.</strong> ASMO uses the ordinary month of the same number, once a year.</li>
</ul>
""",
  faq=[
    ("Can a Mac remind me of a lunar birthday every year?", "Yes. Use the Lunar Birthday field in Apple Contacts, or add the date to ASMO as a lunar date."),
    ("My family is in China and I am not. When will I be reminded?", "In ASMO, when the day begins in China. A birthday on the 22nd there shows at 11:00 on the 21st in New York, or at noon during daylight saving time."),
    ("Does it also do anniversaries and holidays?", "Yes. ASMO keeps birthdays, anniversaries and holidays, in the Gregorian or the Chinese lunar calendar."),
  ],
  sources=[REPO, (AP_LUNAR, "Apple: use lunar calendars in Calendar on Mac"), (AP_BDAY, "Apple: add birthdays in Contacts on Mac")]),

dict(slug="lunar-birthday-reminder-mac", lang="zh", updated="2026-12-23",
  kicker="农历的日子",
  h1="Mac 上怎么每年提醒农历生日",
  title="Mac 上怎么每年提醒农历生日，人在国外也不错过 | 逐日 ASMO",
  blurb="苹果自带的办法，和逐日的办法。人在国外，按国内的时间提醒。",
  desc="在 Mac 上每年提醒农历生日的两种免费办法：苹果通讯录加日历，或者逐日。逐日按对方所在的时区算，人在国外，国内那天一开始就提醒你。",
  answer="<p>有两种免费的办法。苹果<strong>通讯录</strong>里有“农历生日”一栏，填好以后，日历每年会显示。<strong>逐日</strong>也能记农历生日，而且每个日子有自己的时区：国内 22 号的生日，在纽约是 21 号上午 11 点提醒（夏令时是中午 12 点），那时国内这一天刚开始。家人都在身边的话，用苹果自带的就够了。</p>",
  head=["", "逐日", "苹果通讯录和日历"],
  rows=[
    ["每年按农历重复", "能", "能，填“农历生日”一栏"],
    ["按对方的时区算", "能，生日默认按国内时间，可以改", "官方说明里没有这个设置"],
    ["手机上能收到", "写进苹果日历，带提醒", "通过 iCloud 的“生日”日历"],
    ["要先建联系人", "不用", "要"],
    ["价格", "免费，开源", "免费，系统自带"],
  ],
  body="""
<h2>用苹果自带的</h2>
<ol>
<li>打开“通讯录”，找到这个人的名片，点 <strong>+</strong>，选“更多信息栏”里的<strong>“农历生日”</strong>，填上日期。</li>
<li>打开“日历”的设置，在“通用”里勾上<strong>“显示生日日历”</strong>。</li>
</ol>
<p>同一个地方的“显示其他历法”，只是在日期旁边标出农历，不会让日程按农历重复。</p>
<h2>用逐日</h2>
<p>在任何一天的行里打 <code>#</code>，选每年都记得；也可以用命令。比如农历八月十五：</p>
<p><code>asmo date add "妈妈生日" --on 08-15 --lunar --zone Asia/Shanghai</code></p>
<p>或者直接跟你的 agent 说：“我妈的生日是农历八月十五，每年提醒我。”</p>
<h2>两种特殊情况</h2>
<ul>
<li><strong>生日在三十。</strong>有的农历月只有 29 天。那一年，逐日会放在那个月的最后一天。</li>
<li><strong>生日在闰月。</strong>逐日按同名的平月算，一年一次。</li>
</ul>
""",
  faq=[
    ("Mac 能每年自动提醒农历生日吗？", "能。在苹果通讯录里填“农历生日”，或者在逐日里加一个农历的日子。"),
    ("家人在国内，我在国外，什么时候提醒？", "逐日在国内那一天开始的时候提醒。国内 22 号的生日，在纽约是 21 号上午 11 点，夏令时是中午 12 点。"),
    ("纪念日和节日也行吗？", "行。逐日能记生日、纪念日和节日，公历、农历都可以。"),
  ],
  sources=[REPO_ZH, (AP_LUNAR_ZH, "Apple：在日历里使用农历"), (AP_BDAY_ZH, "Apple：在通讯录里添加生日")]),
]

# The first guides, written by hand in docs/; build.py only lists and links them.
FIRST = [
  dict(slug="calendar-for-claude-code", zh_slug="claude-code-calendar",
       en=("A calendar Claude Code and Codex can use", "Let Claude Code and Codex read and change your days, with undo."),
       zh=("能让 Claude Code 帮你排日程的日历", "让 Claude Code 和 Codex 读写你的日程，每一步都能撤回。")),
  dict(slug="obsidian-planner", zh_slug="obsidian-planner",
       en=("Days and notes in one app, for Obsidian users", "Open your vault as notes, and plan your days beside them."),
       zh=("Obsidian 用户的日程方案", "直接打开你的库做笔记，日程就放在旁边。")),
]
