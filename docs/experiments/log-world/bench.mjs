import { fight, lines, prepare } from "./setup.mjs";
const root = process.cwd() + "/src/engine/session/";
const session = await import(root + "CombatSession.res.js");
const input = await import(root + "SessionInput.res.js");
const prepared = [];
for (const row of lines) {
  const value = input.prepare(prepare(row, prepared.length + 1));
  if (value.parsed.kind !== "invalid") {
    prepared.push(value);
  }
}
const advance = process.argv.includes("--rules") ? session.stepPrepared : session.advance;
function run() {
  let state = session.create(fight);
  for (const record of prepared) {
    state = advance(state, record);
  }
  return state;
}
run();
for (let i = 0; i < 3; i += 1) {
  global.gc();
  const start = performance.now();
  const state = run();
  const ms = performance.now() - start;
  process.stdout.write(JSON.stringify([prepared.length, state.sequence, Math.round(ms)]) + "\n");
}
