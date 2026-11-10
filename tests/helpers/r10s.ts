import { combatInput } from "$project/tests/helpers/combat-input";
import { registry } from "$src/content/registry";
import { inputAdapter } from "$src/engine/input/input-adapter";

const selected = registry.find((entry) => entry.id === "dt-raid-r10s");
if (selected === undefined) {
  throw new Error("Missing R10S");
}
export const registration = selected;
export const playerId = "10FF0001";
export const red = { id: "40000001", name: "Red Hot" };
export const blue = { id: "40000002", name: "Deep Blue" };
export const cast = (id: string, source = red, seconds = 1.5): string =>
  `StartsCasting 14:${source.id}:${source.name}:${id}:Action:E0000000::${seconds}:100:100:0:0`;
export const marker = (id: string, targetId = playerId, target = "Player"): string =>
  `TargetIcon 1B:${targetId}:${target}:0000:0000:${id}:0000:0000:0000`;
export const gain = (id: string, count = "00", targetId = playerId): string =>
  combatInput.gain(id, red, { id: targetId, name: "Player" }, count);
export const lose = (id: string, targetId = playerId): string =>
  `StatusRemove 1E:${id}:Effect:0.00:${red.id}:${red.name}:${targetId}:Player:00:50000:50000`;
export const position = (id: string, x: number, y: number): string =>
  `271 10F:${id}:0:00:00:${x}:${y}:0`;
export const combatant = (kind: "Add" | "Remove", id: string, x: number, y: number): string =>
  `${kind}Combatant ${kind === "Add" ? "03" : "04"}:${id}:Wave:00:64:0000:00::1:1:1:1:0:0:0:0:${x}:${y}:0:0`;
export const tether = (targetId = "40000010", source = blue): string =>
  `Tether 23:${source.id}:${source.name}:${targetId}:Wave:0000:0000:0174:00000000:0000:0000`;
export const extraCast = (x: number, y: number): string => `263 107:${blue.id}:B5CE:${x}:${y}:0:0`;
export const mapEffect = (flags: string, location = "0E"): string =>
  `257 101:80000000:${flags}:${location}:00:0000`;
export const action = (id: string, source = blue): string => combatInput.action(id, source);
export const wipe = "Director 21:80000000:4000000F:00:00:00:00";

type Session = ReturnType<typeof inputAdapter.create>["session"];
type Driver = {
  next: (input: Record<string, unknown>) => Session;
  log: (elapsedMs: number, line: string) => Session;
  tick: (elapsedMs: number) => Session;
};

export function driver(job = 24, logLanguage = "en"): Driver {
  let current = inputAdapter.create(registration.encounter, "r10s", { logLanguage, options: {} });
  let sequence = 0;
  const next = (input: Record<string, unknown>) => {
    const result = inputAdapter.step(current, {
      ...input,
      sourceId: "r10s",
      sequence: (sequence += 1),
    });
    current = result.state;
    return current.session;
  };
  next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "52B" });
  next({ kind: "playerSnapshot", elapsedMs: 0, playerId, playerName: "Player", job });
  return {
    next,
    log: (elapsedMs: number, line: string) =>
      next({ ...combatInput.log(0, elapsedMs, line), imported: false }),
    tick: (elapsedMs: number) => next(combatInput.tick(0, elapsedMs)),
  };
}
