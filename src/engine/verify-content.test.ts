import { describe, expect, it } from "vite-plus/test";

import dynamic from "./fixtures/dynamic";
import example from "./fixtures/example";
import english from "./fixtures/example.en.toml?raw";
import korean from "./fixtures/example.ko.toml?raw";
import verifyContent from "./verify-content";

describe("content verification", () => {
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
});
