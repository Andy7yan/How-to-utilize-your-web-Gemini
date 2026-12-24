# End-to-end test without Google: an rclone "alias" remote named gdrive points at a temporary folder.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../repo-drive.ps1"
$work = Join-Path ([IO.Path]::GetTempPath()) "repo-drive-test-$PID"
$drive = "$work/drive"; $repo = "$work/my project"
New-Item -ItemType Directory $drive, "$repo/src", "$repo/build" | Out-Null
$env:RCLONE_CONFIG_GDRIVE_TYPE = 'alias'; $env:RCLONE_CONFIG_GDRIVE_REMOTE = $drive
$count = 0
function Check($Name, $Condition) { if (-not $Condition) { throw "FAILED: $Name" }; $script:count++; "ok  $Name" }
function Throws($Block) { try { & $Block *> $null; $false } catch { $true } }
$there = "$drive/RepoDrive/my project"
function OnDrive($Path) { Test-Path -LiteralPath "$there/$Path" }

try {
    Set-Location $work
    Check 'outside a repository it stops' (Throws { drive-push })
    git init -q $repo; Set-Location "$repo/src"
    Check 'an empty repository does not push' (Throws { drive-push })

    Set-Content "$repo/.gitignore" "build/`n*.log"
    Set-Content "$repo/README.md" 'one'
    Set-Content -LiteralPath "$repo/src/中文 [1] {a}.txt" 'unicode'
    Set-Content "$repo/src/ #odd.txt" 'odd'
    Set-Content "$repo/build/out.bin" 'ignored'; Set-Content "$repo/debug.log" 'ignored'; Set-Content "$repo/kept.log" 'tracked'
    git -C $repo add -f kept.log 2>$null

    drive-push -DryRun | Out-Null
    Check 'a dry run uploads nothing' (-not (Test-Path $there))
    drive-push | Out-Null
    Check 'tracked and untracked files are uploaded, from a subfolder too' ((OnDrive 'README.md') -and (OnDrive '.gitignore'))
    Check 'unusual names survive' ((OnDrive 'src/中文 [1] {a}.txt') -and (OnDrive 'src/ #odd.txt'))
    Check 'ignored files stay home' (-not (OnDrive 'build') -and -not (OnDrive 'debug.log'))
    Check 'a tracked file is uploaded even if .gitignore matches it' (OnDrive 'kept.log')
    Check '.git is not uploaded' (-not (OnDrive '.git'))
    $expected = git -C $repo -c core.quotepath=false ls-files -co --exclude-standard | Sort-Object
    $actual = Get-ChildItem $there -Recurse -File -Force | ForEach-Object { [IO.Path]::GetRelativePath($there, $_.FullName).Replace('\', '/') } | Sort-Object
    Check 'the uploaded set equals the Git set' (($expected -join "`n") -ceq ($actual -join "`n"))

    New-Item -ItemType Directory "$there/reviews", "$there/.git/hooks" | Out-Null
    Set-Content "$there/reviews/结果.md" 'from gemini'; Set-Content "$there/.git/hooks/pre-commit" 'evil'
    Set-Content "$there/README.md" 'changed on drive'
    Remove-Item "$repo/kept.log"
    drive-pull -DryRun | Out-Null
    Check 'a dry pull downloads nothing' (-not (Test-Path "$repo/reviews"))
    drive-pull | Out-Null
    Check 'a new file on Drive comes back' ((Get-Content "$repo/reviews/结果.md") -eq 'from gemini')
    Check 'a local file is never overwritten' ((Get-Content "$repo/README.md") -eq 'one')
    Check 'a locally deleted file does not return' (-not (Test-Path "$repo/kept.log"))
    Check 'Drive cannot write into .git' (-not (Test-Path "$repo/.git/hooks/pre-commit"))

    Set-Content "$there/reviews/temporary.md" 'temporary'
    drive-pull | Out-Null
    Remove-Item "$repo/reviews/temporary.md"
    drive-pull | Out-Null
    Check 'a pulled file deleted before push stays deleted' (-not (Test-Path "$repo/reviews/temporary.md"))

    Set-Content "$there/conflict.md" 'remote'
    Set-Content "$repo/conflict.md" 'local'
    Check 'unmanaged collision stops even with Force' (Throws { drive-push -Force })
    Check 'remote conflict remains intact' ((Get-Content "$there/conflict.md") -eq 'remote')
    Remove-Item "$repo/conflict.md"
    Set-Content "$there/new-on-drive.md" 'not pulled yet'; Set-Content "$repo/README.md" 'version two'
    drive-push | Out-Null
    Check 'an edited file is updated' ((Get-Content "$there/README.md") -eq 'version two')
    Check 'a local deletion reaches Drive' (-not (OnDrive 'kept.log'))
    Check 'a file created on Drive survives a push' (OnDrive 'new-on-drive.md')

    Remove-Item "$repo/reviews/结果.md"; drive-push | Out-Null
    Check 'a pulled file is a project file: deleting it here deletes it on Drive' (-not (OnDrive 'reviews/结果.md'))

    git -C $repo config --add repo-drive.include build
    drive-push | Out-Null
    Check 'an ignored folder named in repo-drive.include is uploaded' ((OnDrive 'build/out.bin') -and -not (OnDrive 'debug.log'))
    Set-Content "$repo/build/nested.key" 'dummy'
    Check 'include cannot silently add a key' (Throws { drive-push -Force })
    Remove-Item "$repo/build/nested.key"
    git -C $repo config --unset repo-drive.include build
    drive-push | Out-Null
    Check 'removing include keeps remote files' (OnDrive 'build/out.bin')
    Set-Content "$repo/.env" 'dummy'
    Add-Content "$repo/.gitignore" '.env'
    git -C $repo add -f .env
    Check 'tracked ignored .env is blocked' (Throws { drive-push })
    Check 'blocked .env did not transfer' (-not (OnDrive '.env'))
    drive-push -AllowSensitive | Out-Null
    Check 'explicit override works' (OnDrive '.env')
    git -C $repo rm --cached -f .env | Out-Null
    drive-push | Out-Null
    Check 'a newly ignored file stays on Drive' (OnDrive '.env')
    git -C $repo config --add repo-drive.include missing
    Check 'an include that does not exist stops the push' (Throws { drive-push })
    git -C $repo config --unset repo-drive.include missing
    git -C $repo config --add repo-drive.include ../outside
    Check 'an include outside the project is refused' (Throws { drive-push })
    git -C $repo config --unset repo-drive.include ../outside

    . "$PSScriptRoot/../repo-drive.ps1" -PushName gpush -PullName gpull
    Set-Content "$repo/renamed.txt" 'custom names'; gpush | Out-Null
    Check 'custom command names work' ((OnDrive 'renamed.txt') -and (Get-Command gpull).Definition -eq 'Receive-RepoDrive')

    git clone -q $repo "$work/clone" 2>$null; Set-Location "$work/clone"; Set-Content a.txt a
    Check 'another clone cannot push into a used folder' (Throws { drive-push -Destination 'gdrive:RepoDrive/my project' })
    Check 'a whole Drive is refused as destination' (Throws { drive-push -Destination 'gdrive:' })
    Check 'dot root is refused' (Throws { drive-push -Destination 'gdrive:.' })
    Check 'uninitialized pull is refused' (Throws { drive-pull -Destination 'gdrive:RepoDrive/my project' })
    git remote set-url origin https://github.com/sample-owner/sample-repo.git
    Check 'default folder includes owner' ((Get-RepoDriveContext).Destination -eq 'gdrive:RepoDrive/sample-owner/sample-repo')
    git config repo-drive.destination 'gdrive:elsewhere/clone'; drive-push | Out-Null
    Check 'the saved destination is used' (Test-Path "$drive/elsewhere/clone/a.txt")

    Set-Location $repo; Remove-Item README.md
    $env:RCLONE_CONFIG_GDRIVE_REMOTE = "$work/a-file"; Set-Content "$work/a-file" x
    Check 'a failed upload is reported' (Throws { drive-push })
    $env:RCLONE_CONFIG_GDRIVE_REMOTE = $drive; drive-push | Out-Null
    Check 'the push after a failure still deletes what is gone' (-not (OnDrive 'README.md'))
    $state = (Get-RepoDriveContext).Manifest
    Set-Content "$repo/newly-ignored.tmp" 'test'
    drive-push | Out-Null
    Add-Content "$repo/.gitignore" '*.tmp'
    drive-push | Out-Null
    Check 'ignoring a present untracked file retains its remote copy' (OnDrive 'newly-ignored.tmp')
    Check 'out-of-scope file is released' (-not ((Get-Content $state) -contains 'newly-ignored.tmp'))
    $before = Get-Content -Raw (Get-RepoDriveContext).Manifest
    Set-Content "$repo/no-upload.txt" 'temp'
    function Invoke-RcloneList { throw 'simulated interruption after preflight' }
    try { Check 'copy interruption stops push' (Throws { drive-push }) }
    finally { . "$PSScriptRoot/../repo-drive.ps1" }
    Check 'failed transfer did not claim new files' ((Get-Content -Raw (Get-RepoDriveContext).Manifest) -ceq $before)
    Remove-Item "$repo/no-upload.txt"

    Set-Content "$repo/part-a.txt" 'a'; Set-Content "$repo/part-b.txt" 'b'
    $project = $repo  # inside the commands, $repo names their own state
    function Invoke-RcloneList { rclone copyto "$project/part-a.txt" 'gdrive:RepoDrive/my project/part-a.txt' 2>$null; throw 'cut halfway' }
    try { Check 'a push cut halfway fails' (Throws { drive-push }) }
    finally { . "$PSScriptRoot/../repo-drive.ps1" }
    Check 'the cut push left one file on Drive' ((OnDrive 'part-a.txt') -and -not (OnDrive 'part-b.txt'))
    drive-push | Out-Null
    Check 'the next push finishes what a cut push left' ((OnDrive 'part-a.txt') -and (OnDrive 'part-b.txt'))

    Set-Content "$there/cut-1.md" 'one'; Set-Content "$there/cut-2.md" 'two'
    function Invoke-RcloneList { rclone copyto 'gdrive:RepoDrive/my project/cut-1.md' "$project/cut-1.md" 2>$null; throw 'cut halfway' }
    try { Check 'a pull cut halfway fails' (Throws { drive-pull }) }
    finally { . "$PSScriptRoot/../repo-drive.ps1" }
    Remove-Item "$repo/cut-1.md"; drive-pull | Out-Null
    Check 'a file from a cut pull, deleted here, stays deleted' ((-not (Test-Path "$repo/cut-1.md")) -and (Test-Path "$repo/cut-2.md"))

    Set-Content "$repo/.env.example" 'KEY='
    drive-push | Out-Null
    Check 'an .env.example template is not blocked' (OnDrive '.env.example')
    Set-Content "$repo/dev.key" 'dummy'
    Check 'a key file is blocked' (Throws { drive-push })
    git -C $repo config --add repo-drive.allow dev.key
    drive-push | Out-Null
    Check 'a reviewed path in repo-drive.allow goes up' (OnDrive 'dev.key')
    "$count checks passed"
}
finally { Set-Location $PSScriptRoot; Remove-Item -LiteralPath $work -Recurse -Force }
