# Pica user guide

[Back to Pica](README.md) · [简体中文](README.zh-Hans.md)

Pica is a desktop ruler for macOS. Click two points or drag to measure in any direction. Compare distances across windows. Under **Pica → Language** or **Settings** (⌘,), choose Simplified Chinese, English or Follow System. The preference stays on this Mac. System dialogs follow macOS.

This local project includes two languages. The English Build 8 review project is archived separately. The student defined the problem and key interactions. OpenAI Codex wrote the Swift implementation and tests. Read [Authorship and AI use](AI-Usage.md) before considering a Swift Student Challenge application. The extent of assistance presents a significant eligibility risk.

## Run on a Mac

Open `Pica.xcodeproj` in Xcode 27 or later, select **Pica** and **My Mac**, and press **⌘R**. The app targets macOS 15 or later. It uses local signing and system frameworks, with no external packages. The sample needs no sign-in, internet connection, screen permission or personal images.

A normal launch requests screen recording through macOS and starts a live view of the desktop when permission is available. To grant access later, click **Open System Settings**. Turn on Pica in the list. If Pica is missing, drag the ruler icon from the panel beside Settings into the list, then confirm in macOS. If the list refuses the drop, click the icon to reveal this copy in Finder and add it with **+**. A locally signed update may require a fresh grant. Save your work before quitting if macOS asks to reopen the app.

Opening an image or measurement set directly in Finder opens the file without starting a live preview. For practice without sharing your screen, use **Help → Try Live Measure on the Sample** or **Help → Reset Spacing Study**.

## Live Measure

| Task | Action |
| --- | --- |
| Click two points | Click the start, move in any direction and click to finish. The meter previews the length and shows whether the line is horizontal, vertical or diagonal. Right-click or press Delete to discard a pending start. |
| Drag instead | Press and drag with the left button. Release to keep a nonzero line. Both gestures use the pixels from the first press. Keep both points on the same display. You can compare separate lines from different displays. |
| Compare | Measure again to add a line. Each new line compares to the previous one. Click a line or number to pin it, then click again to unpin. Hold Shift to start on an existing line. Undo with **⌘Z**. |
| Start at a midpoint | Press **⌘M** to use the exact midpoint of the last visible line. Move the pointer and click to finish. The start can fall between pixels. |
| Continue from an end | Press **⌘J** to join the next line to the previous endpoint. Right-click an older line or its label to choose **Start at Midpoint** or **Continue from End**. Right-click again or press Delete to cancel the pending start. |
| Measure a slope | Drag or click twice. The arc shows the acute angle to the horizontal in either direction. Hold **⌥** to measure a slight slope without straightening. |
| Measure a corner | Pin one line and point to another on the same image. The lines must meet. Click the reference again to return to horizontal. |
| See a faint edge | Move close to a faint horizontal or vertical rule. A short system blue mark follows the nearest one, even on a double border. Hold **Z** to see ticks for that same rule on the loupe rim. Toggle **Edge Hint** with **E**, in **More** or in **Settings**. |
| Use another app | Click **Use Other Apps** or press **⌥L (Option + L)**. You can now click through your marks or scroll another app. Click **Resume** or press **⌥L** again to measure. Switching apps also lets clicks pass through. |
| Magnify | Use the buttons under the preview, **⌘+ / ⌘−** or Settings for 4× to 64×. Hold **Z** to double the zoom up to 64× and see pixels near the pointer. **L** toggles that loupe. **T** moves the meter. |
| Hold a frame | Click **Freeze** or press **⌥F (Option + F)** to hold the screen for several measurements. Click **Go Live** or press the shortcut again to resume. **F** also works while measuring. Switching to click-through releases the held image. Live capture continues in either mode. |
| Measure a gap | Hold **G** in the space and click. Add Option for the other axis. With text near a straight edge, the preview can follow the outer stroke onto a nearby row. Drag for a specific row. |
| Correct an endpoint | Hover over the line or number. Arrows move the end in original pixels. **Tab** switches ends. A right-click offers both ends, reference, copy and deletion. **Delete** removes a line. **⌘Z** undoes an edit. |
| Control the guides | **S** toggles edge and midpoint snapping. With snapping off, drags are free and two clicks can still straighten. Hold Option to bypass snapping and automatic alignment, or Control to lock an axis. **H** toggles labels. Space clears the onscreen marks and keeps the readings. |
| Switch units | **U** cycles pt, px and CSS px. For CSS px, rem and pc, set **Page** to match browser zoom. The default is 100%. Changes apply to this session’s captures together. Undo with **⌘Z**. |
| Measure a menu | Click **Use Other Apps**, open the status item and move back over Pica. When its preview appears, click **Measure Popup**. For a menu that dismisses on any outside click, choose **Freeze in 3s** before opening it, or press **⌥F** while it is open. The frozen pixels stay available even if the app closes its own menu. Choose **Go Live** to resume. |
| Save | Click **Save** or press **⌘S** in Pica to keep the marked display without ending the session. Use **⌘3** for Pica Library. |
| Finish | **Esc** in Pica or **Exit** removes the marks and stops the preview. Other apps keep their own Esc key. With another app in front, use **⌥L** first. The next group starts at A. Use **⌘2** to review old groups and the menu at the bottom left to switch. Press **⌘1** to return to the meter. |

