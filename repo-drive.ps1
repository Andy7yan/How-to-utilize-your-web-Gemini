#Requires -Version 7.4
# Mirror the current Git project to its own Google Drive folder, and bring back files created there.
#
# Load it from your PowerShell profile. The two command names are yours to choose:
#   . /path/to/repo-drive.ps1                                   # drive-push and drive-pull
#   . /path/to/repo-drive.ps1 -PushName gpush -PullName gpull   # names of your own
#
#   <push> [-DryRun] [-Force] [-AllowSensitive] [-Destination remote:folder]
#   <pull> [-DryRun] [-Destination remote:folder]
param(
    [string]$PushName = 'drive-push',
    [string]$PullName = 'drive-pull'
)

function Invoke-Checked {
    # Runs a native command and throws when it fails, so no later step works on a partial result.
    param([string]$Command, [string[]]$Arguments)
    $previous = [Console]::OutputEncoding
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    try { $output = & $Command @Arguments } finally { [Console]::OutputEncoding = $previous }
    if ($LASTEXITCODE -ne 0) { throw "$Command failed with exit code $LASTEXITCODE." }
    $output
}

function Get-RepoDriveContext {
    param([string]$Destination)
    foreach ($tool in 'git', 'rclone') {
        if (-not (Get-Command $tool -ErrorAction Ignore)) { throw "$tool is not installed or not on PATH." }
    }
    $root = git rev-parse --show-toplevel 2>$null
    if ($LASTEXITCODE -ne 0) { throw 'Not inside a Git project.' }

    # Order: -Destination, then this repository's saved setting, then RepoDrive/<owner>/<repository>.
    if (-not $Destination) {
        $Destination = git -C $root config --get repo-drive.destination
        if ($LASTEXITCODE -notin 0, 1) { throw 'Cannot read repo-drive.destination.' }
    }
    if (-not $Destination) {
        $origin = git -C $root config --get remote.origin.url
        if ($LASTEXITCODE -notin 0, 1) { throw 'Cannot read remote.origin.url.' }
        $name = Split-Path $root -Leaf
        if ($origin -match '(?:/|:)([a-zA-Z0-9_.-]+)/([a-zA-Z0-9_.-]+)/?$') {
            $name = $Matches[1] + '/' + ($Matches[2] -replace '\.git$', '')
        }
        $Destination = "gdrive:RepoDrive/$name"
    }
    if ($Destination -notmatch '^[\w.-]+:[^/\s]' -or $Destination.Contains('\') -or
        ($Destination.Split(':', 2)[1] -split '/' -match '^(\s*|\.{1,2}\s*)$')) {
        throw "Use a dedicated folder such as gdrive:RepoDrive/owner/my-project, not '$Destination'."
    }

    # One manifest per destination, inside .git so that it is never committed or uploaded.
    $id = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Destination))).Substring(0, 12)
    $gitDir = Invoke-Checked git @('-C', $root, 'rev-parse', '--absolute-git-dir')
    [pscustomobject]@{
        Root        = $root
        Destination = $Destination
        Manifest    = Join-Path $gitDir "repo-drive/v2-$id.txt"
    }
}

function Read-PathSet([string]$File) {
    $set = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    if (Test-Path -LiteralPath $File) { foreach ($line in [IO.File]::ReadAllLines($File)) { if ($line) { [void]$set.Add($line) } } }
    , $set
}

function Write-PathSet([string]$File, $Paths) {
    [void][IO.Directory]::CreateDirectory((Split-Path $File))
    [IO.File]::WriteAllLines($File, [string[]]@($Paths), [Text.UTF8Encoding]::new($false))
}

function Invoke-RcloneList {
    # Hands rclone an exact list of paths, so names with spaces, brackets or non-English letters need no escaping.
    param([string[]]$Arguments, $Paths)
    $list = [IO.Path]::GetTempFileName()
    try {
        Write-PathSet $list $Paths
        Invoke-Checked rclone ($Arguments + @('--files-from-raw', $list))
    }
    finally { Remove-Item -LiteralPath $list }
}

function Save-RepoDriveState($Repo, $Paths) {
    # Only completed transfers become managed. Keep the last good state on interruption.
    $temp = "$($Repo.Manifest).$([guid]::NewGuid()).tmp"
    try {
        Write-PathSet $temp $Paths
        [IO.File]::Move($temp, $Repo.Manifest, $true)
    } finally { [IO.File]::Delete($temp) }
}

