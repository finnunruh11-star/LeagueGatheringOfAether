# XxTheRealShadowSniperKing2(FirstWasTaken)xX: scripted tests with expected values

## Current rework regression

Run `godot --headless --path . res://tests/shadowsniper_rework.tscn`.
This checks real Q/R attack priority and crit/on-hit damage, the five-second Q expiry and
25 extra range, Q's leap, delayed R stealth and stab/recast timing, both W AP ratios,
base debuffs and upgraded decaying slow, E's pre-cast target list/immediate warnings,
combat casting, channel cancellation/full cooldown retention and delayed completion,
the new upgrade thresholds, live passive damage and execute exclusions/thresholds.
Committed strikes are tested through movement, Stop, ordinary stun, stealth and untargetability,
including no initiation while stunned/against an untargetable enemy, no damage/on-hits into
untargetability, the 2000-unit cutoff and suppression/knockup/knockback cancellation.
Damage waits for the tear-out; resheathing recovery remains after a kill. The flight clip
continues through stun, R stays stealthed until takeoff, and W moves before its delayed sweep
without losing its champion-hit recast.

Current balance values and channel behavior are documented in the root README's
**Shadowsniper rework** section.

## Historical tests (before the rework)

The numbers, thresholds and behavior below describe the original kit, not the current build.

Run from the game folder (Godot 4.7.2 on PATH). Every hit, status and kit event is printed (`[dmg]`,
`[status]`, `[kit]`, `[itemtest]`, `[tip]` lines). All runs use `--level=11` (test 1: 18) against the default
enemy Sir Bonk. The item test gives every ability its max rank (Q/W/E 5, R 3) at any level, no items, the
default rune page (it adds a little: +65 HP, some AD, a few % damage on low-health targets).
`Apply XxTheRealShadowSniperKing2(FirstWasTaken)xX.bat` runs all of them and saves the output in
`shadowsniper-test.log`. **All numbers below were checked by running these exact commands in Godot 4.7.2
headless**, on the package branch alone and merged with Sniff and Null.

Common start of every command:
```
godot --headless --path . -- --auto=practice --map=arena --char=shadowsniper --summoners=flash,ignite --itemtest= --level=11 --steps=...
```
Sir Bonk at level 11: HP 1620, armor 58.3 (with 17 lethality, physical damage x ~0.69).
Takedown upgrades are tested with the `counter:ssk_takedowns=N` step.

