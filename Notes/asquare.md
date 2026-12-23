# 在 aSquare 里查看和修改 Pica

打开 Mac 上的 [aSquare](file:///Users/ann/Desktop/2opt/Toss%20版本管理器/asquare.app)，点左上方的 **Pica**，再选 **本地构建**。带「当前」标记的一行对应 [Pica.app](../Deliverables/Pica.app)。按 ⌘F 搜索，按 ⌘R 重新扫描。

## 先看效果

选 **Build 8**。切换「小窗、深色、展开、测量、Toss」可以对照同一版的五张窗口截图。单击截图能查看原图。截图记录打包时的样子，刚改完的代码要在 Xcode 里按 ⌘R 运行才能看效果。

- 想试手感，点「打开 Build 8」。小窗按 ⌘2 展开，按 ⌘1 收回。
- 想亲手量 Toss，选「Toss」再点「打开测量集」。Pica 会载入[这四张截图和 16 条线](../Deliverables/Toss%20230.picaset)。用 ⌘[ 和 ⌘] 换图，按 U 切换单位。样本预期上下各 26 pt、左右各 20 pt。想另存自己的改动时按 ⌘S。
- 想记下一个问题，点「写备注」。可以记下量了哪条边、实际读数和期望读数。备注按构建号存在本机的 aSquare 偏好设置中。它不会修改 Pica、工程包或测量集。

## 找到要改的部分

| 看哪张图 | 按钮 | 在当前工程打开 |
| --- | --- | --- |
| 小窗、深色 | 编辑小窗 | [Meter.swift](../Pica/Views/Meter.swift) |
| 展开 | 编辑工作区 | [Workbench.swift](../Pica/Views/Workbench.swift) |
| 测量 | 编辑测量浮窗 | [ScreenRuler.swift](../Pica/Views/ScreenRuler.swift) |
| Toss | 编辑检查器 | [Inspector.swift](../Pica/Views/Inspector.swift) |

侧栏「在 Xcode 编辑」始终打开[工作工程](../Pica.xcodeproj)。第一次尝试 Swift 可以先做[单独副本里的小实验](Independent-Work.md)。选择「版本树」可用中文关键词或提交号查找改动。历史节点中的文件以只读临时副本打开。「工作树与操作记录」里的「当前文件」对应实际工作目录。

## 维护记录

1. aSquare 读取 `~/Documents/ChatGPT/pica/Deliverables/Pica.app`。旧版位于 `Build N/Pica.app`，首版位于 `Preview/Pica.app`。编号和版本来自 App 的 Info.plist。启动另一个版本前，先自行保存并退出正在用的 Pica。
2. [Builds.json](Builds.json) 中的 `versionCommit` 指引入该构建号的提交。它用于定位版本树节点。要核对完整复现信息，请看[验证记录](Verification.md)。其他节点的中文标题按完整 Git 提交号保存在 `~/Library/Application Support/asquare/PicaHistoryTitles.zh-Hans.json`，保留英文 Git 记录。
3. 新构建发布时，把上一版应用、Checks 和已有的复核包一起归档。新版本的截图放入当前 Checks，更新 Builds.json 中的对应条目。aSquare 不会替你重新编译或覆盖历史应用。
4. aSquare 的接入和检查由 Codex 完成。中文说明、窗口截图、Toss 样本和 aSquare 数据都在英文复核包之外。
