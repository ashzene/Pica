# Pica

A Mac ruler for checking the spaces between things you can see. Follow the pointer, drag between two edges and compare the result with other lines or a target. A built-in album list lets you try it offline.

**Local bilingual edition · Build 10.** Press **⌘,** and choose **语言 / Language** to switch between Simplified Chinese, English and Follow System. The same menu is available in the Pica menu and in the compact meter’s Live Measure menu. The choice is remembered on this Mac. System dialogs and standard menu headings follow macOS.

**直接在屏幕上量**　点「实时测量」或按 **⇧⌘L**。按住左键拖动，松手留线。**Shift 拖动**继续加线，默认比较上一条。点一条线或它的数字就能换基准，再点一次恢复。按住 **Z** 临时放大，**⌘+ / ⌘−** 逐档调整。按 **T** 移开小窗，按 **Esc** 退出。按 **⌘,** 可设置放大镜倍率和小窗置顶。首次读取其他 App 画面需要你在 macOS 授权。

**切换语言**　按 **⌘,** 打开设置，第一项选 **语言 / Language → 简体中文**。小窗点「比较缩进」量第二条线，再按 **⌘2** 展开，按 **⌘1** 回到小窗。切换语言会保留截图、线段、基准和显示精度。需要保存时按 **⌘S**，自己选择图片和线段。

This local project includes two languages. The English Build 8 review project is archived separately. The student defined the problem and key interactions. OpenAI Codex wrote the Swift implementation and tests. Read [Authorship and AI use](AI-Usage.md) before considering a Swift Student Challenge application. The extent of assistance presents a significant eligibility risk.

## Run on a Mac

Open `Pica.xcodeproj` in Xcode 27 or later, select **Pica** and **My Mac**, and press **⌘R**. The app targets macOS 15 or later. It uses local signing and system frameworks, with no external packages. The sample needs no sign-in, internet connection, screen permission or personal images.

Pica opens as a small floating meter. Adjust magnification below the image, select **Start** or **End** and use the arrow keys for small changes. Click the unit beside the number to change precision or scale. Choose **Expand** (⌘2) for the full image and list of measurements. **Meter** (⌘1) brings back the small window with the same selection and reference. Turn off **View → Keep Meter on Top** if you prefer an ordinary window.

## A three-minute study

1. **Find the extra pixel.** The meter shows line A, from the left edge of the white album list to the first divider. Click **Compare Insets** to measure the lower divider, then **Expand** to see both lines. To measure B yourself, expand before clicking Compare Insets and drag between the orange marks. You can also hold **G** over the blank space between the marks and click, or choose **Show Me** to run the edge detector.
2. **Check the result.** The two insets are 16 pt and 16.5 pt. Press **U** once to see 32 px and 33 px. The difference is 1 px, or 3.125% of A. Pin B in the inspector. A now reads −1 px against B. Unpin it to return to comparisons with the previous line.
3. **Inspect a boundary.** Select B and press **Z**. Press **Tab** to change endpoints. With the default step, an arrow key moves the selected endpoint by one original pixel. Try **⌘Z**, then **F** to fit the image. **⌘E** shows both pixel grids and the length calculation.
4. **Find a midpoint.** In the open space to the right of the album titles, move halfway between the dividers. An orange diamond marks the midpoint between their centers. Hold **G** in the same area to see the empty distance between their inner edges. Release the key to discard the preview.

**Help → Reset Spacing Study** restores the practice image and line A. Imported images live in separate measurement sets.

## Live Measure

Choose **Live Measure** in the window or menu bar, or press **⇧⌘L** in Pica. Allow screen access if you want to measure other apps. Until the first frame arrives, the ruler leaves your mouse clicks alone. Keep the pointer outside the meter to see what is under it.

