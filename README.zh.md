<p align="center">
  <img src="assets/icon.png" width="80" alt="逐日图标" />
</p>

<h1 align="center">逐日 · ASMO</h1>

<p align="center">
  像写文档一样用的 macOS 计划本，coding agent 也能直接操作。<br/>
  把每一天写在同一页长文档里；待办自动进 Apple 日历和提醒事项，手机上也能看到。<br/>
  免费开源。不用注册，没有自己的服务器，app 里不跑任何模型。
</p>

<p align="center">
  <a href="README.md">English</a> · <a href="https://asmo.entropinia.com/">网站</a> · <a href="https://github.com/realAllenSong/ASMO/releases/latest">下载</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0-blue.svg" alt="AGPL-3.0 许可" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2015%2B-brightgreen" alt="平台：macOS 15 及以上" />
  <a href="https://github.com/realAllenSong/ASMO/releases/latest"><img src="https://img.shields.io/github/v/release/realAllenSong/ASMO?color=orange" alt="最新版本" /></a>
  <a href="https://github.com/realAllenSong/ASMO/releases"><img src="https://img.shields.io/github/downloads/realAllenSong/ASMO/total?color=blue" alt="下载量" /></a>
  <a href="https://www.opensourcealternatives.to"><img src="https://www.opensourcealternatives.to/badge-osa.svg" alt="As seen on Open Source Alternatives" height="20" /></a>
</p>

<p align="center">
  <img src="assets/demo.gif" width="800" alt="左边是和 agent 的对话；右边逐日的文档随着 agent 添加跑步、电话和一页问题而更新" />
  <br/><sub>左边的对话面板是为这段动图绘制的；右边的 app 画面是同样的命令执行时逐日的真实快照，内容为虚构。</sub>
</p>

---

逐日是一页长长的文档，排成日记的样子：每天的日期在左边一栏，那天的事就写在旁边。每一天里，每一行都是一个圆点事项，照你写的原样保存，按 Tab 缩到上一行下面。带时间的一行进日程，时间怎么写都认（「2-3点」「二到三点」「2pm-3pm」，写在行首或行尾），有时间的事项按时间排在前面。逐日只按时间挪动事项，别的都不动；标题和引用保留为笔记。划掉一行或者点一下前面的圆点，就算完成。

事项会放进 Apple 日历（有时间的）和提醒事项（其余的），在一个叫「逐日」的日历和列表里，再通过 iCloud 到你的 iPhone、手表和其他设备。同步是双向的：在手机上打勾、改时间、删除或新建，几秒内文档就跟着变。

`asmo` 命令是另一条路。任何能运行 shell 命令的 agent（Claude Code、Codex）都可以读取和修改你的每一天：添加和移动事项、打勾，用 Markdown 写当天的页面，包括图片、表格和图表。没有 shell 的应用（比如 Claude 桌面版）通过 MCP 服务获得同样的能力。app 本身不运行任何语言模型：思考由你已经在用的 agent 完成，逐日只按收到的内容原样保存。

<p align="center">
  <img src="assets/document-zh.png" width="800" alt="逐日的文档：今天带时间和重复标签的事项、一条划掉的已完成事项，下面是含勾选清单和流程图的笔记，再往下是之后几天；左边是按月份的目录" />
  <br/><sub>文档界面，内容是虚构的。</sub>
</p>

<p align="center">
  <img src="assets/notes-home-zh.png" width="800" alt="逐日的笔记首页：搜索笔记和日程的输入框、接着写的笔记卡片、从以前的笔记里翻出的几段话，以及每个分类和里面的笔记" />
  <br/><sub>笔记首页：接着写的、翻到以前写的、所有分类一目了然。</sub>
</p>

<p align="center">
  <img src="assets/notes-zh.png" width="800" alt="逐日里打开的一篇笔记：正文左边是它的目录，正文有提示框、画成表格的表格、行内公式和公式块，以及一张 mermaid 图" />
  <br/><sub>一篇笔记：表格、提示框、公式和图表就地画出来，底下全是普通的 Markdown，Obsidian 也能打开。</sub>
</p>

