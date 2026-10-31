/* oxlint-disable no-magic-numbers -- Times and sequences describe a synthetic test session. */
import { describe, expect, it } from "vite-plus/test";

import session from "../session";
import testEncounter from "./test";

const timestamp = "2026-10-30T12:00:00.0000000+09:00",
  checksum = "0123456789abcdef",
  zone = `01|${timestamp}|86|Middle La Noscea|${checksum}`,
  echo = (text: string) => `00|${timestamp}|0038||${text}|${checksum}`,
  stats = (job: number) =>
    `[12:00:00.000] PlayerStats 0C:${job}:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:0:1260:DEADBEEF`;

describe("Summerford speech-only test", () => {
  it("arms one next cast when the combatant cast command is received", () => {
    const cast =
        "[12:00:00.000] StartsCasting 14:40000001:Dummy:0005:Spell:10000001:Player:5.00:0:0:0:0",
      entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      unarmed = session.step(entered, { elapsedMs: 1, kind: "log", line: cast, sequence: 2 }),
      armed = session.step(unarmed, {
        elapsedMs: 2,
        kind: "log",
        line: echo("cactbot 스킬 시전 테스트"),
        sequence: 3,
      }),
      first = session.step(armed, { elapsedMs: 3, kind: "log", line: cast, sequence: 4 }),
      next = session.step(first, { elapsedMs: 4, kind: "log", line: cast, sequence: 5 }),
      reset = session.step(armed, { elapsedMs: 3, kind: "reset", sequence: 4 }),
      afterReset = session.step(reset, { elapsedMs: 4, kind: "log", line: cast, sequence: 5 }),
      lost = session.step(armed, { elapsedMs: 3, kind: "sourceLost", sequence: 4 });
    expect(unarmed.alerts).toEqual([]);
    expect(first.alerts).toMatchObject([
      { messageKey: "casting", values: { id: "40000001", spellId: "0005" } },
    ]);
    expect(next.alerts).toEqual([]);
    expect(afterReset.alerts).toEqual([]);
    expect(lost.flags.size).toBe(0);
    expect(armed.flags.has("watchCast")).toBe(true);
    expect(first.flags.has("watchCast")).toBe(false);
  });
  it("reports the configured encounter value", () => {
    const initial = session.create(testEncounter, {
        logLanguage: "ko",
        options: { "summerford.testTriggerOutput": "Hello" },
      }),
      entered = session.step(initial, { elapsedMs: 0, kind: "log", line: zone, sequence: 1 }),
      result = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: echo("cactbot 설정 테스트"),
        sequence: 2,
      });
    expect(result.alerts).toMatchObject([
      { messageKey: "configValue", values: { value: "Hello" } },
    ]);
    expect(Object.isFrozen(initial.context.options)).toBe(true);
  });
  it("reports the configured game-log language rather than guessing from display text", () => {
    const initial = session.create(testEncounter, { logLanguage: "ko" }),
      entered = session.step(initial, { elapsedMs: 0, kind: "log", line: zone, sequence: 1 }),
      result = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: echo("cactbot 언어 추가"),
        sequence: 2,
      }),
      unrelated = session.step(result, {
        elapsedMs: 2,
        kind: "log",
        line: echo("other cactbot 언어"),
        sequence: 3,
      });
    expect(result.alerts).toMatchObject([
      { messageKey: "logLanguage", values: { language: "ko" } },
    ]);
    expect(unrelated.alerts).toEqual([]);
  });
  it("requests speech for the clap emote without producing visible text", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      clap = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:001D::You clap for the striking dummy.",
        sequence: 2,
      });
    expect(clap.alerts).toEqual([
      {
        display: false,
        dueMs: 1,
        instruction: undefined,
        messageKey: "clapSpeech",
        sound: "powerUp",
        speechKey: "clapSpeech",
      },
    ]);
    expect(() =>
      session.create({
        chatTriggers: [
          { code: "001D", delayMs: 0, display: false, messageKey: "nothing", text: "clap" },
        ],
        entries: [],
        zoneId: "86",
      }),
    ).toThrow();
  });
});

