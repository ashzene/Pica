# Pica 1.0 · Build 11 验证记录

2026 年 12 月 24 日，Apple 芯片 Mac，macOS 26.7.3，Xcode 27.3（27C47），Swift 6.4.4。产品需求和主要交互由使用者提出，Swift 实现、测试和记录由 Codex 完成。

**已在本机验证从另一个应用选择单个窗口、连续测量、保存和重新打开。** 归档时 Build 11 的整屏录制权限检查未通过。可以直接用系统的单窗选择器，或先做不需要权限的内置练习。

## 先试一条线

1. 打开 [Pica](../Deliverables/Build%2011/Pica.app)，或在 [aSquare](asquare.md) 的 Pica 本地构建中点「打开 Build 11」。点「实时测量」旁的小箭头，选「在示例图上试量」。
2. [A 已经画好](../Deliverables/Build%2011/Checks/study-start.png)。按住 Shift，从白色面板左边缘拖到下面分隔线的起点。松开鼠标，再松开 Shift。[B 比 A 多 0.5 pt](../Deliverables/Build%2011/Checks/study-end.png)。按 U 看原图，多 1 px。按 ← 归零，⌘Z 恢复。
3. 在自己的窗口上试时选「只量一个窗口…」。左键拖动留线，Shift 追加。默认跟上一条比。点任一线段或数字设为基准，再点一次取消。普通拖动开始新组，⌘Z 能找回上一组。
4. 按住 [Z 放大边缘](../Deliverables/Build%2011/Checks/pointer-drag.png)，L 保持显示。⌘+ 和 ⌘− 调倍率。T 挪开小窗。按住 G 看空隙，点一下保留。Tab 换端点，方向键微调。F 定格或恢复，**Esc 停止共享**。⌘2 展开复查，⌘1 回小窗。按 ⌘, 打开[设置](../Deliverables/Build%2011/Checks/settings.png)，可调倍率、精度、置顶和语言。

[中文手册和交互练习](Pica-Guide.html)还包含使用者提出这个问题的经过、设计记录和独立实践建议。

## 五条线的跨应用实测

从 aSquare 启动交付版。通过 macOS 选择器只共享另一个测试程序的窗口。窗口为 535 × 462 pt，实际图像为 1070 × 924 px。测试程序只绘制已知尺寸的图形、文字和窗口标题。下表按真实鼠标操作顺序记录。

| 线段 | 操作 | 原图 | 2× 下的读数 | 复核 |
| --- | --- | --- | --- | --- |
| A | 从空隙左边缘拖到右边缘 | 52 px | 26 pt | 图一，x 从 506 到 558 |
| B | 按 F 后让测试程序把空隙加宽 3 px，再按 Shift 拖动 | 53 px | 26.5 pt | 定格保留原图，比 A 多 0.5 pt |
| C | 再按 Shift 量第三行 | 40 px | 20 pt | 比 B 少 6.5 pt，点 A 后变为少 6 pt |
| D | 按 F 恢复，在 B 的位置再量 | 56 px | 28 pt | 图二，宽度确实增加了 3 px |
| E | 恢复原来的空隙，再量一次 | 53 px | 26.5 pt | 图三，与 B 等长 |

