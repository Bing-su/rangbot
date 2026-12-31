import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

// oxlint-disable-next-line import/no-relative-parent-imports -- Use the same test comparator outside Vite.
import { firstDifference } from "../../../tests/rescript/encounters/EngineComparison.res.js";
import { compile, runner } from "./kernel.mjs";
import { expected, observed, plans } from "./pilots.mjs";
import { stores } from "./stores.mjs";
const pilots = JSON.parse(readFileSync(".cache/engine-pilots.json", "utf8")).map(
  ({ name, frames }) => ({
    name,
    plan: plans[name],
    inputs: frames.map(({ ms, sequence, kind, zone, event }) => ({
      ms,
      sequence,
      kind,
      zone,
      event,
    })),
    expected: frames.map((f) => ({ sequence: f.sequence, elapsedMs: f.ms, facts: expected(f) })),
  }),
);

function verify(create, pilot) {
  const run = runner(create, pilot.plan);
  let prior;
  const actual = pilot.inputs.map((input) => {
    const parent = prior;
    prior = run.step(input);
    if (parent) {
      const branch = runner(create, pilot.plan, parent);
      branch.step(input);
      assert.deepEqual(observed(branch), observed(run));
    }
    return { sequence: input.sequence, elapsedMs: input.ms, facts: observed(run) };
  });
  assert.deepEqual(firstDifference(pilot.name, pilot.expected, actual), undefined);
}
for (const create of Object.values(stores)) {
  for (const pilot of pilots) {
    verify(create, pilot);
  }
}

const input = (sequence, ms, kind, event) => ({ sequence, ms, kind, event, zone: "test" });
const observation = (sequence, ms, kind, id) => input(sequence, ms, "log", { kind, id });
const tick = (sequence, ms) => input(sequence, ms, "tick");
const any = () => true;

const instance = (e) => e.id;
function keyed(initial) {
  return compile([
    {
      id: "group",
      initial,
      rules: [
        {
          kind: "read",
          instance,
          matches: any,
          run: ({ local }) => ({ alerts: [{ messageKey: "value", values: { local } }] }),
        },
        {
          kind: "add",
          instance,
          matches: any,
          run: ({ local }) => ({ value: local + 1, after: 50 }),
          deliver: () => ({ value: 0 }),
        },
        { kind: "close", instance, matches: any, close: true },
        { kind: "clear", instance, matches: any, run: () => ({ value: undefined }) },
      ],
    },
  ]);
}
function checkOwnership(create) {
  let starts = 0;
  const plan = keyed(() => {
    starts += 1;
    return 0;
  });
  const run = runner(create, plan);
  assert.equal(starts, 0);
  const first = run.step(observation(1, 0, "add", "x"));
  run.step(observation(2, 1, "add", "y"));
  run.step(observation(3, 50, "read", "x"));
  assert.equal(run.outputs()[0].values.local, 1);
  assert.equal(starts, 2);
  run.step(tick(4, 50));
  assert.equal(run.read("group", "x"), 0);
  assert.equal(run.read("group", "y"), 1);
  run.step(tick(5, 100));
  assert.equal(run.read("group", "y"), 0);
  const fork = runner(create, plan, first);
  fork.step(observation(2, 10, "clear", "x"));
  fork.step(observation(3, 11, "read", "x"));
  assert.equal(fork.outputs()[0].values.local, undefined);
  assert.equal(starts, 2);
  assert.equal(runner(create, plan, first).read("group", "x"), 1);
}
function checkRecord(create) {
  const ordinary = runner(
    create,
    compile([
      {
        id: "raw",
        rules: [
          {
            kind: "bad",
            matches: any,
            run: () => ({ value: true, alerts: [{ messageKey: "reject" }] }),
          },
        ],
      },
    ]),
  );
  assert.throws(() => ordinary.step(observation(1, 0, "bad", "x")), /invalid_type/);
  assert.deepEqual(ordinary.outputs(), []);
}
function checkChangedPosition(create, pilot, beforeLast, lastLock) {
  const right = runner(create, pilot.plan, beforeLast);

  const moved = {
    ...lastLock,
    event: { kind: "ActorSetPos", id: lastLock.event.sourceId, x: 100, y: 120 },
  };
  right.step(moved);
  const next = { ...lastLock, sequence: lastLock.sequence + 1, ms: lastLock.ms + 1 };
  right.step(next);
  const fresh = runner(create, pilot.plan);
  for (const event of [...pilot.inputs.slice(0, pilot.inputs.indexOf(lastLock)), moved, next]) {
    fresh.step(event);
  }
  assert.deepEqual(right.read("assignment"), fresh.read("assignment"));
  assert.equal(right.read("assignment").plan, null);
  return moved;
}
function checkBranches(create) {
  const pilot = pilots.find((p) => p.name === "idyllic");
  const parent = runner(create, pilot.plan);
  const frames = pilot.inputs.map((i) => parent.step(i));
  const last = pilot.inputs.findLastIndex((i) => i.event?.kind === "Tether");
  const beforeLast = frames[last - 1];
  const lastLock = pilot.inputs[last];
  const left = runner(create, pilot.plan, beforeLast);
  left.step(lastLock);
  const moved = checkChangedPosition(create, pilot, beforeLast, lastLock);
  assert.deepEqual(left.read("assignment").plan, pilot.expected.at(-1).facts.plan);
  assert.equal(
    runner(create, pilot.plan, beforeLast).read("assignment").collection.locks.length,
    7,
  );
  const complete = runner(create, pilot.plan, frames.at(-1));
  const end = pilot.inputs.at(-1);
  complete.step({ ...moved, sequence: end.sequence + 1, ms: end.ms + 1000 });
  assert.deepEqual(complete.read("assignment").plan, pilot.expected.at(-1).facts.plan);
}
function checkCounter(create) {
  const repeat = pilots.find((p) => p.name === "stakes");
  const start = runner(create, repeat.plan);
  start.step(repeat.inputs[0]);
  const prefix = start.step(repeat.inputs[1]);
  for (const [ms, count] of [
    [11000, 2],
    [21001, 1],
  ]) {
    const branch = runner(create, repeat.plan, prefix);
    const cast = { ...repeat.inputs[2], ms };
    branch.step(cast);
    const replay = runner(create, repeat.plan);
    for (const event of [...repeat.inputs.slice(0, 2), cast]) {
      replay.step(event);
    }
    assert.deepEqual(observed(branch), observed(replay));
    assert.equal(branch.read("count"), count);
  }
  assert.equal(start.read("count"), 1);
}
for (const create of Object.values(stores)) {
  checkOwnership(create);
  checkRecord(create);
  checkCounter(create);
  checkBranches(create);
}

