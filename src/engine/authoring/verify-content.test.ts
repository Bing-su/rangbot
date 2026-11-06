import { dynamic } from "$project/tests/fixtures/dynamic-instructions/encounter";
import english from "$project/tests/fixtures/synthetic-example/en.toml?raw";
import { example } from "$project/tests/fixtures/synthetic-example/encounter";
import korean from "$project/tests/fixtures/synthetic-example/ko.toml?raw";
import { describe, expect, it, vi } from "vite-plus/test";

import { verifyContent } from "./verify-content";

vi.setConfig({ testTimeout: 5000 });

describe("content verification", () => {
  it("rejects order-dependent timeline replacements while keeping alert keys separate", async () => {
    const encounter = {
        zoneId: "123",
        timeline: 'timeline 1 "Collision" { event "different-id" 1 name="Brûlée/Crowd Brûlée"; }',
      },
      catalogs = {
        en: "",
        ko: '[timeline]\n"Brûlée"="Wärmeentladung"\n"Crowd Brûlée"="Hitzeentladung"',
      };
    await expect(verifyContent.inspect(encounter, catalogs)).rejects.toThrow(
      "Conflicting timeline translations in ko",
    );
    const guarded = {
      ...catalogs,
      ko: '[timeline]\n"(?<!Crowd )Brûlée"="Wärmeentladung"\n"Crowd Brûlée"="Hitzeentladung"',
    };
    await expect(verifyContent.inspect(encounter, guarded)).resolves.toEqual({ en: [], ko: [] });
    expect(verifyContent.inspectTimeline(encounter, guarded)).toEqual({
      en: ["different-id"],
      ko: [],
    });
  });
  it("reports untranslated keys independently from fallback", async () => {
    await expect(
      verifyContent.inspect(example, { en: english, ko: "[messages]" }),
    ).resolves.toEqual({
      en: [],
      ko: ["move"],
    });
  });

  it("accepts an encounter whose English messages cover its labels", async () => {
    await expect(
      verifyContent.verify(example, { en: english, ko: "[messages]" }),
    ).resolves.toStrictEqual([]);
  });

  it("reports each missing English key even when another language provides it", async () => {
    await expect(
      verifyContent.verify(example, { en: "[messages]", ko: korean }),
    ).resolves.toStrictEqual(["move"]);
  });

  it("rejects invalid encounter definitions and catalogs", async () => {
    await expect(verifyContent.verify({}, { en: english, ko: korean })).rejects.toThrow(
      "Invalid input: expected string, received undefined",
    );
    await expect(
      verifyContent.verify(example, { en: "[messages]\nmove = 1", ko: korean }),
    ).rejects.toThrow("Invalid input");
  });

  it("checks every declared resolver message key", async () => {
    await expect(
      verifyContent.verify(dynamic, {
        en: '[messages]\ndirectionUnknown = "Unknown"\nmoveLeft = "Left"',
        ko: "[messages]",
      }),
    ).resolves.toEqual(["moveRight"]);
  });

  it("reports missing speech text independently of visible alert text", async () => {
    const [trigger] = example.encounterLogRules,
      encounter = {
        ...example,
        encounterLogRules: [
          { ...trigger, alert: { ...trigger.alert, speechKey: "missingSpeech" } },
        ],
      };
    await expect(verifyContent.verify(encounter, { en: english, ko: korean })).resolves.toEqual([
      "missingSpeech",
    ]);
  });

  it("requires the alert text but not the label of a hidden timeline entry", async () => {
    const encounter = {
      timeline: 'timeline 1 "Hidden" { event "hidden" 1 name="Hidden" visible=#false; }',
      timelineTriggers: [{ beforeMs: 0, entryId: "hidden", messageKey: "warning" }],
      zoneId: "86",
    };
    await expect(
      verifyContent.verify(encounter, { en: '[messages]\nwarning = "Warning"', ko: "[messages]" }),
    ).resolves.toEqual([]);
    await expect(
      verifyContent.verify(encounter, { en: "[messages]", ko: "[messages]" }),
    ).resolves.toEqual(["warning"]);
  });
});
