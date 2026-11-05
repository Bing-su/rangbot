import english from "$project/tests/fixtures/synthetic-example/en.toml?raw";
import { example } from "$project/tests/fixtures/synthetic-example/encounter";
import korean from "$project/tests/fixtures/synthetic-example/ko.toml?raw";
// Fixed times make the synthetic replay reproducible.
import { describe, expect, it, vi } from "vite-plus/test";

import { content } from "./content";
import { session } from "./session/session";

vi.setConfig({ testTimeout: 5000 });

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
  it("formats Korean particles without changing the template argument contract", async () => {
    const catalogs = {
        en: '[messages]\nwarning = "Watch {{target}}"',
        ko: '[messages]\nwarning = "{{target, josa-이/가}} 대상입니다"',
      },
      i18n = await content.createI18n("ko", catalogs);
    expect(content.inspectParameters(catalogs)).toEqual([]);
    expect(content.translate(i18n, "warning", { values: { target: "용" } }).text).toBe(
      "용이 대상입니다",
    );
    expect(content.translate(i18n, "warning", { values: { target: "마녀" } }).text).toBe(
      "마녀가 대상입니다",
    );
    expect(
      content.translate(i18n, "warning", { values: { target: "용", pair: "은/는" } }).text,
    ).toBe("용이 대상입니다");
    expect(content.translate(i18n, "warning")).toMatchObject({
      kind: "missing",
      parameters: ["target"],
    });
  });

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
    await expect(content.createI18n("ko", { en: aliasEnglish, ko: invalid })).rejects.toThrow(
      /(Invalid input|Too small)/,
    );
  });

  it.each([
    ["Charge", "돌진", "ko", true],
    ["Charge", "충전", "ko", true],
    ["Charge", "Charge", "en", true],
    ["Heavy Strike", "강타", "ko", true],
    ["Power Strike", "강타", "ko", true],
    ["Charge", "Charge", "ko", false],
    ["Charge", "충전", "en", false],
    ["Missing", "Missing", "en", false],
    ["Charge", "Charge", "fr", false],
    ["Charge", "충전", "unknown", true],
  ] as const)(
    "matches %s against %s for log language %s (%s)",
    (name, candidate, logLanguage, expected) => {
      expect(content.matchesName(aliasCatalogs, name, { candidate, logLanguage })).toBe(expected);
    },
  );

  it("uses all aliases in trigger conditions independently of the display language", async () => {
    const i18n = await content.createI18n("en", { en: aliasEnglish, ko: aliasKorean }),
      encounter = {
        timeline: 'timeline 1 "Name aliases" { start "StartsUsing" id="ABCD"; }',
        encounterLogRules: [
          {
            id: "warning",
            on: { eventKind: "StartsUsing", match: { abilityId: "ABCD" } },
            scope: "encounter",
            condition: ({
              event,
              context,
            }: {
              event: { source: string };
              context: { logLanguage: string };
            }) =>
              content.matchesName(aliasCatalogs, "Charge", {
                candidate: event.source,
                logLanguage: context.logLanguage,
              }),
            alert: { messageKey: "warning" },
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
        scope: "encounter",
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
    ).rejects.toThrow("Too small: expected string to have >=1 characters");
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

  it("keeps static nesting in the selected content language without expanding values", async () => {
    const i18n = await content.createI18n("en", {
      en: '[messages]\ndirection = "Left"\nsequence = "$t(direction) → {{next}}"',
      ko: '[messages]\ndirection = "왼쪽"\nsequence = "$t(direction) → {{next}}"',
    });
    expect(
      content.translate(i18n, "sequence", { language: "ko", values: { next: "오른쪽" } }),
    ).toMatchObject({ language: "ko", text: "왼쪽 → 오른쪽" });
    expect(
      content.translate(i18n, "sequence", { language: "ko", values: { next: "$t(direction)" } })
        .text,
    ).toContain("→ $t(direction)");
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