**⌥L** also starts a stopped meter. If either shortcut is taken, use the meter buttons, the menu bar ruler or the local shortcuts in Pica (**⇧⌘L** to switch, **⇧⌘M** to freeze). The global shortcuts for measuring and freezing the display can be disabled separately in Settings. They pause while VoiceOver is active or a modal panel is open. Hiding Pica, sleep, a user switch or a changed display layout ends the session. The meter floats above the live overlay. **Keep Meter on Top** controls its level outside live mode.

## A three-minute study

Choose **Help → Reset Spacing Study** to open the exercise.

1. **Find the extra pixel.** The meter shows line A, from the left edge of the white album list to the first divider. Click **Compare Insets** to measure the lower divider, then **Expand** to see both lines. To measure B yourself, expand before clicking Compare Insets and drag between the orange marks. You can also hold **G** over the blank space between the marks and click, or choose **Show Me** to run the edge detector.
2. **Check the result.** The two insets are 16 pt and 16.5 pt. Press **U** once to see 32 px and 33 px. The difference is 1 px, or 3.125% of A. Pin B in the inspector. A now reads −1 px against B. Unpin it to return to comparisons with the previous line.
3. **Inspect a boundary.** Select B and press **Z**. Press **Tab** to change endpoints. With the default step, an arrow key moves the selected endpoint by one original pixel. Try **⌘Z**, then **F** to fit the image. **⌘E** shows both pixel grids and the length calculation.
4. **Find a midpoint.** In the open space to the right of the album titles, move halfway between the dividers. An orange diamond marks the midpoint between their centers. Hold **G** in the same area to see the empty distance between their inner edges. Release the key to discard the preview.

Imported images live in separate measurement sets.

## Measure a still image

| Task | Action |
| --- | --- |
| Measure a screenshot | Open with ⌘O, drag files onto the window or paste with ⌘V. Imported images and reopened sets appear in the expanded workspace. Switch images with ⌘[ and ⌘]. |
| Freeze another app | Finish live measurement first. Press ⌥F with the pointer on the desired display or ⇧⌘M inside Pica. The image workspace also has a picker for a one-off still. A 3 or 5 second delay can help with menus. |
| See the full image | ⇧⌘F shows the current image full screen. From the meter, a corner magnifier follows your pointer on the frozen image. T moves the floating controls. Return finishes a line or goes back to your window. Esc cancels a gesture or leaves the overlay. |
| Place a line | Drag or click both ends. Shift locks an axis. Option bypasses snapping. Hold Command to start on an existing handle. Hold G for a gap, adding Shift for the other axis. Click or press Return to keep a preview. |
| Adjust the result | Drag a handle or use ⌘E. ⌘N enters a new line by coordinates. With the canvas focused, ⌘M or M starts at the selected line’s midpoint. ⌘J starts at its end. S, L and H toggle snapping, the loupe and labels. Space-drag pans a zoomed image. |
| Zoom in on measurements | In the expanded canvas, **Z** frames the selected line, **⇧Z** frames all lines on the current image and **F** fits the full image. The zoom menu also offers these commands. |
| Compare a group | New lines compare with their predecessors across images. Pin a row or press R for a shared reference. ⇧⌘T sets a target, optionally one per axis. Paired targets skip diagonals. With three or more lines and a target or pinned reference, click the largest difference to find its line. |
| Choose precision | **Measure → Precision** sets 0–6 decimal places, trailing zeros and a ¼, ½, 1 or 10 px arrow step. Shift-arrow moves by 10 px and Option-arrow by ½ px. |
| Keep work | **⌘S** in a desktop group or an edited library copy adds a new library item. For an editable file, use **⇧⌘S**. Imported documents and full-screen still-image inspection use **⌘S** for a file. **⌘O** reopens a saved set separately. |
| Copy or export | **⌘C** copies the readout, **⇧⌘C** copies details and **⌥⌘C** copies the table. **⇧⌘E** exports the table as CSV. Choose **File → Export Marked Image** for a PNG. |

