# 在 aSquare 里查看和修改 Pica

打开 Mac 上的 [aSquare](file:///Users/ann/Desktop/2opt/Toss%20版本管理器/asquare.app)，点左上方的 **Pica**，再选 **本地构建**。带「当前」标记的一行对应 [Pica.app](../Deliverables/Pica.app)。按 ⌘F 搜索，按 ⌘R 重新扫描。

## 先看效果

选 **Build 10**。在「小窗、深色、展开、测量、Toss、语言」之间切换，单击截图看原图。截图记录打包时的样子。改完工程后，在 Xcode 里按 ⌘R 查看运行效果。

- 点「打开 Build 10」，再点「实时测量」。左键拖动后松手留一条线，按住 Shift 再拖添加多条。点线或数字标注就能把它设为基准，再点一次恢复和上一条比。按 Esc 停止预览，⌘2 展开比较，⌘1 收回。
- 小窗左下角有放大和缩小按钮。按住 Z 临时放大，松开复原。按 ⌘, 打开设置，可选放大镜倍率和小窗置顶，在「语言 / Language」里选「简体中文」「English」或「跟随系统」。
- 其他 App 的实时画面需要你在 macOS 中授权。也可以用[三行练习图](Pica-Guide.html#target)试着量出 1 px 的差别。[查看一组线](../Deliverables/Checks/group3.png)或[检查放大镜](../Deliverables/Checks/live-z.png)。
- 想改中文，选「语言」再点「编辑翻译」。Xcode 打开后选择简体中文，搜索要改的词。保留原文中的 `%@` 和带数字的占位符，它们会在运行时显示实际的读数或名称。
- 想亲手量 Toss，选「Toss」再点「打开测量集」。Pica 会载入[这四张截图和 16 条线](../Deliverables/Toss%20230%20%E4%B8%AD%E6%96%87.picaset)。用 ⌘[ 和 ⌘] 换图，按 U 切换单位。样本预期上下各 26 pt、左右各 20 pt。想另存自己的改动时按 ⌘S。[原样本](../Deliverables/Toss%20230.picaset)仍保留英文线名。
- 想记下一个问题，点「写备注」。可以记下量了哪条边、实际读数和期望读数。备注按构建号存在本机的 aSquare 偏好设置中。它不会修改 Pica、工程包或测量集。

## 找到要改的部分

| 看哪张图 | 按钮 | 在当前工程打开 |
| --- | --- | --- |
| 小窗、深色 | 编辑小窗 | [Meter.swift](../Pica/Views/Meter.swift)，另见[实时读数](../Pica/Views/LiveReadout.swift) |
| 展开 | 编辑工作区 | [Workbench.swift](../Pica/Views/Workbench.swift) |
| 测量 | 编辑测量浮窗 | [ScreenRuler.swift](../Pica/Views/ScreenRuler.swift)，另见[点击和拖动](../Pica/Capture/LiveMeasurement.swift) |
| Toss | 编辑检查器 | [Inspector.swift](../Pica/Views/Inspector.swift) |
| 语言 | 编辑翻译 | [Localizable.xcstrings](../Pica/Localizable.xcstrings) |

侧栏「在 Xcode 编辑」始终打开[工作工程](../Pica.xcodeproj)。第一次尝试 Swift 可以先做[单独副本里的小实验](Independent-Work.md)。选择「版本树」可用中文关键词或提交号查找改动。历史节点中的文件以只读临时副本打开。「工作树与操作记录」里的「当前文件」对应实际工作目录。

## 维护记录

1. aSquare 读取 `~/Documents/ChatGPT/pica/Deliverables/Pica.app`。旧版位于 `Build N/Pica.app`，首版位于 `Preview/Pica.app`。编号和版本来自 App 的 Info.plist。启动另一个版本前，先自行保存并退出正在用的 Pica。
2. [Builds.json](Builds.json) 中的 `versionCommit` 指引入该构建号的提交。它用于定位版本树节点。要核对完整复现信息，请看[验证记录](Verification.md)。其他节点的中文标题按完整 Git 提交号保存在 `~/Library/Application Support/asquare/PicaHistoryTitles.zh-Hans.json`，保留英文 Git 记录。
3. 新构建发布时，把上一版应用、Checks 和已有的复核包一起归档。新版本的截图放入当前 Checks，更新 Builds.json 中的对应条目。aSquare 不会替你重新编译或覆盖历史应用。
4. 「显示本地工程包」对应 [Build 10 双语工程](../Deliverables/Pica-Local.zip)。选择 Build 8 后，「显示英文复核包」对应[原来的英文版](../Deliverables/Build%208/Pica-SSC-Review.zip)。切换显示语言不会改变工程的内容。两份工程均没有提交给 Apple。
5. aSquare 的接入和检查由 Codex 完成。窗口截图、Toss 样本和 aSquare 数据在两份工程之外。
