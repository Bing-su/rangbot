open EncounterDefinition

let intemperance = (id, ~red, ~blue) => {
  let colors = matchEffects([("AB3", red), ("AB4", blue)])
  bindEffect({
    id,
    eventKind: GainsEffect,
    match: {effectId: Many(colors.keys)},
    condition: isEffectTarget,
    postRun: ({event}: targetedEffectContext) => announce(colors.require(event.effectId)),
  })
}

type chain = {count: string}
type chainContext = {event: chain}
let aetherchain = id =>
  bindEffect({
    id,
    eventKind: GainsEffect,
    match: {effectId: One("893")},
    postRun: ({event}: chainContext) =>
      announce(event.count == "14C" ? "standOnLight" : "standOnFire"),
  })
