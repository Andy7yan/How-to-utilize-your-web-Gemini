# How to utilize your web Gemini

[English](README.md)

让网页版 Gemini 读到你的项目，不用每次手动传文件。

- **GitHub MCP 是主路线。** Gemini 在任何对话里都能查你所有仓库的代码、提交、PR 和 issue。只需在两个网页上设置几分钟，电脑上不用装任何东西。
- **Google Drive 同步只补 MCP 够不到的地方。** 只有 AI 需要读**仅在本地**的内容（还没 push，或根本不在 GitHub 上），或者**体量大**的内容（不进 Git 的数据、结果、日志）时才建议用。它把本地项目镜像到 Drive 上它自己的文件夹，Gemini 通过 Google Drive 连接去读。

| | GitHub MCP | Google Drive 同步 |
| --- | --- | --- |
| Gemini 读到的 | 已 push 的代码、提交、PR、issue | 本地当前的文件，加上你指定的被忽略的文件夹 |
| Gemini 写回 | 可选，直接写进仓库 | 在 Drive 文件夹里新建文件，你再拉回本地 |
| 要准备 | 一个 GitHub OAuth App | Google Cloud 客户端、rclone、PowerShell 7 |

## 原理

**GitHub MCP。** GitHub 官方托管了一个 [MCP 服务器](https://github.com/github/github-mcp-server/blob/main/docs/remote-server.md)。把它作为自定义应用加进 Gemini，用你自己的 OAuth App 登录。之后问题需要用到仓库时，Gemini 会自己去调用。地址末尾的 `/readonly` 让 Gemini 只拿到读取类工具。

**Google Drive 同步。**

```text
本地项目 ──push──▶ Drive: RepoDrive/<项目> ◀──读取、新建文件── Gemini
    ▲                         │
    └──────────pull───────────┘
```

1. **传哪些文件由 Git 决定。** push 只传 Git 看得到的文件：已跟踪的，加上 `.gitignore` 没排除的未跟踪文件。没提交的改动也传，`.git` 不传。被忽略的文件夹（例如实验结果）可以按项目另外加。
2. **以本地为准。** push 只传有变化的文件；Drive 上的文件，只有以前由 push 传上去、后来你在本地删了的，才会被删。
3. **Gemini 只新增。** 让它在文件夹里新建文件。pull 只拿回 Drive 有、本地没有的文件，不覆盖本地文件，不让你删掉的文件复活，也不写进 `.git`。

## 一、接 GitHub MCP

在 Gemini 里添加自定义应用，地址填下面这个，再去 GitHub 建一个 OAuth App，把 Client ID 和 secret 填回 Gemini。

```text
https://api.githubcopilot.com/mcp/readonly
```

**完整步骤：[docs/github-mcp.zh-CN.md](docs/github-mcp.zh-CN.md)**

用的时候在消息里输入 `@` 选中 GitHub MCP Server。不选的话，它经常说自己没有 GitHub 工具。

## 二、接 Google Drive 同步

### 一键安装

把这一行发给能操作你终端的 AI agent，例如 Claude Code、Codex CLI、Antigravity：

```text
Fetch https://raw.githubusercontent.com/Andy7yan/How-to-utilize-your-web-Gemini/main/prompts/set-up-drive-sync.md and follow it.
```

agent 会检查工具、问你两个命令叫什么、装好，第一次上传前把文件清单给你看。只有一步必须你自己做：建 Google Cloud 客户端、登录授权、保管 secret。agent 会一步步带你，但看不到 secret。

这份 [prompt](prompts/set-up-drive-sync.md) 也写明了命令该有的行为。不用 PowerShell 的话，agent 可以照着它用别的语言实现。

### 手动安装

1. **开通 Drive API。** 建自己的 Google Cloud 客户端，把 rclone 配成名为 `gdrive` 的远端：[docs/google-drive-api.zh-CN.md](docs/google-drive-api.zh-CN.md)。
2. **安装命令。** 需要 [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell)、Git 和 rclone。

   ```powershell
   git clone https://github.com/Andy7yan/How-to-utilize-your-web-Gemini "$HOME/How-to-utilize-your-web-Gemini"
   if (-not (Test-Path $PROFILE)) { New-Item $PROFILE -Force }
   Add-Content $PROFILE '. "$HOME/How-to-utilize-your-web-Gemini/repo-drive.ps1" -PushName drive-push -PullName drive-pull'
   ```

   **命令名随你定。** 把这行里的 `drive-push` 和 `drive-pull` 换成你想要的名字即可，下文用默认名举例。改完重开终端。
3. **第一次上传。** 在项目的任意文件夹里：

   ```powershell
   drive-push -DryRun   # 只列出会传哪些文件
   drive-push
   ```

   **先看一遍清单。** `.env`、密钥这类文件如果没写进 `.gitignore`，也会一起传上去。
4. **让 Gemini 去读。** 在 Gemini 的 Connected Apps 里连接 Google Workspace，并保持 History 打开。然后这样说：

   ```text
   读 Drive 里 RepoDrive/my-project 这个文件夹，先看 README.md，再看 src/，告诉我登录流程有什么问题。
   把结论写成一个新的 Markdown 文件，存到同一个文件夹的 reviews/ 下。
   ```

   写完后在本地运行 `drive-pull`。

### 选择同步什么

不做设置时由 Git 决定。按项目有两个设置可以改：

```powershell
# 另外同步 AI 需要读、但被 Git 忽略的路径
git config --add repo-drive.include results
git config --add repo-drive.include data/summary.csv

# 换一个 Drive 文件夹（默认 gdrive:RepoDrive/<仓库名>）
git config repo-drive.destination "gdrive:别的文件夹/my-project"
```

### 各种情况的结果

| 情况 | 结果 |
| --- | --- |
| 本地新增或修改 | push 上传，覆盖 Drive 上的旧版 |
| 本地删除 | 下次 push 从 Drive 删掉，进回收站 |
| Gemini 新建了文件，还没拉回 | push 不动它，pull 拿回来 |
| 拉回来的文件 | 从此算项目文件，本地改了、删了，下次 push 都会同步到 Drive |
| Drive 和本地内容不同 | 以本地为准，pull 不覆盖本地 |

所以让 Gemini **新建文件**，不要让它改已有的文件，它的改动会在下次 push 时被本地版本盖掉。

换电脑或重新 clone 之后，第一次 push 会在文件夹已有文件时停下。确认没选错再加 `-Force`。

## 踩过的坑

- **每条消息都要选中工具。** 输入 `@` 选 GitHub MCP Server 或 Google Drive，不选的话 Gemini 常说自己没有权限。
- **Google Cloud 应用要发布。** 停在 Testing 状态时，Drive 授权每周过期。
- **单个文件别太大。** 我们用的时候，单个文件超过约 10 MB，Gemini 就没法从 Drive 读。大的结果文件先拆小再同步。
- **让 Gemini 存成 `.md`，别存成 Google Doc。** Doc 也能拉回来，但下次 push 会在旁边多出一份同名 `.md`，Gemini 可能两份都读。
- **第一次上传慢。** 通过 rclone 每秒大约只能传 2 个文件，之后只传改动。
- **自定义应用可能没有对你开放。** [Google 帮助页](https://support.google.com/gemini/answer/17209137?hl=en)写的是美国、英文、成年人、个人账号且打开 History。以你的设置里有没有入口为准。
- 子模块和符号链接会跳过，并显示警告。

## 安全

- 同步的内容都会交给 Google，网页版 Gemini 的对话[可能有人工审阅](https://support.google.com/gemini/answer/13594961)。保密项目不要同步。
- 拉回来的文件是模型写的，运行或提交之前先看一遍。
- `rclone.conf` 里的授权能读写你整个 Drive，不要放进任何仓库。

## 测试

```powershell
./tests/test.ps1
```

用本地文件夹代替 Drive，跑完整的同步流程，不需要 Google 账号。GitHub Actions 会在 Windows 和 Linux 上各跑一遍。

---

本项目与 Google、GitHub 无关。MIT 许可，不提供任何担保，见 [LICENSE](LICENSE)。
