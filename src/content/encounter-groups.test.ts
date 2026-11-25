import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { sameActor } from "$src/engine/actor-id";
import { chatRules } from "$src/engine/chat/chat-rules";
import { expect, it, vi } from "vite-plus/test";

import type { EncounterDefinition } from "./authoring";
import { compileEncounter } from "./compile-encounter";

vi.setConfig({ testTimeout: 5000 });

type SharedState = { rotDurationMs: number | null; count: number };
type EventGroups = { rot: "GainsEffect" | "LosesEffect" };

const definition = {
    id: "mixed-rot",
    zoneId: "123",
    initialState: () => ({ rotDurationMs: null, count: 0 }),
    triggers: [
      {
        id: "track-rot",
        scope: "encounter",
        eventGroup: "rot",
        match: { phase: ["opening/main", "finale/main"], effectId: ["D65", "DC6"] },
        condition: ({ event, world }) => sameActor(event.targetId, world.player.id),
        events: {
          GainsEffect: {
            match: { effectId: "D65", durationMs: 4000 },
            updateState: ({ event, state }) => ({
              rotDurationMs: event.durationMs,
              count: state.count + 1,
            }),
          },
          LosesEffect: {
            updateState: ({ state }) => ({ ...state, rotDurationMs: null }),
          },
        },
      },
      {
        id: "read-rot-on-cast",
        scope: "encounter",
        eventKind: "StartsUsing",
        match: { abilityId: "B01" },
        alert: { messageKey: "rot" },
        resolve: ({ event, state }) => ({
          duration: state.rotDurationMs ?? "unknown",
          count: state.count,
          castTime: event.castTimeMs,
        }),
      },
    ],
  } satisfies EncounterDefinition<SharedState, EventGroups>,
  timeline = `timeline 2 "Mixed triggers" {
    start "GameLog" code="0038" line="start"
    wipe "GameLog" code="0038" line="wipe"
    phase opening {
        step main {
            enter "GameLog" code="0038" line="start"
        }
    }
    phase middle {
        step main {
            enter "GameLog" code="0038" line="middle"
        }
    }
    phase finale {
        step main {
            enter "GameLog" code="0038" line="finale"
        }
    }
}
`,
  catalog = '[messages]\nrot = "{{duration}} {{count}} {{castTime}}"',
  gain = (effect: string, target: string, duration = 4) =>
    `StatusAdd 1A:${effect}:Rot:${duration}.00:40000001:Boss:${target}:Player:00:50000:50000`,
  cast = "StartsCasting 14:40000001:Boss:B01:Read:10FF0001:Player:2.00:0:0:0:0";

it.each(["d65", "D65"])(
  "normalizes %s conditions before group intersection and event matching",
  (effectId) => {
    const { encounter } = compileEncounter(
        {
          id: "normalized-matches",
          zoneId: "123",
          triggers: [
            {
              id: "rot",
              scope: "encounter",
              eventGroup: "effects",
              match: { effectId: [effectId, "dc6"] },
              events: {
                GainsEffect: { match: { effectId: "D65" }, alert: { messageKey: "gained" } },
                LosesEffect: { match: { effectId: "d65" }, alert: { messageKey: "lost" } },
              },
            },
            {
              id: "cast",
              scope: "encounter",
              eventKind: "StartsUsing",
              match: { abilityId: ["b01", "b02"] },
              alert: { messageKey: "cast" },
            },
          ],
        },
        timeline,
        {
          en: '[messages]\ngained="Gained"\nlost="Lost"\ncast="Cast"',
          ko: '[messages]\ngained="Gained"\nlost="Lost"\ncast="Cast"',
        },
      ),
      { alerts } = runEncounter(
        encounter,
        [
          "Territory 01:123:Example",
          "ChatLog 00:0038::start",
          gain("d65", "10FF0001"),
          "StatusRemove 1E:d65:Rot:0.00:40000001:Boss:10FF0001:Player:00:50000:50000",
          cast,
        ].map((line, index) => ({
          elapsedMs: index,
          kind: "log",
          line: `[12:00:00.000] ${line}`,
          sequence: index + 1,
        })),
      );
    expect(alerts.map(({ messageKey }) => messageKey)).toEqual(["gained", "lost", "cast"]);
  },
);

