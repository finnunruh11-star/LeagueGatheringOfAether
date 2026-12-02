# Lilly of the Veil - scripted tests

Every command runs in the project folder (Godot 4.7.2, headless). Prefix for all of them:

```
godot --headless --path . -- --auto=practice --map=arena --char=lilly --itemtest= --level=11
```

then add the `--steps=...` (and extra flags) below. The enemy is Sir Bonk (MR 38.8, so magic damage x0.72)
unless a test says otherwise. All ranks are maxed (Q/W/E 5, R 3), AP 18 from runes.
The self-test also works: `godot --headless --path . -- --auto=practice --map=arena --selftest --only=lilly`
(Q/W/E cast = true; R cast = false against the dummy, because it is neither a champion nor an epic monster).

## Stats
| Command | Expected |
|---|---|
| `--level=1 --steps=stats` | HP 635 (570 + runes), mana 480, AD 52, range 550, MS 335 |
| `--level=18 --steps=stats` | HP 2335, mana 990, AD 103, AS 0.78, armor 103.6, MR 52.1 |

## Q - Curse
| Steps | Expected |
|---|---|
| `far:500,cast:q,wait:3,estat` | center hit: `stun 1.00s`, `slow 0.2` for 2s, `mark:lilly_mark` 6s, then dot ticks of 28.2 (6 ticks) |
| `far:500,aim_at:q/300/0,wait:1,estat,etp:1350/900,aim_at:q/300/0,wait:1,estat` | 1st cast: the enemy stands in the gap between two arms: no statuses. 2nd: on an arm: slow + mark, no stun, ticks of 22.6 |

## Passive - Veiled Necromancer (zombies)
| Steps | Expected |
|---|---|
| `minions:3,cast_now:q,wait:0.5,kill_minions,wait:0.3,summons,kit,attack:3,summons` | 3 x "rises as a zombie", each hp 309/309, ad 22.2, as 0.68, armor/mr 27, ms 355; badge `"p": "3/7"`; zombies hit Sir Bonk for 14.0 physical `ab:zombie` |
| `--level=1 --steps=minions:4,cast_now:q,wait:0.5,kill_minions,wait:0.5,summons,kit` | limit 1 at level 1: "zombie limit 1: destroys the zombie with the lowest health", 1 summon left, badge `1/1` |
| `buy:nashors_tooth,minions:2,cast_now:q,wait:0.5,kill_minions,wait:0.3,wait:4` | each zombie hit is followed by `nashors_tooth ... on attack` and a ~5.6 magic `ab:item` hit (20% strength) |

## W - Topdeck (cards)
`counter:lilly_force=N` forces the left card: 1 Murder, 2 Pox, 3 Smokestax, 4 BloodMoney, 5 Exsanguinate, 6 SawInHalf.
Base steps: `counter:lilly_force=N,cast_now:w,release:w/-50,cast_now:w,attack:1,estat`
(press = draw two, release left = pick, press again = load, attack throws it).

| N | Expected (after the 49.5 physical attack) |
|---|---|
| 1 | Murder 142.4 magic at full HP (more at low HP) |
| 2 | Pox 68.1 + `slow:lilly_pox_slow` 0.3 for 5s (ms 238) + `dot:lilly_pox` |
| 3 | Smokestax 83.2 + `stun 1.25s` |
| 5 | Exsanguinate 165.7 and a heal of ~199 on Lilly (use `hp:0.5,` first to see it) |
| 4 with `ehp:0.03,` first | the attack kills: "BloodMoney kill on Sir Bonk: +50 gold" (also when the card part kills) |
| 6 with `minions:4,` first and `attack:1.2` | SawInHalf 113.3 on Sir Bonk, 78.6 x2 and 39.3 x2 `aoe ab:w` on minions |

More W:
| Steps | Expected |
|---|---|
| `counter:lilly_force=1,cast_now:w,release:w/-50,...` | "W picks murder (left), pays 50 mana" (mana 743 -> 693) |
| `far:1000,cast_now:w,release:w/50,cast_now:w,wait:10.2,kit,try:w,stats` | "card ... ends (discard)" at 10s, then `try w (cooldown 5.20) -> false` |
| after a throw | W cooldown starts when the card leaves (about 3.8s left a second later) |

## E - Dreadhorde General
| Steps | Expected |
|---|---|
| `minions:3,cast_now:q,wait:0.5,kill_minions,wait:0.3,far:1000,summons,cast:e,summons,wait:1.5,summons,estat` | zombies switch to Sir Bonk 1000 away, ms 600 (hunt bonus, not soft-capped), enemy has `buff:lilly_hunt` for 8s |

## R - Reanimate
| Steps | Expected |
|---|---|
| `--enemy=ember --steps=cast:r,estat,wait:2,estat,kill,wait:1,summons` | 148.0 magic `ab:r`, `mark:lilly_r` 8s, dot ticks 24.1; after the kill "Ember rises as a controlled zombie for 75s (hp 1442 ad 70)", copies abilities q/w/r, Lilly gets `mark:lilly_thrall` 75s |
| same, then `wait:4,summons,aim_at:r/300/0,wait:1,summons,stats` | the zombie casts Ember's spells at random; recast: "orders the zombie to attack Ember"; R stays on cooldown (~137s) |
| `monster:baron,mcast:r,wait:8,mhp` | 120.8 + 16 dot ticks of 42.6 (the % max HP part is capped at 800 vs epic monsters) |
| `ally,cast_ally:r,ally_hp,wait:1,kill_ally,ally_hp,wait:2,ally_hp,wait:2.2,ally_hp` | ally gets `buff:lilly_r_ally`; lethal damage -> `stasis 4s` at 1 HP; after 4s a heal of ~626 (150 + 40 x level + 150% AP + 15% bonus HP) |

## Bot match
```
godot --headless --path . -- --auto=practice --map=two_lanes --bots_blue=3 --bots_red=3 --blue_char=lilly,lilly,ember
    --red_char=lilly,sir_bonk,mender --aitest=watch --every=120 --speed=8 --quit_at=900
```
No script errors; Lilly bots draw, pick, load and throw cards and raise zombies.
