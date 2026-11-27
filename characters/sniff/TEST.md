# Sniff: scripted tests with expected values

Run from the game folder (Godot 4.7.2 on PATH). Every hit, status and Sniff event is printed (`[dmg]`, `[status]`,
`[sniff]`, `[itemtest]` lines). All runs use `--level=11` (Q/W/E rank 5, R rank 3, no items) against the default
enemy Sir Bonk. `Apply Sniff.bat` runs all of them and saves the output in `sniff-test.log`.
**All numbers below come from running these exact commands in Godot 4.7.2 headless** on the package's branch.

Sniff at level 11 with no picks: HP **1532**, mana **771**, AD **76.9**, AP **18** (from the default rune page),
AS **0.71**, armor **65.1**, MR **41.4**, move speed **328**, range **450**. Level 11 already gives **3 stacks**
(levels 3, 6, 9): the first line of every run is `[sniff] ... gains 3 stack(s) (level 11): 3/9`.
Sir Bonk: armor 58.3 (physical x 0.632), MR 38.8 (magic x 0.720), HP 1620.
The small `magic proc` hits (about 65 and 34) that show up a moment after Sniff's first damage come from the default
runes, not from Sniff.

The Red / Black runs set the nine picks directly with `counter:` steps (the `RED` / `BLACK` prefix below):
```
RED   = counter:sniff_stacks=9,counter:sniff_picks=9,counter:sniff_c1=1,counter:sniff_c2=1,counter:sniff_c3=1,counter:sniff_c4=1,counter:sniff_c5=1,counter:sniff_c6=1,counter:sniff_c7=1,counter:sniff_c8=1,counter:sniff_c9=1,counter:sniff_color=1
BLACK = counter:sniff_stacks=9,counter:sniff_picks=9,counter:sniff_c1=2,counter:sniff_c2=2,counter:sniff_c3=2,counter:sniff_c4=2,counter:sniff_c5=2,counter:sniff_c6=2,counter:sniff_c7=2,counter:sniff_c8=2,counter:sniff_c9=2,counter:sniff_color=2,counter:sniff_echarges=3
```
(`run-sniff-tests.ps1` next to this package writes them out in full.)

## 1. Base abilities

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=sniff --level=11 ^
  --steps=stats,cast:q,far:1200,cast:q,back,cast:w,cast:e,pos,back,cast:r,stats
```
| step | expected |
|---|---|
| first `cast:q` | **213.5** magic `aoe ab:q` (290 + 35% AP = 296.3 before MR) |
| second `cast:q` (B 1200 away) | no damage: the projectile hits nothing and does **not** burst |
| `cast:w` | after the 1.4 s circle: **112.6** magic, `slow 1.50s 0.5` |
| `cast:e`, `pos` | Sniff dashed **375** (A x 900 -> **1275**) |
| `cast:r` | **149.3** magic, `mark:sniff_r_mark 60.00s` |

## 2. Picks in base, takedown + R mark stacks, Black 4 gold

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=sniff --level=11 ^
  --steps=kit,cmdarg:sniff_pick=red,home,cmdarg:sniff_pick=red,cmdarg:sniff_pick=black,cmdarg:sniff_pick=red,cmdarg:sniff_pick=red,kit,back,cast:r,kill,kit,home,cmdarg:sniff_pick=black,stats
```
| step | expected |
|---|---|
| first `kit` | `sniff_stacks 3`, badge p **3** |
| `cmdarg:sniff_pick=red` before `home` | nothing happens (only in base) |
| picks in base | `picks Red 1`, `picks Black 2`, `picks Red 3`; the fourth pick is refused (only 3 stacks) |
| `cast:r` | **151.4** magic, then `first-hit bonus 5%` **3.5** magic (Red 3) |
| `kill` | `gains 1 stack(s) (takedown): 4/9` **and** `gains 1 stack(s) (marked champion died): 5/9` |
| `cmdarg:sniff_pick=black` | `picks Black 4`; gold **600** (500 + 300 kill - 200 debt) |
| `stats` | HP **1432** (Black 2), move speed **343** (Red 1), mpen **0.05** |

## 3. Red: R starts charge stacks, attacks, Ignition, stacks run out

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=sniff --level=11 ^
  --steps=RED,wait:6,stats,far:300,cast_now:r,wait:0.6,stats,attack:2,wait:0.5,cast:q,wait:2,stats,wait:6,stats
