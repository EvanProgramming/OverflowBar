<h1 align="center">
  <picture>
    <source media="(max-width: 520px) and (prefers-color-scheme: dark)" srcset="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/overflowbar-mobile-dark.webp" />
    <source media="(max-width: 520px)" srcset="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/overflowbar-mobile-light.webp" />
    <source media="(prefers-color-scheme: dark)" srcset="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/overflowbar-dark.webp" />
    <img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/overflowbar-light.webp" width="100%" alt="OverflowBar" />
  </picture>
</h1>

<p align="center">
  <strong>Mac 菜单栏挤满了？把不常点的图标收进第二排。</strong><br />
  点一下 OverflowBar 展开第二排，再点图标，打开的还是 App 自己的菜单。
</p>

<p align="center">
  <a href="https://github.com/EvanProgramming/OverflowBar/releases/download/v1.6.4/OverflowBar-1.6.4.dmg">
    <picture><img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/mac-button-zh.png" width="220" height="60" alt="下载 Mac 版" /></picture>
  </a>
  <br />
  <sub><a href="https://github.com/EvanProgramming/OverflowBar/releases/download/v1.6.4/OverflowBar-1.6.4.dmg">下载 DMG</a> · <a href="https://github.com/EvanProgramming/OverflowBar/releases/latest">v1.6.4</a> · 免费开源 · macOS&nbsp;15、26&nbsp;和&nbsp;27 · <a href="README.md">English</a></sub>
</p>

<p align="center">
  <a href="https://github.com/EvanProgramming/OverflowBar/raw/6f4f8f2104b5e8fa2eb10597b37b81ecf6d04874/assets/overflowbar-demo.zh-CN.mp4"><img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@6f4f8f2104b5e8fa2eb10597b37b81ecf6d04874/assets/overflowbar-demo.zh-CN.gif" width="640" alt="在 OverflowBar 1.6.4 展开第二排，点示例网盘 Demo Drive 的云朵图标，原生菜单里可以选「Pause Syncing」暂停同步" /></a><br />
  <sub><a href="https://github.com/EvanProgramming/OverflowBar/raw/6f4f8f2104b5e8fa2eb10597b37b81ecf6d04874/assets/overflowbar-demo.zh-CN.mp4">7 秒演示（MP4）</a> · 示例网盘 Demo Drive 只同步本机的测试文件。</sub>
</p>

<p align="center">
  <a href="https://overflowbar.top/zh/">中文官网</a> ·
  <a href="#键盘快捷键">快捷键</a> ·
  <a href="docs/README.md">指南</a> ·
  <a href="https://overflowbar.top/zh/help/">帮助</a> ·
  <a href="PRIVACY.md">隐私说明</a> ·
  <a href="RELEASE_NOTES.md">新版变化</a>
</p>

## 安装

