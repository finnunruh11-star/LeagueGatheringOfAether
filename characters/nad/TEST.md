# Nad: scripted tests with expected values

Run from the game folder (Godot 4.7 on PATH). Every hit and status is printed (`[dmg]`, `[status]`, `[itemtest]`
lines). All runs use `--level=11` (Q/W/E rank 5, R rank 3) on the Training Arena against the default enemy
Sir Bonk. **All numbers below come from running these exact commands in Godot 4.7.1 headless.** The default rune
page adds a few `magic proc` hits after Q and R (and the 18 AP / 10 ability haste below); they are not part of
the abilities.

Nad at level 11, no items: HP **1432**, mana **958**, AD **63.3**, AP **18.0** (runes), AS **0.71**, armor **58.9**,
MR **41.4**, move speed **330**, range **525**, ability haste **10**. Sir Bonk: HP 1620, armor 58.3, MR 38.8
(magic x 0.720).

Command pattern (`ITEMS` empty or a comma list, `STEPS` from the table):
```
godot --headless --path . -- --auto=practice --map=arena --itemtest=ITEMS --char=nad --level=11 --steps=STEPS
```

| # | items | steps | expected |
|---|---|---|---|
| 1 | - | `tp:1000/324,etp:1300/324,cast:q,pos` | Water into the arena's center wall: **60.2** magic, then the slam **251.1** physical (12% of 1620 x (1 + 58.3 / 200)); Bonk stops against the wall at **(1345, 324)** |
| 2 | - | `cast:q,pos` | In the open: only **60.2** magic, no slam; Bonk is pushed about 400 units (to x **1469**) |
| 3 | - | `cast_beyond:w=150,walls,cast:q,pos,wait:3,walls` | Wall at **(1200, 750)**, axis **(0, -1)**, size **(600, 60)**, **110** pathing cells; Water slams Bonk into it: **60.2** + **251.1**, Bonk stops at **(1135, 750)**; after 4 s `walls: 0` |
| 4 | - | `cast_beyond:w=0,pos` | The wall rises on Bonk: he is moved out to Nad's side, to **(983, 750)** |
| 5 | - | `far:500,cast_beyond:w=-250,attack:2,wait:0.3,cast:q,pos` | Wall between them: basic attacks hit through it (**40.0** physical each), Water too (**60.2** magic); Bonk is pushed away from the wall (x **1819**), no slam |
| 6 | - | `cast_beyond:w=150,move:400,pos` | Nad can't walk through her wall: she walks around its end, to about **(1179, 1103)** |
| 7 | - | `tp:450/450,etp:2750/450,cast_now:e,wait:0.4,estat,stats` | Stop from 2300 units: `stun 3.00s` on Bonk; E cooldown **108.6** (120 s with 10 haste) |
| 8 | - | `cast_now:q,wait:1,stats,cast_self:r,stats,enemy_cast:w,stats` | Q cooldown **6.2**, then R on herself: `buff:nad_r_haste` (+50% move speed, +80% attack speed, cooldown_mult 0.5), Q cooldown halved to **1.8**, R cooldown **216.7** (not halved); Bonk takes **260.0** magic, `stun 0.50s`, `slow 5.00s 0.3`, `buff:nad_r_shattered` (-40% attack speed, cooldown_mult 1.5); his W cast during it: cooldown **12.9** (9.6 x 1.5 - 1.5 s) |
| 9 | - | `ally,enemy_cast:q,cast_ally:r,stats,cast:r,stats` | R on the ally (Mender): she gets `buff:nad_r_haste`; Bonk takes **260.0** and his Q cooldown grows to **4.5**. R on Bonk himself: he gets `buff:nad_r_haste` instead, his Q cooldown is halved (**0.9**), no damage |
| 10 | `rabadons_deathcap,ludens_tempest,needlessly_large_rod` | `kill_minion,kill,stats,time:200,wait:3,stats` | Items at 90%: AP **342.7** ((18 + 0.9 x 260) x 1.36), mana **1498**, haste **28**, magic pen **9.9** (shown 10). Gold: minion **+27.9** (528), champion kill **+399** (926), passive gold **+2.13/s** (Bonk: +1.6/s) |

Automated checks (26 assertions, exit code 1 on failure): `godot --headless --path . -- --auto=practice --map=arena
--char=nad --selftest=nad`. It covers rows 1-6 and 8-10 with exact damage (its champions have no rune page), plus R
through a spell shield (blocked completely) and on a minion (refused).

Self-test: `godot --headless --path . -- --auto=practice --map=arena --selftest --only=nad` (all four cast; W spawns the
wall, E stuns the dummy; R picks Nad herself because the dummies aren't champions).

Bots: `--auto=practice --map=two_lanes --bots_blue=4 --bots_red=4 --blue_char=nad,mender,gizmo,ember
--red_char=sir_bonk,nad,g,null --bot_difficulty=normal --aitest=watch --speed=8 --quit_at=1200` ran 20 game minutes
without errors (also with `--bot_difficulty=scripting`, and with 6 `brick` Nad bots). The Nad bots cast all four
abilities (the report's `casts=` column), raise the wall behind the champion they fight and pick the ally fighting
closest to the enemy for R.

Not covered by a scripted run: online clients (the wall is an entity sent like zones; clients also route their
path line around it) and the Action controls' auto-targeting for R (pointed-at champion of either team, else the
ally that needs it most).
