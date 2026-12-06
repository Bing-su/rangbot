// Fixed event times and sequences make ordering and resets explicit.
import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { diagram } from "$src/content/instructions";
import { describe, expect, it, vi } from "vite-plus/test";

import type { RuleContext } from "./encounter-log-rule";
import { session } from "./session";

vi.setConfig({ testTimeout: 5000 });

const castRule = (abilityId: string, messageKey: string) => ({
    id: messageKey,
    on: { eventKind: "StartsUsing", match: { abilityId } },
    scope: "encounter",
    alert: { messageKey },
  }),
  castTimeline = 'timeline 2 "Cast alerts" { start "StartsUsing" id="F63";}';

const parsedAbility = (index: number, packetSequence = "002118CF") =>
  `[23:52:29.585] AOEActionEffect 16:10000001:Player:406F:Action:40000001:Dummy:722003:858E0000:1B:406F8000:0:0:0:0:0:0:0:0:0:0:0:0:44:44:0:10000:::253.56:-214.08:105.98:-2.43:206712:206712:10000:10000:::245.39:-238.26:111.49:0.42:${packetSequence}:${index}:2:00::01:406F:406F:0.600:8D5A`;

it("resets a log-only encounter before handling its combat-entry rule", () => {
  const run = encounterDriver(
    {
      encounter: {
        zoneId: "123",
        resetOn: [{ combatTransition: "entered" }],
        initialState: () => ({ prepared: false, opened: false }),
        encounterLogRules: [
          {
            ...castRule("F63", "prepare"),
            updateState: () => ({ prepared: true, opened: false }),
          },
          {
            id: "opening",
            scope: "encounter",
            on: { eventKind: "InCombat", match: { inGameCombat: true, isGameChanged: true } },
            updateState: ({ state }: { state: Readonly<{ prepared: boolean }> }) => ({
              ...state,
              opened: true,
            }),
            alert: { messageKey: "opening" },
          },
        ],
      },
    },
    "combat-entry",
  );
  run.next({ kind: "zoneSnapshot", zoneId: "123", elapsedMs: 0 });
  run.log(1, "260 104:0:0:0:0");
  run.log(2, combatInput.cast("F63", { id: "40000001", name: "Boss" }));
  expect(run.session.sharedState).toEqual({ prepared: true, opened: false });
  const started = run.log(3, "260 104:0:1:0:1");
  expect(started).toMatchObject({
    contentFailures: [],
    sharedState: { prepared: false, opened: true },
    alerts: [{ messageKey: "opening" }],
  });
});

