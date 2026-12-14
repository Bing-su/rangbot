import { dynamic } from "$project/tests/fixtures/dynamic-instructions/encounter";
import english from "$project/tests/fixtures/synthetic-example/en.toml?raw";
import { example } from "$project/tests/fixtures/synthetic-example/encounter";
import korean from "$project/tests/fixtures/synthetic-example/ko.toml?raw";
import { verifyContent } from "$project/tests/helpers/verify-content";
import { readCatalogs } from "$src/engine/content-catalog";
import { assert, asyncProperty, boolean, constantFrom, record, uniqueArray } from "fast-check";
import { stringify } from "smol-toml";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

describe("content verification", () => {
  it("checks replacement collisions in phase names without a matching event", () => {
    const encounter = {
      zoneId: "123",
      timeline: `timeline 2 "Example" {
      start GameLog code="0038" line="start"
      phase fight name="Crowd Brûlée" {
        step main { enter GameLog code="0038" line="start"; event hit 1 name=Hit; }
      }
    }`,
    };
    const catalogs = readCatalogs({
      en: "",
      ko: '[timeline]\n"Brûlée"="First"\n"Crowd Brûlée"="Second"',
    });
    expect(() => verifyContent.inspectTimeline(encounter, catalogs)).toThrow(
      "Conflicting timeline translations in ko",
    );
  });
  it("rejects order-dependent timeline replacements while keeping alert keys separate", async () => {
    const encounter = {
        zoneId: "123",
        timeline: 'timeline 2 "Collision" { event "different-id" 1 name="Brûlée/Crowd Brûlée";}',
      },
      catalogs = {
        en: "",
        ko: '[timeline]\n"Brûlée"="Wärmeentladung"\n"Crowd Brûlée"="Hitzeentladung"',
      };
    await expect(verifyContent.inspect(encounter, readCatalogs(catalogs))).rejects.toThrow(
      "Conflicting timeline translations in ko",
    );
    const guarded = {
      ...catalogs,
      ko: '[timeline]\n"(?<!Crowd )Brûlée"="Wärmeentladung"\n"Crowd Brûlée"="Hitzeentladung"',
    };
    await expect(verifyContent.inspect(encounter, readCatalogs(guarded))).resolves.toEqual({
      en: [],
      ko: [],
    });
    expect(verifyContent.inspectTimeline(encounter, readCatalogs(guarded))).toEqual({
      en: ["different-id"],
      ko: [],
    });
  });
  it("reports each referenced key once per language regardless of fallback or repeated references", async () => {
    const messages = uniqueArray(
      record({
        key: constantFrom("move", "warning", "speak", "resolve", "stack", "spread"),
        en: boolean(),
        ko: boolean(),
      }),
      { selector: (message) => message.key, maxLength: 6 },
    );
    await assert(
      asyncProperty(messages, async (entries) => {
        const encounter = {
            zoneId: "123",
            messageContract: Object.fromEntries(entries.map(({ key }) => [key, []])),
            encounterLogRules: entries.map(({ key }) => ({
              id: key,
              scope: "encounter",
              on: { eventKind: "gameLog", match: { code: "0038", text: key } },
              alert: { messageKey: key, speechKey: key },
            })),
          },
          catalog = (language: "en" | "ko") =>
            stringify({
              messages: Object.fromEntries(
                entries
                  .filter((entry) => entry[language])
                  .map(({ key }) => [key, `${language} ${key}`]),
              ),
            }),
          result = await verifyContent.inspect(
            encounter,
            readCatalogs({ en: catalog("en"), ko: catalog("ko") }),
          );
        expect(result).toEqual({
          en: entries.filter((entry) => !entry.en).map((entry) => entry.key),
          ko: entries.filter((entry) => !entry.ko).map((entry) => entry.key),
        });
      }),
      {
        numRuns: 50,
        examples: [
          [[]],
          [[{ key: "move", en: true, ko: false }]],
          [[{ key: "move", en: false, ko: true }]],
        ],
      },
    );
  });

  it.each([
    { catalogs: { en: english, ko: "[messages]" }, missing: [] },
    { catalogs: { en: "[messages]", ko: korean }, missing: ["move"] },
  ])(
    "verifies English coverage independently of Korean fallback: $missing",
    async ({ catalogs, missing }) => {
      await expect(verifyContent.inspect(example, readCatalogs(catalogs))).resolves.toMatchObject({
        en: missing,
      });
    },
  );

  it("rejects invalid encounter definitions and catalogs", async () => {
    await expect(
      verifyContent.inspect({}, readCatalogs({ en: english, ko: korean })),
    ).rejects.toThrow("Invalid input: expected string, received undefined");
    expect(() => readCatalogs({ en: "[messages]\nmove = 1", ko: korean })).toThrow("Invalid input");
  });

  it("checks every declared resolver message key", async () => {
    await expect(
      verifyContent.inspect(
        dynamic,
        readCatalogs({
          en: '[messages]\ndirectionUnknown = "Unknown"\nmoveLeft = "Left"',
          ko: "[messages]",
        }),
      ),
    ).resolves.toMatchObject({ en: ["moveRight"] });
  });

  it("reports missing speech text independently of visible alert text", async () => {
    const [trigger] = example.encounterLogRules,
      encounter = {
        ...example,
        encounterLogRules: [
          { ...trigger, alert: { ...trigger.alert, speechKey: "missingSpeech" } },
        ],
      };
    await expect(
      verifyContent.inspect(encounter, readCatalogs({ en: english, ko: korean })),
    ).resolves.toEqual({
      en: ["missingSpeech"],
      ko: ["missingSpeech"],
    });
  });

  it("requires the alert text but not the label of a hidden timeline entry", async () => {
    const encounter = {
      timeline: 'timeline 2 "Hidden" { event "hidden" 1 name="Hidden" visible=#false;}',
      timelineTriggers: [{ beforeMs: 0, entryId: "hidden", messageKey: "warning" }],
      zoneId: "86",
    };
    await expect(
      verifyContent.inspect(
        encounter,
        readCatalogs({ en: '[messages]\nwarning = "Warning"', ko: "[messages]" }),
      ),
    ).resolves.toEqual({ en: [], ko: ["warning"] });
    await expect(
      verifyContent.inspect(encounter, readCatalogs({ en: "[messages]", ko: "[messages]" })),
    ).resolves.toEqual({ en: ["warning"], ko: ["warning"] });
  });
});
