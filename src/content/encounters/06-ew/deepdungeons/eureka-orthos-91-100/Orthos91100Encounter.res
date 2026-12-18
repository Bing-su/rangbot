open EncounterDefinition

type temperature = Fire | Ice
type state = {temperature: Null.t<OrthosFloor.effectReference>}
type context<'event> = OrthosFloor.context<state, 'event>

@module("#src/content/Responses.res.js")
external isTemperatureTarget: context<OrthosFloor.effectReference> => bool = "isYou"

let excalibur = "Excalibur"
let cast = castFrom(excalibur)
let systemGamma = castFrom("Orthosystem γ")
let orthotaur = castFrom("Servomechanical Orthotaur")
let orthochimera = castFrom("Servomechanical Orthochimera")
let sphinx = castFrom("Orthos Sphinx")

let initialState = () => {temperature: Null.null}

let temperatureWarning = ({state, world}: context<'event>, forge): decision<state> =>
  // Paradoxum invalidates the last gain. A loss or expired duration also ends it.
  switch state.temperature->Null.toOption {
  | Some(effect) if OrthosFloor.isActive(world, effect, None) =>
    let temperature = effect.effectId == "D52" ? Fire : Ice
    let key = switch forge {
    | Some(forge) if forge != temperature => "avoidLines"
    | _ => temperature == Fire ? "getHitByIce" : "getHitByFire"
    }
    {alerts: [authoredAlert(key)]}
  | _ => {
      diagnostic: InsufficientEvidence,
      alerts: Option.isNone(forge) ? [] : [authoredAlert("checkTemperature")],
    }
  }

let temperatureCast = (id, abilityId, forge) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId, source: excalibur},
    postRun: context => temperatureWarning(context, forge),
  })

let encounter = OrthosFloor.restarting(
  ~id="ew-deep-dungeon-eureka-orthos-91-100",
  ~zoneId="454",
  ~initialState,
  [
    onCast(
      "aetherochemical-cannon",
      {abilityId: One("81B0"), source: "Orthos Mining Drone"},
      getBehind(),
    ),
    systemGamma("high-voltage", One("806E"), interruptOrOut()),
    systemGamma("repelling-cannons", One("806D"), callout("global.getOut")),
    systemGamma("ring-cannon", One("806C"), callout("global.getIn")),
    onCast(
      "aetherochemical-laser",
      {abilityId: One("8074"), source: "Orthosystem α"},
      getBehind(),
    ),
    onCast(
      "self-detonate",
      {abilityId: One("806A"), source: "Orthodrone"},
      callout("global.getOut"),
    ),
    onCast(
      "citadel-buster",
      {abilityId: One("8084"), source: "Orthos Motherbit"},
      callout("global.awayFromFront"),
    ),
    orthotaur("32-tonze-swipe", One("8099"), callout("global.awayFromFront")),
    orthotaur("128-tonze-swing", One("809A"), callout("global.getOut")),
    orthochimera("engulfing-ice", One("808A"), goLeft()),
    orthochimera("dragon-breath", One("808B"), goRight()),
    orthochimera("scorpion-sting", One("808C"), callout("global.goFront")),
    orthochimera("ram-voice", One("808D"), callout("global.getOut")),
    orthochimera("dragon-voice", One("808E"), callout("global.getUnder")),
    onCast("laserblade", {abilityId: One("8070"), source: "Orthos Mithridates"}, getBehind()),
    sphinx("naked-soul", One("8093"), callout("global.lookAway")),
    sphinx("swinge", One("8091"), getBehind()),
    onCast(
      "rotoswipe",
      {abilityId: One("807D"), source: "Orthonaught"},
      callout("global.awayFromFront"),
    ),
    onCast(
      "pounce-errant",
      {abilityId: One("8078"), source: "Orthos Zaghnal"},
      awayFrom(authoredAlert("global.spread")),
    ),
    onCast(
      "allagan-fear",
      {abilityId: One("8080"), source: "Orthos Fitter"},
      callout("global.lookAway"),
    ),
    cast("empty-souls-caliber", One("7A60"), callout("global.getUnder")),
    cast("solid-souls-caliber", One("7A5F"), callout("global.getOut")),
    cast("caliburni", One("7A65"), getBehind()),
    bindAbility({
      id: "paradoxum",
      eventKind: StartsUsing,
      match: {abilityId: One("7A79"), source: excalibur},
      updateState: _ => initialState(),
      response: aoe(),
    }),
    bindEffect({
      id: "paradoxum-temperature",
      eventKind: GainsEffect,
      match: {effectId: Many(["D52", "D53"])},
      condition: isTemperatureTarget,
      updateState: ({event}: context<OrthosFloor.effectReference>) => {
        let {effectId, sourceId, targetId} = event
        let evidence: OrthosFloor.effectReference = {effectId, sourceId, targetId}
        {temperature: Null.make(evidence)}
      },
    }),
    temperatureCast("thermal-divide", Many(["7A75", "7A76"]), None),
    temperatureCast("flameforge", One("7A61"), Some(Fire)),
    temperatureCast("frostforge", One("7A62"), Some(Ice)),
  ],
)
