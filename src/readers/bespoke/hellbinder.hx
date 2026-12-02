// readers/bespoke/hellbinder.hx - the Hellbinder's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B61, Implosion (drafts-4, 2026-12-01, not yet run): "Bonus Action. Sacrifice Bound Imp to deal damage to all
// enemies." The imp is Dave's summon, and Dave is the last to act when it goes, so if the game takes it away with no
// death record, S38's departure rule says "Red Imp recalled." (the word for a summon its host sent back), which is
// wrong for a sacrifice. The handler turns that one form into the sacrifice's own line when the skill just announced
// was Implosion: "Red Imp leaves, Implosion." If the game writes a death record instead, S30's death-cause rule says
// "Red Imp dies, Implosion." and this handler is never consulted. (At this point tba_lastSkill is Implosion's.)
// Q7-6, found live: the imp's own Burnout fires between Implosion and its going ("Dave: Implosion.", "Red Imp: Burnout
// on Brute A, out of turn.", "Red Imp leaves." two seconds later), so Implosion is no longer the last skill and the line
// is "leaves", not "recalled". The moment Implosion's record is said is noted, and either ending within six seconds of
// it becomes "Red Imp leaves, Implosion".
tba_bx_implosionAt = -100000;
tba_bx_implosionNote = function(point, ctx, line) { if (point == "skill") tba_bx_implosionAt = FlxG.game.ticks; line; };
tba_mechAdd("Implosion", {fn: tba_bx_implosionNote});
tba_bx_hellbinderImplosion = function(point, ctx, line) {
  var r = line; var cut = -1;
  if (StringTools.endsWith(r, " recalled")) cut = r.length - 9; else if (StringTools.endsWith(r, " leaves")) cut = r.length - 7;
  if (ctx.kind == "leaves" && cut > 0 && FlxG.game.ticks - tba_bx_implosionAt < 6000 && r.indexOf("Imp") >= 0)
    r = r.substr(0, cut) + " leaves, " + tba_mechCause(tba_mech("Implosion"), "Implosion");
  // (and its death record, met in a second run: "Red Imp dies." three seconds after "Dave: Implosion.")
  if (ctx.kind == "dies" && StringTools.endsWith(r, " dies") && FlxG.game.ticks - tba_bx_implosionAt < 6000 && r.indexOf("Imp") >= 0)
    r = r + ", " + tba_mechCause(tba_mech("Implosion"), "Implosion");
  r;
};
tba_mechOn("record", tba_bx_hellbinderImplosion);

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
