import { combatInput } from "./combat-input";

export function tagTeamInputs(
  second = false,
  mistFirst = false,
): ReturnType<typeof combatInput.log>[] {
  const firstId = second ? "9BD8" : "9B2C";
  const secondId = second ? "9BDA" : "9B2E";
  const casts = [
    `StartsCasting 14:40000002:Brute Distortion:${firstId}:Action:E0000000::10.0:100:80:0:0`,
    `StartsCasting 14:40000003:Brute Distortion:${secondId}:Action:E0000000::10.0:120:100:0:0`,
  ];
  const mist = "263 107:40000001:9BD7:100:100:0:0";
  if (second) {
    if (mistFirst) {
      casts.unshift(mist);
    } else {
      casts.push(mist);
    }
  }
  return [
    "ChangePrimaryPlayer 02:10000001:Player",
    combatInput.cast("93E7", { id: "40000001", name: "Brute Bomber" }),
    "271 10F:40000002:0:00:00:100:80:0",
    "Tether 23:40000002:Brute Distortion:10000001:Player:0000:0000:0112:0000:0000:0000",
    ...casts,
  ].map((line, index) => combatInput.log(index + 2, 100 + index * 10, line));
}
