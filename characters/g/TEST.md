# G.: scripted tests with expected values

Run from the game folder with Godot 4.7. Every hit, status and empower choice is printed
(`[dmg]`, `[status]`, `[g]`, `[itemtest]` lines). All runs use `--level=11` (every ability at max rank:
Q/W/E 5, R 3) against the default enemy Sir Bonk. The reference values below come from the
package's branch without rune bonuses; the current local rune page can add stats, items and procs.

Run the input, empower-threshold and snapshot regression checks with:
`godot --headless --path . -- --auto=practice --map=arena --char=g --selftest=kits`.

G.'s stats at level 11 (growth factor 8.775): HP **1282**, mana **763**, AD **93.9**, AS **0.94**, armor **55.5**,
MR **48.2**, move speed **335**. Sir Bonk: armor 58.3 (physical × 0.632), MR 38.8 (magic × 0.720), HP 1620.
Each stack adds +0.5 AD, +2 max HP (counts as bonus HP) and +0.1 move speed.

## 1. Q, then empowered Q (50 stacks)

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=g --level=11 ^
  --steps=stats,cast:q,counter:g_stacks=50,kit,cmdarg:rank_up=q,kit,far:300,cast:q,pos,stats
```
| step | expected |
|---|---|
| first `cast:q` | **133.5** physical (80 + 140% × 93.9 = 211.4 before armor), `onhit`, B `slow` 0.2 for 1 s |
| `kit` after `counter:g_stacks=50` | offers **q, w, e, r = "UP"**, badge p **50**; HP 1382 |
| `cmdarg:rank_up=q` (= Ctrl/Alt+Q) | `[g] G. empowers q (stacks 50, choices left 0)`; `kit`: no offers, marks **["q"]** |
| second `cast:q` (B 300 away) | G. dashes (`pos`: **dist 125**, A moved from x 900 to 1075), **298.6** physical (220 + 200% × 118.9 + 15% × 100 bonus HP = 472.8), `slow` + `knockup 0.50s` |
| `stats` | AD **118.9**, Q cooldown **3.5** (5 s empowered, 1.5 s later) |

## 2. W, then empowered W (100 stacks)

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=g --level=11 ^
  --steps=cast_now:w,wait:0.5,stats,attack:5,stats,counter:g_stacks=100,cmdarg:rank_up=w,cast_now:w,wait:0.5,stats,attack:5,stats
```
| step | expected |
|---|---|
| `cast_now:w` | `shield:g_w_shield 6.00s 150`, dash damage **65.2** physical on B (110% AD) |
| first `stats` | `buff:g_w_ms` + `buff:g_w_as`, as **1.62**, ms **498** (335 × 1.6 = 536, soft-capped), W cooldown **16.4** |
| `attack:5` | 5 quick hits (~0.63 s apart), then `g_w_as` is gone: second `stats` as **0.94**, ms still 498 |
| empowered `cast_now:w` | shield **260** (150 + 5% × 200 bonus HP + 100 stacks), dash **100.0** |
| third `stats` | as **2.13** (+140% bonus), ms **540**, W cooldown **11.4** (12 s empowered) |
| second `attack:5` | 10 hits ~0.5 s apart, `g_w_as` **still there** at the end (no attack limit, 4.6 s left) |

## 3. E: hit, miss, empowered E (150 stacks)

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=g --level=11 ^
  --steps=far:400,cast:e,pos,far:1100,cast:e,counter:g_stacks=150,cmdarg:rank_up=e,far:400,cast_now:e,wait:1,stats
```
| step | expected |
|---|---|
| first `cast:e` (B at 400) | after the 0.6 s cast: magic **148.7** twice (150 + 60% × 93.9 = 206.3 before MR), `mark:g_e_champ`; `pos`: B pulled to **dist ≈ 187** |
| second `cast:e` (B at 1100, out of range) | no damage, `G. gets root 0.40s` (missed) |
| empowered `cast_now:e` | magic **405.9** twice (150 + 60% × 168.9 + 4% × 300 + 2 × 150 = 563.3), `mark:g_e_refund` |
| `stats` | E cooldown **5.9** (14 s − 7 s refund − ~1 s) |

## 4. R: spin, unstoppable, recast

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=g --level=11 ^
  --steps=far:300,cast_now:r,self_cc:stun,stats,wait:5,stats,cast_now:r,wait:1,cast_now:r,stats
```
| step | expected |
|---|---|
| `cast_now:r` | `mark:g_spin 4.80s`, `unstoppable:g_spin_cc 4.80s`, `buff:g_r_ms` +0.4 |
| `self_cc:stun` + `stats` | a `[status] ... gets stun` line is printed, but `statuses` has **no stun** (blocked); ms **458** |
| `wait:5` | **8** hits of **86.9** physical (100 + 40% × 93.9 = 137.6), first at +0.8 s, then every 0.5 s; R cooldown **79.6** after |
| second `cast_now:r`, then `cast_now:r` 1 s later | the second one is the recast "End Spin": `stats` shows no spin statuses and R cooldown **80.0** |

## 5. Empowered R (200 stacks), takedown reset, stacks from kills

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=g --level=11 ^
  --steps=counter:g_stacks=200,cmdarg:rank_up=r,kit,far:450,cast_now:r,wait:0.95,pos,ehp:0.1,wait:1.2,kit,wait:3,stats,kill_minion,kill,kit
```
| step | expected |
|---|---|
| `kit` | marks **["r"]**, offers q/w/e (3 choices left at 200 stacks) |
| `cast_now:r` | `buff:g_r_ms` **+1.2** (80% + 1% per 5 stacks) |
| first tick (+0.8 s) | B pulled in (`pos`: **dist ≈ 290** from 450), **394.3** physical (100 + 60% × 193.9 + 2% × 400 + 2 × 200 = 624.3) |
| B dies (`ehp:0.1`) | `mark:g_r_reset`; `kit`: g_stacks **203** (champion = 3) |
| `stats` after the spin | R cooldown **0.0** (reset when the spin ended), g_stacks **206** (B respawned in the spin and died again), ms **356** |
| `kill_minion`, `kill` | +1 and +3: last `kit` shows g_stacks **210** |

## 6. W during the spin keeps it, Q ends it

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=g --level=11 ^
  --steps=far:200,cast_now:r,wait:1,cast_now:w,wait:0.6,stats,cast_now:q,wait:0.2,stats
```
| step | expected |
|---|---|
| first `stats` (after W) | `g_spin`, `g_spin_cc`, `g_r_ms` **and** the W shield/buffs, all at once |
| second `stats` (after Q) | spin statuses **gone**, W's stay; R cooldown **79.8** (started when Q ended the spin) |

## Not covered by a script (check by hand in Practice)
- The **UP** buttons above Q/W/E/R at 50/100/150/200 stacks and the red border on empowered slots
  (F2 for gold, then farm, or use the test above); the stack number on the passive icon.
- In the self-test (`--selftest --only=g`) Q shows `cast=false`: the self-test casts from 450 away and Q's
  range is 125. That's expected.
