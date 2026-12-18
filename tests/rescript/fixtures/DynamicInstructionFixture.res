// Cast duration selects the fixture's direction.
type cast = {castTimeMs: float}
type visual = {messageKey: string, instruction?: Instruction.scene}
let plan = (destination, messageKey): visual => {
  instruction: Diagrams.screen([
    Marker({position: {x: 0.5, y: 0.5}, radius: 0.16, role: Danger}),
    Marker({position: {x: destination, y: 0.3}, radius: 0.1, role: Safe}),
    Path({points: [{x: 0.5, y: 0.9}, {x: destination, y: 0.3}], role: Safe, width: 0.03}),
  ]),
  messageKey,
}
let visualForCast = event =>
  switch event.castTimeMs {
  | 3000.0 => plan(0.2, "moveLeft")
  | 5000.0 => plan(0.8, "moveRight")
  | _ => {messageKey: "directionUnknown"}
  }

type castEvent = StartsUsing
type scope = | @as("encounter") Encounter
type matcher = {abilityId: string}
type selector = {eventKind: castEvent, match: matcher}
type context = {event: cast}
type decision = {alerts: array<visual>}
type rule = {
  id: string,
  on: selector,
  scope: scope,
  delayMs: float,
  postRun: context => decision,
}
type definition = {
  messageContract: dict<array<string>>,
  timeline: string,
  encounterLogRules: array<rule>,
  zoneId: string,
}

let dynamic: definition = {
  messageContract: dict{"directionUnknown": [], "moveLeft": [], "moveRight": []},
  timeline: `timeline 2 "Dynamic instructions" { start "StartsUsing" id="ABCD";}`,
  encounterLogRules: [
    {
      id: "direction",
      on: {eventKind: StartsUsing, match: {abilityId: "ABCD"}},
      scope: Encounter,
      delayMs: 1000.0,
      // A later cast must not replace the continuation's original event.
      postRun: ({event}) => {alerts: [visualForCast(event)]},
    },
  ],
  zoneId: "123",
}
