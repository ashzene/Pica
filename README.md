# Pica

**[Download for Mac](https://github.com/ashzene/Pica/releases/download/v1.0.0/Pica-1.0-Build-21.dmg)** · [Release notes](https://github.com/ashzene/Pica/releases/tag/v1.0.0) · [User guide](Guide.md) · [简体中文](README.zh-Hans.md)

Measure distances and angles anywhere on your Mac. Click two points or drag a line. Draw another to compare lengths, or click any line to use it as the reference.

![Pica measuring and comparing the heights of two shortcut rows in Toss on macOS](Notes/Release/toss-demo.webp)

## Run on a Mac

Pica 1.0 (Build 21) runs on macOS 15 or later on Apple silicon and Intel Macs.

Open the DMG and drag Pica to Applications. **This build is ad hoc signed and has not been notarized by Apple.** macOS may block it. To build from source, open `Pica.xcodeproj` in Xcode 27 or later, select **Pica → My Mac** and press **⌘R**.

Allow Screen Recording for live measurements. To try Pica without it, open a screenshot with **⌘O** or choose **Help → Try Live Measure on the Sample**.

## Quick controls

In Build 21, **⌘M** starts at the midpoint. Use **⌘J** for the previous endpoint action. Live Measure uses the last visible line. On a still image, select a line first.

| Key | Action |
| --- | --- |
| Hold **Z** | Magnify the edge under the pointer. |
| Hold **⌥** | Pause snapping and alignment. |
| **⌘M** | Start at the midpoint of the last line. |
| **⌘J** | Start at its endpoint to join the next line. |
| **⌥L** | Use other apps while keeping measurements visible. Press again to resume. |
| **⌥F** | Freeze the screen to measure a menu or popover. |
| **⌘S** | Save the entire current display and its marks to the local library. |
| **Esc** | Clear the marks and stop live measurement. |

[Units and precision](Guide.md#what-a-number-means) · [Files and privacy](Guide.md#files-and-privacy) · [Development and tests](Guide.md#code-and-checks) · [Authorship and AI use](AI-Usage.md)
