import summerfordBow from "$project/tests/fixtures/summerford-bow.json";
import { verifyContent } from "$project/tests/helpers/verify-content";
import { resolveTimelineTranslations } from "$src/compiler/timeline-translations";
import { chatRules } from "$src/engine/chat/chat-rules";
import { content } from "$src/engine/content";
import { router as encounterRouter } from "$src/engine/encounter-router";
import { inputAdapter } from "$src/engine/input/input-adapter";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import type { world } from "$src/engine/world/world";
import englishJobs from "$src/resources/ffxiv/game-data/jobs/global-en.json";
import koreanJobs from "$src/resources/ffxiv/game-data/jobs/kr-ko.json";
import { describe, expect, it, vi } from "vite-plus/test";

import { registry } from "./registry";

vi.setConfig({ testTimeout: 5000 });

describe("bundled encounter registration", () => {
  it.each([0, 5000, 60_000])(
    "starts Summerford on the first bow after %s ms of idle input",
    (wait) => {
      const sourceId = "first-bow";
      let state = encounterRouter.create(
        registry.map(({ id, encounter, zoneIds }) => ({ id, encounter, zoneIds })),
        sourceId,
      );
      state = encounterRouter.step(state, {
        sourceId,
        kind: "zoneSnapshot",
        zoneId: "86",
        elapsedMs: 0,
        sequence: 1,
      }).state;
      state = encounterRouter.step(state, {
        sourceId,
        kind: "tick",
        elapsedMs: wait,
        sequence: 2,
      }).state;
      state = encounterRouter.step(state, {
        sourceId,
        kind: "log",
        imported: false,
        elapsedMs: wait + 1,
        sequence: 3,
        line: "[12:00:00.000] ChatLog 00:001D::테스트 참가자가 나무인형에게 공손하게 인사합니다.",
      }).state;
      expect(state.session.structured?.frame.running).toBe(true);
      expect(encounterRouter.timeline(state).upcoming.map(({ id }) => id)).toContain(
        "centerGather",
      );
    },
  );

  it.each([
    ["rangbot watch", "Striking Dummy"],
    ["여름여울 근접 감시", "나무인형"],
  ])("watches the exact game-world name for %s", (command, targetName) => {
    const summerford = registry.find(({ id }) => id === "summerford");
    if (summerford === undefined) {
      throw new Error("Summerford must be registered");
    }
    const sourceId = "summerford-watch",
      { current } = replay.runOrdered(summerford.encounter, sourceId, [
        { kind: "zoneSnapshot", sourceId, elapsedMs: 0, sequence: 1, zoneId: "86" },
        {
          kind: "log",
          sourceId,
          imported: false,
          elapsedMs: 1,
          sequence: 2,
          line: "[12:00:00.000] ChatLog 00:0038::rangbot start",
        },
        {
          kind: "log",
          sourceId,
          imported: false,
          elapsedMs: 2,
          sequence: 3,
          line: `[12:00:00.001] ChatLog 00:0038::${command}`,
        },
        { kind: "tick", sourceId, elapsedMs: 1002, sequence: 4 },
      ]);
    expect(chatRules.fromEncounters([summerford.encounter])).toContainEqual({
      code: "0038",
      mode: "exact",
      text: command,
    });
    const [request] = current.session.positionRequests;
    expect(request).toMatchObject({ targetName });
    const { state } = inputAdapter.step(current, {
      kind: "positionQueryResult",
      sourceId,
      elapsedMs: 1003,
      sequence: 5,
      requestId: request?.requestId,
      result: { kind: "distance", distance: 4.9, sampledAtMs: 1002 },
    });
    expect(state.session.alerts).toMatchObject([{ messageKey: "dummyNearby" }]);
    const expired = inputAdapter.step(current, {
      kind: "tick",
      sourceId,
      elapsedMs: 10_002,
      sequence: 5,
    }).state;
    const late = inputAdapter.step(expired, {
      kind: "positionQueryResult",
      sourceId,
      elapsedMs: 10_003,
      sequence: 6,
      requestId: request?.requestId,
      result: { kind: "distance", distance: 4.9, sampledAtMs: 10_002 },
    }).state;
    expect(expired.session.logRuleTasks).toEqual([]);
    expect(expired.session.alerts).toContainEqual(
      expect.objectContaining({ messageKey: "dummyWatchExpired", dueMs: 10_002 }),
    );
    expect(late.session.alerts).toEqual([]);
  });

  it("rejects log text missing from either language catalog", () => {
    const source = `timeline 2 "Example" {
    start "GameLog" code="0038" {
        field "line" "@logText:start"
    }
}
`;
    expect(() =>
      resolveTimelineTranslations(source, [
        content.readCatalog('[logText]\nstart="start"'),
        content.readCatalog(""),
      ]),
    ).toThrow("Missing timeline log text: start");
  });

  it.each(["rangbot hp", "여름여울 HP 확인"])(
    "reports a live HP sample or missing evidence for %s",
    (command) => {
      const summerford = registry.find(({ id }) => id === "summerford");
      if (summerford === undefined) {
        throw new Error("Summerford must be registered");
      }
      const sourceId = "summerford-hp",
        { current } = replay.runOrdered(
          summerford.encounter,
          sourceId,
          [
            "[12:00:00.000] Territory 01:86:Summerford",
            "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player",
            "[12:00:00.000] ChatLog 00:0038::rangbot start",
            `[12:00:00.000] ChatLog 00:0038::${command}`,
          ].map((line, index) => ({
            elapsedMs: index,
            imported: false,
            kind: "log",
            line,
            sequence: index + 1,
            sourceId,
          })),
        ),
        [request] = current.session.positionRequests,
        sample = { actorId: "10000001", sampledAtMs: 3, x: 1, y: 2 },
        reply = {
          kind: "positionQueryResult",
          sourceId,
          elapsedMs: 4,
          sequence: 5,
          requestId: request?.requestId,
        },
        available = inputAdapter.step(current, {
          ...reply,
          result: {
            kind: "positions",
            positions: [{ ...sample, health: { current: 0, maximum: 100 } }],
          },
        }),
        missing = inputAdapter.step(current, {
          ...reply,
          result: { kind: "positions", positions: [sample] },
        });
      expect(request).toMatchObject({ actorIds: ["10000001"] });
      expect(available.state.session.alerts).toMatchObject([
        { messageKey: "playerHp", values: { current: 0, maximum: 100 } },
      ]);
      expect(missing.state.session.alerts).toMatchObject([{ messageKey: "playerHpUnavailable" }]);
    },
  );

  it("resolves each role cue against current player evidence in either content language", async () => {
    const summerford = registry.find(({ id }) => id === "summerford");
    if (summerford === undefined) {
      throw new Error("Summerford must be registered");
    }
    const stats = "5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF",
      probe = "ChatLog 00:0038::rangbot role",
      { frames } = replay.run(summerford.encounter, [
        { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "86" },
        ...[
          "ChatLog 00:0038::rangbot start",
          probe,
          `PlayerStats 0C:21:${stats}`,
          probe,
          `PlayerStats 0C:24:${stats}`,
          "ChatLog 00:0038::여름여울 역할",
          `PlayerStats 0C:8:${stats}`,
          probe,
          "ChangePrimaryPlayer 02:E0000000:",
          "ChatLog 00:0038::rangbot start",
          probe,
        ].map((line, index) => ({
          elapsedMs: index + 1,
          kind: "log",
          line: `[12:00:00.000] ${line}`,
          sequence: index + 2,
        })),
      ]),
      alerts = frames.flatMap((frame) => frame.alerts);
    expect(alerts.map(({ values }) => values)).toEqual([
      { job: "unknown", role: "unknown" },
      { job: 21, role: "tank" },
      { job: 24, role: "healer" },
      { job: 8, role: "unknown" },
      { job: "unknown", role: "unknown" },
    ]);
    const i18n = await content.createI18n("en", summerford.catalogs);
    for (const [language, prefix, roles, jobs] of [
      [
        "en",
        ["Job: ", " · Role: "],
        { unknown: "Unknown", tank: "Tank", healer: "Healer", dps: "DPS" },
        englishJobs.rows,
      ],
      [
        "ko",
        ["직업 ", " · 역할 "],
        { unknown: "알 수 없음", tank: "방어", healer: "회복", dps: "공격" },
        koreanJobs.rows,
      ],
    ] as const) {
      for (const [role, label] of Object.entries(roles)) {
        for (const { id, name } of [
          { id: "unknown", name: roles.unknown },
          ...jobs.filter((job) => job.name !== ""),
        ]) {
          expect(
            content.translate(i18n, "playerRole", { language, values: { job: id, role } }),
          ).toMatchObject({ text: `${prefix[0]}${name}${prefix[1]}${label}` });
        }
      }
    }
  });

  it("does not expose a later PlayerStats observation to a crossed cue deadline", () => {
    const { frames } = replay.run(
      {
        zoneId: "86",
        timeline: `timeline 2 "Sparse" {
    start "GameLog" code="0038" {
        field "line" "start"
    }
    event "check" 1 name="Check"
}
`,
        timelineTriggers: [
          {
            entryId: "check",
            beforeMs: 0,
            messageKey: "check",
            resolve: (view: ReturnType<typeof world.queries>) => {
              const sample = view.player.job(0);
              return {
                messageKey: "check",
                values: { job: sample.kind === "available" ? sample.observation.job : "unknown" },
              };
            },
          },
        ],
      },
      [
        { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "86" },
        { kind: "log", elapsedMs: 0, sequence: 2, line: "[12:00:00.000] ChatLog 00:0038::start" },
        {
          kind: "log",
          elapsedMs: 1500,
          sequence: 3,
          line: "[12:00:01.500] PlayerStats 0C:21:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF",
        },
      ],
    );
    expect(frames[2]?.alerts).toMatchObject([{ dueMs: 1000, values: { job: "unknown" } }]);
  });

  it("routes Summerford log rules through the ordered live adapter with fight reset", () => {
    const current = encounterRouter.create(
        registry.map(({ encounter, id }) => ({ encounter, id })),
        "summerford-test",
      ),
      poke = "ChatLog 00:001D::You poke the striking dummy.",
      laugh = "ChatLog 00:001d::Player가 나무인형을 보고 폭소를 터뜨립니다.",
      zone = encounterRouter.step(current, {
        kind: "zoneSnapshot",
        elapsedMs: 0,
        sequence: 1,
        zoneId: "86",
        sourceId: "summerford-test",
      }),
      lines = [
        [0, "ChatLog 00:0038::rangbot start"],
        [10, poke],
        [20, poke],
        [30, laugh],
        [5029, laugh],
        [5030, laugh],
        [6000, "ChatLog 00:0038::rangbot reset"],
        [6010, poke],
        [6020, "ChatLog 00:0038::rangbot start"],
        [6030, poke],
      ] as const,
      received = [];
    let routed = zone.state;
    for (const [index, [elapsedMs, line]] of lines.entries()) {
      routed = encounterRouter.step(routed, {
        imported: false,
        elapsedMs,
        kind: "log",
        line: `[12:00:00.000] ${line}`,
        sequence: index + 2,
        sourceId: "summerford-test",
      }).state;
      received.push(
        routed.session.alerts
          .filter(({ messageKey }) => messageKey === "pokeDummy" || messageKey === "laughDummy")
          .map(({ messageKey, values }) => [messageKey, values]),
      );
    }
    expect(received).toEqual([
      [],
      [["pokeDummy", { count: 1 }]],
      [["pokeDummy", { count: 2 }]],
      [["laughDummy", undefined]],
      [],
      [["laughDummy", undefined]],
      [],
      [["pokeDummy", { count: 1 }]],
      [],
      [["pokeDummy", { count: 2 }]],
    ]);
    const summerford = registry.find(({ id }) => id === "summerford");
    if (summerford === undefined) {
      throw new Error("Summerford must be registered");
    }
    expect(chatRules.fromEncounters([summerford.encounter])).toContainEqual({
      code: "001D",
      mode: "suffix",
      text: "나무인형을 보고 폭소를 터뜨립니다.",
    });
    const { frames } = replay.run(summerford.encounter, [
      { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "86" },
      ...lines.map(([elapsedMs, line], index) => ({
        kind: "log",
        elapsedMs,
        sequence: index + 2,
        line: `[12:00:00.000] ${line}`,
      })),
    ]);
    expect(
      frames
        .slice(1)
        .map((frame) =>
          frame.alerts
            .filter(({ messageKey }) => messageKey === "pokeDummy" || messageKey === "laughDummy")
            .map(({ messageKey, values }) => [messageKey, values]),
        ),
    ).toEqual(received);
  });

  it("preserves mixed authored alert order and independent rule state in replay", () => {
    const on = {
        eventKind: "gameLog",
        match: { code: ["0038", "001D"], text: ["ready", "again"] },
      },
      counter = {
        on,
        scope: "encounter",
        initialLocalState: () => ({ count: 0 }),
        preRun: ({ localState }: { localState: { count: number } }) => ({
          count: localState.count + 1,
        }),
        resolve: ({ localState }: { localState: { count: number } }) => ({
          count: localState.count,
        }),
      },
      encounter = {
        zoneId: "86",
        timeline: `timeline 2 "Rules" {
    start "GameLog" code="0038" {
        field "line" "ready"
    }
    event "startCue" 0 name="Start"
    phase opening {
        step main {
            enter "GameLog" code="0038" {
                field "line" "ready"
            }
        }
    }
    phase next {
        step main {
            enter "GameLog" code="0038" {
                field "line" "switch"
            }
        }
    }
}
`,
        timelineTriggers: [{ entryId: "startCue", beforeMs: 0, messageKey: "cue", order: 1 }],
        encounterLogRules: [
          {
            ...counter,
            id: "invalid",
            alert: { messageKey: "invalid" },
            resolve: () => ({}),
            resolveParameters: ["count"],
          },
          { ...counter, id: "first", alert: { messageKey: "first" }, order: 0 },
          {
            ...counter,
            id: "second",
            scope: "phase",
            alert: { messageKey: "second" },
            order: 2,
            condition: ({ event }: { event: { text: string } }) => event.text === "again",
          },
        ],
      },
      { frames } = replay.run(encounter, [
        { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "86" },
        { kind: "log", elapsedMs: 1, sequence: 2, line: "[12:00:00.000] ChatLog 00:0038::ready" },
        { kind: "log", elapsedMs: 2, sequence: 3, line: "[12:00:00.000] ChatLog 00:000A::again" },
        { kind: "log", elapsedMs: 3, sequence: 4, line: "[12:00:00.000] ChatLog 00:001D::again" },
        { kind: "log", elapsedMs: 4, sequence: 5, line: "[12:00:00.000] ChatLog 00:0038::switch" },
        { kind: "log", elapsedMs: 5, sequence: 6, line: "[12:00:00.000] ChatLog 00:001D::again" },
      ]);
    expect(
      frames.map((frame) => frame.alerts.map(({ messageKey, values }) => [messageKey, values])),
    ).toEqual([
      [],
      [
        ["first", { count: 1 }],
        ["cue", undefined],
      ],
      [],
      [
        ["first", { count: 2 }],
        ["second", { count: 1 }],
      ],
      [],
      [
        ["first", { count: 3 }],
        ["second", { count: 1 }],
      ],
    ]);
    expect(frames[1]?.contentFailures).toEqual([
      { hook: "logRule", messageKey: "invalid", reason: "invalidResult" },
    ]);
    expect(frames[1]?.logRuleState.size).toBe(1);
    expect(() =>
      session.create({
        ...encounter,
        encounterLogRules: [
          {
            ...counter,
            id: "bad-field",
            alert: { messageKey: "bad" },
            on: { eventKind: "gameLog", match: { abilityId: "123" } },
          },
        ],
      }),
    ).toThrow("Invalid log match field or value");
  });

  it.each([
    ["rangbot start", "rangbot reset"],
    ["여름여울 타임라인 시작", "여름여울 타임라인 초기화"],
  ])("replays Summerford with the command %s", (start, reset) => {
    const summerford = registry.find(({ id }) => id === "summerford");
    if (summerford === undefined) {
      throw new Error("Summerford must be registered");
    }
    expect(chatRules.fromEncounters([summerford.encounter])).toEqual(
      expect.arrayContaining([
        { code: "0038", mode: "exact", text: start },
        { code: "0038", mode: "exact", text: reset },
      ]),
    );
    const { frames, current } = replay.run(summerford.encounter, [
      { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "86" },
      {
        kind: "log",
        elapsedMs: 1,
        sequence: 2,
        line: `[12:00:00.001] ChatLog 00:0038::${start}`,
      },
      { kind: "tick", elapsedMs: 1001, sequence: 3 },
      { kind: "tick", elapsedMs: 6001, sequence: 4 },
      { kind: "tick", elapsedMs: 7001, sequence: 5 },
      { kind: "tick", elapsedMs: 9001, sequence: 6 },
      { kind: "tick", elapsedMs: 13001, sequence: 7 },
      {
        kind: "log",
        elapsedMs: 14001,
        sequence: 8,
        line: `[12:00:14.001] ChatLog 00:0038::${reset}`,
      },
    ]);
    expect(frames.map((frame) => frame.alerts.map(({ messageKey }) => messageKey))).toEqual([
      [],
      [],
      ["gatherAtCenter"],
      ["spreadInstruction"],
      ["castWarning"],
      ["raidwideWarning"],
      ["audioCheckpoint"],
      [],
    ]);
    expect(frames[4]?.alerts[0]).toMatchObject({ display: false, speechKey: "castWarning" });
    expect(current.cleared).toBe(true);
    expect(session.upcoming(current)).toEqual([]);
  });

  it("matches the same bow samples as the ACT filter", () => {
    const summerford = registry.find(({ id }) => id === "summerford");
    if (summerford === undefined) {
      throw new Error("Summerford must be registered");
    }
    expect(chatRules.fromEncounters([summerford.encounter])).toContainEqual(summerfordBow.rule);
    for (const { code, matches, text } of summerfordBow.samples) {
      const { current } = replay.run(summerford.encounter, [
        { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "86" },
        {
          kind: "log",
          elapsedMs: 1,
          sequence: 2,
          line: `[12:00:00.000] ChatLog 00:${code}::${text}`,
        },
      ]);
      expect(current.structured?.frame.running).toBe(matches);
    }
  });

  it.each([
    [
      "ChatLog 00:001D::You bow courteously to the striking dummy.",
      "ChatLog 00:001D::You bid farewell to the striking dummy.",
    ],
    [
      "ChatLog 00:001D::나무인형에게 공손하게 인사합니다.",
      "ChatLog 00:001D::나무인형에게 작별 인사를 합니다.",
    ],
    [
      "ChatLog 00:001D::테스트 참가자가 나무인형에게 공손하게 인사합니다.",
      "ChatLog 00:001D::테스트 참가자가 나무인형에게 작별 인사를 합니다.",
    ],
    ["268 10C:10ff0001:0036:5:00:Player", "269 10D:10ff0001:0036:Player"],
  ])("runs the Summerford audio and spread probes after %s", (start, stop) => {
    const summerford = registry.find(({ id }) => id === "summerford");
    if (summerford === undefined) {
      throw new Error("Summerford must be registered");
    }
    const { frames, current } = replay.run(summerford.encounter, [
      { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "86" },
      ...[start, "ChatLog 00:0038::rangbot audio", "ChatLog 00:0038::여름여울 산개", stop].map(
        (line, index) => ({
          kind: "log",
          elapsedMs: 100 * (index + 1),
          sequence: index + 2,
          line: `[12:00:00.000] ${line}`,
        }),
      ),
    ]);
    expect(frames[1]?.structured?.frame.phaseId).toBe("opening/main");
    expect(frames[2]?.alerts).toMatchObject([
      { display: false, sound: "powerUp", speechKey: "audioReady" },
    ]);
    expect(frames[3]?.alerts).toMatchObject([
      { messageKey: "spreadInstruction", severity: "alert", speechKey: "spreadSpeech" },
    ]);
    expect(current.structured?.frame.running).toBe(false);
  });

  it.each(["left", "right"])("runs the sixteen-second Summerford tour via %s", (route) => {
    const summerford = registry.find(({ id }) => id === "summerford");
    if (summerford === undefined) {
      throw new Error("Summerford must be registered");
    }
    const tour: readonly (readonly [number, string?])[] = [
        [0, "rangbot start"],
        [1800, "rangbot sync"],
        [3000, "rangbot reaction"],
        [3500],
        [4200, `rangbot ${route}`],
        [4700],
        [6200, "rangbot merge"],
        [9200, "rangbot cycle"],
        [9700],
        [11700],
        [13200, "rangbot exit"],
        [13700],
        [14500, "rangbot complete"],
        [16000, "rangbot finish"],
      ],
      { frames } = replay.run(summerford.encounter, [
        { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "86" },
        ...tour.map(([elapsedMs, echo], index) => {
          const sequence = index + 2;
          return echo === undefined
            ? { kind: "tick", elapsedMs, sequence }
            : {
                kind: "log",
                elapsedMs,
                sequence,
                line: `[12:00:00.000] ChatLog 00:0038::${echo}`,
              };
        }),
      ]),
      framesAt = frames.slice(1).map((frame) => frame.structured?.frame),
      cues = framesAt.flatMap((frame) => frame?.cues ?? []);
    expect(
      cues
        .filter(({ eventId }) => eventId === "opening/main/openingSync")
        .map(({ dueMs }) => dueMs),
    ).toEqual([1800]);
    expect(framesAt[1]?.clocks.map(({ originMs }) => originMs)).toEqual([0, -200]);
    expect(cues.map(({ eventId }) => eventId)).toEqual(
      expect.arrayContaining([
        "opening/main/reaction/reaction/reactionPulse",
        `opening/main/route/${route}/${route}Route`,
        "opening/main/route/merge/convergence",
      ]),
    );
    expect(
      cues
        .filter(({ eventId }) => eventId === "cycle/main/loop/repeat/cyclePulse")
        .map(({ dueMs }) => dueMs),
    ).toEqual([9700, 11700]);
    expect(framesAt[7]?.phaseId).toBe("cycle/main");
    expect(framesAt[12]).toMatchObject({ phaseId: undefined, running: true });
    expect(framesAt[13]?.running).toBe(false);
  });

  it("can track host territory when no content is registered", () => {
    const sourceId = "empty-registry",
      initial = encounterRouter.create([], sourceId),
      { state } = encounterRouter.step(initial, {
        elapsedMs: 0,
        kind: "zoneSnapshot",
        sequence: 1,
        sourceId,
        zoneId: "86",
      });
    expect(state.session.zoneId).toBe("86");
    expect(state.selectedId).toBeUndefined();
  });

  it("routes each registered territory to its encounter with complete catalogs", async () => {
    const entries = registry,
      sourceId = "registry-test",
      initial = encounterRouter.create(
        entries.map(({ encounter, id, zoneIds }) => ({ encounter, id, zoneIds })),
        sourceId,
      );
    await Promise.all(
      entries.map(async (entry) => {
        const { state } = encounterRouter.step(initial, {
          elapsedMs: 0,
          kind: "zoneSnapshot",
          sequence: 1,
          sourceId,
          zoneId: initial.entries.find(({ id }) => id === entry.id)?.zoneIds[0],
        });
        expect(state.sessions.some((selected) => selected.id === entry.id)).toBe(true);
        await expect(verifyContent.inspect(entry.encounter, entry.catalogs)).resolves.toEqual({
          en: [],
          ko: [],
        });
        expect(content.inspectParameters(entry.catalogs)).toEqual([]);
      }),
    );
  });
  it.each(["dt-raid-r9s", "dt-raid-r10s", "dt-raid-r11s", "dt-raid-r12s"])(
    "covers every timeline label in both catalogs for %s",
    (id) => {
      const entry = registry.find((candidate) => candidate.id === id);
      if (entry === undefined) {
        throw new Error(`Missing registration: ${id}`);
      }
      expect(verifyContent.inspectTimeline(entry.encounter, entry.catalogs)).toEqual({
        en: [],
        ko: [],
      });
    },
  );
});
