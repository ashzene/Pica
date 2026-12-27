# Pica 的 Mac 界面设计参考

让人一眼看清正在量哪幅图、哪条边、相差多少。下面先列出 Apple 自带应用的做法，再给出 Pica 的设计取舍。示例读数来自 Pica 的[间距练习](../Pica/Artwork/SpacingStudy.swift)。

## 三个最接近的系统工具

| Apple 的做法 | Pica 可以怎样用 |
| --- | --- |
| [数码测色计](https://support.apple.com/zh-cn/guide/digital-color-meter/welcome/mac)把指针下的颜色和数值并排显示，允许锁定取样位置后再拷贝。 | [小窗](../Pica/Views/Meter.swift)左边是可操作的放大区，右边是长度、差值和原图坐标。从小窗开始测屏幕时，在定格图右侧显示跟随指针更新的[像素格](../Pica/Views/PixelLoupe.swift)。 |
| [预览](https://support.apple.com/zh-cn/guide/preview/prvw9c94f0a4/mac)在 PDF 裁剪检查器中显示选区尺寸并允许切换单位。选中注解列表中的一项，文稿会显示对应注解。 | 从[测量列表](../Pica/Views/Inspector.swift)选中 B 时，画布定位到 B 所在的图和线。跨图比较时保留来源，让人看出基准 A 属于哪幅图。 |
| [截屏](https://support.apple.com/zh-cn/guide/mac-help/mh26782/mac)用一排工具选择捕捉对象，把定时器等放进“选项”。 | 把常用的「3 秒定格」放在倍率旁边。[全屏工具条](../Pica/Views/ScreenRuler.swift)仅保留当下需要的读数和操作，突出“完成”，允许把工具条移开。 |

## 在其他 App 上量一条边

打开 [Pica 小窗](../Deliverables/Checks/desktop-ready.png)即向系统申请整屏权限。获准后，指针下的像素直接显示在左边，右边只告诉你下一步。点下起点，画面停在这一帧。向任意方向移动鼠标，小窗根据[实际线段](../Deliverables/Checks/desktop-diagonal-ink.png)显示[方向与距离](../Deliverables/Checks/desktop-diagonal.png)，再点一下确定。接近水平或垂直时会自动对齐。也可以直接拖动。按 F 定格整帧，方便反复量相邻的间距。需要练习时从「帮助」打开。

- **找到正在运行的版本。** [录屏授权小窗](../Deliverables/Checks/access.png)可直接打开系统设置。[引导窗](../Deliverables/Checks/access-guide.png)显示构建号，用当前应用的文件地址提供拖拽。鼠标点一下图标也能在访达中找到它。用户可在[系统录屏设置](https://support.apple.com/zh-cn/guide/mac-help/mchld6aa7d23/mac)中打开开关或通过「＋」添加。

- **让鼠标回到原来的 App。** 点「操作其他 App」或按 ⌥L，屏幕上的线保留，鼠标点击穿过它们。切换到其他 App 时也会放行，并解除临时定格。再按一次 ⌥L 或点「继续测量」回来。在 Pica 中按 Esc 清屏并停止预览。

- **保住弹窗的画面。** 当鼠标可以操作其他应用时，Pica 用[不激活应用的小窗](../Pica/App/BackgroundMeter.swift)显示同一组控件。手离开状态栏移回 Pica 时，左侧临时显示[弹窗缩略图](../Deliverables/Checks/popup.png)。点「测量弹窗」后在定格画面上操作。打开菜单后立刻按 ⌥F 也能定格。[Apple 对临时弹出窗口的说明](https://developer.apple.com/documentation/appkit/nspopover/behavior-swift.enum/transient)指出其他交互也可能使窗口消失。第三方应用依然控制自己的菜单。
- **看清边界。** 放大图固定在小窗，让指针附近留给原图。按住 Z 时可直接在[指针附近查看像素](../Deliverables/Checks/pointer-drag.png)。这块区域与小窗共用同一份像素，空间狭小就只保留小窗。喜欢它一直跟着指针时，按 L。
- **辨认颜色相近的边。** 指针靠近分隔线或相邻的两道描边时，只标出最近的一条。系统蓝短线最长 48 pt，移开就消失。按住 Z，[放大镜边框](../Deliverables/Checks/outlines-loupe-dark.png)上的蓝色刻度对齐同一条边。按 E 可核对原图。取色、吸附和保存都读取原始像素。
- **连续量相接的两段。** 第一次量完后，[读数下方直接显示「从 A 的终点续画 ⌘M」](../Deliverables/Checks/diagonal-finished-meter.png)。新起点直接取用保存的坐标，保留微调过的小数部分。当差值占用了第二行，仍可从「更多」续画。右键点旧线或数字可明确选用更早的终点。
- **看倾角。** 画一条斜线，在图上看[与水平虚线的夹角](../Deliverables/Checks/continue-diagonal.png)。[点选基准后](../Deliverables/Checks/continue-pinned.png)在同一位置看两线的内角。一次只标一个角。短线旁放不下弧线时保留数字，小窗继续显示长度和差值。
- **分清多条短线。** [十二条线的示例](../Deliverables/Checks/dense-horizontal.png)把数字错开到两列，数字和测量线都能点击。刚松手的一小段抖动仍显示刚量的线。用方向键微调时，预览跟着端点。
- **把保存和导出分开。** 小窗底排直接写出「存到图库 ⌘S」「操作其他 App ⌥L」「定格屏幕 ⌥F」「清屏退出 Esc」。从标题栏或按 ⌘3 打开[图库](../Deliverables/Checks/gallery-2.png)。先看整张图，按 ⌘C 复制或另存 PNG。另存可编辑文件时，可以勾选图片和线段。每张选中的截图都会完整写入。

## 窗口和检查器

- **先量，再展开比较。** 屏幕小窗采用 376 × 169 pt 内容区。左侧是 142 × 96 pt 放大图，右侧从操作提示切换成读数。倍率和定格操作始终留在读数下方。点单位调整显示方式。⌘2 展开看完整画面和多条线，⌘1 回到图片小窗。[两种视图共用一套测量数据](../Pica/App/MeterState.swift)，分别保留位置和缩放。实时测量时小窗始终在线段上方，停止后可以选择是否置顶。
- **放大与测量分开。** 小窗中的 4× 表示每个原图像素沿单轴占用 4 个显示背板像素。换屏会重新计算显示比例。图本身的点倍率决定 32 px 是否等于 16 pt。拖动手柄前后可以按 ⌘E 查看两端坐标。
- **标题跟着内容走。** [Apple 工具栏指南](https://developer.apple.com/design/human-interface-guidelines/toolbars)建议用窗口内容命名，展示了“备忘录”窄窗时的自动收纳行为。[主窗口](../Pica/Views/Workbench.swift)用当前图名作标题，多集合时用副标题区分。吸附与放大镜成组，检查器开关靠右独立放置，低频操作允许系统收起。[WWDC25 的工具栏分组示范](https://developer.apple.com/videos/play/wwdc2025/323/?time=469)
- **把空间留给图片。** [Keynote 的检查器](https://developer.apple.com/videos/play/wwdc2023/10161/)随所选对象更新，SwiftUI 支持收起和调整列宽。Pica 可保留原生检查器，顶部显示选中线和差值，中间滚动比较各线，底部微调端点。[访达的状态栏](https://developer.apple.com/design/human-interface-guidelines/windows#macOS)只展示少量上下文信息。Pica 底栏可显示图像尺寸、比例和缩放，切换集合与校准也应能从主菜单进入。

## 读数、颜色和材质

- **先读数，再读解释。** [Apple 字体指南](https://developer.apple.com/design/human-interface-guidelines/typography)给出的 macOS 字号建议为默认 13 pt、最小 10 pt。突出 **16.5 pt**，把原图的 33 px 降为次要文字，下一行写清“比 A 多 0.5 pt”。数值列右对齐，用 [monospacedDigit](https://developer.apple.com/documentation/swiftui/font/monospaceddigit%28%29)让数字等宽，单位与数值基线对齐。
- **用对齐和留白分组。** [Mac 的指针操作](https://developer.apple.com/videos/play/wwdc2021/10062/)适合较紧凑的布局。[系统布局指南](https://developer.apple.com/design/human-interface-guidelines/layout)建议沿用系统边距并适应窗口变化。[macOS Tahoe 的控件](https://developer.apple.com/videos/play/wwdc2025/323/?time=843)普遍略高，宜让系统决定按钮高度。让标题、表头和端点共用左边界，组内间距小于组间间距。窄列先给次要内容换行，保住正负号、数字和单位。
- **颜色只辅助判断。** [Apple 配色指南](https://developer.apple.com/design/human-interface-guidelines/color)建议使用动态系统色，同一颜色保持一致的含义。工具栏图标以单色为主。画布用蓝色和端点手柄标出当前线，用橙色配合吸附标记或图钉指明参照。差值用正文色和正负号，避免把长短误读成对错。
- **玻璃留给操作层。** [Apple 材质指南](https://developer.apple.com/design/human-interface-guidelines/materials)区分控制层与内容层。[macOS Tahoe 的检查器](https://developer.apple.com/videos/play/wwdc2025/310/?time=83)贴着内容边缘展开。工具栏与检查器沿用系统外观。自绘浮条在 macOS 26 使用常规 Liquid Glass，macOS 15 保留系统材质。原图、放大镜像素和测量标签保持清晰。

## 验收时实际操作

1. 收窄窗口，打开长文件名和高精度读数。在[主菜单](../Pica/App/PicaApp.swift)里找得到测量、切图和校准。用 ⌥⌘I 切换检查器，⌘C 在画布复制读数，在文本框复制选中文字。[菜单栏指南](https://developer.apple.com/design/human-interface-guidelines/the-menu-bar)与[标准键盘快捷键](https://developer.apple.com/design/human-interface-guidelines/keyboards)
2. 在浅色和深色外观下打开明暗不一的截图，分别启用[显示设置](https://support.apple.com/zh-cn/guide/mac-help/unac089/mac)里的“提高对比度”“减少透明度”和“无需用颜色区分”。核对线、端点、图钉和切换按钮的状态。按[辅助功能指南](https://developer.apple.com/design/human-interface-guidelines/accessibility)检查普通小字与背景的对比度，目标至少为 4.5∶1。
3. 仅用键盘录入端点、微调并复制。用 VoiceOver 核对每条线的名称、长度、单位、参照和差值，确保图钉按钮可单独操作。[WWDC25 的 Mac 辅助功能示范](https://developer.apple.com/videos/play/wwdc2025/229/)

离屏渲染适合检查对齐和截断。原生工具栏、透明材质与窗口失焦时的选中状态要在实际 Mac 窗口里检查。
