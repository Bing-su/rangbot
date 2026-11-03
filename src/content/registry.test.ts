import { verifyContent } from "$src/engine/authoring/verify-content";
import { chatRules } from "$src/engine/chat/chat-rules";
import { content } from "$src/engine/content";
import { router as encounterRouter } from "$src/engine/encounter-router";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { describe, expect, it, vi } from "vite-plus/test";

import { registry } from "./registry";
import { resolveTimelineLogText } from "./timeline-log-text";

vi.setConfig({ testTimeout: 5000 });

describe("bundled encounter registration", () => {
  it("rejects log text missing from either language catalog", () => {
    const source = `timeline 1 "Example" {
      start "GameLog" code="0038" { field "line" "@logText:start"; }
    }`;
    expect(() =>
      resolveTimelineLogText(source, {
        en: '[messages]\n[logText]\nstart = "start"',
        ko: "[messages]",
      }),
    ).toThrow("Missing timeline log text: start");
  });

  it.each([
    ["testNetRegexTimeline", "testNetRegexTimelineReset"],
    ["여름여울 타임라인 시작", "여름여울 타임라인 초기화"],
  ])("replays Summerford with the command %s", (start, reset) => {
    const summerford = registry.find(({ id }) => id === "summerford");
    if (summerford === undefined) {
      throw new Error("Summerford must be registered");
    }
    expect(chatRules.fromEncounter(summerford.encounter)).toEqual(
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
      { kind: "tick", elapsedMs: 4001, sequence: 4 },
      { kind: "tick", elapsedMs: 6001, sequence: 5 },
      { kind: "tick", elapsedMs: 9001, sequence: 6 },
      {
        kind: "log",
        elapsedMs: 10001,
        sequence: 7,
        line: `[12:00:10.001] ChatLog 00:0038::${reset}`,
      },
    ]);
    expect(frames.map((frame) => frame.alerts.map(({ messageKey }) => messageKey))).toEqual([
      [],
      [],
      ["stackForAngryDummy"],
      ["longCastbarWarning"],
      ["finalStingWarning"],
      ["death"],
      [],
    ]);
    expect(frames[3]?.alerts[0]).toMatchObject({ display: false, speechKey: "longCastbarWarning" });
    expect(current.cleared).toBe(true);
    expect(session.upcoming(current)).toEqual([]);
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
    ["268 10C:10ff0001:0036:5:00:Player", "269 10D:10ff0001:0036:Player"],
  ])("runs the Summerford emote cues after %s", (start, stop) => {
    const summerford = registry.find(({ id }) => id === "summerford");
    if (summerford === undefined) {
      throw new Error("Summerford must be registered");
    }
    const { frames, current } = replay.run(summerford.encounter, [
      { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "86" },
      ...[
        start,
        "ChatLog 00:001D::You clap for the striking dummy.",
        "ChatLog 00:001D::나무인형에게 힘을 불어넣습니다.",
        stop,
      ].map((line, index) => ({
        kind: "log",
        elapsedMs: 100 * (index + 1),
        sequence: index + 2,
        line: `[12:00:00.000] ${line}`,
      })),
    ]);
    expect(frames[1]?.structured?.frame.phaseId).toBe("opening");
    expect(frames[2]?.alerts).toMatchObject([
      { display: false, sound: "powerUp", speechKey: "dummyClap" },
    ]);
    expect(frames[3]?.alerts).toMatchObject([
      { messageKey: "dummyPsych", severity: "alert", speechKey: "dummyPsychSpeech" },
    ]);
    expect(current.structured?.frame.running).toBe(false);
  });

  it.each(["left", "right"])("runs the sixteen-second Summerford tour via %s", (route) => {
    const summerford = registry.find(({ id }) => id === "summerford");
    if (summerford === undefined) {
      throw new Error("Summerford must be registered");
    }
    const tour: readonly (readonly [number, string?])[] = [
        [0, "testNetRegexTimeline"],
        [1800, "sf sync"],
        [3000, "sf reaction"],
        [3500],
        [4200, `sf ${route}`],
        [4700],
        [6200, "sf merge"],
        [9200, "sf cycle"],
        [9700],
        [11700],
        [13200, "sf exit"],
        [13700],
        [14500, "sf complete"],
        [16000, "sf finish"],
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
      cues.filter(({ eventId }) => eventId === "openingSync").map(({ dueMs }) => dueMs),
    ).toEqual([1800]);
    expect(framesAt[1]?.clocks.map(({ originMs }) => originMs)).toEqual([0, -200]);
    expect(cues.map(({ eventId }) => eventId)).toEqual(
      expect.arrayContaining(["reactionPulse", `${route}Route`, "convergence"]),
    );
    expect(
      cues.filter(({ eventId }) => eventId === "cyclePulse").map(({ dueMs }) => dueMs),
    ).toEqual([9700, 11700]);
    expect(framesAt[7]?.phaseId).toBe("cycle");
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
        entries.map(({ encounter, id }) => ({ encounter, id })),
        sourceId,
      );
    await Promise.all(
      entries.map(async (entry) => {
        const { state } = encounterRouter.step(initial, {
          elapsedMs: 0,
          kind: "zoneSnapshot",
          sequence: 1,
          sourceId,
          zoneId: initial.entries.find(({ id }) => id === entry.id)?.zoneId,
        });
        expect(state.selectedId).toBe(entry.id);
        await expect(verifyContent.inspect(entry.encounter, entry.catalogs)).resolves.toEqual({
          en: [],
          ko: [],
        });
        expect(content.inspectParameters(entry.catalogs)).toEqual([]);
      }),
    );
  });
});
