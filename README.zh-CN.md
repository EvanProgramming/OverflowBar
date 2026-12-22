# OverflowBar，给 Mac 的菜单栏加一排

[English](README.md) · [中文官网](https://overflowbar.top/zh/) · [下载 Mac 版](https://github.com/EvanProgramming/OverflowBar/releases/latest)

网盘得一直开着同步文件，但一天能点几次网盘图标？

用 OverflowBar 把它放到第二排就行。平时菜单栏里只留常用的几个图标，想暂停同步的时候，展开第二排，点网盘图标，弹出来的还是网盘自己的菜单。

<p align="center">
  <img src="docs/assets/second-row-redesign.png" width="440" alt="展开的第二排，右侧是可选的布局和设置按钮" />
</p>

免费开源，支持 macOS 15、26 和 27。要是帮你的菜单栏腾出了点地方，欢迎点一下右上角的 **Star**。

## 怎么用

1. [下载 DMG](https://github.com/EvanProgramming/OverflowBar/releases/latest)，把 OverflowBar 拖进「应用程序」，从那里打开。
2. 第一次打开可以先点一下示例菜单栏，试试第二排。点 **Accessibility** 旁边的 **Enable…**，按提示开启「辅助功能」，然后点 **Continue**。
3. 在 **Menu Bar Layout** 里，把不常用的图标拖到 **Second Row**，或直接勾选右边的方框。点 **Apply** 才会生效。

![布局编辑器里，邮件留在菜单栏，快捷指令和音乐放在第二排](docs/assets/layout-preview.png)

比如上图，邮件还在上面，快捷指令和音乐放在下面。点菜单栏里的 OverflowBar 图标就能展开第二排。要改回来，右键点 OverflowBar，选 **Edit Layout…**，取消勾选再点 **Apply**。

展开后也能用键盘。按 **←** 或 **→** 选图标，按 **回车** 打开，**Shift + 回车** 相当于右键，**Esc** 收起。

## 安装和权限

- Apple 芯片和 Intel Mac 用同一个安装包。Intel Mac 和 macOS 15 尚未完成真机验证。
- 社区版采用临时签名（ad hoc），没有经过 Apple 公证。如果 macOS 拦住了下载的应用，请先确认来源，再查看 [Apple 的说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。
- **辅助功能**用来移动图标、打开原来的菜单。**屏幕录制**是可选的。在 macOS 15 和 26 上，开了才能看到部分图标的实时状态，比如网盘是否还在同步。图标预览和布局都留在本机。[隐私说明](PRIVACY.md)
- macOS 15 和 26 可以按图标选。macOS 27 用系统的菜单栏开关，同一个 App 的几个图标需要一起移，第二排显示 App 图标。系统没有提供开关的项目不能隐藏。自动调整开关后，OverflowBar 会关闭「系统设置」窗口，包括原本就开着的窗口。[macOS 27 使用说明](RELEASE_NOTES_MACOS27.md)

<details>
<summary>用 Homebrew 安装</summary>

```sh
brew tap EvanProgramming/overflowbar https://github.com/EvanProgramming/OverflowBar.git
brew install --cask EvanProgramming/overflowbar/overflowbar
```

[更新和卸载](docs/HOMEBREW.md)
</details>

## 图标找不到了？

先正常退出 OverflowBar，原来的图标会恢复。想把选择也清掉，打开布局编辑器，点右上角的 **…**，选 **Reset Icon Selection…**。如果 macOS 27 上的恢复过程被打断，可以重新打开 OverflowBar，或到「系统设置 → 菜单栏」里手动打开对应的开关。

碰到某个图标点不开，可以[提个 issue](https://github.com/EvanProgramming/OverflowBar/issues/new/choose)，写清楚 App 名称、macOS 和 OverflowBar 的版本，以及你点了什么、实际发生了什么。截图记得遮住私人信息。

[从源码构建](docs/DEVELOPMENT.md) · [实现原理](docs/ARCHITECTURE.md) · [参与开发](CONTRIBUTING.md)

OverflowBar 采用 [GPL-3.0](LICENSE) 协议。早期代码保留[原 MIT 声明](LICENSE-MIT-ORIGINAL)。菜单栏引擎用到了 [Ice](https://github.com/jordanbaird/Ice) 和 [Thaw](https://github.com/thaw-app/Thaw) 的代码，详见[第三方声明](THIRD_PARTY_NOTICES.md)。
