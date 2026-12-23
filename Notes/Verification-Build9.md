# Pica 1.0 · Build 9 双语版验证记录

2026 年 12 月 23 日。Codex 在 Apple 芯片 Mac 上使用 macOS 26.7.3、Xcode 27.3（27C47）和 Swift 6.4.4 完成以下检查。用户提出语言切换并指定从 Build 8 开分支。实现、翻译和验证由 Codex 完成，详见 [AI 使用记录](../AI-Usage.md)。

## 在 Mac 上切换

1. 打开 [Pica](../Deliverables/Build%209/Pica.app)。按 ⌘, 打开[设置](../Deliverables/Build%209/Checks/settings.png)，第一项「语言 / Language」可选「跟随系统」「简体中文」和「English」。也可以点小窗相机旁的箭头，或从 Pica 菜单切换。这个入口始终保留两种文字。
2. 点「比较缩进」，查看[中文小窗](../Deliverables/Build%209/Checks/pair.png)。B 长 16.5 pt，即 33 px，比 A 多 0.5 pt。切换[英文](../Deliverables/Build%209/Checks/pair-en.png)，再切回[中文](../Deliverables/Build%209/Checks/pair-zh.png)，核对选中项、终点和差值。按 ⌘2 [展开比较](../Deliverables/Build%209/Checks/expanded.png)，按 ⌘1 回小窗。
3. 用 ⌘O 打开 [Toss 230 中文测量集](../Deliverables/Toss%20230%20%E4%B8%AD%E6%96%87.picaset)。[四张原图上的 16 条线](../Deliverables/Build%209/Checks/toss2x.png)都可编辑。上、下边距各 26 pt，左、右边距各 20 pt。按 ⌘S 时自行勾选要存的图和线段。

首次运行默认跟随系统。按首选语言顺序识别中文、粤语和英语，前两者显示简体中文。都不匹配时使用英语。可随时手动选择。macOS 提供的菜单栏标准标题、系统文件对话框和权限提示沿用系统语言。用户的文件名、手写的线段名、原图像素及 CSV 表头不会跟着翻译。

## 实测与边界

| 检查 | 结果 |
| --- | --- |
| 真实窗口 | 在 aSquare 从「打开 Build 9」进入中文小窗，核对设置、菜单和两条练习线。卸载临时构建盘后再次启动最终版。切到英文并重新启动，界面保留英文。从相机菜单恢复跟随系统后即时显示中文。 |
| 坐标 | 小窗放大后，移到读数区的指针曾会命中不可见的原图像素。新增测试在修复前复现了错误的 (395, 477)。修复后离开放大区恢复所选端点。交付版中英文均实测 B 终点为 (329, 480)，差值均为 +0.5 pt。拖动 1 px 及撤销另有测试。 |
| 语言与状态 | 编译后的两种语言各有 512 条界面文案和 3 条系统资源。比较所有键和格式参数，并验证系统语言回退、单独记住偏好、练习图重绘、用户自定名称、比较基准、草稿、撤销和原始表格值。[语言测试](../PicaTests/LanguageTests.swift) |
| 画面与精度 | 用测试进程自己的窗口捕捉 69 个状态，包含 51 个主窗口、11 个浮动窗口和 7 个设置及编辑面板。小窗 452 × 240 pt，放大区 166 × 132 pt。覆盖[深色](../Deliverables/Build%209/Checks/pair-dark.png)、[浮动放大镜](../Deliverables/Build%209/Checks/floating-live.png)、[端点](../Deliverables/Build%209/Checks/endpoints.png)、[图像比例](../Deliverables/Build%209/Checks/calibration.png)和[精度为零时的非零差值](../Deliverables/Build%209/Checks/fractional.png)。截图中非活动窗口的标题栏和部分控件会变灰。 |
| 文件来回读取 | 原样本与中文副本逐字段核对，只有图名和线名不同。Build 9 读取旧文件，重新定位 16 条边距，加入一条偏差为 0.125 pt 的测试线并另存。用原版 Build 8 的源码解码复核，16 条边距和新偏差均保留。交付样本没有这条测试线。早期文件没有自动名称标记，旧名称按原文显示。 |
| 窗口捕捉 | ScreenCaptureKit 在测试进程自己的 2× 窗口上得到 440 × 240 px。端点 (40, 60) 到 (146, 60) 为 106 px，即 53 pt。未读取其他应用的屏幕内容。 |
| 手册与版本库 | [中文手册](Pica-Guide.html)用 WebKit 在 13 个窗口宽度各检查 195 种设置组合和导出。aSquare 识别 9 个构建，Build 9 的 6 种预览各有对应的工程文件。[查看和改动翻译](asquare.md) |

此次未在 Intel、macOS 15 或两块不同倍率的实体屏幕上实测，未做完整 VoiceOver 流程。Toss 230 的完整尺寸审计及此前的限制分别保留在[早期记录](Verification-Build7.md)和[小窗记录](Verification-Build8.md)。这次复核了四张已保存的样本。

## 包与版本

本地分支为 `build-8/language`，从 `3ecdc0e` 建立，与 Build 8 的应用源码一致。`77cbabd` 引入构建号 9，`d2eca01c8b271bfed24179bf85f9001a9bf563b1` 包含指针移出放大区的修复，是最终打包提交。未合并或推送。

- [双语工程](../Deliverables/Build%209/Pica-Local.zip)含 60 个文件，172,573 字节。运行 `bash Scripts/package.sh` 可重建。解压后逐项比对源文件，使用独立构建目录生成 arm64 和 x86_64 通用 Release，验证本地 ad hoc 签名、强化运行时、应用沙盒及用户选择文件读写权限。最低系统版本 15.0，未经公证。
- 解压版 Debug 及启用测试支持的 arm64 优化版分别运行 106 项 XCTest，均为零失败、零跳过。优化测试宿主单独关闭强化运行时。交付应用保留强化运行时。
- [英文复核包](../Deliverables/Build%208/Pica-SSC-Review.zip)通过 `bash Scripts/package.sh --english-review` 从原始提交 `98d6a490e3f67d9c3daacada4f7827ba7cd45505` 重建，与保留的原包逐字节一致。原版不包含 Build 9 的语言功能和指针修复。

| 文件 | SHA-256 |
| --- | --- |
| Pica-Local.zip | `da9bc60e40813d6ecc854a892612c13a7593bba4cc94fa0d6da47df8958572c0` |
| Pica.app/Contents/MacOS/Pica | `7d28c5387b96c6f304814678a02834903c7243d34dcca971d41dbcdf857299a1` |
| Toss 230 中文.picaset | `b36a43b9c3104ec764da2558f6d74697300640c47d9237f19b4076947ff43a35` |
| Build 8/Pica-SSC-Review.zip | `442244b6c9a8b169be7bc948004ff7475a3870d0f2d8339eeb03feff6d59fa3a` |

[Apple 2027 年条款](https://developer.apple.com/swift-student-challenge/policy/)要求内容使用英文，完整披露 AI 使用，证明个人实质贡献及技术理解。切换成英文会保留双语工程中的中文资源。当前实现与测试由 Codex 编写，直接参赛有较高资格风险。没有向 Apple 提交任何版本。[个人实验指引](Independent-Work.md)
