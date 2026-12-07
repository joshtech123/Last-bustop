# chr_player_m01 - first playable character (DRAFT for approval)
- `chr_player01.blend` - Blender 5.2.5 source (textures packed, rig, idle + walk actions)
- `chr_player01.glb` - web export (skinned, 2 animations: idle, walk)
- `renders/` - real Cycles renders from the .blend (01 front, 02 side, 03 back, 04a face, 04b clothing, 05 hero, 06 wireframe, 07 animation frames)
- Rebuild: see `tools/blender/` (needs bpy 5.2 module, Playwright Chromium, humanforge 0.9.0).
Known issues: ~26k triangles (budget 15k), foot contact in walk not clean, facial expression fixed, hair is painted not geometry, eyes slightly red.
