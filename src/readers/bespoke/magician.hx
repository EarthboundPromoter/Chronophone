// readers/bespoke/magician.hx - the Magician's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B91, Sleight of Hand (drafts-7, 2026-12-01, not yet run): "When dodging damage, redirect it to a random melee range
// enemy instead, if possible." Read (SleightOfHand.onSkillDodge, SleightOfHand.hx lines 29 to 50): on a dodge the
// game makes a new Damage on a random enemy in melee range with skill, canMiss, canCrit, damage, isRedirect,
// hitFXClass, damageType and target. The skill it carries is reasoned to be the attacker's (the dodged hit's), so
// S05 and S11 would say "Brute B takes 80, Shadow Driver", which names the wrong doer. The handler names the trait
// instead: a hit flagged redirected whose skill belongs to the fighter's own side, landing just after that side's
// attack on another fighter who holds Sleight of Hand: "Brute B takes 80, Sleight of Hand." The dodge itself is said
// before it as drawn ("Brute A misses Oksana"). The random enemy is the game's pick, drawn as the number on it (S41
// adds nothing). Level 2's stolen buff is a gain and a loss line as built.
// (Q7-8, live: the moved hit carries Sleight of Hand itself, not the attacker's skill, so S05 already names it:
// heard "Brute C takes 122, Sleight of Hand." and "Brute A loses 152 MP, Sleight of Hand." The drafted handler was
// dropped with the others for the shared `redirects` field, and Sleight of Hand needs no entry at all.)

"tba ok"
