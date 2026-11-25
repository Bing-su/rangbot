import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { router } from "$src/engine/encounter-router";
import { expect, it, vi } from "vite-plus/test";

import type { EncounterDefinition, RuleContext } from "./authoring";
import { compileEncounter } from "./compile-encounter";

vi.setConfig({ testTimeout: 5000 });

function positionValues({ world }: Pick<RuleContext, "world">) {
  return {
    encounter: world.actorPosition("40000001", { maxAgeMs: 1000 }).kind,
    territory: world.actorPosition("40000001", { maxAgeMs: 1000, scope: "territory" }).kind,
  };
}
const cast = (sequence: number, id: string) =>
  combatInput.log(sequence, 10, combatInput.cast("ABCD", { id, name: "Boss" }));

const catalogs = {
  en: '[messages]\nposition="{{encounter}}/{{territory}}"',
  ko: '[messages]\nposition="{{encounter}}/{{territory}}"',
};
const definition = {
  id: "position-scope",
  zoneId: "123",
  resetOn: [{ eventKind: "gameLog", match: { code: "0038", text: "wipe" } }],
  triggers: [
    {
      id: "probe",
      eventKind: "gameLog",
      match: { code: "0038", text: "probe" },
      alert: { messageKey: "position" },
      resolve: positionValues,
    },
  ],
} satisfies EncounterDefinition;
const timeline =
  'timeline 2 "Scope" { start GameLog code="0038" line="start"; wipe GameLog code="0038" line="end"; }';
const encounter = compileEncounter(definition, timeline, catalogs).encounter;
const chat = (sequence: number, text: string) =>
  combatInput.log(sequence, 10, `ChatLog 00:0038::${text}`);
const position = (sequence: number) =>
  combatInput.log(sequence, 10, "271 10F:40000001:0:00:00:100:80:0");
const opening = [combatInput.zone(1, 0, "123"), position(2), chat(3, "start")];

it("keeps pre-pull evidence through the first timeline start", () => {
  const { session: current } = runEncounter(encounter, [...opening, chat(4, "probe")]);
  expect(current.alerts[0]?.values).toEqual({ encounter: "available", territory: "available" });
});

it("preserves new observations between a wipe and the next pull", () => {
  const { session: current } = runEncounter(encounter, [
    ...opening,
    chat(4, "wipe"),
    position(5),
    chat(6, "start"),
    chat(7, "probe"),
  ]);
  expect(current.alerts[0]?.values).toEqual({ encounter: "available", territory: "available" });
});

it("invalidates positions when the encounter root is replaced", () => {
  const scoped = compileEncounter(
    {
      ...definition,
      rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
      triggers: [
        {
          id: "probe",
          eventKind: "StartsUsing",
          match: { abilityId: "ABCD" },
          alert: { messageKey: "position" },
          resolve: positionValues,
        },
      ],
    },
    undefined,
    catalogs,
  );
  const { frames } = runEncounter(scoped.encounter, [
    combatInput.zone(1, 0, "123"),
    position(2),
    cast(3, "40000001"),
    cast(4, "40000002"),
  ]);
  expect(frames[2]?.alerts[0]?.values).toEqual({ encounter: "available", territory: "available" });
  expect(frames[3]?.alerts[0]?.values).toEqual({
    encounter: "invalidated",
    territory: "available",
  });
});

it("invalidates the encounter view on player replacement without clearing territory positions", () => {
  const { session: current } = runEncounter(encounter, [
    ...opening,
    combatInput.log(4, 10, "ChangePrimaryPlayer 02:10000001:First"),
    combatInput.log(5, 10, "ChangePrimaryPlayer 02:10000002:Second"),
    chat(6, "probe"),
  ]);
  expect(current.alerts[0]?.values).toEqual({ encounter: "invalidated", territory: "available" });
});

it.each([chat(4, "wipe"), chat(4, "end"), { kind: "reset", sequence: 4, elapsedMs: 10 }])(
  "invalidates old positions by sequence at an encounter boundary: %j",
  (boundary) => {
    const { frames, session: current } = runEncounter(encounter, [
      ...opening,
      boundary,
      chat(5, "probe"),
      position(6),
      chat(7, "probe"),
    ]);
    expect(frames[4]?.alerts[0]?.values).toEqual({
      encounter: "invalidated",
      territory: "available",
    });
    expect(current.alerts[0]?.values).toEqual({ encounter: "available", territory: "available" });
    expect(current.contentFailures).toEqual([]);
  },
);

it("keeps encounter floors independent while the router shares territory evidence", () => {
  const other = compileEncounter({ ...definition, id: "other", resetOn: [] }, undefined, catalogs);
  const first = compileEncounter(definition, undefined, catalogs);
  let current = router.create(
    [first, other].map((entry) => ({
      id: entry.id,
      encounter: entry.encounter,
      zoneIds: entry.zoneIds,
    })),
    "scope",
  );
  for (const input of [
    combatInput.zone(1, 0, "123"),
    position(2),
    chat(3, "probe"),
    chat(4, "wipe"),
    chat(5, "probe"),
  ]) {
    const event = { ...input, sourceId: "scope" };
    current = router.step(
      current,
      input.kind === "log" ? { ...event, imported: false } : event,
    ).state;
  }
  expect(current.session.alerts.map(({ contentId, values }) => ({ contentId, values }))).toEqual([
    { contentId: "position-scope", values: { encounter: "invalidated", territory: "available" } },
    { contentId: "other", values: { encounter: "available", territory: "available" } },
  ]);
  expect(current.sessions[0]?.session.world).toBe(current.sessions[1]?.session.world);
});
