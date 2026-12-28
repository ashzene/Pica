---
name: Pica for macOS
description: A compact Mac ruler that expands in place to compare measurements on live displays and stored images.
colors:
  selection: "rgb(1% 39.5% 89%)"
  reference: "rgb(75% 29% 1.5%)"
  graphite: "rgb(12% 15% 20% / 92%)"
  halo: "rgb(100% 100% 100% / 93%)"
  on-ink: "#ffffff"
  loupe: "rgb(10.5% 11% 13%)"
typography:
  meter:
    fontFamily: "-apple-system, system-ui, sans-serif"
    fontSize: "35px"
    fontWeight: 500
  inspector:
    fontFamily: "-apple-system, system-ui, sans-serif"
    fontSize: "36px"
    fontWeight: 500
  screen:
    fontFamily: "-apple-system, system-ui, sans-serif"
    fontSize: "25px"
    fontWeight: 500
  toolbar:
    fontFamily: "-apple-system, system-ui, sans-serif"
    fontSize: "14px"
    fontWeight: 600
  body:
    fontFamily: "-apple-system, system-ui, sans-serif"
  annotation:
    fontFamily: "-apple-system, system-ui, sans-serif"
    fontSize: "11.5px"
    fontWeight: 600
  ruler:
    fontFamily: "-apple-system, system-ui, sans-serif"
    fontSize: "10px"
    fontWeight: 400
  hex:
    fontFamily: "ui-monospace, monospace"
    fontSize: "10.5px"
    fontWeight: 500
rounded:
  label: "6px"
  pixels: "8px"
  meter-aperture: "10px"
  loupe: "13px"
  screen-meter: "22px"
  screen-bar: "26px"
spacing:
  label: "4px"
  inline: "5px"
  tools: "8px"
  group: "10px"
  previews: "12px"
  panel: "14px"
  inspector: "16px"
  margin: "18px"
components:
  desktop-content:
    width: "376px"
    height: "169px"
    padding: "0 16px"
  desktop-aperture:
    width: "142px"
    height: "96px"
    rounded: "9px"
  meter-content:
    width: "452px"
    height: "188px"
    padding: "0 18px"
  meter-aperture:
    width: "166px"
    height: "132px"
    rounded: "{rounded.meter-aperture}"
  meter-value:
    typography: "{typography.meter}"
    height: "48px"
  inspector-value:
    typography: "{typography.inspector}"
  screen-value:
    typography: "{typography.screen}"
    height: "31px"
  screen-meter:
    width: "361px"
    padding: "{spacing.panel}"
    rounded: "{rounded.screen-meter}"
  screen-bar:
    padding: "9px 17px"
    rounded: "{rounded.screen-bar}"
  screen-pixels:
    width: "116px"
    height: "100px"
    rounded: "{rounded.pixels}"
  cursor-loupe:
    rounded: "{rounded.loupe}"
    backgroundColor: "{colors.loupe}"
    textColor: "{colors.on-ink}"
  endpoint-preview:
    height: "52px"
    rounded: "{rounded.pixels}"
  endpoint-input:
    typography: "{typography.body}"
  endpoint-picker:
    typography: "{typography.body}"
  annotation-active:
    backgroundColor: "{colors.selection}"
    textColor: "{colors.on-ink}"
    typography: "{typography.annotation}"
    rounded: "{rounded.label}"
    height: "22px"
  annotation-reference:
    backgroundColor: "{colors.reference}"
    textColor: "{colors.on-ink}"
    typography: "{typography.annotation}"
    rounded: "{rounded.label}"
    height: "22px"
  annotation-resting:
    backgroundColor: "{colors.graphite}"
    textColor: "{colors.on-ink}"
    typography: "{typography.annotation}"
    rounded: "{rounded.label}"
    height: "22px"
  button-copy:
    typography: "{typography.body}"
  button-done:
    typography: "{typography.body}"
  toggle-tool:
    size: "32px"
  inspector-row:
    typography: "{typography.body}"
  footer:
    height: "36px"
---

# Pica for macOS

## Overview

**Digital Color Meter for distance**

Open a small Mac utility, find an edge in the magnified image and read the distance beside it. When a second line matters, expand the same window. The selected line, its reference and the undo history travel together.

The image explains the number. Keep its pixels sharp, place labels away from the measured edges and let macOS draw the surrounding controls. This system covers the native SwiftUI and AppKit app. The Chinese HTML guide and report have their own layouts.

