/* oxlint-disable no-magic-numbers -- Fixed times make the synthetic replay reproducible. */
import { describe, expect, it } from "vite-plus/test";

import content from "./content";
import example from "./fixtures/example";
import english from "./fixtures/example.en.toml?raw";
import korean from "./fixtures/example.ko.toml?raw";
import session from "./session";

describe("localized encounter replay", () => {
  it("matches by ID independently of display language", async () => {
    const en = await content.createI18n("en", { en: english, ko: korean }),
      ko = await content.createI18n("ko", { en: english, ko: korean }),
      initial = session.create(example),
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:123:Example",
        sequence: 1,
      }),
      cast = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:01.000] StartsCasting 14:40000001:Boss:ABCD:Test:40000001:Boss:1.00:0:0:0:0",
        sequence: 2,
      }),
      due = session.step(cast, { elapsedMs: 2000, kind: "tick", sequence: 3 });

    expect(session.upcoming(due, 5)).toStrictEqual([
      { id: "incoming", remainingMs: 9000 },
      { id: "movement", remainingMs: 17_000 },
      { id: "followup", remainingMs: 25_000 },
    ]);
    expect(due.alerts).toStrictEqual([
      {
        dueMs: 2000,
        instruction: { column: 2, kind: "arenaGrid3x3", north: "top", row: 0 },
        messageKey: "move",
      },
    ]);
    expect(content.translate(en, "incoming")).toStrictEqual({
      kind: "translated",
      language: "en",
      text: "Incoming attack",
    });
    expect(content.translate(ko, "incoming")).toStrictEqual({
      kind: "translated",
      language: "ko",
      text: "공격 예정",
    });
    expect(content.translate(en, due.alerts[0]?.messageKey ?? "")).toStrictEqual({
      kind: "translated",
      language: "en",
      text: "Move to the northeast cell",
    });
    expect(content.translate(ko, due.alerts[0]?.messageKey ?? "")).toStrictEqual({
      kind: "translated",
      language: "ko",
      text: "북동쪽 칸으로 이동",
    });
  });

  it("falls back to English and reports a missing key", async () => {
    const i18n = await content.createI18n("ko", { en: english, ko: "[messages]" });
    expect(content.translate(i18n, "move")).toStrictEqual({
      kind: "translated",
      language: "en",
      text: "Move to the northeast cell",
    });
    expect(content.translate(i18n, "unknown")).toStrictEqual({ key: "unknown", kind: "missing" });
    await expect(
      content.createI18n("ko", { en: english, ko: '[messages]\nmove = ""' }),
    ).rejects.toThrow();
  });

  it("selects a content language without changing the i18n instance", async () => {
    const i18n = await content.createI18n("en", { en: english, ko: korean });
    expect(content.translate(i18n, "incoming", { language: "ko" })).toStrictEqual({
      kind: "translated",
      language: "ko",
      text: "공격 예정",
    });
    expect(i18n.language).toBe("en");
  });

  it("treats message IDs literally and interpolates named values", async () => {
    const i18n = await content.createI18n("ko", {
      en: '[messages]\n"mechanic.move" = "Move to {{place}}"',
      ko: "[messages]",
    });
    expect(content.translate(i18n, "mechanic.move", { values: { place: "north" } })).toStrictEqual({
      kind: "translated",
      language: "en",
      text: "Move to north",
    });
  });
});
