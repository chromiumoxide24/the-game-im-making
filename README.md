# Game Thing 2: combat sandbox

Godot 4.7 test arena for WoW-style tab-target combat. Everything is built in
code from `scenes/main.tscn`, so there's no hand-placed content yet.

## Run
Open `project.godot` in Godot 4.7.x and press F5.

## Controls
| Input | Action |
|---|---|
| W / S | Forward / backpedal (60% speed) |
| A / D | Turn; strafe while holding RMB |
| Q / E | Strafe |
| Space | Jump |
| NumLock or R | Autorun |
| RMB drag | Steer character + camera |
| LMB drag | Orbit camera only |
| LMB + RMB | Run forward |
| Mouse wheel | Zoom |
| Tab / click | Target nearest-first / under cursor |
| Esc | Stop cast, else clear target |
| 1-7 | Fireball, Fire Blast, Arcane Missiles, Counterspell, Mend, Frostbolt (40% slow), Frost Nova (AoE root) |

Bindings are registered in `scripts/core/input_setup.gd`. Anything you define
in Project Settings > Input Map overrides them.

## What's in the arena
- **Training Dummy**: passive, effectively infinite HP.
- **Ash Ghouls** (x3): melee pack; pulling one pulls all three.
- **Ash Cultists** (x2): casters with Shadow Bolt and Crippling Hex (50% slow); interrupt or break line of sight.
- **Bonewalker Brute**: hard-hitting melee elite with Skull Slam (2 s stun).
- Pillars and walls for line of sight, plus steps for jumping.

## Combat rules implemented
- 1.5 s global cooldown; off-GCD abilities (Counterspell, NPC melee swings).
- Instant, cast and channel abilities. Moving or jumping cancels casts; turning in place doesn't.
- Range, 180° facing and line-of-sight checks at cast start and again at cast completion.
- Mana and cooldown are paid when a hard cast completes; channels pay up front.
- Taking damage pushes back a hard cast by 0.5 s (max 2 times per cast).
- Spell queue: a press within 0.4 s of ready fires automatically.
- Interrupts cancel the target's cast and lock it out of casting for 4 s.
- Crowd control: stun (no actions, breaks casts), root (no movement; casting allowed), slow (strongest wins).
- Diminishing returns on stuns and roots, per category: 100% / 50% / 25% / immune; resets 18 s after the last effect expires.
- NPCs: threat table, chase to engage range, 45 m leash, evade home while immune (clears debuffs), respawn.
- Packs: enemies sharing a `pack_id` within 20 m join each other's pulls and reset together.

## Layout
```
scripts/
  core/    main.gd (arena/bootstrap), input_setup.gd
  combat/  unit.gd (shared combat core), ability.gd (data), aura.gd (CC effects), ability_book.gd (definitions)
  player/  player.gd (controller + targeting), camera_rig.gd
  ai/      enemy.gd
  ui/      hud.gd
  fx/      projectile.gd, floating_text.gd, area_pulse.gd
```
`Ability` is a plain `Resource`, so definitions can move from `ability_book.gd`
into `.tres` files whenever editor-authored content becomes useful.
