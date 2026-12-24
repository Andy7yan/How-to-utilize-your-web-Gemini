# Add the GitHub MCP server to the Gemini web app

[中文](github-mcp.zh-CN.md)

Gemini's built-in GitHub connector can only [import a repository by hand](https://support.google.com/gemini/answer/16176929?hl=en): one repository per chat, frozen at import, without commits or pull requests. GitHub's own [MCP server](https://github.com/github/github-mcp-server/blob/main/docs/remote-server.md) has none of these limits, and Gemini queries it during the chat. Access depends on OAuth scopes and [organization policies](https://docs.github.com/en/organizations/managing-oauth-access-to-your-organizations-data/about-oauth-app-access-restrictions).

## Before you start

- A personal Google account, 18 or over, with History on.
- [Google's help page](https://support.google.com/gemini/answer/17209137?hl=en) still says custom apps are for now available in the US and in English, but accounts outside the US have been getting the option too. Whether you can use them is shown by whether your settings offer it.
- Custom apps are added on the web. Once added, they work in the mobile app too.

## Steps

Keep two tabs open: Gemini and GitHub.

1. **Gemini**: open Settings, then Connected Apps (Connectors in some versions), and add a custom app under Custom apps.
2. Enter this as the MCP server URL:

   ```text
   https://api.githubcopilot.com/mcp/readonly
   ```

3. Under Advanced features (or Additional settings), click Show more, then Copy redirect URI. The address is different for every Google account. Keep the dialog open.
4. **GitHub**: open [Settings → Developer settings → OAuth Apps](https://github.com/settings/developers) and click New OAuth App.
   - Application name: anything, for example `Gemini MCP`
   - Homepage URL: `https://gemini.google.com`
   - Authorization callback URL: the address you copied
5. Register it, copy the Client ID, then click Generate a new client secret and copy the secret. It is shown only once.
6. **Gemini**: in the custom app settings only (never in chat), paste the Client ID and secret, click Next, and authorize on the GitHub page that opens.

Menu names change between versions. Steps 3 to 6 follow [Darren Lester's guide](https://dev.to/gde/supercharging-the-gemini-app-with-custom-mcp-connectors-skills-and-live-github-access-5ccn).

## Check it

Start a new chat, type `@`, pick GitHub MCP Server, and ask:

```text
List my five most recently updated repositories and say what the last commit in each one changed.
```

## Read-only or read-write

`/readonly` at the end of the address removes every tool that writes. If you want Gemini to open issues or commit files, use `https://api.githubcopilot.com/mcp/` instead. Start with read-only: in our use, Gemini cut long documents short when it wrote them to a repository.

`/readonly` limits the tools Gemini gets, not the GitHub authorization itself. The authorization page lists what the OAuth app asks for; read it before you approve. Revoke it at any time in [GitHub's list of authorized apps](https://github.com/settings/applications).

## Troubleshooting

**Gemini says it has no GitHub tools.** A connected app is not used by every message. Type `@` and pick GitHub MCP Server again in that message.

**Gemini cannot see a recent change.** It reads GitHub, so unpushed work is invisible. Push first, or use [Drive sync](../README.md#2-set-up-google-drive-sync).
