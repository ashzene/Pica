# Pica 1.0 · Build 19 验证记录

[打开 Pica](../Deliverables/Build%2019/Pica.app) · [双语工程](../Deliverables/Build%2019/Pica-Local.zip) · [使用指南](Pica-Guide.html#start) · [aSquare](asquare.md) · [Build 18 记录](Verification-Build18.md)

## 在画面上看夹角

画好第一条线，按 **⌘M**，移动指针看[夹角预览](../Deliverables/Build%2019/Checks/angle-preview.png)，再点一下确定。可从旧线的右键菜单续画。点一条线作基准，再指向另一条线，就能指定要看的角。小窗继续显示长度和差值。按住 **⌥** 可以临时绕过吸附和自动对齐。

| 操作 | 实测 |
| --- | --- |
| 从终点续画 | [相簿练习](../Deliverables/Build%2019/Checks/continue-diagonal.png)中，100 pt 接 70 pt，内角约 143.13°，长度差仍为 −30 pt。 |
| 改变方向 | [锐角](../Deliverables/Build%2019/Checks/angle-corner.png)、[直角](../Deliverables/Build%2019/Checks/angle-right.png)和[钝角](../Deliverables/Build%2019/Checks/angle-obtuse.png)分别显示约 53.13°、90° 和约 126.87°。两线[交叉](../Deliverables/Build%2019/Checks/angle-crossing.png)时显示较小的角。 |
| 放大或换单位 | 使用原图坐标计算，精度设置只改变显示。单条线在检查器和 CSV 中的角度仍表示方向，水平向右为零，顺时针为正。 |
| 空间有限 | [窄角](../Deliverables/Build%2019/Checks/angle-thin.png)的读数放在顶点旁。[短边](../Deliverables/Build%2019/Checks/angle-tiny.png)和[贴边读数](../Deliverables/Build%2019/Checks/angle-edge.png)优先避让长度。弧线放不下时只显示角度。 |
| 保存与编辑 | 开启标签时按 ⌘S，[图库标注](../Deliverables/Build%2019/Checks/angle-saved.png)保留夹角，原始位图不变。可重新打开测量、修改端点、撤销或重做。角度由线段重算。 |

同一画面只标当前一对。明确固定的基准优先，无固定基准时先找共用端点的线，再看上一条线。两线相隔 0.25 px 也不会自动延长补成角。不同图像的同名坐标不能组成夹角。测量起点或终点选得不准，依然会影响角度，尤其是短线。

## 单线提示和鼠标放行

系统蓝提示最长 48 pt。2× 测试图中，指针从[外边](../Deliverables/Build%2019/Checks/outlines-on-dark.png)移向[内边](../Deliverables/Build%2019/Checks/edge-next-dark.png)，蓝线从第 540 列换到第 541 列（从 0 计数），各占一列。外边在断点止住，实际 62 px。内边连续，显示 96 px。[移开后](../Deliverables/Build%2019/Checks/edge-away-dark.png)与关掉提示的图完全相同。浅色和深色样本的存图与 Build 18 对应存图逐字节相同。1×、2× 各跑 128 个纹理位置和 896 个细线位置，未发现错误标记。

[仅预览](../Deliverables/Build%2019/Checks/through.png)时，鼠标可以点按和滚动其他 App，已量的线留在屏幕上。切换 App、换桌面、点「操作其他 App」或按 ⌥L 都可以进入该状态。点「继续测量」或按 ⌥L 恢复。小窗仍为 376 × 209 pt，中文浅色「仅预览」测试图与 Build 18 像素一致。

## 构建与验证范围

- macOS 26.7.3，Xcode 27.3（27C47）。将双语工程解压到新目录，104 个文件逐一核对。Release 产物包含 arm64 和 x86_64，沙盒开启，签名通过严格校验。运行测试的机器是 Apple 芯片 Mac。
- 从工程包运行 Debug 和开启测试的优化构建，各 265 项，均无失败。独立测试窗口只捕获测试进程自己的内容。注册后的快捷键样式在测试副本中模拟，未向其他 App 发送鼠标或键盘事件。
- 第一次全量测试中，有一项按钮测试依赖 SwiftUI 始终提供辅助功能子节点。现改为在专用测试窗口内点按实际按钮，系统提供节点时核对名称和角色。测试进程连续重启 8 次均通过。未更改小窗的实际操作。
- 对原图坐标额外做了 23,040 次角度对照。1× 和 2× 各 6,528 个共用端点样本、4,992 个交叉样本，含反向和调换次序。最大数值误差约 1.17 × 10⁻¹³ 度。这个数字只描述输入已知坐标时的计算误差。
- 使用独立进程读写 1×、2×、5K 的合成图库图，6 项通过。6 份测量文件中的 45 条线全部通过往返校验。Toss 230 的深浅色与两种倍率样本共 96 次点选检查通过。
- 中英文 728 个界面条目、3 个权限和应用信息条目、91 个占位参数匹配。WebKit 在 13 种宽度上各完成 195 组指南交互，另在 3 种宽度上各验证 90 组图像读数。
- aSquare 扫描识别 19 个构建，Build 19 对应 6 张预览。上一版的[应用](../Deliverables/Build%2018/Pica.app)、[工程](../Deliverables/Build%2018/Pica-Local.zip)和 108 张预览图已保留。应用切换前后核对了文件内容与元数据。

## 本地交付

本地分支为 `build-18/longer-edge-hint`。工程包对应提交 `84a2084b722644d4fd236ee21572a9904b012ec7`。两次打包所得文件逐字节相同。没有推送远程仓库或发布 Release。

| 文件 | SHA-256 |
| --- | --- |
| Pica-Local.zip | `b08f680ae8c95601dda6c5aee10ae2af55979d7f518cc979cf2c255629f2923f` |
| Pica.app/Contents/MacOS/Pica | `a78ec6aa6b5727fa64ed2d5dff9450d0fd512e630d3771069ed44e3357669ff2` |

## 首次启动

已正常退出旧版并启动 Build 19。macOS 日志显示录屏许可绑定 Build 18 的本机签名，新版签名不同。根据原有授权，仅重置了 Pica 的录屏许可，重开 Pica 并打开「屏幕与系统音频录制」。第一次重新申请后，系统尚未返回允许。跨 App 的桌面测量需要使用者亲自打开 Pica 的开关。测试进程的独立窗口不需要这项许可。
