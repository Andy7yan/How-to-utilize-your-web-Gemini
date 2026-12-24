# Set up Drive sync for a Git project

You are on my computer, with a terminal. I want two PowerShell 7 commands, so that the Gemini web app can read the parts of my project that GitHub does not have, local-only or heavy content, through Google Drive:

- A push command mirrors the current Git project to its own folder on my Google Drive.
- A pull command brings back files that Gemini created in that folder.

Use the finished implementation at https://github.com/Andy7yan/How-to-utilize-your-web-Gemini (`repo-drive.ps1`). Read it before you install it. If you would rather write your own, or I am not on PowerShell, keep the behaviour below.

## Behaviour

**Scope.** Exactly the files Git would consider: `git ls-files --cached --others --exclude-standard`. Do not parse `.gitignore` yourself. The only additions are ignored paths I name, kept per repository in `git config repo-drive.include`. Uncommitted work is included, `.git` is not.

**Place.** One folder per repository, `RepoDrive/<repository name>` by default, and changeable per repository. Refuse the root of the Drive. Stop on the first push if the folder already has files, unless I force it.

**Push.** The local copy wins. Upload new and changed files. Delete a file on Drive only if an earlier push uploaded it and it is now gone locally. Never touch a file that Gemini created and I have not pulled yet. Once pulled, it is a project file like any other. Create the destination folder before the first upload.

**Pull.** Only add files that exist on Drive and not here. Never overwrite a local file, never bring back a file I deleted locally, never write into `.git`. Export Google Docs as Markdown.

**Both.** Work from any subfolder, handle spaces and non-English file names, offer a dry run, and stop with a clear message when `git` or `rclone` fails.

## Steps

1. Check `pwsh`, `git` and `rclone`. Ask before you install anything that is missing.
2. Check `rclone listremotes`. If there is no Google Drive remote named `gdrive`, walk me through [google-drive-api.md](https://github.com/Andy7yan/How-to-utilize-your-web-Gemini/blob/main/docs/google-drive-api.md) one step at a time. I do the Google Cloud pages, the consent screen and the client secret myself. Do not ask me to paste the secret or a token into this chat, and never print `rclone.conf`.
3. Ask me what to call the two commands; the defaults are `drive-push` and `drive-pull`. Warn me if a name is already a command. Save `repo-drive.ps1` somewhere outside my projects and load it from my PowerShell profile with my names, for example `. "<path>/repo-drive.ps1" -PushName drive-push -PullName drive-pull`. Show me the line before you add it, and keep what is already in the profile.
4. In the project I name, ask whether the AI also needs ignored folders, such as data or results. Add only the ones I name, with `git config --add repo-drive.include <path>`. Then run the push command with `-DryRun` and show me the list. Point out anything that looks like a secret, such as `.env` or a key file. If there is one, it belongs in `.gitignore` first.
5. After I agree, run the push command, then tell me the folder on Drive and one sentence I can send to Gemini to test it.