describe("Summerford engage test", () => {
  it("starts the timeline on the localized engage game log after a countdown", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      engaged = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:0039::전투 시작!",
        sequence: 2,
      });
    expect(engaged.timeline.originMs).toBe(1000);
    expect(session.upcoming(engaged, 1)).toEqual([{ id: "angryDummy", remainingMs: 6000 }]);
  });
});

describe("Summerford role-specific timeline", () => {
  it("measures the wait after the delayed timeline trigger actually starts", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 0,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 2,
      }),
      due = session.step(synced, { elapsedMs: 6000, kind: "tick", sequence: 3 }),
      started = session.step(due, { elapsedMs: 16_050, kind: "tick", sequence: 4 }),
      before = session.step(started, { elapsedMs: 19_049, kind: "tick", sequence: 5 }),
      finished = session.step(before, { elapsedMs: 19_100, kind: "tick", sequence: 6 }),
      reset = session.step(started, { elapsedMs: 16_051, kind: "reset", sequence: 5 }),
      afterReset = session.step(reset, { elapsedMs: 20_000, kind: "tick", sequence: 6 }),
      lost = session.step(started, { elapsedMs: 16_051, kind: "sourceLost", sequence: 5 }),
      changedZone = session.step(started, {
        elapsedMs: 16_051,
        kind: "log",
        line: "[12:00:00.000] Territory 01:99:Other",
        sequence: 5,
      });
    expect(before.alerts.some((alert) => alert.messageKey === "elapsed")).toBe(false);
    expect(finished.alerts).toMatchObject([{ messageKey: "elapsed", values: { elapsed: 3050 } }]);
    expect(afterReset.alerts).toEqual([]);
    expect(afterReset.deferred).toEqual([]);
    expect(lost.deferred).toEqual([]);
    expect(changedZone.deferred).toEqual([]);
  });
  it("uses the current player name only while identity is known", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 0,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 2,
      }),
      player = session.step(synced, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Test Player",
        sequence: 3,
      }),
      lost = session.step(player, { elapsedMs: 2, kind: "sourceLost", sequence: 4 }),
      changed = session.step(player, {
        elapsedMs: 2,
        kind: "log",
        line: "[12:00:00.000] ChangePrimaryPlayer 02:10000002:Other Player",
        sequence: 4,
      });
    expect(session.upcoming(synced, 20).some((entry) => entry.id === "deathToPlayer")).toBe(false);
    expect(
      session.upcoming(player, 20).find((entry) => entry.id === "deathToPlayer"),
    ).toMatchObject({ values: { player: "Test Player" } });
    expect(lost.playerName).toBeUndefined();
    expect(changed.cleared).toBe(true);
    expect(changed.timeline.originMs).toBeUndefined();
    expect(changed.playerName).toBe("Other Player");
  });
  it("fires the hidden Death alarm without displaying its timeline row", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 0,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 2,
      }),
      alarm = session.step(synced, { elapsedMs: 37_000, kind: "tick", sequence: 3 });
    expect(session.upcoming(synced, 20).some((entry) => entry.id === "death")).toBe(false);
    expect(alarm.alerts).toContainEqual({
      dueMs: 37_000,
      instruction: undefined,
      messageKey: "death",
      severity: "alarm",
    });
  });
  it("requests speech without a text alert for Long Castbar", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 0,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 2,
      }),
      alert = session.step(synced, { elapsedMs: 9000, kind: "tick", sequence: 3 });
    expect(alert.alerts).toContainEqual({
      display: false,
      dueMs: 9000,
      instruction: undefined,
      messageKey: "longCastbarWarning",
      severity: "alert",
      speechKey: "longCastbarWarning",
    });
  });
  it("shows role-specific timeline entries only for a known local job", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 0,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 2,
      }),
      unknown = session.upcoming(synced, 20),
      healer = session.step(synced, { elapsedMs: 1, kind: "log", line: stats(24), sequence: 3 }),
      healerAlerts = session.step(healer, { elapsedMs: 3000, kind: "tick", sequence: 4 }),
      damage = session.step(healerAlerts, {
        elapsedMs: 3001,
        kind: "log",
        line: stats(38),
        sequence: 5,
      }),
      unsupported = session.step(damage, {
        elapsedMs: 3002,
        kind: "log",
        line: stats(255),
        sequence: 6,
      }),
      lost = session.step(unsupported, { elapsedMs: 3003, kind: "sourceLost", sequence: 7 });
    expect(unknown.some((entry) => entry.id === "almagest")).toBe(false);
    expect(session.upcoming(healer, 20).map((entry) => entry.id)).toContain("superTankbuster");
    expect(healerAlerts.alerts).toMatchObject([{ messageKey: "almagest", severity: "alarm" }]);
    expect(session.upcoming(damage, 20).map((entry) => entry.id)).toContain("pentacleSac");
    expect(session.upcoming(damage, 20).map((entry) => entry.id)).not.toContain("superTankbuster");
    expect(session.upcoming(unsupported, 20).map((entry) => entry.id)).not.toContain("pentacleSac");
    expect(lost.role).toBeUndefined();
  });
});

