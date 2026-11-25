# Ava, G. and engine additions for LeagueGatheringOfAether

This package adds two characters and the engine features they need to
https://github.com/finnunruh11-star/LeagueGatheringOfAether.

- **Ava, the Corrupted Summoner** (`characters/ava`): summoner with Jürgen and scarab summons,
  block/WEAPON stances, tether W, cone E with an outer edge, ally executions.
- **G.** (`characters/g`): bruiser with "Learning by Doing" stacks. At 50/100/150/200 stacks one
  ability gets empowered (click **UP** or press Alt + Q/W/E/R). Spinning R.
- Blender-rendered 8-direction sprites for both (plus Jürgen and scarab), with portraits.
- The engine systems both need. They are generic, so other characters can use them too.
  See `characters/MODDING.md` and `AI_NOTES.md`.

`BASE.txt` names the GitHub commit these changes were made on. `COMMITS.txt` lists the commits.

## What's in the zip

| File | Use |
|---|---|
| `changes.bundle` | All commits with their history (best for git users) |
| `changes.patch` | The same changes as one patch (binary sprites included) |
| `files/` | Every added or changed file, in the same folders as the game |
| `DELETED.txt` | Files the changes delete (if any) |
| `specs/` | The design notes the characters were built from (`Ava.txt`, `G.txt`) |
| `AI_NOTES.md` | What each engine change does and why. Hand it to an AI assistant if merging gets hard. |

## Adding it to the GitHub repo (maintainer)

Run these from the repo root, with a clean working tree.

**Option A: bundle (keeps history)**

```
git fetch path/to/changes.bundle main:aether-additions
git merge aether-additions
```

If `main` has moved on since `BASE.txt`, git merges as usual. Most conflicts are in
`scripts/units/unit.gd`, `champion.gd`, `content.gd`, `effects.gd` and `hud.gd`. In those files,
keep **both** sides: the additions are new branches and hooks, not rewrites.

**Option B: patch**

```
git apply --3way path/to/changes.patch
```

**Option C: no git**

Copy everything in `files/` over the game folder, then delete anything listed in `DELETED.txt`.
This is only safe if your copy is at the `BASE.txt` commit. Otherwise you overwrite newer changes
in the shared scripts. In that case use A or B, or give `AI_NOTES.md` to an AI assistant.

**After any option:**
1. Open the project once in Godot 4 (or run `godot --headless --path . --import`).
   Godot then rebuilds its class cache; new classes like `Kits`, `AvaKit` and `GKit` need this.
2. Check it:
   `godot --headless --path . -- --auto=practice --map=arena --selftest`
   This should list `ava` and `g` without `SCRIPT ERROR`. G.'s Q shows `cast=false` there, which
   is normal: the test stands out of range.

## Just playing it

If you only want to play exactly this version, use `CusOba-portable.zip` (made by `Share.bat`,
sent separately). Unzip it anywhere and double-click `Play.bat`. Godot is included.

## Remaking the sprites (optional)

Needs Blender 4.x or newer and Python with Pillow.

```
blender -b --factory-startup --python tools/ava_sprites/ava_blender.py -- %TEMP%\ava_render ava
blender -b --factory-startup --python tools/ava_sprites/ava_blender.py -- %TEMP%\ava_render jurgen
blender -b --factory-startup --python tools/ava_sprites/ava_blender.py -- %TEMP%\ava_render scarab
blender -b --factory-startup --python tools/ava_sprites/ava_blender.py -- %TEMP%\ava_render portrait
python tools/ava_sprites/pack.py
blender -b --factory-startup --python tools/g_sprites/g_blender.py -- %TEMP%\g_render g
blender -b --factory-startup --python tools/g_sprites/g_blender.py -- %TEMP%\g_render portrait
python tools/g_sprites/pack.py
```

You can add a comma list of animations to render only those (e.g. `g attack,spin`). After
packing, copy any changed `frame_width` / `frame_height` values the pack script prints into the
character's `character.json`.