describe("timeline triggers", () => {
  it("rejects timeline triggers with neither visible nor audible output", () => {
    expect(() =>
      session.create({
        timeline: 'timeline 2 "Visibility" { event "event" 1 name="Event";}',
        timelineTriggers: [{ beforeMs: 0, display: false, entryId: "event", messageKey: "event" }],
        zoneId: "86",
      }),
    ).toThrow(/invisible trigger/);
  });
  it("rejects a measured wait without its value key", () => {
    expect(() =>
      session.create({
        timeline: 'timeline 2 "Wait" { event "cast" 1 name="Cast";}',
        timelineTriggers: [{ beforeMs: 0, entryId: "cast", messageKey: "elapsed", waitMs: 1000 }],
        zoneId: "326",
      }),
    ).toThrow(/measured wait/);
  });
  it("rejects zero display duration and unsafe expiration times", () => {
    const rule = {
        id: "a",
        scope: "encounter",
        on: { eventKind: "gameLog", match: { code: "38", text: "go" } },
      },
      encounter = {
        encounterLogRules: [{ ...rule, alert: { durationMs: 0, messageKey: "a" } }],
        timeline: 'timeline 2 "Alert bounds" {}',

        zoneId: "326",
      },
      valid = session.create({
        ...encounter,
        encounterLogRules: [{ ...rule, alert: { durationMs: 2, messageKey: "a" } }],
      }),
      entered = session.step(valid, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      });
    expect(() => session.create(encounter)).toThrow("Too small: expected number to be >0");
    const unsafe = session.step(entered, {
      elapsedMs: Number.MAX_SAFE_INTEGER,
      kind: "log",
      line: "[12:00:00.000] ChatLog 00:38::go",
      sequence: 2,
    });
    expect(unsafe.contentFailures).toEqual([
      { hook: "logRule", messageKey: "a", reason: "exception" },
    ]);
    expect(unsafe.alerts).toEqual([]);
  });
  it("rearms only the alerts owned by a restarted sequence", () => {
    const encounter = {
        timeline: `timeline 2 "Restart" {
    start "GameLog" code="0038" line="start"
    event "once" 1 name="Once"
    phase opening {
        step main {
            enter "GameLog" code="0038" line="start"
            reaction repeat {
                on "GameLog" code="0038" line="loop-start"
                on "GameLog" code="0038" line="jump"
                event loop 1 name="Loop"
            }
        }
    }
}
`,
        timelineTriggers: [
          { beforeMs: 0, entryId: "once", messageKey: "once" },
          {
            beforeMs: 0,
            entryId: "opening/main/reaction/repeat/loop",
            messageKey: "opening/main/reaction/repeat/loop",
          },
        ],
        zoneId: "326",
      },
      entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      started = session.step(entered, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:0038::start",
        sequence: 2,
      }),
      sequence = session.step(started, {
        elapsedMs: 2000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:0038::loop-start",
        sequence: 3,
      }),
      first = session.step(sequence, { elapsedMs: 3000, kind: "tick", sequence: 4 }),
      jumped = session.step(first, {
        elapsedMs: 5000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:0038::jump",
        sequence: 5,
      }),
      repeated = session.step(jumped, { elapsedMs: 6000, kind: "tick", sequence: 6 });
    expect(sequence.alerts.map((alert) => alert.messageKey)).toEqual(["once"]);
    expect(first.alerts.map((alert) => alert.messageKey)).toEqual([
      "opening/main/reaction/repeat/loop",
    ]);
    expect(repeated.alerts.map((alert) => alert.messageKey)).toEqual([
      "opening/main/reaction/repeat/loop",
    ]);
  });
  it("rejects unknown entries and lead times before the timeline begins", () => {
    const encounter = {
      timeline: 'timeline 2 "Binding" { event "mechanic" 6 name="Mechanic";}',
      timelineTriggers: [{ beforeMs: 2000, entryId: "missing", messageKey: "stack" }],
      zoneId: "326",
    };
    expect(() => session.create(encounter)).toThrow(/Unknown timeline event/);
    expect(() =>
      session.create({
        ...encounter,
        timelineTriggers: [{ beforeMs: 7000, entryId: "mechanic", messageKey: "stack" }],
      }),
    ).toThrow(/precedes/);
  });
  it("fires timeline alerts once across resync, and rearms them on a new pull", () => {
    const initial = session.create({
        timeline: `timeline 2 "Backward correction" {
    start "StartsUsing" id="F63"
    event "anchor" 5 name="Anchor" visible=#false {
        sync 5 "StartsUsing" id="ABC" before=2 after=2
    }
    event "mechanic" 6 name="Mechanic"
}
`,
        timelineTriggers: [{ beforeMs: 2000, entryId: "mechanic", messageKey: "stack" }],
        zoneId: "326",
      }),
      zone = "[12:00:00.000] Territory 01:326:Zone",
      opening = "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
      anchor =
        "[12:00:00.000] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0",
      entered = session.step(initial, { elapsedMs: 0, kind: "log", line: zone, sequence: 1 }),
      synced = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: opening,
        sequence: 2,
      }),
      before = session.step(synced, { elapsedMs: 4999, kind: "tick", sequence: 3 }),
      due = session.step(before, { elapsedMs: 5000, kind: "tick", sequence: 4 }),
      back = session.step(due, { elapsedMs: 7000, kind: "log", line: anchor, sequence: 5 }),
      repeated = session.step(back, { elapsedMs: 8000, kind: "tick", sequence: 6 }),
      reset = session.step(repeated, { elapsedMs: 9000, kind: "reset", sequence: 7 }),
      restarted = session.step(reset, {
        elapsedMs: 10_000,
        kind: "log",
        line: opening,
        sequence: 8,
      }),
      nextPull = session.step(restarted, { elapsedMs: 14_000, kind: "tick", sequence: 9 });
    expect(before.alerts).toEqual([]);
    expect(due.alerts).toMatchObject([
      { dueMs: 5000, instruction: undefined, messageKey: "stack" },
    ]);
    expect(back.alerts).toEqual([]);
    expect(repeated.alerts).toEqual([]);
    expect(nextPull.alerts).toMatchObject([
      { dueMs: 14_000, instruction: undefined, messageKey: "stack" },
    ]);
  });

  it("does not emit timeline alerts skipped by a resync", () => {
    const initial = session.create({
        timeline: `timeline 2 "Forward correction" {
    start "StartsUsing" id="F63"
    event "anchor" 5 name="Anchor" visible=#false {
        sync 5 "StartsUsing" id="ABC" before=3 after=3
    }
    event "mechanic" 6 name="Mechanic"
}
`,
        timelineTriggers: [{ beforeMs: 2000, entryId: "mechanic", messageKey: "stack" }],
        zoneId: "326",
      }),
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      }),
      jumped = session.step(synced, {
        elapsedMs: 4000,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 3,
      }),
      next = session.step(jumped, { elapsedMs: 5000, kind: "tick", sequence: 4 });
    expect(jumped.alerts).toEqual([]);
    expect(next.alerts).toEqual([]);
  });
});
describe("ability-execution synchronization", () => {
  const caster = { id: "400000AB", name: "Boss" };
  const effect = (actionSequence: string, targetIndex?: number) =>
    combatInput.action(
      "A001",
      caster,
      targetIndex === undefined
        ? { actionSequence }
        : { actionSequence, targetIndex, targetCount: 3 },
    );
  const startWithSync = (matcher = `id="A001" source="${caster.name}"`) => {
    const run = encounterDriver(
      {
        encounter: {
          zoneId: "326",
          timeline: `timeline 2 "Effect rows" {
          start GameLog code="0038" line="begin"
          wipe SystemLogMessage id="7DE"
          sync 5 Ability before=2 after=2 ${matcher}
          event next 15 name=Next
        }`,
        },
      },
      "ability-effects",
    );
    run.next(combatInput.zone(1, 0, "326"));
    run.log(1000, "ChatLog 00:0038::begin");
    return run;
  };
  const origin = (run: ReturnType<typeof startWithSync>) =>
    run.session.structured?.frame.clocks[0]?.originMs;

  it.each([
    ["21 then 22", effect("A1"), effect("000000a1", 1)],
    ["22 then 21", effect("A1", 1), effect("000000a1")],
    ["22 without target zero", effect("A1", 1), effect("000000a1", 2)],
  ])("uses the first received row for %s", (_label, first, sibling) => {
    const run = startWithSync();
    run.log(5500, first);
    expect(origin(run)).toBe(500);
    run.log(5600, sibling);
    expect(origin(run)).toBe(500);
    run.log(5700, effect("A2"));
    expect(origin(run)).toBe(700);
    expect(run.failures).toEqual([]);
  });

  it("does not reopen a target batch after unrelated actions or another use of the ability", () => {
    const run = startWithSync();
    run.log(5500, effect("A1", 2));
    expect(origin(run)).toBe(500);
    for (let index = 0; index < 96; index += 1) {
      run.log(5501 + index, combatInput.action("A002", caster));
    }
    expect(run.session.actionExecutions.get(caster.id)?.has("A002")).toBe(false);
    run.log(5650, effect("A2", 0));
    expect(origin(run)).toBe(650);
    run.log(5700, effect("A1", 1));
    expect(origin(run)).toBe(650);
    expect(run.failures).toEqual([]);
  });

  it("retains a target-sensitive execution even when its first target cannot sync", () => {
    const run = startWithSync('id="A001" targetId="10000002"');
    const target = { id: "10000002", name: "Other" };
    run.log(5500, effect("A1"));
    run.log(
      5600,
      combatInput.action("A001", caster, {
        target,
        actionSequence: "000000a1",
        targetIndex: 1,
        targetCount: 3,
      }),
    );
    expect(origin(run)).toBe(1000);

    run.log(
      5700,
      combatInput.action("A001", caster, {
        target,
        actionSequence: "A2",
        targetIndex: 1,
        targetCount: 3,
      }),
    );
    expect(origin(run)).toBe(700);
  });

  it("keeps the first spelling of an execution when a later row has leading zeroes", () => {
    const run = startWithSync('{ regex id "0000A001"; }');
    run.log(5500, effect("A1"));
    run.log(
      5600,
      combatInput.action("0000A001", caster, {
        actionSequence: "A1",
        targetIndex: 1,
        targetCount: 3,
      }),
    );
    expect(origin(run)).toBe(1000);
    run.log(5700, combatInput.action("0000A001", caster, { actionSequence: "A2" }));
    expect(origin(run)).toBe(700);
  });

  it("syncs on the first row when a literal ability ID differs only in padding", () => {
    const run = startWithSync('id="0000a001"');
    run.log(5500, effect("A1"));
    expect(origin(run)).toBe(500);
    run.log(5600, combatInput.action("0000A001", caster, { actionSequence: "000a1" }));
    expect(origin(run)).toBe(500);
  });

  it("supports regex-only Ability matchers", () => {
    const run = startWithSync('sourceId="400000AB" { regex id "A00[12]"; }');
    run.log(5500, effect("A1", 1));
    expect(origin(run)).toBe(500);
    run.log(5600, effect("A1"));
    expect(origin(run)).toBe(500);
    const unrelated = { id: "400000BC", name: "Other" };
    run.log(5650, combatInput.action("A002", unrelated));
    expect(run.session.actionExecutions.has(unrelated.id)).toBe(false);
    run.log(5700, combatInput.action("A002", caster));
    expect(origin(run)).toBe(700);
  });

  it("filters fixed-width Ability patterns without changing which row owns the execution", () => {
    const run = startWithSync('{ regex id "A00[12]|0000A00[34]"; }');
    run.log(5300, combatInput.action("A005", caster));
    expect(run.session.actionExecutions.size).toBe(0);

    run.log(5400, combatInput.action("A003", caster, { actionSequence: "A1" }));
    run.log(
      5500,
      combatInput.action("0000A003", caster, {
        actionSequence: "000000a1",
        targetIndex: 1,
        targetCount: 2,
      }),
    );
    expect(origin(run)).toBe(1000);

    run.log(
      5600,
      combatInput.action("0000A003", caster, {
        actionSequence: "A2",
        targetIndex: 1,
        targetCount: 2,
      }),
    );
    expect(origin(run)).toBe(600);
    run.log(5700, combatInput.action("A003", caster, { actionSequence: "a2" }));
    expect(origin(run)).toBe(600);
    run.log(5800, combatInput.action("A002", caster));
    expect(origin(run)).toBe(800);
  });

  it("keeps target batches across a wipe and clears them on entry to the same zone ID", () => {
    const run = startWithSync();
    run.log(5500, effect("A1", 0));
    run.log(5600, "SystemLogMessage 29:80000001:7DE:0:0:F");
    run.log(6000, "ChatLog 00:0038::begin");
    run.log(10500, effect("A1", 1));
    expect(origin(run)).toBe(6000);

    run.log(10600, "Territory 01:326:Zone");
    expect(origin(run)).toBe(6000);
    run.log(10700, effect("A1", 1));
    expect(origin(run)).toBe(5700);
    expect(run.failures).toEqual([]);
  });

  it("keeps the prior action history when the next territory entry is missing", () => {
    const run = startWithSync();
    run.log(5500, effect("A1", 0));
    expect(origin(run)).toBe(500);
    run.log(5600, "SystemLogMessage 29:80000001:7DE:0:0:F");

    // The next instance reuses the packet number, and its territory entry is absent.
    run.log(120_000, "ChatLog 00:0038::begin");
    const reused = effect("000000a1", 1).split("|");
    reused[1] = "2021-07-27T12:50:22.4630000-04:00";
    run.log(124_750, reused.join("|"));
    expect(run.upcoming()).toEqual([{ id: "next", remainingMs: 10_250 }]);

    run.log(125_500, effect("A2"));
    expect(run.upcoming()).toEqual([{ id: "next", remainingMs: 10_000 }]);
    run.log(125_600, "Territory 01:326:Zone");
    reused[1] = "2021-07-27T12:50:23.7130000-04:00";
    run.log(126_000, reused.join("|"));
    expect(run.upcoming()).toEqual([{ id: "next", remainingMs: 10_000 }]);
    expect(run.failures).toEqual([]);
  });

  it("resynchronizes execution anchors only within their configured window", () => {
    const encounter = {
        timeline: `timeline 2 "Execution sync" {
    start "GameLog" code="0038" line="start"
    event "anchor" 5 name="Anchor" visible=#false {
        sync 5 "Ability" id="406F" before=1 after=1
    }
    event "next" 9 name="Next"
}
`,
        zoneId: "326",
      },
      entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      started = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:0038::start",
        sequence: 2,
      }),
      early = session.step(started, {
        elapsedMs: 4900,
        kind: "log",
        line: parsedAbility(0, "002118CE"),
        sequence: 3,
      }),
      valid = session.step(early, {
        elapsedMs: 5000,
        kind: "log",
        line: parsedAbility(0),
        sequence: 4,
      }),
      interleaved = session.step(valid, {
        elapsedMs: 5100,
        kind: "log",
        line: parsedAbility(0, "002118D0").replace(":406F:Action:", ":4070:Action:"),
        sequence: 5,
      }),
      other = session.step(interleaved, {
        elapsedMs: 5500,
        kind: "log",
        line: parsedAbility(1, "002118cf"),
        sequence: 6,
      });
    expect(early.structured?.frame.clocks[0]?.originMs).toBe(1000);
    expect(valid.structured?.frame.clocks[0]?.originMs).toBe(0);
    expect(other.structured?.frame.clocks[0]?.originMs).toBe(0);
  });
  it.each([0, 1])("starts on the first received effect row at index %s", (firstIndex) => {
    const encounter = {
        encounterLogRules: [
          {
            id: "per-target",
            on: { eventKind: "NetworkAOEAbility", match: { targetId: "40000002" } },
            alert: { messageKey: "targetReceived" },
          },
        ],
        timeline: `timeline 2 "First target" {
    start "Ability" id="406F"
    event "next" 5 name="Next"
}
`,
        zoneId: "326",
      },
      entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      cast = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:10000001:Player:406F:Action:40000001:Dummy:1.00:0:0:0:0",
        sequence: 2,
      }),
      other = session.step(cast, {
        elapsedMs: 2000,
        kind: "log",
        line: parsedAbility(firstIndex),
        sequence: 3,
      }),
      executed = session.step(other, {
        elapsedMs: 3000,
        kind: "log",
        line: parsedAbility(1 - firstIndex).replace(":40000001:Dummy:", ":40000002:Other:"),
        sequence: 4,
      });
    expect(session.upcoming(cast, 1)).toEqual([]);
    expect(session.upcoming(other, 1)).toEqual([{ id: "next", remainingMs: 5000 }]);
    expect(session.upcoming(executed, 1)).toEqual([{ id: "next", remainingMs: 4000 }]);
    expect(executed.alerts).toMatchObject([{ messageKey: "targetReceived" }]);

    const reset = session.step(executed, { elapsedMs: 3500, kind: "reset", sequence: 5 });
    const restarted = session.step(reset, {
      elapsedMs: 4000,
      kind: "log",
      line: parsedAbility(firstIndex),
      sequence: 6,
    });
    expect(session.upcoming(restarted, 1)).toEqual([{ id: "next", remainingMs: 5000 }]);
  });
});

