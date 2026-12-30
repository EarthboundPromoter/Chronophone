# Chronophone

**Version 0.9.84 — beta**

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

**With the installer.** Download `ChronophoneInstaller.exe` from the
[latest release](https://github.com/EarthboundPromoter/Chronophone/releases/latest)
and run it, with the game closed. It finds the game through Steam, or you can
choose the game folder yourself, and shows what's new before you go ahead.
Run it again later to update Chronophone to a new version, or to uninstall
it. Your `Chronophone.ini`, map marks and logs are kept.

The installer is not code-signed, so Windows may show "Windows protected your
PC" when you run it. Choose More info, then Run anyway.

**By hand.** Extract `Chronophone-0.9.84.zip` from the same release into the
game folder, the one containing `TimeBreak.exe`. That adds `lime.dll`,
`prism.dll`, `Chronophone_descriptions.txt` and a `Chronophone` folder. No
game files are changed, and no loader is needed: the game picks up `lime.dll`
by itself.

Either way, the mod announces "Chronophone 0.9.84" when the game starts.

**Updates.** Once per launch the mod asks GitHub whether a newer version is
out, and says so if one is. Nothing about you is sent. Turn it off in the
settings menu (Ctrl+O).

**Uninstalling.** Run the installer and choose Uninstall. It asks whether to
remove your settings, map marks and logs as well. To uninstall by hand,
delete these from the game folder:

- `lime.dll`, `prism.dll` and `Chronophone_descriptions.txt`;
- the `Chronophone` folder;
- `Chronophone.ini` and `Chronophone_marks.txt`;
- `Chronophone.log`, `Chronophone.1.log`, `Chronophone.2.log`,
  `Chronophone.3.log` and `Chronophone.4.log`.

If the logs went to `%LOCALAPPDATA%\Chronophone` instead (see Reporting
issues), delete that folder too.

## How it works

The mod follows the game's cursor and speaks whatever is selected.

- **Settings.** Ctrl+O opens the settings menu from any screen. Changes
  apply at once and are saved; Greeting and Update check from the next
  launch.
- **Panels.** Home and End step line by line through the panel beside the
  selection: descriptions, skill levels and targets, upgrades, relics,
  status sheets, map nodes.
  Ctrl+Home and Ctrl+End jump to its top and bottom. Most of the detail is
  here. With Ctrl panel keys on in the settings menu (it is off by default),
  Ctrl+Up and Ctrl+Down step through the panel too, and the selection stays
  where it is. On the mission map they still walk the routes.
- **Battles** are narrated as they happen: turns, skills, hits, heals and
  misses with their causes, effects and who gave them, and units joining,
  leaving or falling. A hit is one line with everything that added to it, and
  leads with critical or downed when it causes them. Repeated results are
  combined with a count, and changes to several units come as one line.
  Targets, quick checks and the status screen say front or back. Tab opens the battle status
  screen. The battle log reads line by line with Home and End.
- **The mission map** speaks each node as the cursor moves: its kind
  (Battle, Elite, Boss, Vendor, Camp, Rescue, Reinforcement or Unknown), a
  name when the game shows one, "can enter" for the party's next steps, and
  its place as two numbers, the column and the row from 1 at the top to 7 at
  the bottom. When the map's picture and the node's menu disagree, both
  kinds are said: "Unknown, Battle". A node with more than one way on says
  "fork" and how many ways: "fork, 3 ways".
- **Descriptions.** X says what the selected unit looks like: a hero on All
  Heroes, a mission setup card, the party menu, the status, Skills and
  Relics screens, and in battle the target, the unit on the status screen,
  the unit you just checked with 1 to 6 or Ctrl+1 to 6 or read in the
  panel, or the hero whose turn it is. It describes the form or state drawn
  at that moment, such as a shield or a hero's form. A hero not yet rescued
  is drawn as a black outline on All Heroes, and X describes the outline.
  When an enemy's look changes in battle, the mod says so: "Magma Beast
  changes form." The descriptions are in `Chronophone_descriptions.txt`,
  beside `lime.dll`, and corrections there take effect at the next press.
- **Sleep.** The game draws a unit's sleep timer as up to three Z's over its
  head. Targets, quick checks and the status screen say it as drawn,
  "sleep timer 2 of 3", and battle speech says when it rises.
- **Dialogue and scenes** are spoken as they appear.
- **Sections.** Screens with more than one section, such as mission setup,
  name the section as you move into it: "Active team", "Mission reserves".

## The mission map

The map runs left to right, with the other paths stacked above and below.
Where routes split is a fork. A map without one says "one path, no forks".

- **Walking the routes.** Hold Ctrl and use the arrows to follow the routes
  ahead without moving the cursor. Ctrl+Right goes to the next fork and
  steps onto one of its ways. Ctrl+Up and Ctrl+Down switch between the fork's
  ways. Ctrl+Left goes back. Ctrl+Enter moves the cursor to where the walk
  stands. With Walk set to One node in the settings menu, Ctrl+Right and
  Ctrl+Left move one node at a time instead.
- **Route summary.** Ctrl+R counts what lies ahead of the node you are on:
  for each kind of node, the fewest and the most you can meet on any route
  to the end of the map, for example "Elite 1 to 2, Vendor 0 to 1, Camp 1".
- **Points of interest.** Period and comma move the cursor to the next or
  previous elite, vendor, camp, rescue, reinforcement or boss the party can
  reach. `map_points_of_interest` in `Chronophone.ini` sets which kinds
  count.
- **Marks.** Slash marks the node under the cursor, or unmarks it.
  Ctrl+Shift+slash clears all marks. While marks are set, each node says
  whether a route through it still takes in all of them ("on course"), or
  which it keeps and which it loses ("on course for Vendor, away from
  Camp"). A node past every mark says "after Rescue", or "after the marks"
  when there are several. If the party leaves a mark behind, the map says so
  when it comes back. Marks are kept for each mission between sessions.
- **The arrow keys.** Under Map in the settings menu, the arrows can skip
  nodes you can't reach, or follow the lines, and Up and Down can stop at a
  column's ends.
- **Next steps.** T says the party's next steps.

## Keys

Everywhere:

- **Z**: repeat the last line.
- **Left bracket, right bracket**: speech history, back and forward.
  **Backslash**: the newest line.
- **F2, F3, F4**: dialogue history, back, forward and newest.
- **Home, End**: the panel beside the selection, line by line.
  **Ctrl+Home, Ctrl+End**: its top and bottom.
- **Ctrl+Up, Ctrl+Down**: the panel, as Home and End, when Ctrl panel keys
  is on.
- **E, P**: Encyclopedias and Particles, where the game shows them.
- **L**: skill points: your party's on a mission, every hero's class on All
  Heroes.
- **X**: what the selected unit looks like.
- **Ctrl+O**: the settings menu.

In battle:

- **1 to 6**: a party member at a glance: 1 to 3 the front row, 4 to 6 the
  back.
- **Ctrl+1 to Ctrl+6**: an enemy unit at a glance, in the same order.
- **T, Shift+T**: step through the turn order, forward and back, one entry
  at a time: the unit, its turn bar and its place, "Iana, 91 percent, 2 of
  8". Each new turn starts again at the top.
- **Ctrl+Shift+T**: the whole turn order.
- **I**: the instability.

On the mission map:

- **1 to 6**: one of your heroes at a glance, by place as in battle.
- **T**: the party's next steps.
- **Ctrl and the arrows**: walk the routes ahead. **Ctrl+Enter**: move the
  cursor to the walk's node.
- **Ctrl+R**: the route summary.
- **Period, comma**: the next and previous point of interest.
- **Slash**: mark or unmark a node. **Ctrl+Shift+slash**: clear all marks.
- **Ctrl+C**: copy the seed.

Gamepad:

- **Right stick up and down, or the triggers**: the panel beside the
  selection.
- **Right stick click**: repeat the last line.
- **Left stick click**: the whole turn order in battle. On the map it turns
  branch mode on and off: the d-pad walks the routes like Ctrl and the
  arrows, A moves the cursor there and leaves, B leaves.
- **Right stick left and right**: on the map, the previous and next point of
  interest.

Any key or button stops speech. Settings are changed in the settings menu
(Ctrl+O). Keys and map points of interest are changed in `Chronophone.ini`, which appears beside
`lime.dll` after the first launch and explains every setting.
[OPTIONS.md](OPTIONS.md), beside this readme, describes them all and how to
change a key.

## What's tested and what isn't

Every screen and every class's battle mechanics have been worked through in
the live game by scripted runs, and the early game has been played with the
mod. A full campaign hasn't.

Battle speech is detailed, and was rebuilt in 0.9.84. Nothing is held back at
faster battle speeds: every line is spoken. The numbers are said as the game
draws them by default; the Numbers setting can say every hit instead. The
rebuilt speech has mostly been played with numbers as drawn, so if a line
sounds wrong with every hit said, please report it.

A few rare mechanics are only partly covered.

The gamepad controls have only been tested with simulated input, not on a
hardware pad. If you play on a pad, please try them and let me know how it
goes.

## Reporting issues

Include what you were doing, what the mod said (or didn't), and the mod's logs
from the game folder:

- `Chronophone.log` is this run of the game, and `Chronophone.1.log` to
  `Chronophone.4.log` are the four runs before it, newest first.
- After a crash, the crashed run is `Chronophone.1.log` once the game is
  started again. Its last line says where the crash struck. The newest file
  in the game's `log\errors` folder helps too.
- If you changed any settings, send `Chronophone.ini` as well.
- If the mod can't write to the game folder, the logs are in
  `%LOCALAPPDATA%\Chronophone` instead.

Reach the author on Discord, or open an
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
- [miniz](https://github.com/richgel999/miniz) by Rich Geldreich and
  contributors (MIT), in the installer.

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
