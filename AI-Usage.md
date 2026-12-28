# Pica — authorship and AI use

This is a working prototype and a record of its development. OpenAI Codex wrote the Swift implementation and the tests in this version. The student supplied the problem, their design references and the product decisions below. The extent of AI assistance creates a significant eligibility risk for an individual Swift Student Challenge submission. This project has not been submitted to Apple.

## Product design and hands-on feedback

[Ashley (@ashzene)](https://github.com/ashzene) proposed Pica while checking spacing in Toss and Pin. Ashley tried successive builds and shaped how the ruler works, from comparing multiple measurements to highlighting just one edge at a time.

### Decisions supplied by Ashley

- The student described the work of checking spacing in Toss, applying related design choices to Pin and learning from the layout of websites. They wanted to check the rendered result without repeatedly tracing layout code.
- They specified a native Mac ruler, two-point dragging, a magnifier inspired by Digital Color Meter, snapping, calibrated units including points and CSS pixels, high accuracy at different backing scales and selectable precision.
- They chose to compare a new line with the previous line by default, retain many lines and allow any of them to become the shared reference.
- They wanted free dragging with a held key for quick gap measurement. They identified the visible edge of a letter and the middle between two parallel lines as important targets.
- They clarified the intended 26-point top and bottom spacing in Toss, supplied build 230 for dimension checks and asked for Apple's Mac conventions to guide Pica's appearance independently of Toss.
- They chose an explicit local save with Command-S and selection of the screenshots and measurements to include.
- After reviewing the first interface, they identified its resemblance to Toss and asked for a small Digital Color Meter-style window with live readings that could expand into the existing comparison workspace.
- They asked for a language switch and selected Build 8 as the starting point for a separate local branch.
- They explained that the meter must follow the pointer over the desktop. They specified left-button dragging in measurement mode, keeping each line on release, Shift-dragging for a group, clicking a line for comparison and using Escape to exit.
- They described difficulty seeing fine boundaries and requested an always-on-top option, magnification buttons, a keyboard shortcut and manual zoom in Settings.
- After trying Build 11, they asked for immediate screen permission on launch, a live view across the desktop, a small instruction in place of the example and fewer choices in the meter.
- They proposed measuring with two clicks and automatically choosing the closest horizontal or vertical direction. They wanted to keep the drag gesture, switch mouse control with a shortcut, leave measurements visible over other apps and clear every mark with Escape.
- After using Build 12, the student asked for continuous measurements without a modifier, a stationary meter, a clearer menu bar ruler and visible help for saving and operating other apps. They reported the workspace memory warning and the difficulty of measuring Toss and Pin popovers.
- They chose one current image per display, a fresh group after Escape and an editable history until they close a group. They chose a separate, normally hidden local library as the destination for Command-S. Desktop export is a separate action.
- After trying Build 13, the student reported that two clicks could not measure a diagonal. They requested the same two-point gesture in any direction while keeping free dragging.
- The student requested a way to drag the running app into the permission list and asked for a review of bugs and performance.
- After using Pica, the student described the difficulty of telling faint inner and outer borders apart. They chose temporary outlines for all visible windows, with extra detail near the pointer. They required unchanged measurements and removal on Escape.
- Ashley clarified that M stands for midpoint. They requested Command-M to start at the exact middle of a measured line and a separate shortcut to keep the existing endpoint action.
- The student proposed switching the window outlines to Apple’s blue and chose the system blue option after comparing the previews.
- After trying that version, the student pointed out distracting blue frames and a patch of false lines on a dark sidebar. They asked for just the nearest line in system blue, with the pointer loupe following the same choice.
- They asked for clickable controls, clearer descriptions and easier shortcuts. They chose Option-L for mouse control and Option-F for freezing the display, matching F during measurement.
- The student found the previous edge hint too short. They asked for a longer hint and chose to keep the compact meter unchanged while showing the angle between two lines directly on the image.
- After seeing the corner readout, the student asked to show the angle to the nearer horizontal ray on a diagonal.

These statements describe product direction. The student has not claimed to have written the code, performed the automated checks or independently validated this version.

### From feedback to implementation

The linked commits show how Codex implemented three of Ashley’s decisions.

| Ashley’s observation or request | Implementation by Codex |
| --- | --- |
| Two clicks forced a diagonal onto an axis. The same points should work for clicks and drags. | [Preserve diagonal endpoints](https://github.com/ashzene/Pica/commit/33b59020f7635a182d32a195224c758843fdd04c) |
| Blue frames and false edges on a dark sidebar made the intended border hard to see. Show only the nearest edge. | [Draw one nearby edge](https://github.com/ashzene/Pica/commit/5647ab4fe1b99b5cf16faee57cb4ab6359d8e588) |
| Show how far a diagonal tilts from the nearer horizontal ray. | [Draw the horizontal guide and calculate inclination](https://github.com/ashzene/Pica/commit/235645cb3c5749984dfc7b75499821f8843898d3) |

## Work performed with AI

OpenAI Codex, including a separate Codex research pass on Apple design guidance, assisted throughout development. Its role extended well beyond suggestions or completion of isolated code fragments.

- Researched the Challenge rules, Apple interface guidance, display scaling and web units. Reviewed the student's existing design history and compared proposed interactions.
- Created the Xcode project, SwiftUI and AppKit views, drawing and interaction code, screen and image input, pixel analysis, reference comparisons, unit conversions, precision controls, calibration, storage, privacy choices and exports.
- Chose the detailed algorithms, thresholds, shortcuts, layouts and implementation of the interactions. Implemented the compact meter, its shared state with the expanded window, and the live magnifier on a frozen screen. Drew the layered vector app icon and created the landscape artwork and spacing example in code.
- Wrote tests and local verification tools. Built the project, exercised interactions, ran native window and image checks, analyzed rendered Toss fixtures, corrected bugs and packaged the review copy.
- For the local Build 9 branch, implemented the language picker, translated the interface and practice artwork, and checked the effect of switching languages on editing, calibration, file contents and measurement results. The English Build 8 archive is separate.
- For Build 10, implemented the screen streams, transparent measurement panels, floating-window behavior, live zoom and comparison controls, permission handling and tests. Codex chose the specific zoom stops and key bindings for magnification, the grouping behavior of a plain drag and the click tolerances.
- For Build 11, Codex chose and implemented the single-window picker, live sample, optional global shortcut, frame hold, keyboard adjustments, pointer loupe, dense label layout, page zoom, visible-stroke detection, save previews and group selection. Codex also built the test windows, generated the synthetic samples and conducted the local pointer and keyboard trials. The student confirmed screen access on their Mac.
- For Build 12, Codex implemented launch and file-open behavior, two-click projection and snapping, Shift on either click, the click-through overlay, the revised compact window and tests. Codex chose Control-Option-L for the switch and kept Escape local to Pica so other apps retain keyboard control. It also wrote the test fixtures and measured the displays and window behavior described in the local notes.
- Codex also chose the shape checks for detached accents, exact-image reuse within a display session, label and leader placement in review, and Shift-Z to frame all lines on the current image.
- For Build 13, Codex implemented the new mouse behavior, meter and status icon, in-memory group compression, marked-screen renderer, private library, export and editing workflow. Codex designed the nonactivating panel, the temporary popup preview and the three-second freeze option. Codex wrote the checks using controlled windows and Toss samples.
- For Build 14, Codex diagnosed the forced axis lock, chose the alignment tolerances, implemented diagonal previews and updated both languages. Codex tested clicks, drags, snapping and reopening a saved group.
- For Build 15, Codex reviewed the permission interaction in Still, implemented a draggable app icon and a panel beside System Settings, and tested the file URL, panel placement and focus behavior. Codex also diagnosed labels obscuring strokes in large groups, revised collision detection and optimized drawing, comparison and hit testing.
- For Build 16, Codex designed and implemented the contour drawing, local contrast checks, loupe rim marks and E toggle. Codex implemented Command-M, added the context menu for earlier lines, and wrote the window, coordinate, image and shortcut tests.
- For Build 17, Codex rendered the comparison, applied the dynamic macOS system blue to window outlines and added a regression test for appearance changes, placement and width.
- For Build 18, Codex removed full-window tracing, implemented the single edge hint, filtered low-contrast texture and tested positioning, colors, measurements and image output. Codex wired up the meter buttons and global shortcuts, rewrote their help in both languages and tested the controls in isolated app windows.
- For Build 19, Codex chose a 48-point limit for the hint, implemented the angle calculation and label placement, and updated the help. Codex chose the interior angle for connected lines and the smaller angle for crossings. The tests cover preview, editing, precision, references and saved marks.
- For Build 20, Codex implemented the inclination readout and dashed horizontal guide, retained two-line angles for a pinned reference, and tested the geometry and rendering.
- In a follow-up review of Build 20, Codex reproduced and fixed six issues with angle selection, boundary labels, PNG exports and saving custom scales. Codex wrote the six regression tests, generated a practice file and checked compatibility with existing measurement sets.
- For Build 21, Codex chose Command-J for joining a line at its endpoint, implemented both shortcuts and meter actions, updated both languages and tested the starting coordinates and menu behavior. During release review Codex also fixed offscreen starting points, clicks on earlier labels, interrupted drafts and missing meter actions in web units.
- Drafted the app copy, help, documentation, companion exercises, design notes, project background based on the student's description and this disclosure. No application essay is included.

The macOS app performs its calculations locally. It does not call an AI model or remote service at runtime.

## Design background and assets

The student's earlier work provided motivation and test cases. The original window measurements, screenshots, version tree and external projects are outside this app. The example uses an original album list with two distinct insets. The albums are illustrative. No photo library, web page, third-party font, song or downloaded artwork is required. SwiftUI uses system fonts, controls and SF Symbols through Apple's APIs. The icon uses separate project-owned SVG drawings and the system icon pipeline.

- The student's [Toss interface manual](https://github.com/ashzene/Toss/blob/733399326fc6e02d28fd4bb4704994793a514f61/docs/ui-guidelines.md#L81) defines distances to visible glyphs, controls and separator endpoints. [Spec 145](https://github.com/ashzene/Toss/commit/52b4b645fdacf9c498acd8f96b47e45f19cb4b34), [Spec 153](https://github.com/ashzene/Toss/commit/a2fb381765ef23c8e62ee7ac884a98908358448e) and the [guideline version tree through Spec 156](https://github.com/ashzene/Toss/blob/733399326fc6e02d28fd4bb4704994793a514f61/docs/drawings/Guidelines%20Worktree.pdf) document changes in how that spacing was defined.
- The local Pin source at revision `22e728b`, `Sources/Pin/StatusPopover.swift`, lines 114–115, sets horizontal and vertical padding. A declared padding by itself cannot establish the visible distance from a window edge to a glyph.
- The separate local dimension check used Toss for iPhone+iPad, build 230, revision `737ee08`. The app has no dependency on that project.
- The local Still project, Sources/Still/AccessSetup.swift, served as a reference for the drag interaction and placement of the temporary panel. Pica uses AppKit and its own localized views. No Still assets or libraries are bundled.
- Apple's [Digital Color Meter guide](https://support.apple.com/guide/digital-color-meter/welcome/mac) and [Human Interface Guidelines for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos) informed the inspection workflow and use of native controls.

## Before any application

The [2027 terms](https://developer.apple.com/swift-student-challenge/policy/) allow fully disclosed assistance with specific tasks. They also require individual creation, significant personal contribution, technical understanding and personally written responses. A disclosure alone cannot establish eligibility. The student should retain evidence of their own design, implementation, testing and problem solving, update this record for any later changes, and prepare every required response in their own words. Apple makes eligibility decisions.
