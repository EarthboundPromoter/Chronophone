// readers/bespoke/maelstrom.hx - the Maelstrom's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B88, Calm (drafts-3, 2026-12-01; the skill's class is Concentrate, its display name Calm): "Bonus Action. Prevents
// Chaos Storm and increases Technique by 50%." While Cain holds it, his turn line names it, as the census asks
// ("Cain's turn, Calm"): the reason Chaos Storm does not fire. It is not a stance (no Stance template), so S31's
// stance rule does not reach it. Chaos Storm itself is a passive action used in his own turn, so S23 already says
// "Cain: Chaos Storm, automatic." B89's hit after each turn carries Unstable Generator, which S05 names
// ("Brute takes 80 Lightning, Unstable Generator.").
tba_mechAdd("Calm", {turn: true});

"tba ok"
