# Try a disposable project / 用临时项目验证

Use a new folder, a private Drive destination and dummy data only. Run this in PowerShell after installing the commands. No GitHub repository or commit is needed.
请在安装命令后用 PowerShell 运行。只用虚构数据和私有 Drive 目录，无需创建 GitHub 仓库或提交。

```powershell
$demo = Join-Path ([IO.Path]::GetTempPath()) ("gemini-demo-" + [guid]::NewGuid().ToString('N'))
git init -q $demo
Set-Location $demo
New-Item -ItemType Directory results | Out-Null
Set-Content .gitignore 'results/'
Set-Content README.md ("Build label: " + [guid]::NewGuid().ToString('N'))
Set-Content results/score.txt ("Score: " + (Get-Random -Minimum 1000 -Maximum 9999))
git config --local --add repo-drive.include results
drive-push -DryRun
```

Expect exactly three paths. If correct, run `drive-push`. Replace FOLDER with the printed project folder and select Google Drive with @.
预览应只有三个文件。确认后运行 `drive-push`，把 FOLDER 换成输出中的项目目录，用 @ 选择 Google Drive。

> Read README.md and results/score.txt in FOLDER. Quote the build label and score with their file names. If you cannot access either, say which. If possible, save the two values as a new review.md in that folder.

Compare the reply to `Get-Content README.md, results/score.txt`. If direct saving is unavailable, download the Markdown and upload it to the same Drive folder yourself. Run `drive-pull -DryRun`, expect only review.md, then run `drive-pull` and inspect `Get-Content review.md`. A manual upload tests the transport only. Record direct writes separately.
用 `Get-Content README.md, results/score.txt` 核对回答。如果无法直接保存，手动将 Markdown 放入同一 Drive 目录。运行 `drive-pull -DryRun`，确认只有 review.md 后执行 `drive-pull`，用 `Get-Content review.md` 核对。手动上传只能验证传输流程，请单独记录 Gemini 是否能直接写入。

This is a test procedure, not a recorded result. Remove the disposable folders manually when done.
这是验证步骤，尚未附上实测录像。完成后可手动清理两端的临时目录。
