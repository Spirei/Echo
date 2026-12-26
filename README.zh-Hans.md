<p align="center"><img src="https://cdn.jsdelivr.net/gh/Spirei/Echo@04392dcf8ba90e877e7ea6d8921bb8b9387b5d54/docs/images/icon.png" width="96" alt="Echo 橙色钥匙图标"></p>

<h1 align="center">Echo</h1>

<p align="center">在 Mac 上管理密码、通行密钥和验证码，连接现有的 Vaultwarden 或 Bitwarden 账户。</p>

<p align="center"><a href="#快速开始">快速开始</a> · <a href="#与原版相比">与原版相比</a> · <a href="#界面预览">界面预览</a> · <a href="Version.md">版本记录</a> · <a href="CHANGELOG.md">更新日志</a> · <a href="README.en.md">English</a></p>

![Echo 深色密码库，左侧切换分类，中间选择账户，右侧查看登录信息](https://cdn.jsdelivr.net/gh/Spirei/Echo@04392dcf8ba90e877e7ea6d8921bb8b9387b5d54/docs/images/echo/echo-vault-dark.png)

**macOS 26 及以上** · Apple Silicon 与 Intel · SwiftUI 原生客户端 · [GPL-3.0](LICENSE)

## 快速开始

1. **获取 Echo**　查看 [正式发布](https://github.com/Spirei/Echo/releases)。想试用开发版，可在 [GitHub Actions](https://github.com/Spirei/Echo/actions/workflows/ci.yml) 打开通过检查的构建，从 Artifacts 下载 `Echo-macOS-test-build`，或[从源码构建](#从源代码构建)。
2. **连接密码库**　打开 Echo，选择自托管 Vaultwarden、Bitwarden US 或 EU，登录已有账户。自托管用户填写自己的服务器地址。
3. **查找和填充**　在 Echo 中按 **⌘F** 搜索。要向其他应用输入凭据，先切换到目标窗口，按 **⇧⌘Space**，核对目标后再填充。

> Echo 仍处于 0.x 阶段，建议保留常用客户端。测试包使用临时签名，系统自动填充和 Safari 扩展需要开发者签名。自动输入需为 Echo Auto-Type 授予辅助功能权限。

## 与原版相比

Echo 基于 [Triwarden](https://github.com/sinhong2011/triwarden) 开发。下表对比的是[分支起点 a528b59](https://github.com/sinhong2011/triwarden/tree/a528b59d2160117d56d00023c6fd3e6cfc57b618)，该快照比 v0.15.2 多两个提交。部分能力来自后续上游更新，当前上游也可能已经支持。

| 使用场景 | 分支起点已有 | Echo 增加或改进了什么 |
| --- | --- | --- |
| 个性化外观 | 跟随系统、浅色、深色 | 独立选择页面配色和按钮强调色，支持渐变背景、指纹菜单栏图标 |
| 识别账户 | 网站图标和账户标识 | 上传头像或项目图标，切换圆形与圆角方形，常用网站内置高清图标 |
| 复制验证码 | 显示验证码和倒计时 | 平铺、列表两种布局，查找结果中直接点击验证码复制，临近过期时变色 |
| 网站与应用 | 同一登录项保存多个地址 | 区分网站、Android、iOS 地址，突出协议前缀，点击整行复制 |
| 浏览器填充 | 按已保存网址匹配 | 没有匹配项时可搜索整个密码库，核对网站和端口后仅填一次或记住网站 |
| 文件分享 | 通过 Send 分享文件 | 可以下载自己分享的文件，下载前检查有效期和访问限制 |
| 终端与 SSH | SSH 代理和 Git 签名 | 支持 `ssh://`，授权前区分登录和签名，可选按窗口标题推荐登录项 |

## 界面预览

以下图片使用 Echo 内置演示数据。点击图片可查看原图。

| 快速查找 | 验证码 |
| :---: | :---: |
| ![查找登录项和常用命令](https://cdn.jsdelivr.net/gh/Spirei/Echo@04392dcf8ba90e877e7ea6d8921bb8b9387b5d54/docs/images/echo/echo-palette-dark.png) | ![验证码与剩余时间](https://cdn.jsdelivr.net/gh/Spirei/Echo@04392dcf8ba90e877e7ea6d8921bb8b9387b5d54/docs/images/echo/echo-codes-dark.png) |

<table>
  <tr>
    <td width="67%" align="center"><img src="https://cdn.jsdelivr.net/gh/Spirei/Echo@04392dcf8ba90e877e7ea6d8921bb8b9387b5d54/docs/images/echo/echo-send-file-zh.png" alt="在 Echo 的 Send 文件名旁点击下载按钮"></td>
    <td width="33%" align="center"><img src="https://cdn.jsdelivr.net/gh/Spirei/Echo@04392dcf8ba90e877e7ea6d8921bb8b9387b5d54/docs/images/echo/echo-ssh-git-zh.png" alt="Echo 授权窗口中显示发起签名的终端、Git、所用密钥和授权时间"></td>
  </tr>
  <tr>
    <td><strong>下载自己分享的文件</strong><br>在 Send 中选中文件，点击文件名右侧的下载按钮。设有分享密码时需要先输入密码，限制访问次数的文件会在下载前提示。</td>
    <td><strong>确认 SSH 签名用途</strong><br>授权前可以核对发起请求的应用、使用的密钥，以及本次操作是登录服务器还是为 Git 提交或标签签名。</td>
  </tr>
</table>

<details>
<summary>查看更多界面 · 浅色、窄窗口、设置与菜单栏</summary>

<table>
<tr><td width="68%"><img src="https://cdn.jsdelivr.net/gh/Spirei/Echo@04392dcf8ba90e877e7ea6d8921bb8b9387b5d54/docs/images/echo/echo-vault-light.png" alt="浅色密码库"></td><td><img src="https://cdn.jsdelivr.net/gh/Spirei/Echo@04392dcf8ba90e877e7ea6d8921bb8b9387b5d54/docs/images/echo/echo-vault-narrow.png" alt="窄窗口"></td></tr>
<tr><td><img src="https://cdn.jsdelivr.net/gh/Spirei/Echo@04392dcf8ba90e877e7ea6d8921bb8b9387b5d54/docs/images/echo/echo-settings-dark.png" alt="设置"></td><td><img src="https://cdn.jsdelivr.net/gh/Spirei/Echo@04392dcf8ba90e877e7ea6d8921bb8b9387b5d54/docs/images/echo/echo-menubar.png" alt="菜单栏面板"></td></tr>
</table>

</details>

## 使用指南

**在 Echo 里查找项目。** 点击密码库右上角的查找按钮，或从帮助菜单打开命令面板。即使 Echo 原先在后台，选中登录项按回车也只会打开详情。需要向其他应用填充时，在目标应用里按 **⇧⌘Space**，确认面板显示的目标后再填充。

**在新网站用已有账号登录。** 浏览器扩展没有找到匹配项时，点“搜索所有登录信息”，选中账号后在 Echo 中核对目标网站。选“仅填充一次”会保留原来的网址列表。选“填充并记住”只会添加当前网站的主机和端口。已有更严格的匹配规则时，可以回到密码库中单独调整。

**从终端查找登录信息。** 在“设置 → 快捷键”中开启窗口标题匹配，授予 Echo Auto-Type 辅助功能权限。比如在标题含有 <code>root@web-1</code> 的窗口按 ⇧⌘Space，Echo 就能推荐名为 <code>web-1</code> 的个人登录项。确认终端正在等待输入密码，再按回车填入，默认不会自动提交。详见[匹配规则](docs/auto-type.md)和[更新日志](CHANGELOG.md)。

**自动填充**　在「系统设置 → 通用 → 自动填充与密码」中启用 Echo。其他浏览器可按[扩展指南](BrowserExtension/WebExtension/README.md)构建并连接扩展。

**离线使用：**你可以解锁并查看加密存储在这台 Mac 上的密码库。新增、编辑、导入和删除项目时必须连接服务器；更改不会排队等待稍后上传。

<details>
<summary>完整功能清单</summary>

**原生密码库体验**

- 管理登录信息、安全笔记、银行卡、身份信息、SSH 密钥、银行账户、驾照和护照，并支持文件夹、收藏、自定义字段、附件、归档和回收站。
- 同时使用多个 Vaultwarden 或 Bitwarden 账户，包括共享密码库和集合；通过 WebSocket 实时同步。支持密码、双重验证和单点登录（SSO）。
- Echo 支持 Bitwarden V1 和 V2 加密格式。你可以继续使用原来的服务器和主密码，无需手动迁移密码库。
- 搜索所有密码库，并按类型、文件夹、收藏、一次性密码、通行密钥及 Watchtower 问题筛选结果。
- 在项目编辑器中添加、下载或移除附件；从当前浏览器标签页新建登录信息时，自动预填网站信息。

**快速访问**

- 在任何 App 中使用命令面板查找项目、复制信息或自动输入用户名和密码。
- 自定义全局快捷键，从菜单栏面板查看相关登录信息、一次性密码和密码生成器。
- 浏览器扩展可在 App 内批准后填充和保存登录信息，支持 Safari、Chrome、Edge、Brave、Arc 和 Firefox，以及 Vivaldi、Opera、Helium、Zen、LibreWolf 等大多数基于 Chromium 或 Firefox 的浏览器（在设置中连接）。在注册表单上，它会建议强密码和你的邮箱或私密地址（`you+tag@`），并在页面内询问“保存此登录信息？”。通行密钥登录使用 macOS 系统自动填充；浏览器扩展目前尚未处理通行密钥登录。

**macOS 集成与安全工具**

- 系统自动填充支持密码、通行密钥和一次性密码；可使用 Touch ID 或 PIN 解锁。
- 已复制的机密信息会自动从剪贴板清除；SSH agent 可使用密码库中的 SSH 密钥签署 Git 提交。
- 可在屏幕共享、录制和截图时隐藏 Echo；自托管服务器可使用私有 CA 和 Cloudflare Access 等额外请求标头。
- Watchtower 会找出弱密码、重复使用、泄露和不安全的密码，并提示尚未启用双重验证的网站。重复使用的密码可按引导清理：选出要保留的登录信息，再更改或删除其余项目。
- 支持双重验证、设备管理、紧急访问、Send、密码与用户名生成器，以及多种导入／导出格式；还可导出为受密码保护的 KeePass（.kdbx）数据库，在 KeePassXC、KeePassium 和 Strongbox 中打开。

完整功能与限制请参阅[英文 README](README.en.md)和[产品路线图](docs/ROADMAP.md)。

</details>

## 命令行与本地 API 密钥

在“设置 › 开发者”启用 **Answer the tw command**，再使用 **Terminal Helper Setup…** 安装 `tw`。

```bash
tw get github | pbcopy
tw code github
tw status
tw run
tw tools list
tw generate --length 32
tw lock
```

本地 API 密钥功能默认隐藏。启用“设置 › 开发者 › Show Secrets”后，可以按照引导完成“保存密钥 → 提供给工具或项目 → 检查授权 → 再次使用”的流程。请参阅[入门指南](docs/local-api-keys-getting-started.md)。
每个 API 密钥项目会显示使用它的工具；“Access › Permissions”和“Access › History”可用于检查有效授权和以往决定。

## 从源代码构建

需要 macOS 26、Xcode 26、[XcodeGen](https://github.com/yonaskolb/XcodeGen)、Node.js 和 pnpm。

```bash
brew install xcodegen node pnpm
```

```bash
git clone https://github.com/Spirei/Echo.git
cd Echo
make run
```

运行 `make` 可查看所有命令；常用命令包括 `make test`、`make selftest`、`make uitest` 和 `make snapshots`。

## 安全性、辅助功能与语言

使用主密码登录或同步 V2 账户时，Echo 会验证账户安全版本和公钥的数字签名。如果验证失败，Echo 会停止登录或拒绝本次同步。

你的主密码不会离开这台 Mac。上传前，Echo 会在 Mac 上加密密码库内容。详情与漏洞报告方式请参阅 [SECURITY.md](SECURITY.md)。

Echo 提供 VoiceOver 标签、键盘快捷键、增强对比度和减弱动态效果支持。App 支持 English、Deutsch、繁體中文、粵語、简体中文、日本語、한국어、Français、Español、Polski 和ไทย；已知限制请参阅 [ACCESSIBILITY.md](ACCESSIBILITY.md)。

## 其他语言

[English](README.en.md) · [繁體中文](README.zh-Hant.md) · [粵語](README.zh-HK.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · [Français](README.fr.md) · [Español](README.es.md) · [Deutsch](README.de.md) · [Türkçe](README.tr.md) · [Polski](README.pl.md)

## 许可证

Echo 是依照 [GNU General Public License v3.0](LICENSE) 发布的自由软件。许可证适用于源代码。修改版本使用原项目的名称及图标须征得授权。Echo 使用独立的名称和图标。Echo 与 Bitwarden, Inc. 或 Vaultwarden 项目没有隶属或合作关系。
