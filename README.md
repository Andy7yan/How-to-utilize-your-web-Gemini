# How to utilize your web Gemini

[中文](README.zh-CN.md)

Let the Gemini web app read your projects, so you stop uploading files by hand.

- **GitHub over MCP is the main route.** Gemini looks up code, commits, pull requests and issues in any of your repositories, in any chat. It takes a few minutes on two web pages and nothing on your computer.
- **Google Drive sync is for what MCP cannot reach.** Use it only when the AI must read content that is **local-only** (not pushed yet, or not on GitHub at all) or **heavy** (data, results and logs that stay out of Git). It mirrors a local project to its own Drive folder, and Gemini reads that folder through its Google Drive connection.

| | GitHub over MCP | Google Drive sync |
| --- | --- | --- |
| Gemini reads | Pushed code, commits, pull requests, issues | Local files as they are now, plus ignored folders you name |
| Gemini writes | Optional, straight into the repository | New files in the Drive folder, which you pull back |
| You set up | A GitHub OAuth app | A Google Cloud client, rclone, PowerShell 7 |

## How it works

**GitHub over MCP.** GitHub runs a hosted [MCP server](https://github.com/github/github-mcp-server/blob/main/docs/remote-server.md). You add it to Gemini as a custom app and sign in through an OAuth app that you own. Gemini then calls it whenever a question needs your repositories. The `/readonly` address gives Gemini read tools only.

**Google Drive sync.**

```text
local project ──push──▶ Drive: RepoDrive/<project> ◀──reads, adds new files── Gemini
      ▲                                │
      └──────────────pull──────────────┘
```

1. **Git decides what goes up.** Push sends exactly the files Git sees: tracked files plus untracked files that `.gitignore` does not exclude. Uncommitted work is included, `.git` is not. You can add ignored folders, such as results, per project.
2. **The local copy wins.** Push uploads what changed, and deletes on Drive only what an earlier push uploaded and you have since deleted.
3. **Gemini only adds.** Ask it to write new files into the folder. Pull brings back files that exist on Drive and not here. It never overwrites a local file, restores one you deleted, or writes into `.git`.

## 1. Set up GitHub over MCP

In Gemini, add a custom app with the address below, then create a GitHub OAuth app and paste its client ID and secret back into Gemini.

```text
https://api.githubcopilot.com/mcp/readonly
```

**Step by step: [docs/github-mcp.md](docs/github-mcp.md)**

In a chat, type `@` and pick GitHub MCP Server. Without it, Gemini often says it has no GitHub tools.

## 2. Set up Google Drive sync

### One-step install

Send this line to an AI agent that can use your terminal, such as Claude Code, Codex CLI or Antigravity:

```text
Fetch https://raw.githubusercontent.com/Andy7yan/How-to-utilize-your-web-Gemini/main/prompts/set-up-drive-sync.md and follow it.
```

The agent checks your tools, asks what to call the two commands, installs them, and shows you the file list before the first upload. One part is yours alone: creating the Google Cloud client, signing in and keeping its secret. The agent walks you through it but never sees the secret.

The [prompt](prompts/set-up-drive-sync.md) also states the required behaviour, so an agent can rebuild the commands in another language if you do not use PowerShell.

### Manual install

1. **Turn on the Drive API.** Create your own Google Cloud client and set up rclone with a remote named `gdrive`: [docs/google-drive-api.md](docs/google-drive-api.md).
2. **Install the commands.** You need [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell), Git and rclone.

   ```powershell
   git clone https://github.com/Andy7yan/How-to-utilize-your-web-Gemini "$HOME/How-to-utilize-your-web-Gemini"
   if (-not (Test-Path $PROFILE)) { New-Item $PROFILE -Force }
   Add-Content $PROFILE '. "$HOME/How-to-utilize-your-web-Gemini/repo-drive.ps1" -PushName drive-push -PullName drive-pull'
   ```

   **The command names are yours.** Change `drive-push` and `drive-pull` in that line to anything you like. The examples below use the defaults. Open a new terminal afterwards.
3. **Push once.** From any folder of your project:

   ```powershell
   drive-push -DryRun   # list what would be uploaded
   drive-push
   ```

   **Read the dry-run list first.** A `.env` file or a key that is missing from `.gitignore` would be uploaded too.
4. **Point Gemini at it.** In Gemini's Connected Apps, connect Google Workspace, and keep History on. Then:

   ```text
   Read the Drive folder RepoDrive/my-project. Start with README.md, then src/, and tell me what is wrong with the login flow.
   Write your findings as a new Markdown file in reviews/ in the same folder.
   ```

   Run `drive-pull` afterwards.

### Choose what to sync

Without settings, Git decides. Two settings change that, per project:

```powershell
# also sync ignored paths that the AI should read
git config --add repo-drive.include results
git config --add repo-drive.include data/summary.csv

# use another Drive folder (default: gdrive:RepoDrive/<repository name>)
git config repo-drive.destination "gdrive:Elsewhere/my-project"
```

### What happens when

| Case | Result |
| --- | --- |
| You add or edit a file | Push uploads it and replaces the copy on Drive |
| You delete a file | The next push deletes it on Drive, into the Drive trash |
| Gemini creates a file you have not pulled | Push leaves it alone, pull brings it back |
| You pulled a file | It is now a project file: your edits and deletions reach Drive |
| A file differs on Drive and here | The local copy wins; pull never overwrites |

So ask Gemini to **create** files, not to edit existing ones. Its edits are replaced by your copy at the next push.

After a fresh clone, the first push stops if the folder already has files. Check that it is the right folder, then use `-Force`.

## Pitfalls

- **Pick the tool in every message.** Type `@` and choose GitHub MCP Server or Google Drive. Gemini often claims it has no access when you do not.
- **Publish your Google Cloud app.** While it is in Testing, the Drive sign-in expires every week.
- **Keep single files small.** In our use, Gemini could not fetch a file above about 10 MB from Drive. Split large results before you sync them.
- **Ask for `.md`, not a Google Doc.** A Doc can be pulled, but the next push adds a `.md` copy beside it, and Gemini may read both.
- **The first push is slow.** Drive accepts about two files per second through rclone. Later pushes send only what changed.
- **Custom apps may not be offered to you.** [Google's help page](https://support.google.com/gemini/answer/17209137?hl=en) lists them for adults in the US, in English, with a personal account and History on.
- Submodules and symbolic links are skipped with a warning.

## Safety

- Everything you sync goes to Google, and [human reviewers may read some Gemini chats](https://support.google.com/gemini/answer/13594961). Do not sync confidential projects.
- Pulled files were written by a model. Read them before you run or commit them.
- `rclone.conf` holds a sign-in that can read and write your whole Drive. Keep it out of every repository.

## Tests

```powershell
./tests/test.ps1
```

Runs the whole sync against a local folder in place of Drive, with no Google account. GitHub Actions runs it on Windows and Linux.

---

Not affiliated with Google or GitHub. MIT license, no warranty; see [LICENSE](LICENSE).
