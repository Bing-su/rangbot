import type { Rule } from "$project/tests/reference/mechanic-contract";
import * as evidence from "$project/tests/reference/mechanic-evidence";
import type { Language } from "$src/content/pilots/complex/messages";
/* oxlint-disable unicorn/no-array-sort -- Keep pinned strategy data and its Zod boundary explicit; only fresh arrays are sorted. */
import { z } from "zod";

import { messages } from "./messages";

const optionsSchema = z
  .strictObject({
    display: z.enum(["absolute", "clock"]),
    language: z.enum(["en", "ko"]),
    party: z
      .array(z.strictObject({ id: evidence.actorIdSchema, role: z.enum(["dps", "support"]) }))
      .length(8),
    playerId: evidence.actorIdSchema,
    strategy: z.enum(["dsa", "sda", "modified", "none"]),
  })
  .refine(
    (options) =>
      new Set(options.party.map((member) => member.id)).size === 8 &&
      options.party.some((member) => member.id === options.playerId),
    "Unique roster must contain the local player",
  );
type State = {
  accretion: Record<string, boolean>;
  actorLifetimes: Record<string, { added: boolean; revision: number }>;
  actors: Record<string, number>;
  headings: Record<string, number>;
  kefkaId?: string;
  kefkaRevision: number;
  lines: Record<string, number>;
  north?: number;
  round: number;
  tetherSet: number;
  tethers: number[];
};
type Options = z.infer<typeof optionsSchema>;

