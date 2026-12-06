# Chronophone options

How to change Chronophone's settings and keys. This guide is for version 0.9.7.

## The settings file

The settings are in `Chronophone.ini`, in the game folder beside `lime.dll`.
The mod makes it the first time the game starts with Chronophone, with every
setting at its default and a comment line explaining each one. Open it in
Notepad or any text editor.

- Each setting is one line, `name = value`. Lines starting with `#` are
  comments.
- The mod reads the file when the game starts, so restart the game after a
  change.
- A missing line means the default. A number outside a setting's range is
  held to the nearest value it allows.
- A line the mod can't use is skipped, and `Chronophone.log` says which line.
  If that leaves a setting without a value, the mod writes the file again
  with that setting's default.
- When a new version of the mod adds or retires settings, it writes the file
  again with your values kept. Comments you added yourself are not kept when
  the file is written again.
- `combat_backlog` and `speech_rate` are gone as of 0.9.7. An older file that
  has them is written again without them.

Settings that are on or off take 1 for on and 0 for off.

## Speech and general

- **speech_log** (0 or 1, default 1): 1 writes every spoken line to
  `Chronophone.log`; 0 writes only faults.
- **greeting** (0 or 1, default 1): 1 says the mod's name and version when the
  game starts; 0 stays quiet.
- **positions** (0 or 1, default 1): 1 says an option's place in its menu,
  "2 of 4", after the option; 0 leaves it out.
- **menu_titles** (0 or 1, default 1): 1 says a menu's title once on entering
  it; 0 leaves it out.
- **help_lines** (0 or 1, default 1): 1 says the help line or tooltip the game
  shows for the highlighted option; 0 leaves it out.
- **history_size** (50 to 5000, default 500): how many spoken lines the speech
  history keeps.

## Battle

- **combat_verbosity** (1 to 3, default 2): how much battle speech there is.
  - 1: skills used, and fighters downed, killed or joining.
  - 2: adds every hit, heal and miss, effects gained and lost, and outcome
    words such as RESISTED.
  - 3: adds the attribute popups, such as POW+.

  Nothing is held back from speech at any battle speed.
- **combat_as_drawn** (0 or 1, default 0): how numbers are said at
  combat_verbosity 2 and 3. 0 says the number of every hit. 1 says each
  number as the game draws it, so hits the game draws as one number over a
  fighter are said as that one number. For example, a Flurry's eighteen Melt
  Armor hits on a Broodmother become "Broodmother takes 1770 Fire, Melt
  Armor". It does nothing at combat_verbosity 1.
- **hp_on_highlight** (0 or 1, default 1): 1 says a fighter's health, as the
  game shows it, when a target is highlighted, on the battle status screen as
  the cursor moves, and at a hero's turn start; 0 leaves it out.
- **turn_order_reports** (0 to 2, default 1): a short report when the turn
  order really changes.
  - 0: no reports.
  - 1: the fighter and its new place, "Knight pushed to 7".
  - 2: the fighter and how far it moved, "Knight pushed back 3 places".

  The turn order itself is always there: T and Shift+T step through it, and
  Ctrl+Shift+T reads it whole.
- **class_counters** (0 or 1, default 1): 1 says a hero's class counter
  (Honor, Combo and the like: the small picture and number beside the hero)
  at the hero's turn start, on the battle status screen and in the quick
  checks, and when the game updates it; 0 leaves it out.
- **place_words** (0 or 1, default 0): 1 says where a fighter stands (front
  top, back middle) when it moves and in the battle quick checks (1 to 6); 0
  says only who moved, or who swapped places, and leaves the place out of the
  battle status screen. Front and back on the party menu's Formation and on
  the map's 1 to 6 are said either way.
- **side_words** (0 or 1, default 1): on the battle status screen, 1 says
  "Allies" or "Enemies" when the cursor crosses to the other side; 0 leaves it
  out.

## Targets and panels

- **target_detail** (0 to 2, default 2): what a single battle target says when
  highlighted.
  - 0: its name and hit chance.
  - 1: adds its health and states (downed, stunned, critical).
  - 2: adds its effects, the lines inside its row, and its place in the list.
- **multi_target_detail** (0 or 1, default 1): what a skill aimed at several
  targets says when highlighted. 0 the names only; 1 each name with its hit
  chance.
- **panel_auto** (0 or 1, default 1): 1 reads the panel beside the selection (a
  description, an effect's details, an upgrade's purpose) after the
  selection's line; long stat blocks give only their header or vitals. 0
  leaves panels to the panel keys: Home, End, Ctrl+Home and Ctrl+End.
