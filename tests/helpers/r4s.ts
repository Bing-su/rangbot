import { combatInput } from "./combat-input";

export const r4sBoss = { id: "40000001", name: "Wicked Thunder" };
export const r4sPlayer = { id: "10000001", name: "Player" };
export const r4sPosition = (id: string, x: number, y: number): string =>
  `271 10F:${id}:0:00:00:${x}:${y}:0`;
export const r4sControl = (id: string, param: string): string =>
  `273 111:${id}:0197:${param}:0:0:0`;
export function r4sTwilightEvents(positions = true): [number, string | null][] {
  return [
    [100, combatInput.cast("9623", r4sBoss)],
    ...(positions
      ? ([
          [200, r4sPosition("40000010", 100, 145)],
          [200, r4sPosition("40000011", 120, 165)],
          [200, r4sPosition("40000012", 100, 185)],
          [200, r4sPosition("40000013", 80, 165)],
        ] satisfies [number, string | null][])
      : []),
    [300, r4sControl("40000010", "11D8")],
    [310, r4sControl("40000011", "11D8")],
    [320, r4sControl("40000012", "11D9")],
    [330, r4sControl("40000013", "11D9")],
    [430, null],
  ];
}
export const r4sMine = (id: string, x: number | "", y: number | "", name = "Electromine"): string =>
  `AddCombatant 03:${id}:${name}:00:64:0000:00::0:0:100:100:0:0:0:0:${x}:${y}:0:0`;
export function r4sHit(
  ability: string,
  target: { id: string; name: string },
  source = r4sBoss,
  multi = false,
): string {
  const fields = combatInput.action(ability, source).split("|");
  fields[0] = multi ? "22" : "21";
  fields[6] = target.id;
  fields[7] = target.name;
  return fields.join("|");
}
const hit = (id: string) => r4sHit("95C7", { id, name: "Electromine" });
export function r4sMineEvents(spark = "95EC", star = "2F0"): [number, string | null][] {
  return [
    [100, combatInput.cast("95C5", r4sBoss)],
    [200, r4sMine("40000010", 90, 90)],
    [200, r4sMine("40000011", 110, 90)],
    [200, r4sMine("40000012", 90, 110)],
    [200, r4sMine("40000013", 110, 110)],
    [1000, hit("40000010")],
    [1000, hit("40000011")],
    [2500, hit("40000012")],
    [2500, hit("40000013")],
    [4000, hit("40000012")],
    [4000, hit("40000013")],
    [5000, combatInput.cast(spark, r4sBoss)],
    [5100, combatInput.gain("B9A", r4sBoss, r4sBoss, star)],
    [5200, null],
  ];
}
export const r4sInputs = (
  events: readonly (readonly [number, string | null])[],
): (
  | ReturnType<typeof combatInput.log>
  | ReturnType<typeof combatInput.zone>
  | ReturnType<typeof combatInput.tick>
)[] => [
  combatInput.zone(1, 0, "4D0"),
  combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
  ...events.map(([atMs, line], index) =>
    line === null ? combatInput.tick(index + 3, atMs) : combatInput.log(index + 3, atMs, line),
  ),
];

export const r4sSwordPositions = Array.from({ length: 8 }, (_, index) => ({
  actorId: (0x40000010 + index).toString(16).toUpperCase(),
  bnpcId: 17327,
  x: index < 4 ? 90 : 110,
  y: 190 - (index % 4) * 15,
  sampledAtMs: 150,
}));
export function r4sSwordTower(x: number | ""): string {
  const fields = r4sHit("9617", r4sPlayer).split("|");
  fields[40] = String(x);
  return fields.join("|");
}
const swordActor = (instance: number) =>
  instance === 0 ? r4sBoss.id : (0x40000010 + instance - 1).toString(16).toUpperCase();
export function r4sSwordTether(atMs: number, id: string, source: number, target: number): string {
  const time = new Date(Date.UTC(2026, 10, 11) + atMs).toISOString();
  return `35|${time}|${swordActor(source)}|Sword|${swordActor(target)}|Actor|0000|0000|${id}|0000|0000|0000|0`;
}
export function r4sSwordTethers(waves = 4): [number, string][] {
  // Synthetic routes: left 1,2,3,4; right 4,3,2,1. Each triplet targets its predecessor.
  const events: [number, string][] = [];
  let previous = [0, 0, 0];
  for (let wave = 0; wave < waves; wave += 1) {
    for (const side of [0, 1]) {
      const safe = side === 0 ? 4 - wave : 5 + wave;
      const sources = [1, 2, 3, 4].map((index) => index + side * 4).filter((id) => id !== safe);
      const atMs = 300 + (wave * 2 + side) * 2000;
      for (const [index, source] of sources.entries()) {
        const target = previous[index];
        if (target === undefined) {
          throw new Error("Missing preceding sword");
        }
        events.push([
          atMs,
          r4sSwordTether(atMs, wave === 0 && side === 0 ? "0117" : "0118", source, target),
        ]);
      }
      previous = sources;
    }
  }
  return events;
}

export const r4sSunrisePositions = [
  { actorId: "40000020", x: 100, y: 145, heading: 0, sampledAtMs: 600 },
  { actorId: "40000010", x: 120, y: 145, heading: 0, sampledAtMs: 600 },
  { actorId: "40000011", x: 120, y: 185, heading: 0, sampledAtMs: 600 },
  { actorId: "40000012", x: 80, y: 185, heading: 0, sampledAtMs: 600 },
  { actorId: "40000013", x: 80, y: 145, heading: 0, sampledAtMs: 600 },
];
export const r4sSunriseCannons = (atMs: number): [number, string][] =>
  ["40000010", "40000011", "40000012", "40000013"].map((id, index) => [
    atMs + index,
    combatInput.gain(
      "B9A",
      r4sBoss,
      { id, name: "Wicked Replica" },
      index % 2 === 0 ? "2F5" : "2F4",
    ),
  ]);
export function r4sSunriseEvents(
  effect = "FA0",
  seconds = 23,
  job = 23,
  positions = true,
): [number, string | null][] {
  return [
    [10, `261 105:Change:10000001:Job:${job}`],
    [100, combatInput.cast("9622", r4sBoss)],
    [200, combatInput.gain(effect, r4sBoss, r4sPlayer, "00", seconds)],
    ...(positions
      ? r4sSunrisePositions.map(({ actorId, x, y }): [number, string] => [
          300,
          r4sPosition(actorId, x, y),
        ])
      : []),
    [350, "273 111:40000020:003F:1C:0:0:0"],
    ...r4sSunriseCannons(400),
    [603, null],
  ];
}
export function r4sSunriseSecond(): [number, string | null][] {
  return [
    [2000, `270 10E:40000020:${Math.PI / 4}:00:0001:100:145:0`],
    ...r4sSunriseCannons(2500),
    [2703, null],
  ];
}
