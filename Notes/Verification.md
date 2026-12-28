# Pica 1.0 · Build 20 验证记录

[打开 Pica](../Deliverables/Pica.app) · [双语工程](../Deliverables/Pica-Local.zip) · [使用指南](Pica-Guide.html#start) · [aSquare](asquare.md) · [Build 19 记录](Verification-Build19.md)

## 量一条斜线

点两下或拖出一条斜线。蓝色虚线沿着更近的水平方向伸出，弧线标出锐角。读数使用原图边界坐标，计算式为 `atan2(|Δy|, |Δx|) × 180 / π`。屏幕倍率、换单位、反向画线都不改变倾角。放大与小数位数影响观察和显示，实际精度取决于两个端点的位置。

| 操作 | 检查结果 |
| --- | --- |
| 在相簿图上量一条线 | A 横跨 60 pt、纵跨 80 pt，长 100 pt，[倾角约 53.13°](../Deliverables/Checks/diagonal-finished.png)。 |
| 按 ⌘M 接着向下量 70 pt | [相接处显示 53.13°](../Deliverables/Checks/continue-diagonal.png)。B 比 A 短 30 pt。点 A 作为基准，指向 B，可见[两线内角约 143.13°](../Deliverables/Checks/continue-pinned.png)。再点 A 取消基准。 |
| 改变测量方向 | 横跨 320 pt、纵跨 240 pt 的斜线，[向左](../Deliverables/Checks/slope-left.png)和[向右](../Deliverables/Checks/slope-right.png)画都显示约 36.87°。 |
| 量很小的倾角 | 按住 ⌥ 暂停自动对齐。接近[水平](../Deliverables/Checks/slope-shallow.png)与[竖直](../Deliverables/Checks/slope-steep.png)的样本分别显示约 0.57° 和 89.47°。单独的水平线、竖线不额外标度数。 |
| 量短线、贴边的线 | [短线](../Deliverables/Checks/slope-tiny.png)或很小的角优先保留数字。[靠边时](../Deliverables/Checks/slope-border.png)标注保持在画面内。长度标签挡住角的内部时，先尝试贴着水平虚线末端摆放。 |
| 预览与保存 | [实时预览](../Deliverables/Checks/inclination-preview.png)、[确认](../Deliverables/Checks/inclination.png)和[图库标注](../Deliverables/Checks/inclination-saved.png)读数一致。参考线不参与吸附，不产生额外线段。原始位图不变。 |

一次只显示一个角。默认看当前斜线的倾角。接着量水平或竖直的线时，若与斜线相接或相交，标出相遇处的倾角。固定基准后，只有在同一张图上真正相交或共用端点的两条线才显示两线夹角。共用端点显示内角，[交叉](../Deliverables/Checks/angle-crossing.png)显示较小的角。检查器与 CSV 保留单条线以向右为零、顺时针为正的方向角。小窗继续显示长度与差值。

## 本机检查范围

- 从双语工程包解压后逐一核对 104 个文件。Xcode 27.3（27C47）编译的应用包含 arm64 和 x86_64，沙盒启用，签名通过严格校验。运行测试的是 Apple 芯片 Mac。
- 从工程包运行 Debug 和开启测试的优化构建，各 270 项，均无失败。另在 1×、2× 坐标下对照 14,384 组倾角、13,056 组端点相接和 9,984 组交叉几何数据，包含反向画线。几何对照使用已知坐标。
- 实测图来自独立测试进程的练习窗口和合成样本。快捷键已注册的外观使用测试副本模拟。未向其他应用发送鼠标或键盘动作。
- 中英文 728 个界面条目、3 个应用信息条目和 91 个占位参数匹配。WebKit 在 13 种窗口宽度下各通过 195 项指南检查，另在 3 种宽度下各通过 90 项图像读数检查。
- aSquare 识别 20 个构建，Build 20 有 6 张预览。切换前已逐文件核对 [Build 19 应用](../Deliverables/Build%2019/Pica.app)、[工程](../Deliverables/Build%2019/Pica-Local.zip)和 118 张 PNG 的内容与元数据。

## 本地交付

以下为首次本地交付时的记录。原始工程包只在本机存档。公开仓库的 [Build 20 提交](https://github.com/ashzene/Pica/commit/48ef38ed0ba08941a0c401ff95b1ca00ba4eecc2) 保留相同的应用代码、Xcode 配置和测试。提交元数据与公开说明有更新，GitHub 源码归档的哈希值会不同。

[安装包和版本说明](https://github.com/ashzene/Pica/releases/tag/v1.0.0) · [默认倾角](Release/continue-diagonal.png) · [固定基准后](Release/continue-pinned.png)

下文引用的 `Deliverables` 路径对应开发机的本地文件。

| 文件 | SHA-256 |
| --- | --- |
| Pica-Local.zip | `852a328c7949f0694c3bae41b860c690a64919e0f7123bccf754e1bf28a7de68` |
| Pica.app/Contents/MacOS/Pica | `6dc452636e3f1ef4e6a4779dbec6432ad445447e122a4c713fc0131a77aee844` |

已正常退出 Build 19 并启动 Build 20。首次启动时 macOS 尚未允许录屏，已打开「屏幕与系统音频录制」供使用者确认。此次未重置许可。独立练习窗口已验证，跨 App 整屏测量仍需授权后复测。
