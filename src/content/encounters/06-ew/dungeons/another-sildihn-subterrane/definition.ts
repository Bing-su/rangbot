import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";

import { actionFor } from "./actions";
import { gladiatorTriggers, initialGladiator } from "./gladiator";
import { initialShadow, shadowcasterTriggers } from "./shadowcaster";
import { initialSilkie, silkieTriggers } from "./silkie";
import type { State } from "./state";

export function createEncounter(savage: boolean): ReturnType<typeof defineEncounter> {
  const action = actionFor(savage);
  const belladonna = "Aqueduct Belladonna";
  const kaluk = "Aqueduct Kaluk";
  const udumbara = "Aqueduct Udumbara";
  const dullahan = "Sil'dihn Dullahan";
  const armor = "Sil'dihn Armor";
  return defineEncounter({
    id: savage
      ? "ew-dungeon-another-sildihn-subterrane-savage"
      : "ew-dungeon-another-sildihn-subterrane",
    zoneId: savage ? "434" : "433",
    initialState: () => ({
      silkie: initialSilkie(),
      gladiator: initialGladiator(),
      shadow: initialShadow(),
    }),
    triggers: [
      onCast(
        "atropine-spore",
        { abilityId: action("7960"), source: belladonna },
        callout("global.getIn"),
      ),
      onCast(
        "frond-affront",
        { abilityId: action("7961"), source: belladonna },
        callout("global.lookAway"),
      ),
      onCast(
        "deracinator",
        { abilityId: action("7962"), source: belladonna },
        responses.tankBuster(),
      ),
      onCast("left-sweep", { abilityId: action("7964"), source: kaluk }, responses.goRight()),
      onCast("right-sweep", { abilityId: action("7963"), source: kaluk }, responses.goLeft()),
      onCast("creeping-ivy", { abilityId: action("7965"), source: kaluk }, responses.getBehind()),
      onCast("honeyed-left", { abilityId: action("795B"), source: udumbara }, responses.goRight()),
      onCast("honeyed-right", { abilityId: action("795C"), source: udumbara }, responses.goLeft()),
      onCast(
        "honeyed-front",
        { abilityId: action("795D"), source: udumbara },
        responses.getBehind(),
      ),
      onCast(
        "arboreal-storm",
        { abilityId: action("7957"), source: "Aqueduct Dryad" },
        callout("global.getOut"),
      ),
      ...silkieTriggers(action),
      onCast(
        "infernal-pain",
        { abilityId: action("7969"), source: dullahan },
        callout("global.bleedAoe", { severity: "info" }),
      ),
      onCast(
        "blighted-gloom",
        { abilityId: action("7966"), source: dullahan },
        callout("global.getOut"),
      ),
      onCast(
        "kings-will",
        { abilityId: action("7968"), source: dullahan },
        callout("bigAutos", { severity: "info" }),
      ),
      onCast(
        "hells-nebula",
        { abilityId: action("796C"), source: armor },
        callout("hpToOne", { severity: "info" }),
        {
          condition: ({ world }) => world.player.isRole("healer") || world.player.isJob("BLU"),
        },
      ),
      onCast(
        "infernal-weight",
        { abilityId: action("796B"), source: armor },
        callout("weightAoeIn", { severity: "info" }),
      ),
      onCast("dominion-slash", { abilityId: action("796A"), source: armor }, responses.getBehind()),
      ...gladiatorTriggers(action),
      ...shadowcasterTriggers(action),
    ],
  } satisfies EncounterDefinition<State>);
}
