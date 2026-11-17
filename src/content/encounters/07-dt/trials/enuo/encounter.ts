import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  isYou,
  responses,
} from "$src/content/api";

import { positionTriggers } from "./positions";
import type { State } from "./state";

const boss = "Enuo";

function killAdds({ state }: Pick<RuleContext<"NameToggle", State>, "state">) {
  return state.addsAnnounced
    ? {}
    : {
        state: { ...state, addsAnnounced: true },
        alerts: [callout("killAdds", { severity: "info" })],
      };
}

const encounter = {
  id: "dt-trial-enuo",
  zoneId: "551",
  initialState: (): State => ({
    rotation: "clockwise",
    portals: [],
    flareTargets: [],
    addsAnnounced: false,
  }),
  triggers: [
    {
      id: "meteorain",
      eventKind: "StartsUsing",
      match: { abilityId: "C333", source: boss },
      response: responses.aoe({ durationMs: 4700 }),
    },
    {
      id: "almagest",
      eventKind: "StartsUsing",
      match: { abilityId: "C308", source: boss },
      response: responses.aoe({ durationMs: 5000 }),
    },
    {
      id: "lightless-world",
      eventKind: "StartsUsing",
      match: { abilityId: "C327", source: boss },
      response: responses.bigAoe({ durationMs: 8300 }),
    },
    {
      id: "deep-freeze",
      eventKind: "StartsUsing",
      match: { abilityId: "C32E", source: boss },
      delayMs: 100,
      task: { key: () => "flares", policy: "once" },
      updateState: ({ state, event }) =>
        state.flareTargets.includes(event.targetId)
          ? state
          : { ...state, flareTargets: [...state.flareTargets, event.targetId] },
      postRun: ({ state, world }) => {
        const { flareTargets } = state;
        const next = { ...state, flareTargets: [] };
        if (flareTargets.length < 2) {
          return { state: next, diagnostic: "insufficientEvidence" };
        }
        const personal = flareTargets.some((id) => world.player.matches(id));
        return {
          state: next,
          alerts: [
            callout(personal ? "tankFlareOnYou" : "awayFromFlares", {
              severity: "info",
              durationMs: 6000,
            }),
          ],
        };
      },
    },
    {
      id: "shrouded-holy",
      eventKind: "StartsUsing",
      match: { abilityId: "C32F", source: boss },
      response: responses.stack({ durationMs: 5000 }),
    },
    {
      id: "dimension-zero",
      eventKind: "headMarker",
      match: { markerId: "02CF" },
      condition: ({ event }) => /^1[0-9A-F]{7}$/i.test(event.data0 ?? ""),
      postRun: ({ world, event }) => {
        const target = world.actor(event.data0);
        const name = world.partyRoster()?.event.party.find(({ id }) => target.matches(id))?.name;
        const options = { severity: "info", durationMs: 7700 } as const;
        if (name !== undefined && name !== null && name !== "") {
          return {
            alerts: [callout("global.stackOnPlayer", { ...options, values: { player: name } })],
          };
        }
        const key = world.player.matches(event.data0) ? "global.stackOnYou" : "global.stackMarker";
        return { alerts: [callout(key, options)] };
      },
    },
    {
      id: "endless-chase",
      eventKind: "Tether",
      match: { id: ["0194", "0195"] },
      condition: isYou,
      postRun: ({ event }) => {
        const durationMs = event.id === "0194" ? 13800 : 13300;
        return {
          alerts: [
            callout("chasingPuddle", { severity: "info", durationMs, countdownMs: durationMs }),
          ],
        };
      },
    },
    {
      id: "meltdown",
      eventKind: "StartsUsing",
      match: { abilityId: "C32A", source: boss },
      alert: callout("baitThenSpread", { severity: "info" }),
    },
    {
      id: "silent-torrent",
      eventKind: "StartsUsingExtra",
      match: { id: "C317" },
      alert: callout("avoidLineEnds"),
    },
    {
      id: "looming-emptiness",
      eventKind: "StartsUsing",
      match: { abilityId: "C33D", source: "Looming Shadow" },
      alert: callout("awayFromProximity", { severity: "info" }),
    },
    {
      id: "add-spawn",
      eventKind: "NameToggle",
      match: { name: "Looming Shadow", toggle: "01" },
      postRun: killAdds,
    },
    {
      id: "add-spawn-after-impact",
      eventKind: "ActionEffect",
      match: { abilityId: "C33D", source: "Looming Shadow" },
      // The native host has the impact but does not emit NameToggle. The source schedules targetability one second later.
      delayMs: 1000,
      task: { key: () => "spawn", policy: "once" },
      postRun: killAdds,
    },
    {
      id: "beacon-spawn",
      eventKind: "MapEffect",
      match: { flags: "00020001", location: "03" },
      suppressMs: 9999000,
      alert: callout("killBeacon", { severity: "info" }),
    },
    ...positionTriggers,
  ],
} satisfies EncounterDefinition<State>;

export { encounter };