## 2.18.2 新功能

- **双击一次就装好**：逐日自己放进「应用程序」并打开，不用拖。
- **全新的引导**：不闪屏。先选语言，文字直接换过去；再选新用户还是老用户。新用户当场连上日历，最后有一页可以随便改的示例。
- **找回以前的内容**：选备份在哪里（Obsidian 笔记库、任意文件夹、GitHub），内容就回来，每台 Mac 只列最新一份；之后在设置里也能找回。
- **只有深色**：流程图和手绘图也一样。
- **长期目标在今天最上面（2.15）**：长期目标和它们的每一步放在每天的待办之上，收成一行或展开成整齐的几栏，点一下就地修改。

2.17 让窗口在半屏和各种 MacBook 上都好用；2.16 会在更新后告诉你变了什么；2.15 带来了后台自动更新；2.14 带来了日程备份、新 Mac 一步恢复和笔记标签页；2.13 带来了专注写作、私密笔记和 ⌘F 查找。全部更新：[更新记录](CHANGELOG.zh.md) · [Releases](https://github.com/realAllenSong/ASMO/releases)

## 功能

- **一页文档：** 每天按顺序排在一个可以滚动的页面里，今天在最上面，往下滚会一直接着往后排，未来每一天都可以直接写。今天之前的每一天也都在，不管有没有写东西。侧边栏的目录按年份分组、可以折叠，按月份跳转，包括未来两年，**本月** 一键回到这个月。
- **普通的圆点编辑器：** 每写一行就是一个事项，Tab / ⇧Tab 任意层级缩进，⌘Z 和普通编辑器一样撤销。只有时间会挪动事项：有时间的按时间排在前面，带时间的子事项留在它的上级下面。不合并、不改挂、不改字；标题、引用和图片照原样保留。没说上午还是下午的时间按习惯读：一点到六点是下午；今天已经过去的上午时间算晚上（晚上 7 点写「10 点」就是晚上 10 点）。
- **笔记：** 日程旁边的一个 Markdown 文件夹，放所有不属于某一天的东西，所以 Obsidian 的笔记库直接能用。笔记首页列出接着写的笔记、从以前写的笔记里翻出的几段话（每天换几篇），以及每个分类和里面的笔记。笔记直接编辑 Markdown，带实时预览（光标所在的行才露出符号）：像石墨文档一样，在工具栏里选正文、标题 1–4，打开的笔记的标题就列在侧边栏这篇下面，点一下就跳过去；`[[链接]]` 边打边提示，`![[图片]]`（可以粘贴或拖进来），勾选清单、高亮，表格画成表格，提示框（`> [!tip]`），代码上色，脚注，公式（`$…$` 和 `$$`，由 app 自带的 KaTeX 绘制），mermaid 图表，还能把另一篇笔记嵌进来（`![[笔记]]`）。
- **把笔记搬过来：** 任何 Markdown 文件夹都能直接用（Obsidian、Logseq、Bear 导出的、Typora、iA Writer）。其他 App 的笔记，在 **设置 ▸ 笔记 ▸ 从其他笔记 App 导入**（或新用户引导、`asmo import`）里搬成 Markdown，放进「导入/<App 名>」：Notion 的导出（「Markdown & CSV」：去掉 Notion 加在每个名字后面的 id，页面之间的链接跟着改好，每个数据库变成一张表格）、Apple 备忘录里的全部笔记（macOS 会问一次；上锁的不导入）、印象笔记的导出（.enex，图片和标签都带上）。原来的 App 里什么都不改。石墨、飞书、语雀没有批量导出 Markdown 的办法：把页面导出成 Markdown，放进笔记文件夹就行。
- **画板：** 内置 Excalidraw。打开笔记库里的画板，或者从工具栏新建一张，保存的格式和 Obsidian 的 Excalidraw 插件一样，同一个文件在那边也能打开；嵌了画板的笔记会把它显示成图。
- **日程和笔记连起来：** 在日程的一行里打 `#`，会弹出一个小菜单：让这一行重复（每天、工作日、每周、每月），存成每年的生日或纪念日，或者连到一篇笔记，可以是已有的，也可以新建一篇以这一行命名的。行里的 `[[笔记]]` 点一下，就在旁边的小窗口里打开，直接写，也有按钮全屏打开。手机上这一行不显示链接，笔记名写在备注里。
- **全局搜索：** ⌘P 按名字找笔记、找任何一篇笔记里的一行、找任何一天的待办，打开就停在那一行。
- **笔记通过 Git 同步：** 如果笔记文件夹是一个 Git 仓库，会自动提交、拉取和推送，手机上的 Obsidian 也能看到你写的。日程从来不进 Git，它们同步到 Apple 日历和提醒事项。
- **格式：** 在日程里，工具栏有加粗、斜体、下划线、删除线、高亮、颜色、标题、列表、勾选框、链接和图片，也可以边写边用 Markdown。在笔记里，工具栏写的是 Markdown：段落样式、列表、引用、提示框、表格、公式、代码、画板。
- **重复不用记语法：** 点重复按钮，把这一行变成例行事项：每天、工作日、每周这一天，或每月这一号。例行事项可以单独跳过某一天。
- **子任务：** 事项最多嵌套三层；缩进的一行属于上面那一行。
- **重要日子，按对方的时区：** 生日、纪念日和节日每年自动出现，支持公历和农历。每个日子有自己的时区，在那边这一天开始的时刻出现：中国 22 号的生日，在纽约是 21 号上午 11 点。它会在那一刻写进 Apple 日历，并带提醒。
- **Apple 日历和提醒事项，双向同步：** 从今天起，有时间的事项是日历日程，其余是提醒事项。例行事项也在里面，往后一周每天一条：在手机上勾掉，这里那一天就算完成。在那边做的修改会回来，包括在「逐日」列表或日历里新建的。没做完的待办顺延到今天时，提醒也跟着移过来，所以手机上每件事只有一条。完成的事项保留为已完成。
- **`asmo` 命令：** 以上全部都可以从命令行完成，返回 JSON，也能一次导入几年的页面（`asmo page import`）。agent 操作时，打开的窗口会实时更新。
- **Markdown 页面：** agent 用 Markdown 写笔记：标题、强调、链接、列表、勾选框、引用、表格、代码块、图片（本地路径或网址），以及 mermaid 图表，由 app 自带的 mermaid 绘制。
- **撤销：** `asmo undo` 撤回 agent 的上一次修改，可以连续撤回，直到 app 重启为止。
- **自动更新：** 新版本点一下就装好：逐日在国内检查我们的镜像，其他地区检查 GitHub Releases，然后原地替换自己。
- **中文和英文：** 界面跟随系统，也可以在设置里选语言。你写的内容不会被翻译。
- **隐私：** 数据是你 Mac 上的一个本地文件。逐日没有服务器，也没有账号；到其他设备的内容走的是你自己 iCloud 里的日历和提醒事项。

## 安装

要求：Apple 芯片的 Mac，macOS 15 及以上。

用 Homebrew：

```sh
brew install --cask realallensong/tap/asmo
```

（如果 Homebrew 说这个 tap 未被信任，先运行一次 `brew trust realallensong/tap`，再运行上面这行。）装的是同一个经过公证的 App，之后它会自己更新。

或者手动：

1. 从[官网](https://asmo.entropinia.com/?lang=zh)（国内走魔搭，其他地区走 dl.entropinia.com）或 [Releases](https://github.com/realAllenSong/ASMO/releases/latest) 下载 `ASMO-v….dmg`。它用 Developer ID 签名，并经过 Apple 公证。
2. 打开它，双击里面的 **逐日**：它会自己放进「应用程序」并打开。就这样。

打开时，逐日会自己连好这台 Mac 上的助手：把 `asmo` 命令放到 `~/.local/bin`，给 Claude Code 和 Codex 装上 skill（已安装时），并把 MCP 服务注册到 Claude 桌面版（已安装时；重启一次 Claude 桌面版即可加载）。**设置 ▸ AI 助手** 里能看到哪些已经连上。

## 更新

逐日打开后不久、以及之后每四小时检查一次新版本：中国大陆从国内镜像（魔搭，其次 dl.entropinia.com），其他地方从 GitHub Releases，互为备用。有新版本时在后台下载并校验（和公布的 SHA-256 一致，并且由同一位开发者签名），然后右上角出现 **重启以更新**：点一下马上换成新版本，或者继续用，退出时自动装上。**设置 ▸ 更新** 里也有 **检查更新**。你的数据保存在 `~/Library/Application Support/ASMO`，更新不会动它。

### 从源码构建

需要 Xcode 26：

```bash
git clone https://github.com/realAllenSong/ASMO.git
cd ASMO
script/install.sh      # 构建、替换 /Applications/ASMO.app，并装好 asmo、skill 和 MCP 配置
```

`script/release.sh` 构建签名并公证的磁盘映像和 zip（需要 Developer ID 证书和 notarytool 配置）。iPhone 版可以从同一份源码构建（`script/install-iphone.sh`，需要你自己的 Apple 开发者团队），但 agent 功能目前只在 Mac 上。在手机 app 能直接同步之前，手机上请用日历和提醒事项。

## 让 agent 来用

安装之后，在任意目录开一个新的 Claude Code 或 Codex 会话，直接说：

> 今晚九点到十点我要跑步，明天下午三点和小李通电话聊租约。把要问的租约问题写到明天的页面上，做成勾选清单。

agent 会找到 `asmo` 这个 skill，读取相关的日子，再写入修改。你也可以自己运行命令：

```bash
asmo today                                   # 事项（含子任务）、例行事项、重要日子和页面
asmo add "和小李聊租约" --day tomorrow --time 15:00 --end 15:30
asmo set 3f9a --time 16:00                   # id 可以只写前 4 位以上
asmo done 3f9a
asmo list today +7 --open                    # 这一周还没完成的
asmo routine add "交房租" --on monthly:1      # daily、weekdays、mon,thu、monthly…
asmo mirror                                  # 立刻和日历、提醒事项同步一次
asmo undo
```

一次添加多条（可带子任务），从标准输入传 JSON：

```bash
asmo add --json --day today <<'EOF'
[{"title": "发布新版本", "time": "10:00", "end": "12:00",
  "subtasks": [{"title": "跑测试"}, {"title": "写更新说明"}]},
 {"title": "健身", "time": "18:30"}]
EOF
```

用 Markdown 写某一天的页面：

````bash
asmo page write today <<'MD'
## 发布计划

今天发布 **v1.0**。

```mermaid
graph LR
  A[测试] --> B[更新说明] --> C[打标签] --> D[发布]
```

| 步骤 | 负责人 |
| --- | --- |
| 测试 | 小梅 |

![设计稿](~/Desktop/mock.png)
MD
asmo page today                # 页面按块列出：b1、b2……每块带它的 Markdown
asmo page set today b2 <<< "**v1.0** 改到周一发布。"
asmo attach ~/Desktop/photo.jpg --day today --caption "白板"
````

笔记也一样：

```bash
asmo notes                                   # 全部笔记和路径
asmo note 'Launch plan'                      # 它的 Markdown
asmo note write Ideas --append <<< "- 一个新想法"
asmo note search 定价
```

`asmo help` 列出全部命令，包括例行事项和重要日子。

### MCP

`asmo mcp` 是一个走标准输入输出的 MCP 服务，以工具的形式提供同样的能力（`day`、`add_tasks`、`update_task`、`write_page`、`undo` 等）。安装脚本会把它注册到 Claude 桌面版；其他 MCP 客户端可以加上：

```json
{ "mcpServers": { "asmo": { "command": "/Users/you/.local/bin/asmo", "args": ["mcp"] } } }
```

### Agents 视图

agent 为你生成的一切都放在单独的一个标签里（左边栏的对话气泡按钮，或 ⌘3），从不出现在日程的日子里，日程只属于你自己。这里不跟你数数：开头一句话说谁在干活（「ASMO、Rosetta和Open-Jarvis正在干活。」）；只有出现你还没看过的新事时，左边栏按钮上才亮一个小红点。

- **正在干活**：每个在干活的会话，前面一个呼吸的小点，写着你在那里最后说的话、它所在的 App，和「去会话」：直接打开那个会话本身。Claude 桌面版、Codex 桌面版用 App 自己的链接打开；终端里的跳到它的标签页；已经停了的，开一个终端窗口接着它。
- 每个会话下面，是它留给你的事（只有你能做的：安装、授权、审阅、拍板），就是一行行的字；点一下看说明，「去处理」回到那个会话。不用打勾：做完了，agent 会把它关掉，这一行就淡出。
- **停下来了，等你接手**：停在一个问你的问题上的会话，或停下时还有没做完的事。
- **早一些留下的**（收起）：已经不在运行的会话留给你的事。没人接着做的，三天后自己收起。
- **空闲的会话**（收起）。
- 只有 agent 用 `asmo ask` 提的问题（比如 Rosetta 的记忆审核）在这里回答，按钮就是问题给的两个选项。

逐日不会给任何 agent 发送内容。

没装 Rosetta 时，逐日自己读这台 Mac 上 Claude Code 和 Codex 的会话文件（最近七天里最新的那些，只读第一行和最后一段）：谁在干活、你在那里最后说了什么、它在哪个 App 里，以及「去会话」。交接事项和记忆审核来自 Rosetta。装了 Rosetta 或指定了别的来源时，逐日运行一个输出会话 JSON 的命令（`rosetta sessions --json`），或者读一个 JSON 文件；在后台线程运行，限时 20 秒：打开这个标签时读一次，显示期间每分钟一次，打开过一次之后每 5 分钟一次。要换来源或者不显示会话，设置一次：

```bash
defaults write com.realallensong.asmo agentsSource "my-sessions --json"     # 一个命令
defaults write com.realallensong.asmo agentsSource ~/state/sessions.json    # 一个文件
defaults write com.realallensong.asmo agentsSource off                      # 不显示会话
```

JSON 格式（除 `sessions` 和每个会话的 `id` 外都可以省略）：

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

`state` 是 `working`、`idle` 或 `ended`；`last_active` 用本地时间或 ISO 8601；`open` 是会话停下时还没做的步骤，`replaced` 是后来换计划时没再提的步骤，`dropped` 表示留下了其中之一，`waiting` 不为空表示它停在一个问你的问题上，`pid` 是还在运行的进程（只用来把它的窗口带到前面）。`resume` 可以给出继续这个会话的命令。交接事项放在它注明的会话下面，没有会话就放在所属项目的最上面。来源若自己排序，就设 `"handoffs_ranked": true`，把排在上限之后的放进 `handoffs_more`：它们折叠成一行「其余 N 条」，逐日也不再按时间收起任何一条（不设时，没人接手的交接事项三天后自己收起）。`handoff_*` 三个命令是逐日勾掉、取消勾掉、把没做完的事变成交接事项的方式：参数逐个填好后直接运行，从不经过 shell；没有这些命令时交接事项只读显示。用 `asmo ask --project P --session ID` 提的问题显示在那个项目和会话下面，没写的放在以提问者命名的项目下。

## 系统要求

- Apple 芯片（M1 及以后）的 Mac，macOS 15 Sequoia 及以上。占用约 22 MB。
- 想在 iPhone 上看到：Mac 和手机都要在 iCloud 里打开「日历」和「提醒事项」。不用 iCloud 的话，在 Mac 上一样都能用。
- 想让 agent 帮你排：装有 Claude Code、Codex 或 Claude 桌面版。逐日本身不需要账号，也不跑任何模型。
- 自己编译：Xcode 26。

## 工作原理

- app 在 `~/Library/Application Support/ASMO` 里监听一个 Unix socket。`asmo` 发送一条 JSON 请求并打印 JSON 回答；app 没在运行时，会先在后台启动它。
- 只有 app 写自己的数据，所以不会有东西在它背后被改动，打开的窗口始终是最新的。
- 页面保存的是编辑器本身产生的那种富文本，所以 agent 写的内容仍然可以手动编辑。图表的源码保存在图片内部，所以页面可以原样读回 Markdown。
- 如果你用自己的 bundle identifier 构建，用 `ASMO_BUNDLE_ID=com.you.asmo` 告诉命令。

## 隐私

逐日自己只发起两种网络请求：检查更新（GitHub Releases，以及我们的镜像 dl.entropinia.com 和 modelscope.cn），以及你粘贴链接时加载预览。日历和提醒事项的同步由 macOS（EventKit）完成，去往存放「逐日」日历和列表的账户，通常是你的 iCloud；可以用 `asmo mirror off` 关掉。页面里用网址引用的图片，由 `asmo` 命令在你的 Mac 上下载。你的 agent 把什么内容发给它的服务商，是你和那个 agent 之间的事；逐日只接收命令。

## 常见问题

### 在手机上加的东西一直没出现

只有进了「逐日」列表和「逐日」日历的东西才会进来。没选列表就新建的提醒、日程会进默认列表，所以把默认列表改成「逐日」：
- iPhone：**设置 ▸ App ▸ 提醒事项 ▸ 默认列表**，以及 **设置 ▸ App ▸ 日历 ▸ 默认日历**。
- Mac：**提醒事项 ▸ 设置 ▸ 默认列表**，以及 **日历 ▸ 设置 ▸ 通用 ▸ 默认日历**。

`asmo mirror` 会立刻同步一次，并告诉你新提醒、新日程默认进哪里（`newRemindersGoTo`、`newEventsGoTo`）。iCloud 把手机上的改动送到 Mac 本身可能要一分钟；逐日每分钟、以及每次切回来时都会主动去要。

### 逐日看不到我的日历或提醒事项

打开 **系统设置 ▸ 隐私与安全性 ▸ 日历**（以及 **提醒事项**），给逐日「完全访问」，然后退出再打开逐日。

### macOS 一直问能不能让逐日打开某个文件夹

逐日直接读写你的笔记文件夹。文件夹在「桌面」或「文稿」里的话，macOS 会问一次，选允许。如果每次更新后都问，说明你用的不是 Releases 或 Homebrew 装的版本（那两种每次签名都一样，答案会被记住）。

### `asmo: command not found`

命令装在 `~/.local/bin`。开一个新的终端窗口；还是找不到的话，把 `~/.local/bin` 加进 PATH，或者打开 **设置 ▸ AI 助手**，那里会重新连好。

### Claude 桌面版里看不到逐日的工具

逐日打开时会注册它的 MCP 服务。把 Claude 桌面版完全退出再打开：它只在启动时读取 MCP 列表。

### Homebrew 说这个 tap 未被信任

先运行一次 `brew trust realallensong/tap`，再运行 `brew install --cask realallensong/tap/asmo`。

## 开发

```bash
swift test                     # 日期、解析和排程规则
script/demo-gif.sh             # 用演示库录制 assets/demo.gif
script/build_and_run.sh        # Debug 构建
script/run_test_store.sh       # 在独立的测试库上运行 Debug 构建
asmo ping --test               # 连接测试库，而不是真实数据
```

app 用 Swift、SwiftUI 和 SwiftData 写成，每天的页面是一个 AppKit 文本视图。`CLI/` 里的命令没有任何依赖。参见 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 许可

[GNU AGPL v3](LICENSE)，署名要求见 [NOTICE](NOTICE)。你可以自由使用、研究、修改和分享逐日。如果分发它或基于它的作品，或通过网络把它提供给别人使用，需要以同样的许可证公开源代码，并保留 [NOTICE](NOTICE) 要求的署名。

**商业授权：**如果想在闭源产品或服务中使用逐日，或需要 AGPL 以外的条款，请[联系我们](mailto:song@entropinia.com)。

## 致谢

图表由 [mermaid](https://github.com/mermaid-js/mermaid)（MIT）绘制，公式由 [KaTeX](https://github.com/KaTeX/KaTeX)（MIT）绘制，画板用的是 [Excalidraw](https://github.com/excalidraw/excalidraw)（MIT），它依赖 [React](https://github.com/facebook/react)（MIT）和 [lz-string](https://github.com/pieroxy/lz-string)（MIT）；这些都随 app 一起分发。
