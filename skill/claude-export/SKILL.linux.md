---
name: claude-export
description: Export the current Claude Code session (transcript as HTML and Markdown, images, uploads, scratch files) into one folder on the Desktop.
disable-model-invocation: true
allowed-tools:
  - Bash({{SCRIPT_PATH}} *)
---

Run this command exactly once, then tell the user the folder path it printed and the list of what is in it. Do nothing else.

```
{{SCRIPT_PATH}} ${CLAUDE_SESSION_ID}
```

If the user passed a folder as an argument ($ARGUMENTS), append `--out "<that folder>"` to the command.
