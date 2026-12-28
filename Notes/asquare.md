# 在 aSquare 里查看和修改 Pica

这份说明供本机开发使用。GitHub 仓库不含 aSquare 或本地构建目录。安装包见 [GitHub Releases](https://github.com/ashzene/Pica/releases)。

打开 Mac 上的 aSquare，点左上方的 **Pica**，再选 **本地构建**。带「当前」标记的一行对应 [Pica.app](../Deliverables/Pica.app)。按 ⌘F 搜索，按 ⌘R 重新扫描。

## 先看效果

选 **Build 20**。在「小窗、深色、展开、测量、Toss、语言」之间切换。「测量」里能看到[指针附近的短蓝线和放大镜上的对应刻度](../Deliverables/Checks/outlines-loupe-dark.png)。单击预览能看原图。这里是构建时的测试截图。改完工程后在 Xcode 里按 ⌘R 查看运行效果。Build 13 到 19 的预览都在本机。查看 Build 7 到 12 的预览需要连接保存它们的外接盘。

- 点「打开 Build 20」。按 macOS 提示允许 Pica 录屏，小窗就会[放大鼠标下的画面](../Deliverables/Checks/desktop-ready.png)。本地签名更新后可能需要重新授权。在「已经允许了？」里点「在访达中显示此版本」可以确认正在运行的副本。原来的 [Build 19](../Deliverables/Build%2019/Pica.app) 和[工程包](../Deliverables/Build%2019/Pica-Local.zip)已经归档。
- 如录屏列表里找不到 Pica，点[打开系统设置](../Deliverables/Checks/access.png)，将[引导窗中的图标](../Deliverables/Checks/access-guide.png)拖到列表，再打开开关。若拖不进去，点图标在访达中定位，用「＋」添加。
- [点一次起点](../Deliverables/Checks/first.png)，向任意方向移动鼠标，看[斜线预览和长度](../Deliverables/Checks/desktop-diagonal.png)，再点终点确认。接近[水平](../Deliverables/Checks/desktop-end.png)或[垂直](../Deliverables/Checks/vertical.png)时会自动对齐。想保留小倾角就按住 ⌥。点错起点按 Delete 或右键取消。
- 量好 A 后，按 ⌘M，或点[读数下方的「从 A 的终点续画」](../Deliverables/Checks/diagonal-finished-meter.png)。再点一次确定 B 的终点。右键点旧线或读数，可以指定从哪一条线接着量。看[相接的两条线](../Deliverables/Checks/continue-diagonal.png)和[差值](../Deliverables/Checks/continue-delta.png)。
- 画一条斜线，直接看[与水平虚线的锐角](../Deliverables/Checks/slope-left.png)。要看[两条线的内角](../Deliverables/Checks/continue-pinned.png)，点一条线设为基准，再指向另一条线。两线[交叉](../Deliverables/Checks/angle-crossing.png)时显示较小的角。再点一次基准，恢复水平参照。
- 按 E 开关单线提示。指针靠近双描边时只标出最近的一条，按住 Z 可在放大镜上看到对应刻度。打开[中文手册的对照图](Pica-Guide.html#edges)切换内外边。退出或点「操作其他 App」时提示自动隐藏。
- 还没允许录屏也能试。用 ⌘O 打开[续画练习](../Deliverables/Pica-Continue-Study.picaset)，按 ⌘2 展开。在画布中点 B 线，按 ⌘M，移到左边再点一下就能画出 C。
- [打开两条斜线的测量集](../Deliverables/Pica-Diagonal-Study.picaset)，[A 是两次点击，B 是自由拖动](../Deliverables/Checks/diagonal-pair.png)。切到 px 观察 2× 图上的 200 px。
- 点两下或拖动直接加线。从已有的线上起笔时按 Shift。默认和上一条比，点线或数字换基准，再点一次取消。[查看三条线](../Deliverables/Checks/desktop-group.png)。
- 按 ⌥L（Option + L）或点「操作其他 App」进入[穿透状态](../Deliverables/Checks/through.png)。线留在屏幕原位，可以直接点下面的控件。再按一次或点「继续测量」回来。切到别的 App 时也会自动放行。在 Pica 内按 Esc 或点「清屏退出」清屏并停止预览。下一组从 A 开始。⌘2 展开回看，点左下角组名切换，⌘1 收回。
- 放大镜按钮或 ⌘+ 和 ⌘− 调倍率。按住 Z 在[指针旁临时放大](../Deliverables/Checks/pointer-drag.png)，松开复原。L 切换常驻，F 定格或恢复。方向键微调，Tab 换端点，⌘Z 撤销。按 ⌘, 打开设置，可选倍率、精度、置顶和「语言 / Language」。
- 想先练习，可以从「帮助」打开示例，或试着量出[三行练习图](Pica-Guide.html#target)里 1 px 的差别。按 ⌘O 打开[四条实测线](../Deliverables/Pica-Desktop-Study.picaset)，按 ⇧Z [放大所有线段](../Deliverables/Checks/desktop-review.png)，点 B 可以看到[多了半个点](../Deliverables/Checks/desktop-compare.png)。
- 点「操作其他 App」，打开顶部菜单，再把鼠标移回 Pica。看到[弹窗缩略图](../Deliverables/Checks/popup.png)后点「测量弹窗」。如果菜单收得快，先点「3 秒定格」再开菜单，或打开后按 ⌥F（Option + F）。也可以点小窗里的[「定格屏幕」](../Deliverables/Checks/ready.png)暂停当前画面，再点[「恢复实时」](../Deliverables/Checks/frozen.png)。
- 在测量或回看时按 ⌘S，把整屏和标线存到[本机图库](../Deliverables/Checks/gallery-2.png)。⌘3 打开图库，⌘C 复制，⇧⌘S 导出 PNG，默认目录为桌面。分享前先确认其他窗口的内容也能公开。
- 要保留可编辑文件，在测量或回看时按 ⇧⌘S，勾选图片和线段，保存为 `.picaset`。打开外部测量集时，⌘S 可以保存测量集。
- 想改中文，选「语言」再点「编辑翻译」。Xcode 打开后选择简体中文，搜索要改的词。保留原文中的 `%@` 和带数字的占位符，它们会在运行时显示实际的读数或名称。
- 想亲手量 Toss，选「Toss」再点「打开测量集」。Pica 会载入[这四张截图和 16 条线](../Deliverables/Toss%20230%20%E4%B8%AD%E6%96%87.picaset)。用 ⌘[ 和 ⌘] 换图，按 U 切换单位。样本预期上下各 26 pt、左右各 20 pt。想另存自己的改动时按 ⌘S。[原样本](../Deliverables/Toss%20230.picaset)仍保留英文线名。
- 想记下一个问题，点「写备注」。可以记下量了哪条边、实际读数和期望读数。备注按构建号存在本机的 aSquare 偏好设置中。它不会修改 Pica、工程包或测量集。

## 找到要改的部分

| 看哪张图 | 按钮 | 在当前工程打开 |
| --- | --- | --- |
| 小窗、深色 | 编辑小窗 | [Meter.swift](../Pica/Views/Meter.swift)，另见[实时读数](../Pica/Views/LiveReadout.swift) |
| 展开 | 编辑工作区 | [Workbench.swift](../Pica/Views/Workbench.swift) |
| 测量 | 编辑测量浮窗 | [ScreenRuler.swift](../Pica/Views/ScreenRuler.swift)，另见[点击和拖动](../Pica/Capture/LiveMeasurement.swift)、[细线检测](../Pica/Capture/NearbyEdges.swift)和[指针旁的放大镜](../Pica/Views/LivePointerLoupe.swift) |
| Toss | 编辑检查器 | [Inspector.swift](../Pica/Views/Inspector.swift) |
| 语言 | 编辑翻译 | [Localizable.xcstrings](../Pica/Localizable.xcstrings) |

授权界面的代码在[小窗](../Pica/Views/DesktopStandby.swift)、[拖动图标](../Pica/Views/ScreenAccessIcon.swift)和[系统设置旁的引导窗](../Pica/App/RecordingGuide.swift)中。

侧栏「在 Xcode 编辑」始终打开[工作工程](../Pica.xcodeproj)。第一次尝试 Swift 可以先做[单独副本里的小实验](Independent-Work.md)。选择「版本树」可用中文关键词或提交号查找改动。历史节点中的文件以只读临时副本打开。「工作树与操作记录」里的「当前文件」对应实际工作目录。

## 维护记录

1. aSquare 读取 `~/Documents/ChatGPT/pica/Deliverables/Pica.app`。旧版位于 `Build N/Pica.app`，首版位于 `Preview/Pica.app`。编号和版本来自 App 的 Info.plist。启动另一个版本前，先自行保存并退出正在用的 Pica。
2. [Builds.json](Builds.json) 中的 `versionCommit` 指引入该构建号的提交。它用于定位版本树节点。要核对完整复现信息，请看[验证记录](Verification.md)。其他节点的中文标题按完整 Git 提交号保存在 `~/Library/Application Support/asquare/PicaHistoryTitles.zh-Hans.json`，保留英文 Git 记录。
3. 新构建发布时，把上一版应用、Checks 和已有的复核包一起归档。新版本的截图放入当前 Checks，更新 Builds.json 中的对应条目。aSquare 不会替你重新编译或覆盖历史应用。
4. 「显示本地工程包」对应 [Build 20 双语工程](../Deliverables/Pica-Local.zip)。选择 Build 8 后，「显示英文复核包」对应[原来的英文版](../Deliverables/Build%208/Pica-SSC-Review.zip)。切换显示语言不会改变工程的内容。两份工程均没有提交给 Apple。
5. aSquare 的接入和检查由 Codex 完成。窗口截图、Toss 样本和 aSquare 数据在两份工程之外。
