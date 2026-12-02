// readers/bespoke/living_snow.hx - the Living Snow's own entries in the mechanics table (mechanics.hx), for B155.
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B155 and S49 (bespoke-drafts-6, 2026-12-01, not yet run). Snow Drift (class LivingSnowForms; display name "Snow
// Drift" from its data file) changes the Living Snow's form by phases. Read in LivingSnowForms.handleCounterPassive
// (LivingSnowForms.hx lines 43 to 66; the phase is the field currentPhase):
//   phase 1 to 2 when its HP is at or below 50% (the constant at 0x143c4e030 is 0.5) or it stands alone: doPhase2 gives
//     Blizzard Form (BlizzardForm.activate shows the banner with BattleState.displaySkillName and adds the effect),
//     then, after a timer, three fighters through BattleState.addParties (the Icy Thralls);
//   phase 2 to 3 when its team is down to itself: doPhase3, Barricade Form, two Icy Hands and three Barricades;
//   phase 3 to 4 when no LivingSnowHand stands: doPhase4, Enraged Form.
// Q7-5 wrote its HP to 55%, above the line, which is why Blizzard Form never came.
// The banners and the form gains are said as built ("Blizzard Form." "Living Snow gains Blizzard Form."); the census
// adds nothing for the sprite. What this file adds is the cause on the arrivals, which come with no skill record of
// their own: "Icy Thrall joins the battle, Snow Drift." (bosses.hx, joinCause).
tba_mechAdd("class:LivingSnowForms", {joinCause: true});

"tba ok"
