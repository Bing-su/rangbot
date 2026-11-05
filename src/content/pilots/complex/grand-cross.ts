import type { EncounterDefinition } from "$src/content/authoring";
/* oxlint-disable unicorn/no-array-sort -- Sort only the newly allocated player list. */
import { type Immutable, produce } from "immer";
import { z } from "zod";

import { messages } from "./messages";
import type { Language } from "./messages";

type Alert = ReturnType<typeof messages.spokenAlert>;
type State = {
  count: number;
  earlyDone: Record<string, boolean>;
  effects: Record<string, Record<string, number>>;
  entropy?: boolean;
  firstShort?: boolean;
  fluid?: boolean;
  truths: boolean[];
  truthSeen: Record<string, number>;
};
interface Options {
  language: Language;
  playerId: string;
}

const optionsSchema = z.strictObject({
    language: z.enum(["en", "ko"]),
    playerId: z
      .string()
      .regex(/^[0-9a-f]{1,8}$/i)
      .transform((id) => id.toUpperCase()),
  }),
  initial = (): State => ({ count: 0, earlyDone: {}, effects: {}, truthSeen: {}, truths: [] }),
  bucket = (id: string, durationMs: number): string => {
    const seconds = durationMs / 1000;
    switch (id) {
      case "15A7": {
        return seconds < 61 ? "shortShriek" : "longShriek";
      }
      case "15A8": {
        return seconds < 52 ? "shortFork" : "longFork";
      }
      case "15A9": {
        return seconds < 52 ? "shortWater" : "longWater";
      }
      case "15AA": {
        if (seconds < 37) {
          return "secondShortBomb";
        }
        if (seconds < 52) {
          return "firstShortBomb";
        }
        if (seconds < 62) {
          return "secondLongBomb";
        }
        return "firstLongBomb";
      }
      case "1317":
      case "15A5": {
        return "white";
      }
      case "1318":
      case "15A6": {
        return "black";
      }
      case "1558":
      case "566": {
        return "death";
      }
      case "1C6": {
        return "field";
      }
      default: {
        return "other";
      }
    }
  },
  truth = (data: Immutable<State>, short: boolean): boolean | undefined => {
    if (data.firstShort === undefined) {
      return undefined;
    }
    return data.truths[short === data.firstShort ? 0 : 2];
  },
  gaze = (data: Immutable<State>, options: Options, short: boolean): readonly Alert[] => {
    const real = truth(data, short),
      slot = short ? "shortShriek" : "longShriek",
      players = Object.entries(data.effects)
        .filter(([, effects]) => effects[slot] !== undefined)
        .map(([player]) => player)
        .sort();
    if (real === undefined || players.length === 0) {
      return [];
    }
    return [
      messages.spokenAlert(`grand-cross/${slot}`, "gaze", {
        action: messages.word(options.language, real ? "lookAway" : "lookAt"),
        players: players.join(", "),
      }),
    ];
  },
  personal = (
    data: Immutable<State>,
    options: Options,
    short: boolean,
    order: number,
  ): readonly Alert[] => {
    const own = data.effects[options.playerId] ?? {},
      prefix = short ? "short" : "long",
      real = truth(data, short),
      fork = own[`${prefix}Fork`] !== undefined,
      water = own[`${prefix}Water`] !== undefined,
      alerts: Alert[] = [];
    if (real !== undefined && (fork || water)) {
      const action = fork === real ? "spreadAction" : "stack";
      alerts.push(
        messages.spokenAlert(`grand-cross/${prefix}`, "personal", {
          action: messages.word(options.language, action),
          order,
        }),
      );
    }
    for (const [index, group] of ["first", "second"].entries()) {
      const bombKey = `${group}${short ? "Short" : "Long"}Bomb`,
        bombTruth = data.truths[index * 2];
      if (own[bombKey] !== undefined && bombTruth !== undefined) {
        alerts.push(
          messages.spokenAlert(`grand-cross/${bombKey}`, "personal", {
            action: messages.word(options.language, bombTruth ? "stop" : "move"),
            order,
          }),
        );
      }
    }
    if (own[`${prefix}Shriek`] !== undefined) {
      alerts.push(...gaze(data, options, short));
    }
    return alerts;
  },
  laser = (data: Immutable<State>, options: Options, castId: string) => {
    const own = data.effects[options.playerId] ?? {},
      white = own.white !== undefined,
      black = own.black !== undefined,
      death = own.death !== undefined,
      field = own.field !== undefined;
    if (white === black || death === field) {
      return messages.unavailable("grand-cross/laser", "one wound and death/field required");
    }
    const real = ["C392", "C393"].includes(castId),
      blueLeft = ["C393", "C3A2"].includes(castId),
      keep = death === real,
      blue = keep ? black : white,
      direction = blue === blueLeft ? "left" : "right";
    return {
      alerts: [
        messages.spokenAlert("grand-cross/laser", "laser", {
          color: messages.word(options.language, blue ? "blue" : "purple"),
          direction: messages.word(options.language, direction),
        }),
        ...personal(data, options, true, 1),
      ],
    };
  },
  outputMessages = ["unknown", "raidwide", "gaze", "personal", "laser", "wound", "bomb"],
  define = (raw: unknown, zoneId: string) => {
    const options = optionsSchema.parse(raw),
      { language, playerId } = options;
    return {
      id: "grand-cross",
      zoneId: zoneId,

      initialState: initial,
      triggers: [
        {
          id: "gc-timeline-label",
          on: messages.cue(["grandCross1", "grandCross2", "grandCross3"]),
          alert: {
            messageKey: "raidwide",
            speechKey: "raidwide",
            severity: "info",
            outputId: "grand-cross/timeline",
          },
        },
        {
          id: "gc-truth",
          eventKind: "GainsEffect",
          match: { count: ["45F", "460", "461", "462"], effectId: "808" },
          updateState: ({ state, event, nowMs }) =>
            produce(state, (data) => {
              const signature = `${event.targetId}/${event.count}`,
                seen = data.truthSeen[signature];
              if (seen !== undefined && nowMs - seen < 1000) {
                return;
              }
              data.truthSeen[signature] = nowMs;
              if (data.truths.length < 4) {
                data.truths.push(event.count === "460" || event.count === "462");
              }
            }),
        },
        {
          id: "gc-count",
          eventKind: "StartsUsing",
          match: { abilityId: "BB14" },
          suppressMs: 1000,
          updateState: ({ state }) =>
            produce(state, (data) => {
              data.count += 1;
            }),
        },
        {
          id: "gc-raidwide",
          eventKind: "StartsUsing",
          match: { abilityId: "BB14" },
          delayMs: ({ event }) => event.castTimeMs - 5000,
          suppressMs: 1000,
          task: { key: () => "default" },
          outputMessages,
          postRun: () => ({
            alerts: [messages.spokenAlert("grand-cross/raidwide", "raidwide", {})],
          }),
        },
        {
          id: "gc-effects",
          eventKind: "GainsEffect",
          match: {
            effectId: [
              "15A7",
              "15A8",
              "15A9",
              "15AA",
              "1317",
              "1318",
              "15A5",
              "15A6",
              "1558",
              "566",
              "1C6",
            ],
          },
          updateState: ({ state, event }) =>
            produce(state, (data) => {
              const name = bucket(event.effectId, event.durationMs),
                effects = data.effects[event.targetId] ?? {};
              data.effects[event.targetId] = effects;
              effects[name] = event.durationMs;
              if (event.effectId === "15A8" && data.firstShort === undefined) {
                data.firstShort = event.durationMs < 52_000;
              }
            }),
        },
        {
          id: "gc-early",
          eventKind: "GainsEffect",
          match: { effectId: ["15A7", "15A8", "15A9", "15AA"], targetId: playerId },
          condition: ({ state: data }) =>
            data.count <= 2 && data.earlyDone[data.count < 2 ? "first" : "third"] !== true,
          delayMs: 100,
          task: { key: ({ capture }) => String(capture.set), policy: "once" },
          // Keep the set identity even if another BB14 arrives before the warning.
          capture: ({ state }) => ({ set: state.count < 2 ? "first" : "third" }),
          outputMessages,
          postRun: ({ capture, state }) => {
            const short = state.firstShort === (capture.set === "first"),
              alerts = personal(state, options, short, short ? 1 : 2);
            return {
              alerts: [
                messages.spokenAlert("grand-cross/early-raidwide", "raidwide", {}),
                ...alerts,
              ],
              state: produce(state, (draft) => {
                draft.earlyDone[String(capture.set)] = true;
              }),
            };
          },
        },
        {
          id: "gc-wound",
          eventKind: "GainsEffect",
          match: {
            effectId: ["1317", "1318", "15A5", "15A6", "1558", "566", "1C6"],
            targetId: playerId,
          },
          delayMs: 100,
          task: { key: () => "default", policy: "once" },
          outputMessages,
          postRun: ({ state: data }) => {
            const own = data.effects[playerId] ?? {},
              white = own.white !== undefined,
              black = own.black !== undefined,
              death = own.death !== undefined,
              field = own.field !== undefined;
            if (white === black || death === field) {
              return messages.unavailable(
                "grand-cross/wound",
                "one wound and death/field required",
              );
            }
            return {
              alerts: [
                messages.spokenAlert(
                  "grand-cross/wound",
                  "wound",
                  {
                    color: messages.word(language, white ? "purple" : "blue"),
                    status: messages.word(language, death ? "deathStatus" : "fieldStatus"),
                  },
                  "info",
                ),
              ],
            };
          },
        },
        {
          id: "gc-ultima",
          eventKind: "StartsUsing",
          match: { abilityId: "C24A" },
          outputMessages,
          postRun: ({ state: data }) => ({
            alerts: [
              messages.spokenAlert("grand-cross/ultima", "raidwide", {}, "alarm"),
              ...(data.entropy === false ? personal(data, options, false, 2) : []),
            ],
          }),
        },
        {
          id: "gc-laser",
          eventKind: "StartsUsing",
          match: { abilityId: ["C392", "C393", "C3A1", "C3A2"] },
          outputMessages,
          postRun: ({ state: data, event }) => laser(data, options, event.abilityId),
        },
        {
          id: "gc-short",
          eventKind: "Ability",
          match: { abilityId: ["C394", "C395"] },
          suppressMs: 1000,
          outputMessages,
          postRun: ({ state: data }) => ({
            alerts: personal(data, options, true, 1),
            retract: ["grand-cross/laser"],
          }),
        },
        {
          id: "gc-bomb",
          eventKind: "GainsEffect",
          match: { effectId: "15AA", targetId: playerId },
          delayMs: ({ event }) => event.durationMs - 3000,
          task: { key: ({ event }) => bucket(event.effectId, event.durationMs) },
          outputMessages,
          postRun: ({ state: data, event }) => {
            const duration = event.durationMs,
              first = duration > 75_000 || (duration > 50_000 && duration < 52_000),
              real = data.truths[first ? 0 : 2];
            if (real === undefined) {
              return messages.unavailable("grand-cross/bomb", "bomb truth unavailable");
            }
            return {
              alerts: [
                messages.spokenAlert(
                  "grand-cross/bomb",
                  "bomb",
                  { action: messages.word(language, real ? "stop" : "move") },
                  "alarm",
                ),
              ],
            };
          },
        },
        {
          id: "gc-chaos",
          eventKind: "GainsEffect",
          match: { effectId: ["15AB", "15AC"] },
          updateState: ({ state, event }) =>
            produce(state, (data) => {
              const duration = event.durationMs,
                second = event.effectId === "15AB" ? duration > 46_000 : duration > 83_000,
                real = data.truths[second ? 1 : 3];
              if (event.effectId === "15AB") {
                if (real === undefined) {
                  delete data.entropy;
                } else {
                  data.entropy = real;
                }
              } else if (real === undefined) {
                delete data.fluid;
              } else {
                data.fluid = real;
              }
            }),
        },
        {
          id: "gc-gaze-preview",
          eventKind: "GainsEffect",
          match: { effectId: "15A7" },
          delayMs: ({ event }) => (event.durationMs < 61_000 ? 51_100 : 61_100),
          task: { key: ({ event }) => bucket(event.effectId, event.durationMs), policy: "once" },
          outputMessages,
          postRun: ({ state: data, event }) => ({
            alerts: gaze(data, options, event.durationMs < 61_000),
          }),
        },
        {
          id: "gc-gaze",
          eventKind: "GainsEffect",
          match: { effectId: "15A7" },
          delayMs: ({ event }) => event.durationMs - 3000,
          task: { key: ({ event }) => bucket(event.effectId, event.durationMs), policy: "once" },
          outputMessages,
          postRun: ({ state: data, event }) => ({
            alerts: gaze(data, options, event.durationMs < 61_000),
          }),
        },
        {
          id: "gc-gaze-followup",
          eventKind: "GainsEffect",
          match: { effectId: "15A7" },
          delayMs: ({ event }) => event.durationMs,
          task: { key: ({ event }) => bucket(event.effectId, event.durationMs), policy: "once" },
          outputMessages,
          postRun: ({ state: data, event }) => {
            const short = event.durationMs < 61_000,
              real = short ? data.entropy : data.fluid;
            if (real === undefined) {
              return messages.unavailable("grand-cross/chaos", "Entropy/Fluid truth unavailable");
            }
            return {
              alerts: [
                messages.spokenAlert("grand-cross/chaos", "bomb", {
                  action: messages.word(language, real === short ? "puddles" : "donuts"),
                }),
              ],
            };
          },
        },
        {
          id: "gc-long",
          eventKind: "GainsEffect",
          match: { effectId: "15AB" },
          delayMs: ({ state: data, event }) =>
            event.durationMs + (data.entropy === false ? 4700 : 0),
          task: { key: () => "default", policy: "once" },
          outputMessages,
          postRun: ({ state: data }) => ({ alerts: personal(data, options, false, 2) }),
        },
        {
          id: "gc-fake-fluid",
          eventKind: "GainsEffect",
          match: { effectId: "15AC" },
          delayMs: ({ event }) => event.durationMs,
          guard: ({ state: data }) => data.fluid === false,
          task: { key: () => "default", policy: "once" },
          outputMessages,
          postRun: () => ({
            alerts: [
              messages.spokenAlert("grand-cross/fluid", "bomb", {
                action: messages.word(language, "moveAway"),
              }),
            ],
          }),
        },
        {
          id: "gc-chaos-preview",
          eventKind: "StartsUsing",
          match: { abilityId: ["BB20", "BB21"] },
          delayMs: 1000,
          task: { key: () => "default" },
          outputMessages,
          postRun: ({ state: data, event }) => {
            const real = data.truths[data.truths.length >= 4 ? 3 : 1];
            if (real === undefined) {
              return messages.unavailable(
                "grand-cross/chaos-preview",
                "second/fourth truth unavailable",
              );
            }
            const first = event.abilityId === "BB20";
            return {
              alerts: [
                messages.spokenAlert(
                  "grand-cross/chaos-preview",
                  "personal",
                  {
                    action: messages.word(language, real === first ? "puddles" : "donuts"),
                    order: first ? 1 : 2,
                  },
                  "info",
                ),
              ],
            };
          },
        },
      ],
    } satisfies EncounterDefinition<State>;
  },
  grandCross = { define };
export { grandCross };
