# Product
<!-- impeccable:product-schema 1 -->

Pica is a Mac ruler for a student designer checking spacing in Toss, Pin and web layouts. The goal is to put a number to a difference the eye suspects, using the visible screen as evidence. A designer should be able to point at both endpoints, compare several readings and show a teammate exactly what was measured.

## Platform and implementation

The product is a native macOS application for macOS 15 and later. Swift 6, SwiftUI, AppKit, Core Graphics, Image I/O and ScreenCaptureKit are supplied by the system. The app works offline. The Chinese companion and measurement report are local HTML documents for the student. They stay outside the English Xcode review project.

## Design decisions from the student

- The ruler needs to work on an image of a window or website even when reading its source is impractical.
- Keep free dragging. Snap to the visible edge of a glyph and to the middle between two parallel lines. Hold a key for an explicit gap preview.
- Compare a new line with the previous one. Keep the whole set and allow the user to change the reference.
- Let the designer choose precision, including how many decimal places to display.
- Save a local measurement file only on an explicit Command-S. The designer chooses which screenshots and lines to keep.
- Follow Apple’s native Mac utility conventions. Keep other apps’ measurements out of the defaults, demonstration and interface.
- In an explicit live session, follow the pointer. A left drag leaves a line. Shift-drag keeps the group. Clicking a line switches the comparison reference, and Escape returns mouse control. Let users magnify edges with buttons, a key or a preference while keeping their measurements intact.
- Open as a small floating ruler in the spirit of Digital Color Meter. Show the magnified pixels beside a live measurement. Expand the same window into the existing canvas and comparison list on demand.

The separate Toss 230 audit checks 20 pt to the separator endpoints and 26 pt to the title ink and bottom control. These are test expectations for that build only.

## Interaction and evidence

The first task is a one-pixel comparison on a local sample. The meter and the expanded canvas share a selection, reference, undo history and original coordinates. Changes made in one are visible in the other. Each view keeps its own placement and magnification. Inspect the cursor with a pixel grid, nudge a selected endpoint or enter exact values by keyboard. Live preview uses each display’s own pixel grid and excludes the meter. Each drag uses a single snapshot, including its snap decisions. The user can share one window through the macOS picker, work on a display, or try the same gestures on the built-in study with no screen access. A temporary loupe follows the pointer during close inspection. Raw images stay in memory until the student chooses to save or export. The save panel offers read-only previews and an explicit shortcut to select the last group. A marked export is a separate copy.

Use native controls, system typography, tabular measurements and window materials. Blue identifies the current measurement, orange identifies a snapped feature or fixed reference. Give every color cue a shape or a label. Keep the source visible, respect light and dark appearance, and let users hide guidance.
