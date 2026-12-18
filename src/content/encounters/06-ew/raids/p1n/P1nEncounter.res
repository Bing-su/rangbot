open EncounterDefinition

type effect = {effectId: string, count: string, targetId: string}
type effectContext = {event: effect, world: targetWorld}

@module("#src/content/CombatContext.res.js")
external warnPhysicalBuster: targetContext => bool = "shouldWarnForPhysicalTankBuster"

let source = "Erichthonios"
let cast = castFrom(source)

let encounter = casts(
  ~id="ew-raid-p1n",
  ~zoneId="3EA",
  [
    cast("flail-right", One("6DA2"), goLeft()),
    cast("flail-left", One("6DA3"), goRight()),
    cast("raidwide", Many(["65F4", "65E9", "65EA"]), aoe()),
    bindMarker({
      id: "pitiless-flail-knockback",
      eventKind: HeadMarker,
      match: {markerId: One("0001")},
      condition: isTarget,
      response: knockback(),
    }),
    bindMarker({
      id: "pitiless-flail-stack",
      eventKind: HeadMarker,
      match: {markerId: One("003E")},
      alert: authoredAlert("global.stackMarker"),
    }),
    bindEffect({
      id: "intemperance",
      eventKind: GainsEffect,
      match: {effectId: Many(["AB3", "AB4"])},
      condition: ({event, world}: effectContext) =>
        isTarget({event: {targetId: event.targetId}, world}),
      postRun: ({event}: effectContext) => {
        alerts: [authoredAlert(event.effectId == "AB3" ? "intemperanceRed" : "intemperanceBlue")],
      },
    }),
    onCast(
      "heavy-hand",
      {abilityId: One("65F3"), source},
      tankBuster({}),
      ~options={condition: warnPhysicalBuster},
    ),
    bindEffect({
      id: "aetherchain",
      eventKind: GainsEffect,
      match: {effectId: One("893")},
      postRun: ({event}: effectContext) => {
        alerts: [authoredAlert(event.count == "14C" ? "standOnLight" : "standOnFire")],
      },
    }),
  ],
)
