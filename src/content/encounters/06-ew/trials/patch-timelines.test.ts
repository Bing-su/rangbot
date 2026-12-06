import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import asuraSource from "$project/tests/fixtures/cactbot/asura.txt?raw";
import barbaricciaSource from "$project/tests/fixtures/cactbot/barbariccia.txt?raw";
import golbezSource from "$project/tests/fixtures/cactbot/golbez.txt?raw";
import rubicanteSource from "$project/tests/fixtures/cactbot/rubicante.txt?raw";
import zeromusSource from "$project/tests/fixtures/cactbot/zeromus.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import asuraKdl from "./asura/timeline.kdl?raw";
import barbaricciaKdl from "./barbariccia/timeline.kdl?raw";
import golbezKdl from "./golbez/timeline.kdl?raw";
import rubicanteKdl from "./rubicante/timeline.kdl?raw";
import zeromusKdl from "./zeromus/timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

type Range = {
  id: string;
  originMs: number;
  endMs?: number;
  controlTimesMs?: number[];
};

const ranges: {
  name: string;
  kdl: string;
  source: string;
  steps: Range[];
}[] = [
  {
    name: "Barbariccia",
    kdl: barbaricciaKdl,
    source: barbaricciaSource,
    steps: [
      { id: "fight/opening", originMs: 0, endMs: 219500 },
      { id: "fight/curling-iron", originMs: 219500, endMs: 317800, controlTimesMs: [219500] },
      { id: "fight/rotation", originMs: 317800, controlTimesMs: [317800, 712700] },
    ],
  },
  {
    name: "Rubicante",
    kdl: rubicanteKdl,
    source: rubicanteSource,
    steps: [
      { id: "opening/purgation", originMs: 0, endMs: 1000000 },
      { id: "intermission/adds", originMs: 1000000, endMs: 1986400, controlTimesMs: [1000000] },
      { id: "final/blazing-rapture", originMs: 1986400, endMs: 2114500, controlTimesMs: [1986400] },
      { id: "final/rotation", originMs: 2114500, controlTimesMs: [2114500, 2319300] },
    ],
  },
  {
    name: "Golbez",
    kdl: golbezKdl,
    source: golbezSource,
    steps: [
      { id: "fight/opening", originMs: 0, endMs: 340100 },
      { id: "fight/rotation", originMs: 340100, controlTimesMs: [340100, 522000] },
    ],
  },
  {
    name: "Zeromus",
    kdl: zeromusKdl,
    source: zeromusSource,
    steps: [
      { id: "opening/nox", originMs: 0, endMs: 335100 },
      { id: "opening/rotation", originMs: 335100, endMs: 460900, controlTimesMs: [335100] },
      { id: "final/rend-the-rift", originMs: 1000000, endMs: 1023300, controlTimesMs: [1000000] },
      { id: "final/nostalgia", originMs: 1023300, endMs: 1082100, controlTimesMs: [1023300] },
    ],
  },
  {
    name: "Asura",
    kdl: asuraKdl,
    source: asuraSource,
    steps: [
      { id: "fight/opening", originMs: 0, endMs: 238400 },
      { id: "fight/rotation", originMs: 238400, controlTimesMs: [238400, 461900] },
    ],
  },
];

it.each(ranges)(
  "preserves $name source rows on the corresponding step clock",
  ({ name, kdl, source, steps }) => {
    const document = timelineDocument.read(kdl);
    const parsed = parseTimeline({ path: name, source });
    expect(parsed.diagnostics).toEqual([]);
    expect(document.phases.map(({ id }) => id)).toEqual(steps.map(({ id }) => id));
    const events = parsed.rows
      .filter((row) => row.kind === "event")
      .filter((row) => row.jump?.target !== 0);
    for (const { id, originMs, endMs, controlTimesMs } of steps) {
      const step = document.phases.find((phase) => phase.id === id);
      if (step === undefined) {
        throw new Error("Missing expected step " + id);
      }
      const rows = events.filter(
        ({ atMs }) => atMs >= originMs && (endMs === undefined || atMs < endMs),
      );
      scheduleMatches(
        rows.flatMap((row) =>
          controlTimesMs?.includes(row.atMs) === true ? [{ ...row, signal: undefined }] : [row],
        ),
        step,
        originMs,
      );
    }
  },
);

const combat = { inGameCombat: "1", isGameEntering: "1" };
const rows = (frame: ReturnType<typeof timelineRuntime.create>, horizonMs: number) =>
  timelineRuntime.project(frame, { horizonMs, maxRows: 20 }).rows;

