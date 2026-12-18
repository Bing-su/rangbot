let from = source =>
  (id, abilityId, output) =>
    EncounterDefinition.onCast(id, {source, abilityId}, output, ~condition=ObservedCombat.inCombat)

// Retain a fourth cast as evidence of overflow. Only the finisher or a reset can start a new triple.
let collectTriple = (steps, step) => steps->Array.length >= 4 ? steps : steps->Array.concat([step])

let identifyCaster = (event: EncounterDefinition.rootEvent) =>
  if event.kind == "StartsUsing" {
    event.sourceId
  } else {
    None
  }

let identifyYellOrCaster = (event: EncounterDefinition.rootEvent) =>
  event.kind == "NpcYell" ? event.npcId : identifyCaster(event)

let identifyActionSource = (event: EncounterDefinition.rootEvent) =>
  switch event.kind {
  | "StartsUsing" | "Ability" | "NetworkAOEAbility" => event.sourceId
  | _ => None
  }

let identifyCastOrEffectSource = (event: EncounterDefinition.rootEvent) =>
  switch event.kind {
  | "StartsUsing" | "GainsEffect" => event.sourceId
  | _ => None
  }

let encounter = (~id, ~zones, ~rootActor=identifyCaster, ~resetOn=?, ~initialState=?, triggers) =>
  EncounterDefinition.define({id, zoneId: zones, rootActor, ?resetOn, ?initialState, triggers})

let actionFrom = (source, id, abilityId, output, ~suppressMs=?) =>
  EncounterDefinition.onActionExecution(
    id,
    {source, abilityId: One(abilityId)},
    output,
    ~condition=({world}) => ObservedCombat.inCombat({world: world}),
    ~suppressMs?,
  )
