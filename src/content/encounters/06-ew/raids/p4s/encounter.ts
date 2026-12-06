import { type EncounterDefinition, callout, defineEncounter } from "$src/content/api";

import { actTriggers } from "./acts";
import { pinaxTriggers } from "./pinax";
import type { State } from "./state";

const opposite = { E: "W", W: "E" } as const;
const kickCues = [
  "fight/acts/kothornos-kick-1-11633",
  "fight/acts/kothornos-kick-2-11735",
] as const;

export const encounter = defineEncounter({
  id: "ew-raid-p4s",
  zoneId: "3F1",
  initialState: (): State => ({
    bloodrakes: 0,
    secondBloodrakeEndsAt: null,
    bloodrakeActions: {},
    beloneCoilsTwo: false,
    tetherRole: null,
    debuffRole: null,
    hasRoleCall: false,
    ignoreChlamys: false,
    pinaxCount: 0,
    wellShiftKnockback: false,
    act: null,
    markerOffset: null,
    markers: {},
    hesperosIds: [],
    thornIds: [],
    safeSpotAct: null,
    jumpSide: null,
    actFourCalled: false,
    impulse: { action: null, ordinal: 0, called: false },
    curtainGroup: 0,
    curtainBreaks: 0,
  }),
  triggers: [
    ...pinaxTriggers,
    ...actTriggers,
    {
      id: "dark-design",
      on: { kind: "timelineCue", beforeMs: 5000, eventId: "fight/acts/dark-design-11137" },
      alert: callout("darkDesign", { severity: "info" }),
    },
    {
      id: "kothornos-quake",
      on: {
        kind: "timelineCue",
        beforeMs: 5000,
        eventId: ["fight/acts/kothornos-quake-1-11674", "fight/acts/kothornos-quake-2-11775"],
      },
      alert: callout("baitQuake", { severity: "info" }),
    },
    {
      id: "hemitheos-water",
      on: { kind: "timelineCue", beforeMs: 5000, eventId: "fight/acts/hemitheos-s-water-iv-11702" },
      alert: callout("middleKnockback"),
    },
    {
      id: "unknown-kothornos",
      on: { kind: "timelineCue", beforeMs: 5300, eventId: kickCues },
      condition: ({ state }) => state.jumpSide === null,
      alert: callout("baitJump", { severity: "info" }),
    },
    ...kickCues.flatMap((eventId, index) =>
      (["E", "W"] as const).map((side) => ({
        id: `kothornos-${index}-${side}`,
        on: { kind: "timelineCue" as const, beforeMs: 5300, eventId },
        condition: ({ state }: { state: Readonly<State> }) => state.jumpSide === side,
        alert: callout(`baitJump${index === 0 ? opposite[side] : side}`, { severity: "info" }),
      })),
    ),
  ],
} satisfies EncounterDefinition<State>);
