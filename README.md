# How to utilize your web Gemini

[中文](README.zh-CN.md)

Ask Gemini about the commit you just pushed, compare code across repositories or review a pull request without uploading the project again.

**Check your account first.** Open Gemini → Settings → Connected Apps and look for Custom apps. [Google lists](https://support.google.com/gemini/answer/17209137?hl=en) US availability, English, age 18+, a personal account and History on. Skip MCP if the option is missing.

- **GitHub MCP** queries authorized repositories through GitHub’s hosted server. No local installation or Gemini API key required. Organization policies can restrict access. Start with `/readonly` and check the actual OAuth permissions separately on GitHub’s consent screen.
- **Optional Google Drive sync** uses this project’s PowerShell script to share uncommitted work and selected results from a local Git project. File support and direct writes to a specific folder depend on your Gemini account and tools.

| | GitHub over MCP | Google Drive sync |
| --- | --- | --- |
| Gemini reads | Pushed code, commits, pull requests, issues | Local files as they are now, plus ignored folders you name |
| Gemini writes | Optional, straight into the repository | Pull new files placed in the Drive folder |
| You set up | A GitHub OAuth app | A Google Cloud client, rclone, PowerShell 7.4+ |

## How it works

**GitHub over MCP.** GitHub runs a hosted [MCP server](https://github.com/github/github-mcp-server/blob/main/docs/remote-server.md). You add it to Gemini as a custom app and sign in through an OAuth app that you own. Select the app with @ to request a live lookup. The `/readonly` address gives Gemini read tools only.

**Google Drive sync.**

Push copies selected files to a private Drive folder. Pull retrieves new files placed there by you or Gemini.

**Git decides what goes up.** The initial selection includes tracked files plus untracked files that `.gitignore` does not exclude. Uncommitted work is included, `.git` is not. You can add ignored folders, such as results, per project.

## 1. Set up GitHub over MCP

In Gemini, add a custom app with the address below, then create a GitHub OAuth app and enter its client ID and secret only in the custom app settings.

```text
https://api.githubcopilot.com/mcp/readonly
```

**Step by step: [docs/github-mcp.md](docs/github-mcp.md)**

In a chat, type `@` and pick GitHub MCP Server. Without it, Gemini often says it has no GitHub tools.

## 2. Set up Google Drive sync

### Manual install

1. Get PowerShell 7.4 or later, Git and rclone. [Configure Google Drive](docs/google-drive-api.md) with a remote called `gdrive`. Two-way use requires full Drive access. Use a dedicated private folder.
2. In PowerShell, fetch the pinned revision and inspect the script. Remove the previous profile entry before upgrading.

```powershell
$revision = 'fa82980eeead447a7b835833f283c9ac4ba0b169'
$install = Join-Path $HOME "How-to-utilize-your-web-Gemini-$revision"
git clone --no-checkout https://github.com/Andy7yan/How-to-utilize-your-web-Gemini "$install"
if ($LASTEXITCODE) { throw 'Clone failed' }
git -C "$install" checkout --detach $revision
if ($LASTEXITCODE) { throw 'Checkout failed' }
Get-Content -LiteralPath "$install/repo-drive.ps1"
```

3. After review, run this in the same terminal. It loads the script at shell startup. Choose two unused command names. To uninstall, remove this line from `$PROFILE`, restart the shell and revoke access as described in the guide.

```powershell
if (-not (Test-Path -LiteralPath $PROFILE)) { New-Item -Path $PROFILE -ItemType File -Force | Out-Null }
$line = ". '" + $install.Replace("'", "''") + "/repo-drive.ps1' -PushName drive-push -PullName drive-pull"
if ($line -notin (Get-Content -LiteralPath $PROFILE)) { Add-Content -LiteralPath $PROFILE -Value ("`n" + $line) }
```

4. Open a new terminal and [try a disposable project](examples/README.md). In your own project, check the destination, full selection and deletions before running the second command.

```powershell
drive-push -DryRun
# Run separately after review
drive-push
```

Connect Google Workspace in Gemini’s Connected Apps, keep History on and select Google Drive with @. Specify the actual folder and file names. Ask for a quote from a file and a new review.md if supported. If direct saving is unavailable, place the Markdown in the folder manually. Review `drive-pull -DryRun` before running `drive-pull`.

### Optional agent-assisted install

[Review the instructions](https://github.com/Andy7yan/How-to-utilize-your-web-Gemini/blob/fa82980eeead447a7b835833f283c9ac4ba0b169/prompts/set-up-drive-sync.md) before sending this line to an agent with terminal access. Check the proposed startup entry. Configure rclone yourself in a separate private terminal and keep credentials out of chat.

```text
Fetch https://raw.githubusercontent.com/Andy7yan/How-to-utilize-your-web-Gemini/fa82980eeead447a7b835833f283c9ac4ba0b169/prompts/set-up-drive-sync.md and follow it. Use that same commit for the script and setup guide.
```

### Choose what to sync

Without settings, Git decides. Two settings change that, per project:

```powershell
# also sync ignored paths that the AI should read
git config --add repo-drive.include results
git config --add repo-drive.include data/summary.csv

# use another Drive folder (default: gdrive:RepoDrive/<owner>/<repo>)
git config repo-drive.destination "gdrive:Elsewhere/my-project"
```

## Sync rules and upgrades

- GitHub origins default to `gdrive:RepoDrive/<owner>/<repo>`. Without an origin the local folder name is used. Override with `-Destination`. Use one private destination per working copy. Avoid concurrent runs and edits during transfers.
- **Upgrading?** The new v2 state deliberately leaves old folders unmanaged. Save any remote-only work separately and choose a fresh destination. First push stops on a nonempty folder. `-Force` permits a nonempty folder but cannot override an unmanaged file collision. Push successfully once before pulling.
- Push updates managed files. Files still on disk that leave the selection stay on Drive and are released after a successful sync. If you include them again, review and move any conflicting remote copies first.
- A managed file missing locally is deleted remotely on the next push. Switching branches can cause deletions too. An empty selection aborts. Failed transfers retain the previous state. Partial uploads may need manual conflict resolution.
- Pull adds new files and immediately records successful downloads so deleting one locally prevents another pull from restoring it. Anyone with write access can add files. Preview before pulling and use only a trusted folder.

## Pitfalls

- **Pick the tool in every message.** Type `@` and choose GitHub MCP Server or Google Drive. Gemini often claims it has no access when you do not.
- **Publish your Google Cloud app.** While it is in Testing, the Drive sign-in expires every week.
- **Keep single files small.** In our use, Gemini could not fetch a file above about 10 MB from Drive. Split large results before you sync them.
- **Ask for `.md`, not a Google Doc.** Exporting a Doc and pushing it again can leave duplicate names. Resolve duplicates before syncing.
- **The first push is slow.** In our tests, Drive accepted about two files per second through rclone. Later pushes send only what changed.
- Keep links and nested repositories out of the selection. Linked paths may be skipped or stop the sync.

## Safety

- **Inspect the full selection.** Tracked files remain selected even after adding them to .gitignore. Explicit includes recurse into ignored content. The filename guard blocks common .env, key and credential names. It does not inspect contents or catch every secret. Prefer excluding sensitive files. Use `-AllowSensitive` manually only after reviewing every match, as it covers them all for that run.
- Everything you sync goes to Google, and [human reviewers may read some Gemini chats](https://support.google.com/gemini/answer/13594961). Do not sync confidential projects.
- Treat pulled files as untrusted. Read them before you run or commit them.
- `rclone.conf` holds a sign-in that can read and write your whole Drive. Keep it out of every repository.

## Tests

```powershell
./tests/test.ps1
```

Runs the whole sync against a local folder in place of Drive, with no Google account. GitHub Actions runs it on Windows and Linux.

---

Not affiliated with Google or GitHub. MIT license, no warranty; see [LICENSE](LICENSE).