function Assert-RepoDrivePath($Root, [string]$Path) {
    if (!$Path -or $Path -match '[\r\n\\]|(^|/)(\.{1,2}|\.git|)(/|$)' -or
        ($IsWindows -and $Path -match ':|[. ](/|$)')) { throw "Unsafe project path: $Path" }
    $cursor = $Root
    foreach ($part in $Path.Split('/')) {
        $cursor = Join-Path $cursor $part
        $item = Get-Item -LiteralPath $cursor -Force -ErrorAction SilentlyContinue -ErrorVariable problem
        if ($problem -and $problem[0].CategoryInfo.Category -ne 'ObjectNotFound') { throw $problem[0] }
        if (!$item) { break }
        # LinkTarget, not the ReparsePoint attribute or LinkType (hard links): OneDrive and Dropbox mark ordinary files as reparse points.
        if ($item.LinkTarget) { throw "Linked path: $Path" }
    }
}

function Get-RepoDriveRemote($Repo) {
    # JSON keeps each name intact. Refuse ambiguous remote names before copying.
    $json = Invoke-Checked rclone @('lsjson', $Repo.Destination, '--recursive', '--files-only', '--fast-list', '--drive-export-formats', 'md,csv,txt')
    $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in (($json -join "`n") | ConvertFrom-Json)) {
        if ($entry.Path -match '(^|/)\.git(/|$)') { continue }
        if (!$names.Add($entry.Path)) { throw "Duplicate remote path: $($entry.Path)" }
    }
    , $names
}