## What a number means

- **Alignment.** With straightening on, two clicks line up when the longer span is at least 4 pt and at least four times the shorter span before the second endpoint snaps. The offset must also be within the snap distance, capped at 6 pt. Dragging straightens only with snapping enabled and uses a tighter tolerance. For a slight intentional tilt, hold Option or disable straightening in Settings.
- **Geometry.** The top-left image boundary is (0, 0). Moving right increases x and moving down increases y. A span from x = 10 to x = 50 is 40 px. Straight-line distance is √(Δx² + Δy²). The inspector and CSV report the direction of a single line, clockwise from the right. Pica stores original image coordinates. With matching scales, it takes the difference in source pixels before converting. Across images, each line uses its own calibration. Zooming the canvas only changes the view.
- **Angles on the image.** A diagonal shows its inclination to the horizontal. Reversing the endpoints leaves the value unchanged. A run of 60 pt and a rise of 80 pt give approximately 53.13°. A short dashed ray marks the horizontal where space permits. Pin a reference to see the interior angle at a shared endpoint or the smaller angle at a crossing. The [calculation](Pica/Core/AngleMark.swift) uses original coordinates. Zoom and units leave it unchanged. Precision controls rounding. Enable labels to include angles in saved marks.
- **Points and pixels.** A point is a macOS layout unit. At 2×, 1 pt spans 2 image pixels along either axis. Pica checks captured pixel dimensions against the reported scale. A scaled display can have a different physical panel resolution. For an imported image, a filename suffix or DPI offers a starting estimate. Verify it with **⌘I**. Use **Confirm Scale** if the suggestion is correct, or set the actual ratio. Editing only web or physical units keeps the point scale unverified. A comparison can also depend on an estimated scale on a different image. In that case, click **Verify A…** in the inspector to check line A without leaving your current line. A resized image may need a custom ratio. Undo a scale change with **⌘Z**. The original coordinates stay intact.
- **Web.** The default estimate assumes 1 CSS px per point at 100% page zoom. Enter a zoom percentage, an image-pixel ratio or the known CSS width of a line. An explicit ratio stays fixed when the point scale changes. Set the root font for rem. One CSS pica is 16 CSS px. At 2× and 125% zoom, a 17 CSS px width may be drawn as 43 image pixels and measure 17.2 CSS px. The original stylesheet cannot be reconstructed from a screenshot.
- **Real lengths.** Calibrate mm, cm or inches from a known line or enter image pixels per inch. Recheck calibration after resizing or changing displays. All conversions assume square pixels and uniform scaling. Foreshortened photographs require correction before measurement.
- **Precision.** The main readout uses ≈ for rounding or an estimated scale. Small nonzero differences remain visible. Fractional endpoint positions remain legible even with zero decimals. Copy Details and CSV preserve the underlying coordinates. The loupe samples the sRGB pixel below and to the right of the crosshair, clamped at image borders. Thin strokes, gradients, antialiasing and shadows can make snapping ambiguous. Inspect the edge before relying on it. For a nearly straight drag, Pica can correct a little extra drift when both ends border the same gap. To measure an inset, approach the ink from the empty side or hold G in the space. Moving past a thin stroke can select its far edge.

## Files and privacy

Desktop mode reads the connected displays and excludes Pica’s own windows. Screen recording permission covers visible content from other apps. Pica omits the cursor and audio. Switching mouse control keeps the preview running. Use **Esc** in Pica or **Exit** to stop it.

The [edge hint](Pica/Capture/NearbyEdges.swift) looks for faint horizontal or vertical rules within 5 pt of the sampled position. It marks at most 48 pt of a single rule. Short strokes, curves and textures may go unmarked. This visual aid stays out of snapping, color sampling, library images and exported files. It disappears when clicks pass through or measurement ends.

A group holds the latest measured frame for each display and all the lines placed on it. A new line can change the backdrop under older lines. Press **F** to hold an image for several measurements. A new group is created only on the first completed line after restarting. Earlier groups stay editable in memory, using lossless compression for inactive screen images. Close a group or quit to release its unsaved contents. Pica remembers control preferences.

