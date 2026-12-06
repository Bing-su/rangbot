import {
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import {
  type State,
  haloneMechanics,
  menphinaMechanics,
  nophicaMechanics,
  nymeiaMechanics,
} from "./mechanics";

const nophica = "Nophica";
const halone = "Halone";
const menphina = "Menphina";
const nymeia = "Nymeia";
const althyk = "Althyk";
const ktenos = "Euphrosynos Ktenos";
const behemoth = "Euphrosynos Behemoth";
const arrowDirections = new Map([
  ["0182", "Back"],
  ["0183", "Front"],
  ["0184", "Left"],
  ["0185", "Right"],
]);

const castBusters = [
  { id: "heavens-earth", source: nophica, abilityId: "7C23" },
  { id: "spears-three", source: halone, abilityId: "7D78" },
];
const groupedBusters = castBusters.flatMap(
  ({ id, source, abilityId }): EncounterTrigger<State>[] => [
    {
      id: `${id}-on-you`,
      eventKind: "StartsUsing",
      match: { abilityId, source },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, busters: { ...state.busters, [id]: true } }),
      alert: callout("global.tankBusterOnYou"),
    },
    {
      id,
      eventKind: "StartsUsing",
      match: { abilityId, source },
      delayMs: 300,
      suppressMs: 5000,
      postRun: ({ state }) => ({
        state: { ...state, busters: { ...state.busters, [id]: false } },
        alerts: state.busters[id] === true ? [] : [callout("tankBusters", { severity: "info" })],
      }),
    },
  ],
);

export const encounter = defineEncounter({
  id: "ew-alliance-euphrosyne",
  zoneId: "45E",
  initialState: (): State => ({
    march: null,
    spinner: null,
    hydro: [],
    hydroRepeatKnown: false,
    pendingHydro: null,
    tetra: [],
    tetraResolved: false,
    tetraAction: null,
    iceDartUntil: 0,
    claw: null,
    busters: {},
  }),
  triggers: [
    onCast(
      "nophica-raidwide",
      { abilityId: ["7C24", "7C1D", "7C1E", "7C19"], source: nophica },
      responses.aoe(),
    ),
    onCast("furrow", { abilityId: "7C16", source: nophica }, responses.stack()),
    ...nophicaMechanics,
    ...groupedBusters,
    {
      id: "roaring-rumble",
      eventKind: "StartsUsing",
      match: { abilityId: "7D3B", source: ktenos },
      suppressMs: 5000,
      response: responses.aoe(),
    },
    onCast("sweeping-gouge", { abilityId: "7D39", source: ktenos }, responses.tankBuster(), {
      condition: isYou,
    }),
    onCast(
      "localized-maelstrom",
      { abilityId: "7D37", source: behemoth },
      responses.sharedTankBuster(),
    ),
    onCast("trounce", { abilityId: "7D38", source: behemoth }, callout("awayFromFront")),
    ...nymeiaMechanics,
    onCast("axioma", { abilityId: "7A47", source: althyk }, responses.aoe()),
    onCast(
      "hydroptosis",
      { abilityId: "7A44", source: nymeia },
      callout("spreadAvoidPurple", { severity: "info" }),
    ),
    onCast("inexorable-pull", { abilityId: "7A42", source: althyk }, callout("standInPurple")),
    onCast("petrai", { abilityId: "7A48", source: althyk }, responses.sharedTankBuster()),
    {
      id: "rapid-sever",
      eventKind: "StartsUsing",
      match: { abilityId: "7D3C", source: ktenos },
      condition: isYou,
      suppressMs: 5000,
      response: responses.tankBuster(),
    },
    onCast("rain-of-spears", { abilityId: "7D79", source: halone }, responses.aoe()),
    ...haloneMechanics,
    onCast(
      "doom-spear",
      { abilityId: "80AD", source: halone },
      callout("global.getTowers", { severity: "info" }),
    ),
    {
      id: "thousandfold-thrust",
      eventKind: "headMarker",
      match: { markerId: ["0182", "0183", "0184", "0185"], target: halone },
      postRun: ({ event }) => {
        const direction = arrowDirections.get(event.markerId);
        return direction === undefined ? {} : { alerts: [callout(`tetra.${direction}`)] };
      },
    },
    onCast("wrath-of-halone", { abilityId: "7D63", source: halone }, callout("avoidRing")),
    onCast("blue-moon", { abilityId: ["7BFA", "7BFB"], source: menphina }, responses.aoe()),
    {
      id: "single-moon",
      eventKind: "ActionEffect",
      match: { abilityId: ["7BB8", "7BC2"], source: menphina },
      alert: callout("sidesOfMoon"),
    },
    {
      id: "quadruple-moon",
      eventKind: "ActionEffect",
      match: { abilityId: ["7BB9", "7BC3"], source: menphina },
      alert: callout("darkMoon", { severity: "info" }),
    },
    onCast(
      "midnight-frost-front",
      { abilityId: ["7BCC", "7BD0"], source: menphina },
      callout("tetra.Front"),
    ),
    onCast(
      "midnight-frost-back",
      { abilityId: ["7BCB", "7BCF"], source: menphina },
      responses.getBehind(),
    ),
    ...menphinaMechanics,
    {
      id: "lunar-kiss-on-you",
      eventKind: "headMarker",
      match: { markerId: "019C" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, busters: { ...state.busters, lunarKiss: true } }),
      alert: callout("tankLaserOnYou"),
    },
    {
      id: "lunar-kiss",
      eventKind: "headMarker",
      match: { markerId: "019C" },
      delayMs: 300,
      suppressMs: 5000,
      postRun: ({ state }) => ({
        state: { ...state, busters: { ...state.busters, lunarKiss: false } },
        alerts:
          state.busters.lunarKiss === true ? [] : [callout("avoidTankLaser", { severity: "info" })],
      }),
    },
    onCast(
      "winter-halo",
      { abilityId: ["7BC6", "7BE8", "7BE9", "7F0E", "7F0F", "7BDB", "7BDC"], source: menphina },
      callout("global.getIn"),
    ),
    onCast("keen-moonbeam", { abilityId: "7BF4", source: menphina }, responses.spread(), {
      condition: isYou,
    }),
    onCast("moonset-rays", { abilityId: "80FA", source: menphina }, responses.stack()),
  ],
} satisfies EncounterDefinition<State>);
