// Fixed times make the synthetic replay reproducible.
import { describe, expect, it } from "vite-plus/test";

import english from "../content/encounters/00-misc/synthetic-example/en.toml?raw";
import example from "../content/encounters/00-misc/synthetic-example/encounter";
import korean from "../content/encounters/00-misc/synthetic-example/ko.toml?raw";
import content from "./content";
import session from "./session";

const aliasEnglish = `[messages]
warning = ["Move {{place}}", "Alternate wording"]
[names]
"Charge" = "Charge"
"Heavy Strike" = "Heavy Strike"
"Power Strike" = "Power Strike"
`,
  aliasKorean = `[messages]
direction = ["북쪽", "위쪽"]
warning = ["{{place}}으로 이동", "다른 문구"]
nested = '$t(direction, {"lng": "ko"})'
[names]
"Charge" = ["돌진", "충전"]
"Heavy Strike" = "강타"
"Power Strike" = "강타"
`,
  aliasCatalogs = {
    en: content.readCatalog(aliasEnglish),
    ko: content.readCatalog(aliasKorean),
  };

describe("localized encounter replay", () => {
  it("reports missing interpolation values without returning unresolved alert text", async () => {
    const i18n = await content.createI18n("ko", {
      en: '[messages]\nwarning = "Stack on {{target}}"\nnested = "$t(warning)"',
      ko: "[messages]",
    });
    expect(content.translate(i18n, "warning")).toEqual({
      key: "warning",
      kind: "missing",
      language: "en",
      namespace: "translation",
      parameters: ["target"],
      reason: "parameters",
    });
    expect(content.translate(i18n, "nested").kind).toBe("missing");
    expect(content.translate(i18n, "warning", { values: { target: "{{literal}}" } }).text).toBe(
      "Stack on {{literal}}",
    );
  });

  it("checks parameter parity in every translation alternative", () => {
    expect(content.inspectParameters({ en: aliasEnglish, ko: aliasKorean })).toEqual([
      { actual: [], alternative: 1, expected: ["place"], key: "warning", locale: "en" },
      { actual: [], alternative: 1, expected: ["place"], key: "warning", locale: "ko" },
    ]);
  });
  it("displays the first array value with interpolation, nesting and English fallback", async () => {
    const i18n = await content.createI18n("ko", { en: aliasEnglish, ko: aliasKorean }),
      fallback = await content.createI18n("ko", { en: aliasEnglish, ko: "[messages]" });
    expect(content.translate(i18n, "warning", { values: { place: "북쪽" } })).toEqual({
      kind: "translated",
      language: "ko",
      text: "북쪽으로 이동",
    });
    expect(content.translate(i18n, "nested").text).toBe("북쪽");
    expect(content.translate(i18n, "Charge", { namespace: "names" })).toEqual({
      kind: "translated",
      language: "ko",
      text: "돌진",
    });
    expect(content.translate(fallback, "warning", { values: { place: "north" } })).toEqual({
      kind: "translated",
      language: "en",
      text: "Move north",
    });
  });

  it.each([
    "[messages]\nwarning = []",
    '[messages]\nwarning = [""]',
    '[messages]\nwarning = ["valid", ""]',
    '[messages]\nwarning = ["valid", 1]',
    '[messages]\n[names]\n"Charge" = []',
    '[messages]\n[names]\n"Charge" = ["돌진", ""]',
  ])("rejects empty or invalid translation alternatives: %s", async (invalid) => {
    await expect(content.createI18n("ko", { en: aliasEnglish, ko: invalid })).rejects.toThrow();
  });

  it("matches every name alternative without imposing uniqueness or display-language fallback", () => {
    expect(
      content.matchesName(aliasCatalogs, "Charge", { candidate: "돌진", logLanguage: "ko" }),
    ).toBe(true);
    expect(
      content.matchesName(aliasCatalogs, "Charge", { candidate: "충전", logLanguage: "ko" }),
    ).toBe(true);
    expect(
      content.matchesName(aliasCatalogs, "Charge", { candidate: "Charge", logLanguage: "en" }),
    ).toBe(true);
    expect(
      content.matchesName(aliasCatalogs, "Heavy Strike", { candidate: "강타", logLanguage: "ko" }),
    ).toBe(true);
    expect(
      content.matchesName(aliasCatalogs, "Power Strike", { candidate: "강타", logLanguage: "ko" }),
    ).toBe(true);
    expect(
      content.matchesName(aliasCatalogs, "Charge", { candidate: "Charge", logLanguage: "ko" }),
    ).toBe(false);
    expect(
      content.matchesName(aliasCatalogs, "Charge", { candidate: "충전", logLanguage: "en" }),
    ).toBe(false);
    expect(
      content.matchesName(aliasCatalogs, "Missing", { candidate: "Missing", logLanguage: "en" }),
    ).toBe(false);
    expect(
      content.matchesName(aliasCatalogs, "Charge", { candidate: "Charge", logLanguage: "fr" }),
    ).toBe(false);
    expect(
      content.matchesName(aliasCatalogs, "Charge", { candidate: "충전", logLanguage: "unknown" }),
    ).toBe(true);
  });

  it("uses all aliases in trigger conditions independently of the display language", async () => {
    const i18n = await content.createI18n("en", { en: aliasEnglish, ko: aliasKorean }),
      encounter = {
        entries: [],
        triggers: [
          {
            abilityId: "ABCD",
            condition: (event: { source: string }, context: { logLanguage: string }) =>
              content.matchesName(aliasCatalogs, "Charge", {
                candidate: event.source,
                logLanguage: context.logLanguage,
              }),
            delayMs: 0,
            messageKey: "warning",
          },
        ],
        zoneId: "123",
      },
      entered = session.step(session.create(encounter, { logLanguage: "ko" }), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:123:Example",
        sequence: 1,
      }),
      states = ["돌진", "충전", "Charge"].map((source, index) =>
        session.step(entered, {
          elapsedMs: index + 1,
          kind: "log",
          line: `[12:00:00.000] StartsCasting 14:40000001:${source}:ABCD:Test:40000001:Boss:1.00:0:0:0:0`,
          sequence: index + 2,
        }),
      );
    expect(states.map((state) => state.alerts.length)).toEqual([1, 1, 0]);
    expect(content.translate(i18n, "Charge", { namespace: "names" }).text).toBe("Charge");
  });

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