- **panel_ctrl_arrows** (0 or 1, default 0): 1 lets Ctrl+Up and Ctrl+Down read
  the panel beside the selection, the line before and the next line, as Home
  and End do. Home and End still work. The game doesn't get those two
  presses, so its selection stays where it is. On the mission map, where Ctrl
  and the arrows walk the map, they still walk it. Ctrl+Left and Ctrl+Right
  are not changed. 0 leaves Ctrl and the arrows to the game.

## The mission map

- **map_walk_one_node** (0 or 1, default 0): how far the map walk (Ctrl and the
  arrows, or the gamepad's branch mode) steps.
  - 0: Ctrl+Right runs along the line to the next fork and steps onto its
    default branch; Ctrl+Left goes back to the last fork branch.
  - 1: Ctrl+Right moves one node, onto the default branch at a fork, and
    Ctrl+Left moves back one node.

  Ctrl+Up and Ctrl+Down are the same either way.
- **map_points_of_interest** (default "elite, vendor, camp, rescue,
  reinforcement, boss"): the kinds of node that comma and period, and the
  gamepad's right stick left and right, move the game's cursor between, among
  the nodes the party can still reach. Any of battle, elite, boss,
  reinforcement, rescue, camp, vendor and unknown, separated by commas.

## Changing a key

Each key is a line in `Chronophone.ini`, the action's name, then `=`, then
the key: `key_turn_order_previous = f6` makes F6 step back through the turn
order, and Shift+T then does nothing.

The key can be:

- one character, any your keyboard types, such as `o` or `ö` (save the file as
  UTF-8);
- `f1` to `f12`, `home`, `end`, `delete`, `pageup`, `pagedown`, or `kp0` to
  `kp9` for the number pad;
- a key's name as SDL, the game's input library, gives it, such as `pause` or
  `scrolllock`.

For a chord, put `ctrl+`, `shift+` or `alt+` before the key, with no spaces:
`ctrl+home`, `ctrl+shift+t`. In the key, letter case doesn't matter.

- A key without them does not fire while Ctrl, Shift or Alt is held.
- AltGr is not Ctrl or Alt: a character your keyboard types with AltGr or
  Shift, such as `[` on a German keyboard, fires as you type it.
- Insert and CapsLock can't be used: they are NVDA's keys. Nor can the
  modifier keys alone, or the arrows, Enter, Space, Escape and Tab.
- Choose keys the game doesn't use. The game's keys are the arrows, W, A, S,
  D, Enter, Space, Escape, Tab, F1, minus, equals, Page Up and Page Down.
- The mod's keys are off while a text field is open.

These can't be changed: Ctrl and the arrows and Ctrl+Enter on the mission map,
Ctrl+Up and Ctrl+Down for the panel, and the gamepad.

### The key lines and their defaults

Each line below is as the mod first writes it.

Everywhere:

- `key_repeat = z`: repeat the current line.
- `key_history_previous = [`, `key_history_next = ]`, `key_history_newest = \`:
  the speech history, back, forward and the newest line.
- `key_dialogue_previous = f2`, `key_dialogue_next = f3`,
  `key_dialogue_newest = f4`: the dialogue history.
- `key_panel_line_back = home`, `key_panel_line_forward = end`: the panel
  beside the selection, the line before and the next line.
- `key_panel_jump_top = ctrl+home`, `key_panel_jump_bottom = ctrl+end`: the
  panel's top line, with how many lines there are, and its bottom line.
- `key_encyclopedias = e`, `key_particles = p`: those counters, where the game
  shows them.

In battle:

- `key_instability = i`: the instability and its explanation.
- `key_turn_order = t`: the next entry of the turn order: the fighter, its
  turn bar percent and its place. The first press after a turn starts reads
  the top.
- `key_turn_order_previous = shift+t`: the entry before.
- `key_turn_order_line = ctrl+shift+t`: the whole turn order in one line.
- `key_quick_1 = 1` to `key_quick_6 = 6`: an ally's place at a glance. On the
  mission map, a hero's face.
- `key_quick_enemy_1 = ctrl+1` to `key_quick_enemy_6 = ctrl+6`: an enemy place
  at a glance.

On the mission map:

- `key_seed = ctrl+c`: the seed, read and copied to the clipboard.
- `key_map_route_summary = ctrl+r`: the route summary.
- `key_map_point_previous = ,`, `key_map_point_next = .`: the game's cursor to
  the previous or next point of interest.
- `key_map_mark = /`: mark or unmark the node under the cursor.
- `key_map_marks_clear = ctrl+shift+/`: clear every mark.
