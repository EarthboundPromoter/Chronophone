// readers/bespoke/doctor.hx - the Doctor's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B34, Insurance and Malpractice (drafts-7, 2026-12-01, not yet run). Read: Insurance is an effect of its own on
// Ramesh (Insurance.addEffect, Insurance.hx line 72: the "nullify" picture, its amount in the record's data), filled
// by Direct Billing's healing (Insurance.onHitPassive, line 35); its description is "Blocks up to <data> damage."
// (getEffectDescription, line 47), which the status screen and review read live (S01). A hit is taken by
// Damage.block or Damage.invalidate (absorbDamageEffect, lines 51 to 68), and the effect ends with endEffect when
// spent. Insurance is already one of S09's shared `shields` entries ("Ramesh takes 20, Insurance" on a hit the game
// marks reduced; "Ramesh: blocked, ..., Insurance" on one it nullifies). The amount left is drawn only in the
// description (S09's finding), so no amount is added at the hit.
// Malpractice (Malpractice._handleTarget, lines 41 to 68): its damage is the Insurance record's data, and then it
// ends Ramesh's Insurance with BattleEffects.endEffect in the same call (or halves it at level 3). That loss comes
// within S27's three seconds of the announcement, so a `dispels` entry names it: "Ramesh loses Insurance,
// Malpractice." Its dimmed row with no Insurance is S35's (Malpractice.canUse, line 71, reads the record's data).
tba_mechAdd("Malpractice", {dispels: true});

"tba ok"