describe("chat log rules", () => {
  it("does not run a suppressed resolver and provides a frozen context", () => {
    const calls: string[] = [],
      encounter = {
        encounterLogRules: [
          {
            id: "test",
            scope: "encounter",
            on: { eventKind: "gameLog", match: { code: "38", text: "test" } },
            alert: { messageKey: "test" },
            resolve: ({ context }: RuleContext) => {
              calls.push(context.logLanguage);
              return { language: context.logLanguage };
            },
            suppressMs: 5000,
          },
        ],
        timeline: 'timeline 2 "Chat" {}',

        zoneId: "326",
      },
      entered = session.step(session.create(encounter, { logLanguage: "ko" }), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      first = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:38::test",
        sequence: 2,
      }),
      second = session.step(first, {
        elapsedMs: 2,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:38::test",
        sequence: 3,
      });
    expect(Object.isFrozen(first.context)).toBe(true);
    expect(calls).toEqual(["ko"]);
    expect(second.alerts).toEqual([]);
  });
  it("isolates invalid resolver values without suppressing another matching rule", () => {
    const encounter = {
        encounterLogRules: [
          {
            id: "test",
            groupId: "shared",
            scope: "encounter",
            on: { eventKind: "gameLog", match: { code: "38", text: "test" } },
            alert: { messageKey: "test" },
            resolve: () => ({ bad: { nested: true } }),
            suppressMs: 10,
          },
          {
            id: "valid",
            groupId: "shared",
            scope: "encounter",
            on: { eventKind: "gameLog", match: { code: "38", text: "test" } },
            alert: { messageKey: "valid" },
            suppressMs: 10,
          },
        ],
        timeline: 'timeline 2 "Chat" {}',

        zoneId: "326",
      },
      entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      next = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:38::test",
        sequence: 2,
      });
    expect(next.contentFailures).toEqual([
      { hook: "logRule", messageKey: "test", reason: "invalidResult" },
    ]);
    expect(next.alerts).toMatchObject([{ messageKey: "valid" }]);
    expect(next.sequence).toBe(2);
    expect(entered.sequence).toBe(1);
    expect(entered.pending).toEqual([]);
  });
});
describe("pending alert delivery", () => {
  it("partitions pending alerts at the exact deadline without changing the previous queue", () => {
    const initial = session.create({ zoneId: "326" }),
      pending = [
        { dueMs: 30, instruction: undefined, messageKey: "future" },
        { dueMs: 20, instruction: undefined, messageKey: "first-at-deadline" },
        { dueMs: 10, instruction: undefined, messageKey: "overdue" },
        { dueMs: 20, instruction: undefined, messageKey: "second-at-deadline" },
      ],
      previous = { ...initial, pending },
      result = session.step(previous, { elapsedMs: 20, kind: "tick", sequence: 1 });
    // Equal-time alerts preserve insertion order while future work stays queued.
    expect(result.alerts.map((alert) => alert.messageKey)).toEqual([
      "overdue",
      "first-at-deadline",
      "second-at-deadline",
    ]);
    expect(result.pending.map((alert) => alert.messageKey)).toEqual(["future"]);
    expect(previous.pending.map((alert) => alert.messageKey)).toEqual([
      "future",
      "first-at-deadline",
      "overdue",
      "second-at-deadline",
    ]);
  });
});

