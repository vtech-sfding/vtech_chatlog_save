param(
    [string]$WorkspaceRoot = (Get-Location).Path,
    [string]$SessionId,
    [string]$TranscriptRoot,
    [switch]$SkipSummary,
    [switch]$DateOnlyName,
    [ValidateSet('Readable', 'Raw')]
    [string]$Format = 'Readable'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-LatestTranscript {
    param([string]$Root)

    return Get-ChildItem -Path $Root -Recurse -Filter '*.jsonl' -File |
        Where-Object { $_.FullName -like '*\GitHub.copilot-chat\transcripts\*' } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
}

function Get-TranscriptBySessionId {
    param(
        [string]$Root,
        [string]$Id
    )

    return Get-ChildItem -Path $Root -Recurse -Filter "$Id.jsonl" -File |
        Where-Object { $_.FullName -like '*\GitHub.copilot-chat\transcripts\*' } |
        Select-Object -First 1
}

function Get-WorkspaceStorageRoots {
    param([string]$PreferredRoot)

    $roots = New-Object System.Collections.Generic.List[string]

    if (-not [string]::IsNullOrWhiteSpace($PreferredRoot)) {
        $roots.Add($PreferredRoot)
    }

    $roots.Add((Join-Path $env:APPDATA 'Code\User\workspaceStorage'))
    $roots.Add((Join-Path $env:APPDATA 'Code - Insiders\User\workspaceStorage'))

    return ($roots | Select-Object -Unique)
}

function New-Utf8BomEncoding {
    return New-Object System.Text.UTF8Encoding($true)
}

function Convert-ToMarkdownCell {
    param([string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return ''
    }

    $t = $Text.Trim()
    $placeholder = '(No explicit user question captured before this answer)'
    if ($t -eq $placeholder) {
        return ''
    }
    $t = $t.Replace($placeholder, '').Trim()
    $t = $t -replace '\|', '\\|'
    $t = $t -replace "`r`n|`n|`r", '<br>'
    return $t
}

function Convert-ToReadableTime {
    param($Timestamp)

    if ($null -eq $Timestamp) {
        return ''
    }

    $raw = [string]$Timestamp
    if ([string]::IsNullOrWhiteSpace($raw)) {
        return ''
    }

    try {
        return ([datetime]$raw).ToString('yyyy-MM-dd HH:mm:ss')
    }
    catch {
        return $raw.Trim()
    }
}

function Get-ReadableRows {
    param([string]$TranscriptPath)

    $rows = New-Object System.Collections.Generic.List[object]

    Get-Content -Path $TranscriptPath -Encoding UTF8 | ForEach-Object {
        $line = $_
        if ([string]::IsNullOrWhiteSpace($line)) {
            return
        }

        $obj = $null
        try {
            $obj = $line | ConvertFrom-Json -ErrorAction Stop
        }
        catch {
            return
        }

        if ($null -eq $obj -or $null -eq $obj.type -or $null -eq $obj.data) {
            return
        }

        if ($obj.type -eq 'user.message') {
            $q = Convert-ToMarkdownCell ([string]$obj.data.content)
            if (-not [string]::IsNullOrWhiteSpace($q)) {
                $rows.Add([pscustomobject]@{
                    Time = Convert-ToReadableTime $obj.timestamp
                    Role = 'Q'
                    Text = $q
                })
            }
            return
        }

        if ($obj.type -eq 'assistant.message') {
            $a = Convert-ToMarkdownCell ([string]$obj.data.content)
            if ([string]::IsNullOrWhiteSpace($a)) {
                return
            }

            $rows.Add([pscustomobject]@{
                Time = Convert-ToReadableTime $obj.timestamp
                Role = 'A'
                Text = $a
            })
        }
    }

    return $rows
}

function Get-TopicTags {
    param([string]$Content)

    $rules = @(
        @{ Name = 'delphi'; Pattern = 'Delphi|TRS_|TRD_|TQI_|FormShow|AssignJob' },
        @{ Name = 'skill'; Pattern = 'SKILL\.md|skill|workflow|rulebook' },
        @{ Name = 'review'; Pattern = 'review|风险|risk|checklist' },
        @{ Name = 'ui'; Pattern = 'TProfGrid|TVTGrid|FormShow|Button|Grid' },
        @{ Name = 'data'; Pattern = 'SQL|Query|Fetch|Save|RecordSet|Context' }
    )

    $tags = New-Object System.Collections.Generic.List[string]
    foreach ($rule in $rules) {
        if ($Content -match $rule.Pattern) {
            $tags.Add($rule.Name)
        }
    }

    if ($tags.Count -eq 0) {
        $tags.Add('general')
    }

    return ($tags | Select-Object -Unique)
}

$source = $null
$roots = Get-WorkspaceStorageRoots -PreferredRoot $TranscriptRoot
foreach ($root in $roots) {
    if (-not (Test-Path $root)) {
        continue
    }

    if ([string]::IsNullOrWhiteSpace($SessionId)) {
        $source = Get-LatestTranscript -Root $root
    }
    else {
        $source = Get-TranscriptBySessionId -Root $root -Id $SessionId
    }

    if ($null -ne $source) {
        break
    }
}

if ($null -eq $source) {
    throw 'No matching transcript jsonl found.'
}

$today = Get-Date
$dateText = $today.ToString('yyyy-MM-dd')
$timeText = $today.ToString('HHmmss')
$year = $today.ToString('yyyy')
$month = $today.ToString('MM')

$chatLogsRoot = Join-Path $WorkspaceRoot 'ChatLogs'
$archiveDir = Join-Path $chatLogsRoot (Join-Path $year $month)
$manifestFile = Join-Path $chatLogsRoot 'manifest.jsonl'
$latestChatFile = Join-Path $chatLogsRoot 'latest-AIChat.md'
$latestSummaryFile = Join-Path $chatLogsRoot 'latest-summary.md'

$sessionBase = [System.IO.Path]::GetFileNameWithoutExtension($source.Name)
$sessionShort = ''
if (-not [string]::IsNullOrWhiteSpace($sessionBase)) {
    if ($sessionBase.Length -ge 8) {
        $sessionShort = $sessionBase.Substring(0, 8)
    }
    else {
        $sessionShort = $sessionBase
    }
}

$timeStamp = if ($DateOnlyName) { $dateText } else { "$dateText-$timeText" }
$fileStamp = if ([string]::IsNullOrWhiteSpace($sessionShort)) { $timeStamp } else { "$timeStamp-$sessionShort" }
$chatFile = Join-Path $archiveDir "$fileStamp-AIChat.md"
$summaryFile = Join-Path $archiveDir "$fileStamp-summary.md"

# Ensure we never overwrite an existing chat/summary file pair.
if ((Test-Path $chatFile) -or ((-not $SkipSummary) -and (Test-Path $summaryFile))) {
    $seq = 1
    while ($true) {
        $suffix = ('-{0:D2}' -f $seq)
        $chatCandidate = Join-Path $archiveDir "$fileStamp$suffix-AIChat.md"
        $summaryCandidate = Join-Path $archiveDir "$fileStamp$suffix-summary.md"
        if ((-not (Test-Path $chatCandidate)) -and ($SkipSummary -or (-not (Test-Path $summaryCandidate)))) {
            $chatFile = $chatCandidate
            $summaryFile = $summaryCandidate
            break
        }
        $seq++
    }
}

Write-Output 'Saving chat logs...'

New-Item -Path $archiveDir -ItemType Directory -Force | Out-Null

$header = @(
    '# AI Chat Log',
    '',
    "- Date: $dateText",
    "- SavedAt: $($today.ToString('yyyy-MM-dd HH:mm:ss'))",
    "- Source: $($source.FullName)",
    "- Format: $Format",
    '',
    '## Conversation'
)

[System.IO.File]::WriteAllLines($chatFile, $header, (New-Utf8BomEncoding))
$chatWriter = New-Object System.IO.StreamWriter($chatFile, $true, (New-Object System.Text.UTF8Encoding($false)))
try {
    if ($Format -eq 'Raw') {
        $chatWriter.WriteLine()
        $chatWriter.WriteLine('Raw transcript (JSONL):')
        $chatWriter.WriteLine()
        $chatWriter.WriteLine('```jsonl')
        Get-Content -Path $source.FullName -Encoding UTF8 | ForEach-Object {
            $chatWriter.WriteLine($_)
        }
        $chatWriter.WriteLine('```')
    }
    else {
        $rows = Get-ReadableRows -TranscriptPath $source.FullName
        if ($rows.Count -eq 0) {
            $chatWriter.WriteLine()
            $chatWriter.WriteLine('_No readable Q/A content extracted from transcript._')
        }
        else {
            $chatWriter.WriteLine('| Index | Time | A/Q | Data |')
            $chatWriter.WriteLine('| --- | --- | --- | --- |')
            $index = 1
            foreach ($row in $rows) {
                $chatWriter.WriteLine("| $index | $($row.Time) | $($row.Role) | $($row.Text) |")
                $index++
            }
        }
    }
}
finally {
    $chatWriter.Dispose()
}

if (-not $SkipSummary) {
    $raw = Get-Content -Path $source.FullName -Raw -Encoding UTF8
    $tags = Get-TopicTags -Content $raw

    $lineCount = (Get-Content -Path $source.FullName -Encoding UTF8 | Measure-Object -Line).Lines
    $sessionCount = (Select-String -Path $source.FullName -Pattern '"type":"session.start"' -SimpleMatch -Encoding UTF8 | Measure-Object).Count
    $userMsgCount = (Select-String -Path $source.FullName -Pattern '"type":"user.message"' -SimpleMatch -Encoding UTF8 | Measure-Object).Count
    $assistantMsgCount = (Select-String -Path $source.FullName -Pattern '"type":"assistant.message"' -SimpleMatch -Encoding UTF8 | Measure-Object).Count

    $summary = @(
        '# Chat Summary',
        '',
        "- Date: $dateText",
        "- SavedAt: $($today.ToString('yyyy-MM-dd HH:mm:ss'))",
        "- Source: $($source.FullName)",
        "- SessionStartRecords: $sessionCount",
        "- UserMessages: $userMsgCount",
        "- AssistantMessages: $assistantMsgCount",
        "- JSONLLines: $lineCount",
        "- Tags: $($tags -join ', ')",
        '',
        '## Archive Notes',
        '',
        '1. Saved directly without confirmation gate.',
        '2. Stored under ChatLogs/YYYY/MM.',
        '3. Manifest updated for indexing.'
    )

    [System.IO.File]::WriteAllLines($summaryFile, $summary, (New-Utf8BomEncoding))
}

# Keep stable aliases for quickly opening the most recent chat artifacts.
[System.IO.File]::Copy($chatFile, $latestChatFile, $true)
if (-not $SkipSummary) {
    [System.IO.File]::Copy($summaryFile, $latestSummaryFile, $true)
}

$record = [pscustomobject]@{
    timestamp = (Get-Date).ToString('s')
    workspace = $WorkspaceRoot
    transcript = $source.FullName
    sessionId = $sessionBase
    sessionShort = $sessionShort
    chatFile = $chatFile
    summaryFile = $(if ($SkipSummary) { $null } else { $summaryFile })
    latestChatFile = $latestChatFile
    latestSummaryFile = $(if ($SkipSummary) { $null } else { $latestSummaryFile })
    naming = $(if ($DateOnlyName) { 'date-only' } else { 'date-time' })
    format = $Format
}

$recordJson = $record | ConvertTo-Json -Compress
$manifestWriter = New-Object System.IO.StreamWriter($manifestFile, $true, (New-Object System.Text.UTF8Encoding($false)))
try {
    $manifestWriter.WriteLine($recordJson)
}
finally {
    $manifestWriter.Dispose()
}

Write-Output 'Completed:'
Write-Output "- Transcript: $chatFile"
Write-Output "- Format: $Format"
if (-not $SkipSummary) {
    Write-Output "- Summary: $summaryFile"
}
Write-Output "- LatestChat: $latestChatFile"
if (-not $SkipSummary) {
    Write-Output "- LatestSummary: $latestSummaryFile"
}
Write-Output "- Manifest: $manifestFile"
