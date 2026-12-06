import { type EncounterTriggers, callout, isYou, onCast, responses } from "$src/content/api";

import type { ActionId } from "./actions";
import type { Settings } from "./settings";
import type { State } from "./state";
export function ordinaryRules(idFor: ActionId): EncounterTriggers<State, never, Settings> {
  return [
    onCast(
      "shishu-raiko-disciples-of-levin",
      { abilityId: idFor("8656"), source: "Shishu Raiko" },
      callout("global.getOut"),
    ),
    onCast(
      "shishu-raiko-howl",
      { abilityId: idFor("8654"), source: "Shishu Raiko" },
      responses.aoe(),
    ),
    onCast(
      "shishu-raiko-master-of-levin",
      { abilityId: idFor("8655"), source: "Shishu Raiko" },
      callout("global.getUnder", { severity: "info" }),
    ),
    onCast(
      "shishu-fuko-scythe-tail",
      { abilityId: idFor("865A"), source: "Shishu Fuko" },
      callout("global.getOut"),
    ),
    onCast(
      "shishu-fuko-twister",
      { abilityId: idFor("8658"), source: "Shishu Fuko" },
      responses.stack(),
    ),
    onCast(
      "shishu-fuko-crosswind",
      { abilityId: idFor("8659"), source: "Shishu Fuko" },
      responses.knockback(),
    ),
    onCast("shishio-enkyo", { abilityId: idFor("841A"), source: "Shishio" }, responses.aoe()),
    onCast(
      "shishio-splitting-cry",
      { abilityId: idFor("841B"), source: "Shishio" },
      responses.tankBuster(),
    ),
    {
      id: "shishio-splitter",
      eventKind: "ActionEffect",
      match: { abilityId: idFor("841B"), source: "Shishio" },
      suppressMs: 5000,
      alert: callout("goFrontOrSides", { severity: "info" }),
    },
    onCast(
      "shishio-thunder-vortex",
      { abilityId: idFor("8412"), source: "Shishio" },
      callout("global.getUnder"),
    ),
    onCast(
      "shishu-kotengu-backward-blows",
      { abilityId: idFor("865C"), source: "Shishu Kotengu" },
      callout("shishuKotenguBackwardBlows", { durationMs: 5700 }),
    ),
    onCast(
      "shishu-kotengu-leftward-blows",
      { abilityId: idFor("865D"), source: "Shishu Kotengu" },
      callout("shishuKotenguLeftwardBlows", { durationMs: 5700 }),
    ),
    onCast(
      "shishu-kotengu-rightward-blows",
      { abilityId: idFor("865E"), source: "Shishu Kotengu" },
      callout("shishuKotenguRightwardBlows", { durationMs: 5700 }),
    ),
    onCast(
      "shishu-kotengu-wrath-of-the-tengu",
      { abilityId: idFor("8660"), source: "Shishu Kotengu" },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    onCast(
      "shishu-kotengu-gaze-of-the-tengu",
      { abilityId: idFor("8661"), source: "Shishu Kotengu" },
      callout("global.lookAway"),
    ),
    onCast(
      "shishu-onmitsugashira-juji-shuriken",
      { abilityId: idFor("8664"), source: "Shishu Onmitsugashira" },
      responses.getBehind(),
    ),
    onCast(
      "shishu-onmitsugashira-issen",
      { abilityId: idFor("8662"), source: "Shishu Onmitsugashira" },
      responses.tankBuster(),
    ),
    onCast(
      "shishu-onmitsugashira-huton",
      { abilityId: idFor("8663"), source: "Shishu Onmitsugashira" },
      callout("shishuOnmitsugashiraHuton"),
    ),
    onCast(
      "gorai-unenlightenment",
      { abilityId: "8534", source: "Gorai the Uncaged" },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    onCast(
      "gorai-brazen-ballad-purple",
      { abilityId: "8509", source: "Gorai the Uncaged" },
      callout("goraiBrazenBalladPurple"),
    ),
    onCast(
      "gorai-brazen-ballad-blue",
      { abilityId: "850A", source: "Gorai the Uncaged" },
      callout("goraiBrazenBalladBlue"),
    ),
    onCast(
      "gorai-torching-torment",
      { abilityId: "8532", source: "Gorai the Uncaged" },
      responses.tankBuster(),
    ),
    onCast(
      "gorai-impure-purgation-first-hit",
      { abilityId: "852F", source: "Gorai the Uncaged" },
      callout("goraiImpurePurgationFirstHit"),
    ),
    {
      id: "gorai-impure-purgation-second-hit",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("8531"), source: "Gorai the Uncaged" },
      suppressMs: 5000,
      response: responses.moveAway(),
    },
    onCast(
      "gorai-humble-hammer",
      { abilityId: idFor("8525"), source: "Gorai the Uncaged" },
      callout("goraiHumbleHammer"),
      { condition: isYou },
    ),
    onCast(
      "gorai-fighting-spirits",
      { abilityId: "852B", source: "Gorai the Uncaged" },
      responses.knockback({ severity: "info" }),
    ),
    {
      id: "gorai-fire-spread",
      eventKind: "ActionEffect",
      match: { abilityId: idFor("8511"), source: "Gorai the Uncaged" },
      suppressMs: 30000,
      response: responses.moveAway(),
    },
    onCast(
      "moko-kenki-release",
      { abilityId: idFor("85E0"), source: "Moko the Restless" },
      responses.aoe(),
    ),
    onCast(
      "moko-lateral-slice",
      { abilityId: idFor("85E3"), source: "Moko the Restless" },
      responses.tankBuster(),
    ),
    onCast(
      "moko-scarlet-auspice",
      { abilityId: idFor("85D1"), source: "Moko the Restless" },
      callout("mokoScarletAuspice"),
    ),
    onCast(
      "moko-azure-auspice",
      { abilityId: idFor("85D4"), source: "Moko the Restless" },
      callout("mokoAzureAuspice"),
    ),
    {
      id: "moko-azure-auspice-followup",
      eventKind: "ActionEffect",
      match: { abilityId: idFor("85D4"), source: "Moko the Restless" },
      suppressMs: 1000,
      alert: callout("mokoAzureAuspiceFollowup", { severity: "info" }),
    },
  ];
}