describe("encounter session", () => {
  it("replays network-format zone and cast events through the same session", () => {
    const initial = session.create({
        timeline: `timeline 2 "Cast" {
    start "StartsUsing" id="ABCD"
    event "next" 1 name="Next"
}
`,
        encounterLogRules: [castRule("ABCD", "alert")],
        zoneId: "326",
      }),
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "01|2026-10-30T12:00:00.1234567+09:00|326|Example|0123456789abcdef",
        sequence: 1,
      }),
      cast = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "20|2026-10-30T12:00:01.1234567+09:00|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|0123456789abcdef",
        sequence: 2,
      });
    expect(session.upcoming(cast, 1)).toStrictEqual([{ id: "next", remainingMs: 1000 }]);
    expect(cast.alerts).toStrictEqual([
      { scope: "encounter", dueMs: 1, instruction: undefined, messageKey: "alert" },
    ]);
  });

  it("synchronizes only in the selected zone and resets after source loss", () => {
    const initial = session.create({
        timeline: `timeline 2 "Resume on cast" {
    start "StartsUsing" id="F63"
    phase main {
        step main {
            enter "StartsUsing" id="F63" resume-at=5
            event next 9 name="Next"
        }
    }
}
`,
        zoneId: "326",
      }),
      cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
      beforeZone = session.step(initial, { elapsedMs: 1000, kind: "log", line: cast, sequence: 1 }),
      entered = session.step(beforeZone, {
        elapsedMs: 2000,
        kind: "log",
        line: "[14:13:17.993] Territory 01:326:Kugane Ohashi",
        sequence: 2,
      }),
      synced = session.step(entered, { elapsedMs: 3000, kind: "log", line: cast, sequence: 3 }),
      repeatedZone = session.step(synced, {
        elapsedMs: 4000,
        kind: "log",
        line: "[14:13:18.000] Territory 01:326:Kugane Ohashi",
        sequence: 4,
      }),
      lost = session.step(repeatedZone, { elapsedMs: 5000, kind: "sourceLost", sequence: 5 });

    expect(session.upcoming(beforeZone, 5)).toStrictEqual([]);
    expect(session.upcoming(repeatedZone, 5)).toStrictEqual([
      { id: "main/main/next", remainingMs: 3000 },
    ]);
    expect(session.upcoming(lost, 5)).toStrictEqual([]);
    expect(lost.zoneId).toBeUndefined();
    expect(session.upcoming(synced, 5)).toStrictEqual([
      { id: "main/main/next", remainingMs: 4000 },
    ]);
  });

  it("rejects malformed and out-of-order input without changing the prior session", () => {
    const initial = session.create({ zoneId: "326" }),
      current = session.step(initial, {
        elapsedMs: 1000,
        kind: "log",
        line: "unrelated",
        sequence: 2,
      });
    expect(() =>
      session.step(current, {
        elapsedMs: 2000,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:missing",
        sequence: 3,
      }),
    ).toThrow(/Invalid supported/);
    expect(() =>
      session.step(current, { elapsedMs: 2000, kind: "log", line: "unrelated", sequence: 2 }),
    ).toThrow(/out of order/);
    expect(() =>
      session.step(current, { elapsedMs: 999, kind: "sourceLost", sequence: 3 }),
    ).toThrow(/out of order/);
    expect(current.sequence).toBe(2);
  });

  it("advances without logs and clears a failed pull without losing the zone", () => {
    const initial = session.create({
        timeline: `timeline 2 "Next after reset" {
    start "StartsUsing" id="F63"
    event "next" 5 name="Next"
}
`,
        zoneId: "326",
      }),
      entered = session.step(initial, {
        elapsedMs: 1000,
        kind: "log",
        line: "[14:13:17.993] Territory 01:326:Kugane Ohashi",
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 2000,
        kind: "log",
        line: "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      }),
      ticking = session.step(synced, { elapsedMs: 4000, kind: "tick", sequence: 3 }),
      reset = session.step(ticking, { elapsedMs: 5000, kind: "reset", sequence: 4 });

    expect(session.upcoming(ticking, 5)).toStrictEqual([{ id: "next", remainingMs: 3000 }]);
    expect(session.upcoming(reset, 5)).toStrictEqual([]);
    expect(reset.zoneId).toBe("326");
  });

  it("keeps the first anchor until a zone change or source loss", () => {
    const initial = session.create({
        timeline: `timeline 2 "First anchor" {
    start "StartsUsing" id="F63"
    event "next" 9 name="Next"
}
`,
        zoneId: "326",
      }),
      zone = "[14:13:17.993] Territory 01:326:Kugane Ohashi",
      otherZone = "[14:13:17.993] Territory 01:31F:Other",
      cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
      entered = session.step(initial, { elapsedMs: 1000, kind: "log", line: zone, sequence: 1 }),
      synced = session.step(entered, { elapsedMs: 2000, kind: "log", line: cast, sequence: 2 }),
      repeated = session.step(synced, { elapsedMs: 3000, kind: "log", line: cast, sequence: 3 }),
      left = session.step(repeated, { elapsedMs: 4000, kind: "log", line: otherZone, sequence: 4 }),
      wrongZone = session.step(left, { elapsedMs: 5000, kind: "log", line: cast, sequence: 5 }),
      lost = session.step(wrongZone, { elapsedMs: 6000, kind: "sourceLost", sequence: 6 }),
      reentered = session.step(lost, { elapsedMs: 7000, kind: "log", line: zone, sequence: 7 }),
      recovered = session.step(reentered, {
        elapsedMs: 8000,
        kind: "log",
        line: cast,
        sequence: 8,
      });

    expect(session.upcoming(repeated, 5)).toStrictEqual([{ id: "next", remainingMs: 8000 }]);
    expect(session.upcoming(wrongZone, 5)).toStrictEqual([]);
    expect(session.upcoming(recovered, 5)).toStrictEqual([{ id: "next", remainingMs: 9000 }]);
  });

  it("delivers delayed alerts once in due order and cancels them on reset", () => {
    const initial = session.create({
        timeline: castTimeline,
        encounterLogRules: [
          { ...castRule("F63", "late"), delayMs: 2000 },
          { ...castRule("f63", "early"), delayMs: 1000 },
        ],
        zoneId: "326",
      }),
      cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[14:13:17.993] Territory 01:326:Kugane Ohashi",
        sequence: 1,
      }),
      queued = session.step(entered, { elapsedMs: 1000, kind: "log", line: cast, sequence: 2 }),
      due = session.step(queued, { elapsedMs: 4000, kind: "tick", sequence: 3 }),
      next = session.step(due, { elapsedMs: 4001, kind: "tick", sequence: 4 }),
      queuedAgain = session.step(next, { elapsedMs: 5000, kind: "log", line: cast, sequence: 5 }),
      reset = session.step(queuedAgain, { elapsedMs: 7000, kind: "reset", sequence: 6 }),
      afterReset = session.step(reset, { elapsedMs: 8000, kind: "tick", sequence: 7 }),
      left = session.step(queuedAgain, {
        elapsedMs: 7000,
        kind: "log",
        line: "[14:13:17.993] Territory 01:31F:Other",
        sequence: 6,
      }),
      lost = session.step(queuedAgain, { elapsedMs: 7000, kind: "sourceLost", sequence: 6 });

    expect(queued.alerts).toStrictEqual([]);
    expect(due.alerts).toStrictEqual([
      { scope: "encounter", dueMs: 2000, instruction: undefined, messageKey: "early" },
      { scope: "encounter", dueMs: 3000, instruction: undefined, messageKey: "late" },
    ]);
    expect(next.alerts).toStrictEqual([]);
    expect(reset.alerts).toStrictEqual([]);
    expect(afterReset.alerts).toStrictEqual([]);
    expect([left.alerts, left.logRuleTasks, lost.alerts, lost.logRuleTasks]).toStrictEqual([
      [],
      [],
      [],
      [],
    ]);
  });

  it("delivers a zero-delay trigger immediately only in its configured zone", () => {
    const initial = session.create({
        timeline: castTimeline,
        encounterLogRules: [castRule("F63", "now")],
        zoneId: "326",
      }),
      cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
      outside = session.step(initial, { elapsedMs: 0, kind: "log", line: cast, sequence: 1 }),
      entered = session.step(outside, {
        elapsedMs: 1,
        kind: "log",
        line: "[14:13:17.993] Territory 01:326:Kugane Ohashi",
        sequence: 2,
      }),
      matched = session.step(entered, { elapsedMs: 2, kind: "log", line: cast, sequence: 3 });
    expect(outside.alerts).toStrictEqual([]);
    expect(matched.alerts).toStrictEqual([
      { scope: "encounter", dueMs: 2, instruction: undefined, messageKey: "now" },
    ]);
    expect(matched.logRuleTasks).toStrictEqual([]);
  });

  it("validates and delivers an oriented 3×3 instruction with its text key", () => {
    const instruction = diagram.grid3x3({ column: 2, north: "top", row: 0 }),
      alert = { instruction, messageKey: "northEast" },
      rule = { ...castRule("F63", "northEast"), delayMs: 1000, alert },
      encounter = {
        timeline: castTimeline,
        encounterLogRules: [rule],
        zoneId: "326",
      },
      initial = session.create(encounter),
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[14:13:17.993] Territory 01:326:Kugane Ohashi",
        sequence: 1,
      }),
      queued = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      }),
      matched = session.step(queued, { elapsedMs: 1001, kind: "tick", sequence: 3 });

    expect(queued.alerts).toStrictEqual([]);
    expect(matched.alerts).toStrictEqual([
      { scope: "encounter", dueMs: 1001, instruction, messageKey: "northEast" },
    ]);
    expect(() =>
      session.create({
        ...encounter,
        encounterLogRules: [
          { ...rule, alert: { ...alert, instruction: { ...instruction, kind: "arenaGrid3x3" } } },
        ],
      }),
    ).toThrow("Unrecognized key");
    expect(() =>
      session.create({
        ...encounter,
        encounterLogRules: [
          {
            ...rule,
            alert: { ...alert, instruction: { ...instruction, reference: { kind: "arena" } } },
          },
        ],
      }),
    ).toThrow(/Invalid option: expected one of.*top.*right.*bottom.*left/);
  });

  it("resynchronizes only when a cast matches an anchor's time window", () => {
    const initial = session.create({
        timeline: `timeline 2 "Cast window" {
    start "StartsUsing" id="F63"
    event "anchor" 5 name="Anchor" visible=#false {
        sync 5 "StartsUsing" id="ABC" before=1 after=1
    }
    event "next" 9 name="Next"
}
`,
        zoneId: "326",
      }),
      zone = "[14:13:17.993] Territory 01:326:Kugane Ohashi",
      opening =
        "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
      anchor =
        "[12:47:23.174] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0",
      entered = session.step(initial, { elapsedMs: 0, kind: "log", line: zone, sequence: 1 }),
      synced = session.step(entered, { elapsedMs: 1000, kind: "log", line: opening, sequence: 2 }),
      tooEarly = session.step(synced, { elapsedMs: 4900, kind: "log", line: anchor, sequence: 3 }),
      boundary = session.step(tooEarly, {
        elapsedMs: 5000,
        kind: "log",
        line: anchor,
        sequence: 4,
      }),
      late = session.step(synced, { elapsedMs: 6500, kind: "log", line: anchor, sequence: 3 });

    expect(tooEarly.structured?.frame.clocks[0]?.originMs).toBe(1000);
    expect(boundary.structured?.frame.clocks[0]?.originMs).toBe(0);
    expect(late.structured?.frame.clocks[0]?.originMs).toBe(1500);
    expect(session.upcoming(late, 1)).toStrictEqual([{ id: "next", remainingMs: 4000 }]);
  });

  it("chooses the earliest-ending matching anchor without mutating the prior session", () => {
    const initial = session.create({
        timeline: `timeline 2 "Conflicting cast anchors" {
    start "StartsUsing" id="F63"
    event "a" 5 name="A" visible=#false {
        sync 5 "StartsUsing" id="ABC" before=1 after=1
    }
    event "b" 5.1 name="B" visible=#false {
        sync 5.1 "StartsUsing" id="ABC" before=1 after=1
    }
}
`,
        zoneId: "326",
      }),
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      });
    const corrected = session.step(synced, {
      elapsedMs: 6250,
      kind: "log",
      line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0",
      sequence: 3,
    });
    expect(corrected.structured?.frame.clocks[0]?.originMs).toBe(1250);
    expect(corrected.structured?.frame.diagnostics).toEqual([]);
    expect(synced.structured?.frame.clocks[0]?.originMs).toBe(1000);
  });
});

