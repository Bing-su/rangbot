import { describe, expect, it } from "vite-plus/test";

import e3n from "./candidates/e3n";
import e3nEnglish from "./candidates/e3n.en.toml?raw";
import e3nKorean from "./candidates/e3n.ko.toml?raw";
import testEncounter from "./candidates/test";
import testEnglish from "./candidates/test.en.toml?raw";
import testKorean from "./candidates/test.ko.toml?raw";
import dynamic from "./fixtures/dynamic";
import example from "./fixtures/example";
import english from "./fixtures/example.en.toml?raw";
import korean from "./fixtures/example.ko.toml?raw";
import verifyContent from "./verify-content";

describe("content verification", () => {
  it("reports untranslated keys independently from fallback", async () => {
    await expect(
      verifyContent.inspect(example, { en: english, ko: "[messages]" }),
    ).resolves.toEqual({
      en: [],
      ko: ["incoming", "movement", "followup", "move"],
    });
  });

  it("checks both catalogs for registered content", async () => {
    const results = await Promise.all([
      verifyContent.inspect(e3n, { en: e3nEnglish, ko: e3nKorean }),
      verifyContent.inspect(testEncounter, { en: testEnglish, ko: testKorean }),
    ]);
    expect(results).toEqual([
      { en: [], ko: [] },
      { en: [], ko: [] },
    ]);
  });
  it("accepts an encounter whose English messages cover its labels", async () => {
    await expect(
      verifyContent.verify(example, { en: english, ko: "[messages]" }),
    ).resolves.toStrictEqual([]);
  });

  it("reports each missing English key even when another language provides it", async () => {
    const [first] = example.entries,
      encounter = { ...example, entries: [...example.entries, first] };
    await expect(
      verifyContent.verify(encounter, { en: "[messages]", ko: korean }),
    ).resolves.toStrictEqual(["incoming", "movement", "followup", "move"]);
  });

  it("rejects invalid encounter definitions and catalogs", async () => {
    await expect(verifyContent.verify({}, { en: english, ko: korean })).rejects.toThrow();
    await expect(
      verifyContent.verify(example, { en: "[messages]\nmove = 1", ko: korean }),
    ).rejects.toThrow();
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
    const [trigger] = example.triggers,
      encounter = {
        ...example,
        triggers: [{ ...trigger, speechKey: "missingSpeech" }],
      };
    await expect(verifyContent.verify(encounter, { en: english, ko: korean })).resolves.toEqual([
      "missingSpeech",
    ]);
  });

  it("requires the alert text but not the label of a hidden timeline entry", async () => {
    const encounter = {
      entries: [{ hidden: true, id: "hidden", offsetMs: 1000 }],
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