// Cover independent commands from the original test candidate together.
// oxlint-disable-next-line max-statements
describe("Summerford test candidate", () => {
  // Exercise all watch cancellation boundaries against the same starting state.
  // oxlint-disable-next-line max-statements
  it("watches the nearest dummy until it is close, cancelled, or expired", () => {
    const entered = session.step(session.create(testEncounter, { logLanguage: "ko" }), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      watching = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: echo("cactbot 탐지 테스트"),
        sequence: 2,
      }),
      far = session.step(watching, {
        distance: 5,
        elapsedMs: 1000,
        kind: "proximity",
        sequence: 3,
        watchId: 3,
      }),
      close = session.step(far, {
        distance: 4.9,
        elapsedMs: 2000,
        kind: "proximity",
        sequence: 4,
        watchId: 3,
      }),
      late = session.step(watching, {
        distance: 1,
        elapsedMs: 50_002,
        kind: "proximity",
        sequence: 3,
        watchId: 3,
      }),
      lost = session.step(watching, { elapsedMs: 2, kind: "sourceLost", sequence: 3 }),
      stale = session.step(lost, {
        distance: 1,
        elapsedMs: 3,
        kind: "proximity",
        sequence: 4,
        watchId: 3,
      }),
      sameZone = session.step(watching, {
        elapsedMs: 2,
        kind: "log",
        line: zone,
        sequence: 3,
      }),
      player = session.step(watching, {
        elapsedMs: 2,
        kind: "log",
        line: "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Test Player",
        sequence: 3,
      }),
      replaced = session.step(watching, {
        elapsedMs: 2,
        kind: "log",
        line: echo("cactbot 탐지 테스트"),
        sequence: 3,
      }),
      outdated = session.step(replaced, {
        distance: 1,
        elapsedMs: 3,
        kind: "proximity",
        sequence: 4,
        watchId: 3,
      });
    expect(watching.proximityWatch).toMatchObject({ targetName: "나무인형", watchId: 3 });
    expect(far.alerts).toEqual([]);
    expect(close.alerts).toMatchObject([{ messageKey: "dummyClose" }]);
    expect(close.proximityWatch).toBeUndefined();
    expect(late.alerts).toEqual([]);
    expect(stale.alerts).toEqual([]);
    expect(sameZone.proximityWatch).toBeUndefined();
    expect(player.proximityWatch).toBeUndefined();
    expect(outdated.alerts).toEqual([]);
    expect(outdated.proximityWatch?.watchId).toBe(4);
  });
  it("counts dummy pokes and clears the counter on a new session", () => {
    const poke = "[12:00:00.000] ChatLog 00:001D::You poke the striking dummy.",
      entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      first = session.step(entered, { elapsedMs: 1, kind: "log", line: poke, sequence: 2 }),
      second = session.step(first, { elapsedMs: 2, kind: "log", line: poke, sequence: 3 }),
      reset = session.step(second, { elapsedMs: 3, kind: "reset", sequence: 4 }),
      restarted = session.step(reset, { elapsedMs: 4, kind: "log", line: poke, sequence: 5 });
    expect(first.alerts[0]).toMatchObject({ messageKey: "poke", values: { count: 1 } });
    expect(second.alerts[0]).toMatchObject({ messageKey: "poke", values: { count: 2 } });
    expect(restarted.alerts[0]).toMatchObject({ messageKey: "poke", values: { count: 1 } });
  });
  it("suppresses repeated laugh alerts for five seconds across both languages", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      first = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:001D::You burst out laughing at the striking dummy.",
        sequence: 2,
      }),
      suppressed = session.step(first, {
        elapsedMs: 5999,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:001D::Test Player가 나무인형을 보고 폭소를 터뜨립니다.",
        sequence: 3,
      }),
      boundary = session.step(suppressed, {
        elapsedMs: 6000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:001D::Test Player가 나무인형을 보고 폭소를 터뜨립니다.",
        sequence: 4,
      });
    expect(first.alerts.map((alert) => alert.messageKey)).toEqual(["laugh"]);
    expect(suppressed.alerts).toEqual([]);
    expect(boundary.alerts.map((alert) => alert.messageKey)).toEqual(["laugh"]);
  });

  it("emits the psych alert without applying laugh suppression", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      result = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:001D::Test Player가 나무인형에게 힘을 불어넣습니다.",
        sequence: 2,
      });
    expect(result.alerts).toEqual([
      {
        dueMs: 1,
        instruction: undefined,
        messageKey: "psych",
        severity: "alert",
        speechKey: "psychSpeech",
      },
    ]);
  });
  it("starts and resets the timeline with the original dummy emotes", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      bowed = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:001D::You bow courteously to the striking dummy.",
        sequence: 2,
      }),
      lateBow = session.step(bowed, {
        elapsedMs: 2500,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:001D::You bow courteously to the striking dummy.",
        sequence: 3,
      }),
      reset = session.step(lateBow, {
        elapsedMs: 3000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:001D::You bid farewell to the striking dummy.",
        sequence: 4,
      }),
      bowedKorean = session.step(reset, {
        elapsedMs: 4000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:001D::Test Player가 나무인형에게 공손하게 인사합니다.",
        sequence: 5,
      }),
      resetKorean = session.step(bowedKorean, {
        elapsedMs: 5000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:001D::Test Player가 나무인형에게 작별 인사를 합니다.",
        sequence: 6,
      });
    expect(bowed.timeline.originMs).toBe(1000);
    expect(lateBow.timeline.originMs).toBe(1000);
    expect(reset.timeline.originMs).toBeUndefined();
    expect(bowedKorean.timeline.originMs).toBe(4000);
    expect(resetKorean.timeline.originMs).toBeUndefined();
  });
  it("jumps into the loop and back to the three-second label", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      started = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 2,
      }),
      loop = session.step(started, {
        elapsedMs: 51_000,
        kind: "log",
        line: echo("test sync2"),
        sequence: 3,
      }),
      repeated = session.step(loop, {
        elapsedMs: 69_000,
        kind: "log",
        line: echo("test sync3"),
        sequence: 4,
      });
    expect(session.upcoming(loop, 1)).toEqual([{ id: "two", remainingMs: 2000 }]);
    expect(session.upcoming(repeated, 1)).toEqual([{ id: "three", remainingMs: 0 }]);
  });
  it("emits the three original response texts together for either test language", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      english = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: echo("cactbot test response"),
        sequence: 2,
      }),
      korean = session.step(english, {
        elapsedMs: 2,
        kind: "log",
        line: echo("cactbot 응답 테스트"),
        sequence: 3,
      });
    expect(english.alerts.map((alert) => alert.messageKey)).toEqual([
      "responseOne",
      "responseTwo",
      "responseThree",
    ]);
    expect(english.alerts.map((alert) => alert.severity)).toEqual(["alarm", "alert", "info"]);
    expect(english.alerts.map((alert) => alert.speechKey)).toEqual([
      "responseFour",
      undefined,
      undefined,
    ]);
    expect(korean.alerts.map((alert) => alert.messageKey)).toEqual([
      "responseOne",
      "responseTwo",
      "responseThree",
    ]);
  });
  it("resynchronizes test sync1 within its original window without starting an unsynced timeline", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      noStart = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: echo("test sync1"),
        sequence: 2,
      }),
      started = session.step(noStart, {
        elapsedMs: 1000,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 3,
      }),
      synced = session.step(started, {
        elapsedMs: 20_000,
        kind: "log",
        line: echo("test sync1"),
        sequence: 4,
      }),
      outside = session.step(synced, {
        elapsedMs: 60_001,
        kind: "log",
        line: echo("test sync1"),
        sequence: 5,
      });
    expect(noStart.timeline.originMs).toBeUndefined();
    expect(synced.timeline.originMs).toBe(-5000);
    expect(outside.timeline.originMs).toBe(-5000);
    expect(session.upcoming(synced, 1)).toEqual([{ id: "dummyStandsStill", remainingMs: 5000 }]);
  });
  it("does not repeat a timeline alert when the echo reanchors the same pull", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 2,
      }),
      alert = session.step(synced, { elapsedMs: 5000, kind: "tick", sequence: 3 }),
      resynced = session.step(alert, {
        elapsedMs: 6000,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 4,
      }),
      repeated = session.step(resynced, { elapsedMs: 10_000, kind: "tick", sequence: 5 });
    expect(alert.alerts.map((item) => item.messageKey)).toEqual(["stackForAngryDummy"]);
    expect(repeated.alerts).toEqual([]);
  });
  it("starts the timeline on the original echo and emits the delayed test alert", () => {
    const initial = session.create(testEncounter),
      entered = session.step(initial, { elapsedMs: 0, kind: "log", line: zone, sequence: 1 }),
      synced = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 2,
      }),
      requested = session.step(synced, {
        elapsedMs: 2000,
        kind: "log",
        line: echo("cactbot test trigger countdown"),
        sequence: 3,
      }),
      due = session.step(requested, { elapsedMs: 4000, kind: "tick", sequence: 4 });
    expect(session.upcoming(synced, 2)).toEqual([
      { id: "angryDummy", remainingMs: 6000 },
      { id: "longCastbar", remainingMs: 10_000 },
    ]);
    expect(due.alerts).toEqual([
      {
        dueMs: 4000,
        durationMs: 7000,
        instruction: undefined,
        messageKey: "triggerCountdown",
        severity: "info",
      },
    ]);
  });

  it("ignores the same text from non-echo chat or another zone", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      otherChannel = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: `00|${timestamp}|0039||testNetRegexTimeline|${checksum}`,
        sequence: 2,
      }),
      away = session.step(otherChannel, {
        elapsedMs: 2,
        kind: "log",
        line: `01|${timestamp}|123|Other|${checksum}`,
        sequence: 3,
      }),
      wrongZone = session.step(away, {
        elapsedMs: 3,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 4,
      });
    expect(session.upcoming(otherChannel, 2)).toEqual([]);
    expect(session.upcoming(wrongZone, 2)).toEqual([]);
  });
});
