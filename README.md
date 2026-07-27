# Terraria (Godot Demake) — up to the Eater of Worlds

A from-scratch, self-contained implementation of Terraria's early game in
**Godot 4.4**, covering progression from spawning with copper tools all the
way to defeating the **Eater of Worlds**. Every texture and sound effect is
generated procedurally in code at startup — the project has zero imported
art or audio assets.

## Features

### World
- Procedurally generated 1200x400 tile world (seeded, deterministic):
  surface terrain, dirt/stone strata, cheese + spaghetti caves, sand patches
- Ore veins by depth: copper → iron → silver → gold → demonite
- **The Corruption**: ebonstone biome with three wavy chasms, each ending in a
  chamber holding a **Shadow Orb** and a **Demon Altar**, ringed with demonite
- Trees (choppable — felling the trunk drops all its wood), life crystals
  hidden in caves (+20 max life, up to 400)
- Full **day/night cycle** with animated sun/moon, sky colours and world tint

### Gameplay
- Mining and building with tile durability and pickaxe-power gating
  (ebonstone needs the Nightmare Pickaxe, demonite needs gold — just like
  the real game, the chasms are your way in)
- 50-slot inventory with drag-to-move stacks, 10-slot hotbar (scroll wheel or
  1–0), 3 armor slots (right-click armor to equip)
- **Crafting** at stations: Work Bench, Furnace, Anvil, Demon Altar —
  full tool/sword/armor tiers wood→copper→iron→silver→gold→demonite/shadow
- Melee swings, the Wooden Bow (arcing arrows) and the **Musket** (from your
  first Shadow Orb), healing potions with potion sickness
- Save/load (F5 / F9), RLE-compressed world

### Enemies & bosses
- Green/blue slimes, zombies (night, flee at dawn), demon eyes,
  eaters of souls in the Corruption; biome/time/depth-aware spawner
- **Eye of Cthulhu** — summoned with a Suspicious Looking Eye (6 lenses at a
  Demon Altar, night only). Phase 1 hovers and spawns Servants of Cthulhu;
  below half health it enrages into charge chains
- **Eater of Worlds** — summoned with Worm Food (15 rotten chunks at a Demon
  Altar) or by smashing every 3rd Shadow Orb. A 36-segment burrowing worm
  that **splits into independent worms** when a middle segment dies; every
  segment must be destroyed. Drops demonite + shadow scales for Shadow armor
  and the Nightmare Pickaxe

## Controls

| Input | Action |
|---|---|
| A/D or ←/→ | Move |
| Space / W | Jump |
| Mouse + LMB | Use held item (mine / chop / place / attack / fire) |
| 1–0, scroll wheel | Select hotbar slot |
| E / Esc | Inventory + crafting |
| Right-click item | Equip armor |
| H | Quick heal |
| F5 / F9 | Save / load |

## Progression guide (same beats as Terraria)

1. Chop trees → Work Bench → wooden gear and torches (gel from slimes)
2. Mine copper/iron → Furnace → Anvil → metal tools, swords, armor
3. Fight zombies and demon eyes at night; collect **lenses**
4. Find life crystals in caves; at a Demon Altar craft the
   **Suspicious Looking Eye** and beat the **Eye of Cthulhu**
5. Descend a Corruption chasm, smash **Shadow Orbs** (musket!), mine demonite
   with a gold pickaxe, farm **rotten chunks** from Eaters of Souls
6. Craft **Worm Food** (or smash 3 orbs) → **Eater of Worlds** → Shadow
   armor + Nightmare Pickaxe. Demo complete!

## Running

```sh
godot --path .            # play
godot --headless --path . -- --selftest    # run the test suite (68 checks)
godot --path . -- --seed=12345             # fixed world seed
godot --path . -- --load                   # continue from the save file
```

Requires Godot 4.4+. The headless self-test exercises world generation,
mining/gating, building, the full crafting chain, shadow orbs, every enemy,
both boss fights (including the EoW split mechanic) and save/load, and exits
non-zero on failure — handy for CI.

## Code layout

```
scenes/           hand-written .tscn scenes (Main, Player, HUD, enemies, entities)
scripts/autoload/ DB (tiles/items/recipes), TexGen (procedural art), SFX (synth), GameState
scripts/world/    WorldGen (procedural generation), World (grid + TileMapLayer, mining/placing)
scripts/core/     TilePhysics (AABB-vs-tile-grid movement)
scripts/player/   Player (movement, inventory, combat, tools)
scripts/enemies/  Enemy base, Slime, Zombie, Flyer, EyeOfCthulhu, EaterOfWorlds + WormSegment
scripts/ui/       HUD (hearts, hotbar, inventory, crafting, boss bar, messages)
scripts/          Main (orchestration), SelfTest (headless test suite)
```
