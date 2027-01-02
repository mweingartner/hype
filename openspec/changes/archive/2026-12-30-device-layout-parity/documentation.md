---
type: guide
title: Designing a stack for multiple devices
description: Choose a design size, compare layouts and test the same card in Device Hub or Simulator.
updated: 2026-12-30
---

# Designing a stack for multiple devices

## Purpose

A stack has one authored canvas. Each device has a screen and a smaller safe area for content. Choose the device you design on first, then check how the same card fits elsewhere. Hype saves the design, the supported platforms and the layout policy. It keeps window size, preview device, rotation and zoom local to the editor.

## Value

You can check whether a phone can reach every button in an existing desktop stack without moving the original parts. You can also start with the usable size of a particular phone or tablet. Preview, export and layout validation use the same geometry.

## Scope

The editor supports Mac, iPhone, iPad and Apple TV. Custom starts with a Mac canvas and lets you add other targets. Mac-only setup uses Fixed. iPhone and iPad presets describe full-screen windows in points. An actual window can differ when system bars, display settings or multitasking change its usable area.

Preview shows the current card without running handlers, playing media or loading web content. Live media, web, map, document and 3D views have placeholders. Platform-native controls, system bars and focus feedback can look different. Test interaction in the generated app. Standalone export reports parts without an adapter, including some controls that work inside Hype for Mac.

## Functional details

| Layout | What happens inside the safe area | Check for |
| --- | --- | --- |
| Fixed | Keep the authored positions and sizes from the top left. | Content clipped on smaller screens |
| Fit | Scale both axes by the same amount and center the card. | Smaller text and touch targets, blank margins |
| Stretch | Scale width and height independently. | Circles becoming ovals and artwork changing proportions |
| Adaptive | Preserve sizes where possible, enforce minimum interaction sizes when space permits and move parts according to their relative positions. | Nearby controls overlapping on narrow screens |

Adaptive keeps a centered part centered and a part touching an edge on that edge. Full-width or full-height parts span the corresponding axis. Explicit constraints apply last in points. A button pinned 20 points from the right and 16 from the bottom keeps those margins under all four policies. Opposing pins can override a control’s size.

The zoom menu changes only the editor view. **Fit** in that menu shrinks a large canvas to the available space. **100%** gives one canvas point per window point and scrolls as needed. **Fit** in Stack Settings changes the exported layout.

Older stacks keep their dimensions and stored policy. The [version 3 migration](../../../../docs/SQLiteStackStorageDesign.md) runs on a temporary copy. Saving writes the new document version, so keep a copy if you need to open the document in older Hype builds.

## Usage

1. Choose **File → New**, select the primary device, then pick a model and orientation. The dashed outline shows the safe area. An iPhone 17 in portrait has a 402 × 874 screen and a 402 × 778 design canvas. The miniature on an empty stack is illustrative.
2. Select any additional platforms under **Also support**. Choose a layout and click **Create Stack**. Adding targets changes the set of available object tools.
3. For an existing stack, choose **View → Stack Settings**. Leave **Keep Current Size** selected to change targets without resizing. **Resize Canvas** leaves parts in place. **Resize and Fit Parts** scales and centers parts and text across cards. Paint and canvas pin distances stay unchanged. Apply records one edit. Cancel discards the draft.
4. Choose **Preview**, select a supported device, then use **Rotate** for a phone or tablet. Click the warning triangle to see the affected parts. Choose **Edit** to return to the canvas.
5. Choose **View → Test Stack in Simulator**. Confirm the simulator name and choose **Launch**. Hype prefers a matching installed model. The iPhone app requests the selected orientation. On iPad, use **Rotate** in Device Hub or Simulator to match the preview. Test the controls and navigate between cards.
6. Choose **View → Export Runtime Packages**. Review layout warnings before continuing. Fix unsupported parts before export. Successful exports appear in Finder. Each package includes an Xcode project, local sources and a copy of the stack.

![New Stack with an iPhone selected](../../../../docs/images/device-layout/new-stack.png)

![Stack Settings retaining the original design size](../../../../docs/images/device-layout/settings.png)

## Compare the same card in landscape

Here is an 800 × 600 card on an iPhone 17. The orange stripe belongs to the background. **Save changes** has right and bottom pins. The preview shows the same card state as the app after its startup scripts.

| Layout | Hype preview | Simulator |
| --- | --- | --- |
| Fixed | ![Fixed preview](../../../../docs/images/device-layout/fixed-preview.png) | ![Fixed in Simulator](../../../../docs/images/device-layout/fixed-simulator.png) |
| Fit | ![Fit preview](../../../../docs/images/device-layout/fit-preview.png) | ![Fit in Simulator](../../../../docs/images/device-layout/fit-simulator.png) |
| Stretch | ![Stretch preview](../../../../docs/images/device-layout/stretch-preview.png) | ![Stretch in Simulator](../../../../docs/images/device-layout/stretch-simulator.png) |
| Adaptive | ![Adaptive preview](../../../../docs/images/device-layout/adaptive-preview.png) | ![Adaptive in Simulator](../../../../docs/images/device-layout/adaptive-simulator.png) |

In Fixed the stripe clips at the right safe edge. Fit preserves the square but makes both buttons smaller. Stretch flattens the square. Adaptive keeps the buttons large, so **Ready** overlaps the square by 4 pt in this short window. Both views show that overlap. Move the button or pin it below the artwork if it needs a gap. Layout warnings check spacing between interactive controls. Check decorative layers visually.
