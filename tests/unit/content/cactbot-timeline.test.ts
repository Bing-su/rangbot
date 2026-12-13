import { type TimelineOptions, lowerTimeline } from "$project/scripts/cactbot/timeline-lowering";
import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import { convertTimeline } from "$project/scripts/cactbot/timeline-render";
import { resolveTimelineTranslations } from "$src/compiler/timeline-translations";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const sourcePath = "synthetic.txt",
  triggerSource = { path: "synthetic.ts", source: "const t = { triggers: [] };" },
  options: TimelineOptions = { title: "Synthetic", start: "sync-0", wipe: "reset-0" },
  source = `hideall "--Reset--"
hideall "--sync--"
0 "--Reset--" ActorControl { command: "4000000F" } window 0,100000 jump 0
0 "--sync--" InCombat { inGameCombat: "1" } window 0,1
1 "Opening" Ability { id: "OPEN" }
10 label "repeat"
10 "Head" Ability { id: "HEAD", source: "Boss" }
14 "Follow" Ability { id: "FOLLOW", source: "Boss" } window 1,1
20 "Head" Ability { id: "HEAD", source: "Boss" } forcejump "repeat"`,
  parse = (text: string) => parseTimeline({ path: sourcePath, source: text }),
  convert = (text = source) =>
    convertTimeline({ path: sourcePath, source: text }, triggerSource, options),
  advance = (
    frame: ReturnType<typeof timelineRuntime.create>,
    atMs: number,
    signals: { kind: string; fields: Record<string, string> }[] = [],
  ) => timelineRuntime.step(frame, { kind: "advance", atMs, signals }),
  start = () =>
    advance(timelineRuntime.create(timelineDocument.read(convert().kdl)), 0, [
      { kind: "InCombat", fields: { inGameCombat: "1" } },
    ]);

describe("generic cactbot timeline parsing", () => {
  it("preserves quoted hashes, JSON5 fields, arrays, durations, windows and disabled syncs", () => {
    const result = parse(
      'hideall "Hidden#name"\n1 "Hidden#name" Ability { id: [\'A\', \'B\'], source: "Boss#{x}" } duration 2.5 window 1,3\n2 "Prediction" #Ability { id: "DISABLED" }',
    );
    expect(result.diagnostics).toEqual([]);
    expect(result.rows[1]).toMatchObject({
      kind: "event",
      name: "Hidden#name",
      atMs: 1000,
      visible: false,
      durationMs: 2500,
      beforeMs: 1000,
      afterMs: 3000,
      signal: { fields: { id: ["A", "B"], source: ["Boss#{x}"] } },
    });
    expect(result.rows[2]).toMatchObject({ kind: "event", signal: undefined });
  });

  it("interprets shorthand windows as total width, not half-width", () => {
    expect(parse('1 "Hit" Ability { id: "A" } window 5').rows[0]).toMatchObject({
      beforeMs: 2500,
      afterMs: 2500,
    });
    expect(parse('1 "Hit" Ability { id: "A" } window 0.1').diagnostics[0]?.reason).toContain(
      "half-widths",
    );
  });

  it.each([
    ['1.01 "Hit"', "tenths"],
    ['1 "Hit" sync /.*legacy.*/', "legacy sync"],
    ['1 "Hit" Ability { id: "A", id: "B" }', "Duplicate object"],
    ['1 "Hit" Ability { id: }', "Expression expected"],
    ['1 "Hit" duration 1 duration 2', "Duplicate timeline command"],
    ['1 "Hit" window 1,2', "require a sync object"],
    ['1 "Hit" forcejump 0', "require a sync object"],
    ['1 "Hit" Ability { id: "A"', "Unterminated sync object"],
    ["unknown command", "tenths"],
  ])("documents the unsupported input %s", (text, reason) => {
    const result = parse(`${text}\n2 "Kept"`);
    expect(result.diagnostics[0]).toMatchObject({ path: sourcePath, line: 1 });
    expect(result.diagnostics[0]?.reason).toContain(reason);
    expect(result.diagnostics[0]?.implementation).toContain("canonical signal");
    expect(result.rows).toHaveLength(1);
  });

  it("emits no playable document after even one unsupported active line", () => {
    expect(() => convert(`${source}\nunknown command`)).toThrow("Implementation:");
  });
});