**Key characteristics**

- An editable aperture beside a live length and a signed comparison.
- One window with independent placement and magnification for each view.
- A native inspector with aligned number columns and keyboard-accessible endpoints.
- Stable marks over the image and adaptive controls around it.

## Colors

The fixed sRGB tokens describe ink drawn over arbitrary images. The window, inspector, menus, list selection, focus rings and secondary text follow the current macOS appearance and accent.

### Primary

**Selection blue** marks the working line, hovered lines and free crosshairs. The active endpoint has a filled center. The opposite handle has a white center.

### Secondary

**Reference orange** takes precedence on a pinned line, even when selected. A pin, “Base” or “Ref” identifies its role. The same orange traces detected edges, dashed gap previews and midpoint diamonds.

**Edge hint.** Mark only the nearest faint horizontal or vertical rule within 5 pt of the sample. Draw a short stroke in macOS system blue on the original pixel grid, up to 48 pt long. Omit window perimeters. Keep the measurement stroke, white halo and end caps distinct. Use the same rule for ticks on the loupe rim and leave the magnified pixels uncovered. E toggles the hint. Click-through and Escape hide it. Sample, snap and save from the untouched image.

**Angles on the image.** Draw a short dashed horizontal ray toward the diagonal’s tip and show the acute angle. Pin a reference to measure a corner or crossing. Omit the arc and ray where they would crowd an endpoint. Keep the meter focused on length. Show a single arc and degree value on the measured image. Place the value inside the angle when space allows and near the vertex when the angle is narrow. Preserve length labels, endpoints and the actual source pixels. Use the original endpoints for the calculation, even during a drag.

### Neutral

**Graphite** recedes behind the active line. **White** lettering and a translucent **halo** preserve contrast over dark and light pixels. The cursor loupe uses its own dark backing. The surrounding canvas uses the system window background with a subtle black wash that deepens in dark mode.

### Signed differences

Show direction with a sign and a named reference. Keep the difference in the foreground text color.

## Typography

Use the Mac system font with tabular digits for measurements, coordinates, percentages and zoom. Keep line names proportional. Reserve fully monospaced text for hex samples and formulas. Use native headline, body, callout and caption styles for the rest of the interface.

Medium-weight lengths lead in the inspector, meter and screen panel. Align the smaller unit menu on the first baseline. Semibold labels identify lines on the image. Small, regular ruler numbers stay at the edges.

### Reading alignment

Keep the sign, value and unit together. Let secondary pixels or percentages wrap in the inspector or disappear from the meter before truncating the reading. Update numbers immediately.

## Layout

Dimensions in the token preview use one CSS pixel per Mac layout point. Source pixels, display backing pixels and calibrated points are separate quantities. A 4× meter draws each source pixel four backing pixels wide, regardless of display density.

- **Still image meter.** The fixed content size excludes the native toolbar. Use the left column for the editable aperture and its zoom controls. Across a 19 pt gap, align the line menu, length, comparison, original X/Y coordinates and endpoint controls. The meter floats by default and can return to normal window level.
- **Live Measure.** Use a 142 × 96 pt aperture in a 376 × 169 pt content area. Leave 16 pt at the sides and 17 pt between the aperture and text. Update the sampled pixels as the pointer moves. Put the controls above the transparent drawing surface. After the first click, preview the endpoint and the length in the current direction. Keep marks on release and show signed differences. Append each new line. Shift starts a line over a previous mark. When clicks pass through, keep the marks visible while the underlying app receives input. The orange reference also carries a text label. Both that label and the stroke accept a click. Keep the meter where the user left it. T moves it on request. For close parallel lines, distribute labels between two columns with separate hit areas and short leaders.
- **Expanded workspace.** Expand with ⌘2 and return with ⌘1. The first expanded frame targets 1080 × 666 pt and stays within the visible display. The canvas column has a 510 × 465 pt minimum. Allow 21 pt for optional rulers at the top and left, then inset the fitted image. Place the dismissible study hint above the footer.
- **Inspector.** Open the native trailing inspector on expansion. Its column ranges from 282 to 400 pt, ideally 302 pt. Keep the reading above a scrolling list and the endpoints below it. Show both endpoint crops when the inspector is at least 280 × 585 pt, the loupe is enabled and the set has at most three lines. Otherwise show coordinate rows.
- **Frozen screen.** With the compact meter and loupe enabled, put the reading and pixel grid at the trailing corner. Otherwise center a single control bar. Move either overlay between the top and bottom with T.

