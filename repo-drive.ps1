#Requires -Version 7.0
# Mirror the current Git project to its own Google Drive folder, and bring back files created there.
#
# Load it from your PowerShell profile. The two command names are yours to choose:
#   . /path/to/repo-drive.ps1                                   # drive-push and drive-pull
#   . /path/to/repo-drive.ps1 -PushName gpush -PullName gpull   # names of your own
#
#   <push> [-DryRun] [-Force] [-Destination remote:folder]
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

    # Order: -Destination, then this repository's saved setting, then RepoDrive/<repository name>.
    if (-not $Destination) { $Destination = git -C $root config --get repo-drive.destination }
    if (-not $Destination) {
        $origin = git -C $root config --get remote.origin.url
        $name = if ($origin) { ($origin.TrimEnd('/') -split '[/:\\]')[-1] -replace '\.git$', '' } else { Split-Path $root -Leaf }
        $Destination = "gdrive:RepoDrive/$name"
    }
    if ($Destination -notmatch '^[^:]+:.*[^/:\s]') { throw "The destination must be a folder such as gdrive:RepoDrive/my-project, not '$Destination'." }

    # One manifest per destination, inside .git so that it is never committed or uploaded.
    $id = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Destination))).Substring(0, 12)
    $gitDir = Invoke-Checked git @('-C', $root, 'rev-parse', '--absolute-git-dir')
    [pscustomobject]@{
        Root        = $root
        Destination = $Destination
        Manifest    = Join-Path $gitDir "repo-drive/$id.txt"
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

function Send-RepoDrive {
    [CmdletBinding()]
    param([switch]$DryRun, [switch]$Force, [string]$Destination)
    $ErrorActionPreference = 'Stop'
    $repo = Get-RepoDriveContext $Destination

    # Git decides the scope: tracked files plus untracked files that .gitignore does not exclude.
    $listed = (Invoke-Checked git @('-C', $repo.Root, 'ls-files', '-z', '--cached', '--others', '--exclude-standard')) -join "`n"
    $files = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($path in $listed.Split([char]0, [StringSplitOptions]::RemoveEmptyEntries)) {
        if ($path -match '[\r\n]') { throw "A file name contains a line break: $path" }
        $item = Get-Item -LiteralPath (Join-Path $repo.Root $path) -Force -ErrorAction Ignore
        if (-not $item) { continue }  # deleted locally, not committed yet
        if ($item.PSIsContainer) { Write-Warning "Skipped nested repository or submodule: $path"; continue }
        if ($item.LinkType -eq 'SymbolicLink') { Write-Warning "Skipped symbolic link: $path"; continue }
        [void]$files.Add($path)
    }

    # Paths that .gitignore excludes but the AI should still read, such as data or results. Set per repository:
    #   git config --add repo-drive.include results
    foreach ($extra in @(git -C $repo.Root config --get-all repo-drive.include 2>$null)) {
        $full = [IO.Path]::GetFullPath((Join-Path $repo.Root $extra))
        $relative = [IO.Path]::GetRelativePath($repo.Root, $full)
        if ($relative -eq '.' -or $relative -match '^\.\.') { throw "repo-drive.include must name a path inside the project, not '$extra'." }
        if (-not (Test-Path -LiteralPath $full)) { throw "repo-drive.include names '$extra', which does not exist. Remove it with: git config --unset repo-drive.include '$extra'" }
        $item = Get-Item -LiteralPath $full -Force
        $found = if ($item.PSIsContainer) { Get-ChildItem -LiteralPath $full -Recurse -File -Force } else { $item }
        foreach ($file in $found) {
            $path = [IO.Path]::GetRelativePath($repo.Root, $file.FullName).Replace('\', '/')
            if ($path -match '(^|/)\.git(/|$)' -or $file.LinkType) { continue }
            [void]$files.Add($path)
        }
    }
    if (-not $files.Count) { throw 'Git lists no files here. Nothing was changed on Drive.' }

    $firstPush = -not (Test-Path -LiteralPath $repo.Manifest)
    if ($firstPush -and -not $Force) {
        $existing = rclone lsf $repo.Destination --max-depth 1 2>$null
        # Exit code 3 means that the folder does not exist yet, which is normal on a first push.
        if ($LASTEXITCODE -notin 0, 3) { throw "Cannot read $($repo.Destination). Run 'rclone lsd $($repo.Destination.Split(':')[0]):' to see why." }
        if ($existing) { throw "$($repo.Destination) already has files, and this clone has never pushed to it. Check that it is the right folder, then use -Force." }
    }

    # Only files that an earlier push uploaded can be deleted, so files created on Drive are safe until they are
    # pulled and pushed. From then on they are project files, and deleting one here deletes it there.
    $uploaded = Read-PathSet $repo.Manifest
    $removed = @($uploaded | Where-Object { -not $files.Contains($_) })

    Write-Host "$($repo.Root) -> $($repo.Destination): $($files.Count) files, $($removed.Count) to delete on Drive"
    if ($DryRun) {
        $files | Sort-Object | ForEach-Object { "keep    $_" }
        $removed | Sort-Object | ForEach-Object { "delete  $_" }
        return
    }

    # Record both sets first: if the upload stops halfway, the next push still knows every file it owns.
    Write-PathSet $repo.Manifest (@($files) + $removed)
    Invoke-Checked rclone @('mkdir', $repo.Destination)  # without it, rclone logs errors on a first push
    Invoke-RcloneList @('copy', $repo.Root, $repo.Destination, '--fast-list', '--stats', '10s', '--stats-one-line', '--stats-log-level', 'NOTICE') $files
    if ($removed.Count) { Invoke-RcloneList @('delete', $repo.Destination) $removed }
    Write-PathSet $repo.Manifest $files
    Write-Host 'Push finished.'
}

function Receive-RepoDrive {
    [CmdletBinding()]
    param([switch]$DryRun, [string]$Destination)
    $ErrorActionPreference = 'Stop'
    $repo = Get-RepoDriveContext $Destination
    $docs = @('--drive-export-formats', 'md,csv,txt')  # Google Docs arrive as Markdown

    $remote = Invoke-Checked rclone (@('lsf', $repo.Destination, '--recursive', '--files-only', '--fast-list') + $docs)
    $uploaded = Read-PathSet $repo.Manifest
    $new = @($remote | Where-Object {
            $_ -and
            -not $uploaded.Contains($_) -and                # uploaded from here; if missing locally, it was deleted on purpose
            $_ -notmatch '(^|/)\.git(/|$)' -and             # never let Drive write into .git
            -not (Test-Path -LiteralPath (Join-Path $repo.Root $_))
        })

    Write-Host "$($repo.Destination) -> $($repo.Root): $($new.Count) new files"
    $new | Sort-Object | ForEach-Object { "new     $_" }
    if ($DryRun -or -not $new.Count) { return }
    Invoke-RcloneList (@('copy', $repo.Destination, $repo.Root, '--ignore-existing') + $docs) $new
    Write-Host 'Pull finished. Read the new files before you run or commit them.'
}

function Register-RepoDriveCommand([string]$Name, [string]$Target) {
    if (-not $Name) { return }
    if ($Name -notmatch '^[A-Za-z_][\w.-]*$') { throw "'$Name' cannot be a command name." }
    $existing = Get-Command $Name -ErrorAction Ignore
    if ($existing -and -not ($existing.CommandType -eq 'Alias' -and $existing.Definition -eq $Target)) {
        Write-Warning "'$Name' already exists as $($existing.CommandType) $($existing.Source). It now runs $Target; load the script with another name to keep the old one."
    }
    Set-Alias -Name $Name -Value $Target -Scope Global
}

Register-RepoDriveCommand $PushName 'Send-RepoDrive'
Register-RepoDriveCommand $PullName 'Receive-RepoDrive'
Remove-Variable PushName, PullName -ErrorAction Ignore
