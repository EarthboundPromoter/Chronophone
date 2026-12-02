// readers/bespoke/genius.hx - the Genius's own entries in the mechanics table (mechanics.hx), all seven forms.
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B50, Smart Pistol's mark, Hacker form (bespoke-drafts-2, not yet run): "Damage cannot miss this target until after
// Claire's next turn." Read (SmartPistol.proc, SmartPistol.hx line 33): an effect of Smart Pistol's own added to
// the target (the picture aimed_shot), with no targetCharacter, so S08's link names the user of the skill that made
// it: "Brute gains Smart Pistol, from Claire." Its Reload is B40's (batch 1).
tba_mechAdd("Smart Pistol", {link: "from"});

"tba ok"
