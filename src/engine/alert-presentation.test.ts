import { legacyPilotOutput } from "$project/tests/reference/legacy-pilot-output";
import { router } from "$src/engine/encounter-router";
import { expect, it, vi } from "vite-plus/test";

import { alertPresentation } from "./alert-presentation";

vi.setConfig({ testTimeout: 5000 });

it.each([
  { speechKey: "warning" },
  { sound: "powerUp" as const },
  { speechKey: "warning", sound: "powerUp" as const },
])("keeps owned audio-only alerts out of visible rows with %j", (audio) => {
  const visible = { dueMs: 1, instruction: undefined, messageKey: "warning" },
    first = alertPresentation.apply([], [{ kind: "upsert", id: "warning", alert: visible }]),
    hidden = { ...visible, display: false, ...audio },
    hiddenFirst = alertPresentation.apply([], [{ kind: "upsert", id: "warning", alert: hidden }]),
    updated = alertPresentation.apply(first.visible, [
      { kind: "upsert", id: "warning", alert: hidden },
    ]),
    retracted = alertPresentation.apply(updated.visible, [
      { kind: "upsert", id: "warning", alert: hidden },
      { kind: "retract", id: "warning" },
    ]);
  expect(first.visible).toHaveLength(1);
  expect(hiddenFirst.visible).toEqual([]);
  expect(hiddenFirst.announce).toEqual([{ ...hidden, outputId: "warning" }]);
  expect(updated.visible).toEqual([]);
  expect(updated.announce).toEqual([{ ...hidden, outputId: "warning" }]);
  expect(retracted).toEqual({ visible: [], announce: [] });
});

it("updates owned alerts silently and drops retracted announcements before presentation", () => {
  const initial = { dueMs: 1, instruction: undefined, messageKey: "first", speechKey: "first" },
    first = alertPresentation.apply([], [{ alert: initial, id: "pilot", kind: "upsert" }]),
    update = alertPresentation.apply(first.visible, [
      {
        alert: { ...initial, messageKey: "updated", speechKey: undefined },
        id: "pilot",
        kind: "upsert",
      },
    ]),
    removed = alertPresentation.apply(update.visible, [{ id: "pilot", kind: "retract" }]),
    cancelled = alertPresentation.apply(
      [],
      [
        { alert: initial, id: "pilot", kind: "upsert" },
        { id: "pilot", kind: "retract" },
      ],
    );
  expect(first.announce).toEqual([{ ...initial, outputId: "pilot" }]);
  expect(update.visible).toMatchObject([{ messageKey: "updated", outputId: "pilot" }]);
  expect(update.announce).toEqual([]);
  expect(removed.visible).toEqual([]);
  expect(cancelled).toEqual({ announce: [], visible: [] });
});

it("keeps module-local alert IDs independent through presentation and retraction", () => {
  const sourceId = "pilot-group",
    step = legacyPilotOutput.connectGroup({
      first: legacyPilotOutput.bind(sourceId, {
        initial: {},
        rules: [
          {
            id: "show",
            on: { id: "ABCD", kind: "StartsUsing" },
            resolve: () => ({ alerts: [{ id: "warning", messageKey: "first" }] }),
          },
          {
            id: "hide",
            on: { id: "ABCE", kind: "StartsUsing" },
            resolve: () => ({ retract: ["warning"] }),
          },
        ],
      }),
      second: legacyPilotOutput.bind(sourceId, {
        initial: { counter: 0 },
        rules: [
          {
            id: "show",
            on: { id: "ABCD", kind: "StartsUsing" },
            resolve: () => ({ alerts: [{ id: "warning", messageKey: "second" }] }),
          },
        ],
      }),
    }),
    initial = router.create([{ encounter: { zoneId: "123" }, id: "primary" }], sourceId),
    zone = router.step(initial, {
      elapsedMs: 0,
      kind: "zoneSnapshot",
      sequence: 1,
      sourceId,
      zoneId: "123",
    }),
    cast = (previous: typeof zone, id: string, sequence: number) =>
      router.step(previous.state, {
        elapsedMs: sequence,
        imported: false,
        kind: "log",
        line: `[12:00:00.000] StartsCasting 14:40000001:Boss:${id}:Attack:E0000000::1.5:0:0:0:0`,
        sequence,
        sourceId,
      }),
    started = cast(zone, "ABCD", 2),
    ended = cast(started, "ABCE", 3),
    atZone = step(zone),
    { visible } = alertPresentation.apply([], step(started));
  expect(atZone).toEqual([]);
  expect(visible.map((alert) => alert.messageKey)).toEqual(["first", "second"]);
  expect(
    alertPresentation.apply(visible, step(ended)).visible.map((alert) => alert.messageKey),
  ).toEqual(["second"]);
});

