import { type EncounterTriggers, callout, onCast, responses } from "$src/content/api";

import type { ActionId } from "./actions";
import type { State } from "./state";
export function ordinaryRules(idFor: ActionId): EncounterTriggers<State> {
  return [
    onCast(
      "kiwakin-sharp-strike",
      { abilityId: idFor("8C63"), source: "Aloalo Kiwakin" },
      responses.tankBuster(),
    ),
    onCast(
      "kiwakin-tail-screw",
      { abilityId: idFor("8BB8"), source: "Aloalo Kiwakin" },
      responses.moveAway(),
    ),
    onCast(
      "snipper-water-iii",
      { abilityId: idFor("8C64"), source: "Aloalo Snipper" },
      responses.stack(),
    ),
    onCast(
      "snipper-bubble-shower",
      { abilityId: idFor("8BB9"), source: "Aloalo Snipper" },
      callout("backThenFront", { severity: "info" }),
    ),
    {
      id: "snipper-crab-dribble",
      eventKind: "ActionEffect",
      match: { abilityId: idFor("8BB9"), source: "Aloalo Snipper" },
      suppressMs: 5000,
      alert: callout("global.goFront", { severity: "info" }),
    },
    onCast(
      "ray-hydrocannon",
      { abilityId: idFor("8BBD"), source: "Aloalo Ray" },
      responses.getBehind(),
    ),
    onCast(
      "ray-expulsion",
      { abilityId: idFor("8BBF"), source: "Aloalo Ray" },
      callout("global.getOut"),
    ),
    onCast(
      "ray-electric-whorl",
      { abilityId: idFor("8BBE"), source: "Aloalo Ray" },
      callout("global.getUnder", { severity: "info" }),
    ),
    onCast(
      "monk-cross-attack",
      { abilityId: idFor("8BBB"), source: "Aloalo Monk" },
      responses.tankBuster(),
    ),
    onCast(
      "ketuduke-tidal-roar",
      { abilityId: "8AD4", source: "Ketuduke" },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    onCast(
      "ketuduke-bubble-net",
      { abilityId: ["8AC5", "8AAD"], source: "Ketuduke" },
      responses.aoe(),
    ),
    onCast(
      "wood-golem-ovation",
      { abilityId: idFor("8BC1"), source: "Aloalo Wood Golem" },
      responses.getBehind({ severity: "info" }),
    ),
    onCast(
      "islekeeper-gravity-force",
      { abilityId: idFor("8BC5"), source: "Aloalo Islekeeper" },
      responses.stack(),
    ),
    onCast(
      "islekeeper-isle-drop",
      { abilityId: idFor("8C6F"), source: "Aloalo Islekeeper" },
      callout("islekeeperIsleDrop", { severity: "info" }),
    ),
    onCast(
      "islekeeper-ancient-quaga",
      { abilityId: idFor("8C4E"), source: "Aloalo Islekeeper" },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    onCast("lala-inferno-theorem", { abilityId: idFor("88AE"), source: "Lala" }, responses.aoe()),
    onCast(
      "lala-strategic-strike",
      { abilityId: idFor("88AD"), source: "Lala" },
      responses.tankBuster(),
    ),
    onCast("statice-aero-iv", { abilityId: idFor("8949"), source: "Statice" }, responses.aoe()),
    onCast(
      "statice-shocking-abandon",
      { abilityId: idFor("8948"), source: "Statice" },
      responses.tankBuster(),
    ),
  ];
}
