# Chronophone

**Version 0.9.1 — beta**

A screen-reader mod for **Time Break Chronicles**. It speaks the menus,
dialogue, scenes, mission map and battles through your screen reader (via
[Prism](https://github.com/ethindp/prism)), or the Windows voice if none is
running. Sibling project to
[Vigil](https://github.com/EarthboundPromoter/Vigil) (Roadwarden),
[Beholder](https://github.com/EarthboundPromoter/Beholder) (SKALD),
[Words of Power](https://github.com/EarthboundPromoter/Words-of-Power-II)
(Rift Wizard 3),
[Citizen Speaker](https://github.com/EarthboundPromoter/Citizen-Speaker) and
[Sleeptalker](https://github.com/EarthboundPromoter/Sleeptalker)
(Citizen Sleeper 1 and 2).

## About Time Break Chronicles

From the [Steam store page](https://store.steampowered.com/app/1393500/Time_Break_Chronicles/):

> Time Break Chronicles is a fusion of classic JRPGs and modern Roguelites,
> with a cast of 100 playable classes to find and unlock. Build your team,
> customize their abilities, and venture into a procedurally generated
> adventure through space-time and beyond!

## Requirements

- **Time Break Chronicles** (Steam, Windows).
- **NVDA**, **JAWS** or another screen reader Prism supports, started before
  the game. Without one, the Windows voice is used.

## Installing

Extract the [latest release](https://github.com/EarthboundPromoter/Chronophone/releases/latest)
into the game folder, the one containing `TimeBreak.exe`. That adds
`lime.dll`, `prism.dll` and a `Chronophone` folder. No game files are changed,
and no loader is needed: the game picks up `lime.dll` by itself. The mod
announces "Chronophone 0.9.1" when the game starts.

To uninstall, delete those three, plus `Chronophone.ini` and the
`Chronophone` log files.

## How it works

The mod follows the game's cursor and speaks whatever is selected. Its keys
only read; none of them moves the selection.

- **Panels.** Home and End step line by line through the panel beside the
  selection: descriptions, upgrades, relics, status sheets, map nodes.
  Ctrl+Home and Ctrl+End jump to its top and bottom. Most of the detail is
  here.
- **Battles** are narrated as they happen: turns, skills, hits, heals and
  misses with their causes, effects, and fighters joining, leaving or falling.
  Tab opens the battle status screen. The battle log reads line by line with
  Home and End.
- **The mission map** speaks each node as the cursor moves: its title, "can
  enter" for the party's next steps, and its place as two numbers, the column
  and the row from 1 at the top to 7 at the bottom. Hold Ctrl and use the
  arrows to walk the routes ahead without moving the cursor. Ctrl+Right
  follows the route to the next fork and steps onto one of its branches.
  Ctrl+Up and Ctrl+Down switch branches. Ctrl+Left goes back to the previous
  fork or the start. Ctrl+Enter moves the cursor to where the walk stands.
- **Dialogue and scenes** are spoken as they appear.

## Keys

Everywhere:

- **Z**: repeat the last line.
- **Left bracket, right bracket**: speech history, back and forward.
  **Backslash**: the newest line.
- **F2, F3, F4**: dialogue history, back, forward and newest.
- **Home, End, Ctrl+Home, Ctrl+End**: the panel beside the selection.
- **E, P**: Encyclopedias and Particles, where the game shows them.

In battle:

- **1 to 6**: a party member at a glance.
- **Ctrl+1 to Ctrl+6**: an enemy unit at a glance.
- **T**: the turn order.
- **I**: the instability.

On the mission map:

- **1 to 6**: one of your heroes at a glance.
- **Ctrl and the arrows**: walk the routes ahead. **Ctrl+Enter**: move the
  cursor to the walk's node.
- **Ctrl+C**: copy the seed.

Gamepad:

- **Right stick up and down, or the triggers**: the panel beside the
  selection.
- **Right stick click**: repeat the last line.
- **Left stick click**: the turn order in battle. On the map it turns branch
  mode on and off: the d-pad walks the routes like Ctrl and the arrows, A
  moves the cursor there and leaves, B leaves.

Any key or button stops speech. Keys can be changed in `Chronophone.ini`,
which appears beside `lime.dll` after the first launch and explains every
setting. `combat_verbosity` (1 to 3) sets how much battle speech there is.

## What's tested and what isn't

Every screen and every class's battle mechanics have been worked through in
the live game by scripted runs, and the early game has been played with the
mod. A full campaign hasn't.

Battle speech is exhaustive for now, and will get a condensing pass to
streamline it. Raising the battle speed can quickly outrun the speech; lines
that fall too far behind go to speech history instead of being spoken.

A few rare mechanics are only partly covered.

The gamepad controls have only been tested with simulated input, not on a
hardware pad. If you play on a pad, please try them and let me know how it
goes.

## Reporting issues

Include what you were doing, what you heard (or didn't), and
`Chronophone.log` from the game folder. Reach the author on Discord, or open an
[issue](https://github.com/EarthboundPromoter/Chronophone/issues).

## License and credits

Released under the [MIT License](LICENSE). It contains no game assets or game
content, and isn't affiliated with or endorsed by the developer.

- **Time Break Chronicles** by Warrior General Games, LLC, on
  [Steam](https://store.steampowered.com/app/1393500/Time_Break_Chronicles/).
- [Prism](https://github.com/ethindp/prism) by Ethin Probst and contributors
  (MPL-2.0), shipped unmodified as `prism.dll`. It includes the NVDA
  Controller Client by NV Access (LGPL-2.1).
- [MinHook](https://github.com/TsudaKageyu/minhook) by Tsuda Kageyu
  (BSD 2-Clause).

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