1. **Drag with the left button.** The measurement uses the display’s backing pixels at button-down for both endpoints. Release to commit a nonzero line. A drag ending on another display is canceled. Separate lines can come from different displays.
2. **Hold Shift when starting each additional drag.** Compare with the preceding line by default. Hover to inspect a difference. Click a line or its number to compare the group with that line. Click the reference again to return to the previous-line comparison. A plain drag starts a fresh group on the screen. Earlier measurements remain in the set.
3. **Look closer.** Use the magnifier buttons, slider, zoom menu or **⌘+ / ⌘−**. Pick 4× through 64× in **Settings**. Hold **Z** to double the current magnification temporarily, up to 64×. The zoom ratio changes only the preview. **T** moves the meter. It stays above the live marks and returns to your preferred floating level afterwards.
4. **Place an endpoint.** Hold Option for free movement, press Control during a drag to lock an axis, or press S between drags to toggle snapping. Hold G in a gap and click to keep it. Add Option to preview the other axis. Add Shift to keep the group.
5. **Finish.** Space clears the screen marks. Esc or Done stops the streams and returns ordinary clicks, keeping completed measurements in memory. Switching apps, changing Spaces, sleep and display reconfiguration also end the session. **⌘2** opens the comparison workspace. Use **⌘I** there to calibrate physical units or page zoom. Live web readings assume 100% page zoom.

## Measure a still image

| Task | Action |
| --- | --- |
| Measure a screenshot | Open with ⌘O, drag files onto the window or paste with ⌘V. Imported images and reopened sets appear in the expanded workspace. Switch images with ⌘[ and ⌘]. |
| Freeze another app | Open the drop-down next to Live Measure and choose **Freeze Screen** or **Choose Window or Display**, or allow quick capture and press ⌃⌥M with the pointer on the desired display. ⇧⌘M works inside Pica. A 3 or 5 second delay can help with menus. |
| See the full image | ⇧⌘F shows the current image full screen. From the meter, a corner magnifier follows your pointer on the frozen image. T moves the floating controls. Return finishes a line or goes back to your window. Esc cancels a gesture or leaves the overlay. |
| Place a line | Drag or click both ends. Shift locks an axis. Option bypasses snapping. Hold Command to start on an existing handle. Hold G for a gap, adding Shift for the other axis. Click or press Return to keep a preview. |
| Adjust the result | Drag a handle or use ⌘E. ⌘N enters a new line by coordinates. M starts at the selected line’s midpoint. S, L and H toggle snapping, the loupe and labels. Space-drag pans a zoomed image. |
| Compare a group | New lines compare with their predecessors across images. Pin a row or press R for a shared reference. ⇧⌘T sets a target, optionally one per axis. Paired targets skip diagonals. With three or more lines and a target or pinned reference, click the largest difference to find its line. |
| Choose precision | **Measure → Precision** sets 0–6 decimal places, trailing zeros and a ¼, ½, 1 or 10 px arrow step. Shift-arrow moves by 10 px and Option-arrow by ½ px. |
| Keep work | ⌘S saves a local copy, including from full screen. ⌘O opens a saved copy in a separate set. Switch sets in **View → Measurement Sets**. |
| Copy or export | ⌘C copies the readout, ⇧⌘C copies details, ⌥⌘C copies the table. ⇧⌘E exports all lines as CSV. ⇧⌘S exports the entire current image with marks as PNG. |

## What a number means

- **Geometry.** The top-left image boundary is (0, 0). Moving right increases x and moving down increases y. A span from x = 10 to x = 50 is 40 px. Straight-line distance is √(Δx² + Δy²). Angles increase clockwise from the right. Pica stores original image coordinates and converts each line with its own calibration before subtracting. Zooming the canvas only changes the view.
- **Points and pixels.** A point is a macOS layout unit. At 2×, 1 pt spans 2 image pixels along either axis. Pica checks captured pixel dimensions against the reported scale. A scaled display can have a different physical panel resolution. For an imported image, a filename suffix or DPI offers a starting estimate. Verify it with **⌘I**. Use **Confirm Scale** if the suggestion is correct, or set the actual ratio. Editing only web or physical units keeps the point scale unverified. A comparison can also depend on an estimated scale on a different image. In that case, click **Verify A…** in the inspector to check line A without leaving your current line. A resized image may need a custom ratio. Undo a scale change with **⌘Z**. The original coordinates stay intact.
- **Web.** The default estimate assumes 1 CSS px per point at 100% page zoom. Enter a zoom percentage, an image-pixel ratio or the known CSS width of a line. An explicit ratio stays fixed when the point scale changes. Set the root font for rem. One CSS pica is 16 CSS px. At 2× and 125% zoom, a 17 CSS px width may be drawn as 43 image pixels and measure 17.2 CSS px. The original stylesheet cannot be reconstructed from a screenshot.
- **Real lengths.** Calibrate mm, cm or inches from a known line or enter image pixels per inch. Recheck calibration after resizing or changing displays. All conversions assume square pixels and uniform scaling. Foreshortened photographs require correction before measurement.
- **Precision.** The main readout uses ≈ for rounding or an estimated scale. Small nonzero differences remain visible. Fractional endpoint positions remain legible even with zero decimals. Copy Details and CSV preserve the underlying coordinates. The loupe samples the sRGB pixel below and to the right of the crosshair, clamped at image borders. Thin strokes, gradients, antialiasing and shadows can make snapping ambiguous. Inspect the edge before relying on it. For a nearly straight drag, Pica can correct a little extra drift when both ends border the same gap. To measure an inset, approach the ink from the empty side or hold G in the space. Moving past a thin stroke can select its far edge.