it("preserves a pilot alert deadline across a sparse live input frame", () => {
  const sourceId = "sparse-pilot",
    step = legacyPilotOutput.connect(sourceId, {
      initial: {},
      rules: [
        {
          delayMs: 100,
          id: "cast-warning",
          on: { kind: "StartsUsing" },
          resolve: () => ({ alerts: [{ id: "warning", messageKey: "warning" }] }),
        },
      ],
    }),
    initial = router.create([{ encounter: { zoneId: "123" }, id: "primary" }], sourceId),
    zone = router.step(initial, {
      elapsedMs: 0,
      kind: "zoneSnapshot",
      sequence: 1,
      sourceId,
      zoneId: "123",
    }),
    cast = router.step(zone.state, {
      elapsedMs: 10,
      imported: false,
      kind: "log",
      line: "[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0",
      sequence: 2,
      sourceId,
    }),
    late = router.step(cast.state, { elapsedMs: 5000, kind: "tick", sequence: 3, sourceId });
  expect(step(zone)).toEqual([]);
  expect(step(cast)).toEqual([]);
  expect(alertPresentation.apply([], step(late)).announce).toMatchObject([
    { dueMs: 110, messageKey: "warning" },
  ]);
});

it("runs a sparse timeline cue before equal-time timers and later observations", () => {
  const sourceId = "sparse-cue",
    step = legacyPilotOutput.connect(sourceId, {
      initial: { cueObserved: false },
      rules: [
        {
          delayMs: 100,
          id: "cue-warning",
          on: { eventId: "cue", kind: "timelineCue" },
          preRun: (data, { world }) => {
            // The position arrives in the enclosing frame, after this logical cue.
            data.cueObserved = world.actorPosition("40000001", 0).kind === "unobserved";
          },
          resolve: () => ({ alerts: [{ id: "warning", messageKey: "warning" }] }),
        },
        {
          delayMs: 1000,
          guard: ({ data }) => data.cueObserved,
          id: "same-time-cast",
          on: { kind: "StartsUsing" },
          resolve: () => ({ alerts: [{ id: "same-time", messageKey: "same-time" }] }),
        },
      ],
    }),
    initial = router.create(
      [
        {
          encounter: {
            timeline: `timeline 1 "Sparse cue" {
          start "StartsUsing" id="ABCD"
          event "cue" 1 name="Cue"
        }`,
            zoneId: "123",
          },
          id: "primary",
        },
      ],
      sourceId,
    ),
    zone = router.step(initial, {
      elapsedMs: 0,
      kind: "zoneSnapshot",
      sequence: 1,
      sourceId,
      zoneId: "123",
    }),
    cast = router.step(zone.state, {
      elapsedMs: 10,
      imported: false,
      kind: "log",
      line: "[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.5:0:0:0:0",
      sequence: 2,
      sourceId,
    }),
    late = router.step(cast.state, {
      elapsedMs: 5000,
      imported: false,
      kind: "log",
      line: "[12:00:00.000] 271 10F:40000001:0:00:00:100:80:0",
      sequence: 3,
      sourceId,
    });
  expect(step(zone)).toEqual([]);
  expect(step(cast)).toEqual([]);
  expect(alertPresentation.apply([], step(late)).announce).toMatchObject([
    { dueMs: 1010, messageKey: "same-time" },
    { dueMs: 1110, messageKey: "warning" },
  ]);
});

it("announces the latest text once when a pilot alert changes before presentation", () => {
  const first = { dueMs: 100, instruction: undefined, messageKey: "left", speechKey: "left" },
    correction = { ...first, dueMs: 200, messageKey: "right", speechKey: undefined },
    result = alertPresentation.apply(
      [],
      [
        { alert: first, id: "direction", kind: "upsert" },
        { alert: correction, id: "direction", kind: "upsert" },
      ],
    );
  expect(result.visible).toEqual([{ ...correction, outputId: "direction" }]);
  expect(result.announce).toEqual([
    { ...correction, dueMs: first.dueMs, outputId: "direction", speechKey: "right" },
  ]);
});
