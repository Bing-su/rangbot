import type { EncounterDefinition } from "$src/content/authoring";
import type { ContinuationContext, RuleContext } from "$src/engine/session/encounter-log-rule";
import { type Immutable, produce } from "immer";
/* oxlint-disable unicorn/no-array-sort -- Keep pinned strategy data and its Zod boundary explicit; only fresh arrays are sorted. */
import { z } from "zod";

import { assignments } from "./assignments";
import { messages } from "./messages";
import type { Language } from "./messages";

const actorIdSchema = z
  .string()
  .regex(/^[0-9a-f]{1,8}$/i)
  .transform((id) => id.toUpperCase());
const optionsSchema = z
  .strictObject({
    display: z.enum(["absolute", "clock"]),
    language: z.enum(["en", "ko"]),
    party: z
      .array(z.strictObject({ id: actorIdSchema, role: z.enum(["dps", "support"]) }))
      .length(8),
    playerId: actorIdSchema,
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
type Groups = {
  actors: "AddedCombatant" | "RemovedCombatant";
  tethers: "Tether" | "SpawnNpcExtra";
  assignment: "Tether" | "SpawnNpcExtra" | "Ability";
};
type StateContext = { readonly state: Immutable<State> };
type ActorContext = Pick<RuleContext<Groups["actors"]>, "event"> & StateContext;
type TetherContext = Pick<RuleContext<Groups["tethers"]>, "event"> & StateContext;
type TetherContinuation = TetherContext & Pick<ContinuationContext, "capture">;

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
    data: Immutable<State>,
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
      errors: assignments(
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
          messages.spokenAlert(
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
          messages.spokenAlert(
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
    return { alerts: [messages.spokenAlert(id, "roundInfo", { direction: "", round }, "info")] };
  },
  decide = (data: Immutable<State>, options: Options) => {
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
      return messages.unavailable(id, "black-hole geometry incomplete");
    }
    const north = data.north ?? 0,
      dirs = [...data.tethers].sort(
        (left, right) => ((left - north + 4) % 4) - ((right - north + 4) % 4),
      );
    if (options.strategy === "none") {
      return {
        alerts: [
          messages.spokenAlert(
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
      return messages.unavailable(id, assignment.errors.join("; "));
    }
    const indexes = plan.flatMap((holder, index) => (holder === group ? [index] : [])),
      previous = holders(round - 1, options.strategy),
      held = previous.includes(group),
      intermediate = [4, 5, 7, 8].includes(round);
    if (indexes.length > 0) {
      if (intermediate && held) {
        return { alerts: [messages.spokenAlert(id, "keepTether", { round }, "info")] };
      }
      return {
        alerts: [
          messages.spokenAlert(id, "getTether", {
            direction: direction(options.language, dirs, indexes, options.display),
            round,
          }),
        ],
      };
    }
    if (intermediate && held) {
      return { alerts: [messages.spokenAlert(id, "passTether", { round })] };
    }
    return previewAssignment({ dirs, group, id, north, round }, options);
  },
  actorLifetime = ({ event, state }: ActorContext) =>
    produce(state, (data) => {
      const actorId = event.id.toUpperCase(),
        previous = data.actorLifetimes[actorId],
        added = event.kind === "AddedCombatant";
      // A reused actor ID must not inherit cached heading or position.
      data.actorLifetimes[actorId] = {
        added,
        revision: (previous?.revision ?? 0) + Number(!added || previous?.added === true),
      };
      Reflect.deleteProperty(data.headings, actorId);
      Reflect.deleteProperty(data.actors, actorId);
      if (actorId === data.kefkaId) {
        data.kefkaRevision += 1;
        delete data.north;
      }
      if (
        added &&
        event.name === "Black Hole" &&
        event.x !== "" &&
        event.y !== "" &&
        (event.x !== 100 || event.y !== 100)
      ) {
        data.actors[actorId] = cardinal(event.x, event.y);
      }
    }),
  tetherActor = (event: TetherContext["event"]) =>
    (event.kind === "Tether" ? event.sourceId : event.id).toUpperCase(),
  tether = {
    delayMs: 100,
    task: { key: ({ event }: TetherContext) => tetherActor(event) },
    capture: ({ state, event }: TetherContext) => ({
      revision: state.actorLifetimes[tetherActor(event)]?.revision ?? 0,
      tetherSet: state.tetherSet,
    }),
    guard: ({ capture, state, event }: TetherContinuation) =>
      capture.tetherSet === state.tetherSet &&
      capture.revision === (state.actorLifetimes[tetherActor(event)]?.revision ?? 0),
    postRun: ({ state, event }: TetherContext) => ({
      state: produce(state, (draft) => {
        const tetherDirection = draft.actors[tetherActor(event)];
        if (tetherDirection !== undefined && !draft.tethers.includes(tetherDirection)) {
          draft.tethers.push(tetherDirection);
        }
      }),
    }),
  },
  define = (raw: unknown, zoneId: string) => {
    const options = optionsSchema.parse(raw),
      assignment = {
        delayMs: 100,
        // A later source for the same round updates the existing alert without speaking again.
        task: {
          key: ({ state }: StateContext) => String(state.round),
          policy: "once" as const,
        },
        capture: ({ state }: StateContext) => ({ round: state.round }),
        guard: ({ capture, state }: StateContext & Pick<ContinuationContext, "capture">) =>
          capture.round === state.round,
        outputMessages: [
          "unknown",
          "roundInfo",
          "keepTether",
          "passTether",
          "getTether",
          "middleTether",
        ],
        postRun: ({ state }: StateContext) => ({
          ...decide(state, options),
          retract: [`black-hole/assignment/${state.round - 1}`],
        }),
      };
    return {
      id: "black-hole",
      zoneId: zoneId,

      initialState: initial,
      triggers: [
        {
          id: "bh-timeline-label",
          on: messages.cue("blackHole"),
          alert: {
            messageKey: "blackHole",
            speechKey: "blackHole",
            severity: "info",
            outputId: "black-hole/timeline",
          },
        },
        {
          id: "bh-lines",
          eventKind: "GainsEffect",
          match: { effectId: ["BBC", "BBD", "BBE"] },
          updateState: ({ state, event }) =>
            produce(state, (data) => {
              const line = ["BBC", "BBD", "BBE"].indexOf(event.effectId) + 1,
                previous = data.lines[event.targetId];
              // Zero marks a conflict that later duplicate observations cannot erase.
              data.lines[event.targetId] = previous === undefined || previous === line ? line : 0;
            }),
        },
        {
          id: "bh-accretion",
          eventKind: "GainsEffect",
          match: { effectId: "644" },
          updateState: ({ state, event }) =>
            produce(state, (data) => {
              data.accretion[event.targetId] = true;
            }),
        },
        {
          id: "bh-kefka",
          eventKind: "StartsUsing",
          match: { abilityId: "BAE5" },
          updateState: ({ state, event }) =>
            produce(state, (data) => {
              const actorId = event.sourceId.toUpperCase();
              if (actorId !== data.kefkaId) {
                data.kefkaId = actorId;
                data.kefkaRevision += 1;
                delete data.north;
              }
            }),
        },
        {
          id: "bh-heading",
          eventKind: "ActorSetPos",
          updateState: ({ state, event }) =>
            produce(state, (data) => {
              data.headings[event.id.toUpperCase()] = event.heading;
            }),
        },
        {
          id: "bh-teleport",
          eventKind: "ActorControlExtra",
          match: { category: "0197", param1: ["1E44", "1e44"] },
          condition: ({ state, event }) => event.id.toUpperCase() === state.kefkaId,
          delayMs: 100,
          task: { key: () => "teleport" },
          capture: ({ state }) => ({ revision: state.kefkaRevision }),
          guard: ({ capture, state }) => capture.revision === state.kefkaRevision,
          postRun: ({ state, event }) => ({
            state: produce(state, (data) => {
              const heading = data.headings[event.id.toUpperCase()];
              if (heading !== undefined) {
                const octant = ((((Math.round(4 - (4 * heading) / Math.PI) % 8) + 8) % 8) + 4) % 8;
                data.north = Math.round(octant / 2) % 4;
              }
            }),
          }),
        },
        {
          id: "bh-actors",
          eventGroup: "actors",
          events: {
            AddedCombatant: { updateState: actorLifetime },
            RemovedCombatant: { updateState: actorLifetime },
          },
        },
        {
          id: "bh-counter",
          eventKind: "Ability",
          match: { abilityId: "BAFC" },
          suppressMs: 1000,
          updateState: ({ state }) =>
            produce(state, (data) => {
              data.round += 1;
              if ([2, 3, 6, 9, 10].includes(data.round)) {
                data.tetherSet += 1;
                data.tethers = [];
              }
            }),
        },
        {
          id: "bh-tether",
          eventGroup: "tethers",
          // Both wire records describe the same actor-owned tether.
          events: {
            Tether: { match: { id: "0054" }, ...tether },
            SpawnNpcExtra: { match: { tetherId: "0054" }, ...tether },
          },
        },
        {
          id: "bh-assignment",
          eventGroup: "assignment",
          events: {
            Tether: { match: { id: "0054" }, ...assignment },
            SpawnNpcExtra: { match: { tetherId: "0054" }, ...assignment },
            Ability: { match: { abilityId: "BAFC" }, ...assignment },
          },
        },
      ],
    } satisfies EncounterDefinition<State, Groups>;
  };

const blackHole = { cardinal, decide, define, initial };
export { blackHole };