describe("trigger conditions", () => {
  it("evaluates TypeScript trigger conditions against the parsed cast", () => {
    const initial = session.create({
        timeline: castTimeline,
        encounterLogRules: [
          {
            ...castRule("F63", "tamper"),
            condition: ({ event }: RuleContext<"StartsUsing">) =>
              Reflect.set(event, "sourceId", "40000000"),
          },
          {
            ...castRule("F63", "boss"),
            condition: ({ event }: RuleContext<"StartsUsing">) => event.sourceId === "40024FC4",
          },
          {
            ...castRule("F63", "other"),
            condition: ({ event }: RuleContext<"StartsUsing">) => event.sourceId === "40000000",
          },
        ],
        zoneId: "326",
      }),
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      cast = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      });
    expect(cast.alerts).toStrictEqual([
      { scope: "encounter", dueMs: 1, instruction: undefined, messageKey: "boss" },
    ]);
  });

  it("rejects trigger conditions that are not synchronous booleans", () => {
    const encounter = {
        timeline: castTimeline,
        encounterLogRules: [{ ...castRule("F63", "bad"), condition: () => "yes" }],
        zoneId: "326",
      },
      entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      next = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      });
    expect(next.contentFailures).toEqual([
      { hook: "logRule", messageKey: "bad", reason: "invalidResult" },
    ]);
    expect(next.alerts).toEqual([]);
    expect(next.sequence).toBe(2);
    expect(entered.sequence).toBe(1);
  });
});
