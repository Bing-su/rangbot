import { diagram } from "$src/content/instructions";
import { content } from "$src/engine/content";
import { readCatalogs } from "$src/engine/content-catalog";
import { router } from "$src/engine/encounter-router";
import { createI18n } from "$src/i18n";
import { expect, it, vi } from "vite-plus/test";

import { overlayModel } from "./overlay-model";
import { surfaceOpacity } from "./surface-opacity";
import { surfaceSize } from "./surface-size";

vi.setConfig({ testTimeout: 5000 });

const sourceId = "presentation",
  encounter = {
    zoneId: "86",
    timeline: `timeline 2 "Raid title" {
    start "GameLog" code="0038" line="start"
    event "hit" 2 name="Attack" duration=2 icon="mechanic.raidwide"
    phase internal_phase {
        step main {
            enter "GameLog" code="0038" line="start"
            branch internal_branch open=1 close=4 {
                option internal_left {
                    when "GameLog" code="0038" line="left"
                    event left 1 name="Attack"
                }
                option internal_right {
                    when "GameLog" code="0038" line="right"
                    event right 1 name="Attack"
                }
            }
        }
    }
    phase internal_cycle {
        step main {
            enter "GameLog" code="0038" line="loop"
            loop internal_repeat start=0 every=5 count=3 {
                event pulse 1 name="Attack"
            }
        }
    }
}
`,
  },
  tick = (state: ReturnType<typeof router.create>, elapsedMs: number) =>
    router.step(state, {
      kind: "tick",
      sourceId,
      sequence: state.session.sequence === undefined ? 1 : state.session.sequence + 1,
      elapsedMs,
    }).state,
  setup = async (secondRaid = false, timeline = encounter.timeline) => {
    const [ui, globalCatalog, raidCatalog] = await Promise.all([
        createI18n("en"),
        content.createI18n(
          "en",
          readCatalogs({
            en: '[messages]\nwarning="Global warning"',
            ko: '[messages]\nwarning="공통 경고"\n[timeline]\n"^Attack$"="두 번째 전투 공격"',
          }),
        ),
        content.createI18n(
          "en",
          readCatalogs({
            en: '[messages]\nwarning="Raid {{target}}"\n[timeline]\n"^Raid title$"="Raid title"\n"^Attack$"="Attack"',
            ko: '[messages]\nwarning="공격 {{target}}"\n[timeline]\n"^Raid title$"="전투 제목"\n"^Attack$"="전체 공격"',
          }),
        ),
      ]),
      initial = router.create(
        [
          { id: "global", encounter: { zoneId: "86" } },
          { id: "raid", encounter: { ...encounter, timeline } },
          ...(secondRaid ? [{ id: "raid-two", encounter }] : []),
        ],
        sourceId,
      ),
      entered = router.step(initial, {
        kind: "log",
        sourceId,
        sequence: 1,
        elapsedMs: 10000,
        imported: false,
        line: "[12:00:00.000] Territory 01:86:Example",
      }).state,
      started = router.step(entered, {
        kind: "log",
        sourceId,
        sequence: 2,
        elapsedMs: 10000,
        imported: false,
        line: "[12:00:00.000] ChatLog 00:0038::start",
      }).state,
      state = tick(started, 10500),
      locale: Parameters<typeof overlayModel.create>[2] = {
        uiLanguage: "en",
        contentLanguage: "ko",
        translate: ui.getFixedT("en"),
        numbers: new Intl.NumberFormat("en"),
        contentFor: (id) => (id === "raid" ? raidCatalog : globalCatalog),
      },
      options: Parameters<typeof overlayModel.create>[3] = {
        surfaceSizes: surfaceSize.defaults,
        surfaceOpacity: surfaceOpacity.defaults,
        overlayTimeline: true,
        overlayAlerts: true,
        alertDurationMs: 4000,
        scale: 100,
        style: "dark",
        timelineDensity: "compact",
      },
      alerts: Parameters<typeof overlayModel.create>[1] = [
        { contentId: "global", dueMs: 10000, messageKey: "warning", instruction: undefined },
        {
          contentId: "raid",
          dueMs: 10000,
          durationMs: 1000,
          messageKey: "warning",
          values: { target: "A" },
          severity: "alarm",
          icon: "mechanic.stack",
          instruction: diagram.grid3x3({ column: 1, row: 1, north: "top" }),
        },
        { contentId: "raid", dueMs: 10000, messageKey: "absent", instruction: undefined },
      ];
    return { ui, locale, options, state, alerts };
  };

