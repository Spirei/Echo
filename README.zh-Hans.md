<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Echo App 图标">
</p>

<h1 align="center">Echo</h1>

<p align="center"><a href="Version.md">版本记录</a> · <a href="CHANGELOG.md">详细更新日志</a></p>

<p align="center">
  专为 <a href="https://github.com/dani-garcia/vaultwarden">Vaultwarden</a> 和 Bitwarden 打造的原生 Mac 密码管理器。<br>
  使用 Swift 和 SwiftUI 开发，支持 macOS 26。
</p>

<p align="center">Echo 基于 <a href="https://github.com/sinhong2011/triwarden">Triwarden</a> 开发。</p>

<p align="center">
  <a href="README.md">English</a> · <a href="README.zh-Hant.md">繁體中文</a> ·
  <a href="README.zh-HK.md">粵語</a> · 简体中文 · <a href="README.ja.md">日本語</a> ·
  <a href="README.ko.md">한국어</a> · <a href="README.fr.md">Français</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.de.md">Deutsch</a> ·
  <a href="README.tr.md">Türkçe</a> ·
  <a href="README.pl.md">Polski</a>
</p>

<p align="center">
  <a href="https://github.com/Spirei/Echo/releases"><img src="https://img.shields.io/badge/%E7%89%88%E6%9C%AC%E5%8F%91%E5%B8%83-macOS-000000?style=for-the-badge&amp;logo=apple&amp;logoColor=white" alt="Echo macOS 版本发布"></a>
</p>

<p align="center">
  <a href="https://github.com/Spirei/Echo/actions/workflows/ci.yml"><img src="https://github.com/Spirei/Echo/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue" alt="许可证：GPL-3.0"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-black?logo=apple" alt="macOS 26 或更高版本">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&amp;logoColor=white" alt="Swift 6">
</p>

<p align="center">
  <img src="docs/images/echo-vault-dark.webp" width="960" alt="Echo 深色渐变主题密码库，带原生窗口控制及右下角新增、同步、锁定按钮">
  <br><sub>原生 macOS 密码库界面</sub>
</p>

> 详细功能和技术细节请参阅[英文 README](README.md)。以下截图为当前版本的内置演示密码库。

> **状态：**目前仍处于早期版本（0.x）。Echo 已经可以连接真实的 Vaultwarden 和 Bitwarden 账户，
> 并完成了两者的兼容性测试；在 1.0 发布前，仍建议保留你原来使用的客户端。截图使用内置演示密码库。

## 界面一览

<table>
  <tr>
    <td align="center" width="66%"><img src="docs/images/echo-vault-light.webp" alt="Echo 浅色外观密码库"></td>
    <td align="center" width="34%"><img src="docs/images/echo-vault-narrow.webp" alt="Echo 窄窗口的原生按钮和右下角操作"></td>
  </tr>
  <tr>
    <td align="center"><strong>浅色外观</strong><br>可选择页面配色、图标形状与强调色</td>
    <td align="center"><strong>自适应窄窗口</strong><br>分栏切换，新增、同步、锁定随时可用</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/echo-settings-dark.webp" alt="与密码库配色一致的 Echo 设置窗口"></td>
    <td align="center"><img src="docs/images/echo-menubar.webp" width="320" alt="菜单栏快捷搜索、验证码与操作"></td>
  </tr>
  <tr>
    <td align="center"><strong>设置与外观</strong><br>管理账户、安全、快捷键和浏览器集成</td>
    <td align="center"><strong>菜单栏快捷访问</strong><br>查找密码、切换账户、复制验证码</td>
  </tr>
</table>

顶部提供全局查找与通知，列表支持筛选；右下角可新建项目、同步或锁定密码库。收窄窗口时分栏依次显示，操作按钮始终保留。

<table>
  <tr>
    <td><img src="docs/images/echo-palette-dark.webp" alt="命令面板"></td>
    <td><img src="docs/images/echo-codes-dark.webp" alt="验证码列表及倒计时"></td>
  </tr>
  <tr>
    <td align="center"><strong>命令面板</strong> · ⇧⌘Space 随时呼出</td>
    <td align="center"><strong>验证码</strong> · 一键复制和有效期提示</td>
  </tr>
  <tr>
    <td><img src="docs/images/generator.jpg" alt="密码生成器"></td>
    <td><img src="docs/images/watchtower.jpg" alt="密码库安全监测"></td>
  </tr>
  <tr>
    <td align="center"><strong>生成器</strong> · 生成密码、密码短语或用户名</td>
    <td align="center"><strong>安全监测</strong> · 检查弱密码、重复使用和泄露风险</td>
  </tr>
</table>

## Echo 0.2 新功能

