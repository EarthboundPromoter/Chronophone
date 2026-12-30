// readers/bespoke/super_soldier.hx - the Super Soldier's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B132, Altered Genes (drafts-3, 2026-12-01): "75% reduced SkillType.Healing received from sources other than
// R3GnX." The census hands it to S17, whose rule names the holder's "cutsHealing" skill, trait or effect on a heal
// of 0 or a heal the game marks reduced: "Carlos heals 112, Altered Genes." R3Gn-X's own heal is not cut, so it is
// not marked reduced.
tba_mechAdd("Altered Genes", {cutsHealing: true});


"tba ok"
