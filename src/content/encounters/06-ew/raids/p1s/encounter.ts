import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
  shouldWarnForPhysicalTankBuster,
} from "$src/content/api";

type Shackle = { id: string; name: string; expiresAtMs: number };
type State = { close: Shackle | null; far: Shackle | null };

const source = "Erichthonios";
const fourfold = new Map([
  ["B45", "fourfoldClose1"],
  ["B46", "fourfoldClose2"],
  ["B47", "fourfoldClose3"],
  ["B6B", "fourfoldClose4"],
  ["B48", "fourfoldFar1"],
  ["B49", "fourfoldFar2"],
  ["B4A", "fourfoldFar3"],
  ["B6C", "fourfoldFar4"],
]);

function shackle({ event, state, world, nowMs }: RuleContext<"GainsEffect", State>) {
  const isClose = event.effectId === "AB6";
  const recipient = {
    id: event.targetId,
    name: event.target || "???",
    expiresAtMs: nowMs + event.durationMs,
  };
  const close = isClose ? recipient : state.close;
  const far = isClose ? state.far : recipient;
  const onYou = world.player.matches(recipient.id);
  const durationMs = Math.max(1, event.durationMs - 2000);
  const alerts = onYou
    ? [callout(isClose ? "closeShacklesOnYou" : "farShacklesOnYou", { durationMs })]
    : [];
  if (close === null || far === null || close.expiresAtMs <= nowMs || far.expiresAtMs <= nowMs) {
    return {
      alerts,
      state: { close: isClose ? recipient : null, far: isClose ? null : recipient },
    };
  }
  if (world.player.matches(close.id)) {
    alerts.push(
      callout("farShacklesOn", {
        severity: "info",
        durationMs,
        speechKey: undefined,
        values: { far: far.name },
      }),
    );
  } else if (world.player.matches(far.id)) {
    alerts.push(
      callout("closeShacklesOn", {
        severity: "info",
        durationMs,
        speechKey: undefined,
        values: { close: close.name },
      }),
    );
  } else {
    alerts.push(
      callout("shacklesOn", {
        severity: "info",
        durationMs,
        values: { close: close.name, far: far.name },
      }),
    );
  }
  return { alerts, state: { close: null, far: null } };
}

export const encounter = defineEncounter({
  id: "ew-raid-p1s",
  zoneId: "3EB",
  initialState: (): State => ({ close: null, far: null }),
  triggers: [
    {
      id: "tile-positions",
      on: {
        kind: "timelineCue",
        beforeMs: 3000,
        eventId: [
          "fight/opening/first-element-1353",
          "fight/opening/second-element-1464",
          "fight/opening/third-element-1573",
          "fight/opening/first-element-3586",
          "fight/opening/second-element-3696",
          "fight/opening/third-element-3806",
        ],
      },
      alert: callout("tilePositions", { severity: "info" }),
    },
    onCast("raidwide", { abilityId: ["662A", "6616", "6617"], source }, responses.aoe()),
    onCast(
      "flail-left-right",
      { abilityId: "65F6", source },
      responses.leftThenRight({ speechKey: "global.leftThenRightSpeech" }),
    ),
    onCast(
      "flail-right-left",
      { abilityId: "65F7", source },
      responses.rightThenLeft({ speechKey: "global.rightThenLeftSpeech" }),
    ),
    onCast(
      "flail-out-in",
      { abilityId: ["65F8", "65F9"], source },
      callout("flailOutIn", { speechKey: "global.outThenInSpeech" }),
    ),
    onCast(
      "flail-in-out",
      { abilityId: ["65FA", "65FB"], source },
      callout("flailInOut", { speechKey: "global.inThenOutSpeech" }),
    ),
    onCast("heavy-hand", { abilityId: "6629", source }, responses.tankBuster(), {
      condition: shouldWarnForPhysicalTankBuster,
    }),
    onCast("pitiless-grace", { abilityId: "660E", source }, callout("graceFlail")),
    onCast("pitiless-purgation", { abilityId: "660F", source }, callout("purgationFlail")),
    onCast(
      "intemperate-bottom",
      { abilityId: "661F", source },
      callout("bottomFirst", { severity: "info" }),
    ),
    onCast(
      "intemperate-top",
      { abilityId: "6620", source },
      callout("topFirst", { severity: "info" }),
    ),
    {
      id: "hot-cold-spell",
      eventKind: "GainsEffect",
      match: { effectId: ["AB3", "AB4"] },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [callout(event.effectId === "AB3" ? "hitByRed" : "hitByBlue")],
      }),
    },
    {
      id: "powerful-fire-light",
      eventKind: "GainsEffect",
      match: { effectId: "893" },
      postRun: ({ event }) => ({
        alerts: [callout(event.count === "14C" ? "standOnLight" : "standOnFire")],
      }),
    },
    {
      id: "shackles-of-time",
      eventKind: "GainsEffect",
      match: { effectId: "AB5" },
      postRun: ({ event, world }) => ({
        alerts: [
          world.player.matches(event.targetId)
            ? callout("oppositeParty")
            : callout("oppositePlayer", { values: { player: event.target || "???" } }),
        ],
      }),
    },
    {
      id: "aetherial-shackles",
      eventKind: "GainsEffect",
      match: { effectId: ["AB6", "AB7"] },
      postRun: shackle,
    },
    {
      id: "fourfold-shackles",
      eventKind: "GainsEffect",
      match: { effectId: ["B45", "B46", "B47", "B6B", "B48", "B49", "B4A", "B6C"] },
      condition: isYou,
      postRun: ({ event }) => {
        const key = fourfold.get(event.effectId);
        return key === undefined
          ? {}
          : { alerts: [callout(key, { durationMs: Math.max(1, event.durationMs) })] };
      },
    },
  ],
} satisfies EncounterDefinition<State>);