## Files and privacy

Live Measure reads the connected displays in memory while it is active. The streams exclude Pica’s windows, the pointer, audio and microphone. A hover reads a small crop for the loupe. A completed measurement retains its **entire display image** in memory for later inspection. Identical consecutive images on the same display can share storage. Freeze Screen takes one still frame. Pica does not upload images or save them automatically. It remembers control preferences. Use Forget All to release personal images and measurements from the workspace, or quit Pica.

Command-S opens a save panel with the current picture selected. In full screen, this brings the image back to the window for review. Finish a line or cancel it with Esc before saving. Choose **Images** and **Lines** to include just what you need. With a single image the panel lists its lines directly. Each included image is saved **in full**, including any sensitive content underneath omitted marks. Choose a local destination if you do not want a synced copy. A `.picaset` contains normalized sRGB PNG images, names, scales, line geometry, unit and comparison settings. Original file paths and undo history are omitted. Excluding a pinned line makes the copy compare with the previous line. Reopening a copy leaves the original set untouched. If you quit during a confirmed save, Pica waits for that file to finish writing. If the save fails, Pica stays open so you can try again.

The workspace allows 384 MiB of decoded personal image buffers and up to 40 megapixels per image. Images exceeding those limits are declined. For an exceptionally long screenshot, use a crop saved without resizing.

## Code and checks

With the Pica scheme, press **⌘U** to run the tests. The window capture test uses a window created by the test process and can skip when there is no suitable window server. No test needs to capture another app.

| Question | Start here |
| --- | --- |
| How does the live ruler work? | [Display sessions](Pica/Capture/LiveCoordinator.swift), [pointer and comparison logic](Pica/Capture/LiveMeasurement.swift), [precision tests](PicaTests/LiveTests.swift) and [native window tests](PicaTests/LiveStreamTests.swift) |
| Where can I edit the translations? | [String catalog](Pica/Localizable.xcstrings), [language choice](Pica/App/Language.swift) and [switching tests](PicaTests/LanguageTests.swift) |
| How does the meter stay in sync with the canvas? | [Meter state](Pica/App/MeterState.swift), [compact view](Pica/Views/Meter.swift) and [tests](PicaTests/MeterTests.swift) |
| Why does the lower divider measure 16.5 pt? | [Study](Pica/Artwork/SpacingStudy.swift) and [unit conversions](Pica/Core/Measurement.swift) |
| What makes the pointer snap? | [Edges](Pica/Core/Snap.swift), [midpoints](Pica/Core/Midpoint.swift) and [gaps](Pica/Core/Gap.swift) |
| How are lines compared across screenshots? | [Journal](Pica/Core/Journal.swift) and [board](Pica/Core/Board.swift) |
| How does capture handle display scale? | [Capture coordinator](Pica/Capture/CaptureCoordinator.swift) and [viewport](Pica/Core/Viewport.swift) |
| What is saved? | [Save selection](Pica/Views/SaveSet.swift) and [file format](Pica/Core/MeasurementSet.swift) |

Optional reading includes Apple’s [backing scale](https://developer.apple.com/documentation/appkit/nsscreen/backingscalefactor) and [point-to-pixel ratio](https://developer.apple.com/documentation/screencapturekit/sccontentfilter/pointpixelscale), [CSS absolute lengths](https://www.w3.org/TR/css-values-4/#absolute-lengths) and [browser pixel ratios](https://developer.mozilla.org/en-US/docs/Web/API/Window/devicePixelRatio). The app works offline.