- 点击重叠线段旁的 B 标注，E 与 B 相差 0 pt。再点 B 恢复逐条比较。普通拖动增加 F 后按 ⌘Z，重新指向 C，仍能读到相对 B 的 −6.5 pt。
- G 在第二行测得 53 px。G 从窗口左边量到标题的 P 和行首的 A 分别是 67 和 69 px。独立扫描保存图的两处字边，结果相同。
- 按 Esc 后标注层消失，小窗回到原位，E 保留。⌘2 查看三张图、五条线。按 ⌘S 时只选中当前图和一条线，提示缺少基准 A。预览未勾选的图二后按 Esc，选择保持不变。点[刚量的组](../Deliverables/Build%2011/Checks/save-live-group.png)选中三张图和五条线。
- 两次独立操作都通过系统保存面板写出同一份 [Pica-Window-Study.picaset](../Deliverables/Pica-Window-Study.picaset)，逐字节相同。另用图片解码器逐行检查三张原图中五段空白及两侧深色矩形，十个端点均落在颜色变化处。重新打开时选中 E，基准为 A。关闭应用后再通过系统打开示例，也进入 Build 11。
- 将基准换成 B，D 依次显示 +1.5 pt、+3 px、+1.2 CSS px，E 都是 0。这里手动把[网页缩放设为 125%](../Deliverables/Build%2011/Checks/web-125.png)，用于演示单位换算。⌘Z 撤回缩放，⇧⌘Z 恢复。缩放没有移动任何端点。

## 读数的可信范围

| 检查 | 方法和结论 |
| --- | --- |
| 字边 | [字边检查程序](../Scripts/CheckTypeMargins.swift)加 `--extended`，用多种系统字重、字号和深浅背景在 1×、2× 图上运行 25,020 次。将 G 的读数与整张图逐行扫描得到的半对比度边界比较。24,927 次完全一致，93 次差 1 个原图像素。9 次初始位置在大号冒号的两点中间，附近没有笔画，移近后计入上述结果。在返回线段的中点重新测量，未发生跳动。 |
| 自动吸附 | [合成窗口](../Scripts/CheckWindowEdges.swift)在四种背景和多种缩放下通过 1,728 次拖动、576 次空隙和 48 次中点检查。从空白处接近目标时，41,472 次都命中预期跨度。指针越过目标 0.5、1、2 pt 时，各 10,368 次中有 9,072、8,352、6,480 次选到近边。想量字边时从空白处靠近，按 Z 看清笔画。按住 Option 可临时关闭吸附。 |
| 微调与显示 | 在设置里选 ¼ px 步长。D 右移一个步长后为 56.25 px，28.125 pt。只显示一位时为 ≈28.1 pt。切到英文再切回中文，恢复三位后为 28.125 pt，相对 B 多 1.625 pt。已把偏好恢复到测试前的值。小数位数与端点粒度不能增加原图细节。 |
| 放大镜 | 手动选 24×，按住 Z 为 48×，再放大到 64×。松开 Z 回到调整后的 32×，逐档回到 12×。B 始终为 33 px。常驻指针放大镜和小窗分别测试。 |
| 显示器 | 本机显示区域 1728 × 1117 pt。限制到测试进程自身的窗口取帧，得到 3456 × 2234 px，预设色块读到 `#FF0000`。另用[合成数据](../PicaTests/LiveTests.swift)测试 1× 和 2× 的独立换算、跨屏拖动取消和填充行。没有实体双屏、1× 显示器或 Intel Mac 实测。 |
| 网页 | [WebKit 实测](../Scripts/CheckWebUnits.swift)覆盖 75% 至 200%。在 2×、125% 下，声明 17 CSS px 的色块落在 43 个原图像素上，按可见边界换算为 17.2 CSS px。截图无法还原全部 CSS 声明。实际长度须先校准。 |
| Toss 230 | 取自 `737ee0807da563d54aa1be822980b0db8ab1a3e8` 的离屏渲染。检查 [374 个布局](Toss230/Layouts.csv)、5,434 个控件位置、[660 张弹窗](Toss230/Popovers.csv)和[8 张设置图](Toss230/Settings.csv)。在这些范围内没有发现尺寸异常。重新用 G 测量[四张中文样本](../Deliverables/Toss%20230%20%E4%B8%AD%E6%96%87.picaset)，上下各 26 pt、左右各 20 pt。2× 样本在自有窗口重新取帧，1× 样本按原图核对。交付版打开测量集，16 条线相对目标均为 0。未修改 Toss。 |

## 访问范围和保存

