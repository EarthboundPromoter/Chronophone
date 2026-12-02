// readers/bespoke/chemist.hx - the Chemist's own entries in the mechanics table (mechanics.hx).
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B23, Auto-Potion (drafts-4, 2026-12-01, not yet run): "Automatically use a random Potion on self when critical.
// Once per turn." Read: AutoPotion.handleCounterPassive (AutoPotion.hx line 64) checks Character.isCritical and its
// own once-a-turn effect, then uses itself through BattleAI.handleSkill; AutoPotion.proc (line 42) shuffles the
// potions and shows the one used on the banner (BattleState.displaySkillName, said as its text: S41's pick is
// drawn there, so no pick entry). It is a passive action, so in Olive's own turn S23 already says "automatic"; in an
// enemy's turn (after the hit that made her critical) it said "out of turn". Now both: "Olive: Auto-Potion,
// automatic." then the banner's potion.
tba_mechAdd("Auto-Potion", {outOfTurn: "automatic"});

// B23's other parts need no entry. Mix (Mix._handleTarget, line 46) makes its random items and floats each one's
// picture over the user (hitfx.RisingIcon.procSprite), which S04 says by the picture's name: the pick is drawn as
// pictures, so no pick entry either. Use Potion (UsePotion.proc, Mix.hx line 313) shows the potion on the banner.
// Patented Use's rows are Olive's own skills, rebuilt from the party's potions (PatentedUse.updateSubMenu), said
// as drawn; S40 has no owner to add.

"tba ok"
