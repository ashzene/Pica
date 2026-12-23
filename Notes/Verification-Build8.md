# Pica 1.0 · Build 8 验证记录

2026 年 12 月 23 日，macOS 26.7.3，Apple 芯片，Xcode 27.3（27C47），Swift 6.4.4。以下工作由 Codex 执行。学生提出小窗和展开的使用方式。详细分工见 [AI 使用记录](../AI-Usage.md)。

## 先试一分钟

1. 打开 [Pica.app](../Deliverables/Build%208/Pica.app)。本机首次打开的[小窗](../Deliverables/Build%208/Checks/meter.png)含系统标题栏，宽 452 pt、高 240 pt。左边是可拖动的像素区，右边是 A 的长度。小窗默认置顶，关掉 View 菜单里的 Keep Meter on Top 即可取消。
2. 点 **Compare Insets**。在 [B 的读数](../Deliverables/Build%208/Checks/pair.png)里，下面那条分隔线比上面多缩进 0.5 pt。按 U，差值变成 [1 px](../Deliverables/Build%208/Checks/meter-pixel.png)。两条线从 x = 296 开始，分别结束于 x = 328 和 329。图为 2×，相差 1 ÷ 2 = 0.5 pt。
3. 点 **Expand** 或按 ⌘2，查看[两条线和各自的位置](../Deliverables/Build%208/Checks/expanded.png)。点图钉把 B 变成共同基准，试着切换选中的线。点 **Meter** 或按 ⌘1 回到小窗。两种视图分别保留窗口位置和缩放，共用选中项、基准和撤销记录。
4. 想核对自己做的应用，用 ⌘O 打开 [Toss 230 样本](../Deliverables/Toss%20230.picaset)。四张图共 16 条线，上下目标为 26 pt，左右目标为 20 pt。选中 A 可对照[展开的原图](../Deliverables/Build%208/Checks/toss2x.png)和[小窗读数](../Deliverables/Build%208/Checks/toss-meter.png)。这些目标只在样本中使用。交付的英文工程里没有 Toss 截图。

## 读数和操作

| 验证项 | 结果及证据 |
| --- | --- |
| 可选精度 | [模拟把 P 缩短 ¼ px](../Deliverables/Build%208/Checks/fractional.png)时，实长 19.75 pt。精度为零位时，O 显示 20，P 显示 ≈20。P 与目标的差值仍是 −0.25 pt。这个偏差由测试故意加入，交付的 Toss 样本未改动。 |
| 跨图比较 | A 的倍率待核实，B 为已核实的 2× 图。B 的 13 px 显示为 6.5 pt，和 A 的差值显示为 ≈ −25.5 pt。[比较列表](../Deliverables/Build%208/Checks/verify-reference.png)、[小窗](../Deliverables/Build%208/Checks/verify-meter.png)及[全屏浮窗](../Deliverables/Build%208/Checks/verify-floating.png)的标记一致。 |
| 放大和拖动 | 小窗左侧支持适合窗口及 2、4、6、8、12、20、32×。用 1× 和 2× 背板倍率进行坐标往返测试。4× 表示原图 1 px 沿单轴占 4 个背板像素。测试向 AppKit 画布发送鼠标事件，将端点移 1 px，松手前仅更新预览，松手后可撤销到原始坐标。 |
| 截屏 | [浮动像素格](../Deliverables/Build%208/Checks/floating-live.png)随指针更新。截屏只定格一个画面。ScreenCaptureKit 实测同一测试进程创建的 2× 窗口为 440 × 240 px，(40, 60) 到 (146, 60) 相距 106 px，即 53 pt。未更改屏幕权限。 |
| 保存 | ⌘S 由用户选图和线。每张入选图片保存完整画面。重开文件、取消、排除基准、退出保护和还原坐标均有自动测试。切换小窗和展开不会写入测量集。 |

独立的窗口检查共捕捉 45 个主窗口状态和 11 个浮动状态，包括浅色、深色、提高对比度、窄窗口、长名称、六位小数、关闭置顶和跨图标注。所选行在可见的列表里均能找到。518 pt 窄窗用例主动隐藏了检查器。截图来自测试进程自己的窗口，非活动窗口的标题栏及部分控件会变灰。界面复核提出的两项读数问题均经重新截取窗口核验，结论为 `ship`，限于这两项修复。

点击相机后，Pica 处理用户选择的静止画面。没有在第三方窗口、两块不同倍率的实体显示器、Intel Mac 或 macOS 15 上实测。未完成 VoiceOver 全流程检查。小数位数、画面倍率和截图本身的分辨率分别影响显示、取点与能观察到的细节。请用 ⌘I 核实导入图的点倍率，网页和实际尺寸需按来源校准。

## 构建与复现

- [英文复核包](../Deliverables/Build%208/Pica-SSC-Review.zip)来自 Git 提交 `98d6a490e3f67d9c3daacada4f7827ba7cd45505`。共 56 个文件，147,286 字节。已重新解压、逐个比对、校验工程和资源，再用新构建目录生成通用 Release。内含以英文撰写的说明、AI 使用披露、Xcode 工程、图标和测试。打包用 [package.sh](../Scripts/package.sh)。
- 解压副本在默认 Debug 下通过 96 项 XCTest，零失败、零跳过。另一次优化后的 arm64 Release 测试运行通过同样的 96 项。后者在独立测试宿主上启用了测试支持和基础测试权限，并仅为这个宿主关闭强化运行时。在 [Pica.xcodeproj](../Pica.xcodeproj) 中选择 Pica 和 My Mac，按 ⌘U 可重跑默认测试。[13 项新增测试](../PicaTests/MeterTests.swift)覆盖小窗和精度。
- 交付的 App 为 arm64 和 x86_64 通用程序，最低系统版本 15.0。已核验本地 ad hoc 签名、强化运行时、应用沙盒及用户选择文件读写权限。未经公证。卸载外接盘临时构建映像后，通过 NSWorkspace 后台启动这份应用，核实路径、版本、进程完成启动及正常退出。未操作用户已有窗口。
- [中文手册](Pica-Guide.html)使用离屏 WebKit 在 13 个宽度下各检查 195 种设置组合和记录导出，未报错。静态检查提示练习图容器没有内边距，该容器只用于满幅 SVG 插图，未改动其布局。
- [上一版记录](Verification-Build7.md)保留 Toss 230 详细尺寸、设置窗口的高度风险、吸附边界、网页比例和上一版性能数据。那一轮的离屏审计未在本次界面更新中全部重跑。此次重新打开并核对了同一份 Toss 样本。

| 文件 | SHA-256 |
| --- | --- |
| Pica-SSC-Review.zip | `442244b6c9a8b169be7bc948004ff7475a3870d0f2d8339eeb03feff6d59fa3a` |
| Pica.app/Contents/MacOS/Pica | `cb73b3785308906854ac0bec7893385d8c9561b9b6b1a9b30e69d4350b11ae22` |
| Toss 230.picaset | `d614b198b60c296647c260efa240201a42257becc678edff24de41fb3c1dee35` |

工程没有提交给 Apple。依照 [Swift Student Challenge 2027 条款](https://developer.apple.com/swift-student-challenge/policy/)，学生须能说明个人实质贡献和技术理解，完整披露 AI 的使用，并自己撰写要求的回答。当前 Swift 实现和测试由 Codex 完成，直接参赛有较高资格风险。可从[个人实验指引](Independent-Work.md)开始复查。
