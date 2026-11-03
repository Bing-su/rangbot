import { dynamic } from "$project/tests/fixtures/dynamic-instructions/encounter";
import english from "$project/tests/fixtures/synthetic-example/en.toml?raw";
import { example } from "$project/tests/fixtures/synthetic-example/encounter";
import korean from "$project/tests/fixtures/synthetic-example/ko.toml?raw";
import { describe, expect, it, vi } from "vite-plus/test";

import { verifyContent } from "./verify-content";

vi.setConfig({ testTimeout: 5000 });

describe("content verification", () => {
  it("reports untranslated keys independently from fallback", async () => {
    await expect(
      verifyContent.inspect(example, { en: english, ko: "[messages]" }),
    ).resolves.toEqual({
      en: [],
      ko: ["incoming", "movement", "followup", "move"],
    });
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
