import { combatInput } from "$project/tests/helpers/combat-input";
import { r4sBoss as boss, r4sHit, r4sInputs } from "$project/tests/helpers/r4s";
import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r4s");
if (registration === undefined) {
  throw new Error("Missing R4S");
}
const encounter = registration.encounter;
const cast = (id: string) => combatInput.cast(id, boss);
const run = (events: readonly (readonly [number, string | null])[]) =>
  replay.run(registration.encounter, r4sInputs(events));

it.each([
  ["9602", "fireLeft"],
  ["9603", "iceLeft"],
  ["9604", "fireRight"],
  ["9605", "iceRight"],
])("stores %s and recalls it at both tail thrusts", (id, effect) => {
  const result = run([
    [100, cast(id)],
    [200, cast("9606")],
    [300, cast("9607")],
    [400, cast(id)],
  ]);
  expect(result.frames.at(-4)?.alerts).toEqual([]);
  expect(result.frames.at(-3)?.alerts).toMatchObject([{ messageKey: `tail.${effect}` }]);
  expect(result.frames.at(-2)?.alerts).toMatchObject([{ messageKey: `tail.${effect}` }]);
  expect(result.current.alerts).toMatchObject([
    { messageKey: "aetherialStored", values: { effect } },
  ]);
});
it("does not guess a tail conversion on a mid-combat start", () => {
  const frame = run([[100, cast("9606")]]).current;
  expect(frame.alerts).toEqual([]);
  expect(frame.ruleTrace).toEqual(
    expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
  );
});
it.each([
  [19, 3000, "tankLimitBreak"],
  [24, 1000, "global.bigAoe"],
  [23, 1000, "global.bigAoe"],
] as const)("delays Cross Tail for job %s by %s ms", (job, delay, key) => {
  const result = run([
    [10, `261 105:Change:10000001:Job:${job}`],
    [100, cast("95F2")],
    [99 + delay, null],
    [100 + delay, null],
  ]);
  expect(result.frames.at(-2)?.alerts).toEqual([]);
  expect(result.current.alerts).toMatchObject([{ messageKey: key }]);
});
it.each([
  ["95F9", "swordSidesBack"],
  ["95FA", "swordFrontBack"],
  ["95FB", "swordFrontSides"],
])("calls the safe region for sword quiver %s", (id, key) => {
  expect(run([[100, r4sHit(id, boss)]]).current.alerts).toMatchObject([{ messageKey: key }]);
});
const party = Array.from({ length: 8 }, (_, index) => ({
  id: `1000000${index + 1}`,
  name: `Member ${index + 1}`,
  worldId: 1,
  job: 19,
  level: 100,
  inParty: true,
  contentId: 0,
  flags: 1,
  objectId: 0x10000001 + index,
  territoryType: 1232,
  partyType: "Party",
}));
function mustard(self: "tank" | "receiver" | "kindling", missing = false, roster = true) {
  const tankIndices = self === "tank" ? [0, 1] : [1, 2];
  const kindlingIndices = self === "kindling" ? [0, 3, 4, 5] : [3, 4, 5, 6];
  const hits = [
    ...tankIndices.map((index) => ["961F", index] as const),
    ...kindlingIndices.map((index) => ["9620", index] as const),
  ];
  if (missing) {
    hits.pop();
  }
  return replay.run(encounter, [
    ...r4sInputs([]),
    ...(roster
      ? [
          {
            kind: "overlayEvent",
            sequence: 3,
            elapsedMs: 0,
            payload: JSON.stringify({
              type: "PartyChanged",
              party,
              partyInfo: {
                allianceFlags: 0,
                currentPartyFlags: 0,
                memberCount: 8,
                partyId: 0,
                partyId_2: 0,
                partyLeaderIndex: 0,
              },
            }),
          },
        ]
      : []),
    ...hits.map(([id, index], offset) => {
      const member = party[index];
      if (member === undefined) {
        throw new Error("Missing mustard target");
      }
      return combatInput.log(4 + offset, 100, r4sHit(id, member));
    }),
    combatInput.tick(20, 300),
  ]).current;
}
it("names the two unhit mustard receivers from the full party roster", () => {
  expect(mustard("tank").alerts).toMatchObject([
    { messageKey: "mustardPass", values: { to: "Member 3, Member 8" } },
  ]);
});
it("calls only the eligible receiver and leaves kindling victims quiet", () => {
  expect(mustard("receiver").alerts).toMatchObject([{ messageKey: "mustardGet" }]);
  expect(mustard("kindling").alerts).toEqual([]);
});
it("does not nominate receivers from incomplete hit or party evidence", () => {
  expect(mustard("receiver", true).alerts).toEqual([]);
  expect(mustard("tank", false, false).alerts).toEqual([]);
});
