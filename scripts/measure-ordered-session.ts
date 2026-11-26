import { ok, strictEqual } from "node:assert";
import { readFileSync } from "node:fs";
import { cpuUsage, memoryUsage } from "node:process";
import { parseArgs } from "node:util";

import { compileContent } from "$src/compiler/compile-content";
import type { EncounterDefinition } from "$src/content/authoring";
import { compileEncounter } from "$src/content/compile-encounter";
import { encounter as prepareSummerford } from "$src/content/encounters/00-misc/summerford-test/encounter";
import { encounter as prepareR1n } from "$src/content/encounters/07-dt/raids/r1n/encounter";
import { readGlobalCatalogs } from "$src/content/global/messages";
import type { EncounterRegistration } from "$src/content/registration";
import { readCatalogs } from "$src/engine/content-catalog";
import { router as encounterRouter } from "$src/engine/encounter-router";
import type { z } from "zod";

type State = ReturnType<typeof encounterRouter.create>;
type Step = { at: number; input: (state: State) => Record<string, z.output<z.ZodJSONSchema>> };
type Scenario = {
  name: string;
  registration: EncounterRegistration;
  steps: readonly Step[];
  cycleMs: number;
  cycles: number;
  alertsPerCycle: number;
};

const { positionals } = parseArgs({ allowPositionals: true });
const [capturePath] = positionals;
if (positionals.length > 1) {
  throw new Error("Usage: bun scripts/measure-ordered-session.ts [capture-path]");
}

const sourceId = "measure-ordered-session",
  read = (directory: string, file: string) =>
    readFileSync(
      new URL(`../src/content/encounters/${directory}/${file}`, import.meta.url),
      "utf8",
    ),
  log = (at: number, text: string): Step => ({
    at,
    input: () => ({ kind: "log", imported: false, line: `[12:00:00.000] ${text}` }),
  }),
  echo = (at: number, text: string) => log(at, `ChatLog 00:0038::${text}`),
  tick = (at: number): Step => ({ at, input: () => ({ kind: "tick" }) }),
  reset = (at: number): Step => ({ at, input: () => ({ kind: "reset" }) }),
  captured =
    capturePath === undefined ? [] : readFileSync(capturePath, "utf8").trim().split(/\r?\n/u),
  summerfordDirectory = "00-misc/summerford-test",
  r1nDirectory = "07-dt/raids/r1n",
  assets = (dir: string) =>
    compileContent(
      readCatalogs({ en: read(dir, "en.toml"), ko: read(dir, "ko.toml") }),
      readGlobalCatalogs(),
      read(dir, "timeline.kdl"),
    ),
  summerford = prepareSummerford(assets(summerfordDirectory)),
  r1n = prepareR1n(assets(r1nDirectory));

const queryScenario = (count: number): Scenario => {
  const actorIds = Array.from({ length: count }, (_, index) =>
      (index + 1).toString(16).toUpperCase().padStart(8, "0"),
    ),
    registration = compileEncounter(
      {
        id: "measure-positions",
        zoneId: "123",
        triggers: [
          {
            id: "query",
            eventKind: "gameLog",
            match: { code: "0038", text: "query" },
            request: () => ({ actorIds, maxAgeMs: 100, timeoutMs: 1000 }),
            alert: { messageKey: "positions" },
            resolve: ({ query }) => {
              strictEqual(query?.kind, "positions");
              return { count: query.positions.length };
            },
          },
        ],
      } satisfies EncounterDefinition,
      undefined,
      {
        en: '[messages]\npositions="{{count}} actors"',
        ko: '[messages]\npositions="{{count}} actors"',
      },
    );
  return {
    name: `positions-${count}`,
    registration,
    cycleMs: 1000,
    cycles: count === 629 ? 300 : 1000,
    alertsPerCycle: 1,
    steps: [
      log(0, "Territory 01:123:Query"),
      echo(1, "query"),
      {
        at: 2,
        input: (state) => {
          const request = state.session.positionRequests[0];
          ok(request, "The previous input must issue a real owned query");
          return {
            kind: "positionQueryResult",
            requestId: request.requestId,
            result: {
              kind: "positions",
              positions: actorIds.map((actorId, index) => ({
                actorId,
                sampledAtMs: state.session.elapsedMs + 1,
                x: index % 32,
                y: Math.floor(index / 32),
                health: { current: 50, maximum: 100 },
              })),
            },
          };
        },
      },
      reset(3),
    ],
  };
};

