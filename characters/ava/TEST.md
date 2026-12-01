# Ava: scripted tests with expected values

Run from the game folder with Godot 4.7. Each line prints every hit, heal and status
(`[itemtest]` lines). All runs use `--level=11` (every ability at max rank) against the
default enemy Sir Bonk. The reference values below exclude rune bonuses; the current local
rune page can add stats and procs.

Ava's stats at level 11 (from character.json and the engine's level curve, growth factor 8.775):
HP 1560, AD 74.9, armor 67.0, MR 41.7, move speed 394. Sir Bonk: armor 58.3, max HP 1620.
"Magic X" below is before the enemy's MR: the log shows the hit after MR, which is
X × 100 / (100 + B's MR from the `B ... mr` stats line).

## 1. Heavy armor, W block + parry, "WEAPON" hit

```
godot --headless --path . -- --auto=practice --map=arena --itemtest=chain_vest,negatron_cloak --char=ava --level=11 ^
  --steps=stats,cast_now:w,hurt:600,wait:0.5,stats,attack:1.5,stats
```
| step | expected |
|---|---|
| first `stats` | A armor **119.0** (67.0 + 40 + 30% of 40), mr **106.7** (41.7 + 50 + 15), ms **364** (394 × (1 − 6.5% × 117/100)) |
| `hurt:600` during the block | A takes **≈ 45.7** physical: (600 − 300) × 100/219 / 3. B gets a 1 s `stun` (parry) |
| second `stats` (after the block, "WEAPON" on) | armor **95.0**, mr **76.7** (items give 70%: 28 + 35), ms **≈ 535** just after the parry (378 base + ~3.1 × 54 × 0.959; 543 at the very start, falling to ≈ 461 by the end of the 4.5 s) |
| `attack:1.5` | one melee hit (range 125): **≈ 82** physical (130 × 100/158.3) + **124.8** true (0.8 × 74.9 + 1.2 × 54). Then `ava_weapon` ends (one attack) |
| W cooldown | **6.6 s** after the parry (11 × 0.6), counted from the end of the block |

## 2. Block without a parry, then the "WEAPON" recast

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=ava --level=11 ^
  --steps=cast_now:w,wait:1.2,try:w,wait:1,stats
```
| step | expected |
|---|---|
| `try:w` | prints W's cooldown **≈ 10.8** (11 s, started when the block ended 1 s after the cast) and **true**: the `"WEAPON"` recast works while W is on cooldown |
| `stats` | armor back to **67.0** (0.15 s into the 0.6 s recast), no `ava_weapon` |

## 3. Q: Jürgen and the aura

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=ava --level=11 ^
  --steps=hp:0.5,cast:q,wait:2,summons,stats
```
| step | expected |
|---|---|
| `cast:q` | after the 1 s cast, Jürgen appears at B. `summons`: 1 summon "Jürgen", hp **300/300** |
| aura ticks (every 0.25 s) on B | magic **12.5** (50/s) + true **6.25** (25/s), B `slow` 20% |
| Ava heals | **8%** of each tick's damage after MR (the aura's drain). The E passive omnivamp is missing here: the test sets ranks directly, and that passive comes from a real E rank-up |

## 4. E: outer edge and inner cone

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=ava --level=11 ^
  --steps=hp:0.5,far:350,cast:e,wait:4.5,far:200,cast:e,wait:4.5,stats
```
| step | expected |
|---|---|
| first `cast:e` (B at 350, the outer edge) | magic **100** (60/70/80/90/**100**), B `taunt` 0.6 s + `slow` 50% 0.6 s, then true **0.5 per 0.1 s** for 4 s (20 total). Ava heals for **100%** of it |
| second `cast:e` (B at 200) | magic **50**, no taunt, same drain |

## 5. R: scarabs, and recall

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=ava --level=11 ^
  --steps=hp:0.3,cast:r,wait:4,summons,cast:q,cmd:recall,wait:8.6,summons,pos
```
| step | expected |
|---|---|
| first `summons` | **5** scarabs, hp **489/489** each (160 + 190/12 × 5 + 250 at R rank 3) |
| each scarab hit on B | magic **70 / 140 / 210** (roll 50/100/150%) + true **32.4 / 64.8 / 97.2** (4% of B's 1620 max HP, own roll) |
| each return to Ava | heal **101 / 202 / 304** (140 + 4% of 1560, own roll) |
| second `summons` (after the 8 s recall) | still 5 scarabs + Jürgen, all **within ~100** of Ava at the fountain |

## Not covered by a script (check by hand in Practice)
- Team vote: hit an allied bot with Q until it lost 50% HP, hold Tab, the vote row and checkbox appear.
- Low HP: below 25% Jürgen leaves her shoulder and scarabs fly behind her; marker on her health bar.
- Scarabs take half damage from area effects; they skip jungle monsters that aren't fighting.