```
| step | expected |
|---|---|
| first `stats` (all Red, out of combat) | mana **571/571**, AS **0.87**, MS **507** (Red 9 +50% out of combat), crit dmg **2.00**, range **420** |
| `cast_now:r` | `charge +2 -> 2` at once; after the dash **149.5** magic, `charge +4 -> 6`, `first-hit bonus 15%` **10.6**, `red bonus` **74.7** magic + **10.0** physical |
| second `stats` | AD **83.9**, AP **19.6**, AS **0.98**, MS **435** (in combat now) |
| `attack:2` | 2 attacks (**53.0**, **53.7**), each `charge +1` and `first-hit bonus 15%` (~9.8) |
| `cast:q` | **217.0** magic, `charge +4 -> 12`, bonus **11.5**, `reveal 3.00s`, then burn ticks **11.4** every 0.5 s for 3 s |
| third `stats` | AD **90.8**, AS **1.09**; after `wait:6`: `charge stacks lost`, AD back to **76.9**, AS **0.87** |

## 4. Red: Discharge chain and Pierce Mind Veil

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=sniff --level=11 ^
  --steps=RED,minion,cast:w,back,far:500,cast:e,pos
```
| step | expected |
|---|---|
| `cast:w` | 0.8 s later `Discharge strikes 2`: Sir Bonk **202.3** and the minion **280.8** magic, both `stun 0.50s` |
| `cast:e` (B 500 away) | `strike 1`, `strike 2`, `strike 3` on Sir Bonk, **76.1** physical `onhit` each; only the first gets the first-hit bonus |

## 5. Black: dagger + root, Darkness end burst, Bane, Umbris charges

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=sniff --level=11 ^
  --steps=BLACK,stats,attack:2.2,wait:0.5,far:1700,cast:q,far:600,cast:w,try:e,try:e,wait:2.1,try:e,wait:2.1,try:e,kit
```
| step | expected |
|---|---|
| `stats` | HP **1432**, AD **91.3**, AP **29.4**, armor **40.1**, MR **16.4**, mpen **0.05**, omnivamp **0.10**, range **600** |
| `attack:2.2` (B 150 away) | dagger hits **70.2** (x 1.218 at level 11); the second one: `Sir Bonk gets root 1.00s`; B is slowed **10%** (`slow:sniff_slow`) |
| `cast:q` (B 1700 away) | nothing hit, but the burst at the end of its range (1425 + 390) still hits: **224.2** magic |
| `cast:w` | 14 ticks of about **3.3** magic over the 1.4 s, `silence` from 0.25 s after the circle appears until the pop, then **117.1** magic + `stun 0.75s` |
| `try:e` x4 | blink 1 (**94.1**, `charges left 2`), refused 2 s gap (`cooldown 1.77 -> false`), blink 2, blink 3 (`charges left 0`) |
| `kit` | `sniff_echarges 0`, badge e **0** |

## 6. Black: kill line, Assassinate, invisibility

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=sniff --level=11 ^
  --steps=BLACK,ehp:0.38,bar_mark,far:700,cast_now:r,wait:0.4,stats,wait:0.5,cast:e,stats,cast_now:q,wait:0.4,stats
```
| step | expected |
|---|---|
| `bar_mark` | `bar_mark on B: 569.0` (the kill line Sniff sees on Sir Bonk's bar; it ignores rune bonuses) |
| `cast_now:r` (B at 38%) | `Assassinate ... 614.6 physical + 24.9 magic before resists` (363 + 14.7, both x 1.75 at full bonus), then **170.2** magic around him |
| `stats` | `stealth:sniff_stealth(6.8s)` (7 s at rank 3), `buff:sniff_r_ms`, MS **545** |
| `cast:e` | blink, **97.6**; R then E = two different hits: `root 1.00s`; still invisible (E doesn't break it) |
| `cast_now:q` + `stats` | stealth **gone** (Q breaks it) |

## 7. First item: +20% stats and healing

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=sniff --level=11 ^
  --steps=buy:goredrinker,wait:0.5,stats,hp:0.5,item:0,stats
```
| step | expected |
|---|---|
| `buy` | `[sniff] first item: goredrinker (+20% stats)` |
| `stats` | HP **2012** (1532 + 400 x 1.2), AH **34** (10 + 20 x 1.2) |
| `item:0` | Thirsting Slash heals **132.7** (20% AD + 8% missing HP, x 1.2) |

## Bots
`godot --headless --path . -- --auto=practice --map=two_lanes --bots_blue=2 --bots_red=3 --bot_char=sniff --char=sniff --autopilot --speed=6 --aitest=watch --every=60`
ran 27 game minutes with no script errors; bots pick in base (alternating Red / Black by player) and turn Red or Black at 9.
