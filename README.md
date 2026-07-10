# vtech-save-logs

## Purpose

`vtech-save-logs` saves Copilot chat transcripts into the current workspace with:

1. direct write,
2. transcript markdown,
3. summary and tags,
4. archive strategy.

Default transcript format is human-readable Q/A sections.

## Archive Layout

Under current workspace root:

1. `ChatLogs/YYYY/MM/YYYY-MM-DD-AIChat.md`
2. `ChatLogs/YYYY/MM/YYYY-MM-DD-summary.md`
3. `ChatLogs/manifest.jsonl`

## How It Works

1. Find transcript source (latest jsonl by default).
2. Resolve output targets.
3. Write transcript and summary.
4. Append manifest record.

## Manual Command

```powershell
& "$env:USERPROFILE\.copilot\skills\vtech-save-logs\scripts\save-chatlog.ps1" -WorkspaceRoot (Get-Location).Path
```

Readable format (default):

```powershell
& "$env:USERPROFILE\.copilot\skills\vtech-save-logs\scripts\save-chatlog.ps1" -WorkspaceRoot (Get-Location).Path -Format Readable
```

Raw JSONL format (optional):

```powershell
& "$env:USERPROFILE\.copilot\skills\vtech-save-logs\scripts\save-chatlog.ps1" -WorkspaceRoot (Get-Location).Path -Format Raw
```

## Parameters

1. `-WorkspaceRoot <path>`: target project root.
2. `-SessionId <id>`: choose specific transcript.
3. `-SkipSummary`: do not generate summary file.
4. `-Format Readable|Raw`: output transcript style.
5. `-TranscriptRoot <path>`: override transcript root for non-default VS Code storage.

## Notes

1. This skill is user-level and reusable across projects.
2. Files are written immediately without interactive confirmation.
3. Existing files are updated, not deleted.
4. Compatible with Code stable and Code Insiders transcript locations.