describe("generic control-flow lowering", () => {
  it("infers only unique explicit combat/reset lifecycle signals", () => {
    const inferred = lowerTimeline(parse(source), { title: "Automatic" });
    expect(inferred.diagnostics).toEqual([]);
    expect(inferred.timeline).toMatchObject({ start: { id: "sync-0" }, wipe: { id: "reset-0" } });
    const ambiguous = parse(`hideall "First"
hideall "Second"
0 "First" InCombat { inGameCombat: "1" } window 0,1
0 "Second" InCombat { inGameCombat: "1" } window 0,1
2 "Hit"`);
    expect(lowerTimeline(ambiguous, { title: "Ambiguous" }).timeline).toBeUndefined();
    expect(lowerTimeline(ambiguous, { title: "Selected", start: "first-0" }).diagnostics).toEqual(
      [],
    );
  });

  it("rejects order-dependent translated labels before producing generated artifacts", () => {
    const localized = {
      path: "localized.ts",
      source:
        "const t = { triggers: [], timelineReplace: [{ locale: 'ko', replaceText: { 'Opening': '새 Head', 'Head': '머리' } }] };",
    };
    expect(() => convertTimeline({ path: sourcePath, source }, localized, options)).toThrow(
      "Conflicting timeline translations in ko",
    );
  });
  it("translates names used only by the wipe signal and resets from either log locale", () => {
    const generated = convertTimeline(
        {
          path: sourcePath,
          source: `hideall "--Reset--"
hideall "--sync--"
0 "--Reset--" Ability { id: "RESET", source: "Reset Boss" } window 0,100000 jump 0
0 "--sync--" InCombat { inGameCombat: "1" } window 0,1
1 "Opening" Ability { id: "OPEN" }`,
        },
        {
          path: "localized.ts",
          source: `const t = { triggers: [], timelineReplace: [{ locale: 'ko', replaceSync: { 'Reset Boss': '초기화 보스' } }] };`,
        },
        options,
      ),
      catalogs = [content.readCatalog(generated.english), content.readCatalog(generated.korean)],
      document = timelineDocument.read(resolveTimelineTranslations(generated.kdl, catalogs));
    expect(catalogs[1]?.names["Reset Boss"]).toBe("초기화 보스");
    for (const bossName of ["Reset Boss", "초기화 보스"]) {
      const started = advance(timelineRuntime.create(document), 0, [
          { kind: "InCombat", fields: { inGameCombat: "1" } },
        ]),
        wiped = advance(started, 1000, [
          { kind: "Ability", fields: { id: "RESET", source: bossName } },
        ]);
      expect(wiped.running).toBe(false);
      expect(wiped.cleared).toBe(true);
    }
  });

  it("uses compact scalar conditions and omits default windows without changing parsed bounds", () => {
    const generated = convert(),
      parsed = timelineDocument.read(generated.kdl);
    expect(generated.kdl).toContain('start "InCombat" inGameCombat="1"');
    expect(generated.kdl).toContain('wipe "ActorControl" command="4000000F"');
    expect(generated.kdl).toContain('enter "InCombat" inGameCombat="1"');
    expect(generated.kdl).not.toContain("before=2.5 after=2.5");
    expect(generated.kdl).toContain('sync "InCombat" before=0.0 after=1.0');
    expect(generated.kdl).toContain('sync "Ability" id="OPEN"');
    expect(parsed.phases[0]?.loops[0]?.events[0]?.syncs[0]).toMatchObject({
      beforeMs: 2500,
      afterMs: 2500,
    });
  });

  it("lowers a reviewed terminal loop using a quiet seam before its complete head window", () => {
    const lowered = lowerTimeline(parse(source), options);
    expect(lowered.diagnostics).toEqual([]);
    expect(lowered.timeline?.loop).toMatchObject({
      startMs: 7400,
      everyMs: 10_000,
      head: { id: "head-100" },
      terminal: { id: "head-200" },
    });
    expect(lowered.timeline?.opening.map(({ id }) => id)).toEqual(["sync-0", "opening-10"]);
    expect(convert().kdl).toContain('loop "cycle" start=7.4 every=10.0');
  });

  it.each([
    [source.replace('forcejump "repeat"', 'jump "repeat"'), "terminal forced backward jump"],
    [source.replace('forcejump "repeat"', 'forcejump "missing"'), "terminal forced backward jump"],
    [source.replace('14 "Follow"', '19.5 "Follow"'), "quiet iteration seam"],
    [source.replace("window 1,1", "duration 4 window 1,1"), "quiet iteration seam"],
    [source.replace('20 "Head"', '20 "Different"'), "equivalent destination"],
    [
      source.replace('10 label "repeat"', '9 label "repeat"\n10 label "repeat"'),
      "equivalent destination",
    ],
  ])("rejects unsupported flow instead of clipping it: %s", (text, reason) => {
    const result = lowerTimeline(parse(text), options);
    expect(result.timeline).toBeUndefined();
    expect(result.diagnostics[0]?.reason).toContain(reason);
    expect(result.diagnostics[0]?.implementation.length).toBeGreaterThan(0);
  });

  it("supports a different encounter without loops through the same converter", () => {
    const straight =
        'hideall "Start"\n0 "Start" InCombat { inGameCombat: "1" } window 0,1\n2 "Other hit" Ability { id: "A[12]", source: "Another" }',
      result = convertTimeline({ path: "other.txt", source: straight }, triggerSource, {
        title: "Other",
        start: "start-0",
      });
    expect(result.kdl).not.toContain("loop ");
    expect(result.kdl).toContain('regex "id" "A[12]"');
    expect(timelineDocument.read(result.kdl).phases[0]?.events).toHaveLength(2);
  });

  it("rejects unavailable canonical fields with an implementation method", () => {
    expect(() =>
      convert(source.replace('id: "OPEN"', 'id: "OPEN", inventedField: "value"')),
    ).toThrow("Implement the canonical parser/producer fields");
  });
});

