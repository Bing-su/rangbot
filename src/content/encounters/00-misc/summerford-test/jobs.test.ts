import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { jobIds } from "$src/resources/ffxiv/job-ids";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const summerford = registry.find(({ id }) => id === "summerford");
if (summerford === undefined) {
  throw new Error("Summerford must be registered");
}
const encounter = summerford.encounter,
  catalogs = summerford.catalogs,
  stats = "5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF",
  run = (lines: readonly string[]) =>
    replay.run(encounter, [
      { kind: "zoneSnapshot", elapsedMs: 0, sequence: 1, zoneId: "86" },
      ...["ChatLog 00:0038::rangbot start", ...lines].map((line, index) => ({
        kind: "log",
        elapsedMs: index + 1,
        sequence: index + 2,
        line: `[12:00:00.000] ${line}`,
      })),
    ]);

describe("Summerford job capability probe", () => {
  it("recognizes repository job on connection and updates it without restarting a running timeline", () => {
    const entered = session.step(session.create(encounter), {
        kind: "zoneSnapshot",
        zoneId: "86",
        elapsedMs: 0,
        sequence: 1,
      }),
      observed = session.step(entered, {
        kind: "playerSnapshot",
        playerId: "10000001",
        playerName: "Player",
        job: jobIds.BRD,
        elapsedMs: 1,
        sequence: 2,
      }),
      started = session.step(observed, {
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:001D::Player가 나무인형에게 공손하게 인사합니다.",
        elapsedMs: 5000,
        sequence: 3,
      }),
      changed = session.step(started, {
        kind: "playerSnapshot",
        playerId: "10000001",
        playerName: "Player",
        job: jobIds.WHM,
        elapsedMs: 5001,
        sequence: 4,
      }),
      lost = session.step(changed, { kind: "sourceLost", elapsedMs: 5002, sequence: 5 });
    expect(observed.job).toBe(jobIds.BRD);
    expect(observed.role).toBe("dps");
    expect(session.upcoming(started).map(({ id }) => id)).toContain("centerGather");
    expect(changed.job).toBe(jobIds.WHM);
    expect(changed.role).toBe("healer");
    expect(session.upcoming(changed).map(({ id }) => id)).toContain("centerGather");
    expect(lost.job).toBeUndefined();
    expect(lost.playerId).toBeUndefined();
  });

  it.each([
    [jobIds.PLD, "silenceAvailable"],
    [jobIds.MNK, "silenceUnavailable"],
    [jobIds.BRD, "silenceAvailable"],
    [jobIds.WHM, "silenceUnavailable"],
    [jobIds.BLU, "silenceAvailable"],
    [jobIds.BST, "silenceAvailable"],
    [jobIds.CRP, "silenceUnavailable"],
    [0, "silenceUnknown"],
    [255, "silenceUnknown"],
  ] as const)("reports interrupt capability for job %s", (job, expected) => {
    const { frames, current } = run([
      `PlayerStats 0C:${job}:${stats}`,
      "ChatLog 00:0038::rangbot silence",
    ]);
    expect(frames.flatMap(({ alerts }) => alerts).map(({ messageKey }) => messageKey)).toEqual([
      expected,
    ]);
    expect(current.job).toBe(job);
  });

  it("reports unknown jobs and invalidates evidence when the player changes", () => {
    const { frames } = run([
      "ChatLog 00:0038::rangbot silence",
      `PlayerStats 0C:${jobIds.PLD}:${stats}`,
      "ChatLog 00:0038::rangbot silence",
      `PlayerStats 0C:${jobIds.WHM}:${stats}`,
      "ChatLog 00:0038::rangbot silence",
      `PlayerStats 0C:${jobIds.BST}:${stats}`,
      "ChangePrimaryPlayer 02:E0000000:",
      "ChatLog 00:0038::rangbot start",
      "ChatLog 00:0038::rangbot silence",
    ]);
    expect(frames.flatMap(({ alerts }) => alerts).map(({ messageKey }) => messageKey)).toEqual([
      "silenceUnknown",
      "silenceAvailable",
      "silenceUnavailable",
      "silenceUnknown",
    ]);
  });

  it("accepts Korean log text and translates independently of the selected UI language", async () => {
    const { frames } = run([
        `PlayerStats 0C:${jobIds.BRD}:${stats}`,
        "ChatLog 00:0038::여름여울 침묵",
      ]),
      alert = frames.flatMap(({ alerts }) => alerts)[0],
      i18n = await content.createI18n("ko", catalogs);
    expect(alert).toMatchObject({ messageKey: "silenceAvailable" });
    expect(content.translate(i18n, "silenceAvailable", { language: "en" })).toMatchObject({
      text: "Your job has an interrupt capability",
    });
    expect(content.translate(i18n, "silenceAvailable", { language: "ko" })).toMatchObject({
      text: "시전 방해 능력이 있는 직업입니다",
    });
  });
});
