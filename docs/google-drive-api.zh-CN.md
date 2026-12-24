# Google Drive API：建自己的客户端

[English](google-drive-api.md)

rclone 要读写你的 Drive，需要一个 Google Cloud 里的 OAuth 客户端。以前可以借用 rclone 自带的公共客户端，但 [rclone 官方文档](https://rclone.org/drive/#making-your-own-client-id)说它会在 2026 年内停用，所以要自己建一个。这几步涉及登录、授权和密钥，只能你自己点，别交给 agent。

个人使用不需要提交 Google 审核。Google 的页面经常改版，按钮对不上时以 rclone 官方文档为准。

## 一、在 Google Cloud 建客户端

1. 打开 [Google Cloud Console](https://console.cloud.google.com/)，新建一个项目，名字随意。
2. 在 APIs & Services 里搜索 Google Drive API，点 Enable。
3. 打开 OAuth consent screen，点 Get started。应用名随意，支持邮箱填自己的，Audience 选 External，一路创建。
4. 打开 Data Access，点 Add or remove scopes，加入需要的权限（见下一节），保存。
5. 打开 Audience，把自己的邮箱加进 Test users。
6. 打开 Clients，新建 OAuth client，类型选 Desktop app。记下 Client ID 和 Client secret。
7. 回到 Audience，点 Publish app。**停在 Testing 状态也能用，但授权每周过期，每周都要重新登录一次。** 如果按钮是灰的，先去 Branding 填主页和隐私政策链接，自己的 GitHub Pages 页面就行。

## 二、权限选哪个

| Scope | rclone 能看到什么 | 适合 |
| --- | --- | --- |
| `drive` | 整个 Drive，可读写 | 要用 pull 命令拿回 Gemini 写的文件 |
| `drive.file` | 只有 rclone 自己上传的文件 | 只上传，不往回拿 |

Gemini 新建的文件不是 rclone 创建的，`drive.file` 看不到，所以双向使用只能选 `drive`。代价是这个客户端的授权能读写你整个 Drive，`rclone.conf` 要当密码保管。

在 Data Access 里填的完整地址是 `https://www.googleapis.com/auth/drive` 或 `https://www.googleapis.com/auth/drive.file`。

## 三、配置 rclone

```powershell
winget install Rclone.Rclone
rclone config
```

依次选：

1. `n` 新建，名字填 `gdrive`。
2. 类型填 `drive`。
3. 粘贴 Client ID 和 Client secret。
4. scope 选 `drive`（或 `drive.file`）。
5. 其余一路回车，问到浏览器授权时选 `y`。

浏览器会提示“Google 尚未验证此应用”。这个应用是你刚建的，点高级，再继续。

验证：

```powershell
rclone lsd gdrive:
```

检查命令是否成功退出。使用 drive.file 时，列表可能为空。只上传时请用全新的专用目录，冲突检查无法发现授权范围以外的文件。不要把已有目标使用的远端名称改绑到另一个账号或变更授权范围。

## 撤销

在 [Google 账号的第三方连接](https://myaccount.google.com/connections)里移除这个应用，再用 `rclone config delete gdrive` 删掉本地配置。
