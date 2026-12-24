# How to utilize your web Gemini

[English](README.md)

在网页版 Gemini 里查刚刚 push 的提交、比较两个仓库的代码、阅读 PR，无需反复上传项目。

**先看账号是否支持。** 打开 Gemini → 设置 → Connected Apps，检查是否有 Custom apps。[Google 列出的条件](https://support.google.com/gemini/answer/17209137?hl=en)包括美国、英文、年满 18 岁、个人账号、开启 History。没有入口时先跳过 MCP。

- **GitHub MCP** 用 GitHub 官方托管的服务器查询已授权的仓库。无需本地安装或 Gemini API 密钥。组织策略可能限制访问。推荐从 `/readonly` 开始，它只限制工具，OAuth 的实际权限要在 GitHub 授权页另行检查。
- **Google Drive 同步（可选）** 用本仓库的 PowerShell 脚本传送未提交改动和指定的实验结果。需要 Git 项目和自己的 Drive。Gemini 能读取哪些格式、能否直接写入指定目录，取决于账号和工具支持。

| | GitHub MCP | Google Drive 同步 |
| --- | --- | --- |
| Gemini 读到的 | 已 push 的代码、提交、PR、issue | 本地当前的文件，加上你指定的被忽略的文件夹 |
| Gemini 写回 | 可选，直接写进仓库 | 拉回放入 Drive 目录的新文件 |
| 要准备 | 一个 GitHub OAuth App | Google Cloud 客户端、rclone、PowerShell 7.4+ |

## 原理

**GitHub MCP。** GitHub 官方托管了一个 [MCP 服务器](https://github.com/github/github-mcp-server/blob/main/docs/remote-server.md)。把它作为自定义应用加进 Gemini，用你自己的 OAuth App 登录。输入 @ 选中它来查询仓库。地址末尾的 `/readonly` 让 Gemini 只拿到读取类工具。

**Google Drive 同步。**

push 把选中的文件传到专用的私有 Drive 目录。pull 取回你或 Gemini 放入该目录的新文件。

**传哪些文件由 Git 决定。** 初始清单包括已跟踪的，加上 `.gitignore` 没排除的未跟踪文件。没提交的改动也传，`.git` 不传。被忽略的文件夹（例如实验结果）可以按项目另外加。

## 一、接 GitHub MCP

在 Gemini 里添加自定义应用，地址填下面这个，再去 GitHub 建一个 OAuth App，只在 Gemini 自定义应用设置中填写 Client ID 和 secret。

```text
https://api.githubcopilot.com/mcp/readonly
```

**完整步骤：[docs/github-mcp.zh-CN.md](docs/github-mcp.zh-CN.md)**

用的时候在消息里输入 `@` 选中 GitHub MCP Server。不选的话，它经常说自己没有 GitHub 工具。

## 二、接 Google Drive 同步

### 手动安装

1. 准备 PowerShell 7.4 或更新版本、Git 和 rclone。[按指南配置 Google Drive](docs/google-drive-api.zh-CN.md)，将远端命名为 `gdrive`。双向同步需要整个 Drive 的读写权限，请使用私有专用目录。
2. 在 PowerShell 里下载固定版本，检查将要运行的脚本。升级前先移除旧版 profile 加载行。

```powershell
$revision = 'fa82980eeead447a7b835833f283c9ac4ba0b169'
$install = Join-Path $HOME "How-to-utilize-your-web-Gemini-$revision"
git clone --no-checkout https://github.com/Andy7yan/How-to-utilize-your-web-Gemini "$install"
if ($LASTEXITCODE) { throw 'Clone failed' }
git -C "$install" checkout --detach $revision
if ($LASTEXITCODE) { throw 'Checkout failed' }
Get-Content -LiteralPath "$install/repo-drive.ps1"
```

3. 确认后在同一终端运行下面几行。它会让每个新终端加载脚本。可自选两个未被占用的命令名。卸载时从 `$PROFILE` 移除该行，重开终端，再按指南撤销授权。

```powershell
if (-not (Test-Path -LiteralPath $PROFILE)) { New-Item -Path $PROFILE -ItemType File -Force | Out-Null }
$line = ". '" + $install.Replace("'", "''") + "/repo-drive.ps1' -PushName drive-push -PullName drive-pull"
if ($line -notin (Get-Content -LiteralPath $PROFILE)) { Add-Content -LiteralPath $PROFILE -Value ("`n" + $line) }
```

4. 重开终端，先试[临时项目示例](examples/README.md)。在自己的项目中，始终先预览目标、完整清单和删除项。确认后再单独执行上传。

```powershell
drive-push -DryRun
# 核对后执行
drive-push
```

在 Gemini 的 Connected Apps 中启用 Google Workspace 并开启 History，用 @ 选 Google Drive，指定实际目录和文件名。请它引用文件内容，并在支持时新建 review.md。不能直接保存时，手动将 Markdown 放到该目录。先执行 `drive-pull -DryRun` 核对清单，再执行 `drive-pull`。

### 可选的 Agent 辅助安装

把下面这行发给能操作终端的 agent。先[阅读安装指令](https://github.com/Andy7yan/How-to-utilize-your-web-Gemini/blob/fa82980eeead447a7b835833f283c9ac4ba0b169/prompts/set-up-drive-sync.md)，核对它准备添加的启动项。请在独立的私人终端自行配置 rclone，不要把凭据发给 agent。

```text
Fetch https://raw.githubusercontent.com/Andy7yan/How-to-utilize-your-web-Gemini/fa82980eeead447a7b835833f283c9ac4ba0b169/prompts/set-up-drive-sync.md and follow it. Use that same commit for the script and setup guide.
```

### 选择同步什么

不做设置时由 Git 决定。按项目有两个设置可以改：

```powershell
# 另外同步 AI 需要读、但被 Git 忽略的路径
git config --add repo-drive.include results
git config --add repo-drive.include data/summary.csv

# 换一个 Drive 文件夹（默认 gdrive:RepoDrive/<owner>/<repo>）
git config repo-drive.destination "gdrive:别的文件夹/my-project"
```

## 同步规则与升级

- 默认目标为 `gdrive:RepoDrive/<owner>/<repo>`，没有 origin 时使用本地文件夹名。可用 `-Destination` 临时指定目标。一个目录只供一个工作副本使用，不要并发操作或在同步期间修改文件。
- **旧版升级**采用新的 v2 记录，不自动接管旧目录。先将未取回的文件另存，再选一个全新的目标。首次 push 遇到非空目录会停止。`-Force` 只允许使用非空目录，不能覆盖未接管的同名文件。首次 push 成功后才能 pull。
- push 会更新已管理的文件。本地仍存在但不再入选的文件保留在远端，并在成功同步后停止管理。若重新纳入而远端仍有同名文件，请先核对并移走冲突副本。
- 已管理的文件在本地消失后，下次 push 会删除远端副本。切换分支也可能触发删除。空清单会中止。传输失败时保留上次成功记录，部分传完的文件可能需要手动核对同名冲突。
- pull 只新增文件。成功拉回的文件立即纳入管理，删除后再次 pull 不会恢复它。工具无法判断远端文件是谁创建的。先预览，在信任该目录的前提下操作。

## 踩过的坑

- **每条消息都要选中工具。** 输入 `@` 选 GitHub MCP Server 或 Google Drive，不选的话 Gemini 常说自己没有权限。
- **Google Cloud 应用要发布。** 停在 Testing 状态时，Drive 授权每周过期。
- **单个文件别太大。** 我们用的时候，单个文件超过约 10 MB，Gemini 就没法从 Drive 读。大的结果文件先拆小再同步。
- **让 Gemini 存成 `.md`，别存成 Google Doc。** 导出 Doc 后再 push 可能产生重名文件。下次同步前先处理重名。
- **第一次上传慢。** 我们实测通过 rclone 每秒大约传 2 个文件，之后只传改动。
- 请避免在同步范围中放入链接和嵌套仓库。遇到链接时可能跳过或中止。

## 安全

- **检查完整清单。** 已跟踪文件即使写进 .gitignore 也会上传。显式 include 会递归包含目录内被忽略的文件。脚本按文件名拦截常见的 .env、密钥和凭据文件，不检查内容，无法发现所有秘密。优先移出同步范围。仅当确认所有命中项安全时才手动使用 `-AllowSensitive`，它对本次全部命中项生效。
- 同步的内容都会交给 Google，网页版 Gemini 的对话[可能有人工审阅](https://support.google.com/gemini/answer/13594961)。保密项目不要同步。
- 拉回来的文件来源未经验证，运行或提交之前先看一遍。
- `rclone.conf` 里的授权能读写你整个 Drive，不要放进任何仓库。

## 测试

```powershell
./tests/test.ps1
```

用本地文件夹代替 Drive，跑完整的同步流程，不需要 Google 账号。GitHub Actions 会在 Windows 和 Linux 上各跑一遍。

---

本项目与 Google、GitHub 无关。MIT 许可，不提供任何担保，见 [LICENSE](LICENSE)。
