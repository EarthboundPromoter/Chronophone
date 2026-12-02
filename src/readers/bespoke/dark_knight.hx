// readers/bespoke/dark_knight.hx - the Dark Knight's own entries in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B29, Eclipse level 3 targets the Soul Eater target (Q7-5, seen live): Drain Life with Soul Eater leaves an effect
// named "Soul Eater" on both Caleb and the enemy drained, said folded as "Brute, Caleb gain Soul Eater." A link entry
// names the partner (S08): "Brute gains Soul Eater, with Caleb." Eclipse's HP sacrifice drew no number in the live
// run (Caleb held Nullify), so nothing is said for it.
tba_mechAdd("Soul Eater", {link: "with"});

// B30 (batch 4's gap): Shadow Driver is fired by Gather Shadows' own end (Gather.onEffectEnd), not flagged a passive
// action; the Brutes' Gather Shadows does the same: "Brute: Shadow Driver on Caleb, automatic."
tba_mechAdd("Shadow Driver", {automatic: true});

"tba ok"
