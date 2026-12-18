open EncounterDefinition
type state = EnuoPositions.state
type player = {matches: option<string> => bool}
type actor = {matches: string => bool}
type partyMember = {id: string, name: Null.t<string>}
type rosterEvent = {party: array<partyMember>}
type roster = {event: rosterEvent}
type world = {player: player, actor: option<string> => actor, partyRoster: unit => option<roster>}
type flare = {targetId: string}
type flareContext = {state: state, event: flare, world: world}
type marker = {data0?: string}
type markerContext = {event: marker, world: world}
type tether = {id: string, targetId: string}
type tetherContext = {event: tether, world: world}

let boss = "Enuo"
let cast = castFrom(boss)
let info = {severity: Info}

let collectFlare = ({state, event}: flareContext) =>
  state.flareTargets->Array.includes(event.targetId)
    ? state
    : {...state, flareTargets: state.flareTargets->Array.concat([event.targetId])}

let announceFlares = ({state, world}: flareContext): decision<state> => {
  let next = {...state, flareTargets: []}
  if state.flareTargets->Array.length < 2 {
    {state: next, diagnostic: InsufficientEvidence}
  } else {
    let personal = state.flareTargets->Array.some(id => world.player.matches(Some(id)))
    let key = personal ? "tankFlareOnYou" : "awayFromFlares"
    {state: next, alerts: [authoredAlert(key, ~options={...info, durationMs: 6000.0})]}
  }
}

let dimensionZero = ({world, event}: markerContext): decision<state> => {
  let target = world.actor(event.data0)
  let name = world.partyRoster()->Option.flatMap(roster =>
    roster.event.party
    ->Array.find(member => target.matches(member.id))
    ->Option.flatMap(member => member.name->Null.toOption)
  )
  let options = {...info, durationMs: 7700.0}
  let alert = switch name {
  | Some(name) if name != "" =>
    authoredAlert("global.stackOnPlayer", ~options={...options, values: dict{"player": name}})
  | _ =>
    let key = world.player.matches(event.data0) ? "global.stackOnYou" : "global.stackMarker"
    authoredAlert(key, ~options)
  }
  {alerts: [alert]}
}

let encounter = define({
  id: "dt-trial-enuo",
  zoneId: Zone("551"),
  initialState: EnuoPositions.initialState,
  triggers: [
    cast("meteorain", One("C333"), aoe(~options={durationMs: 4700.0}, ())),
    cast("almagest", One("C308"), aoe(~options={durationMs: 5000.0}, ())),
    cast("lightless-world", One("C327"), bigAoe(~options={durationMs: 8300.0}, ())),
    bindAbility({
      id: "deep-freeze",
      eventKind: StartsUsing,
      match: {abilityId: One("C32E"), source: boss},
      delayMs: Fixed(100.0),
      task: {key: _ => "flares", policy: KeepPending},
      updateState: collectFlare,
      postRun: announceFlares,
    }),
    cast("shrouded-holy", One("C32F"), stack(~options={durationMs: 5000.0}, ())),
    bindMarker({
      id: "dimension-zero",
      eventKind: HeadMarker,
      match: {markerId: One("02CF")},
      condition: ({event}: markerContext) => Option.isSome(EncounterActors.playerId(event.data0)),
      postRun: dimensionZero,
    }),
    bindTether({
      id: "endless-chase",
      eventKind: Tether,
      match: {id: Many(["0194", "0195"])},
      condition: ({event, world}: tetherContext) => world.player.matches(Some(event.targetId)),
      postRun: ({event}: tetherContext) => {
        let durationMs = event.id == "0194" ? 13800.0 : 13300.0
        {
          alerts: [
            authoredAlert("chasingPuddle", ~options={...info, durationMs, countdownMs: durationMs}),
          ],
        }
      },
    }),
    cast("meltdown", One("C32A"), callout("baitThenSpread", ~options=info)),
    bindCastExtra({
      id: "silent-torrent",
      eventKind: StartsUsingExtra,
      match: {id: One("C317")},
      alert: authoredAlert("avoidLineEnds"),
    }),
    onCast(
      "looming-emptiness",
      {abilityId: One("C33D"), source: "Looming Shadow"},
      callout("awayFromProximity", ~options=info),
    ),
    bindNameToggle({
      id: "add-spawn",
      eventKind: NameToggle,
      match: {name: "Looming Shadow", toggle: One("01")},
      suppressMs: Fixed(9999000.0),
      alert: authoredAlert("killAdds", ~options=info),
    }),
    bindMapEffect({
      id: "beacon-spawn",
      eventKind: MapEffect,
      match: {flags: One("00020001"), location: One("03")},
      suppressMs: Fixed(9999000.0),
      alert: authoredAlert("killBeacon", ~options=info),
    }),
    ...EnuoPositions.rules,
  ],
})
