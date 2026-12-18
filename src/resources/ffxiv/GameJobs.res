open ZodSchema

type category =
  | @as("tank") TankJob
  | @as("healer") HealerJob
  | @as("melee") Melee
  | @as("physicalRanged") PhysicalRanged
  | @as("magicalRanged") MagicalRanged
  | @as("crafter") Crafter
  | @as("gatherer") Gatherer
type capability =
  | @as("stun") Stun
  | @as("silence") Silence
  | @as("sleep") Sleep
  | @as("cleanse") Cleanse
  | @as("feint") Feint
  | @as("addle") Addle
type abbreviation = string
type definition = {category: category, limited: bool, capabilities: array<capability>}
type job = {
  ...definition,
  abbreviation: abbreviation,
  id: int,
  combatRole: option<CombatRoles.role>,
}
type catalog = {get: int => option<job>}
type provenance = {source: unknown}
type source = {revision: string}

@module("./jobs.toml?raw") external content: string = "default"
@module("smol-toml") external toml: string => provenance = "parse"
@module("es-toolkit") external entriesOnly: (provenance, array<string>) => unknown = "omit"
@val @scope("Object") external keys: JobIds.idTable => array<abbreviation> = "keys"
@get_index external idFor: (JobIds.idTable, abbreviation) => int = ""
@val @scope("Object") external freeze: 'value => 'value = "freeze"

let category = enumeration([
  TankJob,
  HealerJob,
  Melee,
  PhysicalRanged,
  MagicalRanged,
  Crafter,
  Gatherer,
])
let capabilities =
  enumeration([Stun, Silence, Sleep, Cleanse, Feint, Addle])
  ->array
  ->refineMessage(
    values => values->Set.fromArray->Set.size == values->Array.length,
    "Job capabilities must be unique",
  )
let definition: t<definition> = strict({
  "category": category,
  "limited": boolean()->default(false),
  "capabilities": capabilities,
})
let abbreviations = keys(JobIds.jobIds)
// An enum key in Zod requires each known job and rejects misspelled abbreviations.
let definitions = record(enumeration(abbreviations), definition)
let provenance: t<source> = strict({"revision": text()->matchText(/^[a-f0-9]{40}$/)})
let combatRole = category =>
  switch category {
  | TankJob => Some(CombatRoles.Tank)
  | HealerJob => Some(CombatRoles.Healer)
  | Melee | PhysicalRanged | MagicalRanged => Some(CombatRoles.Dps)
  | Crafter | Gatherer => None
  }

let readJobs = (raw): catalog => {
  let parsed = toml(raw)
  parse(provenance, parsed.source)->ignore
  let definitions = parse(definitions, entriesOnly(parsed, ["source"]))
  let byId =
    abbreviations
    ->Array.map(abbreviation => {
      let definition = definitions->Dict.getUnsafe(abbreviation)
      let id = idFor(JobIds.jobIds, abbreviation)
      let job: job = {
        category: definition.category,
        limited: definition.limited,
        id,
        abbreviation,
        combatRole: combatRole(definition.category),
        capabilities: freeze(definition.capabilities),
      }
      (id, freeze(job))
    })
    ->Map.fromArray
  freeze({get: id => byId->Map.get(id)})
}

let jobs = readJobs(content)
