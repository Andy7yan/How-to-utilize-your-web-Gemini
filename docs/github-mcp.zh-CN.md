# 给网页版 Gemini 接上 GitHub MCP

[English](github-mcp.md)

Gemini 自带的 GitHub 连接器只能[手动导入](https://support.google.com/gemini/answer/16176929?hl=en)：一个对话一个仓库，导入后不再更新，也读不到提交记录和 PR。GitHub 官方的 [MCP 服务器](https://github.com/github/github-mcp-server/blob/main/docs/remote-server.md)没有这些限制，Gemini 会在对话里按需去查。可访问范围取决于 OAuth 授权和[组织策略](https://docs.github.com/en/organizations/managing-oauth-access-to-your-organizations-data/about-oauth-app-access-restrictions)。

## 开始之前

- 用个人 Google 账号，年满 18 岁，打开 History。
- [Google 的帮助页](https://support.google.com/gemini/answer/17209137?hl=en)仍写着目前只对美国用户开放、只支持英文，但美国以外的账号也陆续有了这个入口。以你的设置里有没有这个入口为准。
- 只能在网页版添加，加好之后手机上也能用。

## 步骤

开两个标签页，一个 Gemini，一个 GitHub。

1. **Gemini**：打开 Settings，进入 Connected Apps（有的版本叫 Connectors），在 Custom apps 下面添加自定义应用。
2. MCP server URL 填：

   ```text
   https://api.githubcopilot.com/mcp/readonly
   ```

3. 展开 Advanced features（或 Additional settings）的 Show more，点 Copy redirect URI。这个地址每个 Google 账号都不同，先别关页面。
4. **GitHub**：打开 [Settings → Developer settings → OAuth Apps](https://github.com/settings/developers)，点 New OAuth App。
   - Application name：随意，例如 `Gemini MCP`
   - Homepage URL：`https://gemini.google.com`
   - Authorization callback URL：粘贴刚才复制的地址
5. 注册后复制 Client ID，再点 Generate a new client secret，复制 secret。它只显示一次。
6. **Gemini**：只在自定义应用设置里填入 Client ID 和 secret，切勿发到聊天里，点 Next，在弹出的 GitHub 页面授权。

菜单名称可能随版本变化。第 3 到第 6 步参考了 [Darren Lester 的教程](https://dev.to/gde/supercharging-the-gemini-app-with-custom-mcp-connectors-skills-and-live-github-access-5ccn)。

## 验证

新开一个对话，输入 `@`，选 GitHub MCP Server，然后问：

```text
列出我最近更新的 5 个仓库，并告诉我每个仓库最后一次提交改了什么。
```

## 只读还是读写

地址末尾的 `/readonly` 会去掉所有写操作的工具。需要 Gemini 建 issue 或提交文件时，用 `https://api.githubcopilot.com/mcp/`。建议从只读开始：我们用读写版本时，Gemini 写长文档会截断内容。

`/readonly` 限制的是 Gemini 拿到的工具，不是 GitHub 授权本身。授权页会列出这个 OAuth App 申请的权限，请看清再点。不用时可以在 [GitHub 的授权列表](https://github.com/settings/applications)里撤销。

## 常见问题

**Gemini 说没有 GitHub 工具。** 接上之后也不是每条消息都会带上它。在这条消息里重新输入 `@` 选中 GitHub MCP Server。

**看不到刚改的代码。** 它读的是 GitHub，本地没有 push 的改动看不到。要么先 push，要么用 [Drive 同步](../README.zh-CN.md#二接-google-drive-同步)。
