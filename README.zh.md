<p align="center">
  <img src="assets/icon.png" width="80" alt="逐日图标" />
</p>

<h1 align="center">逐日 · ASMO</h1>

<p align="center">
  写下今天要做的事，手机和 agent 都跟得上。<br/>
  像写文档一样用的 macOS 计划本，和 Apple 日历、提醒事项双向同步，<br/>
  Claude Code、Codex 和任何 MCP 应用都能读写。免费开源，不用注册。
</p>

<p align="center">
  <a href="README.md">English</a> · <a href="https://asmo.entropinia.com/zh/">网站</a> · <a href="https://github.com/realAllenSong/ASMO/releases/latest">下载</a>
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

逐日是一页长长的文档，排成日记的样子：日期在左边，那天的事写在旁边。写下的每一行都是一件事：带时间的进 Apple 日历，其余的进提醒事项，再通过 iCloud 到你的 iPhone 和手表。在手机上勾掉，这一页也跟着变。

agent 用的也是这一页。Claude Code 和 Codex 用 `asmo` 命令，其他应用用 MCP 服务：读某一天，添加、移动事项，用 Markdown 写笔记；改错了，`asmo undo` 撤回。app 本身不运行任何语言模型。

<p align="center">
  <img src="assets/document-zh.png" width="800" alt="逐日的文档：今天带时间和重复标签的事项、一条划掉的已完成事项，下面是含勾选清单和流程图的笔记，再往下是之后几天；左边是按月份的目录" />
  <br/><sub>文档界面，内容是虚构的。</sub>
</p>

