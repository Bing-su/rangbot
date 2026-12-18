module Jobs = GameJobs
type category = {
  category: Jobs.category,
  role: option<CombatRoles.role>,
  members: array<(int, string)>,
}
type row = {id: int, name: string}
type resource = {rows: array<row>}
@module("#src/resources/ffxiv/game-data/jobs/global-en.json") external english: resource = "default"
@module("#src/resources/ffxiv/jobs.toml?raw") external raw: string = "default"
@val @scope("Object") external values: JobIds.idTable => array<int> = "values"
@val external error: unknown = "Error"
@send external throws: (Vitest.matcher, unknown) => unit = "toThrow"

let equal = LogTest.equal
let partial = EncounterScenario.partial
let check = (title, run) => Vitest.verify("player job metadata " ++ title, run)
let text = EncounterDriver.text
// Independent protocol IDs protect the fixture against edits to the named constants.
let categories: array<category> = [
  {
    category: TankJob,
    role: Some(Tank),
    members: [(1, "GLA"), (3, "MRD"), (19, "PLD"), (21, "WAR"), (32, "DRK"), (37, "GNB")],
  },
  {
    category: HealerJob,
    role: Some(Healer),
    members: [(6, "CNJ"), (24, "WHM"), (28, "SCH"), (33, "AST"), (40, "SGE")],
  },
  {
    category: Melee,
    role: Some(Dps),
    members: [
      (2, "PGL"),
      (4, "LNC"),
      (20, "MNK"),
      (22, "DRG"),
      (29, "ROG"),
      (30, "NIN"),
      (34, "SAM"),
      (39, "RPR"),
      (41, "VPR"),
      (43, "BST"),
    ],
  },
  {
    category: PhysicalRanged,
    role: Some(Dps),
    members: [(5, "ARC"), (23, "BRD"), (31, "MCH"), (38, "DNC")],
  },
  {
    category: MagicalRanged,
    role: Some(Dps),
    members: [
      (7, "THM"),
      (25, "BLM"),
      (26, "ACN"),
      (27, "SMN"),
      (35, "RDM"),
      (36, "BLU"),
      (42, "PCT"),
    ],
  },
  {
    category: Crafter,
    role: None,
    members: [
      (8, "CRP"),
      (9, "BSM"),
      (10, "ARM"),
      (11, "GSM"),
      (12, "LTW"),
      (13, "WVR"),
      (14, "ALC"),
      (15, "CUL"),
    ],
  },
  {category: Gatherer, role: None, members: [(16, "MIN"), (17, "BTN"), (18, "FSH")]},
]
let ids = values(JobIds.jobIds)
let lookup = Jobs.jobs.get

check("keeps the complete protocol mapping unique and covers named snapshot rows", () => {
  let expected =
    categories
    ->Array.flatMap(({members}) => members->Array.map(((id, name)) => (name, id)))
    ->Dict.fromArray
  equal(JobIds.jobIds, expected)
  equal(ids->Set.fromArray->Set.size, ids->Array.length)
  equal(
    ids->Set.fromArray,
    english.rows->Array.filter(row => row.name != "")->Array.map(row => row.id)->Set.fromArray,
  )
})
categories->Array.forEach(({category, role, members}) =>
  check("classifies " ++ text(category) ++ " without treating noncombat jobs as missing", () =>
    members->Array.forEach(
      ((id, abbreviation)) =>
        partial(
          lookup(id),
          {
            "id": id,
            "abbreviation": abbreviation,
            "category": category,
            "combatRole": role,
          },
        ),
    )
  )
)

// Exact positive sets also cover exclusions and limited jobs for the pinned revision.
[
  (Jobs.Stun, [1, 2, 3, 4, 19, 20, 21, 22, 29, 30, 32, 34, 36, 37, 39, 41, 43]),
  (Jobs.Silence, [1, 3, 5, 19, 21, 23, 31, 32, 36, 37, 38, 43]),
  (Jobs.Sleep, [6, 7, 24, 25, 26, 27, 28, 33, 35, 36, 40, 42, 43]),
  (Jobs.Cleanse, [6, 23, 24, 28, 33, 36, 40, 43]),
  (Jobs.Feint, [2, 4, 20, 22, 29, 30, 34, 39, 41]),
  (Jobs.Addle, [7, 25, 26, 27, 35, 36, 42]),
]->Array.forEach(((capability, expected)) =>
  check("matches cactbot's complete " ++ text(capability) ++ " classification", () => {
    let has = id =>
      lookup(id)->Option.mapOr(false, job => job.capabilities->Array.includes(capability))
    equal(ids->Array.filter(has), expected)
  })
)
check("keeps limited status independent from category", () =>
  equal(ids->Array.filter(id => lookup(id)->Option.mapOr(false, job => job.limited)), [36, 43])
)
[0, 44, 255]->Array.forEach(id =>
  check("does not invent a definition for job " ++ text(id), () => equal(lookup(id), None))
)
check("does not expose mutable definitions", () => {
  equal(LogTest.frozen(Jobs.jobs), true)
  let paladin = lookup(JobIds.jobIds.pld)
  equal(LogTest.frozen(paladin), true)
  equal(LogTest.frozen(paladin->Option.map(job => job.capabilities)), true)
})
[
  raw->String.replace("[PLD]", "[PAL]"),
  raw->String.replace("[PLD]\ncategory = \"tank\"\ncapabilities = [\"stun\", \"silence\"]", ""),
  raw->String.replace("category = \"tank\"", "category = \"tnak\""),
  raw->String.replace("[\"stun\", \"silence\"]", "[\"stun\", \"slience\"]"),
  raw->String.replace("[\"stun\", \"silence\"]", "[\"stun\", \"stun\"]"),
  raw->String.replace("category = \"tank\"", "category = \"tank\"\nextra = true"),
  raw->String.replace("capabilities = [\"stun\", \"silence\"]", ""),
  raw->String.replace(
    "revision = \"e79ea7f16093be5b80cda0e2d5bc8eb899d6fb4b\"",
    "revision = \"unknown\"",
  ),
  "[PLD",
]->Array.forEachWithIndex((invalid, index) =>
  check("rejects invalid or incomplete authored metadata " ++ text(index), () =>
    Vitest.expect(() => Jobs.readJobs(invalid))->throws(error)
  )
)
