import type { EncounterDefinition } from "$src/content/authoring";
import { compileEncounter } from "$src/content/compile-encounter";
import { sameActor } from "$src/engine/actor-id";
import type { RuleContext } from "$src/engine/session/encounter-log-rule";
import { session } from "$src/engine/session/session";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const time = "2026-10-30T12:00:00.0000000+09:00",
  checksum = "0123456789abcdef",
  zone = `01|${time}|353|Example|${checksum}`,
  player = `02|${time}|100000A1|Player|${checksum}`,
  marker = (target: string) =>
    `27|${time}|${target}|Player|0000|0000|00a9|0000|0000|0000|${checksum}`,
  isSelf = ({ event, world }: RuleContext<"headMarker">) =>
    sameActor(event.targetId, world.player.id),
  definition = (triggers: NonNullable<EncounterDefinition["triggers"]>) =>
    compileEncounter(
      { id: "markers", zoneId: "353", triggers },
      'timeline 2 "Markers" { start "StartsUsing" id="ABCD";}',
      {
        en: '[messages]\nspread="Spread"\nself="Self"\nother="Other"',
        ko: '[messages]\nspread="Spread"\nself="Self"\nother="Other"',
      },
    ).encounter,
  encounter = definition([
    {
      id: "spread",
      scope: "encounter",
      eventKind: "headMarker",
      match: { markerId: "00a9" },
      condition: isSelf,
      alert: { durationMs: 1500, messageKey: "spread" },
    },
  ]);

describe("head-marker triggers", () => {
  it("keeps an unknown target distinct from self and uses the supplied actor ID if its name is blank", () => {
    const encounterWithTarget = definition(
        ["self", "other"].map((messageKey) => ({
          id: messageKey,
          scope: "encounter",
          eventKind: "headMarker",
          match: { markerId: "00A9" },
          condition: (context) => isSelf(context) === (messageKey === "self"),
          alert: { messageKey },
          resolve: ({ event }) => ({ target: event.target || event.targetId }),
        })),
      ),
      initial = session.step(session.create(encounterWithTarget), {
        elapsedMs: 0,
        kind: "zoneSnapshot",
        sequence: 1,
        zoneId: "353",
      }),
      result = session.step(initial, {
        elapsedMs: 1,
        kind: "log",
        line: `27|${time}|10000002||0000|0000|00A9|0000|0000|0000|${checksum}`,
        sequence: 2,
      });
    expect(result.alerts).toMatchObject([
      { dueMs: 1, instruction: undefined, messageKey: "other", values: { target: "10000002" } },
    ]);
  });
  it("does not treat null actor identifiers as the local player", () => {
    const entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      identified = session.step(entered, { elapsedMs: 1, kind: "log", line: player, sequence: 2 }),
      missing = session.step(identified, {
        elapsedMs: 2,
        kind: "log",
        line: `02|${time}|E0000000||${checksum}`,
        sequence: 3,
      }),
      target = session.step(missing, {
        elapsedMs: 3,
        kind: "log",
        line: marker("E0000000"),
        sequence: 4,
      });
    expect(missing.playerId).toBeUndefined();
    expect(missing.cleared).toBe(true);
    expect(target.alerts).toEqual([]);
  });
  it("requires a known player and matches by ID", () => {
    const entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      unknown = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: marker("100000a1"),
        sequence: 2,
      }),
      identified = session.step(unknown, { elapsedMs: 2, kind: "log", line: player, sequence: 3 }),
      other = session.step(identified, {
        elapsedMs: 3,
        kind: "log",
        line: marker("10000002"),
        sequence: 4,
      }),
      own = session.step(other, {
        elapsedMs: 4,
        kind: "log",
        line: marker("100000a1"),
        sequence: 5,
      }),
      parsed = session.step(own, {
        elapsedMs: 5,
        kind: "log",
        line: "[12:00:00.000] TargetIcon 1B:100000a1:Player:0000:0000:00a9:0000:0000:0000",
        sequence: 6,
      });
    expect(unknown.alerts).toEqual([]);
    expect(other.alerts).toEqual([]);
    expect(own.alerts).toMatchObject([{ dueMs: 4, durationMs: 1500, messageKey: "spread" }]);
    expect(parsed.alerts).toMatchObject([{ dueMs: 5, durationMs: 1500, messageKey: "spread" }]);
  });

  it("forgets identity on source loss and zone change", () => {
    const entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      identified = session.step(entered, { elapsedMs: 1, kind: "log", line: player, sequence: 2 }),
      lost = session.step(identified, { elapsedMs: 2, kind: "sourceLost", sequence: 3 }),
      reentered = session.step(lost, { elapsedMs: 3, kind: "log", line: zone, sequence: 4 }),
      unknown = session.step(reentered, {
        elapsedMs: 4,
        kind: "log",
        line: marker("100000a1"),
        sequence: 5,
      });
    expect(lost.playerId).toBeUndefined();
    expect(unknown.alerts).toEqual([]);
    expect(
      session.step(identified, {
        elapsedMs: 2,
        kind: "log",
        line: `01|${time}|123|Other|${checksum}`,
        sequence: 3,
      }).playerId,
    ).toBeUndefined();
  });
});
