import { combatInput } from "./combat-input";
export const r4nBoss = { id: "40000001", name: "Wicked Thunder" };
export const r4nPlayer = { id: "10000001", name: "Player" };
export const r4nOpeningInputs = (
  events: readonly (readonly [number, string | null])[],
): (
  | ReturnType<typeof combatInput.log>
  | ReturnType<typeof combatInput.zone>
  | ReturnType<typeof combatInput.tick>
)[] => [
  combatInput.zone(1, 0, "4CF"),
  combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
  combatInput.log(3, 0, "260 104:1:0:1:1"),
  combatInput.log(4, 0, "260 104:1:1:1:1"),
  ...events.map(([atMs, line], index) =>
    line === null ? combatInput.tick(index + 5, atMs) : combatInput.log(index + 5, atMs, line),
  ),
];
export const r4nCleave = (id: string, side: "left" | "right"): string =>
  `273 111:${id}:0197:${side === "left" ? "11D8" : "11D6"}:0:0:0`;
export const r4nPosition = (id: string, heading: number): string =>
  `271 10F:${id}:${heading}:00:00:100:100:0`;
export const r4nWitch = (x: number, y: number): string => `263 107:40000010:92B5:${x}:${y}:0:0`;