it("dispatches mixed rules once and preserves fight state across phases until wipe", () => {
  const { encounter } = compileEncounter(definition, timeline, { en: catalog, ko: catalog }),
    { alerts } = runEncounter(
      encounter,
      [
        "Territory 01:123:Example",
        "ChangePrimaryPlayer 02:10FF0001:Player",
        "ChatLog 00:0038::start",
        gain("DC6", "10FF0001"),
        gain("D65", "10FF0001", 5),
        gain("D65", "10FF0002"),
        gain("D65", "10FF0001"),
        "ChatLog 00:0038::middle",
        gain("D65", "10FF0001"),
        cast,
        "ChatLog 00:0038::finale",
        "StatusRemove 1E:D65:Rot:0.00:40000001:Boss:10FF0001:Player:00:50000:50000",
        cast,
        "ChatLog 00:0038::wipe",
        "ChatLog 00:0038::start",
        cast,
      ].map((line, index) => ({
        kind: "log",
        imported: false,
        sourceId: "mixed-rot",
        line: `[12:00:00.000] ${line}`,
        sequence: index + 1,
        elapsedMs: index,
      })),
      "mixed-rot",
    );
  expect(alerts.map(({ values }) => values)).toEqual([
    { duration: 4000, count: 1, castTime: 2000 },
    { duration: "unknown", count: 1, castTime: 2000 },
    { duration: "unknown", count: 0, castTime: 2000 },
  ]);
});

it("contains a failed fight initializer and retries on a new fight", () => {
  let first = true;
  const { encounter } = compileEncounter(
    {
      ...definition,
      initialState: () => {
        if (first) {
          first = false;
          return { rotDurationMs: null, count: Number.NaN };
        }
        return definition.initialState();
      },
    },
    timeline,
    { en: catalog, ko: catalog },
  );
  const { frames } = runEncounter(
    encounter,
    [
      "Territory 01:123:Example",
      "ChangePrimaryPlayer 02:10FF0001:Player",
      "ChatLog 00:0038::start",
      gain("D65", "10FF0001"),
      cast,
      "ChatLog 00:0038::wipe",
      "ChatLog 00:0038::start",
      cast,
    ].map((line, index) => ({
      kind: "log",
      line: `[12:00:00.000] ${line}`,
      sequence: index + 1,
      elapsedMs: index,
    })),
  );
  expect(frames[2]?.contentFailures).toEqual([
    { hook: "initialState", messageKey: "initialState", reason: "invalidResult" },
  ]);
  expect(frames[2]?.structured?.frame.running).toBe(true);
  expect(frames[4]?.alerts).toEqual([]);
  expect(frames[7]?.alerts.map(({ values }) => values)).toEqual([
    { duration: "unknown", count: 0, castTime: 2000 },
  ]);
});

it.each([
  { logText: "ready", mode: "prefix" },
  { value: "ready: ", mode: "prefix" },
] as const)("uses the narrower prefix for host subscriptions and replay with %j", (options) => {
  const filter = { ...options };
  Object.setPrototypeOf(filter, null);
  const prefixDefinition = {
      ...definition,
      id: "chat-prefix",
      zoneId: "123",
      triggers: [
        {
          id: "ready",
          scope: "encounter",
          eventGroup: "chat",
          match: { text: "ready" },
          events: {
            gameLog: {
              match: { code: "0038", text: filter },
              alert: { messageKey: "ready" },
            },
          },
        },
      ],
    } satisfies EncounterDefinition<SharedState, { chat: "gameLog" }>,
    readyCatalog = '[messages]\nready = "Ready"\n[logText]\nready = "ready: "',
    { encounter } = compileEncounter(prefixDefinition, timeline, {
      en: readyCatalog,
      ko: readyCatalog,
    }),
    { frames } = runEncounter(
      encounter,
      [
        "Territory 01:123:Example",
        "ChatLog 00:0038::start",
        "ChatLog 00:0038::ready now",
        "ChatLog 00:0038::not ready: Player",
        "ChatLog 00:0038::ready: Player",
      ].map((line, index) => ({
        kind: "log",
        line: `[12:00:00.000] ${line}`,
        sequence: index + 1,
        elapsedMs: index,
      })),
    );
  expect(chatRules.fromEncounters([encounter])).toContainEqual({
    code: "0038",
    mode: "prefix",
    text: "ready: ",
  });
  expect(frames.map(({ alerts }) => alerts.map(({ messageKey }) => messageKey))).toEqual([
    [],
    [],
    [],
    [],
    ["ready"],
  ]);
});
