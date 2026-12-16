# Testing Yareli

```
godot --headless --path . res://tests/yareli.tscn
```
runs her scripted checks against the running game (about half a minute) and prints `[yareli] N checks: PASS`.
`-- --only=ride,snare` runs some groups: `stats, flow, charge, overdrive, merulina, ride, shoot, snare, guardian,
riptide, death, view`. What it checks, with the numbers in `character.json`:

| | Expected |
|---|---|
| **Stats** | 590 health (+100), 58 AD (+2.6), 0.90 attack speed (+2.5%), range 500, 330 move speed on foot, 26 armor (+4.2), 30 MR (+1.3), 340 mana (+45). |
| **Critical Flow** | Off while she stands. On after 1.5 s of movement: +10% crit. Lasts while she moves and 0.5 s after she stops; moving again inside that keeps it. A move order while rooted builds nothing (only real movement counts). Standing and attacking on foot never builds it; riding past a target she shoots at keeps it. |
| **Toxocyst charge** | +1 from a champion (training dummies count), a large or an epic monster; +0.5 from a lane minion or a small monster; 0 from structures; nothing from a blocked attack. Cap 8. No decay within 6 s of the last landed attack, then 1 per second. |
| **Q - Toxocyst Overdrive** | Refused under 4 charge. Spends all charge for 5 shots per whole point (5.5 -> 25, 8 -> 40). 50 mana, cooldown 12/11/10/9/8. It starts instantly with a short flash, not a cast animation. Shots replace basic attacks at 12 per second, including while riding. The fast bullets deal 20% AD as physical damage and can crit. Shots 1, 9, 17, 25 and 33 apply on-hit effects to their primary target. A single bounce to another enemy within 450 (champions first) deals 80% of the bullet's damage before mitigation, including its crit but excluding on-hit effects. Bullets do not build charge. Regular attacks resume after the last shot or after 8 s. |
| **W - Merulina** | 60 mana, 0.25 s cast. Health 250/300/350/400/450 + 10% of Yareli's maximum, following it when it changes. Fixed 550 move speed before slows, W becomes "Dismiss Merulina", the sprite its `mounted` form. A hit is split after her resistances: half to Yareli, half to Merulina (true damage 50/50); the attacker dealt all of it; Yareli's shields only take her half. Her own fountain heals Merulina to full. Damage beyond Merulina's health spills over to Yareli; at zero Merulina is destroyed, Yareli is on foot and W is on a 45 s cooldown that neither 100 ability haste nor a cooldown cut shortens. Dismissing is free and costs the same 45 s. A new summon is at full health. |
| **The board** | Not at half speed 0.1 s after a move order, at top speed (550) within 0.7 s, smoothly. Stops within 0.3 s and 60 units; comes to rest on the spot she was sent to. A 30 degree turn keeps 90% of her speed, a 110 degree turn loses more than 12%, a reversal loses the most without stalling and takes the longest to be back at speed (under 1.4 s), carrying her less than 150 further. A spot 60 beside her at full speed lies inside her turning circle: she brakes and hooks onto it within 0.6 s and 125 units instead of circling it. A 40% slow brings her down to 330 within 0.25 s. She steers around walls, never through them; a root holds her. She comes out of a dash of her own still at speed; thrown, she starts over from a standstill. On foot she walks at 330 from the first step. |
| **Shooting and casting** | Riding, a move order keeps her target and does not cancel a shot that is winding up; she fires at her full attack speed while gliding past and never slows down; steering with the keys does the same; a target left far behind is let go. E and R cast while she rides without slowing the board. On foot a basic attack and the E and R casts hold her still. The nine riding attack clips are picked by where the target is relative to the board. An attack-move stops her at range of the enemy it finds (within 80 of her reach) and she shoots from there; once that enemy is dead she rides on to the spot. A bot keeps shooting at its brain's target while it is sent somewhere, and keeps gliding to the brain's spot while it is told to attack. |
| **E - Sea Snares** | 60 mana, cooldown 16/15/14/13/12, 0.2 s cast. Aimed at an enemy within 800: 40/60/80/100/120 + 35% AP magic damage to that enemy only, a 30/32.5/35/37.5/40% slow and 10/12/14/16/18% more damage taken from anyone for 3 s, a mark for 4 s. Aimed at the ground: it flies there (525 at the most), hovers, and takes the nearest enemy within 412.5 - also one that walks in while it hovers - and only that one; with nobody there it is gone 3.5 s after it came to rest. Either chase starts at 60 units/s and takes 2.5s to accelerate to 900 units/s. An enemy beyond 800 is not chased directly. |
| **Merulina Guardian** | A marked lane minion she last hits: +20% attack speed for 5 s and Merulina +10% of her maximum (siege: 12%). A marked monster anyone on her team kills: 10% (large 12%, epic 15%). A marked champion she kills or assists on: 15%. Once per death; a second one refreshes and does not stack. Not for a marked minion someone else kills, an unmarked one, a marked monster the enemy takes, or a marked champion she had no part in. No overheal. On foot she still gets the attack speed, but a destroyed Merulina is neither revived nor back sooner. |
| **R - Riptide** | 100 mana, cooldown 120/100/80, 0.25 s cast. Nothing moves or is hurt for 0.75 s; then for 1 s the circle contracts from 300 to 100 while the pull grows from 140 to 750 units/s, slowly at first: an enemy 220 out moves in by 15-50 in the first quarter second, enemies inside the circle as it is then are dragged in (the rim ends at the middle too), those outside it - from the start or because it shrank past them - are left alone; then it implodes: 100/175/250 + 70% AP magic damage and a 0.5 s knock-up to everyone within 100 of the centre; the vortex is gone afterwards. |
| **Death** | Dying while riding destroys Merulina (45 s), her death is shown from the riding form, she respawns on foot with the cooldown still running, and summons a fresh Merulina after it. |
| **Clients** | One `y_state` event carries her state: a client sees her riding, Merulina's health, the charge (draining on its own) and who is Sea Snared; its sprite form and W slot follow. |

