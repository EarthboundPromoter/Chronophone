// readers/bespoke/genius_b4.hx - more of the Genius's own entries in the mechanics table (mechanics.hx), drafts-4.
// (genius.hx holds batch 2's Smart Pistol entry; this file is batch 4's, so the two drafts never touch one file.)
//
// A hero's or an enemy's bespoke entries and handlers live in a file of its own here (see bespoke/space_marine.hx).
// The HOUSE RULES at the top of core.hx bind it, and it ends with "tba ok".

// B46, Transform and the forms (drafts-4, 2026-12-01, not yet run). Read: GeniusTransform.proc
// (GeniusTransform.hx line 41) looks up the form by the sub-skill's `form` field ("armor"), calls
// Character.changeBattleForm and redraws Claire from "assets/images/characters/genius_<form>.png". The form is drawn
// all the time, as her figure, and nowhere else; it is said where the census asks, on her turn line, while she is in
// a form other than her base one: "Claire's turn. HP 900/900, MP 300/300, Armor form". The form's id is
// Character.currentForm (a field of every fighter; "base" for the base form). The handler runs for every fighter
// and gives "" for any fighter that is not a Genius (class name) in a form. The change itself is said by the record or banner the game gives the
// Transform sub-skill ("Armor"), and Quantum Mechanics' free turn by S20.
tba_bx_geniusFormWords = new haxe.ds.StringMap();
for (fq in [["armor", "Armor"], ["frozen", "Frozen"], ["hacker", "Hacker"], ["inscriber", "Inscriber"], ["occultist", "Occultist"], ["scavenger", "Scavenger"]]) tba_bx_geniusFormWords.set(fq[0], fq[1]);
// Q7-6, found live: the Transform puts a new fighter object of another class in Claire's place (GeniusTank for Armor;
// its currentForm is null, getCurrentForm() gives "GeniusTank"), so the form is read from the class: the kit dump
// names GeniusTank Armor, GeniusFrozen Frozen, GeniusHacker Hacker, GeniusInscriber Inscriber, GeniusOccultist
// Occultist, GeniusScavenger Scavenger; the base class Genius (Physicist) says nothing. currentForm is still read
// first, for a form set on the same object.
tba_bx_geniusClassForm = new haxe.ds.StringMap();
for (gq in [["GeniusTank", "Armor"], ["GeniusFrozen", "Frozen"], ["GeniusHacker", "Hacker"], ["GeniusInscriber", "Inscriber"], ["GeniusOccultist", "Occultist"], ["GeniusScavenger", "Scavenger"]]) tba_bx_geniusClassForm.set(gq[0], gq[1]);
tba_bx_geniusForm = function(point, ctx, line) {
  var r = ""; var c = ctx.who; var cn = c == null ? "" : tba_cn(c); var f = cn.indexOf("Genius") < 0 ? null : Reflect.field(c, "currentForm");
  if (f != null) {
    var fs = Std.string(f);
    if (fs != "" && fs != "null" && fs != "base") { var w = tba_bx_geniusFormWords.get(fs); r = (w == null ? fs.charAt(0).toUpperCase() + fs.substr(1) : w) + " form"; }
  }
  if (r == "" && cn.indexOf("Genius") >= 0) { var cw = tba_bx_geniusClassForm.get(cn.substr(cn.lastIndexOf(".") + 1)); if (cw != null) r = cw + " form"; }
  r;
};
tba_mechOn("turn", tba_bx_geniusForm);

// B49, Adaptive Armor (Armor form): no entry. Read: AdaptiveArmor.onBeingHitPassive and adjustIncDamagePassive keep
// highestDamage and show a picture of the "block_<type>_up" family; S03 says the picture's coming ("Claire gains
// Adaptive Armor") and the review reads its words ("Physical damage taken decreased", floating.hx tba_picWords) and
// the status screen its description (getEffectDescription). A change of type swaps the picture under the same name,
// which S03 does not say (see DRAFTS_B4.md).
// (Q7-8, live: the Blob's Bash gave "Claire gains Adaptive Armor." with the picture block_physical_up.) The type the
// picture draws is said with the gain, "Claire gains Adaptive Armor, Physical block up" (the census's default), and a
// change of type later, which swaps the picture under the same name, as "Claire: Adaptive Armor, Fire block up".
tba_bx_adaptiveWord = function(c) {
  var r = ""; var fx = c == null ? null : Reflect.field(c, "battleEffects"); var ie = fx == null ? null : Reflect.field(fx, "iconEffects");
  if (ie != null) for (e in ie) if (r == "" && e != null && e.skill != null && Std.string(e.skill.get_name()) == "Adaptive Armor") {
    var ic = Reflect.field(e, "icons"); var s = ic != null && ic.length > 0 ? Std.string(ic[0]) : "";
    if (StringTools.startsWith(s, "block_") && StringTools.endsWith(s, "_up") && s.length > 9) { var t = s.substr(6, s.length - 9); r = t.charAt(0).toUpperCase() + t.substr(1) + " block up"; }
  }
  r;
};
tba_mechAdd("Adaptive Armor", {fn: function(point, ctx, line) { var w = point == "gain" && line != "" ? tba_bx_adaptiveWord(ctx.who) : ""; w == "" ? line : line + ", " + w; }});
tba_bx_aaB = null; tba_bx_aaSeen = []; tba_bx_aaWord = [];
tba_mechOn("frame", function(point, ctx, line) {
  var b = ctx.battle; var r = [];
  if (b != tba_bx_aaB) { tba_bx_aaB = b; tba_bx_aaSeen = []; tba_bx_aaWord = []; }
  for (c in tba_fighters(b)) {
    var w = tba_bx_adaptiveWord(c); var i = tba_bx_aaSeen.indexOf(c);
    if (i < 0) { if (w != "") { tba_bx_aaSeen.push(c); tba_bx_aaWord.push(w); } }
    else { if (w != "" && w != tba_bx_aaWord[i]) r.push(tba_name(c) + ": Adaptive Armor, " + w); tba_bx_aaWord[i] = w; }
  }
  r.join("\n");
});

"tba ok"
