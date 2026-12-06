import {
  type EncounterDefinition,
  callout,
  classifyTarget,
  defineEncounter,
  onCast,
  responses,
  tankCleaveCue,
} from "$src/content/api";
import {
  type PersonalTargetWindow,
  collectPersonalTarget,
} from "$src/content/encounters/06-ew/trials/personal-target-window";

import { diffractiveLaserEvents, homingLaserEvents, vulcanBurstEvents } from "./cue-events";

const boss = "The Ultima Weapon";
const homingTiming = { collectMs: 500, suppressMs: 5000 };
const homingAetheroplasm = { abilityId: "6F07" };
const aethericBoom = { abilityId: "6EF6", source: boss };
const boomOrbDirections = ["boomCardinals", "boomNorthSouthFirst", "boomIntercardinals"] as const;

type State = { homing: PersonalTargetWindow | null; boomCasts: number };

export const encounter = defineEncounter({
  id: "ew-trial-ultima-un",
  zoneId: "40B",
  initialState: (): State => ({ homing: null, boomCasts: 0 }),
  triggers: [
    {
      id: "homing-lasers",
      on: { kind: "timelineCue", eventId: homingLaserEvents, beforeMs: 4000 },
      alert: callout("homingLasers"),
    },
    {
      id: "diffractive-laser",
      on: { kind: "timelineCue", eventId: diffractiveLaserEvents, beforeMs: 4000 },
      alert: tankCleaveCue(),
    },
    {
      id: "vulcan-burst",
      on: { kind: "timelineCue", eventId: vulcanBurstEvents, beforeMs: 5000 },
      alert: callout("meleeKnockback", { severity: "info" }),
    },
    onCast("tank-purge", { abilityId: "6EF9", source: boss }, responses.bigAoe()),
    {
      id: "viscous-aetheroplasm",
      eventKind: "GainsEffect",
      match: { effectId: "171", count: "04" },
      condition: ({ world }) => world.player.isRole("tank"),
      alert: callout("global.tankSwap"),
    },
    {
      id: "homing-aetheroplasm-targets",
      eventKind: "ActionEffect",
      match: homingAetheroplasm,
      updateState: ({ event, state, world, nowMs }) => {
        // The mark rows may come from different unnamed actors in the same mechanic use.
        const homing = collectPersonalTarget(
          state.homing,
          nowMs,
          world.player.matches(event.targetId),
          homingTiming,
        );
        return homing === state.homing ? state : { ...state, homing };
      },
    },
    {
      id: "homing-aetheroplasm",
      eventKind: "ActionEffect",
      match: homingAetheroplasm,
      delayMs: homingTiming.collectMs,
      suppressMs: homingTiming.suppressMs,
      postRun: ({ event, state, world }) => {
        const { relation } = classifyTarget({ event, world });
        let messageKey = "checkHomingTarget";
        if (state.homing?.onSelf === true || relation === "self") {
          messageKey = "homingOnYou";
        } else if (relation === "other") {
          messageKey = "avoidHomingAetheroplasm";
        }
        return { alerts: [callout(messageKey, { severity: "info" })] };
      },
    },
    {
      id: "aetheric-boom-orbs",
      eventKind: "StartsUsing",
      match: aethericBoom,
      postRun: ({ state }) => {
        // The source counts cast receipts. Effect rows use the same ID and do not advance it.
        const direction = boomOrbDirections[state.boomCasts];
        if (direction === undefined) {
          return {};
        }
        return {
          state: { ...state, boomCasts: state.boomCasts + 1 },
          alerts: [callout(direction, { severity: "alarm" })],
        };
      },
    },
    onCast("aetheric-boom-knockback", aethericBoom, responses.knockback()),
  ],
} satisfies EncounterDefinition<State>);
