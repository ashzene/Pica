# Pica 1.0 · Build 18 验证记录

[打开小窗](../Deliverables/Build%2018/Pica.app) · [本地工程](../Deliverables/Build%2018/Pica-Local.zip) · [内外边对照](Pica-Guide.html#edges) · [aSquare](asquare.md) · [Build 17 记录](Verification-Build17.md)

## 先试两个按钮

[小窗](../Deliverables/Build%2018/Checks/ready-dark.png)仍为 376 × 209 pt。点下面任意一个按钮就能操作。⌥ 是 Option 键。[设置](../Deliverables/Build%2018/Checks/settings-dark.png)中可分别关掉两个全局快捷键，按钮仍然可用。

| 想做什么 | 第一次按 | 再按一次 |
| --- | --- | --- |
| 让鼠标点到测量线下的按钮 | 点「操作其他 App」或按 ⌥L，线和读数留在原位 | 点[「继续测量」](../Deliverables/Build%2018/Checks/desktop-pass-dark.png)或按 ⌥L |
| 停住正在看的画面 | 点「定格屏幕」或按 ⌥F。测量时也可按 F | 点[「恢复实时」](../Deliverables/Build%2018/Checks/frozen.png)或再按一次相同的键 |

测量菜单栏小窗时，可以先点「操作其他 App」，打开菜单，移回 Pica 后点[「测量弹窗」](../Deliverables/Build%2018/Checks/popup.png)。碰到一移开就收起的菜单，先点[「3 秒定格」](../Deliverables/Build%2018/Checks/timer.png)，再去打开菜单。按 ⌘S 存到图库，按 Esc 清屏并结束这一组。

## 蓝色短线会不会改读数

| 样本 | 结果 |
| --- | --- |
| 深色和浅色的两道边 | 在 2× 样本中，从[外边](../Deliverables/Build%2018/Checks/outlines-on-dark.png)移到[内边](../Deliverables/Build%2018/Checks/edge-next-dark.png)，提示从第 540 列移到第 541 列，列号从 0 算起。每次只改变一列，分别为 38 和 48 个像素。[移开后](../Deliverables/Build%2018/Checks/edge-away-dark.png)与[关闭提示](../Deliverables/Build%2018/Checks/outlines-off-dark.png)的 PNG 完全相同。 |
| 侧边栏底纹 | 在 1×、2× 重复的微小色差纹理上检查 256 个位置，没有误画。加入一条 1 px 细线后，1,792 次检查都标在对应像素上，最长 24 pt。 |
| 放大、吸附与导出 | 按住 Z 时，[放大镜边缘的蓝色刻度](../Deliverables/Build%2018/Checks/outlines-loupe-light.png)对应当前这一条。开关 E，取色、吸附位置、长度和存图保持一致。浅色和深色的 [26 pt 样本](../Deliverables/Build%2018/Checks/saved-dark.png)分别与 Build 17 对应的导出文件逐字节相同。 |
| Toss 230 | 分别在 1×、2× 的浅色和深色样本上点起点和终点。每张测 24 次，共 96 次，结果都与标注一致。上下各 26 pt，左右各 20 pt。2× 使用测试窗口，1× 读取原图。 |
| 续画与比较 | ⌘M 从前一条的精确终点[续画](../Deliverables/Build%2018/Checks/continue-light.png)。26 pt 接上 47 pt，差 21 pt。6 份测量集共 45 条线重新编码并载入后，坐标、基准、像素和 pt、px、CSS px 的计算都一致。 |

短线只找采样位置 5 pt 内的浅色差横竖边。极短的笔画、曲线、渐变和密集纹理可能没有提示。按 E 隐藏提示，按住 Option 可自行定位。

## 验证范围

- 在 macOS 26.7.3 上，从解压出的 103 个工程文件构建。Xcode 27.3（27C47），macOS 27.3 SDK。调试和优化测试分别通过 256 项。交付应用含 arm64 和 x86_64 两个架构，签名检查通过。实际运行的是 Apple 芯片版。
- 首轮优化测试在连续切换鼠标时过早查询了目标窗口。调整测试以逐步核实点击区域。菜单栏小窗、透明区域、线段与按钮四项各重复 8 次，32 次均通过。仅测试代码观察系统更新，应用没有新增延时。
- 通过测试窗口内的 AppKit 辅助功能动作按下四个真实按钮。与快捷键命令交替切换时，原线段保持一致。另用独立进程核对 Carbon 注册、释放和各个命令的回调。没有向其他 App 输入按键。预览图用测试窗口和已注册状态生成。
- 图库在 1920 × 1080、3456 × 2234 和 5120 × 2880 下分别用两个进程写入、读取，导出 PNG 一致。离线手册在 13 种窗口宽度下各做 195 项组合检查，三个宽度各做 90 项图像检查。
- aSquare 的本地扫描识别 18 个构建和这一版的 6 张预览。已校验 [Build 17 应用](../Deliverables/Build%2017/Pica.app)和[原工程](../Deliverables/Build%2017/Pica-Local.zip)的副本。Build 18 保留在本地分支，未发布。

## 整屏权限

已启动 Build 18。macOS 确认原录屏授权与 Build 17 签名匹配，与新签名不符。按已有授权，仅重置 Pica 的录屏许可并重开。核对时系统尚未返回允许，跨 App 的实际全屏测量仍待本人授权。上面的实测只用了测试进程自己的窗口、样本或独立快捷键测试。可在[录屏引导](../Deliverables/Build%2018/Checks/access.png)中打开系统设置并核对版本。

## 文件校验

本地分支为 `build-17/single-edge-highlight`。工程包对应提交 `ef539494892eb8a67b605a2d03cae3383d814f1e`。重复打包所得文件逐字节相同。

| 文件 | SHA-256 |
| --- | --- |
| Pica.app/Contents/MacOS/Pica | `254fff1ca532b990d4a2dac8932e3e585fc81bddd9c2164eed12700809ccee42` |
| Pica-Local.zip | `642232b027a4539dddb93bf45e52f971b3b66e9a44f28ecca6874966ae39b5d2` |
