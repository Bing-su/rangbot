import { describe, expect, it, vi } from "vite-plus/test";

import englishJobs from "./game-data/jobs/global-en.json";
import { jobIds } from "./job-ids";
import { jobs, readJobs } from "./jobs";
import source from "./jobs.toml?raw";

vi.setConfig({ testTimeout: 5000 });

// Group independent expected IDs so accidental edits to the named constants cannot hide a protocol change.
const categories = [
  {
    category: "tank",
    role: "tank",
    members: [
      [1, "GLA"],
      [3, "MRD"],
      [19, "PLD"],
      [21, "WAR"],
      [32, "DRK"],
      [37, "GNB"],
    ],
  },
  {
    category: "healer",
    role: "healer",
    members: [
      [6, "CNJ"],
      [24, "WHM"],
      [28, "SCH"],
      [33, "AST"],
      [40, "SGE"],
    ],
  },
  {
    category: "melee",
    role: "dps",
    members: [
      [2, "PGL"],
      [4, "LNC"],
      [20, "MNK"],
      [22, "DRG"],
      [29, "ROG"],
      [30, "NIN"],
      [34, "SAM"],
      [39, "RPR"],
      [41, "VPR"],
      [43, "BST"],
    ],
  },
  {
    category: "physicalRanged",
    role: "dps",
    members: [
      [5, "ARC"],
      [23, "BRD"],
      [31, "MCH"],
      [38, "DNC"],
    ],
  },
  {
    category: "magicalRanged",
    role: "dps",
    members: [
      [7, "THM"],
      [25, "BLM"],
      [26, "ACN"],
      [27, "SMN"],
      [35, "RDM"],
      [36, "BLU"],
      [42, "PCT"],
    ],
  },
  {
    category: "crafter",
    role: undefined,
    members: [
      [8, "CRP"],
      [9, "BSM"],
      [10, "ARM"],
      [11, "GSM"],
      [12, "LTW"],
      [13, "WVR"],
      [14, "ALC"],
      [15, "CUL"],
    ],
  },
  {
    category: "gatherer",
    role: undefined,
    members: [
      [16, "MIN"],
      [17, "BTN"],
      [18, "FSH"],
    ],
  },
] as const;

describe("player job metadata", () => {
  it("keeps the complete protocol mapping unique and covers named snapshot rows", () => {
    const expected = Object.fromEntries(
        categories.flatMap(({ members }) => members.map(([id, name]) => [name, id])),
      ),
      ids = Object.values(jobIds);
    expect(jobIds).toEqual(expected);
    expect(new Set(ids).size).toBe(ids.length);
    expect(new Set(ids)).toEqual(
      new Set(englishJobs.rows.filter(({ name }) => name !== "").map(({ id }) => id)),
    );
  });

  it.each(categories)(
    "classifies $category without treating noncombat jobs as missing",
    ({ category, role, members }) => {
      for (const [id, abbreviation] of members) {
        expect(jobs.get(id)).toMatchObject({ id, abbreviation, category, combatRole: role });
      }
    },
  );

  // Exact positive sets also test every negative, including limited-job exceptions, at the pinned revision.
  it.each([
    ["stun", [1, 2, 3, 4, 19, 20, 21, 22, 29, 30, 32, 34, 36, 37, 39, 41, 43]],
    ["silence", [1, 3, 5, 19, 21, 23, 31, 32, 36, 37, 38, 43]],
    ["sleep", [6, 7, 24, 25, 26, 27, 28, 33, 35, 36, 40, 42, 43]],
    ["cleanse", [6, 23, 24, 28, 33, 36, 40, 43]],
    ["feint", [2, 4, 20, 22, 29, 30, 34, 39, 41]],
    ["addle", [7, 25, 26, 27, 35, 36, 42]],
  ] as const)("matches cactbot's complete %s classification", (capability, expected) => {
    expect(
      Object.values(jobIds).filter(
        (id) => jobs.get(id)?.capabilities.includes(capability) === true,
      ),
    ).toEqual(expected);
  });

  it("keeps limited status independent from category", () => {
    expect(Object.values(jobIds).filter((id) => jobs.get(id)?.limited === true)).toEqual([36, 43]);
  });

  it.each([0, 44, 255])("does not invent a definition for job %s", (id) => {
    expect(jobs.get(id)).toBeUndefined();
  });

  it("does not expose mutable definitions", () => {
    expect(Object.isFrozen(jobs)).toBe(true);
    expect(Object.isFrozen(jobs.get(jobIds.PLD))).toBe(true);
    expect(Object.isFrozen(jobs.get(jobIds.PLD)?.capabilities)).toBe(true);
  });

  it.each([
    source.replace("[PLD]", "[PAL]"),
    source.replace('[PLD]\ncategory = "tank"\ncapabilities = ["stun", "silence"]', ""),
    source.replace('category = "tank"', 'category = "tnak"'),
    source.replace('["stun", "silence"]', '["stun", "slience"]'),
    source.replace('["stun", "silence"]', '["stun", "stun"]'),
    source.replace('category = "tank"', 'category = "tank"\nextra = true'),
    source.replace('capabilities = ["stun", "silence"]', ""),
    source.replace('revision = "e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b"', 'revision = "unknown"'),
    "[PLD",
  ])("rejects invalid or incomplete authored metadata %#", (invalid) => {
    expect(() => readJobs(invalid)).toThrow(Error);
  });
});
