open EncounterDefinition
open! MadState

let kefka = MadPhase.kefka
let finalUltimaUpsurge_condition = ({state}: context) => state.phase == P5
let settings = MadSettings.settings

let rules =
  MadPhase.rules
  ->Array.concat(MadMysteryMagic.rules)
  ->Array.concat(MadGravenImage.rules)
  ->Array.concat(MadTraps.rules)
  ->Array.concat(MadTowers.rules)
  ->Array.concat(MadPortents.rules)
  ->Array.concat(MadKefkaWings.rules)
  ->Array.concat(MadPathOfLight.rules)
  ->Array.concat(MadBowelsOfAgony.rules)
  ->Array.concat(MadUltimaBlaster.rules)
  ->Array.concat(MadAccretion.rules)
  ->Array.concat(MadBlackHoles.rules)
  ->Array.concat(MadKnockDown.rules)
  ->Array.concat(MadGrandCross.rules)
  ->Array.concat(MadGrandCrossElements.rules)
  ->Array.concat([
    bindAbility({
      id: "final-ultima-upsurge",
      eventKind: StartsUsing,
      match: {source: kefka, abilityId: One("C24A")},
      condition: finalUltimaUpsurge_condition,
      response: bigAoe(),
    }),
  ])

let encounter = define({
  id: "dt-ultimate-dancing-mad",
  zoneId: Zone("553"),
  settings,
  initialState,
  triggers: rules,
})