**目录：** [细节](#细节) · [2.18.6 新功能](#2186-新功能) · [功能](#功能) · [和别的计划软件对比](#和别的计划软件对比) · [逐日没有什么](#逐日没有什么) · [安装](#安装) · [让 agent 来用](#让-agent-来用) · [隐私](#隐私) · [常见问题](#常见问题) · [遇到问题](#遇到问题)

## 细节

计划本天天要打开，小毛病攒起来最烦人。这些逐日都处理好了。

**写的时候**

- **知道你说的是哪个九点半。** 晚上七点写「9点半到10点 看书」，记的是 21:30；早上八点写，就是 9:30。「2-3点」「二到三点」「2pm-3pm」写在行里哪个位置都认得，「买3个苹果」不会被当成时间。这样的句子，[测试](Tests/TimeRangeFormsTests.swift)里放了 85 条。
- **只有时间会挪动一行。** 有时间的排在前面，按先后来。其余的你放在哪里就在哪里，一个字也不改，⌘Z 和普通编辑器一样。
- **拼音打到一半，不会被打断。** 字还没选好的时候，页面先不刷新，agent 的改动也排队等着。

**在手机上**

- **手机上每件事只有一条。** 没做完的待办顺延到今天，提醒也跟着走。已经过了时间的约会，留在原来那天。
- **在提醒事项里写，也认得。** 在手机的「逐日」列表里写「2-3点 跟小林聊天」，到了 Mac 上就是 14:00 到 15:00 的日程。在那边打的勾这边也算数，中间过了零点也一样。
- **只删自己写进去的。** 逐日只用自己的一个日历和一个列表。重新装一遍，也不会把手机里原有的清空。

**家人和 agent**

- **生日按对方那边的时间算。** 国内 22 号的生日，在纽约是 21 号上午 11 点出现，也就是那边零点。农历生日每年自动换算成当年的日子。
- **一篇笔记，几边一起改。** 你和 agent 同时改了一篇笔记，会[逐行合并](ASMO/Domain/TextMerge.swift)，两边都留下，你的在前。
- **私密笔记要先问你。** agent 通过逐日读私密笔记，得你点头，一次管半小时；搜索也不会把里面的内容给它看。（如果你允许 agent 直接打开那个文件夹，它还是能读到文件。）

**出了岔子**

- **agent 改错了，撤回。** `asmo undo` 先撤最近一次，再撤前一次，最多一百步，直到逐日重启。
- **更新坏了，自己退回去。** 点了「重启以更新」，新版本要在 90 秒内正常打开。没做到，旧版本自己回来，那个版本也不再推给你。
- **换了 Mac，接着写。** 改动之后约半分钟，日程就在笔记文件夹里备份好。新 Mac 上选那个文件夹，或者你自己的私有 GitHub 仓库，内容就回来了。

## 2.18.6 新功能

- **agent 断开也不退出**：agent 的命令中途断开，逐日照常运行。
- **笔记两边都留着**：逐日保存的那一刻别处也改了同一篇，两边的内容都在，打开的笔记马上显示新内容。
- **图里的字看得清**：甘特图、时间线这类很宽的图，最多画到原来的两倍大。
- **日程一键找回**：设置里可以一键找回从逐日拿掉的日程，日历的选择也回到最初，写的内容不变。
- **页面不再乱动**：写字时页面不再自己往下滑，日历里有跨好几天的日程也一样。
- **写完才识别时间**：离开这一行才认，还在写的时候不会动。
- **早上被占了就记晚上**：早上已经有安排，再写「8点到10点」，记的是 20:00。
- **一个键就能退回**：在时间后面按删除键，时间就没了；按 ⌘Z，回到你写的原文。
- **每个空日子都有一个圆点**：点进去就能写。
- **双击一次就装好**：逐日自己放进「应用程序」并打开，不用拖。
- **全新的引导**：先选语言，再选新用户还是老用户。新用户当场连上日历，最后有一页可以随便改的示例。
- **找回以前的内容**：选备份在哪里（Obsidian 笔记库、任意文件夹、GitHub），内容就回来，每台 Mac 只列最新一份。
- **只有深色**：流程图和手绘图也一样。

以前的版本：[更新记录](CHANGELOG.zh.md) · [Releases](https://github.com/realAllenSong/ASMO/releases)

## 功能

**日程**

- **一页文档：** 今天在最上面，往前往后都能一直滚。侧边栏按月份列好，包括未来两年。
- **长期目标：** 目标和它们的每一步放在今天的待办上面，可以收成一行，也可以展开成几栏，就地修改。
- **重复：** 一个按钮，把这一行变成每天、工作日、每周或每月。某一天不做，单独跳过就行。
- **重要日子：** 生日、纪念日和节日每年自动出现，公历农历都行，各按各的时区，在 Apple 日历里带提醒。
- **子任务和格式：** 按 Tab 缩到上一行下面。加粗、颜色、勾选框、链接、图片、表格和 mermaid 图表，哪一天都能放。

**日历、提醒事项和手机**

- **双向同步：** 从今天起，有时间的事项是日历日程，其余是提醒事项。在那边改的、删的、新建的，都会回来。
- **手机上的重复事项：** 往后一周每天一条，勾掉哪天的，就是哪天做完了。

**笔记**

- **一个 Markdown 文件夹：** Obsidian 的笔记库直接能用，两边可以一起改。`[[链接]]`、直接在格子里改的表格、提示框、代码、脚注、公式（KaTeX）和 mermaid，都在你的 Mac 上画出来。
- **和日程连起来：** 在一行里打 `#`，连到一篇笔记，或者新建一篇。日程里的 `[[笔记]]` 点一下，就在旁边的小窗口里打开。
- **画板：** 内置 Excalidraw，保存的格式和 Obsidian 的插件一样。
- **搜索：** ⌘P 找笔记、找笔记里的一行、找任何一天的待办。800 篇笔记搜一遍约 10 毫秒。
- **导入：** Notion、Apple 备忘录和印象笔记的内容转成 Markdown，图片也带上，原来的 App 里什么都不改。Logseq、Bear、Typora、iA Writer 的文件夹直接打开。石墨、飞书、语雀没有批量导出 Markdown 的办法，单篇导出后放进笔记文件夹就行。
- **Git：** 笔记文件夹是仓库的话，每十分钟拉取一次，写完两分钟后推送。拉取有冲突就整个取消，不会留下合并到一半的笔记。

**agent**

- **app 自己装好：** `asmo` 命令、给 Claude Code 和 Codex 的 skill，以及给 Claude 桌面版的 MCP 服务，一共 36 个工具。
- **实时：** agent 写的内容，直接出现在你打开的那一页或那篇笔记里。
- **agent 的事有自己的标签页（⌘3）：** 谁在干活，每个会话给你留了什么，一个按钮打开那个会话。日程只属于你。

**app 本身**

- **小，原生：** 用 Swift 写成，下载约 9 MB，装好约 17 MB。
- **中文和英文：** 界面跟随系统，也可以在设置里选。你写的内容不会被翻译。
- **安静地更新：** 在后台下载，核对公布的 SHA-256 和开发者签名，你点了再装，或者退出时装上。

<p align="center">
  <img src="assets/notes-home-zh.png" width="800" alt="逐日的笔记首页：搜索笔记和日程的输入框、接着写的笔记卡片、从以前的笔记里翻出的几段话，以及每个分类和里面的笔记" />
  <br/><sub>笔记首页：接着写的、翻到以前写的、所有分类一目了然。</sub>
</p>

<p align="center">
  <img src="assets/notes-zh.png" width="800" alt="逐日里打开的一篇笔记：正文左边是它的目录，正文有提示框、画成表格的表格、行内公式和公式块，以及一张 mermaid 图" />
  <br/><sub>一篇笔记：表格、提示框、公式和图表就地画出来，底下全是普通的 Markdown，Obsidian 也能打开。</sub>
</p>

## 和别的计划软件对比

| | 逐日 | NotePlan | Things 3 | Todoist |
| --- | --- | --- | --- | --- |
| 价格 | 免费 | 每月 12 美元，或每年 99 美元 | Mac 版 49.99 美元，买断 | 有免费版；Pro 每月 5 美元起 |
| 源码 | 开源，AGPL-3.0 | 不开源 | 不开源 | 不开源 |
| 日历和提醒事项 | 每条待办都双向同步：有时间的是日程，其余是提醒 | 打开 Create Events 后，时间块变成日程；你发到提醒事项的任务会双向同步 | 能显示日程，待办不会写进日历 | 连接 Google 或 Outlook 日历 |
| coding agent | 命令行和 MCP 都在你的 Mac 上，app 自己装好 | MCP 在你的 Mac 上，另有远程版 | MCP 在你的 Mac 上（测试版），另有只能添加待办的云端版 | MCP 在 Todoist 的服务器上，另有命令行 |
| 手机上 | 在系统的日历和提醒事项里，没有自己的 App | iPhone、iPad 版和网页版 | iPhone、iPad、手表版，另外购买 | iPhone、安卓等都有 |

2026 年 12 月 24 日按各家官方页面核对。NotePlan：[价格](https://noteplan.co/pricing)、[提醒事项](https://help.noteplan.co/article/282-reminder-task-sync)、[日程](https://help.noteplan.co/article/217-sync-timeblocks-with-your-calendar)、[MCP](https://help.noteplan.co/article/277-how-to-install-the-noteplan-mcp-server)。Things：[价格和应用](https://apps.apple.com/us/app/things-3/id904280696?mt=12)、[日历](https://culturedcode.com/things/support/articles/2803583/)、[MCP](https://culturedcode.com/things/support/articles/8842121/)。Todoist：[价格](https://www.todoist.com/pricing)、[日历](https://www.todoist.com/help/articles/use-the-calendar-integration-rCqwLCt3G)、[MCP](https://www.todoist.com/help/todoist/todoist-and-ai/use-todoist-in-claude-code-b1USJ4HB3)、[应用](https://www.todoist.com/downloads)。

手机或 iPad 上也要一个完整的 App，选 **NotePlan** 或 **Things**；习惯在时间线上拖着排，或者按周、按月写计划，选 **NotePlan**；还要用 Windows 或安卓，选 **Todoist**。更多对比在[指南](https://asmo.entropinia.com/zh/guides/)里，也有滴答清单。

## 逐日没有什么

- 没有可以下载的 iPhone 版，手机上用的是系统的日历和提醒事项。
- 不支持 Windows、安卓、Intel 芯片的 Mac，也不支持 macOS 15 之前的系统。
- 没有团队共用的清单，也不记录工时。
- 不能在时间线上拖动排时间块，没有周笔记和月笔记。
- 没有浅色界面。

## 安装

要求：Apple 芯片的 Mac，macOS 15 及以上。

用 Homebrew：

```sh
brew install --cask realallensong/tap/asmo
```

（如果 Homebrew 说这个 tap 未被信任，先运行一次 `brew trust realallensong/tap`，再运行上面这行。）装的是同一个经过公证的 App，之后它会自己更新。

或者手动：

1. 从[官网](https://asmo.entropinia.com/zh/)（国内走魔搭，其他地区走 dl.entropinia.com）或 [Releases](https://github.com/realAllenSong/ASMO/releases/latest) 下载 `ASMO-v….dmg`。它用 Developer ID 签名，并经过 Apple 公证。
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

`asmo mcp` 是一个走标准输入输出的 MCP 服务，以工具的形式提供同样的能力（`day`、`add_tasks`、`update_task`、`write_page`、`undo` 等）。逐日会自己把它注册到 Claude 桌面版；其他 MCP 客户端可以加上：

```json
{ "mcpServers": { "asmo": { "command": "/Users/you/.local/bin/asmo", "args": ["mcp"] } } }
```

### Agents 视图

agent 在做什么，有自己的标签页（⌘3）。开头一句话说谁在干活；每个会话写着你在那里最后说的话、它给你留了什么，还有一个按钮直接打开那个会话。逐日读的是这台 Mac 上 Claude Code 和 Codex 自己的会话文件，不会给任何 agent 发送内容。想换来源或者不显示会话，看 [Agents 视图](reference/agents-view.zh.md)。

## 系统要求

- Apple 芯片（M1 及以后）的 Mac，macOS 15 Sequoia 及以上。占用约 17 MB。
- 想在 iPhone 上看到：Mac 和手机都要在 iCloud 里打开「日历」和「提醒事项」。不用 iCloud 的话，在 Mac 上一样都能用。
- 想让 agent 帮你排：装有 Claude Code、Codex 或 Claude 桌面版。逐日本身不需要账号，也不跑任何模型。
- 自己编译：Xcode 26。

## 工作原理

- app 在 `~/Library/Application Support/ASMO` 里监听一个 Unix socket。`asmo` 发送一条 JSON 请求并打印 JSON 回答；app 没在运行时，会先在后台启动它。
- 只有 app 写自己的数据，所以不会有东西在它背后被改动，打开的窗口始终是最新的。
- 页面保存的是编辑器本身产生的那种富文本，所以 agent 写的内容仍然可以手动编辑。图表的源码保存在图片内部，所以页面可以原样读回 Markdown。
- 如果你用自己的 bundle identifier 构建，用 `ASMO_BUNDLE_ID=com.you.asmo` 告诉命令。

## 隐私

逐日没有自己的服务器，日程是一个本地文件。app 只在这几种时候联网：检查更新（GitHub Releases，以及我们的镜像 dl.entropinia.com 和 modelscope.cn；镜像还会告诉它网络在哪个国家，好选近的下载）；你粘贴链接或网页内容时，加载预览和图片；笔记文件夹是 Git 仓库时，和你自己的远程仓库同步。日历和提醒事项的同步由 macOS（EventKit）完成，去往存放「逐日」日历和列表的账户，通常是你的 iCloud；可以用 `asmo mirror off` 关掉。页面里用网址引用的图片，由 `asmo` 命令在你的 Mac 上下载。你的 agent 把什么内容发给它的服务商，是你和那个 agent 之间的事；逐日只接收命令。

## 常见问题

**还能继续用 Obsidian 吗？** 能。让逐日打开你的库，两边改的是同一份 Markdown，画板两边也都能打开。

**app 用 AI 吗？** 不用。理解由你已经在用的 agent 完成，逐日只按收到的内容保存。你手写的行，按日期和时间规则来读。

**有 iPhone 版吗？** 没有可以下载的。你的事项在手机自带的日历和提醒事项里，在那边改了会回来。

**真的免费吗？** 免费，以 AGPL-3.0 协议开源，没有账号、订阅或使用限制。要把代码用在闭源产品里，需要[商业授权](#许可)。

## 遇到问题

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

**商业授权：** 如果想在闭源产品或服务中使用逐日，或需要 AGPL 以外的条款，请[联系我们](mailto:song@entropinia.com)。

## 致谢

图表由 [mermaid](https://github.com/mermaid-js/mermaid)（MIT）绘制，公式由 [KaTeX](https://github.com/KaTeX/KaTeX)（MIT）绘制，画板用的是 [Excalidraw](https://github.com/excalidraw/excalidraw)（MIT），它依赖 [React](https://github.com/facebook/react)（MIT）和 [lz-string](https://github.com/pieroxy/lz-string)（MIT）；这些都随 app 一起分发。
