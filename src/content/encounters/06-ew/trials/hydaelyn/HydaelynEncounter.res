open EncounterDefinition

type crystal = | @as("spread") Spread | @as("partyStack") PartyStack
external crystalKey: crystal => string = "%identity"
type state = {crystal: Null.t<crystal>}
type position = GetIn | GetOut | Check
type stateContext = {state: state}
type crystalEvent = {abilityId: string}
type crystalContext = {event: crystalEvent}
type holyMarker = {count: string}
type mantleContext = {state: state, event: holyMarker}

let source = "Hydaelyn"
let cast = castFrom(source)
let echo = "Echo of Hydaelyn"
let resetCrystal = (): state => {crystal: Null.null}

let resolveMantle = (state: state, position): decision<state> => {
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
  {state: resetCrystal(), alerts: [alert]}
}

let encounter = define({
  id: "ew-trial-hydaelyn",
  zoneId: Zone("3E3"),
  initialState: resetCrystal,
  triggers: [
    cast("radiance", Many(["65D7", "65D8", "65D0"]), aoe()),
    bindAbility({
      id: "crystallize",
      eventKind: ActionEffect,
      match: {abilityId: Many(["659C", "659E"]), source},
      suppressMs: Fixed(1000.0),
      postRun: ({event}: crystalContext) => {
        let crystal = event.abilityId == "659C" ? Spread : PartyStack
        {
          state: {crystal: Null.make(crystal)},
          alerts: [
            authoredAlert(
              "crystallize",
              ~options={severity: Info, values: dict{"crystal": crystalKey(crystal)}},
            ),
          ],
        }
      },
    }),
    bindAbility({
      id: "dawn-mantle",
      eventKind: StartsUsing,
      match: {abilityId: One("6C0C"), source},
      delayMs: Fixed(7400.0),
      task: {policy: ReplacePending, cancelOn: {triggerId: One("holy-marker")}},
      // A missing marker can also mean the matching cast was missed.
      postRun: ({state}: stateContext) => resolveMantle(state, Check),
    }),
    bindCountedEffect({
      id: "holy-marker",
      eventKind: GainsEffect,
      match: {effectId: One("8E1"), source, count: Many(["1B4", "1B5"])},
      delayMs: Fixed(2500.0),
      task: {policy: ReplacePending},
      postRun: ({state, event}: mantleContext) =>
        resolveMantle(state, event.count == "1B5" ? GetIn : GetOut),
    }),
    cast("mousas-scorn", One("65D6"), sharedTankBuster()),
    bindAbility({
      id: "exodus",
      eventKind: ActionEffect,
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
      ~options={condition: isTarget},
    ),
    bindAbility({
      id: "parhelic-circle",
      eventKind: StartsUsing,
      match: {abilityId: One("65AC"), source},
      updateState: _ => resetCrystal(),
      alert: authoredAlert("avoidLineEnds", ~options={durationMs: 9000.0}),
    }),
    cast("echoes", Many(["65B5", "65B6", "65B7"]), callout("echoes", ~options={severity: Info})),
  ],
})
