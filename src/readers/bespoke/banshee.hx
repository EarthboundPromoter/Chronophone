// readers/bespoke/banshee.hx - the Banshee's own entries in the mechanics table (mechanics.hx).
//
// One file per hero or enemy, loaded by name after mechanics.hx (manifest.txt: "bespoke/*.hx"). The HOUSE RULES at
// the top of core.hx bind it, and it ends with "tba ok".

// B06, Screech (bespoke-drafts-2, not yet run): the same class as the Diva's High Note (see diva.hx); level 3's
// failure is the game's Interrupted picture, named by the effect: "Brute: Interrupted, Screech." The scenario is
// diva.json; Kiara's is the same code under its own name.
tba_mechAdd("Screech", {interrupts: true});

"tba ok"
