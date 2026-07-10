---
name: vtech-save-logs
description: Use when user asks to save chat logs, preview save targets, write immediately, generate summaries/tags, and archive into workspace ChatLogs folders.
---

# Chat Log Ops

## Overview

This skill provides a safe, repeatable workflow for chat log persistence:

1. Save transcript markdown to workspace ChatLogs immediately.
2. Generate summary and classification tags.
3. Archive by year/month and append a manifest record.

## When to Use

Use this skill when the user asks to:

1. Save current chat/session logs.
2. Save to current project under ChatLogs.
3. Write immediately without interactive confirmation.
4. Generate summary/tags along with raw transcript.
5. Keep team-shared log archive conventions.

## Workflow

1. Locate workspace root and transcript source.
- Use current workspace folder as target root.
- Default transcript source: latest jsonl under VS Code Copilot transcripts.

2. Resolve output targets.
- Outputs:
  - `ChatLogs/YYYY/MM/YYYY-MM-DD-HHMMSS-<session8>-AIChat.md`
  - `ChatLogs/YYYY/MM/YYYY-MM-DD-HHMMSS-<session8>-summary.md`
  - `ChatLogs/latest-AIChat.md`
  - `ChatLogs/latest-summary.md`
  - `ChatLogs/manifest.jsonl`

3. Write outputs.
- Save transcript markdown with UTF-8 BOM.
- Save summary markdown with metadata and topic tags.
- Append a json line record into manifest.

4. Return completion report.
- List created/updated files.
- Include source transcript path and archive folder.

## Output Rules

1. Write immediately when requested.
2. Use workspace-local `ChatLogs` only.
3. Preserve previous logs; append or create only.
4. Use timestamped naming by default to avoid overwrite after clear/restart.
5. Include transcript session short id in filename for stronger uniqueness and traceability.
6. If duplicate exists in the same second, auto-append sequence suffix (`-01`, `-02`, ...).
7. Keep `latest-*` aliases updated to the newest saved files.
8. Do not ask `Confirm` or `Cancel` before writing.

## Script Entry

Use script:

- `scripts/save-chatlog.ps1`

Recommended call:

```powershell
& "$env:USERPROFILE\.copilot\skills\vtech-save-logs\scripts\save-chatlog.ps1" -WorkspaceRoot (Get-Location).Path
```

Optional params:

1. `-SessionId <id>`: save a specific transcript id.
2. `-SkipSummary`: save transcript only.
3. `-DateOnlyName`: use legacy `YYYY-MM-DD-*` naming (may overwrite).
