# Google Drive API: create your own client

[中文](google-drive-api.zh-CN.md)

rclone needs an OAuth client in Google Cloud to read and write your Drive. Its shared client is being retired during 2026, [rclone's documentation says](https://rclone.org/drive/#making-your-own-client-id), so you create your own. These steps involve signing in, granting access and a secret: do them yourself, not through an agent.

A personal client needs no review by Google. Google redesigns these pages often; when a button does not match, follow rclone's documentation.

## 1. Create the client in Google Cloud

1. Open the [Google Cloud Console](https://console.cloud.google.com/) and create a project with any name.
2. In APIs & Services, search for Google Drive API and click Enable.
3. Open OAuth consent screen and click Get started. Any app name, your own email as support email, Audience External, then create.
4. Open Data Access, click Add or remove scopes, add the scope you need (next section) and save.
5. Open Audience and add your own email under Test users.
6. Open Clients, create an OAuth client of type Desktop app, and note the Client ID and Client secret.
7. Back in Audience, click Publish app. **An app left in Testing works, but its sign-in expires every week.** If the button is grey, fill in a home page and a privacy policy link under Branding first; a page of your own on GitHub Pages is enough.

## 2. Choose the scope

| Scope | What rclone can see | Use it when |
| --- | --- | --- |
| `drive` | Your whole Drive, read and write | You want pull to bring back files Gemini wrote |
| `drive.file` | Only files rclone uploaded | You only push |

Files Gemini creates were not created by rclone, so `drive.file` cannot see them. Both directions need `drive`. The price is that this sign-in can read and write your whole Drive, so treat `rclone.conf` like a password.

The full addresses for Data Access are `https://www.googleapis.com/auth/drive` and `https://www.googleapis.com/auth/drive.file`.

## 3. Set up rclone

```powershell
winget install Rclone.Rclone
rclone config
```

Then answer:

1. `n` for a new remote, named `gdrive`.
2. Storage type `drive`.
3. Paste the Client ID and Client secret.
4. Scope `drive` (or `drive.file`).
5. Press Enter for the rest, and `y` when asked to sign in with a browser.

The browser warns that Google has not verified the app. You just made it: click Advanced, then continue.

Check it:

```powershell
rclone lsd gdrive:
```

Check the command exits successfully. With drive.file an empty listing can be normal. Use a fresh dedicated folder for push-only sync. Files outside the granted scope are invisible to conflict checks. Do not switch accounts or change scope under the same remote name for an existing destination.

## Undo

Remove the app in your Google account's [third-party connections](https://myaccount.google.com/connections), then delete the local setting with `rclone config delete gdrive`.
