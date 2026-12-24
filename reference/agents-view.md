# The Agents view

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

[Back to the README](../README.md)