describe("converted loop execution", () => {
  it.each(["10", "100000"])(
    "preserves reset intent beyond the artificial source window %s",
    (window) => {
      const text = `hideall "--Reset--"\nhideall "--sync--"\n0 "--Reset--" ActorControl { command: "4000000F" } window 0,${window} jump 0\n0 "--sync--" InCombat { inGameCombat: "1" } window 0,1\n1 "Hit"`,
        document = timelineDocument.read(convert(text).kdl),
        active = advance(timelineRuntime.create(document), 0, [
          { kind: "InCombat", fields: { inGameCombat: "1" } },
        ]),
        wiped = advance(active, 100_000_001, [
          { kind: "ActorControl", fields: { command: "4000000F" } },
        ]);
      expect(wiped.running).toBe(false);
      expect(wiped.clocks).toEqual([]);
    },
  );

  it("predicts repeated heads and follow-ups without terminal duplicates on sparse ticks", () => {
    const frame = advance(start(), 34_000),
      heads = frame.cues.filter(({ eventId }) => eventId === "fight/main/loop/cycle/head-100");
    expect(heads.map(({ dueMs }) => dueMs)).toEqual([10_000, 20_000, 30_000]);
    expect(new Set(heads.map(({ occurrenceId }) => occurrenceId)).size).toBe(3);
    expect(
      frame.cues
        .filter(({ eventId }) => eventId === "fight/main/loop/cycle/follow-140")
        .map(({ dueMs }) => dueMs),
    ).toEqual([14_000, 24_000, 34_000]);
    expect(frame.diagnostics).toEqual([]);
  });

  it.each([
    [17_500, 21_500],
    [22_499, 26_499],
    [22_500, 24_000],
    [17_400, 24_000],
    [22_600, 24_000],
  ])("handles the repeat sync window at %i", (atMs, expectedFollow) => {
    const corrected = advance(start(), atMs, [
        { kind: "Ability", fields: { id: "HEAD", source: "Boss" } },
      ]),
      next = advance(corrected, 27_000),
      follows = corrected.cues
        .concat(next.cues)
        .filter(({ eventId }) => eventId === "fight/main/loop/cycle/follow-140");
    expect(follows.at(-1)?.dueMs).toBe(expectedFollow);
    expect(corrected.diagnostics).toEqual([]);
    expect(next.diagnostics).toEqual([]);
  });

  it("clears every clock on wipe and waits for a fresh start", () => {
    const wiped = advance(start(), 15_000, [
        { kind: "ActorControl", fields: { command: "4000000F" } },
      ]),
      idle = advance(wiped, 40_000),
      restarted = advance(idle, 41_000, [{ kind: "InCombat", fields: { inGameCombat: "1" } }]);
    expect(wiped.running).toBe(false);
    expect(idle.cues).toEqual([]);
    expect(
      advance(restarted, 51_000)
        .cues.filter(({ eventId }) => eventId === "fight/main/loop/cycle/head-100")
        .map(({ dueMs }) => dueMs),
    ).toEqual([51_000]);
  });
});
