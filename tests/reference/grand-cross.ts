import type { Alert, Rule } from "$project/tests/reference/mechanic-contract";
import * as evidence from "$project/tests/reference/mechanic-evidence";
import type { Language } from "$src/content/pilots/complex/messages";
/* oxlint-disable unicorn/no-array-sort -- Independent source-derived stages use explicit contexts; only fresh player lists are sorted. */
import { z } from "zod";

import { messages } from "./messages";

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
    playerId: evidence.actorIdSchema,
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
  truth = (data: State, short: boolean): boolean | undefined => {
    if (data.firstShort === undefined) {
      return undefined;
    }
    return data.truths[short === data.firstShort ? 0 : 2];
  },
  gaze = (data: State, options: Options, short: boolean): readonly Alert[] => {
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
      messages.alert(`grand-cross/${slot}`, "gaze", {
        action: messages.word(options.language, real ? "lookAway" : "lookAt"),
        players: players.join(", "),
      }),
    ];
  },
  personal = (data: State, options: Options, short: boolean, order: number): readonly Alert[] => {
    const own = data.effects[options.playerId] ?? {},
      prefix = short ? "short" : "long",
      real = truth(data, short),
      fork = own[`${prefix}Fork`] !== undefined,
      water = own[`${prefix}Water`] !== undefined,
      alerts: Alert[] = [];
    if (real !== undefined && (fork || water)) {
      const action = fork === real ? "spreadAction" : "stack";
      alerts.push(
        messages.alert(`grand-cross/${prefix}`, "personal", {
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
          messages.alert(`grand-cross/${bombKey}`, "personal", {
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
  laser = (data: State, options: Options, castId: string) => {
    const own = data.effects[options.playerId] ?? {},
      white = own.white !== undefined,
      black = own.black !== undefined,
      death = own.death !== undefined,
      field = own.field !== undefined;
    if (white === black || death === field) {
      return messages.unknown("grand-cross/laser", "one wound and death/field required");
    }
    const real = ["C392", "C393"].includes(castId),
      blueLeft = ["C393", "C3A2"].includes(castId),
      keep = death === real,
      blue = keep ? black : white,
      direction = blue === blueLeft ? "left" : "right";
    return {
      alerts: [
        messages.alert("grand-cross/laser", "laser", {
          color: messages.word(options.language, blue ? "blue" : "purple"),
          direction: messages.word(options.language, direction),
        }),
        ...personal(data, options, true, 1),
      ],
    };
  },
  create = (raw: unknown) => {
    const options = optionsSchema.parse(raw),
      { language, playerId } = options,
      rules: readonly Rule<State>[] = [
        {
          id: "gc-timeline-label",
          on: messages.cue(["grandCross1", "grandCross2", "grandCross3"]),
          resolve: () => ({
            alerts: [messages.alert("grand-cross/timeline", "raidwide", {}, "info")],
          }),
        },
        {
          id: "gc-truth",
          on: { count: ["45F", "460", "461", "462"], id: "808", kind: "GainsEffect" },
          preRun: (data, { event, nowMs }) => {
            const signature = `${event.targetId ?? ""}/${event.count ?? ""}`,
              seen = data.truthSeen[signature];
            if (seen !== undefined && nowMs - seen < 1000) {
              return;
            }
            data.truthSeen[signature] = nowMs;
            if (data.truths.length < 4) {
              data.truths.push(event.count === "460" || event.count === "462");
            }
          },
        },
        {
          id: "gc-count",
          on: { id: "BB14", kind: "StartsUsing" },
          preRun: (data) => {
            data.count += 1;
          },
          suppressMs: 1000,
        },
        {
          delayMs: ({ event }) => (event.durationMs ?? 0) - 5000,
          id: "gc-raidwide",
          on: { id: "BB14", kind: "StartsUsing" },
          resolve: () => ({ alerts: [messages.alert("grand-cross/raidwide", "raidwide", {})] }),
          suppressMs: 1000,
        },
        {
          id: "gc-effects",
          on: {
            id: [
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
            kind: "GainsEffect",
          },
          preRun: (data, { event }) => {
            if (event.targetId === undefined) {
              return;
            }
            const name = bucket(event.id ?? "", event.durationMs ?? 0),
              effects = data.effects[event.targetId] ?? {};
            data.effects[event.targetId] = effects;
            effects[name] = event.durationMs ?? 0;
            if (event.id === "15A8" && data.firstShort === undefined) {
              data.firstShort = (event.durationMs ?? 0) < 52_000;
            }
          },
        },
        {
          condition: ({ data }) =>
            data.count <= 2 && data.earlyDone[data.count < 2 ? "first" : "third"] !== true,
          delayMs: 100,
          id: "gc-early",
          key: ({ capture }) => String(capture.set),
          on: { id: ["15A7", "15A8", "15A9", "15AA"], kind: "GainsEffect", targetId: playerId },
          policy: "once",
          postRun: (data, { capture }) => {
            data.earlyDone[String(capture.set)] = true;
          },
          // Capture the set identity; a newer BB14 must not relabel an already admitted decision.
          preRun: (_data, { data }) => ({ set: data.count < 2 ? "first" : "third" }),
          resolve: ({ capture, data }) => {
            const short = data.firstShort === (capture.set === "first"),
              alerts = personal(data, options, short, short ? 1 : 2);
            return {
              alerts: [messages.alert("grand-cross/early-raidwide", "raidwide", {}), ...alerts],
              ...(alerts.length === 0
                ? { diagnostic: "personal assignment unavailable; no negative-status inference" }
                : {}),
            };
          },
        },
        {
          delayMs: 100,
          id: "gc-wound",
          on: {
            id: ["1317", "1318", "15A5", "15A6", "1558", "566", "1C6"],
            kind: "GainsEffect",
            targetId: playerId,
          },
          policy: "once",
          resolve: ({ data }) => {
            const own = data.effects[playerId] ?? {},
              white = own.white !== undefined,
              black = own.black !== undefined,
              death = own.death !== undefined,
              field = own.field !== undefined;
            if (white === black || death === field) {
              return messages.unknown("grand-cross/wound", "one wound and death/field required");
            }
            return {
              alerts: [
                messages.alert(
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
          on: { id: "C24A", kind: "StartsUsing" },
          resolve: ({ data }) => ({
            alerts: [
              messages.alert("grand-cross/ultima", "raidwide", {}, "alarm"),
              ...(data.entropy === false ? personal(data, options, false, 2) : []),
            ],
          }),
        },
        {
          id: "gc-laser",
          on: { id: ["C392", "C393", "C3A1", "C3A2"], kind: "StartsUsing" },
          resolve: ({ data, event }) => laser(data, options, event.id ?? ""),
        },
        {
          id: "gc-short",
          on: { id: ["C394", "C395"], kind: "Ability" },
          resolve: ({ data }) => ({
            alerts: personal(data, options, true, 1),
            retract: ["grand-cross/laser"],
          }),
          suppressMs: 1000,
        },
        {
          delayMs: ({ event }) => (event.durationMs ?? 0) - 3000,
          id: "gc-bomb",
          key: ({ event }) => bucket(event.id ?? "", event.durationMs ?? 0),
          on: { id: "15AA", kind: "GainsEffect", targetId: playerId },
          resolve: ({ data, event }) => {
            const duration = event.durationMs ?? 0,
              first = duration > 75_000 || (duration > 50_000 && duration < 52_000),
              real = data.truths[first ? 0 : 2];
            if (real === undefined) {
              return messages.unknown("grand-cross/bomb", "bomb truth unavailable");
            }
            return {
              alerts: [
                messages.alert(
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
          on: { id: ["15AB", "15AC"], kind: "GainsEffect" },
          preRun: (data, { event }) => {
            const duration = event.durationMs ?? 0,
              second = event.id === "15AB" ? duration > 46_000 : duration > 83_000,
              real = data.truths[second ? 1 : 3];
            if (event.id === "15AB") {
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
          },
        },
        {
          delayMs: ({ event }) => ((event.durationMs ?? 0) < 61_000 ? 51_100 : 61_100),
          id: "gc-gaze-preview",
          key: ({ event }) => bucket(event.id ?? "", event.durationMs ?? 0),
          on: { id: "15A7", kind: "GainsEffect" },
          policy: "once",
          resolve: ({ data, event }) => ({
            alerts: gaze(data, options, (event.durationMs ?? 0) < 61_000),
          }),
        },
        {
          delayMs: ({ event }) => (event.durationMs ?? 0) - 3000,
          id: "gc-gaze",
          key: ({ event }) => bucket(event.id ?? "", event.durationMs ?? 0),
          on: { id: "15A7", kind: "GainsEffect" },
          policy: "once",
          resolve: ({ data, event }) => ({
            alerts: gaze(data, options, (event.durationMs ?? 0) < 61_000),
          }),
        },
        {
          delayMs: ({ event }) => event.durationMs ?? 0,
          id: "gc-gaze-followup",
          key: ({ event }) => bucket(event.id ?? "", event.durationMs ?? 0),
          on: { id: "15A7", kind: "GainsEffect" },
          policy: "once",
          resolve: ({ data, event }) => {
            const short = (event.durationMs ?? 0) < 61_000,
              real = short ? data.entropy : data.fluid;
            if (real === undefined) {
              return messages.unknown("grand-cross/chaos", "Entropy/Fluid truth unavailable");
            }
            return {
              alerts: [
                messages.alert("grand-cross/chaos", "bomb", {
                  action: messages.word(language, real === short ? "puddles" : "donuts"),
                }),
              ],
            };
          },
        },
        {
          delayMs: ({ data, event }) =>
            (event.durationMs ?? 0) + (data.entropy === false ? 4700 : 0),
          id: "gc-long",
          on: { id: "15AB", kind: "GainsEffect" },
          policy: "once",
          resolve: ({ data }) => ({ alerts: personal(data, options, false, 2) }),
        },
        {
          delayMs: ({ event }) => event.durationMs ?? 0,
          guard: ({ data }) => data.fluid === false,
          id: "gc-fake-fluid",
          on: { id: "15AC", kind: "GainsEffect" },
          policy: "once",
          resolve: () => ({
            alerts: [
              messages.alert("grand-cross/fluid", "bomb", {
                action: messages.word(language, "moveAway"),
              }),
            ],
          }),
        },
        {
          delayMs: 1000,
          id: "gc-chaos-preview",
          on: { id: ["BB20", "BB21"], kind: "StartsUsing" },
          resolve: ({ data, event }) => {
            const real = data.truths[data.truths.length >= 4 ? 3 : 1];
            if (real === undefined) {
              return messages.unknown(
                "grand-cross/chaos-preview",
                "second/fourth truth unavailable",
              );
            }
            const first = event.id === "BB20";
            return {
              alerts: [
                messages.alert(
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
      ];
    return { initial: initial(), rules };
  };

const grandCross = { bucket, create, initial, laser, personal, truth };
export { grandCross };
