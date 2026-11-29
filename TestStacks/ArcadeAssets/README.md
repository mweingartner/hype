# Arcade sample art

Generated art for the arcade sample stacks (`LanternMaze.hype`,
`GearworksClimb.hype`, `Skyshield.hype`). Each file is `<asset name>.png`
(or `<sheet>_<index>.png` for single tiles of a tile sheet), produced with
Hype's own tools — `generate_sprite_asset` (OpenAI images, transparent
background) and `render_3d_model_to_sprite` (Meshy model → sprites).

List what to generate (file name + prompt):

    swift run HypePacmanTestbedBuilder --art-manifest

Rebuild the stacks from this folder (missing files fall back to the
built-in procedural art):

    swift run HypePacmanTestbedBuilder --arcade TestStacks --assets TestStacks/ArcadeAssets