**在 Echo 里查找项目。** 点击密码库右上角的查找按钮，或从帮助菜单打开命令面板。即使 Echo 原先在后台，选中登录项按回车也只会打开详情。需要向其他应用填充时，在目标应用里按 **⇧⌘Space**，确认面板显示的目标后再填充。

**在新网站用已有账号登录。** 浏览器扩展没有找到匹配项时，点“搜索所有登录信息”，选中账号后在 Echo 中核对目标网站。选“仅填充一次”会保留原来的网址列表。选“填充并记住”只会添加当前网站的主机和端口。已有更严格的匹配规则时，可以回到密码库中单独调整。

<table>
  <tr>
    <td width="67%" align="center"><img src="docs/images/echo-send-file-zh.webp" alt="在 Echo 的 Send 文件名旁点击下载按钮"></td>
    <td width="33%" align="center"><img src="docs/images/echo-ssh-git-zh.webp" alt="Echo 授权窗口中显示发起签名的终端、Git、所用密钥和授权时间"></td>
  </tr>
  <tr>
    <td><strong>下载自己分享的文件</strong><br>在 Send 中选中文件，点击文件名右侧的下载按钮。设有分享密码时需要先输入密码，限制访问次数的文件会在下载前提示。</td>
    <td><strong>确认 SSH 签名用途</strong><br>授权前可以核对发起请求的应用、使用的密钥，以及本次操作是登录服务器还是为 Git 提交或标签签名。</td>
  </tr>
</table>

**从终端查找登录信息。** 在“设置 → 快捷键”中开启窗口标题匹配，授予 Echo Auto-Type 辅助功能权限。比如在标题含有 <code>root@web-1</code> 的窗口按 ⇧⌘Space，Echo 就能推荐名为 <code>web-1</code> 的个人登录项。确认终端正在等待输入密码，再按回车填入，默认不会自动提交。详见[匹配规则](docs/auto-type.md)和[更新日志](CHANGELOG.md)。

## 安装

需要 macOS 26（Tahoe）或更高版本。

你可以按照下方说明从源码构建 Echo。可用的安装包将在 [Echo 发布页](https://github.com/Spirei/Echo/releases) 提供。

**浏览器扩展：** Safari 扩展随签名的 App 构建提供。Chrome、Edge、Brave、Firefox 和 Zen 扩展可以从[源码](BrowserExtension/WebExtension/README.md)构建。

## 开始使用

1. 打开 Echo，选择你的 Vaultwarden 服务器、Bitwarden US 或 Bitwarden EU，然后登录现有账户。
2. 前往“系统设置 › 通用 › 自动填充与密码”启用 Echo，即可填充密码、通行密钥和验证码。
3. 在 Echo 中按 **⌘F** 搜索密码库；在任何 App 中按 **⇧⌘Space** 打开命令面板。
   自动输入需要授予 **Echo Auto-Type** 辅助功能权限；浏览器扩展则可在设置中选择和连接。

**离线使用：**你可以解锁并查看加密存储在这台 Mac 上的密码库。新增、编辑、导入和删除项目时必须连接服务器；更改不会排队等待稍后上传。

## 功能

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

完整功能与限制请参阅[英文 README](README.md)和[产品路线图](docs/ROADMAP.md)。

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

**下载测试版**。在 [GitHub Actions → CI](https://github.com/Spirei/Echo/actions/workflows/ci.yml) 打开对应提交的构建记录。客户端检查通过后，可在 **Artifacts** 下载 `Echo-macOS-test-build`。当 Apple Silicon 运行器繁忙时，维护者可以在 **Run workflow** 中选择 `macos-26-intel`，上传前会检查 Intel 和 Apple Silicon 两种架构。测试版使用临时签名，系统自动填充和 Safari 扩展等功能需要开发者签名。

## 安全性、辅助功能与语言

使用主密码登录或同步 V2 账户时，Echo 会验证账户安全版本和公钥的数字签名。如果验证失败，Echo 会停止登录或拒绝本次同步。

你的主密码不会离开这台 Mac。上传前，Echo 会在 Mac 上加密密码库内容。详情与漏洞报告方式请参阅 [SECURITY.md](SECURITY.md)。

Echo 提供 VoiceOver 标签、键盘快捷键、增强对比度和减弱动态效果支持。App 支持 English、Deutsch、繁體中文、粵語、简体中文、日本語、한국어、Français、Español、Polski 和ไทย；已知限制请参阅 [ACCESSIBILITY.md](ACCESSIBILITY.md)。

## 支持与贡献

## 许可证

Echo 是依照 [GNU General Public License v3.0](LICENSE) 发布的自由软件。许可证适用于源代码。修改版本使用原项目的名称及图标须征得授权。Echo 使用独立的名称和图标。Echo 与 Bitwarden, Inc. 或 Vaultwarden 项目没有隶属或合作关系。
