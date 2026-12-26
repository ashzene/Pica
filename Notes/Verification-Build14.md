# Pica 1.0 · Build 14 验证记录

2026 年 12 月 26 日 · Apple 芯片 Mac · macOS 26.7.3 · Xcode 27.3（27C47）· Swift 6.4.4

[打开 Pica](../Deliverables/Build%2014/Pica.app) · [可编辑的两条斜线](../Deliverables/Pica-Diagonal-Study.picaset) · [中文手册](Pica-Guide.html) · [双语工程](../Deliverables/Build%2014/Pica-Local.zip) · [aSquare](asquare.md)

## 从起点到终点

用户反馈两次点击无法测量斜线，并要求保留自由拖动。复现时从起点向右 60 pt、向下 80 pt，旧版预览和落线都显示 80 pt。原因是第一下松开后，实时测量代码给终点强制附加了 Control。新版直接使用实际修饰键。小窗根据两端坐标显示[水平](../Deliverables/Build%2014/Checks/desktop-end.png)、[垂直](../Deliverables/Build%2014/Checks/vertical.png)或[斜线](../Deliverables/Build%2014/Checks/desktop-diagonal.png)。

- 用练习图窗口在 [A 处点两下，B 处拖动](../Deliverables/Build%2014/Checks/diagonal-pair.png)。两条线的横向跨度都是 120 px，纵向跨度为正负 160 px，斜长都是 200 px。2× 下为 100 pt，[两条线差 0 pt](../Deliverables/Build%2014/Checks/diagonal-pair-meter.png)。测量集重新解码后，A 仍是基准，两条线坐标不变。[展开查看](../Deliverables/Build%2014/Checks/diagonal-in-workspace.png)。
- 自动对齐开启时，两次点击的主方向需至少 4 pt，且不短于偏移的 4 倍。偏移上限取吸附距离与 6 pt 中的较小值。按住 ⌥ 暂停吸附和对齐，按住 Control 锁轴。拖动沿用原有容差。是否对齐在查找终点边缘之前确定。
- 在 Toss 230 四张现有样本上，正反两个方向各试 −4、0、+4 pt 偏移。初版沿用拖动的比例门槛，只有 62/96 次对上。调整点测后 96/96 次得到上下各 26 pt、左右各 20 pt。另测 16 个空隙及测量集读回。2× 使用仅包含测试窗口的屏幕流，1× 使用原图像素。没有改动 Toss。

## 验证范围

| 检查 | 结果 |
| --- | --- |
| 安装包与权限 | 本地交付版签名通过系统校验。确认旧签名不匹配，按用户许可只重置了 Pica 的录屏项目。重新打开后系统返回允许，测量层覆盖 1728 × 1117 pt，小窗含标题栏为 376 × 209 pt。 |
| 源码包 | 98 个文件与当前源文件逐一相同。解压后构建了 arm64 和 x86_64 的通用 Release 应用。运行测试的平台为 Apple 芯片。 |
| 自动测试 | Debug 和开启测试支持的优化版各通过 228 项。包括窗口内点击和拖动、单像素斜线、两角吸附、修改基准、⌘S、Esc、图库重开和保留校准。 |
| 角度扫描 | 每度一个方向，共 360 个方向，在 1×、2× 下分别点测和拖动，并对照按住 ⌥ 的结果。2,880 次预览和落线一致。平坦背景下按预期像素端点计算，最大长度偏差为 0 pt。真实画面中的边缘选择仍需要目视确认。 |
| 图库 | 在隔离目录里，用不同进程写入和读取 1920 × 1080、3456 × 2234、5120 × 2880 三组图，导出 PNG 与原标注图逐字节相同。 |
| 界面 | 英中 703 个应用条目和 3 个系统条目齐全，参数一致。辅助测试只使用本应用生成的窗口，展示全局快捷键时模拟已注册状态。没有保存用户桌面。 |
| 手册与历史 | WebKit 检查 320 至 1440 pt 的 13 种宽度。aSquare 扫描识别 14 个构建，本版六张预览可读。Build 13 和 14 在本机，Build 7 至 12 的历史预览需要连接原来的外接盘。 |

授权和窗口覆盖范围在这台 Mac 实际核对。交互检查通过测试窗口和合成鼠标事件完成，未用实体 1× 显示器或多显示器组合验证。

## 本地版本

分支 `build-13/diagonal-measurement` 从 `283b30a` 开始。构建节点 `2c62280`，工程包源码 `bc0416e63542209cc94e0fb8bdd5c1ff03f97508`。保留了 [Build 13](../Deliverables/Build%2013/Pica.app) 和[上版记录](Verification-Build13.md)。贡献与实现分工见 [AI 使用说明](../AI-Usage.md)。未发布。

| 文件 | SHA-256 |
| --- | --- |
| Pica.app/Contents/MacOS/Pica | `f06441ae8e33486178453dfb97fa97b532f63ef10b5c5eb1d2caf4caf321c4df` |
| Pica-Local.zip | `2fbd39b34ab41e28129d8946c1ad00dd8ebea56c63d93ce9ded029555a612fad` |
| Pica-Diagonal-Study.picaset | `d0e03d6e200b76932471fd1bc71f9c6df659cfe598e85c6ee97d31f41485765c` |
