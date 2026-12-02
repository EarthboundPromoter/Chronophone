// readers/bespoke/magma_beast_b6.hx - the Magma Beast's entries for B157 from drafts batch 6 (batch 3's are in
// bespoke/magma_beast.hx: Shatter Shell and Magma Spray as "automatic").
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B157 and S47 (bespoke-drafts-6, 2026-12-01, not yet run): the second form. Read in MagmaBeastForms (the trait named
// "Rock Shell", MagmaBeastForms.hx): onBattleStart adds an effect of the trait itself whose `data` is the shell's
// amount ("Blocks up to N damage.", sized by Character.calculatedToughness); absorbDamageEffect takes each hit from
// `data` and ends the effect when it is spent; handleCounterPassive, while currentPhase is 1 and the effect is gone,
// sets currentPhase to 2 and runs Shatter Shell through BattleAI.handleSkill (its record is said, batch 3:
// "Magma Beast: Shatter Shell, automatic."). The figure changes with it (the census: "a sighted player sees it"), so
// one line names the new state, at the look where the phase is seen to change: "Magma Beast: shell broken, second
// form." Reasoned, not read: that the figure's change comes with the phase change (MagmaBeastForms.handleCounterPassive
// plays the crack sound and an animation on the figure as the shell weakens; the second form's look is not read).
tba_bossWatch("MagmaBeastForms", function(c, s, b, memo) {
  var r = ""; var ph = Reflect.field(s, "currentPhase");
  if (ph != null) { if (memo.first != true && memo.phase != null && ph != memo.phase && ph == 2) r = tba_name(c) + ": shell broken, second form"; memo.phase = ph; }
  r;
});

// Held (the census's live question): "Magma Beast: Magma Spray 3." MagmaSpray.updateIcons (MagmaBeastForms.hx line 250,
// read) puts one stackable "magma_spray" icon per charge on the fighter (the charge goes up to 40), but whether the row
// draws one picture with a number or several pictures is not read. Nothing is added until it is seen: the scenario
// records the icon records' count beside the skill's charge.

"tba ok"
