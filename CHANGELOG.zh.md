# 更新记录

逐日（ASMO）的每个版本，新的在前。下载在 [GitHub Releases](https://github.com/realAllenSong/ASMO/releases)。English: [CHANGELOG.md](CHANGELOG.md)

## 2.18.6 · 2026-12-27

### 亮点
- agent 的命令中途断开，逐日照常运行。以前可能会直接退出。
- 逐日保存笔记的那一刻，别处也改了同一篇：两边的内容都留着，打开的笔记马上显示新内容。
- 甘特图、时间线这类很宽的图，最多画到原来的两倍大，图里的字看得清了。

### 改动
- agent 的命令偶尔一直等不到回答，现在都会有回答。
- 画不完的图 12 秒后停下，后面的图照常画。
- 流程图的方框可以用「1.」或「-」开头，象限图的坐标轴可以写中文。
- 日程里已经画好的图保持原来的大小，重新写一次才会变。笔记里的图会自己更新。
- 内置的 mermaid 更新到 11.17.2，KaTeX 更新到 0.19.0，包含两边的安全修复。

## 2.18.5 · 2026-12-27

### 亮点
- 设置里可以一键找回从逐日拿掉的日程，日历的选择也回到最初，写的内容不变。

### 改动
- 按钮在 设置 →「Apple 日历」→「恢复最初的显示」，旁边有「撤销」。Apple 日历里的内容不变。

## 2.18.4 · 2026-12-27

### 亮点
- 写字时页面不再自己往下滑，日历里有跨好几天的日程也一样。
- 通讯录里的人名，两边不再出现方框。
- 在 macOS 15、26 和 27 上，打开都停在今天。

### 改动
- 跨几天的日程，经过的每一天都有自己的一行。删掉其中一行，整个日程从逐日里拿掉，按 ⌘Z 全部回来。
- 日历同步进来，或者 agent 在别的日子加了内容，你正在写的那一行留在原处。
- 接了鼠标，或者设成一直显示滚动条，页面也不会重新换行。
- 日历标题里有换行或制表符时，显示成一行。没有标题的写作「日程」。
- 用方向键走到页面最底下，光标不再跑出窗口。

## 2.18.3 · 2026-12-26

### 亮点
- 离开这一行才识别时间，还在写的时候不会动。
- 早上已经有安排，再写「8点到10点」，记的是晚上 20:00。
- 不想要的时间，按一次删除键或一次 ⌘Z 就没了。
- 每个空日子都有一个圆点，点进去就能写。

### 改动
- 按回车、点到别处或离开逐日，这一行才认出时间、排到位置。写到一半停下来，什么都不变。
- 写了「早上」「9am」或 08:00，就一定是早上，不管那天还有什么安排。
- 多认几种写法：「下午3-5 上课」「晚上八到十」「9-11 备课」。「3-5 个人来」还是原来的字。
- ⌘Z 之后保留你写的原文，改了里面的时间才会再认一次。
- 右键点时间，可以换成早上或晚上，也可以去掉。
- 在行首按删除键：子项退一级，空行删掉，有字的行接到上一行。
- 「明天」开头的行，离开之后才挪到明天，按一次 ⌘Z 就回来。
- 修复：一行自动排好之后按 ⌘Z，可能会删掉第二天的日期，还会弄乱条目。

## 2.18.2 · 2026-12-23

### 亮点
- 设置过程不再闪屏：打开就是引导，选语言时文字直接换过去。
- 恢复时每台 Mac 只列一份最新的备份，更早的点一下就能看到。

### 改动
- 在引导里选语言，不再退出重开，菜单栏也跟着换。
- 安装窗口会等逐日的窗口出来再消失。
- 删掉逐日再装，这台 Mac 用的还是同一个备份文件夹。如果没有恢复、直接重新开始，旧备份会另外留着，不会被覆盖。

## 2.18.1 · 2026-12-23

### 亮点
- 安装只要双击一次：逐日自己放进「应用程序」，然后自动打开。

### 改动
- 磁盘映像里只有一个图标，不用再拖。双击它，逐日会放进「应用程序」、自动打开，并推出映像；中间那个「安装」按钮去掉了。

## 2.18 · 2026-12-23

### 亮点
- 引导先问语言，再问你是不是老用户：老用户直接选从哪里找回，新用户一步步设置。
- 走了新用户的流程也没关系，设置里随时能把以前的内容找回来。
- 逐日只留一种外观：深色。流程图和手绘图也跟着变深。

### 改动
- 引导的第一屏选中文或英文，选了马上生效。每个问题点一下答案就往下走，随时能退回上一步。
- 找回以前的内容：选 Obsidian 笔记库、文件夹或 GitHub，先看每份备份里有什么，再恢复。这台 Mac 上现有的日程会先另存一份。
- 修复：恢复备份后，以前导入的历史不会再被重复写进每天的页面。
- 浅色外观和它的设置去掉了。图片文件本身不变，复制到别处的日程图还是白底。
- Agents 只给最近在这台 Mac 上用过 Claude Code 或 Codex（或装了 Rosetta）的人显示。

## 2.17 · 2026-12-23

### 亮点
- 安装只要双击：逐日会自己放进「应用程序」。
- 全新的引导，一屏只做一件事，日历当场就能连上，最后给你一页可以随便改的示例。
- 以前用过逐日？引导会找到你的备份，把内容放回来。
- 半屏和各种尺寸的 MacBook 上，窗口都好用。

### 改动
- 提供磁盘映像（DMG）下载；从别处打开逐日时，它会提出把自己移到「应用程序」。
- 引导铺满整个窗口，一步做完就自己往下走。生日用选的，公历农历都行。第一天带着几行示例，告诉你这一页怎么用；点一下就能清掉，也不会同步到手机。
- 换了新 Mac 或重新安装：引导会在 Obsidian 笔记库、你选的笔记文件夹或 GitHub 里找日程备份，先列出每份里有什么，再由你选。
- 刚重新装好的逐日，不会再从 Apple 日历和提醒事项里删掉不是它写的内容；引导结束之前什么都不同步。
- 来自日历的行可以像别的行一样删掉，在它后面按回车就是普通的圆点。
- 空白页面上的字不再叠在一起。窗口窄的时候，顶栏改用图标，月份目录自动收起。

## 2.16 · 2026-12-22

### 亮点
- 更新之后，逐日会在你没在写东西的时候，用几行字告诉你这次有什么新变化，只说一次。
- 想再看，随时在 设置 ▸ 更新 ▸ 新功能 里打开。

### 改动
- 新版本第一次打开时，弹出一个小窗「已更新到 2.16」：这一版的亮点、完整更新记录的链接和一个「好」。你在专注写作或正在打字时它会等一等；只出现一次；跳过了几个版本就合在一起，新的在前。全新安装不弹。文字跟随 app 的语言，随 app 一起装好，离线也能看。
- 更新时保留上一个版本：新版本打不开的话，会自己退回旧版，在设置里说明，而且不再推送这个版本（下一个版本照常）。

## 2.15.1 · 2026-12-21

### 亮点
- 在中国大陆，更新改为优先从魔搭（ModelScope）下载，更快。

### 改动
- 中国大陆的更新先从魔搭（ModelScope）下载，再到国内镜像，最后 GitHub；其他地方先走 GitHub。三处都会问，取其中最新的版本；每次下载照样核对 SHA-256 和开发者签名。

## 2.15 · 2026-12-21

### 亮点
- 长期目标放在今天的最上面：点一下展开，直接在那里改。
- 更新在后台悄悄下好；点右上角「重启以更新」，或者退出时自动装上。
- 在「提醒事项」里加的待办，能读懂「2-3点 开会」这样的时间。
- 长笔记滑到底更顺。

### 改动
- 长期目标放在今天的最上面、日期之上。收起时是一行目标名；展开后每个目标带着它的每一步，分两栏排得一样高（窗口很宽时三栏），超过十步的目标会把后面的收起来。点任何一处就直接在那里改，圆点和 Tab 都能用；点外面或按 esc 就好。它们存在一篇笔记 长期目标.md 里，agent 用 `asmo note 长期目标` 就能读和改。
- 更新像 Claude 的 Mac app：打开时和之后每四小时悄悄检查，新版本在后台下载并校验好，右上角出现「重启以更新」；不点的话，退出时自动装上。中国大陆从国内镜像下载，其他地方从 GitHub，互为备用，两边都用同一个 SHA-256 校验。
- 在「提醒事项」里加的待办，会像在页面上写的一样被读懂：「2-3点 开会」变成 14:00 到 15:00 的「开会」。
- 长笔记快速一滑就能到底；在笔记里打字不再每次保存都重画日程。

## 2.14.4 · 2026-12-19

- 笔记里的列表和常见笔记软件一样：光标在行里任何位置，Tab / ⇧Tab 都能缩进或退回一级；在圆点后按删除键先退一级，最外层变回普通文字；空的子项按回车退出一级。正在写的那一行，圆点和勾选框也一直画着。
- 在笔记名字里按回车，直接进到正文第一行。
- 标签或笔记右键「复制笔记 ID」：一个存在笔记属性里的永久 ID。改名、挪文件夹后 `asmo note <ID>` 照样找得到，可以直接交给 agent。
- agent 改了你开着的笔记，标签里马上显示；你正好在里面打字时，你写的和 agent 写的都保留。

## 2.14.3 · 2026-12-15

- 日程改成普通的圆点编辑器：每写一行就是一个事项，Tab / ⇧Tab 任意层级缩进，⌘Z 和普通编辑器一样撤销。唯一自动的是按时间排：有时间的排在前面，带时间的子事项留在上级下面。不合并、不改挂、不删行，整理撤销条也去掉了。
- 你、agent 和提醒事项同时改，不再互相覆盖：在别的日子删掉的行留在那天，agent 设的时间在你改名后还在，挪动的段落保持顺序，删掉的例行能用 ⌘Z 找回。
- 输入法还在选字时 agent 会等你，它改页面时引用和图片留在原位。
- 搜索笔记不再卡打字：800 篇笔记约 10 毫秒，原来每打一个字要一秒左右。

## 2.14.2 · 2026-12-11

- 点 logo 进专注写作（⌘\ 也可以），收起侧栏；搜索挪到右上角「复制 Markdown」旁边。
- 笔记里的提示框只用文字排版：一行浅灰粗体标题，没有彩色底框；点进去改也保持排好的样子。
- 表格改完按 ⌘Z 后，表格保持表格，点格子能接着改。

## 2.14.1 · 2026-12-10

- 笔记里的表格直接在格子里改：点一下格子就能写，表格保持表格的样子；Tab、↩ 和方向键在格子间移动，最后一格按 Tab 加一行，右键可以加删行列，一次撤销。
- ⌘+ / ⌘- / ⌘0 缩放整页，日程和笔记一起，下次打开保持。

## 2.14 · 2026-12-08

- 日程会备份到笔记文件夹的 `.asmo` 里，笔记用 Git 同步的话会一起推到你的私有仓库。备份在改动后自动进行，也可以在设置里或用 `asmo backup` 手动备份。
- 新 Mac 可以在欢迎页「从 GitHub 恢复」：克隆笔记仓库，并在打开前把日程放回去。
- 笔记打开后是标签页（⌘W 关闭，⌘⇧[ ] 切换）；笔记首页列出最近的笔记，带位置和时间。

## 2.13.1 · 2026-12-07

- ⌘F 换成了逐日自己的查找栏：所有结果都高亮、显示第几个、区分大小写、替换和全部替换，页面变化时结果跟着更新。

## 2.13 · 2026-12-07

- 专注写作：顶栏按钮或 ⌘\ 收起侧边栏，只留工具栏和页面，笔记的目录显示在页边。
- 私密笔记：「个人」里的笔记或标了 `private: true` 的笔记，agent 要读得先在 Agents 里问你，允许后半小时内可读；搜索不会返回它们的内容。
- ⌘F 页内查找：日程和笔记里都能用（查找、替换、下一个）。

## 2.12.3 · 2026-12-07

- 新加的子项会留在你写它的那一项下面。之前，如果光标停在事项之间继续写，它可能被挪到最下面，挂到当天最后一项下面。
- 事项或子项折行时，第二行和自己的文字对齐。

## 2.12.2 · 2026-11-30

- **切换时界面不再跳。** 在日程、笔记和 Agents 之间切换，窗口不再晃动：不管有没有格式工具栏，顶栏都是同一个高度；打开 Agents 时侧边栏留在原处；两个侧边栏的表头对齐；中间的页面淡入淡出。

## 2.12.1 · 2026-11-30

- **英文界面补全：** 英文模式下，新用户引导、看图窗口、日程里的链接和设置的一部分还是中文，现在都翻译好了。
- **agent 可以帮你设置：** `asmo doctor`（MCP `setup_status`）说明逐日现在的设置情况（日历和提醒事项权限、新提醒和新日程默认进哪里、笔记文件夹、连上了哪些 agent），以及还要你自己做的事；`asmo notes use 文件夹`（MCP `use_notes_folder`）设置笔记文件夹。

## 2.12 · 2026-11-29

- **把其他 App 的笔记搬过来。** 设置 ▸ 笔记 ▸ 从其他笔记 App 导入（新用户引导里也有，以及 `asmo import`、MCP 工具 `import_notes`）：Notion 的导出、Apple 备忘录里的全部笔记、印象笔记的导出，都变成 Markdown，放进笔记文件夹的「导入/<App 名>」，Obsidian 也能打开。Notion 加在文件名后面的 id 去掉，页面之间的链接跟着改好，数据库变成表格；Apple 备忘录和印象笔记的图片、文件夹、标签和日期都保留。原来的 App 里什么都不改。
- **新用户引导会检查新待办进哪里。** 没选列表新建的提醒或日程如果进的不是「逐日」（那样逐日永远看不到），引导和设置里会说清楚，并告诉你在 Mac 和 iPhone 上去哪里改。「逐日」列表和日历会马上建好，方便直接选。
- **没装 Rosetta 也能用 Agents 标签。** 逐日会自己读 Claude Code 和 Codex 的会话文件：谁在干活、你在那里最后说了什么、它在哪个 App 里，以及「去会话」。交接事项和记忆审核仍来自 Rosetta。
- 设置里不再说待办存在一个叫 ASMO 的列表里。

## 2.11 · 2026-11-29

- **Agents 标签不再跟你数数。** 开头一句话说谁在干活；只有出现你还没看过的新事时，左边栏按钮上才亮一个小红点；Dock 图标上也不再显示数字。
- **在干活的会话会呼吸**：一个慢慢呼吸的小点，你在那里最后说的话，它所在的 App，和「去会话」：直接打开那个会话本身。Claude 桌面版、Codex 桌面版用 App 自己的链接打开，终端里的跳到它的标签页，已经停了的在新终端窗口里接着它。
- **不用再打勾。** 会话留给你的事就是它下面的一行字（点一下看说明，「去处理」回到那个会话）。做完了，agent 会把它关掉，这一行就淡出。已经不在运行的会话留下的事收在「早一些留下的」里，三天后自己收起；空闲的会话也收起来。
- **在手机上新加的东西更快到 Mac。** 逐日每分钟、以及每次回到前台时，都会主动向 iCloud 要日历和提醒事项的新变化，不再干等 iCloud 推过来；逐日自己刚写完时恰好到的手机改动，也不会再拖到下一次检查。`asmo mirror` 还会告诉你：没选列表时，新提醒、新日程默认进哪个列表和日历。只有进了「逐日」列表和日历的，才会出现在逐日里。
- 计划、做完的步骤、「换计划时没再提」都从这个标签里拿掉了。agent 提的问题（比如 Rosetta 的记忆审核）仍在这里回答。

## 2.10 · 2026-11-29

- **agent 留给你的一切，放进单独的一个标签。** 左边栏多一个按钮（⌘3）：开头一句话说清现状（「1 个会话在干活，1 个留下了没做完的事，9 件事在等你。」），下面按项目列出各个 coding agent 会话（Claude Code、Codex、Cursor、Antigravity、Gemini CLI），每个会话下面是它留给你的事和它的计划：要你勾掉的交接事项（勾掉后当天留在原处、划掉显示，再点一下就取消）、点 ✓ 或 ✗ 回答的是非题、停在问你的问题上的会话、做完的步骤、没做完的事（「交给我」变成交接事项，「不用了」不再显示）。可以回到会话所在的终端或 iTerm 标签页、所在的 App，已经停了的就在终端里接着它；也可以复制继续命令。逐日不会给 agent 发送任何内容，agent 生成的东西也不会放进你的日程。装了 `rosetta` 时用 `rosetta sessions --json`，也可以换成别的命令或 JSON 文件（见 README）。
- **agent 的提问也挪进了这个标签**，放在提问的项目和会话下面（`asmo ask --project --session`）；两者都没写的，比如 Rosetta 的记忆审核，在最上面单独一组，带「全部按建议」。规划旁边的小窗口去掉了；Dock 图标上的数字照旧。
- **生日和其他每年的日子，和手机双向同步。** 每个日子在「逐日」日历里是一个每年重复的日程（全天；如果是按别处时间过的，比如在中国过的生日，就从那边的零点开始）：在手机上改名字或改日子，逐日跟着改；在手机上删掉，逐日里也删掉；在逐日里改，手机跟着变。通讯录生日日历当天已经有的生日，不会再写一遍。农历日子每年落在不同的公历日期，仍然一次往前写一个。
- **改动马上写进日历和提醒事项。** 以前改动后要等 4 秒才写出去，现在大约半秒内就提交（`asmo mirror` 会显示上一次用了多久，以及「逐日」日历和列表在哪个账户里：只有手机上也有的账户才会同步到手机）。
- **不会再冒出「✦ New Event」「✦ 奶奶生日」这样的待办。** 日子里显示的生日或日历日程，以前可能被当成待办再存一遍，有时一下子冒出很多条、日期在一年以后。现在显示出来的这类行永远不会变成待办。
- 逐日的测试和截图运行不会再碰你的日历和提醒事项。
- **笔记文件夹卡住时，逐日不再跟着卡住。** 笔记改在后台读取，一次只读一遍；文件夹卡住时（iCloud 同步的桌面正在下载、磁盘很慢），规划和所有 `asmo` 命令照常响应，等文件夹恢复后笔记再跟上。

## 2.9.1 · 2026-11-27

- **agent 的问题，点 ✓ 或 ✗ 就回答。** 需要你拍板的事（要不要记住一条规则、要不要发布一份草稿）不再变成待办，而是作为卡片放进规划旁边的一个小窗口：要决定什么、为什么问、它建议怎么做。点 ✓ 或 ✗，或者「全部按建议」一次处理完；「撤销」可以收回回答。小窗口只在逐日在前台时出现，切走就隐藏；Dock 图标上的数字是还在等你的问题数，左边栏的按钮可以再打开它。agent 用 `asmo ask`（或 MCP 工具 `ask_user`）提问，用 `asmo answers` 读回你的回答。

## 2.9 · 2026-11-26

- **新用户引导**（只出现一次，设置里可以重新打开）：逐日是什么；连上日历和提醒事项，先说清为什么，再选要一起显示的日历；笔记放哪（自动找到桌面、文稿或 Obsidian 的 iCloud 文件夹里的笔记库，原样使用，也可以选别的或新建）；生日和纪念日；几个常用快捷键。
- **你自己的日历显示在对应的日子里**（只读）：节假日、航班、别人发来的邀请。逐日自己的日历不会被读回来，不会重复。
- 没经过你同意，逐日不会自己打开笔记文件夹，也不会一启动就要日历权限；以前就在用的人照旧。

## 2.8.3 · 2026-11-26

- **点一下图片就放大，像手机看图一样：** 图片、图表、公式在窗口里放大，周围变暗。捏合或 ⌘+ / ⌘− 缩放，拖动平移，双击放大或还原；底部可以拷贝、存储、用「预览」打开或编辑源码。点旁边或按 Esc 关闭。
- 笔记里的图表放多大都清楚。

## 2.8.2 · 2026-11-26

- **图片、图表、公式、表格上都有一排按钮：** 鼠标移上去，右上角出现放大查看、拷贝、编辑源码和更多。单击图片、图表或公式也不会再把它变回源码。
- 深色模式下的朱红更沉一些，更接近图标的颜色。

## 2.8.1 · 2026-11-26

- **配色跟着新图标：** 时间、今天和主要按钮用朱红；浅色是暖纸色，深色是暖墨色（不再是偏紫的灰）。给文字标紫的颜色仍是紫色。
- 网站、使用指南和分享卡片也换成了同一套颜色。

## 2.8 · 2026-11-25

**新图标，笔记更好读**

- **新图标：** 一笔朱红的太阳从纸上升起。
- **再宽的表格也画成表格：** 列宽按内容分，放不下就在单元格里换行；提示框里的表格也一样。点一下表格就能改源码。
- **图片、图表、公式、表格：** 双击看大图（放大缩小、适合窗口、原始大小、拷贝、存储、用「预览」打开）。右键可以拷贝、存储、在访达中显示、改大小（小、中、适合一栏，写成 Obsidian 的 `![[图片|240]]`），或者编辑、拷贝源码。
- **提示框和引用里的列表、勾选框、小标题**都画出来了，`> >` 嵌套引用也认。
- **目录回到正文左边：** 列出大的章节，读到哪一节就展开哪一节。

## 2.7.1 · 2026-11-23

- 选中一行划掉、再点别处之后，上面不再留下一根残留的线。

## 2.7 · 2026-11-22

**日程和笔记连起来**

- **在日程的一行里打 `#`**，弹出小菜单：让这一行重复（每天、工作日、每周、每月），存成每年的生日或纪念日，或者连到一篇笔记（已有的，或新建一篇以这一行命名的）。
- **日程里的 `[[笔记]]` 链接**：点一下就在这一行旁边的小窗口里打开，直接写；也有按钮全屏打开到笔记里。手机上这一行不显示链接，笔记名写在备注里。
- **改过的时间会重新整理**：把事项里的「5点到7点」改成「5点到7点半」，光标离开后就显示成 17:00–19:30。
- **出行**：「今天」跟着电脑的时区走；事项在日历里保持钟面上的时间（在北京 14:00 还是 14:00）。生日照旧在它所在时区那天开始的时刻提醒。
- 停笔后多等一会儿（8 秒）再自动整理。
- 选中一行划掉之后，不再留下选中的残影。
- 「7-8 点」「19:00点」不会再在文字里留下一个「点」。

## 2.6 · 2026-11-22

**笔记，一步到位**

- **笔记首页：** 接着写的、从以前的笔记里翻出的几段话（每天换几篇）、所有分类一目了然；顶上可以搜索笔记和日程。
- **工具栏设段落样式：** 正文、标题 1–4（⌥⌘0–4），像石墨文档一样。打开的笔记的标题列在侧边栏这篇下面，点一下就跳过去，正在读的那节会标出来。
- **全局搜索：** ⌘P 找笔记名、任何笔记里的一行、任何一天的待办，打开就停在那一行。
- **就地画出来：** 表格、提示框（`> [!tip]`）、代码上色、脚注、公式（`$…$`、`$$`，app 自带 KaTeX）、mermaid 图表、嵌入另一篇笔记（`![[笔记]]`）。
- **内置 Excalidraw 画板：** 打开笔记库里的画板或从工具栏新建，保存格式和 Obsidian 的 Excalidraw 插件一样；嵌了画板的笔记会把它显示成图。
- 笔记的标题和正文在同一栏，跟着一起滚动。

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

- 2点到3点, 2-3点, 2到3点, 2~3点, 二到三点, 两点到三点, 2点钟
- 2:00-3:00, 14：00-15：00, 下午2点到3点, 2pm-3pm, 2-3pm
- 2点半到3点, 2-3点半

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
