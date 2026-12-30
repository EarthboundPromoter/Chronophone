// readers/bespoke/hellbinder.hx - the Hellbinder's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".


// The rest of B61 needs no entry: the binding is a channel (S24: "Dave channels Red Imp, 1 turn"), the imp's arrival a
// join line (S38), Order Imp's rows S40's (OrderImp.onTurnStart, OrderImp.hx line 44, fills them from the bound imp's
// skills, leaving out Defend), and Guard Imp's share a number named by S05 if it carries Guard Imp. The census's
// "Red Imp takes 40 for Dave, Guard Imp" waits on S11's remainder (who the damage came from).
// B61's remainder (drafts-7, 2026-12-01, not yet run): read (GuardImp.redirectDamagePassive, GuardImp.hx line 37), the
// share is a new Damage on the bound imp with skill and isRedirect (the skill reasoned to be the attacker's, so S05
// would name the attack). The imp is Dave's summon, so the handler names the share by its host, as the Necromancer's
// Pale Servants (bespoke/necromancer.hx): a redirected hit on a fighter whose summoner holds Guard Imp is "Red Imp
// takes 40, Guard Imp for Dave".
// (Q7-8: the handler drafted here became the shared `redirects` field, mechanics.hx REDIRECTED HITS.)
tba_mechAdd("Guard Imp", {redirects: true});

"tba ok"