## Elevation & Depth

Draw the frozen raster, committed marks and pointer feedback in separate layers. Give the image a light shadow only where the canvas shows around it. Small label shadows keep the text separate from the image. A deeper shadow lifts the moving loupe. Keep list rows inside the system inspector.

### Materials

Apply regular Liquid Glass to floating screen controls on macOS 26 and later. Use regular material with a thin separator and shadow on earlier supported systems. Keep sampled pixels clear of material effects.

## Shapes

The image keeps square corners. Clip magnified crops to gently rounded rectangles and use a thin separator around the meter aperture. A selected endpoint preview gains a 2 pt accent outline and a filled selection indicator. The screen tool switches use circles with a stronger outline under increased contrast.

Draw a short perpendicular tick at each end of a line. For spans longer than 10 pt on screen, give the editable endpoints round handles. Draw midpoint guides with a diamond and a dashed span. Place the compact rectangular labels in view coordinates so their size stays constant as the image zooms.

## Components

### Meter and toolbar

After the first reading, show the line tag and two actions below the number, “Midpoint ⌘M” and “End ⌘J”. Once a difference occupies that space, keep both actions in More. Compute the midpoint from the original coordinates and preserve fractional adjustments. Use the newest visible line in Live Measure and the selected line on a focused image canvas. The context menu on a line or its label uses that specific line. Keep Minimize available outside measurement contexts.

Request desktop permission on launch. If access is missing, let the user open System Settings and drag the running app into the list. Present a temporary nonactivating panel beside Settings, with a Finder fallback. Preserve the position of the meter and leave the grant to macOS. Once approved, begin tracking without a source picker. Give the next action in the space that will hold the number. Place four buttons in the footer with their active shortcuts. Save adds a library image. Use Other Apps (Option-L) keeps measurements visible and changes to Resume. Freeze (Option-F) changes to Go Live. Exit clears the screen. Explain Option and both toggles in Settings. Add Library and More to the toolbar. Include Expand when there is work to review. Show a menu preview only when the pointer enters the meter over an eligible display. Offer Measure Popup in place of Resume, then Go Live when frozen. Clicking two endpoints and dragging both support diagonals. Label the actual line direction. Align near-horizontal and near-vertical spans when straightening is on. With S off, dragging is free while two clicks still straighten. Option bypasses both guides. Control locks an axis explicitly. F holds a frame and T moves the meter. Practice is available through Help. The still-image aperture accepts direct edits. The live zoom stops are 4×, 6×, 8×, 12×, 16×, 20×, 24×, 32×, 48× and 64×. Hold Z to magnify temporarily beside the cursor. L pins this option. Place the extra loupe clear of the meter, pointer and numbers. Omit it when the window is too small for safe placement. The still view also offers Fit and 2×. With no selected line, show the fitted image and an em dash. Disable actions that require a committed line during a draft.

### Library

Use a separate window that opens on request. Show previous captures as thumbnails beside the full marked image. Keep Copy and Export available at compact widths and expose keyboard equivalents. Edit Copy preserves the selected original. Only an explicit Save creates a library entry.

### Inspector and comparison list

Use the system inset list. Right-align length and difference, allow long values to stack and include the source name when several images share a set. Hover highlights the corresponding line. Selection reveals it. The pin remains a separate accessible action. Mark estimated or rounded values with ≈ and offer verification for the source that needs it.

### Endpoints and pixel loupe

Use a segmented Start/End picker in the meter. In the editor, pair each magnified crop with right-aligned X and Y fields. Disable confirmation for invalid or identical points. Keep the crosshair on the exact source coordinate and draw the grid one backing pixel wide. Position the cursor loupe clear of the pointer, labels and short spans where space permits.

### Floating controls

Use system symbols with help and accessibility labels. A selected snap or loupe switch gains a filled, outlined circle and a selected accessibility state. Keep Done prominent. Let the system manage focus, disabled states and transitions.

## Do's and Don'ts

- **Do** preserve the selected line and its reference when expanding or collapsing.
- **Do** check long fractional readings, multiple image names and both appearances in the native window.
- **Do** keep fractional source coordinates visible when the displayed length rounds.
- **Don't** substitute the system accent for the measurement ink or hard-code an inspector background.
- **Don't** animate measured numbers or move the image beneath a dragged endpoint.
- **Don't** use the colors or card shapes inside the practice image as app chrome.