const scenarios: Scenario[] = [
  {
    name: "summerford",
    registration: summerford,
    cycleMs: 17000,
    cycles: 5000,
    alertsPerCycle: 1,
    // Preserve the captured-log comparison; control timing is synthetic.
    steps: [
      log(0, "Territory 01:86:Summerford"),
      echo(1, "testNetRegexTimeline"),
      log(500, "ChatLog 00:001D::You poke the striking dummy."),
      echo(2001, "sf sync"),
      echo(3500, "sf left"),
      ...captured.map((line) => ({
        at: 4000,
        input: () => ({ kind: "log", imported: false, line }),
      })),
      echo(6500, "sf merge"),
      echo(9500, "sf cycle"),
      echo(14000, "sf exit"),
      echo(16000, "sf finish"),
    ],
  },
  {
    name: "r1n",
    registration: r1n,
    cycleMs: 20000,
    cycles: 1000,
    alertsPerCycle: 3,
    steps: [
      log(0, "Territory 01:4C9:Black Cat"),
      log(1, "260 104:0:1:0:1"),
      log(2, "ChangePrimaryPlayer 02:10FF0001:Player"),
      log(10, "271 10F:40000001:0:00:00:95:105:0"),
      log(20, "StartsCasting 14:40000001:Black Cat:996B:Mouser:E0000000::1.50:0:0:0:0"),
      tick(220),
      log(300, "StartsCasting 14:40000001:Black Cat:9309:Paw:E0000000::1.50:0:0:0:0"),
      log(400, "StartsCasting 14:40000001:Black Cat:9340:Scratch:E0000000::1.50:0:0:0:0"),
      tick(17000),
      reset(19000),
    ],
  },
  queryScenario(48),
  queryScenario(629),
];

const run = (scenario: Scenario, cycles: number, latencies?: Float64Array) => {
  const { registration } = scenario;
  let state = encounterRouter.create(
    [{ id: registration.id, encounter: registration.encounter, zoneIds: registration.zoneIds }],
    sourceId,
  );
  let sequence = 0,
    alerts = 0,
    peakPendingAlerts = 0,
    peakRuleTasks = 0,
    peakPositionRequests = 0;
  for (let repeat = 0; repeat < cycles; repeat += 1) {
    for (const step of scenario.steps) {
      const input = {
          ...step.input(state),
          elapsedMs: repeat * scenario.cycleMs + step.at,
          sequence,
          sourceId,
        },
        start = performance.now(),
        frame = encounterRouter.step(state, input),
        elapsed = performance.now() - start;
      if (latencies !== undefined) {
        latencies[sequence] = elapsed;
      }
      state = frame.state;
      sequence += 1;
      const current = state.session;
      strictEqual(current.contentFailures.length, 0, "Measured content must not fail silently");
      alerts += current.alerts.length;
      peakPendingAlerts = Math.max(peakPendingAlerts, current.pending.length);
      peakRuleTasks = Math.max(peakRuleTasks, current.logRuleTasks.length);
      peakPositionRequests = Math.max(peakPositionRequests, current.positionRequests.length);
    }
  }
  ok(alerts >= cycles * scenario.alertsPerCycle, "Every cycle must exercise its expected output");
  strictEqual(state.session.logRuleTasks.length, 0, "A closed cycle must not retain pending work");
  strictEqual(
    state.session.structured?.frame.scopes.length ?? 0,
    0,
    "A closed cycle must not retain timeline scopes",
  );
  return { records: sequence, alerts, peakPendingAlerts, peakRuleTasks, peakPositionRequests };
};

const measure = (scenario: Scenario) => {
  run(scenario, 50);
  const latencies = new Float64Array(scenario.cycles * scenario.steps.length);
  globalThis.gc?.();
  const before = memoryUsage(),
    cpuBefore = cpuUsage(),
    start = performance.now(),
    counters = run(scenario, scenario.cycles, latencies),
    wallMs = performance.now() - start,
    cpu = cpuUsage(cpuBefore);
  globalThis.gc?.();
  const after = memoryUsage();
  latencies.sort();
  return {
    scenario: scenario.name,
    runtime: process.versions.bun === undefined ? process.version : `Bun ${process.versions.bun}`,
    input:
      scenario.name === "summerford" && captured.length > 0
        ? "synthetic controls and captured logs"
        : "synthetic ordered replay",
    ...counters,
    wallMs: Math.round(wallMs),
    cpuMs: Math.round((cpu.user + cpu.system) / 1000),
    recordsPerSecond: Math.round((counters.records / wallMs) * 1000),
    stepP50Us: Math.round((latencies[Math.ceil(latencies.length * 0.5) - 1] ?? 0) * 1000),
    stepP95Us: Math.round((latencies[Math.ceil(latencies.length * 0.95) - 1] ?? 0) * 1000),
    stepMaxUs: Math.round((latencies.at(-1) ?? 0) * 1000),
    heapDeltaBytes: after.heapUsed - before.heapUsed,
    rssDeltaBytes: after.rss - before.rss,
    gcAvailable: globalThis.gc !== undefined,
    capturedRecordsPerCycle: scenario.name === "summerford" ? captured.length : 0,
  };
};

// Report separately; host I/O, rendering and real reply latency are outside this run.
for (const scenario of scenarios) {
  process.stdout.write(`${JSON.stringify(measure(scenario))}\n`);
}
