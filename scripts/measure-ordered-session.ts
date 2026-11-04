import { readFileSync } from "node:fs";
import { cpuUsage, memoryUsage } from "node:process";

import { compileEncounter } from "$src/content/compile-encounter";
import { encounter as definition } from "$src/content/encounters/00-misc/summerford-test/encounter";
import { inputAdapter } from "$src/engine/input/input-adapter";

const sourceId = "measure-ordered-session",
  directory = new URL("../src/content/encounters/00-misc/summerford-test/", import.meta.url),
  read = (file: string) => readFileSync(new URL(file, directory), "utf8"),
  { encounter } = compileEncounter(definition, read("timeline.kdl"), {
    en: read("en.toml"),
    ko: read("ko.toml"),
  }),
  log = (at: number, text: string) => ({ at, line: `[12:00:00.000] ${text}` }),
  echo = (at: number, text: string) => log(at, `ChatLog 00:0038::${text}`),
  capturePath = process.argv[2],
  captured =
    capturePath === undefined ? [] : readFileSync(capturePath, "utf8").trim().split(/\r?\n/u),
  // Compress captured record timing for throughput. Summerford commands are synthetic.
  cycle = [
    log(0, "Territory 01:86:Summerford"),
    echo(1, "testNetRegexTimeline"),
    log(500, "ChatLog 00:001D::You poke the striking dummy."),
    echo(2001, "sf sync"),
    echo(3500, "sf left"),
    ...captured.map((line) => ({ at: 4000, line })),
    echo(6500, "sf merge"),
    echo(9500, "sf cycle"),
    echo(14000, "sf exit"),
    echo(16000, "sf finish"),
  ],
  run = (cycles: number) => {
    let state = inputAdapter.create(encounter, sourceId);
    let sequence = 0;
    let alerts = 0;
    let peakPendingAlerts = 0;
    let peakRuleTasks = 0;
    for (let repeat = 0; repeat < cycles; repeat += 1) {
      for (const { at, line } of cycle) {
        const frame = inputAdapter.step(state, {
          elapsedMs: repeat * 17000 + at,
          imported: false,
          kind: "log",
          line,
          sequence,
          sourceId,
        });
        state = frame.state;
        sequence += 1;
        const { session } = state;
        alerts += session.alerts.length;
        peakPendingAlerts = Math.max(peakPendingAlerts, session.pending.length);
        peakRuleTasks = Math.max(peakRuleTasks, session.logRuleTasks.length);
      }
    }
    if (alerts === 0 || state.session.structured?.frame.scopes.length !== 0) {
      throw new Error("Benchmark did not exercise and close the Summerford fight.");
    }
    return { alerts, records: sequence, peakPendingAlerts, peakRuleTasks };
  };

run(500);
globalThis.gc?.();
const heapBefore = memoryUsage().heapUsed,
  rssBefore = memoryUsage().rss,
  cpuBefore = cpuUsage(),
  start = performance.now(),
  counters = run(5000),
  wallMs = performance.now() - start,
  cpu = cpuUsage(cpuBefore);
globalThis.gc?.();
const memoryAfter = memoryUsage();
process.stdout.write(
  `${JSON.stringify({
    ...counters,
    capturedRecordsPerCycle: captured.length,
    wallMs: Math.round(wallMs),
    cpuMs: Math.round((cpu.user + cpu.system) / 1000),
    heapDeltaBytes: memoryAfter.heapUsed - heapBefore,
    rssDeltaBytes: memoryAfter.rss - rssBefore,
  })}\n`,
);