「只量一个窗口…」由 macOS 选择共享对象。整屏模式需要另行授权。这份本地应用使用临时签名，本机 Build 10 的授权未沿用到 Build 11。已在[原版 Build 10](../Deliverables/Build%2010/Pica.app)复测整屏读取。这个结果只适用于旧版。Build 11 使用系统单窗选择器做了上表的跨应用实测。

如果开关显示已开，点[已经允许了？](../Deliverables/Build%2011/Checks/access.png)，再点[在访达中显示此版本](../Deliverables/Build%2011/Checks/access-help.png)。实测访达选中的文件与从 aSquare 启动的应用一致。需要整屏时请自行在「系统设置 → 隐私与安全性 → 录屏与系统录音」确认，参见 [Apple 的说明](https://support.apple.com/zh-cn/guide/mac-help/mchld6aa7d23/mac)。本次未重置权限或代为确认。

指针经过不会创建测量图。完成线段后，整张窗口图或屏幕图保存在内存中。定格期间仍在共享，Esc 才结束。Pica 不录音。按 ⌘S 选图和线，点[眼睛预览](../Deliverables/Build%2011/Checks/save-preview.png)。**选中的图像会完整写入文件，取消一条线不会遮掉图里的内容。** 退出 Pica 后，下次普通启动显示练习，不会恢复个人截图。

## 工程和复现

- 本地分支 `build-10/quick-adjustments` 从 `4e66a40` 开始。[版本树](Builds.json)以 `92632a4` 标记 Build 11。交付应用由 [双语工程](../Deliverables/Build%2011/Pica-Local.zip)解压后构建，对应 `3eb15fb15ae6fbf95fb9756bfc38c95d5828551d`。ZIP 含 80 个文件，共 250,726 字节。用 `bash Scripts/package.sh` 可复现。
- 逐文件核对解压内容。用独立目录构建 Release，通过签名校验。最低 macOS 15，包含 arm64 和 x86_64。解压工程的 Debug 测试与开启优化的本地测试均在 arm64 上通过 168 项，无跳过。测试应用与交付应用使用不同的标识符。
- 原生窗口检查覆盖 45 个实时与保存状态、69 个图片与编辑状态、3 个密集标注状态，并分别核对中英文权限页。留存 [92 个预览](../Deliverables/Build%2011/Checks)。两种语言各 627 条界面和 3 条系统资源，编译后的键与占位符一致。中文手册用 WebKit 在 13 个宽度下各测 195 组组合。
- 固定帧下连续 180 次预览、2,250 次拖动更新、50 条记录共用一张 30,882,816 字节图像。3、12、50 条线时，背景与标注离屏绘制中位耗时分别约 1.05、1.88、6.01 ms，开启指针放大镜时约 1.99、2.79、6.78 ms。该计时只涵盖绘制，不代表从鼠标输入到实际显示的总延迟。
- [Build 10 记录](Verification-Build10.md)和 [Build 8 英文复核包](../Deliverables/Build%208/Pica-SSC-Review.zip)已保留。当前双语工程用于本机试用。没有推送、合并或向 Apple 提交。请查看 [AI 分工记录](../AI-Usage.md)、[个人实践建议](Independent-Work.md)和 [Apple 2027 条款](https://developer.apple.com/swift-student-challenge/policy/)。

| 文件 | SHA-256 |
| --- | --- |
| Pica.app/Contents/MacOS/Pica | `ac01e207837e496e2bc24deefc5022de6dd7605f986ba513fa40f0d2d4344fa7` |
| Pica-Local.zip | `65ae7cbb592d671a235f1865083de215618b4efe497579d886ee5bbe1ed130f1` |
| Pica-Window-Study.picaset | `ecc6677f6ee9167ad197ca3c7856690976420250b4cfb1061da0f16e7bf748c2` |
| Pica-SSC-Review.zip | `442244b6c9a8b169be7bc948004ff7475a3870d0f2d8339eeb03feff6d59fa3a` |