function Send-RepoDrive {
    [CmdletBinding()]
    param([switch]$DryRun, [switch]$Force, [switch]$AllowSensitive, [string]$Destination)
    $ErrorActionPreference = 'Stop'
    $repo = Get-RepoDriveContext $Destination

    $listed = (Invoke-Checked git @('-C', $repo.Root, 'ls-files', '-z', '--cached', '--others', '--exclude-standard')) -join "`n"
    $files = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($path in $listed.Split([char]0, [StringSplitOptions]::RemoveEmptyEntries)) {
        $local = Join-Path $repo.Root $path
        if (!(Test-Path -LiteralPath $local)) { continue }
        $item = Get-Item -LiteralPath $local -Force
        if ($item.PSIsContainer -or $item.LinkTarget) { Write-Warning "Skipped directory or link: $path"; continue }
        [void]$files.Add($path)
    }
    $extras = git -C $repo.Root config --get-all repo-drive.include
    if ($LASTEXITCODE -notin 0, 1) { throw 'Cannot read repo-drive.include.' }
    foreach ($extra in $extras) {
        $full = [IO.Path]::GetFullPath((Join-Path $repo.Root $extra))
        $relative = [IO.Path]::GetRelativePath($repo.Root, $full).Replace('\', '/')
        Assert-RepoDrivePath $repo.Root $relative
        $item = Get-Item -LiteralPath $full -Force
        $found = if ($item.PSIsContainer) { Get-ChildItem -LiteralPath $full -Recurse -File -Force } else { $item }
        foreach ($file in $found) {
            $path = [IO.Path]::GetRelativePath($repo.Root, $file.FullName).Replace('\', '/')
            if ($path -match '(^|/)\.git(/|$)' -or $file.LinkTarget) { continue }
            [void]$files.Add($path)
        }
    }
    if (!$files.Count) { throw 'No files selected. Nothing changed.' }
    # Exact paths you reviewed and want synced anyway: git config --add repo-drive.allow config/dev.key
    $allowed = [Collections.Generic.HashSet[string]]::new([string[]]@(git -C $repo.Root config --get-all repo-drive.allow), [StringComparer]::Ordinal)
    if ($LASTEXITCODE -notin 0, 1) { throw 'Cannot read repo-drive.allow.' }
    $sensitive = [Collections.Generic.List[string]]::new()
    $unique = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($path in $files) {
        Assert-RepoDrivePath $repo.Root $path
        if (!$unique.Add($path)) { throw "Case collision: $path" }
        if ($path -match '(^|/)(\.env(\..*)?|\.netrc|\.npmrc|\.pypirc|rclone\.conf|id_(rsa|dsa|ecdsa|ed25519)|credentials(\..*)?|client[_-]?secret.*|service[_-]?account.*\.json|secrets?(\..*)?|.*\.(pem|key|p12|pfx|ppk))$' -and
            $path -notmatch '(^|/)\.env\.(example|sample|template|dist)$' -and !$allowed.Contains($path)) {
            $sensitive.Add($path)
            Write-Warning "Potential secret: $path"
        }
    }
    if ($sensitive.Count -and !$DryRun -and !$AllowSensitive) {
        throw 'Potential secrets blocked. Remove them from the selection or review before using -AllowSensitive.'
    }

    $first = !(Test-Path -LiteralPath $repo.Manifest)
    $existing = rclone lsf $repo.Destination --max-depth 1 2>$null
    $status = $LASTEXITCODE
    if ($status -notin 0, 3) { throw "Cannot read $($repo.Destination)." }
    if ($first -and $existing -and !$Force) { throw 'First push to a nonempty folder. Check the destination before using -Force.' }
    $managed = Read-PathSet $repo.Manifest
    $removed = [Collections.Generic.List[string]]::new()
    foreach ($path in $managed) {
        if ($files.Contains($path)) { continue }
        if ($unique.Contains($path)) { throw "Case-only rename: $path. Resolve it before syncing." }
        $local = Join-Path $repo.Root $path
        if (Test-Path -LiteralPath $local) { continue } # Out of scope: leave the remote copy and forget ownership.
        Assert-RepoDrivePath $repo.Root $path
        $removed.Add($path)
    }
    # Paths a push started to upload but did not finish. Their remote copies came from here, so they may be replaced.
    $pendingFile = "$($repo.Manifest).pending"
    $pending = Read-PathSet $pendingFile
    $newPaths = @($files | Where-Object { !$managed.Contains($_) })
    if ($existing -and $newPaths.Count) {
        $remote = Get-RepoDriveRemote $repo
        $conflicts = @($newPaths | Where-Object { $remote.Contains($_) -and !$pending.Contains($_) })
        if ($conflicts.Count) { throw "Unmanaged remote files would be replaced: $($conflicts -join ', '). Rename or move them first." }
    }

    Write-Host "$($repo.Root) -> $($repo.Destination): $($files.Count) files, $($removed.Count) to delete on Drive"
    if ($DryRun) {
        $files | Sort-Object | ForEach-Object { "keep    $_" }
        $removed | Sort-Object | ForEach-Object { "delete  $_" }
        return
    }
    Write-PathSet $pendingFile (@($newPaths) + @($pending))
    Invoke-Checked rclone @('mkdir', $repo.Destination)
    Invoke-RcloneList @('copy', $repo.Root, $repo.Destination, '--fast-list', '--stats', '10s', '--stats-one-line', '--stats-log-level', 'NOTICE') $files
    if ($removed.Count) { Invoke-RcloneList @('delete', $repo.Destination) $removed }
    Save-RepoDriveState $repo $files
    [IO.File]::Delete($pendingFile)
    Write-Host 'Push finished.'
}

function Receive-RepoDrive {
    [CmdletBinding()]
    param([switch]$DryRun, [string]$Destination)
    $ErrorActionPreference = 'Stop'
    $repo = Get-RepoDriveContext $Destination
    if (!(Test-Path -LiteralPath $repo.Manifest)) { throw 'Push once to this destination before pulling.' }
    $remote = Get-RepoDriveRemote $repo
    $managed = Read-PathSet $repo.Manifest
    $new = [Collections.Generic.List[string]]::new()
    foreach ($path in $remote) {
        if ($managed.Contains($path)) { continue }
        Assert-RepoDrivePath $repo.Root $path
        if (!(Test-Path -LiteralPath (Join-Path $repo.Root $path))) { $new.Add($path) }
    }
    Write-Host "$($repo.Destination) -> $($repo.Root): $($new.Count) new files"
    $new | Sort-Object | ForEach-Object { "new     $_" }
    if ($DryRun -or !$new.Count) { return }
    $missing = @()
    try {
        Invoke-RcloneList @('copy', $repo.Destination, $repo.Root, '--ignore-existing', '--drive-export-formats', 'md,csv,txt') $new
    }
    finally {
        # Record every file that arrived, even after a failure, so deleting it later keeps it deleted.
        foreach ($path in $new) {
            if (Test-Path -LiteralPath (Join-Path $repo.Root $path) -PathType Leaf) { [void]$managed.Add($path) } else { $missing += $path }
        }
        Save-RepoDriveState $repo $managed
    }
    if ($missing.Count) { throw "Missing download: $($missing -join ', ')" }
    Write-Host 'Pull finished. Review the new files before using them.'
}

function Register-RepoDriveCommand([string]$Name, [string]$Target) {
    if (-not $Name) { return }
    if ($Name -notmatch '^[A-Za-z_][\w.-]*$') { throw "'$Name' cannot be a command name." }
    $existing = Get-Command $Name -ErrorAction Ignore
    if ($existing -and -not ($existing.CommandType -eq 'Alias' -and $existing.Definition -eq $Target)) {
        throw "Command already exists: $Name. Choose another name."
    }
    Set-Alias -Name $Name -Value $Target -Scope Global
}

Register-RepoDriveCommand $PushName 'Send-RepoDrive'
Register-RepoDriveCommand $PullName 'Receive-RepoDrive'
Remove-Variable PushName, PullName -ErrorAction Ignore
