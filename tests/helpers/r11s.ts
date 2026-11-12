import { combatInput } from "$project/tests/helpers/combat-input";
import { registry } from "$src/content/registry";

import { type Driver, type Session, encounterDriver } from "./encounter-driver";

const selectedRegistration = registry.find((entry) => entry.id === "dt-raid-r11s");
if (selectedRegistration === undefined) {
  throw new Error("Missing R11S");
}
export const registration = selectedRegistration;
export const playerId = "10FF0001";
export const boss = { id: "40000001", name: "The Tyrant" };
export const cast = (id: string, seconds = 1.5, source = "The Tyrant"): string =>
  `StartsCasting 14:40000001:${source}:${id}:Action:E0000000::${seconds}:100:100:0:0`;
export const marker = (id: string, target = playerId): string =>
  `TargetIcon 1B:${target}:Player:0000:0000:${id}:0000:0000:0000`;
export const position = (id: string, x: number, y: number, heading = 0): string =>
  `271 10F:${id}:${heading}:00:00:${x}:${y}:0`;
export const control = (id: string, param: string): string => `273 111:${id}:0197:${param}:0:0:0`;
export const tether = (source = "40000010", target = playerId, id = "0039"): string =>
  `Tether 23:${source}:Portal:${target}:Player:0000:0000:${id}:00000000:0000:0000`;
export const mapEffect = (location: string): string =>
  `257 101:80000000:00200010:${location}:00:0000`;
export const extraCast = (id: string, x: number, y: number, heading = 0): string =>
  `263 107:40000001:${id}:${x}:${y}:0:${heading}`;
export const action = (id: string): string => combatInput.action(id, boss);
export const wipe = "Director 21:80000000:4000000F:00:00:00:00";

export function driver(
  options: Record<string, string> = {},
  job = 24,
): Pick<Driver, "next" | "log" | "tick"> & {
  reply: (elapsedMs: number, x?: number, y?: number) => Session;
} {
  const run = encounterDriver(registration, "r11s", "en", options);
  const { next } = run;
  next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "52D" });
  next({ kind: "playerSnapshot", elapsedMs: 0, playerId, playerName: "Player", job });
  return {
    next,
    log: run.log,
    tick: run.tick,
    reply: (elapsedMs: number, x?: number, y = 100) => {
      const requestId = run.session.positionRequests[0]?.requestId;
      if (requestId === undefined) {
        throw new Error("Expected a pending position query");
      }
      return next({
        kind: "positionQueryResult",
        elapsedMs,
        requestId,
        result:
          x === undefined
            ? { kind: "unavailable" }
            : {
                kind: "positions",
                positions: [{ actorId: playerId, sampledAtMs: elapsedMs, x, y }],
              },
      });
    },
  };
}
