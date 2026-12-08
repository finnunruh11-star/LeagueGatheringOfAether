"""Sion's sprite sheets: the span of the model's animation (sion.glb) each one samples and how the game plays it.

Shared by sion_blender.py (what to render) and pack.py (the sprite block in characters/sion/sprite.json).
  anim      the model's animation
  t0, t1    the span in seconds (default: all of it)
  frames    frames sampled; a looping sheet leaves out the frame equal to its first
  loop      the sheet loops
  axe       the axe is drawn (the model hides it while Sion lies dead and while he is risen: Death, Passive_*)
  rate      plays this many times faster than the model's own timing
  play      extra keys of the game's clip ("hit", "strike", "speed", "loop_from", ...)
The "hit" frames come from `sion_blender.py ... probe` (when the axe head or a fist is fastest / lands).
"""

CLIPS = {
    "idle": dict(anim="Idle1_Base", frames=16, loop=True),
    "fidget": dict(anim="Idle2_Base", frames=40),
    "walk": dict(anim="Run_Slow", frames=14, loop=True, play={"speed": 250}),
    "run": dict(anim="Run", frames=14, loop=True, play={"speed": 345}),
    # Attack1 -> 2 -> 3 chain into each other; the axe lands 0.46 s in. The rest of each is the recovery.
    "attack": dict(anim="Attack1", t1=1.0, frames=16, play={"hit": 7, "strike": 4}),
    "attack2": dict(anim="Attack2", t1=1.0, frames=16, play={"hit": 7, "strike": 4}),
    "attack3": dict(anim="Attack3", t1=1.0, frames=16, play={"hit": 7, "strike": 4}),
    # Q: raising the axe over the 2 s charge, then the smash when it is let go.
    "cast_q": dict(anim="Spell1_Chrg", frames=24, play={"hit": 23}),
    "cast_q_recast": dict(anim="Spell1_Hit2", frames=8),
    "cast_w": dict(anim="Spell2_B", frames=8),
    "cast_e": dict(anim="Spell3", frames=12, play={"hit": 5}),
    # R: the charge (a form while it lasts) and the slam that ends it.
    "charge": dict(anim="Sion_Spell4_Run.anm", frames=16, loop=True, play={"speed": 345}),
    "cast_r_recast": dict(anim="Spell4_Hit", frames=10),
    "stun": dict(anim="Stunned", frames=16, loop=True),
    "channel": dict(anim="Channel", frames=12, loop=True, play={"loop": True}),
    "recall": dict(anim="Recall", frames=48, play={"loop": False}),
    # He lies dead for only 1.5 s before Glory in Death raises him: his reanimation, sped up to fit.
    "death": dict(anim="Death", frames=30, axe=False, rate=3.2),
    "zombie_idle": dict(anim="Passive_Idle1", frames=14, loop=True, axe=False),
    "zombie_run": dict(anim="Sion_Passive_Run.anm", frames=12, loop=True, axe=False, play={"speed": 345}),
    "zombie_attack": dict(anim="Passive_Attack1", t1=0.8, frames=12, axe=False, play={"hit": 5}),
    "zombie_attack2": dict(anim="Passive_Attack2", t1=0.8, frames=12, axe=False, play={"hit": 7}),
    "zombie_dash": dict(anim="Passive_Dash", frames=12, axe=False),
    "zombie_death": dict(anim="Passive_Death", frames=20, axe=False),
}


def clip(name):
    c = dict(t0=0.0, t1=None, loop=False, axe=True, rate=1.0, play={})
    c.update(CLIPS[name])
    return c