**⌘S** while measuring keeps one full display, including visible content from other apps and the lines drawn on it. Pica uses the marked display under the pointer, falling back to the most recently measured display. A held frame takes priority. In review it uses the displayed image without reading the desktop. Check for personal information before sharing. Hiding a line leaves the image beneath it intact.

**Pica Library** opens only on request with **⌘3**. It lives in Application Support inside the app sandbox. Each item contains an editable copy, a transparent layer for the marks, a thumbnail and a local index entry. Use **⌘C** for a full-resolution annotated image, **⇧⌘S** to export a PNG with the Desktop preselected, or **Edit Copy** to change measurements without overwriting the saved version. Library items survive quitting. Deleting a saved item requires confirmation.

**⇧⌘S** during desktop measurement or review opens the editable-file workflow. It ends live sharing. The current picture starts selected. When available, **Last Group** includes the most recent onscreen lines and their images. Use **Images** and **Lines** for individual choices. The eye beside a row previews the original image. Escape closes that preview. A selected image is saved **in full**.

Choose a local destination to avoid a synced copy. A `.picaset` contains normalized sRGB PNG images, names, scales, line geometry, unit and comparison settings. Original file paths and undo history are omitted. Excluding a pinned line makes the copy compare with the previous line. Reopening the file creates a separate set. Pica finishes a confirmed save before quitting. If the save fails, it stays open so you can try again.

The workspace allows 384 MiB of decoded personal image buffers and up to 40 megapixels per image. Images exceeding those limits are declined. For an exceptionally long screenshot, use a crop saved without resizing.

## Code and checks

With the Pica scheme, press **⌘U** to run the tests. The window capture test uses a window created by the test process and can skip when there is no suitable window server. No test needs to capture another app.

| Question | Start here |
| --- | --- |
| How does the live ruler work? | [Startup and permission](Pica/App/DesktopPermission.swift), [desktop gestures](PicaTests/DesktopMeterTests.swift), [display sessions](Pica/Capture/LiveCoordinator.swift), [pointer and comparison logic](Pica/Capture/LiveMeasurement.swift), [precision tests](PicaTests/LiveTests.swift) and [native window tests](PicaTests/LiveStreamTests.swift) |
| How can I check the loupe? | [Pointer loupe](Pica/Views/LivePointerLoupe.swift) and [pixel tests](PicaTests/LivePointerLoupeTests.swift) |
| Where can I edit the translations? | [String catalog](Pica/Localizable.xcstrings), [language choice](Pica/App/Language.swift) and [switching tests](PicaTests/LanguageTests.swift) |
| How does the meter stay in sync with the canvas? | [Meter state](Pica/App/MeterState.swift), [compact view](Pica/Views/Meter.swift) and [tests](PicaTests/MeterTests.swift) |
| Why does the lower divider measure 16.5 pt? | [Study](Pica/Artwork/SpacingStudy.swift) and [unit conversions](Pica/Core/Measurement.swift) |
| What makes the pointer snap? | [Edges](Pica/Core/Snap.swift), [midpoints](Pica/Core/Midpoint.swift), [gaps](Pica/Core/Gap.swift) and [visible type margins](Pica/Core/InkMargin.swift) |
| How are lines compared across screenshots? | [Journal](Pica/Core/Journal.swift) and [board](Pica/Core/Board.swift) |
| How does capture handle display scale? | [Capture coordinator](Pica/Capture/CaptureCoordinator.swift) and [viewport](Pica/Core/Viewport.swift) |
| What is saved? | [Screen and annotations](Pica/App/MarkedScreen.swift), [local library](Pica/App/LibraryStore.swift), [copy and export](Pica/App/CaptureLibrary.swift), [group switching](Pica/App/WorkspaceSet.swift), [save selection](Pica/Views/SaveSet.swift) and [file format](Pica/Core/MeasurementSet.swift) |

Optional reading includes Apple’s [backing scale](https://developer.apple.com/documentation/appkit/nsscreen/backingscalefactor) and [point-to-pixel ratio](https://developer.apple.com/documentation/screencapturekit/sccontentfilter/pointpixelscale), [CSS absolute lengths](https://www.w3.org/TR/css-values-4/#absolute-lengths) and [browser pixel ratios](https://developer.mozilla.org/en-US/docs/Web/API/Window/devicePixelRatio). The app works offline.
