import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { type EncounterDefinition, callout, responses } from "$src/content/api";
import { alertPresentation } from "$src/engine/alert-presentation";
import { sessionSchemas } from "$src/engine/session/session-schema";
import { sessionState } from "$src/engine/session/session-state";
import { expect, it, vi } from "vite-plus/test";

import { compileEncounter } from "./compile-encounter";

vi.setConfig({ testTimeout: 5000 });
const catalogs = { en: '[messages]\nwarning="Move"', ko: '[messages]\nwarning="이동"' };
const timeline = `timeline 2 "Countdown" {
  start GameLog code="0038" line="start"
  wipe GameLog code="0038" line="wipe"
  phase fight {
    step main {
      enter GameLog code="0038" line="start"
      event hit 2 name="Hit"
    }
  }
}`;
const definition = {
  id: "countdown-test",
  zoneId: "123",
  resetOn: [{ eventKind: "gameLog", match: { code: "0038", text: "wipe" } }],
  triggers: [
    {
      id: "static",
      eventKind: "gameLog",
      match: { code: "0038", text: "static" },
      delayMs: 1000,
      alert: callout("warning", { durationMs: 8000, countdownMs: 5100 }),
    },
    {
      id: "decision",
      eventKind: "gameLog",
      match: { code: "0038", text: "decision" },
      delayMs: 1000,
      postRun: () => ({ alerts: [callout("warning", { durationMs: 8000, countdownMs: 5100 })] }),
    },
    {
      id: "response",
      eventKind: "gameLog",
      match: { code: "0038", text: "response" },
      delayMs: 1000,
      response: responses.bigAoe({ durationMs: 8000, countdownMs: 5100 }),
    },
    {
      id: "cue",
      on: { kind: "timelineCue", eventId: "fight/main/hit" },
      alert: { messageKey: "warning", durationMs: 8000, countdownMs: 5100 },
    },
    {
      id: "keyed",
      eventKind: "gameLog",
      match: { code: "0038", text: "keyed" },
      postRun: () => ({
        alerts: [{ id: "timer", ...callout("warning", { durationMs: 8000, countdownMs: 5100 }) }],
      }),
    },
  ],
} satisfies EncounterDefinition;
const registration = compileEncounter(definition, timeline, catalogs);
const zone = combatInput.zone(1, 0, "123");
const chat = (sequence: number, elapsedMs: number, text: string) =>
  combatInput.log(sequence, elapsedMs, `ChatLog 00:0038::${text}`);

it.each(["static", "decision", "response"])(
  "retains the %s alert's logical due time on sparse delivery",
  (kind) => {
    const { session: current } = runEncounter(registration.encounter, [
      zone,
      chat(2, 1000, kind),
      combatInput.tick(3, 5000),
    ]);
    expect(current.alerts).toMatchObject([{ dueMs: 2000, durationMs: 8000, countdownMs: 5100 }]);
    expect(current.contentFailures).toEqual([]);
  },
);

it("keeps timeline countdown timing and cancels pending countdowns on wipe", () => {
  const { session: current } = runEncounter(registration.encounter, [
    zone,
    chat(2, 1000, "start"),
    combatInput.tick(3, 5000),
  ]);
  expect(current.alerts).toMatchObject([{ dueMs: 3000, countdownMs: 5100 }]);
  const wiped = runEncounter(registration.encounter, [
    zone,
    chat(2, 1000, "start"),
    chat(3, 1500, "static"),
    chat(4, 2000, "wipe"),
    combatInput.tick(5, 5000),
  ]);
  expect(wiped.session.alerts).toEqual([]);
});

it("replaces an owned countdown silently and removes it with its encounter", () => {
  const { frames } = runEncounter(registration.encounter, [
    zone,
    chat(2, 1000, "keyed"),
    chat(3, 3000, "keyed"),
    chat(4, 4000, "wipe"),
  ]);
  const first = alertPresentation.apply([], frames[1]?.alertChanges ?? []);
  const revised = alertPresentation.apply(first.visible, frames[2]?.alertChanges ?? []);
  expect(first.visible).toMatchObject([{ dueMs: 1000, countdownMs: 5100, speechKey: "warning" }]);
  expect(revised.visible).toMatchObject([{ dueMs: 3000, countdownMs: 5100 }]);
  expect(revised.announce).toEqual([]);
  expect(alertPresentation.apply(revised.visible, frames[3]?.alertChanges ?? []).visible).toEqual(
    [],
  );
});

it.each([0, -1, 1.5, Number.NaN, Infinity])(
  "rejects invalid external countdown %s",
  (countdownMs) => {
    expect(
      sessionSchemas.postRunSchema.safeParse({ alerts: [{ messageKey: "warning", countdownMs }] })
        .success,
    ).toBe(false);
  },
);

it("rejects an overflowing countdown deadline", () => {
  expect(() =>
    sessionState.createAlert(Number.MAX_SAFE_INTEGER, "warning", { countdownMs: 1 }),
  ).toThrow("Alert countdown deadline is outside the safe integer range");
});

it.each([
  [0, [3000, 4000, 13000, 16100]],
  [10000, [3000, 13000, 16100]],
] as const)(
  "applies %d ms cue suppression across events and resets on wipe",
  (suppressMs, dueTimes) => {
    const multipleHits = timeline.replace(
      'event hit 2 name="Hit"',
      [
        'event hit 2 name="Hit"',
        'event second 3 name="Second"',
        'event later 12 name="Later"',
      ].join("\n"),
    );
    const grouped = compileEncounter(
      {
        id: "cue-suppression",
        zoneId: "123",
        triggers: [
          {
            id: "hit-group",
            on: {
              kind: "timelineCue",
              eventId: ["fight/main/hit", "fight/main/second", "fight/main/later"],
              suppressMs,
            },
            alert: callout("warning"),
          },
        ],
      },
      multipleHits,
      catalogs,
    );
    const run = runEncounter(grouped.encounter, [
      zone,
      chat(2, 1000, "start"),
      combatInput.tick(3, 13000),
      chat(4, 14000, "wipe"),
      chat(5, 14100, "start"),
      combatInput.tick(6, 16100),
    ]);
    expect(run.alerts.map(({ dueMs }) => dueMs)).toEqual(dueTimes);
  },
);
