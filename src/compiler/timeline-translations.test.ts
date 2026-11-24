import { compileEncounter } from "$src/content/compile-encounter";
import { content } from "$src/engine/content";
import { replay } from "$src/engine/replay";
import { encounterLogRule } from "$src/engine/session/encounter-log-rule";
import { CompiledTimeline, timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";
import { z } from "zod";

import { resolveTimelineTranslations } from "./timeline-translations";

vi.setConfig({ testTimeout: 5000 });

it.each(["sync GameLog", "sync 2 GameLog"])("resolves localized chat references in %s", (sync) => {
  const source = `timeline 2 Example { event hit 2 name=Hit { ${sync} code="0038" { field line "@logText:anchor";		};	};}`;
  const translated = resolveTimelineTranslations(source, [
    content.readCatalog('[logText]\nanchor="anchor"'),
    content.readCatalog('[logText]\nanchor="기준점"'),
  ]);
  const document = timelineDocument.read(translated);
  expect(document.events[0]?.syncs[0]?.fields.line?.values).toEqual(["anchor", "기준점"]);
});

const catalogs: Parameters<typeof resolveTimelineTranslations>[1] = [
    content.readCatalog('[names]\nBoss="Boss"'),
    content.readCatalog('[names]\nBoss=["보스", "별칭"]'),
  ],
  read = (source: string) => timelineDocument.read(resolveTimelineTranslations(source, catalogs));

it("resolves authored reaction and reset name keys without inventing canonical aliases", () => {
  const definition: Parameters<typeof compileEncounter>[0] = {
      id: "localized-rules",
      zoneId: "123",
      resetOn: [{ eventKind: "StartsUsing", match: { source: "Boss", abilityId: "BEEF" } }],
      triggers: [
        {
          id: "cast",
          eventKind: "StartsUsing",
          match: { source: "Boss", abilityId: "ABCD" },
          alert: { messageKey: "global.aoe" },
        },
      ],
    },
    localCatalogs = {
      en: '[messages]\n[names]\nBoss="English alias"',
      ko: '[messages]\n[names]\nBoss=["변경", "별칭"]',
    },
    compiled = compileEncounter(definition, undefined, localCatalogs),
    run = (source: string) =>
      replay.run(compiled.encounter, [
        { kind: "zoneSnapshot", sequence: 1, elapsedMs: 0, zoneId: "123" },
        {
          kind: "log",
          sequence: 2,
          elapsedMs: 1,
          line: `[12:00:00.000] StartsCasting 14:40000001:${source}:ABCD:Action:E0000000::1:0:0:0:0`,
        },
      ]).current;
  for (const source of ["English alias", "ENGLISH ALIAS", "변경", "별칭"]) {
    expect(run(source).alerts).toMatchObject([{ messageKey: "global.aoe" }]);
  }
  expect(run("Boss").alerts).toEqual([]);
  expect(() =>
    compileEncounter(definition, undefined, { ...localCatalogs, ko: "[messages]\n[names]" }),
  ).toThrow("Missing timeline name: Boss");
  expect(
    z
      .object({
        resetOn: z.array(
          z.object({
            match: z.object({
              source: z.object({ patterns: z.array(z.array(z.string())) }),
              abilityId: z.string(),
            }),
          }),
        ),
      })
      .parse(compiled.encounter).resetOn[0]?.match,
  ).toEqual({
    source: { patterns: [["English alias", "(?:(?:변경)|(?:별칭))"]] },
    abilityId: "BEEF",
  });
});

it("translates literal and regex name conditions without translating IDs or display names", () => {
  const document = read(
    `timeline 2 "Example" {
    start "Ability" id="Boss" source="Boss"
    event "hit" 1 name="Boss" {
        sync 1 "Ability" {
            field "target" "Boss" "Other"
            regex "source" "Boss.*"
        }
    }
}
`,
  );
  expect(document.lifecycle.start?.[0]?.fields["source"]).toEqual({
    kind: "regex",
    values: ["Boss", "(?:(?:보스)|(?:별칭))"],
    ignoreCase: true,
  });
  expect(document.lifecycle.start?.[0]?.fields["id"]?.values).toEqual(["Boss"]);
  expect(document.events[0]?.name).toBe("Boss");
  expect(document.events[0]?.syncs[0]?.fields["target"]?.values).toEqual([
    "Boss",
    "(?:(?:보스)|(?:별칭))",
    "Other",
  ]);
  expect(document.events[0]?.syncs[0]?.fields["source"]).toEqual({
    kind: "regex",
    values: ["Boss.*", "(?:(?:보스)|(?:별칭)).*"],
    ignoreCase: true,
  });
});

it("keeps undeclared literal names literal and rejects partially declared translations", () => {
  expect(
    read('timeline 2 "Example" { start "Ability" source="Unknown";}').lifecycle.start?.[0]?.fields[
      "source"
    ]?.values,
  ).toEqual(["Unknown"]);
  expect(() =>
    resolveTimelineTranslations('timeline 2 "Example" { start "Ability" source="Boss";}', [
      content.readCatalog('[names]\nBoss="Boss"'),
      content.readCatalog(""),
    ]),
  ).toThrow("Missing timeline name: Boss");
});

it.each(['source="Boss" source="Boss"', 'source="Boss" { field "source" "Boss"; }'])(
  "preserves duplicate condition validation: %s",
  (fields) => {
    expect(() => read(`timeline 2 "Example" { start "Ability" ${fields};}`)).toThrow("Duplicate");
  },
);

it("rejects name replacements that change the result depending on rule order", () => {
  expect(() =>
    resolveTimelineTranslations('timeline 2 "Example" { start "Ability" source="A";}', [
      content.readCatalog('[names]\nA="B"\nB="C"'),
    ]),
  ).toThrow("Conflicting name translations");
});

it("uses catalog edits for actual synchronization and does not invent English identity aliases", () => {
  const source = 'timeline 2 "Example" { start "Ability" source="Boss";}',
    compile = (korean: string) =>
      compileEncounter({ id: "localized", zoneId: "123" }, source, {
        en: '[messages]\n[names]\nBoss = "English alias"',
        ko: `[messages]\n[names]\nBoss = "${korean}"`,
      }),
    document = read(source),
    updated = compile("Changed"),
    // Read the compiled document rather than the original KDL so the test crosses the registry seam.
    compiled = timelineDocument.read(
      z.object({ timeline: z.instanceof(CompiledTimeline) }).parse(updated.encounter).timeline,
    ),
    starts = (name: string) =>
      timelineRuntime.step(timelineRuntime.create(compiled), {
        kind: "advance",
        atMs: 0,
        signals: [{ kind: "Ability", fields: { source: name } }],
      }).running;
  expect(starts("Changed")).toBe(true);
  expect(starts("English alias")).toBe(true);
  expect(starts("Boss")).toBe(false);
  expect(starts("보스")).toBe(false);
  expect(timelinePlan.signals(document)[0]?.fields["source"]?.values).toContain(
    "(?:(?:보스)|(?:별칭))",
  );
});

it.each(["Other", "Beta"])(
  "intersects translated names with handler condition %s",
  (handlerName) => {
    const registration = compileEncounter(
        {
          id: "intersecting-names",
          zoneId: "123",
          triggers: [
            {
              id: "cast",
              eventGroup: "cast",
              match: { source: "Boss" },
              events: {
                StartsUsing: {
                  match: { source: handlerName, abilityId: "ABCD" },
                  alert: { messageKey: "global.aoe" },
                },
              },
            },
          ],
        },
        undefined,
        {
          en: '[names]\nBoss="(?:Alpha|Beta)"\nOther="Beta"',
          ko: '[names]\nBoss="(?:Alpha|Beta)"\nOther="Beta"',
        },
      ),
      run = (source: string) =>
        replay.run(registration.encounter, [
          { kind: "zoneSnapshot", sequence: 1, elapsedMs: 0, zoneId: "123" },
          {
            kind: "log",
            sequence: 2,
            elapsedMs: 1,
            line: `[12:00:00.000] StartsCasting 14:40000001:${source}:ABCD:Action:E0000000::1:0:0:0:0`,
          },
        ]).current.alerts;
    expect(run("beta")).toMatchObject([{ messageKey: "global.aoe" }]);
    expect(run("Alpha")).toEqual([]);
  },
);

it.each([
  { source: { patterns: [["["]] } },
  { source: { patterns: [[]] } },
  { source: { patterns: [[123]] } },
  { abilityId: { patterns: [["ABCD"]] } },
])("rejects invalid external name conditions at the matcher boundary: %j", (match) => {
  expect(
    encounterLogRule.matcherSchema.safeParse({ eventKind: "StartsUsing", match }).success,
  ).toBe(false);
});

it("preserves literal punctuation while translating explicit source regexes", () => {
  const local = [
      content.readCatalog('[names]\nBoss="Boss"'),
      content.readCatalog('[names]\nBoss="메인"'),
    ],
    document = timelineDocument.read(
      resolveTimelineTranslations(
        `timeline 2 "Names" {
    start "Ability" source="Boss.A"
    event "hit" 1 name="hit" {
        sync 1 "Ability" {
            regex "source" "Boss.*"
        }
    }
}
`,
        local,
      ),
    ),
    starts = (source: string) =>
      timelineRuntime.step(timelineRuntime.create(document), {
        kind: "advance",
        atMs: 0,
        signals: [{ kind: "Ability", fields: { source } }],
      }).running;
  expect(starts("메인.A")).toBe(true);
  expect(starts("메인XA")).toBe(false);
  expect(document.events[0]?.syncs[0]?.fields["source"]?.values).toContain("메인.*");
});
