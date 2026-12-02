# Link's sounds

Link's code plays **named sound cues**. Until a cue has a file, the game plays a synthesized stand-in, so
every cue already works. To use your own audio, put `.ogg` (preferred) or `.wav` files in this folder and map
them in `characters/link/character.json` under `rules.link.sounds`:

```json
"sounds": {
  "swing1": "sfx/swing1.ogg",
  "parry": "sfx/parry.ogg"
}
```

Files ship to every player who joins a hosted game (max 8 MB each; keep each cue short and small). Use only
audio you made or are allowed to use. Each cue plays at the event's position (quieter farther away) with a
small random pitch change so repeats don't sound identical.

| Cue | When | Length | Notes |
|---|---|---|---|
| `swing1` | Quick Slash (Q1) | 0.2-0.3 s | light, fast blade whoosh |
| `swing2` | Reverse Slash (Q2) | 0.25-0.35 s | heavier backhand whoosh |
| `spin` | Spin Attack (tapped Q3) | 0.35-0.5 s | circular whoosh |
| `great_spin` | Great Spin (fully charged Q3) | 0.5-0.8 s | big whoosh with a ring, the combo's payoff |
| `spin_charge` | starts charging the Great Spin | 0.3-0.8 s | rising hum |
| `spin_full` | Great Spin fully charged | 0.2-0.4 s | the classic bright "ting" |
| `plunge` | Jump Strike lands | 0.3-0.5 s | impact thud with a crack |
| `beam` | Master Sword beam fires | 0.3-0.5 s | airy magical slash |
| `beam_hit` | a beam hits | 0.1-0.2 s | short zap |
| `sword_ready` | beams come back (90% health) | 0.3-0.6 s | soft chime; only Link's player hears it |
| `sword_lost` | beams lost (below 90%) | 0.2-0.4 s | dull clink; only Link's player hears it |
| `shield_up` | raises the Hylian Shield | 0.15-0.25 s | leather and metal shift |
| `block` | a hit stopped by the guard | 0.15-0.3 s | metallic clang |
| `parry` | Perfect Parry (melee, spell or crowd control) | 0.3-0.6 s | bright, satisfying ring: the most important sound of the kit |
| `reflect` | Perfect Parry that sends a projectile back | 0.3-0.5 s | ring with a whip-back |
| `bash` | Shield Bash | 0.2-0.35 s | heavy shield shove |
| `bomb_throw` | throws the Remote Bomb | 0.2-0.3 s | lob whoosh |
| `bomb_land` | the bomb lands | 0.1-0.2 s | small metallic clunk |
| `detonate` | presses Detonate | 0.1-0.15 s | Sheikah Slate click; only Link's player hears it |
| `bomb_blast` | the bomb explodes | 0.6-1.0 s | big blue explosion with a low tail |
| `bat` | a sword strike bats the bomb | 0.15-0.25 s | clang |
| `shield_jump` | Shield Jump (launched off his bomb behind the shield) | 0.2-0.3 s | clang plus whoosh |
| `launch` | launched into the air (Bomb Jump, vault) | 0.3-0.5 s | whoosh up |
| `land` | lands from a leap | 0.15-0.25 s | boots on ground |
| `boomerang` | throws the Boomerang | 0.3-0.6 s | spinning whir |
| `boomerang_hit` | the Boomerang hits | 0.1-0.2 s | wooden thwack |
| `bounce` | the Boomerang ricochets off ice | 0.1-0.2 s | ice tick |
| `catch` | catches the Boomerang | 0.1-0.2 s | soft slap of the catch |
| `hookshot` | fires the Hookshot | 0.2-0.35 s | spring launch with chain rattle |
| `latch` | the Hookshot latches on | 0.1-0.2 s | claw clank |
| `zip` | pulled along the chain | 0.3-0.5 s | fast chain reel |
| `cryonis` | raises an ice pillar | 0.4-0.7 s | ice cracking upward |
| `shatter` | an ice pillar shatters | 0.4-0.7 s | glassy burst |
| `perch` | lands on top of an ice pillar | 0.15-0.3 s | crisp ice step |
| `stasis` | Stasis locks on | 0.3-0.5 s | time-freeze tone |
| `stasis_miss` | Stasis finds nothing | 0.15-0.3 s | short error beep |
| `stasis_release` | Stasis ends and launches its target | 0.4-0.7 s | released energy boom |
| `fairy` | uncorks the Fairy Bottle | 0.8-1.5 s | sparkling fairy melody |
| `select` | picks a gadget | 0.05-0.1 s | tiny UI tick; only Link's player hears it |
| `bow_draw` | starts drawing the Bow of Light | 0.4-0.8 s | rising light and string creak |
| `bow_full` | Light Arrow fully charged | 0.3-0.5 s | radiant chime |
| `hover` | Aerial Focus (hangs in the air drawing the bow) | 0.4-0.8 s | slowed-time shimmer |
| `arrow_fire` | fires the Light Arrow | 0.5-1.0 s | powerful release with a bright tail |
| `arrow_hit` | the Light Arrow hits a champion | 0.4-0.8 s | radiant impact |
| `prism` | the arrow splits through an ice pillar | 0.3-0.5 s | prismatic chime |
