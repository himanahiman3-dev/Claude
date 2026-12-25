BODYCAM SCRIPT OVERHAUL — NO EXTERNAL ASSETS

All changes are implemented in GDScript. No soldier models, weapon models, textures, shaders, audio clips, or other external assets need to be downloaded.

Updated scripts:
- game.gd: muted cinematic overcast lighting, Forward+ quality effects, TAA/MSAA quality tiers, built-in bodycam lens post-processing, procedural tracer visuals, throttled impact sounds, procedural wind ambience.
- player.gd: chest-mounted wide-angle bodycam camera, practical auto exposure, head-hit reaction.
- mats.gd: local 2K procedural ground/asphalt/concrete/brick/wood/metal/camouflage textures and normals. No folder scanning or file texture loading.
- soldier.gd: procedural special-forces and opposing faction bodies/equipment, third-person weapon sway and recoil.
- weapons.gd: AK, M4, shotgun and pistol built completely from script primitives. No FBX/GLB/GLTF loading.
- map_builder.gd: visual-only trims, glazing, interior floor detail, roof utilities, warehouse ribs/structure, car detailing, rubble and roadside barriers.
- bot.gd and team_ai.gd: suppression response, line-of-fire wall check, longer contact memory and safe contact validation.
- sfx.gd: synthesized weapon reports, mechanical reload cues, impact sounds, varied steps and seamless procedural wind loop.

INSTALL:
Copy the contents of this scripts/ folder into your project's res://scripts/ folder and replace same-named .gd files.

RENDERER NOTE:
For the full screen-space lighting and practical auto-exposure path, use Forward+ in Project Settings > Rendering > Renderer > Rendering Method. Godot's auto-exposure is not supported by Mobile or Compatibility renderers.

RESOLUTION:
The scripts keep 3D render scale at 1.0 on the highest quality setting. Actual output resolution remains controlled by the game's window/display settings; it does not force a resolution unsupported by the monitor.

LIMITATION:
This transfer repository contains scripts only. Compilation and runtime validation must still be performed in the full game project, which includes project.godot and scenes.