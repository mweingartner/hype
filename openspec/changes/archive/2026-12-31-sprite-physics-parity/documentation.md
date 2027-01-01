---
type: guide
title: Designing a stack for multiple devices
description: Choose a design size, run an interactive device preview and compare it with Simulator.
updated: 2026-12-31
---

# Designing a stack for multiple devices

## Purpose

A stack has one authored canvas. Each device has a screen and a smaller safe area for content. Choose the device you design on first, then check how the same card fits elsewhere. Hype saves the design, the supported platforms and the layout policy. It keeps window size, preview device, rotation and zoom local to the editor.

## Value

You can check whether a phone can reach every button in an existing desktop stack without moving the original parts. You can also start with the usable size of a particular phone or tablet. Preview, export and layout validation use the same geometry.

## Scope

The editor supports Mac, iPhone, iPad and Apple TV. Custom starts with a Mac canvas and lets you add other targets. Mac-only setup uses Fixed. iPhone and iPad presets describe full-screen windows in points. An actual window can differ when system bars, display settings or multitasking change its usable area.

Preview opens on the current card without running handlers, playing media or loading web content. Live media, web, map, document and 3D views have placeholders. Platform-native controls, system bars and focus feedback can look different. Choose **Run** to try the card locally. Confirm device-specific behavior in the generated app. Standalone export reports parts without an adapter, including some controls that work inside Hype for Mac.

## Functional details

| Layout | What happens inside the safe area | Check for |
| --- | --- | --- |
| Fixed | Keep the authored positions and sizes from the top left. | Content clipped on smaller screens |
| Fit | Scale both axes by the same amount and center the card. | Smaller text and touch targets, blank margins |
| Stretch | Scale width and height independently. | Circles becoming ovals and artwork changing proportions |
| Adaptive | Use available space to separate controls. Narrow them or wrap a crowded row when needed. | Long labels, tight spacing and conflicting pins |

Adaptive starts with the relative position of each control and drawing. When a control would cover a previously separate part, Adaptive uses free space along the row or column first. It can reduce gaps and share a size reduction among flexible controls down to the platform’s minimum tap size. A regular row of equal buttons can wrap to another line. Rotate back to restore the original layout.

A button pinned 20 points from the right and 16 from the bottom keeps those margins under all four policies. Opposing pins can override a control’s size. If the pins or minimum sizes leave too little space, click the warning triangle to see which parts still overlap. Adjust a pin or move the parts in Edit. Adaptive skips hidden parts and treats objects that already overlap in the design as intentional layers.

The zoom menu changes only the editor view. **Fit** in that menu shrinks a large canvas to the available space. **100%** gives one canvas point per window point and scrolls as needed. **Fit** in Stack Settings changes the exported layout.

Older stacks keep their dimensions and stored policy. The [version 3 migration](../../../../docs/SQLiteStackStorageDesign.md) runs on a temporary copy. Saving writes the new document version, so keep a copy if you need to open the document in older Hype builds.

## Usage

1. Choose **File → New**, select the primary device, then pick a model and orientation. The dashed outline shows the safe area. An iPhone 17 in portrait has a 402 × 874 screen and a 402 × 778 design canvas. The miniature on an empty stack is illustrative.
2. Select any additional platforms under **Also support**. Choose a layout and click **Create Stack**. Adding targets changes the set of available object tools.
3. For an existing stack, choose **View → Stack Settings**. Leave **Keep Current Size** selected to change targets without resizing. **Resize Canvas** leaves parts in place. **Resize and Fit Parts** scales and centers parts and text across cards. Paint and canvas pin distances stay unchanged. Apply records one edit. Cancel discards the draft.
4. Choose **Preview**, select a supported device, then use **Rotate** for a phone or tablet. Click the warning triangle to see the affected parts. Choose **Edit** to return to the canvas.
5. Choose **Run** beside **Edit** to play a temporary copy. Try a button, type in a field or use the card arrows. Choose **Stop** to return to the original card. You can also choose **Edit** to stop and leave Preview.
6. Choose **View → Test Stack in Simulator**. Confirm the simulator name and choose **Launch**. Hype prefers a matching installed model. The iPhone app requests the selected orientation. On iPad, use **Rotate** in Device Hub or Simulator to match the preview. Test the controls and navigate between cards.
7. Choose **View → Export Runtime Packages**. Review layout warnings before continuing. Fix unsupported parts before export. Successful exports appear in Finder. Each package includes an Xcode project, local sources and a copy of the stack.

![New Stack with an iPhone selected](../../../../docs/images/device-layout/new-stack.png)

![Stack Settings retaining the original design size](../../../../docs/images/device-layout/settings.png)

## Check a drawing and a long field

On a copy of the stack, choose **Adaptive** in Stack Settings and keep the original canvas size. Compare portrait and landscape in Preview. A drawing made of nearby shapes should keep its proportions when you rotate. Controls beside it still have their own tap areas.

| Previous Adaptive preview | Updated Adaptive preview |
| --- | --- |
| ![Landscape phone preview with the shutter hidden behind the camera body and its stripe misplaced](../../../../docs/images/device-layout/camera-before.png) | ![The same eleven shapes keep the shutter above the camera body and the stripe through its lens](../../../../docs/images/device-layout/camera-after.png) |

In this example the shutter disappeared behind the camera body on a short screen. Adaptive now scales all eleven shapes together. **Take photo** stays 160 × 48 points.

Hype looks for visible shapes in the same layer and group, including shapes with no group. On iPhone and iPad the rectangles can touch, overlap or be up to 12 points apart along each axis. Hype fits each connected drawing to the smaller safe area and keeps its original size when there is room. It leaves full-width or full-height shapes, pinned or linked parts and drawings whose bounds intersect controls to individual layout. To keep neighboring decorations independent, assign them to separate groups. Inference is bounded on very dense cards. It never creates saved groups.

