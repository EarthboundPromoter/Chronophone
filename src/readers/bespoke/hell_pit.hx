// readers/bespoke/hell_pit.hx - the Hell Pit's own entries in the mechanics table (mechanics.hx), for B161.
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B161, S47 and S49 (bespoke-drafts-6, 2026-12-01, not yet run): Pit Summoner's waves. Read in PitSummoner
// (PitSummoner.hx; fields currentPhase and _phase2ImpsLeft, 3 at the start): onBattleStart (line 34), while the Hell
// Pit stands alone, adds three ImpToxic through BattleState.addParties and moves to phase 1; handleCounterPassive (lines
// 59 to 150): in phase 1, alone again, a wave of five (ImpMage, ImpDark, Imp, ImpChampion, Imp); in phase 2, with five
// or fewer standing, random refills while _phase2ImpsLeft lasts; in phase 3 with none left, its own effects end and,
// after a timer (line 156), the DemonGeneral is added. Each arrival is tossed out of the pit (tossActor, a jump on the
// figure) and has no skill record of its own, so the join lines carry the cause: "Toxic Imp joins the battle, Pit
// Summoner." "Demon General joins the battle, Pit Summoner." (bosses.hx, joinCause).
// The Demon General carries the Boss trait (the enemy checklist), so its death fells the Hell Pit and the imps:
// "Hell Pit dies, with Demon General." (bosses.hx, fells), if the Hell Pit's going is a death record (LIVE).
// A refused hit: Impervious.onBeingHitPassive refuses hits and heals; the census's live question is what it draws. If
// it is the game's IMMUNE word (Damage.invalidate, as for Keekuko), it is said as built: "Hell Pit: immune."
tba_mechAdd("class:PitSummoner", {joinCause: true});

"tba ok"
