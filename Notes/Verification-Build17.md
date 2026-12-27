# Pica 1.0 · Build 17 验证记录

2026 年 12 月 26 日 · Apple 芯片 Mac · macOS 26.7.3 · Xcode 27.3（27C47）· Swift 6.4.4

[打开 Pica](../Deliverables/Build%2017/Pica.app) · [浅色](../Deliverables/Build%2017/Checks/system-blue-light.png) · [深色](../Deliverables/Build%2017/Checks/system-blue-dark.png) · [原图](../Deliverables/Build%2017/Checks/outlines-off-dark.png) · [开启描边](../Deliverables/Build%2017/Checks/outlines-on-dark.png) · [放大镜](../Deliverables/Build%2017/Checks/outlines-loupe-dark.png) · [双语工程](../Deliverables/Build%2017/Pica-Local.zip) · [Build 16 验证记录](Verification-Build16.md)

## 哪一条是尺子

系统蓝沿窗口内侧画一条 1 pt 细线。遇到重叠的窗口，后窗只显示露出的边。真正的测量线保留深蓝色、白色衬边和端点刻度。移近两道很淡的边时，按住 Z 看[放大镜上的两种刻度](../Deliverables/Build%2017/Checks/outlines-loupe-dark.png)。按 E 可查看原图。按 ⌘M 从上一条线的终点[接着量](../Deliverables/Build%2017/Checks/continue-light.png)。

## 看得更清楚，读数会不会变

| 检查 | 结果 |
| --- | --- |
| 对照选定的蓝色预览 | 在 1×、2× 和浅色、深色下，分别渲染轮廓、测量线、近边提示与放大镜，共 16 张 PNG 与选定的样张逐字节相同。 |
| 复用同一个窗口轮廓 | 让同一个 AppKit 测量面板依次采用浅色、深色、两种增强对比度外观，再回到浅色。五次从本进程窗口取样，描边均与当时的系统蓝一致。2× 下正好占内侧两个像素。 |
| 遮挡和细线 | 在两个叠放的测试窗口上，将两种外观、四种测量状态与上版逐像素对照。8 张图的变化都在窗口边界内，后窗被盖住的直边没有蓝线。 |
| 显示、隐藏和结束 | 隐藏后同一位置的像素恢复到开启前的值。切换到点击穿透时原描边位置透明，返回测量时重新显示。触发取消后测量会话已结束，原描边位置透明。 |
| 续画和导出 | A 为 26 pt，B 为 47 pt，两段共用端点，相差 21 pt。两种外观下，开关辅助描边得到的 PNG 都逐字节相同，[浅色](../Deliverables/Build%2017/Checks/saved-light.png)和[深色](../Deliverables/Build%2017/Checks/saved-dark.png)的保存结果也与上版相同。 |
| Toss 230 间距样本 | 浅色、深色各跑 1× 和 2×，共 16 条线。上、下各 26 pt，左、右各 20 pt。四组各 24 个点测用例都通过。2× 使用本进程窗口，1× 使用原图。 |

本机这次取得的系统蓝是浅色 `#0088FF` 和深色 `#0091FF`，测量线是 `#0365E3`。代码每次绘制时向 macOS 取色。现场检查按相同坐标逐点比较背景，因为相邻的灰色像素可能相差一个色阶。退出会释放定格画面，测试检查测量层是否透明。

## 构建与交付

- 解压工程包后逐一核对 104 个文件。从该副本构建的应用包含 arm64 和 x86_64，最低 macOS 15，本机签名检查通过。Apple 芯片上的调试版和开启测试支持的优化版各通过 252 项测试。未在 Intel 设备上运行。
- 中英文 719 个界面词条、3 个应用说明和 91 处格式参数均匹配。图库在三种尺寸下完成跨进程写入和读取。6 份测量集中的 45 条线通过往返检查。
- 用 WebKit 在 13 种窗口宽度下检查离线指南，每个宽度跑 195 组组合。另取三个宽度复查练习图，各通过 90 项图像检查。
- [aSquare](asquare.md) 的扫描程序识别 17 个本地构建及 Build 17 的 6 张预览。已从原路径校验新版应用和工程包，保留 [Build 16 应用](../Deliverables/Build%2016/Pica.app)、[工程包](../Deliverables/Build%2016/Pica-Local.zip)与 99 张预览。复核时存放 Build 7 到 12 历史预览的外接盘未连接。没有发布或提交给 Apple。

## 整屏权限

交付版已打开。macOS 记录中的旧录屏许可与 Build 16 的签名匹配，与 Build 17 不符。按已有授权，仅重置了一次 Pica 的录屏许可并重开。记录时未观察到系统返回允许，完整桌面的交互仍待本人授权后验证。上述窗口测试只捕捉测试进程自己的窗口。可在[小窗](../Deliverables/Build%2017/Checks/access.png)点「打开系统设置…」，需要时把[引导窗里的图标](../Deliverables/Build%2017/Checks/access-guide.png)拖到录屏权限列表。

## 文件校验

交付工程来自本地分支 `build-16/system-blue-outlines` 的 `912bcfa1aef5ead0825571b0a4ba40cadc47c823`。从该版本再次打包，两份 ZIP 逐字节一致。

| 文件 | SHA-256 |
| --- | --- |
| Pica.app 内的可执行文件 | `3599fd8c167b074bedf0488ef3d7d93895d30f54476ade67a0c02ee3b6737c0c` |
| Pica-Local.zip | `1b4af6c118598328615710a6feb7d54ce65b3a4d5866dfef41ad79bc0339ca64` |
