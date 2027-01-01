# Shared sprite execution

Preserve scene context and pending changes across nested handlers. Resolve keyed input per scene and support the samples’ asset changes and intersection tests. Reconcile the live scene by identity so unrelated HUD, spawn and contact changes leave velocities, actions and remaining bodies intact. Keep SpriteKit responsible for native integration. Use the existing scene clock and runtime queue. Compare fresh copies on desktop, in both preview orientations and in both orientations in iPhone and iPad Simulator. Exercise focused regression tests and the configured test and deployment scripts.

## Conditions for Builder

Keep scripts and assets unedited. Use local copies, maintain idle isolation and bound repeated work. Retain the normal provider, cancellation and navigation boundaries. Keep gameplay input local to the active surface, exclude text entry and avoid logging personal data. Do not add file access, remote assets, network or debug capabilities.