it("keeps interface and content languages independent and resolves each content catalog", async () => {
  const { state, alerts, locale, options } = await setup(),
    model = overlayModel.create(state, alerts, locale, options);
  expect(model.frame).toMatchObject({
    title: "전투 제목",
    elapsedMs: 500,
    language: "en",
    surfaceSizes: options.surfaceSizes,
    surfaceOpacity: options.surfaceOpacity,
    timelineVisible: true,
  });
  expect(model.timeline).toMatchObject([
    { label: "전체 공격", lang: "ko", remaining: "2", remainingMs: 1500 },
  ]);
  expect(model.frame.timeline.find((item) => item.kind === "choice")?.options[0]?.label).toBe(
    "Possibility 1 · unconfirmed",
  );
  expect(model.frame.alerts).toMatchObject([
    { text: "공통 경고", remainingMs: 3500 },
    {
      text: "공격 A",
      remainingMs: 500,
      severity: "alarm",
      icon: "mechanic.stack",
      instruction: { reference: { kind: "arena", north: "top" } },
    },
    { text: "Missing translation: absent", remainingMs: 3500 },
  ]);
});

it("hides an empty timeline label only in the selected content language", async () => {
  const { state, locale, options } = await setup();
  const catalog = await content.createI18n(
    "en",
    readCatalogs({ en: "", ko: '[timeline]\n"^Attack$"=""' }),
  );
  const korean = { ...locale, contentFor: () => catalog };
  const hidden = overlayModel.create(state, [], korean, options);
  expect(hidden.timeline).toEqual([]);
  expect(hidden.frame.timeline).toEqual([]);
  const english = overlayModel.create(state, [], { ...korean, contentLanguage: "en" }, options);
  expect(english.timeline).toMatchObject([{ label: "Attack", remainingMs: 1500 }]);
  expect(english.frame.timeline).toContainEqual(expect.objectContaining({ label: "Attack" }));
});

it("hides only game output while keeping diagnostics and their translation failures", async () => {
  const { state, alerts, locale, options } = await setup(),
    model = overlayModel.create(state, alerts, locale, {
      ...options,
      overlayTimeline: false,
      overlayAlerts: false,
      scale: 150,
      style: "light",
    });
  expect(model.frame).toMatchObject({ timeline: [], alerts: [], scale: 150, style: "light" });
  expect(model.timeline).toHaveLength(1);
  expect(model.alerts).toHaveLength(3);
  expect(model.alerts[2]?.translation).toMatchObject({ kind: "missing", key: "absent" });
});

it("keeps active event names in the content language and retains exact combat timing", async () => {
  const { state, locale, options } = await setup(),
    active = tick(state, 13000),
    model = overlayModel.create(active, [], locale, options);
  expect(model.timeline).toMatchObject([
    { label: "전체 공격", lang: "ko", progress: 0.5, remainingMs: 1000 },
  ]);
  expect(model.frame.timeline).toEqual(
    expect.arrayContaining([
      expect.objectContaining({
        kind: "event",
        label: "전체 공격",
        active: true,
        remainingMs: 1000,
      }),
    ]),
  );
});

it("projects new languages without mutating the checkpoint or a previous model", async () => {
  const { state, alerts, locale, options, ui } = await setup(),
    before = JSON.stringify(state),
    first = overlayModel.create(state, alerts, locale, options),
    second = overlayModel.create(
      state,
      alerts,
      {
        ...locale,
        contentLanguage: "en",
        uiLanguage: "ko",
        translate: ui.getFixedT("ko"),
        numbers: new Intl.NumberFormat("ko"),
      },
      options,
    );
  expect(second.frame).toMatchObject({ title: "Raid title", language: "ko" });
  expect(second.frame.timeline.find((item) => item.kind === "choice")?.options[0]?.label).toBe(
    "경로 1 · 미확정",
  );
  expect(first.frame.title).toBe("전투 제목");
  expect(JSON.stringify(state)).toBe(before);
});

it("retains the same localized hit through a loop boundary in live ticks and replay", async () => {
  const { state, locale, options } = await setup(
    false,
    encounter.timeline.replace("pulse 1", "pulse 4.9"),
  );
  const cycle = router.step(state, {
    kind: "log",
    sourceId,
    sequence: 4,
    elapsedMs: 11000,
    imported: false,
    line: "[12:00:00.000] ChatLog 00:0038::loop",
  }).state;
  const hit = tick(cycle, 15900);
  const id = overlayModel
    .create(hit, [], locale, options)
    .frame.timeline.find((row) => row.kind === "event" && row.remainingMs === 0)?.id;
  expect(id).toBeDefined();
  const live = overlayModel.create(tick(hit, 16000), [], locale, options);
  const replay = overlayModel.create(cycle, [], locale, { ...options, timelineAtMs: 16000 });
  for (const model of [live, replay]) {
    expect(model.frame.timelineStatus?.completed).toEqual({
      [String(id)]: { age: 100, label: "전체 공격" },
    });
  }
});