it("uses observed Trample to repeat Barbariccia once without taking earlier Trample as a repeat", () => {
  const document = timelineDocument.read(barbaricciaKdl);
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  const trample = { id: "75DA", source: "Barbariccia" };
  const first = advance(pull, 317800, "Ability", trample);
  const middle = advance(first, 515100, "Ability", trample);
  expect(middle.serial).toBe(first.serial);
  const repeat = advance(middle, 714000, "Ability", trample);
  expect(repeat.serial).toBeGreaterThan(middle.serial);
  expect(rows(repeat, 260)).toContainEqual(
    expect.objectContaining({
      eventId: "fight/rotation/bold-boulder-3179",
      remainingMs: 100,
    }),
  );
});

it("aligns Rubicante to Blazing Rapture and repeats Total Immolation at the same rotation", () => {
  const document = timelineDocument.read(rubicanteKdl);
  const rapture = advance(timelineRuntime.create(document), 100, "StartsUsing", {
    id: "7CD2",
    source: "Rubicante",
  });
  expect(rows(rapture, 14000)).toContainEqual(
    expect.objectContaining({
      eventId: "final/blazing-rapture/blazing-rapture-20000",
      remainingMs: 13600,
    }),
  );
  const first = advance(rapture, 128200, "Ability", { id: "7CE5", source: "Rubicante" });
  const missing = advance(first, 333100);
  expect(missing.serial).toBe(first.serial);
  const repeat = advance(first, 334000, "Ability", { id: "7CE5", source: "Rubicante" });
  expect(rows(repeat, 17000)).toContainEqual(
    expect.objectContaining({
      eventId: "final/rotation/hope-abandon-ye-21297",
      remainingMs: 15200,
    }),
  );
});

it("uses observed Binding Cold to realign Golbez and waits on cold start without a unique signal", () => {
  const document = timelineDocument.read(golbezKdl);
  const initial = timelineRuntime.create(document);
  const binding = { id: "84B2", source: "Golbez" };
  expect(advance(initial, 100, "Ability", binding).running).toBe(false);
  const pull = advance(initial, 0, "InCombat", combat);
  const rotation = advance(pull, 340100, "Ability", binding);
  const repeat = advance(rotation, 525000, "Ability", binding);
  expect(rows(repeat, 14000)).toContainEqual(
    expect.objectContaining({
      eventId: "fight/rotation/azdaja-s-shadow-3523",
      remainingMs: 12200,
    }),
  );
});

it("corrects Rubicante's opening from Inferno only with an established opening clock", () => {
  const document = timelineDocument.read(rubicanteKdl);
  const idle = timelineRuntime.create(document);
  const inferno = { id: "7CEA", source: "Rubicante" };
  expect(advance(idle, 1000, "StartsUsing", inferno).running).toBe(false);

  const pull = advance(idle, 0, "InCombat", combat);
  const corrected = advance(pull, 9000, "StartsUsing", inferno);
  expect(rows(corrected, 6000)).toContainEqual(
    expect.objectContaining({
      eventId: "opening/purgation/inferno-120",
      remainingMs: 5000,
    }),
  );
});

it("forces Zeromus's repeats and allows early Rend the Rift to interrupt phase one", () => {
  const document = timelineDocument.read(zeromusKdl);
  const pull = advance(timelineRuntime.create(document), 0, "InCombat", combat);
  const rotation = advance(pull, 335100);
  const oldStep = advance(rotation, 460900);
  expect(oldStep.serial).toBeGreaterThan(rotation.serial);
  const rend = advance(oldStep, 490000, "StartsUsing", { id: "8B19", source: "Zeromus" });
  expect(rows(rend, 7000)).toContainEqual(
    expect.objectContaining({
      eventId: "final/rend-the-rift/rend-the-rift-10060",
      remainingMs: 6000,
    }),
  );
  const nostalgia = advance(rend, 513300);
  const repeat = advance(nostalgia, 572100);
  expect(repeat.serial).toBeGreaterThan(nostalgia.serial);
  expect(rows(repeat, 1000)).toContainEqual(
    expect.objectContaining({
      eventId: "final/nostalgia/bury-1-10241",
      remainingMs: 800,
    }),
  );
});

it("forces Divine Awakening on the Asura rotation but does not use it as a cold-start anchor", () => {
  const document = timelineDocument.read(asuraKdl);
  const initial = timelineRuntime.create(document);
  expect(advance(initial, 50, "Ability", { id: "8C7F", source: "Asura" }).running).toBe(false);
  const pull = advance(initial, 0, "InCombat", combat);
  const rotation = advance(pull, 238400);
  const repeat = advance(rotation, 461900);
  expect(repeat.serial).toBeGreaterThan(rotation.serial);
  expect(rows(repeat, 10000)).toContainEqual(
    expect.objectContaining({
      eventId: "fight/rotation/iconography-pedestal-purge-wheel-of-deincarnation-bladewise-1-2481",
      remainingMs: 9700,
    }),
  );
});
