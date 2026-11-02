import { describe, expect, it } from "vite-plus/test";

import ambiguous from "../../tests/fixtures/ambiguous-timeline.kdl?raw";
import fixture from "../../tests/fixtures/structured-encounter";
import chatRules from "./chat-rules";
import router from "./encounter-router";
import inputAdapter from "./input-adapter";
import replay from "./replay";
import session from "./session";
import verifyContent from "./verify-content";

const sourceId = "structured-host",
  log = (sequence: number, elapsedMs: number, line: string) => ({
    elapsedMs,
    imported: false,
    kind: "log",
    line,
    sequence,
    sourceId,
  }),
  echo = (sequence: number, elapsedMs: number, text: string) =>
    log(sequence, elapsedMs, `[12:00:00.000] ChatLog 00:0038::${text}`),
  tick = (sequence: number, elapsedMs: number) => ({ elapsedMs, kind: "tick", sequence, sourceId }),
  beginning = [
    log(1, 0, "[12:00:00.000] Territory 01:123:Fixture"),
    echo(2, 0, "start-structured"),
  ],
  start = () => replay.runOrdered(fixture.encounter, sourceId, beginning).current,
  advance = (state: ReturnType<typeof start>, input: unknown) =>
    inputAdapter.step(state, input).state;

// Keep the boundary cases together so received-order behavior can be compared directly.
// oxlint-disable-next-line max-statements
describe("structured timelines in ordered sessions", () => {
  it("registers derived exact subscriptions and reports all inactive-path translations", async () => {
    const missing = await verifyContent.inspect(fixture.encounter, {
      en: "[messages]",
      ko: "[messages]",
    });
    expect(chatRules.fromEncounter(fixture.encounter).map((rule) => rule.text)).toEqual([
      "start-structured",
      "wipe-structured",
      "left-structured",
      "right-structured",
      "merge-structured",
      "cycle-structured",
      "exit-structured",
    ]);
    expect(await verifyContent.inspect(fixture.encounter, fixture.catalogs)).toEqual({
      en: [],
      ko: [],
    });
    expect(missing.en).toContain("right");
  });

  it("projects structured rows and delivers a delayed lead exactly once", () => {
    const initial = start(),
      lead = advance(initial, tick(3, 1000)),
      alert = advance(lead, tick(4, 1500)),
      active = advance(alert, tick(5, 2500));
    expect(initial.session.timeline.entries).toEqual([]);
    expect(session.upcoming(initial.session).map((row) => row.id)).toEqual(["opening", "root"]);
    expect(lead.session.alerts).toEqual([]);
    expect(alert.session.alerts).toMatchObject([
      {
        dueMs: 1500,
        messageKey: "openingWarning",
        severity: "alert",
      },
    ]);
    expect(alert.session.alerts[0]?.timelineOwner?.occurrenceId).toBeTypeOf("string");
    expect(active.session.alerts).toEqual([]);
    expect(session.upcoming(active.session)[0]).toMatchObject({
      active: true,
      id: "opening",
      progress: 0.5,
      remainingMs: 500,
    });
  });

  it("cancels undelivered option alerts on merge while preserving earlier logical deliveries", () => {
    const selected = advance(start(), echo(3, 3000, "left-structured")),
      merged = advance(selected, echo(4, 6000, "merge-structured")),
      after = advance(merged, tick(5, 7500)),
      earlier = {
        ...fixture.encounter,
        timelineTriggers: [
          { beforeMs: 0, delayMs: 1000, entryId: "left", messageKey: "leftWarning" },
        ],
      },
      result = replay.runOrdered(earlier, sourceId, [
        ...beginning,
        echo(3, 3000, "left-structured"),
        echo(4, 6000, "merge-structured"),
      ]);
    expect(merged.session.pending).toEqual([]);
    expect(after.session.alerts).toEqual([]);
    expect(merged.session.structured?.frame.history[0]?.optionId).toBe("left");
    expect(session.upcoming(merged.session).map((row) => row.id)).toEqual(["merged", "root"]);
    expect(result.current.session.alerts).toMatchObject([
      { dueMs: 5000, messageKey: "leftWarning" },
    ]);
  });

  it("preserves root ownership across phases and rearms repeated cues with new occurrences", () => {
    const cycle = advance(start(), echo(3, 8000, "cycle-structured")),
      first = advance(cycle, tick(4, 10_000)),
      second = advance(first, tick(5, 13_000));
    expect(first.session.alerts.map((alert) => [alert.messageKey, alert.dueMs])).toEqual([
      ["rootWarning", 9000],
      ["pulseWarning", 9700],
    ]);
    expect(second.session.alerts).toMatchObject([{ dueMs: 12_700, messageKey: "pulseWarning" }]);
    expect(first.session.alerts[1]?.timelineOwner?.occurrenceId).not.toBe(
      second.session.alerts[0]?.timelineOwner?.occurrenceId,
    );
  });

  it.each(["reset", "sourceLost"])("clears pending structured work on %s", (kind) => {
    const pending = advance(start(), tick(3, 1000)),
      cleared = advance(pending, { elapsedMs: 1200, kind, sequence: 4, sourceId }),
      later = advance(cleared, tick(5, 3000));
    expect(cleared.session.cleared).toBe(true);
    expect(later.session.alerts).toEqual([]);
    expect(session.upcoming(later.session)).toEqual([]);
  });

  it("resets on source gaps, zone exit and player replacement without matching imported logs", () => {
    const imported = inputAdapter.step(start(), {
        ...echo(3, 1000, "wipe-structured"),
        imported: true,
      }),
      lost = inputAdapter.step(imported.state, tick(5, 1200)),
      zone = advance(start(), log(3, 1000, "[12:00:00.000] Territory 01:124:Other")),
      player = advance(start(), log(3, 500, "[12:00:00.000] ChangePrimaryPlayer 02:10000001:One")),
      changed = advance(player, log(4, 1000, "[12:00:00.000] ChangePrimaryPlayer 02:10000002:Two"));
    expect(imported.outcome).toBe("skippedImport");
    expect(imported.state.session.structured?.frame.running).toBe(true);
    expect(lost.outcome).toBe("discontinuity");
    expect(lost.state.session.structured?.frame.running).toBe(false);
    expect(zone.session.structured?.frame.running).toBe(false);
    expect(changed.session.structured?.frame.running).toBe(false);
  });

  it("keeps duplicate territory behavior and the same-source received order explicit", () => {
    const duplicate = advance(start(), log(3, 500, "[12:00:00.000] Territory 01:123:Fixture")),
      lead = advance(duplicate, tick(4, 1000)),
      wipe = advance(lead, echo(5, 1500, "wipe-structured"));
    expect(duplicate.session.structured?.frame.running).toBe(true);
    expect(wipe.session.alerts).toEqual([]);
    expect(wipe.session.cleared).toBe(true);
    expect(() => advance(start(), { ...tick(3, 500), sourceId: "different" })).toThrow("source");
  });

  it("uses the same session through routing and repeatable ordered replay", () => {
    const inputs = [...beginning, tick(3, 1500)],
      replayed = replay.runOrdered(fixture.encounter, sourceId, inputs),
      repeated = replay.runOrdered(fixture.encounter, sourceId, inputs);
    let routed = router.create([{ encounter: fixture.encounter, id: "structured" }], sourceId);
    for (const input of inputs) {
      routed = router.step(routed, input).state;
    }
    expect(routed.selectedId).toBe("structured");
    expect(routed.session.alerts).toEqual(replayed.current.session.alerts);
    expect(repeated.current).toEqual(replayed.current);
  });

  it("rejects mixed formats, unsupported inputs and unsupported trigger stages before registration", () => {
    // Null is invalid external data, not a request for an empty legacy timeline.
    // oxlint-disable-next-line unicorn/no-null
    expect(() => session.create({ entries: null, zoneId: "123" })).toThrow();
    expect(() => session.create({ ...fixture.encounter, entries: [] })).toThrow("either");
    expect(() => session.create({ ...fixture.encounter, syncAbilityId: "ABCD" })).toThrow("legacy");
    expect(() =>
      session.create({
        ...fixture.encounter,
        timeline: 'timeline 1 "Unavailable" { start "InCombat"; }',
      }),
    ).toThrow("InCombat");
    expect(() =>
      session.create({
        ...fixture.encounter,
        timelineTriggers: [
          {
            beforeMs: 0,
            elapsedValueKey: "elapsed",
            entryId: "opening",
            messageKey: "openingWarning",
            waitMs: 10,
          },
        ],
      }),
    ).toThrow("waits");
    expect(() =>
      session.create({
        ...fixture.encounter,
        timelineTriggers: [{ beforeMs: 0, entryId: "unknown", messageKey: "openingWarning" }],
      }),
    ).toThrow("Unknown");
  });

  it.each([
    [1000, true],
    [2000, false],
    [3000, false],
  ] as const)("applies delay %s before the exact scope-closure boundary", (delayMs, delivered) => {
    const encounter = {
        ...fixture.encounter,
        timelineTriggers: [{ beforeMs: 0, delayMs, entryId: "left", messageKey: "leftWarning" }],
      },
      result = replay.runOrdered(encounter, sourceId, [
        ...beginning,
        echo(3, 3000, "left-structured"),
        echo(4, 6000, "merge-structured"),
      ]);
    expect(result.current.session.alerts.length > 0).toBe(delivered);
    expect(result.current.session.pending).toEqual([]);
  });

  it("preserves received-record order for a tick and a later wipe at the same source time", () => {
    const delivered = advance(start(), tick(3, 1500)),
      wiped = advance(delivered, echo(4, 1500, "wipe-structured")),
      wipeFirst = advance(start(), echo(3, 1500, "wipe-structured")),
      afterWipe = advance(wipeFirst, tick(4, 1500));
    expect(delivered.session.alerts.map((alert) => alert.messageKey)).toEqual(["openingWarning"]);
    expect(wiped.session.alerts).toEqual([]);
    expect(afterWipe.session.alerts).toEqual([]);
    expect(wiped.session.cleared).toBe(true);
    expect(delivered.session.structured?.frame.running).toBe(true);
  });

  it("rejects ambiguous execution atomically without mutating the prior session", () => {
    const encounter = {
        ...fixture.encounter,
        timeline: ambiguous,
        timelineTriggers: fixture.encounter.timelineTriggers.filter(
          (trigger) => trigger.entryId === "opening",
        ),
      },
      pending = replay.runOrdered(encounter, sourceId, [...beginning, tick(3, 1000)]).current,
      before = JSON.stringify(pending),
      cast = log(
        4,
        1200,
        "[12:00:00.000] StartsCasting 14:40000001:Boss:AB:Cast:10000001:Player:1.0:0:0:0:0",
      );
    expect(pending.session.pending).toHaveLength(1);
    expect(() => advance(pending, cast)).toThrow("Ambiguous");
    expect(JSON.stringify(pending)).toBe(before);
  });
});
