import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";

import { combatInput } from "./combat-input";
import { r4sBoss, r4sInputs, r4sSwordPositions, r4sSwordTethers, r4sSwordTower } from "./r4s";

type Frame = ReturnType<typeof session.create>;

const registration = registry.find(({ id }) => id === "dt-raid-r4s");
if (registration === undefined) {
  throw new Error("Missing R4S");
}
const encounter = registration.encounter;

function start() {
  return replay.run(encounter, r4sInputs([[100, combatInput.cast("9616", r4sBoss)]])).current;
}

function reply(frame: Frame, positions = r4sSwordPositions, elapsedMs = 150) {
  const request = frame.positionRequests[0];
  if (request === undefined) {
    throw new Error("Missing sword discovery");
  }
  return {
    kind: "positionQueryResult",
    sequence: 4,
    elapsedMs,
    requestId: request.requestId,
    result: { kind: "positions", positions },
  };
}

// Keep each tether's frame so tests can inspect both early and final warnings.
function advance(
  frame: Frame,
  x: number | "",
  events: readonly (readonly [number, string])[] = r4sSwordTethers(),
) {
  let current = session.step(frame, combatInput.log(10, 200, r4sSwordTower(x)));
  const frames: Frame[] = [];
  for (const [index, [atMs, line]] of events.entries()) {
    current = session.step(current, combatInput.log(11 + index, atMs, line));
    frames.push(current);
  }
  return { current, frames };
}

export const swordScenario = { start, reply, advance };
