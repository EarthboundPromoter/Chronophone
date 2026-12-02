// readers/bespoke/sasquatch.hx - the Sasquatch's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B113, Toss (drafts-7, 2026-12-01): "Throw a random ally." The random ally is the skill's own field `throwee`
// (Toss.proc, Toss.hx line 41: BattleAI.random and a shuffle of the team), which S41's `pick` reads; heard in Q7-4
// with this entry added at run time (coverage q7_4_s41_pick): "Korr: Toss, throws Leon." Read: Toss.calculateDamage
// (line 81) plays the thrown ally's jump, land and kneel animations and writes no Damage on the ally and no shift, so
// the census's live question "whether the thrown ally moves or takes damage" is answered no by the read; and nothing
// in Toss costs Korr HP (no S12 self-cost).
tba_mechAdd("Toss", {pick: "throwee", pickWords: "throws"});

"tba ok"
