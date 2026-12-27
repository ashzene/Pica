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
- Show the active diagonal’s acute angle to the horizontal directly on the image. Pin a reference for the angle between two lines that meet. Keep the meter unchanged and include visible angles in annotated exports.
- In live measurement or review, Command-S keeps a marked display in a local library. Open it with Command-3 to copy or export an image. Keep the choice of images and lines for editable measurement files.
- Follow Apple’s native Mac utility conventions. Keep other apps’ measurements out of the defaults, demonstration and interface.
- On a normal launch, ask macOS for desktop access and show magnified pixels under the pointer. For a missing grant, identify the running app by its draggable icon, build number and location in Finder. Click two points or drag to measure in any direction. Show the direction and length before the second click. Keep alignment for nearly horizontal and vertical spans. Keep each completed line. Click a line to change the reference and use Shift to start on an existing line. Leave marks visible over other apps and switch click-through with a shortcut. Escape ends the preview and clears the screen.
- Offer buttons for saving, passing clicks through, freezing and exiting. Show the active shortcuts on those buttons. Let Option-L switch mouse control and Option-F freeze or resume the screen. Keep the latest measured frame per display. Retain editable groups in memory when leaving live preview.
- Show one system blue hint of up to 48 pt at the nearest faint rule. Point to the same rule on the loupe rim. Omit window outlines and keep all hints out of measurements and saved images. Hide the hint on click-through and remove it on Escape.
- Preserve the pixels of short-lived menus when the underlying app dismisses them. Support a timed freeze and a direct keyboard shortcut.
- After a measurement, Command-M uses its precise endpoint for the next start. Repeating this action should feel like measuring a path with successive clicks. Allow an explicit choice of an earlier line without changing the comparison reference.
- Open as a small floating ruler in the spirit of Digital Color Meter. Show the magnified pixels beside a live measurement. Expand the same window into the existing canvas and comparison list on demand.

The separate Toss 230 audit checks 20 pt to the separator endpoints and 26 pt to the title ink and bottom control. These are test expectations for that build only.

## Interaction and evidence

The first task is measuring a visible edge, with an optional one-pixel comparison under Help. The meter and the expanded canvas share a selection, reference, undo history and original coordinates. Changes made in one are visible in the other. Each view keeps its own placement and magnification. Inspect the cursor with a pixel grid, nudge a selected endpoint or enter exact values by keyboard. Live preview uses each display’s own pixel grid and excludes the meter. Both clicks or an entire drag use the same display snapshot, including snap decisions. The overlay remains visible when the user switches apps. Once clicks pass through, no frozen surface may obscure the controls receiving input. The built-in exercise and files open without desktop access. A temporary loupe follows the pointer during close inspection. Raw images stay in memory until the student chooses to save or export. A library item retains its editable source and separate marks locally. The file save panel offers read-only previews. A marked export is a separate copy.

Use native controls, system typography, tabular measurements and window materials. Blue identifies the current measurement, orange identifies a snapped feature or fixed reference. Give every color cue a shape or a label. Keep the source visible, respect light and dark appearance, and let users hide guidance.