打开 [DMG](https://github.com/EvanProgramming/OverflowBar/releases/download/v1.6.4/OverflowBar-1.6.4.dmg)，把 **OverflowBar** 拖进「应用程序」，从那里打开。Apple 芯片和 Intel Mac 共用一个安装包。Intel Mac 和 macOS 15 尚未完成真机验证。[兼容性说明](docs/INSTALLATION.md#compatibility)

<details>
<summary><strong>用 Homebrew 安装</strong></summary>

<pre tabindex="0"><code>brew tap EvanProgramming/overflowbar https://github.com/EvanProgramming/OverflowBar.git
brew install --cask EvanProgramming/overflowbar/overflowbar</code></pre>

[更新和卸载](docs/HOMEBREW.md)

</details>

社区版采用临时签名（ad hoc），没有经过 Apple 公证。如果 macOS 拦住了下载的应用，请先确认来源，再查看 [Apple 的说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。

## 先挪一个图标试试

拿网盘试试。平时让它在后台同步，连上手机热点时再点开菜单暂停同步。

1. 在 [OverflowBar Setup](docs/USAGE.md#first-launch) 里点一下示例菜单栏，试试第二排。按提示给 OverflowBar 开启「辅助功能」，再进入布局编辑器。
2. 在 **Menu Bar Layout** 里，把网盘图标拖到 **Second Row**，或勾选右侧的方框。点 **Apply**，原来的图标就会隐藏。
3. 点菜单栏里的 OverflowBar 图标 <picture><img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/menu-bar-symbol.svg" width="18" height="16" alt="" /></picture> 展开第二排，再点网盘图标，从原来的菜单里选「暂停同步」。

<p align="center">
  <a href="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@4298a42029c0c5662cfa8a7da17ece49ee6b55d5/docs/assets/layout-preview.png"><img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@4298a42029c0c5662cfa8a7da17ece49ee6b55d5/docs/assets/layout-preview.png" width="620" height="482" alt="布局编辑器里，邮件留在菜单栏，快捷指令和音乐放在第二排" /></a><br />
  <sub>也可以像图里这样，邮件留在上面，快捷指令和音乐放在第二排。</sub>
</p>

想挪回来，右键点 OverflowBar，选 **Edit Layout…**，取消勾选，再点 **Apply**。还没应用的修改可以点 **Discard** 放弃。

macOS 15 和 26 可以按图标选。**macOS 27** 用系统的菜单栏开关，同一个 App 的图标要一起移。系统没有提供开关的项目不能隐藏。自动调整开关后，OverflowBar 会关闭「系统设置」窗口，包括原本就开着的窗口。[macOS 27 使用说明](RELEASE_NOTES_MACOS27.md)

### 键盘快捷键

| 在第二排 | 按键 |
| --- | --- |
| 选图标 | <kbd>←</kbd> <kbd>→</kbd> |
| 打开 | <kbd>回车</kbd> |
| 模拟右键 | <kbd>Shift</kbd> + <kbd>回车</kbd> |
| 收起 | <kbd>Esc</kbd> |

在布局编辑器里，按 <kbd>⌘F</kbd> 查找图标，按 <kbd>回车</kbd> 把选中的图标移到另一排，按 <kbd>⌘Z</kbd> 撤销。按 <kbd>⌘</kbd> + <kbd>回车</kbd> 应用修改。

## 常见问题

<details>
<summary><strong>更新后图标移不动了，怎么办？</strong></summary>

如果设置向导里出现 **Repair Access…**，点一下，确认修复后按 macOS 的提示重新授权。原有布局和还没应用的修改都会保留。[查看权限说明](docs/PERMISSIONS.md#after-replacing-a-local-build)

</details>

<details>
<summary><strong>可以不开「屏幕录制」吗？</strong></summary>

可以。只开「辅助功能」就能移动图标、打开菜单。在 macOS 15 和 26 上，开启「屏幕录制」可以看到图标的实时变化，比如网盘是否还在同步。macOS 27 的第二排显示 App 图标。图标预览和布局都留在本机。

[权限设置](docs/PERMISSIONS.md) · [隐私说明](PRIVACY.md)

</details>

<details>
<summary><strong>怎么把图标全部找回来？</strong></summary>

正常退出 OverflowBar 就能恢复图标，布局会保留。想把选择也清掉，打开布局编辑器，点右上角的 **…**，选 **Reset Icon Selection…**。如果 macOS 27 上的恢复过程被打断，重新打开 OverflowBar，或到「系统设置 → 菜单栏」里手动打开对应的开关。

[排查问题](docs/TROUBLESHOOTING.md) · [卸载](docs/INSTALLATION.md#uninstall)

</details>

<details>
<summary><strong>第二排里，哪些图标我点得最多？</strong></summary>

只要当年从第二排打开过一次图标，12 月 20 日到次年 1 月 31 日就能看到[年度回顾](docs/USAGE.md#year-in-review)。右键点 OverflowBar，选 **Year in Review…** 即可查看。数据只保存在你的 Mac 上，可以在设置里关闭按 App 统计的功能。

</details>

<details>
<summary><strong>图标被刘海挡住了怎么办？</strong></summary>

先[找回被挡住的图标](https://overflowbar.top/zh/guides/mac-menu-bar-overflow/)，再[把不常用的图标移到第二排](https://overflowbar.top/zh/guides/hide-menu-bar-icons-mac/)，给常用图标留出空间。用 macOS 27 的话，可以查看[哪些 App 有菜单栏开关](https://overflowbar.top/zh/guides/macos-27-menu-bar/)。

[对比几款菜单栏管理工具](https://overflowbar.top/zh/guides/mac-menu-bar-managers/)

</details>

## 参与项目

碰到某个图标点不开，可以[提个 issue](https://github.com/EvanProgramming/OverflowBar/issues/new/choose)，写清楚 App 名称、macOS 和 OverflowBar 的版本，以及你点了什么、实际发生了什么。截图记得遮住私人信息。请勿在公开的 issue 里披露安全漏洞。[安全政策](SECURITY.md)

[从源码构建](docs/DEVELOPMENT.md) · [实现原理](docs/ARCHITECTURE.md) · [参与开发](CONTRIBUTING.md)

---

OverflowBar 采用 [GPL-3.0](LICENSE) 协议。早期代码保留[原 MIT 声明](LICENSE-MIT-ORIGINAL)。菜单栏引擎用到了 [Ice](https://github.com/jordanbaird/Ice) 和 [Thaw](https://github.com/thaw-app/Thaw) 的代码，详见[第三方声明](THIRD_PARTY_NOTICES.md)。

<p align="center">
  <a href="https://overflowbar.top/zh/"><picture><img src="https://cdn.jsdelivr.net/gh/EvanProgramming/OverflowBar@a87c4b5c77cb602f9b2b61eab830ef9bf54b4c60/assets/overflowbar-icon.png" width="48" height="48" alt="OverflowBar 中文官网" /></picture></a><br />
  <strong>谢谢你给 OverflowBar 留了个位置。</strong><br />
  <a href="https://github.com/EvanProgramming/OverflowBar">在 GitHub 上点个 Star</a> · <a href="https://overflowbar.top/zh/">中文官网</a>
</p>
