import { type Direction8, directions8 } from "$src/content/geometry";

import { combatInput } from "./combat-input";

const boss = { id: "40000001", name: "Lindwurm" };
const positions = [
  [100, 80],
  [120, 80],
  [120, 100],
  [120, 120],
  [100, 120],
  [80, 120],
  [80, 100],
  [80, 80],
] as const;

const slot = (index: number): { direction: Direction8; cloneId: string; playerId: string } => ({
  direction: directions8[index] ?? "N",
  cloneId: (0x40000010 + index).toString(16).toUpperCase(),
  playerId: (0x10000001 + index).toString(16).toUpperCase(),
});

const tether = (id: string, index: number) =>
  `Tether 23:${slot(index).cloneId}:Clone:${slot(index).playerId}:Player:0000:0000:${id}:0000:0000:0000`;

function idyllicInputs(): (
  | ReturnType<typeof combatInput.log>
  | ReturnType<typeof combatInput.zone>
)[] {
  const lines = directions8.flatMap((_, index) => {
    const point = positions[index];
    if (point === undefined) {
      throw new Error("Missing fixture coordinate");
    }
    return [
      `271 10F:${slot(index).cloneId}:0:00:00:${point[0]}:${point[1]}:0`,
      `273 111:${slot(index).cloneId}:0197:11D2:0:0:0`,
      tether("0175", index),
    ];
  });
  lines.push(combatInput.cast("B4D8", boss));
  lines.push(...directions8.map((_, index) => tether(index % 2 === 0 ? "0171" : "0170", index)));
  lines.push(combatInput.cast("B4D8", boss));
  lines.push(...directions8.map((_, index) => tether("0175", index)));
  return [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    combatInput.log(3, 0, combatInput.cast("B4D8", boss)),
    combatInput.log(4, 1200, combatInput.cast("B4D8", boss)),
    combatInput.log(5, 2400, combatInput.cast("B509", boss)),
    ...lines.map((line, index) => combatInput.log(index + 6, 3000 + index * 150, line)),
  ];
}

export { idyllicInputs, slot };
