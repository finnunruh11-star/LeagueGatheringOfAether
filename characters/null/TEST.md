# Null: scripted tests with expected values

Run from the game folder (Godot 4.7.2 on PATH). Every hit and status is printed (`[dmg]`, `[status]`, `[itemtest]`
lines). All runs use `--level=11` (Q/W/E rank 5, R rank 3) against the default enemy Sir Bonk, with
`--summoners=flash,ignite`. `Apply Null.bat` runs all of them and saves the output in `null-test.log`.
**All numbers below come from running these exact commands in Godot 4.7.2 headless** on the package's branch.
Small differences can come from the default rune page (e.g. Press the Attack's `52.4 physical proc` on the
3rd attack, which also makes the following hits 8% stronger).

Null at level 11, no items: HP **1542**, mana **691**, AD **85.0**, AS **0.95**, armor **65.5**, MR **41.4**,
move speed **330**, range **525**. Sir Bonk: armor 58.3 (physical x 0.632), MR 38.8 (magic x 0.720), HP 1620.

Command pattern (`ITEMS` empty or a comma list, `STEPS` from the table):
```
godot --headless --path . -- --auto=practice --map=arena --itemtest=ITEMS --char=null --level=11 --summoners=flash,ignite --steps=STEPS
```

| # | items | steps | expected |
|---|---|---|---|
| 1 | - | `stats,cast_now:q,self_cc:stun,wait:1.5,pos` | `disarm:null_q_windup 1.00s` at cast; Null is stunned right after, the projectile still comes out 1 s after the cast: **149.4** physical `aoe ab:q`, `slow 1.00s 0.75` |
| 2 | - | `cast_now:w,wait:0.1,stats,try:w,attack:3,stats` | `stealth:null_stealth`, `buff:null_w 6.00s` (+0.65 AS, +150 range): AS **1.39**, range **675**; W cooldown **17.83** (12 s + 6 s buff); each attack adds **57.6** magic on-hit (80 x 0.72) |
| 3 | - | `cast:e,attack:5` | `buff:null_e 8.00s` on Bonk, `mark:null_e_hits` per attack; the 4th attack adds **176.9** magic (16% of current HP), the 5th adds nothing |
| 4 | - | `cast:r,wait:1,pos` | 0.2 s start-up, then the dash stops on Bonk: **128.0** physical, `knockup 0.55s`; 0.6 s later the kick: **266.0** physical `aoe`; Bonk ends **923** units away (800 knockback) |
| 5 | - | `cast_now:r,wait:0.1,sum:0,wait:0.3,sum_try:0` | Flash during the start-up works (`-> true`), the dash then starts from there; Flash after the dash started: `-> false` (`no_summoners:null_r_noflash`) |
| 6 | `serpents_fang,sorcerers_shoes` | `stats` | lethality 15 -> AD **147.5** (85 + 55 + 7.5); magic pen 18 -> AP **18.0** |
| 7 | `infinity_edge,cloak_of_agility` | `cast:q,cast_now:w,wait:0.1,attack:3` | crit 35%: Q **233.4** (+17.5%); W on-hit on a crit: **126.8** (57.6 x 2.2 crit damage), on a normal hit 57.6 |
| 8 | `cosmic_drive,ionian_boots_of_lucidity,spear_of_shojin` | `cast_now:w,try:w,wait:1,try:w` | 70 haste would give 7.1 s, but the floor holds it at 10 s: cooldown **15.95** (10 + 6, even after Shojin's cut), then **14.88** |
| 9 | - | `monster:red_brambleback,mcast:q,wait:0.5,mhp,mcast:e,mattack:5,mhp,mcast:w,mattack:2,mhp` | Q **215.0** (under the 550 cap); E 4th hit capped at **550.0**; W on-hit **80.0** |
| 10 | `rabadons_deathcap,ludens_tempest,cosmic_drive` | `stats,cast_now:w,wait:0.1,attack:1,monster:red_brambleback,mattack:1.5` | AP **455.0** (includes +16 from Luden's magic pen); W on-hit on Bonk **139.3**, on the monster capped at **120.0** |

Not covered by a scripted run (checked by hand in the engine code): the R knockback carries enemies over
walls (the arena has none), and death during Q's wind-up cancels the projectile (`"if": "hp > 0"`).

Self-test: `godot --headless --path . -- --auto=practice --map=arena --selftest --only=null` (no errors).
Crit and Runaan regression test:
`godot --headless --path . -- --auto=practice --map=arena --char=null --selftest=attack_items --autobuy=0 --fog=0`.
Checks guaranteed basic crit damage, W crit damage and feedback, W's monster cap, and exactly two
Runaan bolts at attack launch with on-hit effects but no recursive bolts.
Bots: `--auto=practice --map=two_lanes --bots_blue=3 --bots_red=3 --aitest=watch --bot_char=null --speed=8`
ran 20 game minutes with 6 Null bots without errors.
