open EncounterDefinition

type state = {orbCount: int, fireOrb: Null.t<int>, bioOrb: Null.t<int>}
type cast = {abilityId: string}
type context = {event: cast, state: state}

let initialState = () => {orbCount: 0, fireOrb: Null.null, bioOrb: Null.null}
let minduruva = "Minduruva"
let sanduruva = "Sanduruva"
let cinduruva = castFrom("Cinduruva")

let orbAlert = (key, durationMs, number) =>
  authoredAlert(key, ~options={durationMs: durationMs})->withValues(
    dict{"num": Numeric(Int.toFloat(number))},
  )

let manusyaElement = ({state, event}: context): decision<state> => {
  let fire = state.fireOrb->Null.toOption
  let bio = state.bioOrb->Null.toOption
  let duration = Option.isSome(fire) || Option.isSome(bio) ? 12000.0 : 3000.0
  let alert = switch (event.abilityId, fire, bio) {
  | ("6291", _, Some(number)) => Some(orbAlert("fireThenBio", duration, number))
  | ("6291", _, None) => Some(authoredAlert("global.getUnder", ~options={durationMs: duration}))
  | ("6294", Some(number), _) => Some(orbAlert("bioThenFire", duration, number))
  | ("6294", None, _) => Some(authoredAlert("global.getBehind", ~options={durationMs: duration}))
  | (_, Some(number), _) => Some(orbAlert("fireOrb", duration, number))
  | (_, None, Some(number)) => Some(orbAlert("bioOrb", duration, number))
  | _ => None
  }
  switch alert {
  | Some(alert) => {alerts: [alert]}
  | None => {}
  }
}

let countTransmutes = ({state, event}: context) => {
  let orbCount = state.orbCount + 1
  {
    orbCount,
    fireOrb: event.abilityId == "629A" ? Null.make(orbCount) : state.fireOrb,
    bioOrb: event.abilityId == "631D" ? Null.make(orbCount) : state.bioOrb,
  }
}

let encounter = define({
  id: "ew-dungeon-the-tower-of-zot",
  zoneId: Zone("3B8"),
  initialState,
  triggers: [
    onCast("minduruva-bio", {abilityId: Many(["62A9", "62CA"]), source: minduruva}, tankBuster({})),
    bindAbility({
      id: "count-transmutes",
      eventKind: StartsUsing,
      match: {abilityId: Many(["629A", "631B", "631C", "631D"]), source: minduruva},
      updateState: countTransmutes,
    }),
    bindAbility({
      id: "manusya-element",
      eventKind: StartsUsing,
      match: {abilityId: Many(["6291", "6292", "6293", "6294"]), source: minduruva},
      postRun: manusyaElement,
    }),
    bindAbility({
      id: "dhrupad-reset",
      eventKind: StartsUsing,
      match: {abilityId: One("629C"), source: minduruva},
      updateState: _ => initialState(),
    }),
    onCast(
      "sanduruva-isitva",
      {abilityId: Many(["62A9", "62C0"]), source: sanduruva},
      tankBuster({}),
    ),
    onActionEffect(
      "manusya-berserk",
      {abilityId: Many(["62A1", "62BC"]), source: sanduruva, targetIndex: 0},
      callout("emptySpot", ~options={severity: Info}),
    ),
    onCast(
      "manusya-confuse",
      {abilityId: One("62A5"), source: sanduruva},
      callout("stillClone", ~options={severity: Info}),
    ),
    cinduruva("samsara", One("62B9"), aoe()),
    cinduruva("cinduruva-isitva", One("62A9"), tankBuster({})),
    cinduruva("delta-thunder-stack", One("62B8"), stack()),
  ],
})
