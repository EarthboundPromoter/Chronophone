// readers/bespoke/inquisitor.hx - the Inquisitor's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B65, Venerated and Fortify (drafts-7, 2026-12-01, not yet run).
// Fortify (Fortify.activate, Fortify.hx line 41): at the battle's start the ally directly in front of Haven (her
// place less 3) gets effects made by Fortify, one with targetCharacter set. S08's `link` names the partner on the
// gain line: "Leon gains Fortify, from Haven" (the record's targetCharacter, else the user of the skill that made it).
tba_mechAdd("Fortify", {link: "from"});
// (polish item 36) a bond, its name a plain verb: "Haven fortifying Leon.", in Leon's effect list "fortified by Haven"
// (links.hx, BONDS). At level 3 it adds Resist at the turn's boundary (riders: the count's cause, enemies.hx S26).
tba_mechAdd("Fortify", {bondVerb: "fortifying", bondBy: "fortified by", resistTurn: 3});

// Venerated (Venerated.redirectDamagePassive, Venerated.hx lines 31 to 80): a fatal direct enemy hit on Haven (level
// 2: a quarter of every hit) is moved onto the Fortified ally as a new Damage with isRedirect set and the original hit
// as its parent; which skill the new number carries is reasoned to be the attacker's (its fields are copied from the
// original damage). S11's rule would then name the attacker's skill, and the partner only if Haven held an effect
// with a `link` entry tied to the ally. The handler gives the census's line instead: a redirected hit on a fighter
// who holds Fortify, whose parent hit was aimed at an ally holding Venerated, is "Leon takes 300, Venerated for
// Haven". (The number's base words are composed as battle.hx tba_dmgLine composes them.)
// (Q7-8: the handler drafted here became the shared `redirects` field, mechanics.hx REDIRECTED HITS: the moved hit's
// parent was aimed at Haven, who holds Venerated, and the share goes only to the Fortified ally.)
tba_mechAdd("Venerated", {redirects: true, redirectHolds: "Fortify"});

// Venerated at level 3 ("If downed, all allies restore 50% of HP and MP", onDownedPassive, line 86): the heals are
// numbers; whether they carry Venerated (then S05 names it, "Leon heals 300, Venerated") is not read. Not drafted
// further.

"tba ok"
