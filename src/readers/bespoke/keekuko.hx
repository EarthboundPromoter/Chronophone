// readers/bespoke/keekuko.hx - Keekuko's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok". (Keekuko's earlier items, B74, B75 and
// B77, needed no entries; their scenarios are keekuko.json and keekuko_2.json.)

// B76, Deja Vu (drafts-4, 2026-12-01, not yet run): "Target ally repeats their last Attack skill without expending
// turn progress, if possible." Read: DejaVu._handleTarget (ShinyMagic.hx line 342) puts an effect on the ally and
// calls BattleAI.handleSkill with the ally's last Attack skill (kept by onAllySkillStartPassive, line 314), so the
// repeat is the ally's own record, made in Keekuko's turn, straight after Keekuko's own "Keekuko: Deja Vu on Leon."
// It was said "Leon: Guard Strike on Brute A, out of turn." The trigger field cannot reach it (Leon does not hold
// Deja Vu). The handler names it when the record before was Deja Vu, announced by another fighter of the same side,
// and the line still ends "out of turn": "Leon: Guard Strike on Brute A, Deja Vu." (At this point tba_lastSkill and
// tba_lastActor are still the previous record's.) Deja Vu's list is never opened for the player: Own Tempo plays
// Keekuko himself, so S40 has nothing to name here.
// Q7-5: the draft's handler is now the table's `commands` field (the skill just announced by an ally).
tba_mechAdd("Deja Vu", {commands: true});

// B73, Fickle: "If a non-summon ally bleeds out or all allies are downed, Keekuko is also removed from the party."
// Read: Fickle.onAllyDeathPassive (Fickle.hx line 85) shows the banner (BattleState.displaySkillName, said as its
// text) and a speech bubble ("battle_fickle"), and Fickle.trigger (lines 26 and 35) takes him away; at level 2 it
// shuffles the reserve and adds one with Party.addMember (S41's pick, said by the join line). His going has no
// death record, so S30's departure line says it, with whatever skill was announced in the four seconds before (the
// enemy's hit that downed the ally, which is wrong here). The handler makes Fickle the cause of the departure of a
// fighter who holds it, in the census's words: "Keekuko leaves the party, Fickle."
tba_bx_keekukoFickle = function(point, ctx, line) {
  var r = line; var c = ctx.who;
  if (ctx.kind == "leaves" && r != "" && c != null && Reflect.field(c, "allSkills") != null) {
    var has = false; for (s in c.allSkills()) if (s != null && Std.string(s.get_name()) == "Fickle") has = true;
    if (has) r = tba_name(c) + " leaves the party, " + tba_mechCause(tba_mech("Fickle"), "Fickle");
  }
  r;
};
tba_mechOn("record", tba_bx_keekukoFickle);

"tba ok"
