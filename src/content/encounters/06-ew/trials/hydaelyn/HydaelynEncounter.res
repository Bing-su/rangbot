open EncounterDefinition

type crystal = | @as("spread") Spread | @as("partyStack") PartyStack
let crystalKey = (value: crystal) => (value :> string)
type state = {crystal: Null.t<crystal>}
type position = GetIn | GetOut | Check
type crystalEvent = {abilityId: string}
type crystalContext = Mechanic.context<state, crystalEvent>
type holyMarker = {count: string}
type mantleContext = Mechanic.context<state, holyMarker>

let source = "Hydaelyn"
let cast = castFrom(source)
let echo = "Echo of Hydaelyn"
let crystals = matchAbility([("659C", Spread), ("659E", PartyStack)])
let resetCrystal = (): state => {crystal: Null.null}

let resolveMantle = (state: state, position): Mechanic.decision<state> => {
  let (fallbackKey, direction) = switch position {
  | Check => ("checkMantle", "check")
  | GetIn => ("global.getIn", "getIn")
  | GetOut => ("global.getOut", "getOut")
  }
  let alert = switch state.crystal->Null.toOption {
  | None => authoredAlert(fallbackKey, ~options={durationMs: 3500.0})
  | Some(crystal) =>
    authoredAlert(
      "mantle",
      ~options={
        durationMs: 6500.0,
        speechKey: "mantleSpeech",
        values: dict{"position": direction, "crystal": crystalKey(crystal)},
      },
    )
  }
  {localState: resetCrystal(), alerts: [alert]}
}

let encounter = define({
  id: "ew-trial-hydaelyn",
  zoneId: Zone("3E3"),
  triggers: [
    cast("radiance", Many(["65D7", "65D8", "65D0"]), aoe()),
    Mechanic.make(
      ~id="crystal-mantle",
      ~initial=resetCrystal,
      [
        Mechanic.execution({
          id: "crystallize",
          match: {abilityId: Many(crystals.keys), source},
          suppressMs: 1000.0,
          postRun: ({event}: crystalContext) => {
            let crystal = crystals.require(event.abilityId)
            {
              localState: {crystal: Null.make(crystal)},
              alerts: [
                authoredAlert(
                  "crystallize",
                  ~options={severity: Info, values: dict{"crystal": crystalKey(crystal)}},
                ),
              ],
            }
          },
        }),
        Mechanic.cast({
          id: "dawn-mantle",
          match: {abilityId: One("6C0C"), source},
          delayMs: Fixed(7400.0),
          task: {policy: ReplacePending, cancelOn: {triggerId: One("holy-marker")}},
          // A missing marker can also mean the matching cast was missed.
          postRun: ({localState}) => resolveMantle(localState, Check),
        }),
        Mechanic.countedGain({
          id: "holy-marker",
          match: {effectId: One("8E1"), source, count: Many(["1B4", "1B5"])},
          delayMs: Fixed(2500.0),
          task: {policy: ReplacePending},
          postRun: ({localState, event}: mantleContext) =>
            resolveMantle(localState, event.count == "1B5" ? GetIn : GetOut),
        }),
        Mechanic.cast({
          id: "parhelic-circle",
          match: {abilityId: One("65AC"), source},
          preRun: _ => resetCrystal(),
          alert: authoredAlert("avoidLineEnds", ~options={durationMs: 9000.0}),
        }),
      ],
    ),
    cast("mousas-scorn", One("65D6"), sharedTankBuster()),
    bindExecution({
      id: "exodus",
      eventKind: ActionExecution,
      match: {abilityId: One("65BB"), source},
      delayMs: Fixed(5000.0),
      task: {policy: KeepPending},
      response: aoe(),
    }),
    cast("heros-sundering", One("65D5"), tankCleave(~options={severity: Alert}, ())),
    onCast(
      "echo-crystalline-stone",
      {abilityId: One("6C59"), source: echo},
      callout("crystal.partyStack"),
    ),
    onCast(
      "echo-crystalline-blizzard",
      {abilityId: One("6C5A"), source: echo},
      spread(~options={severity: Alert}, ()),
      ~condition=isTarget,
    ),
    cast("echoes", Many(["65B5", "65B6", "65B7"]), callout("echoes", ~options=info)),
  ],
})
