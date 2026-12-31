# Device layout and deployment

## Why
Target settings currently mix source dimensions with runtime presentation. Preview and export can disagree, and generated Apple projects fail to compile.

## What changes
Restore generated projects and lifecycle events. Resolve device geometry consistently without writing viewport changes into saved parts. Separate new stack setup from existing stack resizing. Provide zoom, orientation, target-aware menus and visible validation.

## Impact
Capability added in device-layout. Affects HypeCore, the Mac editor, the generated shells and their tests. Retain existing document geometry, identifiers, scripts and explicit constraints.
