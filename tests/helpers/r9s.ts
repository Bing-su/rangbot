import { combatInput } from "$project/tests/helpers/combat-input";
import { loadEncounterAssets } from "$src/content/encounter-assets";
import { encounter } from "$src/content/encounters/07-dt/raids/r9s/encounter";

import { type Driver, encounterDriver } from "./encounter-driver";

export const registration = encounter(loadEncounterAssets("./encounters/07-dt/raids/r9s"));
export const playerId = "10FF0001";
export const boss = { id: "40000001", name: "Vamp Fatale" };
export const cast = (id: string, source = boss): string => combatInput.cast(id, source);
export const marker = (id: string, targetId = playerId, target = "Player"): string =>
  `TargetIcon 1B:${targetId}:${target}:0000:0000:${id}:0000:0000:0000`;
export const gain = (id: string, count = "00", targetId = playerId): string =>
  combatInput.gain(id, boss, { id: targetId, name: "Player" }, count);
export const position = (id: string, x: number, y: number, heading = 0): string =>
  `271 10F:${id}:${heading}:00:00:${x}:${y}:0`;
export const move = (id: string, x: number, y: number, heading = 0): string =>
  `270 10E:${id}:${heading}:00:0001:${x}:${y}:0`;
export const control = (id: string): string => `273 111:${id}:0197:11D1:0:0:0`;
export const extraCast = (id: string, x = 100, y = 100, heading = 0): string =>
  `263 107:${boss.id}:${id}:${x}:${y}:0:${heading}`;
export const wipe = "Director 21:80000000:4000000F:00:00:00:00";

export function driver(job = 24, logLanguage = "en"): Driver {
  const run = encounterDriver(registration, "r9s", logLanguage);
  run.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "529" });
  run.next({ kind: "playerSnapshot", elapsedMs: 0, playerId, playerName: "Player", job });
  return run;
}
