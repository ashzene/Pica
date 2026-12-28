# Pica

**[Download for Mac](https://github.com/ashzene/Pica/releases/download/v1.0.0/Pica-1.0-Build-20.dmg)** · [Release notes](https://github.com/ashzene/Pica/releases/tag/v1.0.0) · [User guide](Guide.md) · [简体中文](README.zh-Hans.md)

Measure distances and angles anywhere on your Mac. Click two points or drag a line. Draw another to compare lengths, or click any line to use it as the reference.

![Pica measuring a 53.13° angle from horizontal](https://raw.githubusercontent.com/ashzene/Pica/v1.0.0/Notes/Release/continue-diagonal.png)

## Run on a Mac

Pica 1.0 (Build 20) runs on macOS 15 or later on Apple silicon and Intel Macs.

Open the DMG and drag Pica to Applications. **This build is ad hoc signed and has not been notarized by Apple.** macOS may block it. To build from source, open `Pica.xcodeproj` in Xcode 27 or later, select **Pica → My Mac** and press **⌘R**.

Allow Screen Recording for live measurements. To try Pica without it, open a screenshot with **⌘O** or choose **Help → Try Live Measure on the Sample**.

## Quick controls

| Key | Action |
| --- | --- |
| Hold **Z** | Magnify the edge under the pointer. |
| Hold **⌥** | Pause snapping and alignment. |
| **⌘M** | Start the next line at the previous endpoint. |
| **⌥L** | Use other apps while keeping measurements visible. Press again to resume. |
| **⌥F** | Freeze the screen to measure a menu or popover. |
| **⌘S** | Save the entire current display and its marks to the local library. |
| **Esc** | Clear the marks and stop live measurement. |

[Units and precision](Guide.md#what-a-number-means) · [Files and privacy](Guide.md#files-and-privacy) · [Development and tests](Guide.md#code-and-checks) · [Authorship and AI use](AI-Usage.md)
