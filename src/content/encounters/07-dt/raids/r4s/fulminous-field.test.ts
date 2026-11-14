import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { r4sInputs } from "$project/tests/helpers/r4s";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r4s");
if (registration === undefined) {
  throw new Error("Missing R4S registration");
}
const encounter = registration.encounter;
type Hit = readonly [helper: number, target: number, index: number, count: number];
const ordinary: Hit[] = [
  [1, 2, 0, 1],
  [2, 3, 0, 1],
  [3, 4, 0, 1],
  [4, 5, 0, 1],
];
const collateral: Hit[] = [
  [1, 2, 0, 1],
  [2, 3, 0, 1],
  [3, 4, 0, 2],
  [3, 6, 1, 2],
  [4, 5, 0, 1],
];

function conduction([helper, target, index, count]: Hit): string {
  const fields = combatInput
    .action("98CE", { id: `4000001${helper}`, name: "Wicked Thunder" })
    .split("|");
  fields[6] = `1000000${target}`;
  fields[7] = target === 1 ? "Player" : `Other ${target}`;
  fields[44] = "00000001";
  fields[45] = String(index);
  fields[46] = String(count);
  return fields.join("|");
}

it.each([
  { name: "four complete attacks", hits: ordinary, expected: "fieldFront" },
  { name: "five victims in four attacks", hits: collateral, expected: "fieldFront" },
  {
    name: "missing collateral victim despite four observed victims",
    hits: collateral.filter((_, index) => index !== 3),
    expected: null,
  },
  {
    name: "duplicate target index cannot complete a packet",
    hits: [...collateral.filter((_, index) => index !== 3), [3, 4, 0, 2]],
    expected: null,
  },
  { name: "missing helper", hits: ordinary.slice(0, 3), expected: null },
  { name: "personal hit in an incomplete set", hits: [[1, 1, 0, 2]], expected: "fieldBehind" },
  { name: "conflicting packet target counts", hits: [...ordinary, [1, 2, 0, 2]], expected: null },
  { name: "target index outside the packet", hits: [...ordinary, [1, 2, 1, 1]], expected: null },
] satisfies { name: string; hits: Hit[]; expected: string | null }[])(
  "handles $name at the original collection deadline",
  ({ hits, expected }) => {
    const run = runEncounter(encounter, r4sInputs(hits.map((hit) => [100, conduction(hit)])));
    expect(run.tick(299).alerts).toEqual([]);
    expect(run.tick(300).alerts).toMatchObject(
      expected === null
        ? []
        : [{ messageKey: expected, dueMs: 300, durationMs: 3000, severity: "alert" }],
    );
    expect(run.session.sharedState).toMatchObject({ conductionTargets: [] });
    expect(run.session.sharedState?.conductionPackets).toEqual({});
    expect(run.failures).toEqual([]);
  },
);

it("does not combine packets across a wipe", () => {
  const run = runEncounter(
    encounter,
    r4sInputs(ordinary.slice(0, 3).map((hit) => [100, conduction(hit)])),
  );
  run.log(150, "Director 21:80034E6C:4000000F:4D0:00:00:00");
  run.log(200, conduction([4, 5, 0, 1]));
  expect(run.tick(400).alerts).toEqual([]);
});
