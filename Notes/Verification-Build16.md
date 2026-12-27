# Pica 1.0 · Build 16 验证记录

2026 年 12 月 26 日 · Apple 芯片 Mac · macOS 26.7.3 · Xcode 27.3（27C47）· Swift 6.4.4

[打开 Pica](../Deliverables/Build%2016/Pica.app) · [可编辑的续画练习](../Deliverables/Pica-Continue-Study.picaset) · [本版描边](../Deliverables/Build%2016/Checks/outlines-on-dark.png) · [双语工程](../Deliverables/Build%2016/Pica-Local.zip) · [aSquare](asquare.md) · [Build 15 记录](Verification-Build15.md)

## 从终点接着量

量完 A，按 **⌘M**，再点一下新终点。下一段会从 A 结束的地方开始。想接更早的线，右键点它或它的数字，选「从终点续画」。右键或 Delete 取消刚取的起点，Esc 结束本组。正在操作其他 App 时，先按 ⌃⌥L 回到测量。

| 实际操作 | 结果 |
| --- | --- |
| [量好 A](../Deliverables/Build%2016/Checks/diagonal-finished-meter.png)，[按 ⌘M](../Deliverables/Build%2016/Checks/continue-anchored.png)，[点出 B](../Deliverables/Build%2016/Checks/continue-diagonal.png) | A 是 100 pt，B 是 70 pt。[B 相对 A 少 30 pt](../Deliverables/Build%2016/Checks/continue-delta.png)。有多条线时第二行留给差值，续画入口保留在「更多」里。 |
| 实时窗口的键盘和鼠标 | [AppKit 测试](../PicaTests/LiveStreamTests.swift)把按键发给实际的测量浮窗。⌘M 未最小化窗口，右键可以指定旧线。点击穿透、取消和 Esc 均验证。 |
| 在展开的画布上打开[练习文件](../Deliverables/Pica-Continue-Study.picaset) | 用独立测试进程在前台载入文件，画布获得焦点后发送 ⌘M。C 的起点为 B 的终点 (912, 480) px。点到 (812, 480) px 后，C 为 50 pt，相对 B 少 20 pt。撤销后 A 和 B 保持原样。窗口在后台时，按键由前台 App 接收。单按 M 仍从中点开始。 |
| 连续画 1,200 段 | 1×、2× 分别在描边开关两种状态下各续画 300 次，其中共 240 次先把终点移动 (+0.25, −0.5) px。轮换 pt、px、CSS px 和 0 至 6 位小数，固定 A 为基准并把指针指向 A。每条新线的起点均等于上一条的原始终点，最大接缝偏移 0 px。预览和落点一致，重新读入文件后各段坐标一致。 |

接缝偏移只比较存储的两个坐标。点中的边界是不是想量的那一条，仍要对照原始像素判断。每一段都在起点对应的画面上完成。滚动网页不会自动让旧线跟随内容，连续量同一张图时可先按 F 定格。

## 分清相近的颜色

**E** 切换辅助描边，也可用「更多」或「设置 → 测量」。靠近浅色细线时按住 **Z**，放大镜边框上的刻度会指向对应的像素行或列。放大图内部保留原始像素。选择「操作其他 App」时隐藏辅助描边，保留线段和数字。回到测量后按 Esc，线段和描边一起消失。

| 受控窗口示例 | 原图 | 显示轮廓 | 按住 Z | 保存的图 |
| --- | --- | --- | --- | --- |
| 浅色 | [关](../Deliverables/Build%2016/Checks/outlines-off-light.png) | [开](../Deliverables/Build%2016/Checks/outlines-on-light.png) | [放大](../Deliverables/Build%2016/Checks/outlines-loupe-light.png) | [只保留测量](../Deliverables/Build%2016/Checks/saved-light.png) |
| 深色 | [关](../Deliverables/Build%2016/Checks/outlines-off-dark.png) | [开](../Deliverables/Build%2016/Checks/outlines-on-dark.png) | [放大](../Deliverables/Build%2016/Checks/outlines-loupe-dark.png) | [只保留测量](../Deliverables/Build%2016/Checks/saved-dark.png) |

