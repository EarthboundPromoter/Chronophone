// readers/bespoke/jackal_priest.hx - the Jackal Priest's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B67, Draw Soul (drafts-7, 2026-12-01, not yet run): "Revive ally as an uncontrollable Spirit. Spirit is immune to
// damage and can't be targeted. Take SkillType.MP damage on Ally's turn." Read (DrawSoul._handleTarget, DrawSoul.hx
// lines 55 to 109): the ally gets an effect made by Draw Soul (the all_up picture, idleOverride), heal sparkles and a
// heal to full; DrawSoul.onTurnEndEffect (line 115) deals MP damage to Amenemhet at the ally's turn end with the
// effect and a flag set, so S05 names it: "Amenemhet loses 40 MP, Draw Soul." The Spirit plays itself (canControlEffect,
// census): a `takesControl` entry gives "Leon's turn, uncontrolled, Draw Soul." (S21). "Can't be targeted" is S28's
// state word by rule ("untargetable"). Whether the revive writes a revive record is not read: if it does, its skill
// is the one just announced and the line says no cause; if not, the rise rule says "Leon revived." The handler adds
// the cause in both forms when the fighter holds Draw Soul's effect or was Draw Soul's target just now:
// "Leon revived, Draw Soul." (the census's "revived as a Spirit" is for the owner's ear).
tba_mechAdd("Draw Soul", {takesControl: true});


"tba ok"
