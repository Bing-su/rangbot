open EncounterDefinition
open! FruState
module Rules = FruRules

let blackHalo_postRun = ({event, world}: context) =>
  if world.player.matches(event.targetId) {
    Rules.alert("haloCleaveOnYou")
  } else {
    switch world.player.role() {
    | Some("tank") if event.target != "" =>
      Rules.alerts([
        authoredAlert("haloCleaveOnTarget", ~options={values: dict{"target": event.target}}),
      ])
    | Some("healer" | "dps") => Rules.infoAlert("global.avoidTankCleave")
    | _ => Rules.infoAlert("global.sharedTankBuster")
    }
  }

let rules =
  FruOraclePhase.rules
  ->Array.concat(FruRelativity.rules)
  ->Array.concat(FruApocalypse.rules)
  ->Array.concat([
    onCast("shockwave-pulsar", {abilityId: One("9D5A"), source: oracle}, bigAoe()),
    bindAbility({
      id: "black-halo",
      eventKind: StartsUsing,
      match: {abilityId: One("9D62"), source: oracle},
      postRun: blackHalo_postRun,
    }),
    bindAbility({
      id: "memorys-end",
      eventKind: StartsUsing,
      match: {abilityId: One("9D6C"), source: oracle},
      delayMs: Fixed(5000.0),
      response: bigAoe(),
    }),
  ])