```
godot --headless --path . res://tests/yareli_art.tscn
```
checks the art the game expects: the on-foot clips and the `mounted` form with its eight 12-frame glide clips and
nine attack clips, `while_moving` on everything she does on the board, socket data for every clip (`muzzle`,
`muzzle_l`, `muzzle_r`, `chest`, `head`, `bubble`, `board`, `board_nose`, `board_tail`), every sound and icon.

```
godot --headless --path . res://tests/yareli_handling.tscn
```
is not a test but a report for tuning the `board` numbers in `character.json`: how long she takes to get going
and to stop, what turns of 15 to 180 degrees cost (lowest speed, time until she is back on course, how far she
swings off the line), how she reaches spots close beside and behind her at full speed, short hops and
sidesteps, following a dragged cursor and zigzags - each next to someone walking at her top speed.
`-- --only=launch,stop,turns,near,hops,drag,zigzag` picks parts; `-- --map=rift` times routes through the
jungle instead and counts how often she touches terrain.

The item test harness logs every hit, heal and status of a combo, e.g. charge on a dummy, Overdrive, a snare:
```
godot --headless --path . -- --auto=practice --map=arena --itemtest= --char=yareli --level=11
    --steps=cast:w,wait:0.5,attack:5,cast:q,attack:4,cast:e,wait:2,stats
```

## Looking at her
With a window (not `--headless`):
```
godot --path . --windowed --resolution 1280x720 res://tests/yareli_show.tscn -- --shot=C:/tmp/yareli
```
saves screenshots of every ability, each as the whole window and as a close-up (`--show=foot,mount,ride,shots,
overdrive,snare,guardian,riptide,board,death` picks stages). In them, or in Practice on the Training Arena, check that:
- shots leave from the pistol that fires, on foot and from every one of the nine riding aims;
- Overdrive shots read as fast, thin tracers rather than water balls, and every ricochet points out its second target;
- the board banks into turns, leans back when it brakes, and its wake follows her speed;
- Merulina's health bar under her own is easy to read, and a hit on the board shows its own number;
- the Sea Snare mark is clear on a champion and on a minion, with its time left, and the Guardian cue on a
  marked minion lights up when her next attack would kill it;
- Riptide's warning, contraction and implosion are three clearly different pictures, the swirl visibly shrinks
  with the pull area, and the warning is red for enemies;
- the interface above the Q, W and passive slots shows the charge (and when Q is ready), the Overdrive shots and
  time, Merulina's health or her return timer, Critical Flow and the Guardian timer.

## By hand
1. Practice, Training Arena, pick Yareli. Level W: cast it, ride around a dummy while attacking it - she never
   stops. Click away and back: she keeps firing while the dummy is near. Press Stop: she stops firing.
   Attack-move (A, then click) next to a dummy from far away: she glides into range and holds there.
   Ride fast and click right beside her: she brakes and hooks onto the spot. Reverse: a wide, slower carve.
2. Level Q, hit the dummy four times (four pips), cast Q: a short flash announces 20 rapid shots that
   ricochet to the other dummies.
3. Level E: aim it at the ground next to a dummy (it hovers, then goes for the dummy) and at a dummy (it goes
   straight there). Kill a marked minion on a lane map: the Guardian buff appears and Merulina heals.
4. Stand in an enemy tower's range on a lane map while riding: Merulina's bar drops with Yareli's; when it is
   empty the board breaks and W shows 45 s.
5. Level R (level 6): cast it on a group; walk the enemy out of it during the warning to see it miss.
