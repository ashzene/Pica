# Pica 1.0 · Build 21 中点与终点

[下载 Mac 版](https://github.com/ashzene/Pica/releases/download/v1.0.0/Pica-1.0-Build-21.dmg) · [中文说明](../README.zh-Hans.md) · [项目分工](../AI-Usage.md) · [Build 20 记录](Verification.md)

Ashley 指出了「中点」和「终点」的同音误会。M 取自 midpoint，应该从一条线的正中间开始。Ashley 还提出保留原来的终点续画。Codex 为它选了 ⌘J，完成了[实现和测试](https://github.com/ashzene/Pica/commit/5f48740a3c18d5bdc4a6757d623562081b53247d)。

## 试同一条斜线

在练习图上画一条横跨 60 pt、纵跨 80 pt 的斜线 A。打开[小窗](Release/diagonal-finished-meter.png)，从两种起点各画一次。第二次操作前按 ⌘Z 撤销上一条线。

| 按键 | 新线的起点 | 练习结果 |
| --- | --- | --- |
| ⌘M | A 的正中间，距两端各 50 pt | [从中点向下量 110 pt](Release/midpoint-finished.png) |
| ⌘J | A 完成时的终点 | [从终点向下量 70 pt](Release/continue-diagonal.png) |

实时测量使用最近一条可见线。可以右键点旧线或数字选择中点、终点，固定的比较基准保持不变。静态画布使用选中的线，单按 M 也能从中点起笔。⇧⌘M 仍用于定格画面。Build 20 的 ⌘M 对应这里的 ⌘J。

## 发布前复查

- 放大静态画布时，按 ⌘M 或 ⌘J 会将视口外的起点移入视野。起点已经可见时，画布不动。小窗取消后会回到原来选定的端点。
- 已经起笔后，再次按快捷键或单按 M 会保留草稿。在小窗和展开画布中，两个菜单项会在起笔后禁用，取消后恢复。右键点旧线的数字会使用对应线段。
- 小窗切换到 CSS px、rem 或 pc 后，仍可点击中点和终点。网页缩放比例在单位菜单中。
- 原图端点为 (40, 80) 和 (93.25, 79.5) 时，旧版 ⌘M 取到第二个坐标。Build 21 在放大镜、预览和落笔后都使用中点 (66.625, 79.75)。
- 从右下往左上画线、鼠标停在别的基准线、正在等下一次点击、按键自动重复和右键选择旧线都已覆盖。原生 AppKit 窗口中按 ⌘M 和 ⌘J 均保留小窗。
- [中文](Release/diagonal-finished-meter.png)、[英文](Release/continue-meter-en.png)界面的两个按钮都经窗口内的点击事件验证。小窗仍为 376 × 209 pt。[深色预览](Release/continue-meter-dark.png)。
- 从工程包解压后，Debug 和 Release 各通过 281 项测试。另在测试 App 的前台窗口内发送按键，检查小窗和展开画布的起点、菜单和取消操作。没有更改系统录屏权限。
- Xcode 27.3 在 Apple 芯片 Mac 上构建了 arm64 和 x86_64 通用 App。两种架构均通过严格签名校验。安装包使用本地临时签名，未经 Apple 公证。未在 Intel Mac 或其他应用的实时桌面上重新测试。
- 核对了工程包中的 107 个文件。中文手册的 53 个本地链接和 13 种页面宽度均通过检查。