function pressure(size, close = false) {
  const steps = Array.from({ length: size }, (_, i) => observation(i + 1, 0, "add", String(i)));
  if (close) {
    for (let i = 0; i < size; i += 2) {
      steps.push(observation(steps.length + 1, 1, "close", String(i)));
    }
  }
  steps.push(tick(steps.length + 1, 50));
  return { plan: keyed(() => 0), inputs: steps };
}
function exercise(create, cases, branch) {
  let outputs = 0;
  for (const { plan, inputs } of cases) {
    const session = runner(create, plan);
    const frames = inputs.map((event) => session.step(event));
    if (branch) {
      for (let i = 1; i < inputs.length; i += 1) {
        const next = runner(create, plan, frames[i - 1]);
        next.step(inputs[i]);
        outputs += next.outputs().length;
      }
    }
    outputs += frames.length;
  }
  return outputs;
}
for (const create of Object.values(stores)) {
  const { plan, inputs } = pressure(64, true);
  const session = runner(create, plan);
  for (const event of inputs.slice(0, -1)) {
    session.step(event);
  }
  assert.equal(session.tasks().length, 32);
  session.step(inputs.at(-1));
  assert.equal(session.tasks().length, 0);
  for (let i = 0; i < 64; i += 1) {
    assert.equal(session.read("group", String(i)), i % 2 === 0 ? undefined : 0);
  }
}
// Keep all published frames reachable through both collections. The input
// observations and definitions have already been allocated before the probe.
function retained(create, cases) {
  const copies = 50;
  globalThis.gc();
  const start = process.memoryUsage().heapUsed;
  const held = Array.from({ length: copies }, () =>
    cases.map(({ inputs, plan }) => {
      const session = runner(create, plan);
      return inputs.map((event) => session.step(event));
    }),
  );
  globalThis.gc();
  const bytes = process.memoryUsage().heapUsed - start;
  assert.ok(held.at(-1).at(-1).at(-1).data);
  return bytes / copies / 1024;
}

function retainedMedian(create, cases) {
  const samples = Array.from({ length: 5 }, () => retained(create, cases));
  return samples.toSorted((a, b) => a - b)[2];
}

const variants = Object.entries(stores);
const results = [];
for (const [workload, cases, branch, repeats] of [
  ["pilots", pilots, false, 100],
  ["fork", pilots, true, 50],
  ["keys8", [pressure(8)], false, 400],
  ["close64", [pressure(64, true)], false, 30],
  ["keys64", [pressure(64)], false, 40],
]) {
  const samples = variants.map(() => []);
  for (let pass = 0; pass < 9; pass += 1) {
    for (let slot = 0; slot < variants.length; slot += 1) {
      const index = (slot + pass) % variants.length;
      const [, create] = variants[index];
      let sum = 0;
      const start = performance.now();
      for (let repeat = 0; repeat < repeats; repeat += 1) {
        sum += exercise(create, cases, branch);
      }
      const elapsed = performance.now() - start;
      assert.ok(sum > 0);
      if (pass >= 2) {
        samples[index].push((elapsed * 1000) / repeats);
      }
    }
  }
  for (const [index, times] of samples.entries()) {
    times.sort((a, b) => a - b);
    results.push({
      workload,
      store: variants[index][0],
      medianUs: times[3],
      minUs: times[0],
      maxUs: times[6],
    });
  }
}
if (globalThis.gc) {
  const dense = [pressure(64)];
  for (const [store, create] of variants) {
    results.push({
      workload: "retained",
      store,
      pilotsKiB: retainedMedian(create, pilots),
      keys64KiB: retainedMedian(create, dense),
    });
  }
}
process.stdout.write(JSON.stringify(results, null, 2) + "\n");
