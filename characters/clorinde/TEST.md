# Testing Clorinde

```
godot --headless --path . res://tests/clorinde_rework.tscn
```
runs her scripted checks (rank 5 abilities on a level 1 Clorinde against training dummies) and prints
`[clorinde_rework] PASS`. Add ` -- --models` to run them with her drawn from her 3D model (`Play.bat --models`
in the game). What it checks, with the numbers in `character.json`:

| | Expected |
|---|---|
| **Q - Dark-Shattering Flame** | 0.14 s wind-up, then 65/100/135/170/205 + 75% AD physical and a 0.35 s stun in a 300 long, 60 degree cone. An enemy 33 degrees off the aim or 400 away is untouched. Only the flash is drawn: no cone, no outline. |
| **W - Surging Blade** | 0.2 s wind-up; the crescent starts 46 ahead of her, flies 700 and passes through enemies: 60/90/120/150/180 + 80% AD + 30% AP, 30% fading slow. Physical, or magic once 30% AP is more than 80% AD. |
| **Nightvigil Shade** | A hit with W: her next 3 basic attacks within 5 s (sword or pistol) each add 15/22/29/36/43 + 30% AD + 15% AP, 0.12 s after the attack lands. Gone after the third. |
| **E - Hunter's Vigil** | 0.2 s draw, then Night Vigil for 8 s; pistol shots reach 450. E becomes Impale the Night. |
| **Impale the Night** | 0.12 s wind-up, lunge at 1500 speed, 0.12 s end lag (0.16 s at full Bond), 0.8 s between lunges. No Bond: 220 far, 50%. Some Bond: 300 far, 70%, heals. Full Bond (Pact): 340 far, three cuts of 60% 0.12 s apart, its own animation. Base 10/20/30/40/50 + the higher of 45% AD or 70% AP. |
| Feel | The attack order from before the lunge (and before R) is kept; a key pressed in mid-lunge is cast when the end lag is over. |
| **R - Last Lightfall** | 10 shots, all landed within 0.55 s; busy for 0.55 s, invulnerable for 0.6 s. |
| Sprite | Sockets `muzzle`, `sword_tip`, `sword_base`; sword clips carry blade paths for their trails; the Pact trail is crimson. Q's flash is on the muzzle of the cast's hit frame; pistol shots and R's shots start at the muzzle; W's release effect is given the blade. |
| Lunge | At 11 angles her blade lies on the dash's line (within 0.5 degrees) with the streak ending in her hand; a hit that only grazes is still drawn along the dash. Sheets: the picture is turned. Model: she turns herself and stays upright. |
| Model (`--models`) | Every clip has an animation with the same frames; sockets follow her to any facing (within 0.5 px of the rendered directions); her pistol arm points along the shot at any angle; a new clip is blended in over 0.1 s, Last Lightfall's flickers snap. |
| Looks | No generic cast ring on her casts and no burst of lightning when E draws the pistol; W's crescent flies with no glow or trail and her cut leaves no sword trail; pistol shots wind up without a ring, fly as her tracer (so do R's) and strike with a small impact along the shot, which runs on through when they pierce. |
| Sounds | Every `sound` effect names a file in `sfx/` that loads, and every file there is used. |

The item test harness logs every hit, heal, status and Bond of Life change of a combo:
```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=clorinde --level=11
    --steps=cast:q,wait:1,cast:w,attack:2.5,behind,cast:e,attack:2,cast:e,wait:1.2,cast:r,wait:1.2,stats
```

## Looking at her
With a window (not `--headless`):
```
godot --path . --fixed-fps 60 -- --auto=practice --map=arena --char=clorinde --selftest=clorinde_show --shot=C:/tmp/show
```
saves a burst of screenshots of every ability (`--show=q,w,shade,e,lunge,pact,r,run` picks stages; `--show_dir=90`
turns the whole scene, 0 = facing right, 90 = toward the camera; add `--models` for her 3D model). In them, or in
Practice on the Training Arena, check from several directions that:
- Q's star sits on the pistol's muzzle and the fan of light starts there; nothing outlines the hit area.
- W's crescent appears at the end of the cut, in front of the blade, and burns out at the end of its flight instead
  of vanishing; the Shade stands on the target's flank and its cut lands with its damage number.
- Every pistol shot and R's shots come out of the muzzle with one clean spike of light, fly as a thin crackling tracer
  and strike with a small, quick impact - nothing splatters, and nothing rings around her as she shoots.
- The lunge's streak starts where she stood and stays attached to her sword hand all the way; the Pact lunge is
  crimson and ends in three cuts; the ring where she lands is under her feet.
- Sword trails follow the blade (attacks, the lunge's landing) and freeze with her during hit-stop; W's crescent flies
  alone, with no trail behind it.
- Starting to run, stopping and turning are animated, and walking out of an ability fades into the run.

## Rebuilding her art and sounds
```
blender -b -P characters/clorinde/art/clorinde_render.py -- clips <out_dir> <clip,clip|all>     render frames
blender -b -P characters/clorinde/art/clorinde_render.py -- sockets <out_dir>                   weapon positions, all clips
python characters/clorinde/art/clorinde_sheets.py <out_dir> characters/clorinde                 pack sheets, sockets.json, sprite block
python characters/clorinde/art/clorinde_fx_sprites.py                                           the W crescent (fx/surging_blade.png)
python characters/clorinde/art/clorinde_sounds.py --report                                      sfx/*.wav
blender -b -P characters/clorinde/art/clorinde_gltf.py -- <full path to characters/clorinde>    model.glb, model.json
```
A changed mark (`hit`, `trail`, `aim` ...) needs only `sockets` and the packer; a changed pose needs the clip rendered
and the model exported again, so the sheets and the model keep showing the same animation.
Clips that were not rendered keep their sheets. To use other audio, replace a file in `sfx/` with one of the same name.
