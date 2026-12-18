let from = source =>
  (id, abilityId, output) =>
    EncounterDefinition.onCast(id, {source, abilityId}, output, ~condition=ObservedCombat.inCombat)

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
    ~condition=ObservedCombat.inCombat,
    ~suppressMs?,
  )