A wide, read-only paragraph can use extra height on a tall phone. If wrapped text still overflows, Preview shows the start. Run the stack and swipe inside the field to read the rest. An editable multiline field shows its resting text in Preview. Secure values stay masked. A piano keyboard shows its keys silently, while a map keeps a placeholder until you run the stack.

## Run a local preview

When you open an editable stack with sprite areas, Hype starts in **Select**. This keeps the desktop canvas from running the scene while you prepare a preview. Choose **Preview** and then **Run** to try the stack on a temporary copy. The usual desktop **Browse** tool remains available.

Run uses your latest edits and starts with fresh script variables. It sends the opening messages for the stack and the card you were viewing. A script can take you to a different card. The standalone app starts at the first card, so select that card before Run when comparing startup. Rotate, zoom and switch devices during playback without starting over.

Run activates scripts and media. Only run stacks you trust. Network permission prompts still apply. Stop discards changes to the working copy, but cannot undo an external action that already finished. If a script fails, read the message in the preview, choose **Stop**, then **Edit** to fix the handler. A subsequent Run starts fresh.

## Preview and run a sprite area

Keep the sprite area on the card for iPhone and iPad. Preview draws the active scene's saved nodes and embedded textures. With **Aspect Fit**, a wide scene stays centered inside a tall area. Its background fills the margins. A transparent area lets the card show through.

1. Select the phone or tablet under **Preview Device**. Check the saved frame, rotate and check the area again. A shape at the edge can be clipped by the scene itself.
2. Choose **Run**. A load handler can add or move sprites before you see the first frame. A frame handler can keep moving them. Click a sprite or drag across the area. Clicks and touches use scene coordinates measured from the top left.
3. Rotate and try the same control. The scene keeps its state. **Stop** restores the idle view with the saved nodes.
4. Choose **Test Stack in Simulator** to compare the same device and orientation. Watch how far a sprite moves over several seconds. The preview and Simulator start independently, so they may show different positions at first.

Standalone Mac and Apple TV export still flag sprite areas as unsupported.

### Play a keyboard game

Choose **Run** and select the controller icon at the lower right of the sprite
area. The arrows, Space and P send the same keys as a keyboard. Hold an arrow
for continuous input. Tap Space to start or jump if the script assigns it
that role. P pauses only games that handle it. The chevron hides the controls.

In landscape the controls can sit beside the playfield. When there is no room
beside it, expanding the controls can reduce the playfield to leave a row
underneath. Hide the controls to regain that space. The scene keeps its
coordinates, current score and moving sprites. The idle preview shows the
saved layout without the controls.

Check the same action in each player. Try collecting a pickup while another
sprite is moving. The pickup should disappear once and the moving sprite
should keep its heading unless a collision or script changes it. For games
with random positions, compare timers, scores and movement over the same
interval. A screenshot taken just after launch can catch a different frame.

### Sprite speed

Browse on Mac, Run in the preview and playback on iPhone and iPad target 60
`frameUpdate` calls per active second. Keep your existing scripts. A sprite
that moves one scene unit per call travels 60 units per second. A handler that
uses `dt` receives 1/60 second per call. Rebuild older exported apps to include
the updated player.

At 30 redraws per second you’ll usually see two steps together. On a 120 Hz
display you may see the same position twice. A counter inside `frameUpdate`
counts script steps. SpriteKit’s FPS overlay counts redraws.

Hype can catch up by eight steps after a short delay. Pausing a scene or
suspending playback for half a second or more resets the clock. Long-running
handlers can still slow motion. For a stopwatch, use `the milliseconds`.
Native actions and physics keep their usual SpriteKit timing.

## Compare the same card in landscape

Here is an 800 × 600 card on an iPhone 17. The orange stripe belongs to the background. **Save changes** has right and bottom pins. The preview shows the same card state as the app after its startup scripts.

| Layout | Hype preview | Simulator |
| --- | --- | --- |
| Fixed | ![Fixed preview](../../../../docs/images/device-layout/fixed-preview.png) | ![Fixed in Simulator](../../../../docs/images/device-layout/fixed-simulator.png) |
| Fit | ![Fit preview](../../../../docs/images/device-layout/fit-preview.png) | ![Fit in Simulator](../../../../docs/images/device-layout/fit-simulator.png) |
| Stretch | ![Stretch preview](../../../../docs/images/device-layout/stretch-preview.png) | ![Stretch in Simulator](../../../../docs/images/device-layout/stretch-simulator.png) |
| Adaptive | ![Adaptive preview](../../../../docs/images/device-layout/adaptive-preview.png) | ![Adaptive in Simulator](../../../../docs/images/device-layout/adaptive-simulator.png) |

In Fixed the stripe clips at the right safe edge. Fit preserves the square but makes both buttons smaller. Stretch flattens the square. Adaptive keeps **Ready** at 220 × 60 pt with a 12 pt gap below the square. The stripe still passes behind the square and **Save changes** keeps its two margins.

## Try a crowded toolbar

On this iPhone 17, **Back**, **Pause** and **Next** share the available width. The ten numbered buttons wrap into two rows of five. Each numbered button stays 64 × 50 pt. The **Save** button keeps its corner pins.

| Hype preview | Simulator |
| --- | --- |
| ![Adaptive toolbar preview](../../../../docs/images/device-layout/actions-preview.png) | ![Adaptive toolbar in Simulator](../../../../docs/images/device-layout/actions-simulator.png) |
