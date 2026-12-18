type options = {condition: ObservedCombat.context => bool}

@module("#src/content/CastAuthoring.res.js")
external castFrom: (
  string,
  options,
) => (
  string,
  EncounterDefinition.abilities,
  EncounterDefinition.castOutput,
) => EncounterDefinition.trigger = "castsFrom"

let from = source => castFrom(source, {condition: ObservedCombat.inCombat})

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
  EncounterDefinition.onActionEffect(
    id,
    {source, abilityId: One(abilityId)},
    output,
    ~options={condition: ObservedCombat.inCombat},
    ~suppressMs?,
  )
