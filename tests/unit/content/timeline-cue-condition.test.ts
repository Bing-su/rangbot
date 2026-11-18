import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { type EncounterDefinition, callout } from "$src/content/api";
import { compileEncounter } from "$src/content/compile-encounter";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

type State = { offerings: number };
const definition = {
  id: "conditional-cues",
  zoneId: "51F",
  initialState: (): State => ({ offerings: 20 }),
  triggers: [
    {
      id: "offering",
      eventKind: "GainsEffect",
      match: { effectId: "24A" },
      updateState: () => ({ offerings: 35 }),
    },
    {
      id: "delayed-offering",
      eventKind: "GainsEffect",
      match: { effectId: "3FA" },
      delayMs: 1000,
      postRun: () => ({ state: { offerings: 35 } }),
    },
    {
      id: "opening-cue",
      on: { kind: "timelineCue", eventId: "opening" },
      condition: ({ state }) => state.offerings === 20,
      alert: callout("opening"),
    },
    {
      id: "low-cue",
      on: { kind: "timelineCue", eventId: ["first", "second"], beforeMs: 1000 },
      condition: ({ state }) => state.offerings < 35,
      alert: callout("low"),
    },
    {
      id: "high-cue",
      on: { kind: "timelineCue", eventId: ["first", "second"], beforeMs: 1000, suppressMs: 10000 },
      condition: ({ state }) => state.offerings >= 35,
      alert: callout("high"),
    },
  ],
} satisfies EncounterDefinition<State>;

const timeline = `timeline 2 "Conditional cues" {
  start Ability id=A000
  event opening 0 name=Opening
  event first 4 name=First
  event second 6 name=Second
}`;
const messages = "[messages]\nopening = 'Opening'\nlow = 'Low'\nhigh = 'High'";
const registration = compileEncounter(definition, timeline, { en: messages, ko: messages });
const boss = { id: "40000001", name: "Boss" };

it("uses each cue deadline's committed encounter state without suppressing later eligible cues", () => {
  const run = encounterDriver(registration, "conditional-cues");
  run.next(combatInput.zone(1, 0, "51F"));
  expect(run.log(100, combatInput.action("A000", boss)).alerts).toMatchObject([
    { messageKey: "opening", dueMs: 100 },
  ]);
  const updated = run.log(3500, combatInput.gain("24A", boss, boss, "23"));
  expect(updated.alerts).toMatchObject([{ messageKey: "low", dueMs: 3100 }]);
  expect(run.upcoming()).toMatchObject([
    { id: "first", remainingMs: 600 },
    { id: "second", remainingMs: 2600 },
  ]);
  expect(run.tick(5100).alerts).toMatchObject([{ messageKey: "high", dueMs: 5100 }]);
});

it.each([false, true])(
  "uses committed delayed state across a sparse tick (intermediate tick %s)",
  (intermediate) => {
    const run = encounterDriver(registration, "conditional-cues");
    run.next(combatInput.zone(1, 0, "51F"));
    run.log(100, combatInput.action("A000", boss));
    run.log(150, combatInput.gain("3FA", boss, boss, "23"));
    if (intermediate) {
      run.tick(1150);
    }
    expect(run.tick(3500).alerts).toMatchObject([{ messageKey: "high", dueMs: 3100 }]);
  },
);

it.each([3100, 3500])(
  "evaluates the cue before a scheduled update at the same deadline (tick %s)",
  (tickAt) => {
    const run = encounterDriver(registration, "conditional-cues");
    run.next(combatInput.zone(1, 0, "51F"));
    run.log(100, combatInput.action("A000", boss));
    run.log(2100, combatInput.gain("3FA", boss, boss, "23"));
    expect(run.tick(tickAt).alerts).toMatchObject([{ messageKey: "low", dueMs: 3100 }]);
    expect(run.tick(5100).alerts).toMatchObject([{ messageKey: "high", dueMs: 5100 }]);
  },
);
