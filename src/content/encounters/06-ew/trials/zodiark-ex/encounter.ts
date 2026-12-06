import {
  type EncounterTrigger,
  callout,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";

import { sigilTriggers } from "./arcane-sigils";
import { eclipseTriggers, emptyEclipse } from "./eclipse";
import { paradeigmaTriggers } from "./paradeigma";
import { type ZodiarkState, zodiark } from "./state";

const styx = {
  id: "styx",
  eventKind: "StartsUsing",
  match: { abilityId: "67F3", source: zodiark },
  postRun: ({ state }) => ({
    state: { ...state, styxCount: Math.min(state.styxCount + 1, 9) },
    alerts: [callout("styx", { values: { count: state.styxCount } })],
  }),
} satisfies EncounterTrigger<ZodiarkState>;

// Successful adds follow four Paradeigmas, the first Styx, and the first Adikia.
const addsCleared = {
  id: "adds-cleared-progress",
  eventKind: "ActionEffect",
  match: { abilityId: "67E9", source: zodiark },
  updateState: ({ state }) => ({
    ...state,
    paradeigmaNumber: Math.max(state.paradeigmaNumber, 4),
    styxCount: Math.max(state.styxCount, 7),
    seenAdikia: true,
  }),
} satisfies EncounterTrigger<ZodiarkState>;

export const encounter = defineEncounter({
  id: "ew-trial-zodiark-ex",
  zoneId: "3E1",
  initialState: (): ZodiarkState => ({
    paradeigmaNumber: 0,
    animalLocations: [],
    firebarFlags: null,
    lastSigilDir: null,
    portalRevision: 0,
    frontSigils: [],
    firstLaser: null,
    seenAdikia: false,
    styxCount: 6,
    eclipse: emptyEclipse(),
  }),
  triggers: [
    onCast(
      "ania",
      { abilityId: "6B63", source: zodiark },
      responses.tankBusterSwap({ swapWithoutTarget: true }),
    ),
    onCast("kokytos", { abilityId: "6C60", source: zodiark }, responses.bigAoe()),
    onCast("phobos", { abilityId: "67F0", source: zodiark }, callout("global.bleedAoe")),
    {
      id: "algedon-knockback",
      eventKind: "StartsUsing",
      match: { abilityId: "67EE", source: zodiark },
      delayMs: 3000,
      response: responses.knockback(),
    },
    styx,
    addsCleared,
    {
      id: "roiling-darkness",
      eventKind: "AddedCombatant",
      match: { name: "Roiling Darkness" },
      suppressMs: 1000,
      alert: callout("killAdds"),
    },
    ...paradeigmaTriggers,
    ...sigilTriggers,
    ...eclipseTriggers,
  ],
});
