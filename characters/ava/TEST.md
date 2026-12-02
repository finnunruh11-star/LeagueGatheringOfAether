# Ava: scripted tests with expected values

Run from the game folder with Godot 4.7. Each line prints every hit, heal and status
(`[itemtest]` lines). All runs use `--level=11` (every ability at max rank) against the
default enemy Sir Bonk. The reference values below exclude rune bonuses; the current local
rune page can add stats and procs.

Ava's stats at level 11 (from character.json and the engine's level curve, growth factor 8.775):
HP 1645, AD 88.1, armor 74.0, MR 47.7, move speed 394. Sir Bonk: armor 58.3, max HP 1620.
"Magic X" below is before the enemy's MR: the log shows the hit after MR, which is
X × 100 / (100 + B's MR from the `B ... mr` stats line).

## 1. Heavy armor, W block, recast into the "WEAPON" hit

```
godot --headless --path . -- --auto=practice --map=arena --itemtest=chain_vest,negatron_cloak --char=ava --level=11 ^
  --steps=stats,cast_now:w,hurt:600,try:w,wait:1.2,try:w,stats,far:140,attack:1.5,stats
```
| step | expected |
|---|---|
| first `stats` | A armor **126.0** (74.0 + 40 + 30% of 40), mr **112.7** (47.7 + 50 + 15), ms **364** (394 × (1 − 6.5% × 117/100)) |
| `hurt:600` during the block | A takes **≈ 45.7** physical: (600 − 300) × 100/219 / 3. Nothing happens to B (no parry, no stun) |
| first `try:w` | **false**: the recast only opens 1 s into the block |
| second `try:w` | **true**: the block ends, "WEAPON" starts, W's cooldown (11 s) starts now |
| `stats` ("WEAPON" on) | armor **102.0**, mr **82.7** (items give 70%: 28 + 35), ms **≈ 461** (378 base + 1.6 × 54 × 0.959) |
| `attack:1.5` | one empowered sword hit (range 175): **≈ 82** physical (130 × 100/158.3) + **135.3** true (0.8 × 88.1 + 1.2 × 54), with a purple star burst on B. Then `ava_weapon` ends (one attack) |

## 2. Block held to the end, then the "WEAPON" recast

```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=ava --level=11 ^
  --steps=cast_now:w,stats,wait:3.2,stats,try:w,wait:1,stats
```
| step | expected |
|---|---|
| first `stats` | status `guard(3.0s)`: she can walk at 50% speed, but can't attack or cast |
| second `stats` | the block ran out after 3 s: `ava_weapon` is on, W's cooldown **≈ 10.8** |
| `try:w` | **true**: the `"WEAPON"` recast (0.6 s, sword back into the shield) works while W is on cooldown |
| last `stats` | armor back to **74.0**, no `ava_weapon` |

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
| first `cast:e` (B at 350, the outer edge) | magic **75** (45/52.5/60/67.5/**75**), B `taunt` 0.6 s + `slow` 50% 0.6 s, then true **0.375 per 0.1 s** for 4 s (15 total). Ava heals for **100%** of it |
| second `cast:e` (B at 200) | magic **37.5**, no taunt, same drain. E's cooldown is **5.5 s** at max rank |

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