const initial = (): State => ({
    accretion: {},
    actorLifetimes: {},
    actors: {},
    headings: {},
    kefkaRevision: 0,
    lines: {},
    round: 1,
    tetherSet: 0,
    tethers: [],
  }),
  cardinal = (positionX: number, positionY: number): number =>
    Math.round(2 - (2 * Math.atan2(positionX - 100, positionY - 100)) / Math.PI) % 4,
  holders = (round: number, strategy: Options["strategy"]): readonly string[] => {
    const sda = strategy === "sda";
    switch (round) {
      case 1: {
        return [strategy === "dsa" ? "D1" : "S1"];
      }
      case 2: {
        return strategy === "modified" ? ["D1", "D1"] : ["D1", "S1"];
      }
      case 3: {
        return ["D1", "S1", "A1"];
      }
      case 4: {
        return sda ? ["D1", "S2", "A1"] : ["D2", "S1", "A1"];
      }
      case 5: {
        return ["D2", "S2", "A1"];
      }
      case 6: {
        return ["D2", "S2", "A2"];
      }
      case 7: {
        return sda ? ["D2", "S3", "A2"] : ["D3", "S2", "A2"];
      }
      case 8: {
        return ["D3", "S3", "A2"];
      }
      case 9: {
        return strategy === "modified" ? ["S3", "S3"] : ["D3", "S3"];
      }
      case 10: {
        return [strategy === "dsa" ? "S3" : "D3"];
      }
      default: {
        return [];
      }
    }
  },
  roster = (
    data: State,
    options: Options,
  ): Readonly<{ groups: Readonly<Record<string, string>>; errors: readonly string[] }> => {
    const groups: Record<string, string> = {},
      rows = options.party.flatMap((member) => {
        const line = data.lines[member.id];
        if (line === undefined) {
          return [];
        }
        let prefix = member.role === "dps" ? "D" : "S";
        if (data.accretion[member.id] === true) {
          prefix = "A";
        }
        const group = `${prefix}${line}`;
        groups[member.id] = group;
        return [{ player: member.id, slot: group }];
      });
    return {
      errors: evidence.assignments(
        options.party.map((member) => member.id),
        rows,
        { A1: 1, A2: 1, D1: 1, D2: 1, D3: 1, S1: 1, S2: 1, S3: 1 },
      ),
      groups,
    };
  },
  direction = (
    language: Language,
    directions: readonly number[],
    indexes: readonly number[],
    display: Options["display"],
  ): string =>
    indexes
      .map((index) => {
        const value =
          display === "clock"
            ? (["clock1", "clock2", "clock3"] as const)[index]
            : (["north", "east", "south", "west"] as const)[directions[index] ?? -1];
        if (value === undefined) {
          return "?";
        }
        return messages.word(language, value);
      })
      .join("/"),
  previewAssignment = (
    {
      dirs,
      group,
      id,
      north,
      round,
    }: { dirs: number[]; group: string; id: string; north: number; round: number },
    options: Options,
  ) => {
    // Preview the next receiver without assigning a second owner to the current tether.
    const nextGroup = options.strategy === "sda" ? "S" : "D";
    let preview: string | undefined = undefined;
    if (round === 3) {
      preview = `${nextGroup}2`;
    }
    if (round === 6) {
      preview = `${nextGroup}3`;
    }
    if (round === 4) {
      preview = `${nextGroup === "D" ? "S" : "D"}2`;
    }
    if (round === 7) {
      preview = `${nextGroup === "D" ? "S" : "D"}3`;
    }
    if (group === preview) {
      let receiver = nextGroup;
      if ([4, 7].includes(round)) {
        receiver = nextGroup === "D" ? "S" : "D";
      }
      return {
        alerts: [
          messages.alert(
            id,
            "middleTether",
            {
              direction: direction(
                options.language,
                dirs,
                [receiver === "D" ? 0 : 1],
                options.display,
              ),
              round,
            },
            "info",
          ),
        ],
      };
    }
    if (round === 1 && group === (options.strategy === "dsa" ? "S1" : "D1")) {
      const nextDirs = [(dirs[0] ?? 0) + 2, (dirs[0] ?? 0) + 3]
        .map((value) => value % 4)
        .sort((left, right) => ((left - north + 4) % 4) - ((right - north + 4) % 4));
      return {
        alerts: [
          messages.alert(
            id,
            "middleTether",
            {
              direction: direction(
                options.language,
                nextDirs,
                options.strategy === "modified" ? [0, 1] : [group === "D1" ? 0 : 1],
                options.display,
              ),
              round,
            },
            "info",
          ),
        ],
      };
    }
    return { alerts: [messages.alert(id, "roundInfo", { direction: "", round }, "info")] };
  },
  decide = (data: State, options: Options) => {
    const id = `black-hole/assignment/${data.round}`,
      { round } = data,
      plan = holders(round, options.strategy),
      expected = plan.length;
    if (expected === 0) {
      return { retract: [id] };
    }
    if (
      data.tethers.length !== expected ||
      (options.strategy !== "none" && data.north === undefined)
    ) {
      return messages.unknown(id, "black-hole geometry incomplete");
    }
    const north = data.north ?? 0,
      dirs = [...data.tethers].sort(
        (left, right) => ((left - north + 4) % 4) - ((right - north + 4) % 4),
      );
    if (options.strategy === "none") {
      return {
        alerts: [
          messages.alert(
            id,
            "roundInfo",
            {
              direction: direction(
                options.language,
                dirs,
                dirs.map((_direction, index) => index),
                "absolute",
              ),
              round,
            },
            "info",
          ),
        ],
      };
    }
    const assignment = roster(data, options),
      group = assignment.groups[options.playerId];
    if (assignment.errors.length > 0 || group === undefined) {
      return messages.unknown(id, assignment.errors.join("; "));
    }
    const indexes = plan.flatMap((holder, index) => (holder === group ? [index] : [])),
      previous = holders(round - 1, options.strategy),
      held = previous.includes(group),
      intermediate = [4, 5, 7, 8].includes(round);
    if (indexes.length > 0) {
      if (intermediate && held) {
        return { alerts: [messages.alert(id, "keepTether", { round }, "info")] };
      }
      return {
        alerts: [
          messages.alert(id, "getTether", {
            direction: direction(options.language, dirs, indexes, options.display),
            round,
          }),
        ],
      };
    }
    if (intermediate && held) {
      return { alerts: [messages.alert(id, "passTether", { round })] };
    }
    return previewAssignment({ dirs, group, id, north, round }, options);
  },
  create = (raw: unknown) => {
    const options = optionsSchema.parse(raw),
      rules: readonly Rule<State>[] = [
        {
          id: "bh-timeline-label",
          on: messages.cue("blackHole"),
          resolve: () => ({
            alerts: [messages.alert("black-hole/timeline", "blackHole", {}, "info")],
          }),
        },
        {
          id: "bh-lines",
          on: { id: ["BBC", "BBD", "BBE"], kind: "GainsEffect" },
          preRun: (data, { event }) => {
            if (event.targetId !== undefined) {
              const line = ["BBC", "BBD", "BBE"].indexOf(event.id ?? "") + 1,
                previous = data.lines[event.targetId];
              // Zero is an explicit conflict: later duplicates must not erase contradictory line history.
              data.lines[event.targetId] = previous === undefined || previous === line ? line : 0;
            }
          },
        },
        {
          id: "bh-accretion",
          on: { id: "644", kind: "GainsEffect" },
          preRun: (data, { event }) => {
            if (event.targetId !== undefined) {
              data.accretion[event.targetId] = true;
            }
          },
        },
        {
          id: "bh-kefka",
          on: { id: "BAE5", kind: "StartsUsing" },
          preRun: (data, { event }) => {
            if (event.sourceId !== undefined && event.sourceId !== data.kefkaId) {
              data.kefkaId = event.sourceId;
              data.kefkaRevision += 1;
              delete data.north;
            }
          },
        },
        {
          id: "bh-heading",
          on: { kind: "ActorSetPos" },
          preRun: (data, { event }) => {
            if (event.actorId !== undefined && event.heading !== undefined) {
              data.headings[event.actorId] = event.heading;
            }
          },
        },
        {
          condition: ({ data, event }) => event.actorId === data.kefkaId,
          delayMs: 100,
          guard: ({ capture, data }) => capture.revision === data.kefkaRevision,
          id: "bh-teleport",
          on: { id: "0197", kind: "ActorControlExtra", param1: "1E44" },
          postRun: (data, { event }) => {
            const heading = data.headings[event.actorId ?? ""];
            if (heading !== undefined) {
              const octant = ((((Math.round(4 - (4 * heading) / Math.PI) % 8) + 8) % 8) + 4) % 8;
              data.north = Math.round(octant / 2) % 4;
            }
          },
          preRun: (data) => ({ revision: data.kefkaRevision }),
        },
        {
          id: "bh-actors",
          on: { kind: ["AddedCombatant", "RemovedCombatant"] },
          preRun: (data, { event }) => {
            const { actorId, kind, name, x: east, y: south } = event;
            if (actorId === undefined) {
              return;
            }
            // A reused actor ID cannot inherit position or heading from its prior lifetime.
            // A spawn signal may precede the first addition, including after a removal.
            const previous = data.actorLifetimes[actorId],
              replaced = kind === "RemovedCombatant" || previous?.added === true;
            data.actorLifetimes[actorId] = {
              added: kind === "AddedCombatant",
              revision: (previous?.revision ?? 0) + Number(replaced),
            };
            Reflect.deleteProperty(data.headings, actorId);
            Reflect.deleteProperty(data.actors, actorId);
            if (actorId === data.kefkaId) {
              // A queued teleport cannot resolve against a replacement actor's heading.
              data.kefkaRevision += 1;
              delete data.north;
            }
            if (
              kind === "AddedCombatant" &&
              name === "Black Hole" &&
              east !== undefined &&
              south !== undefined &&
              (east !== 100 || south !== 100)
            ) {
              data.actors[actorId] = cardinal(east, south);
            }
          },
        },
        {
          id: "bh-counter",
          on: { id: "BAFC", kind: "Ability" },
          preRun: (data) => {
            data.round += 1;
            if ([2, 3, 6, 9, 10].includes(data.round)) {
              data.tetherSet += 1;
              data.tethers = [];
            }
          },
          suppressMs: 1000,
        },
        {
          delayMs: 100,
          guard: ({ capture, data, event }) =>
            capture.tetherSet === data.tetherSet &&
            capture.revision ===
              (data.actorLifetimes[event.actorId ?? event.sourceId ?? ""]?.revision ?? 0),
          id: "bh-tether",
          key: ({ event }) => event.actorId ?? event.sourceId ?? "missing",
          on: { id: "0054", kind: ["Tether", "SpawnNpcExtra"] },
          postRun: (data, { event }) => {
            const dir = data.actors[event.actorId ?? event.sourceId ?? ""];
            if (dir !== undefined && !data.tethers.includes(dir)) {
              data.tethers.push(dir);
            }
          },
          preRun: (data, { event }) => ({
            revision: data.actorLifetimes[event.actorId ?? event.sourceId ?? ""]?.revision ?? 0,
            tetherSet: data.tetherSet,
          }),
        },
        {
          delayMs: 100,
          guard: ({ capture, data }) => capture.round === data.round,
          id: "bh-assignment",
          key: ({ data }) => String(data.round),
          on: [
            { id: "0054", kind: ["Tether", "SpawnNpcExtra"] },
            { id: "BAFC", kind: "Ability" },
          ],
          policy: "once",
          preRun: (data) => ({ round: data.round }),
          // A new round announces once; later evidence updates that round silently.
          resolve: ({ data }) => ({
            ...decide(data, options),
            retract: [`black-hole/assignment/${data.round - 1}`],
          }),
        },
      ];
    return { initial: initial(), options, rules };
  };

const blackHole = { cardinal, create, decide, holders, initial };
export { blackHole };
