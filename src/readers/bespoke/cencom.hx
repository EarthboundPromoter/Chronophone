// readers/bespoke/cencom.hx - CENCOM's own entries in the mechanics table (mechanics.hx), for B160.
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B160 (bespoke-drafts-6, 2026-12-01, not yet run). What is CENCOM's own and not another item's:
// - Its forcefield and the nodes' (CencomForcefield: a shield of 5x Endurance, Ranged damage halved; absorbDamageEffect
//   and splitTakenDamageEffect, read from its field list) is a shield in S09's sense: a hit the game marks reduced is said
//   with it, "CENCOM takes 20, Forcefield." The amount left ("CENCOM: Forcefield, 900") is S09's remainder (Q7-6).
//   (The Sentinel's own Forcefield, drafts 4, has `converts` under the same name; the fields merge, and each fires only
//   where its own rule looks.)
// - reboot.svc (Reboot.proc, read): clears CENCOM's debuffs, adds a Resist, refills the forcefield and brings a node back
//   with BattleState.addParties. Its record comes first, so the node's join line needs no cause (bosses.hx):
//   "CENCOM: reboot.svc." then "fwall.node joins the battle."
// - CENCOM's death fells the nodes (the Boss trait, bosses.hx): "fwall.node dies, with CENCOM."
tba_mechAdd("Forcefield", {shields: true});

// Not here: Encryption (Protective renamed), buffer.exe's top-up and the nodes protecting CENCOM (S55, drafts 5);
// isolate.exe's lost turns (S21, Q7-6); purge.exe's buff removal (S27, built: it needs a `dispels` entry if heard bare);
// the Resist that reboot.svc adds (S26, drafts 5); BSOD's availability (drawn nowhere).

"tba ok"
