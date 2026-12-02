# Wynn the Wise: scripted tests with expected values

Run from the game folder (Godot 4.7.2 on PATH). Every hit, status and kit event is printed (`[dmg]`, `[status]`,
`[kit]`, `[itemtest]`, `[tip]` lines). All runs use `--level=11` (test 1: 18) against the default enemy Sir Bonk
(level 11: HP 1620, MR 38.8, so magic damage x 0.72). The item test gives every ability its max rank (Q/W/E 5,
R 3), no items, and the default rune page (+65 HP, 18 AP, 10 ability haste, and a few procs: the `proc` damage
lines and a mana refund on some casts come from runes, not from Wynn).
`Apply Wynn.bat` runs all of them and saves the output in `wynn-test.log`. **All numbers below were checked by
running these exact commands in Godot 4.7.2 headless** on branch `add-wynn` (base de87d38).

Common start of every command (test 10 uses `--map=bridge`, which has fog of war, and `--summoners=flash,ignite`):
```
godot --headless --path . -- --auto=practice --map=arena --char=wynn --itemtest= --level=11 --steps=...
```
Values at rank 5 / 3 with 18 AP: Q 217, W heal 18.7, shield 31.1, damage 24.9, R 257 in total.

| # | steps | expected |
|---|---|---|
| 1 | `--level=18`, `stats` | HP **2155** (560 + 17 x 90 = 2090, +65 runes), mana **1055**, AD **101**, AS **0.84**, armor **102.5**, MR **52.1**, ms **335**, range **475** |
| 2 | `pos,cast:q,pos,estat,wait:1,estat` | first point on B (x 1050), no second point, so the line runs away from A. 0.52 s later: Q **156.5** magic (217 x 0.72); B carried to x **~1352** (300, plus up to one frame); `stun 0.75s` starts **0.15 s** after the hit |
| 3 | `far:400,vcast:q/270,pos` | first point on B (1300, 750), direction straight up: **156.5**, `stun 0.75s`, B ends at **(1300, ~448)** |
| 4 | `minion,cast:q` | both hit by the same projectile: Sir Bonk **156.5**, Melee Minion **130.3** (217 x 0.6, the 60% rule), both stunned |
| 5 | `ally,hurt:400,cast_now:w,wait:1.6,astat,estat,stats,cmd:stop,wait:0.1,astat` | `busy:wynn_calm`, `[kit] starts channel wynn_calm`. Ticks at +0, 0.5, 1.0, 1.5 s: Wynn and the ally (Mender) healed **18.7** each, B takes **17.9** magic each tick (24.9 x 0.72); A has `shield` **31** (1 s) and `buff:wynn_calm_speed`; B has `slow:wynn_calm_slow`, ms **272** (340 x 0.8). Mana 767 -> **650** (3 ticks x 40 after the cast; the cast's own 40 was refunded by a rune). `cmd:stop` ends it (`after 4 ticks (order)`), W cooldown **2.64** (3 s / 1.1 haste, 0.1 s later) |
| 6 | `cast_now:w,wait:0.6,cmdarg:cast=w,astat` | pressing W again stops it: `ends channel wynn_calm after 2 ticks (recast)`, no `busy`, W cooldown **~2.58** |
| 7 | `mana:0.12,try:w,wait:2.5,astat` | starts with 92 mana; ticks until a tick can't be paid: `ends channel wynn_calm after 4 ticks (mana)` at t **2.60**, mana **~34**, W cooldown running |
| 8 | `cast_now:w,wait:0.3,self_cc:stun,astat` | the stun ends it at once: `after 1 ticks (cc)`, W cooldown starts |
| 9 | `far:3000,ally,ally_at:1200/0,ahp:1,walk:600/0/1,ally_at:1200/0,ahp:0.66,walk:600/0/1,ally_at:1200/0,ahp:0.3,walk:600/0/1,walk:-600/0/1` | walking toward the ally (level 11): full health **+21.8%**, ms **408**; 66% health **+51.0%**, ms **483**; 30% health **+79.4%** (the max), ms **531** (soft cap above 415); walking away **0**, ms **335** |
| 10 | `--map=bridge --summoners=flash,ignite`, `far:200,vis:3500/0,cast_at:e/3500/0,wait:0.3,vis:3500/0,astat,self_cc:stun,try:q,sum_try:0,wait:5,pos` | before: the spot 3500 away is **not** seen; after the cast it **is** (vision for 5 s); `casting true`, `no_summoners:wynn_e_cast`, E cooldown **40.5** (45 / 1.1); the stun doesn't stop it; `try q -> false`, Flash `-> false`; A ends at **(4400, 750)** |
| 11 | `far:400,cursor:400/-600,cast_now:r,astat,estat,wait:3,pos,estat,astat` | B `stun:wynn_pacify` (suppression), A `busy:wynn_pacify_channel`; **10** ticks of **18.5** magic every 0.25 s (257 x 0.72 / 10 = 185 in total); `ends ... after 10 ticks (done)`; B dragged from (1300, 750) to **(1300, 375)** toward the cursor (150 u/s x 2.5 s); no statuses left; R cooldown **72.7** at cast (80 / 1.1) |
| 12 | `far:400,cast_now:r,wait:1,cmd:stop,wait:0.1,estat,far:400,cast_now:r,wait:0.5,self_cc:stun,wait:0.1,estat` | a move/stop order ends it after **4** ticks `(order)` and B is free at once; the second time a stun on Wynn ends it after **2** ticks `(cc)` |
| 13 | `tips` | short texts with numbers filled in: P **22%** (level 11), Q **217**, W **18.7 / 31 / 25**, R **257**; Shift texts from the spec's part 2; W's recast "Stop Calm" |

Bots: `--auto=practice --map=two_lanes --bots_blue=3 --bots_red=3 --aitest=watch --bot_char=wynn --speed=8` ran
24 game minutes with 6 bots of her without errors. Bots never cast E (`bot_skip`).