| # | steps | expected |
|---|---|---|
| 1 | `--level=18`, `stats` | HP **2559** (590 + 17 x 112 = 2494, +65 runes), mana **1200**, armor **112.4**, MR **65.1**, AD **159.8** (127.8 base, +runes, x1.2 from R), lethality **17** (Q), ah **25** (W), ms **419** (out of combat: 350 x 1.2, soft cap) |
| 2 | `ehp:0.4,attack:0.6,wait:2.2,estat` | attack **87.7**, then **8** bleed ticks every 0.25 s, **19.3** rising to **20.9** physical (`dot proc ab:passive`), about 161 in total = ~3.2x the full-health bleed at ~35% HP; afterwards no `ssk_bleed` left |
| 3 | `cast:q,pos,counter:ssk_takedowns=3,back,eface:180,cast:q,back,eface:0,cast:q,kit` | Q **141.6** physical, A ends at x **1325** (exactly 425 from 900, through B at 1050). With 3 takedowns but B facing him: **141.6** again. B facing away: **247.7 crit** (x1.75). `kit`: marks **["q"]**, badge p **"3/6"** |
| 4 | `cast_now:w,wait:1,pos,try:w,wait:1,estat,counter:ssk_takedowns=6,back,wait:12,eshield:300,cast_now:w,wait:0.8,estat,try:w,wait:1,estat` | sweep **158.7** (aoe), `buff:ssk_w_recast 6.00s`, A at x **500** (400 back); `try:w` = recast, 0.6 s later **181.4** + `stun 1.00s`. With 6 takedowns: the 300 shield is broken first (B still loses the full 158.7), `grievous:ssk_w_grievous 0.4` and `slow:ssk_w_slow 0.25` for 3 s (B ms **255**); the recast does the same plus the stun |
| 5 | `far:900,ehp:0.7,cast:e,estat,steer:0,wait:0.3,stats,steer:off,ehp:0.9,wait:0.3,estat,back,attack:0.6,cast:e` | 1 s after the cast B gets `buff:ssk_hunt` + `reveal:ssk_hunt` **10 s** (70% < 80%); walking toward B: ms **615** (350 x 2.2 = 770, soft-capped); at 90% HP both are gone; after hitting B (in combat) `cast e -> false` |
| 6 | `counter:ssk_takedowns=9,far:3000,ehp:0.7,wait:0.3,estat,ehp:0.95,wait:0.3,estat,cast_now:e,wait:1.1,stats` | without a cast, B carries `buff/reveal:ssk_hunt` (refreshed every ~0.4 s, 0.5 s long); at 95% it is gone; E gives `buff:ssk_e_rush 10.00s {move_speed_bonus 0.6}`, ms **545**, E cooldown **19.2** (24 / 1.25) |
| 7 | `far:350,cast_now:r,wait:0.1,stats,attack:1.2,pos,stats,try:r,wait:0.5,pos,stats` | `stealth:ssk_r_stealth 6.00s`, `buff:ssk_r_speed 6.00s` (ms **615**), `buff:ssk_r_attack 6.50s`, range **400**. The attack leaps (A from x 900 to **1105**, B at 1250) and deals **263.1** (3 x 126.3 after armor); afterwards range **125**, no stealth. `try:r` = recast: **336.4** once (the second hitbox skips him, `mark:ssk_r2_hit x2`), A 300 further; R cooldown **~63.5** (80 / 1.25, starts when the recast is used) |
| 8 | `far:600,cast_now:r,sum:0,stats,cast_now:q,stats` | after Flash: stealth and speed still there (ms 615); after Q: only `buff:ssk_r_attack` left (ms 350) |
| 9 | `counter:ssk_takedowns=12,cast_now:r,wait:0.2,kill,try:r,wait:0.5,stats,try:r,wait:0.2,try:r,wait:0.3,kill,stats,kit` | first kill during the recast window: `[kit] ... r cooldown reset by a kill` right when the recast is used; R cooldown **0**. Second kill after the recast: reset at once. `kit`: counter **14**, badge p **"14/15"**, marks q, w, e, r |
| 10 | `counter:ssk_takedowns=15,ehp:0.4,attack:0.6,wait:2.2` | bleed ticks are **true** damage, **55.4** rising to **69.8** (double, no armor) |
| 11 | `tp:840/560,etp:840/150,cast:q,pos,wall,tp:840/800,etp:840/300,cast:q,pos,wall,tp:840/250,etp:840/100,cast:w,pos,wall,tp:840/600,etp:840/220,cast_now:r,attack:1.5,pos,wall` | Q through the wall block at y 312-456: A at **(840, 135)**. Q that would end inside the wall: A at **(848, 240)**, `in a wall: false`. W back dash through the wall: A at **(840, 650)**. R leap over the wall: **263.1**, A at **(848, 240)**. Never `in a wall: true` |
| 12 | `tips,counter:ssk_takedowns=15,tips` | first: every upgrade line starts with `[locked: 0/N takedowns]` in the Shift text and is missing from the short text; numbers filled in (P 63, Q 204 and 17 lethality, W 229 / 261 and 25 haste, E 20%, R 20% and 429). Second: no `[locked`, short texts end with the upgrade line, passive shows 127 |

Bots: `--auto=practice --map=two_lanes --bots_blue=3 --bots_red=3 --aitest=watch --bot_char=shadowsniper --speed=8`
ran 25 game minutes with 6 bots of him without errors or broken positions.