it("shows the loop iteration as a number without exposing internal phase names", async () => {
  const { state, locale, options } = await setup(),
    cycle = router.step(state, {
      kind: "log",
      sourceId,
      sequence: 4,
      elapsedMs: 11000,
      imported: false,
      line: "[12:00:00.000] ChatLog 00:0038::loop",
    }).state,
    model = overlayModel.create(tick(cycle, 16000), [], locale, options);
  expect(model.frame.timeline).toEqual(
    expect.arrayContaining([expect.objectContaining({ kind: "loop", label: "Repeat 2 / 3" })]),
  );
  expect(
    model.frame.timeline.some((item) => item.kind !== "choice" && item.label.includes("internal_")),
  ).toBe(false);
});

it("returns an empty presentation before a source is connected", async () => {
  const { locale, options } = await setup(),
    model = overlayModel.create(undefined, [], locale, options);
  expect(model).toMatchObject({ alerts: [], timeline: [], frame: { alerts: [], timeline: [] } });
  expect(model.frame.title).toBeUndefined();
});

it("derives countdowns from the original deadline independently of display duration", async () => {
  const { state, alerts, locale, options } = await setup();
  const alert = {
    ...alerts[0],
    dueMs: 10000,
    messageKey: "warning",
    instruction: undefined,
    durationMs: 10000,
    countdownMs: 5100,
  };
  const initial = overlayModel.create(state, [alert], locale, options);
  const later = overlayModel.create(tick(state, 16000), [alert], locale, options);
  expect(initial.frame.alerts).toMatchObject([
    { text: "공통 경고", countdownRemainingMs: 4600, remainingMs: 9500 },
  ]);
  expect(later.frame.alerts).toMatchObject([
    { text: "공통 경고", countdownRemainingMs: -900, remainingMs: 4000 },
  ]);
  expect(initial.alerts[0]?.translation).toMatchObject({ text: "공통 경고" });
});

it("keeps coinciding choice executions and their translations separate across encounters", async () => {
  const { state, locale, options } = await setup(true);
  const choices = overlayModel
    .create(state, [], locale, options)
    .frame.timeline.filter((item) => item.kind === "choice");
  expect(new Set(choices.map(({ id }) => id)).size).toBe(2);
  expect(choices.map((item) => item.options.map(({ actions }) => actions[0]?.label))).toEqual([
    ["전체 공격", "전체 공격"],
    ["두 번째 전투 공격", "두 번째 전투 공격"],
  ]);
});

it("links a confirmed branch to its visible lane even when another lane has the same label", async () => {
  const { state, locale, options } = await setup();
  const before = overlayModel.create(state, [], locale, options).frame;
  const lanes = before.timeline.find((item) => item.kind === "choice")?.options;
  const selected = router.step(tick(state, 11100), {
    kind: "log",
    sourceId,
    sequence: 5,
    elapsedMs: 11200,
    imported: false,
    line: "[12:00:00.000] ChatLog 00:0038::right",
  }).state;
  const after = overlayModel.create(selected, [], locale, options).frame;
  expect(lanes?.map(({ actions }) => actions[0]?.label)).toEqual(["전체 공격", "전체 공격"]);
  expect(lanes?.[1]?.confirmationKey).toBeDefined();
  expect(after.timelineStatus?.signals).toContainEqual(
    expect.objectContaining({
      label: "Path 2 confirmed",
      icon: "structure.selected",
      confirmedOption: lanes?.[1]?.confirmationKey,
    }),
  );
});

it("labels the mechanic audience and emphasizes the row when the observed local role matches", async () => {
  const authored = encounter.timeline.replace(
    'icon="mechanic.raidwide"',
    'icon="mechanic.raidwide" audience=tank',
  );
  const { state, locale, options } = await setup(false, authored);
  const mechanic = (current: typeof state) =>
    overlayModel
      .create(current, [], locale, options)
      .frame.timeline.find((row) => row.kind === "event" && row.label === "전체 공격 · 탱커");
  expect(mechanic(state)).toMatchObject({ importance: undefined });
  const player = router.step(state, {
    kind: "log",
    sourceId,
    sequence: 4,
    elapsedMs: 10550,
    imported: false,
    line: "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player",
  }).state;
  const tank = router.step(player, {
    kind: "log",
    sourceId,
    sequence: 5,
    elapsedMs: 10600,
    imported: false,
    line: "[12:00:00.000] PlayerStats 0C:21:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF",
  }).state;
  expect(mechanic(tank)).toMatchObject({ importance: "high", remainingMs: 1400 });
});
