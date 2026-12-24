# Agents 视图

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

[回到 README](../README.zh.md)
