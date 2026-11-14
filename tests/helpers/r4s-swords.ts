import { registry } from "$src/content/registry";

import { combatInput } from "./combat-input";
import { type Driver, runEncounter } from "./encounter-driver";
import { r4sBoss, r4sInputs, r4sSwordPositions, r4sSwordTethers, r4sSwordTower } from "./r4s";

const registration = registry.find(({ id }) => id === "dt-raid-r4s");
if (registration === undefined) {
  throw new Error("Missing R4S");
}
const encounter = registration.encounter;

function start() {
  return runEncounter(encounter, r4sInputs([[100, combatInput.cast("9616", r4sBoss)]]));
}

function reply(run: Driver, positions = r4sSwordPositions, elapsedMs = 150) {
  return run.reply(elapsedMs, run.request(), { kind: "positions", positions, sampledAtMs: 150 });
}

// Keep each tether's frame so tests can inspect both early and final warnings.
function advance(
  run: Driver,
  x: number | "",
  events: readonly (readonly [number, string])[] = r4sSwordTethers(),
) {
  run.log(200, r4sSwordTower(x));
  const from = run.frames.length;
  for (const [atMs, line] of events) {
    run.log(atMs, line);
  }
  return { current: run.session, frames: run.frames.slice(from) };
}

export const swordScenario = { start, reply, advance };