- 用两个独立进程分别摆放测试窗口和读取窗口几何信息。前面的浮窗遮挡、移动、收起三种状态，在这台 2× Mac 上检查了 30 个位置。露出的边框、被盖住的线、圆角和本进程的窗口全部符合预期。只在空白图上绘制轮廓，未读取桌面像素。
- [绘制和取样测试](../PicaTests/OutlineTests.swift)还覆盖了 1× 和 2×、深浅背景、屏幕交界处、相邻单像素细线、两道 1 pt 描边、柔和渐变和孤立杂点。定格菜单栏弹窗后，轮廓随定格图保留，恢复实时画面后清掉旧形状。
- 关闭和开启提示时，吸附点、原始颜色、长度和保存图一致。在两种外观下对同一构图逐字节比较标注 PNG，浅色各 58,223 字节，深色各 57,889 字节。图中窗口来自受控的 AppKit 示例。实时来源排除 Pica 自己的窗口。
- [本版工程](../Deliverables/Build%2016/Pica-Local.zip)中的 `WindowOutlines.swift` 依据系统提供的边框和前后顺序绘制。圆角按近似半径处理，透明留白、阴影和非矩形窗口可能会有偏差。本版的 `NearbyEdges.swift` 重点找连续的横竖细线。极短的笔画、斜边、纹理或完全同色的线可能没有提示。此时可按 E 看原图，按住 ⌥ 自己选点。
- 优化版受控测试中，192 × 192 px 局部样本含细线时，检测和绘制耗时中位数为 0.157 ms，95 分位为 0.175 ms。10、30、75 个模拟窗口的完整路径重建和绘制中位数分别为 2.156、3.433、7.755 ms。静止背景复用路径。这些数字只衡量绘制，不包含系统录屏和屏幕刷新。

## 回归检查与交付

- [Toss 230 测量集](../Deliverables/Toss%20230%20%E4%B8%AD%E6%96%87.picaset)的预期为上下各 26 pt、左右各 20 pt。深浅两种外观，2× 用受控窗口，1× 回放原图像素。两端互换并加入 −4、0、4 pt 的垂直方向偏移或水平方向偏移，96 次都量到预期距离。另有 16 次 G 空隙预览通过。这些数值只用于核对 Toss 样本。
- 1× 和 2×、两次点击和拖动、按住和松开 ⌥，各覆盖 360 个方向，共 2,880 次。均匀背景上，预览与确定后的两端坐标一致。按既定的对齐规则和像素坐标计算，最终长度与预期的最大差为 0 pt。6 份本地测量集共 45 条线均通过读写复核。图库使用 1920 × 1080、3456 × 2234、5120 × 2880 三种画面，分别在独立进程中写入和读取，导出 PNG 逐字节一致。
- 补拍示例时，屏幕捕捉服务曾在一次启动请求后断开，没有返回结果。现在从发出实时流启动请求起等待最多 5 秒，超时便撤下这次测量并提示重试。丢失回复、取消后迟到的成功回调、重复错误和正常捕捉共 5 项测试，修复后连续跑 4 轮通过。系统授权对话框仍由用户决定。
- 解压工程包后的 104 个文件与打包源逐一相同。重新构建的应用包含 arm64 和 x86_64，最低 macOS 15，通过本地代码签名校验。Apple 芯片上调试版和启用测试支持的优化版各通过 251 项，无失败。未在 Intel 机器上运行。中英文 719 个界面词条、3 个应用说明和 91 处格式参数均匹配。
- [中文手册](Pica-Guide.html)在 320 至 1440 pt 的 13 个宽度下分别核对了 195 组数值、导出与折叠内容。WebKit 实际读取本地 PNG 并切换三种描边视图，尺寸和位置保持一致。另用 375、912、1440 pt 三种宽度核对 2× 练习图的 52、53 和 40 px 间隙。
- aSquare 的扫描程序识别了 16 个本地构建和 Build 16 的 6 张预览。已核对[上版应用](../Deliverables/Build%2015/Pica.app)与[上版工程](../Deliverables/Build%2015/Pica-Local.zip)。Build 7 至 12 的历史预览仍在原外接盘。没有发布或提交给 Apple。

## 这台 Mac 的权限

打开交付版时，macOS 记录的旧签名与 Build 15 匹配，和新版不同。按已有授权，只重置了 Pica 的录屏许可一次，并重新打开 Build 16。当前尚未观察到系统返回允许。实际全桌面测量仍需本人确认。上述测试用本应用的窗口、离线图和匿名窗口几何信息完成。可从[小窗](../Deliverables/Build%2016/Checks/access.png)打开系统设置。列表中没有 Pica 时，可把[引导窗的图标](../Deliverables/Build%2016/Checks/access-guide.png)拖入列表。

## 文件校验

工程来自本地分支 `build-15/measurement-outlines` 的 `8ef1fa57227f12b971c746798de5049c91d9d14e`。再次打包的 ZIP 与交付件逐字节一致。

| 文件 | SHA-256 |
| --- | --- |
| Pica.app 内的可执行文件 | `4aebe72be00c2c05261b3401ebbe5f5f8e1cfd4b09c9829aebad089449c421a8` |
| Pica-Local.zip | `c64ef11f17afb81496388275390cd3e350a9ceb6e1ff231c476b7e6f324414ab` |
| Pica-Continue-Study.picaset | `565099fb4587e3218c93201b603eae6f5743d0a1da32fa397e03c0dda4d4af33` |
