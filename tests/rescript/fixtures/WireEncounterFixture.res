type kind = StartsUsing
type scope = | @as("encounter") Encounter
type abilityMatch = {abilityId: string}
type selector = {eventKind: kind, match: abilityMatch}
type alert = {instruction: Instruction.scene, messageKey: string}
type rule = {id: string, on: selector, scope: scope, delayMs: float, alert: alert}
type encounter = {timeline: string, encounterLogRules: array<rule>, zoneId: string}

@module("$project/tests/fixtures/synthetic-example/timeline.kdl?raw")
external timeline: string = "default"

// Live and replay use the same scoped rule and its rendered instruction.
let movement: rule = {
  id: "movement",
  on: {eventKind: StartsUsing, match: {abilityId: "ABCD"}},
  scope: Encounter,
  delayMs: 1000.0,
  alert: {instruction: Diagrams.grid3x3({column: 2, north: Top, row: 0}), messageKey: "move"},
}

let example: encounter = {
  timeline,
  encounterLogRules: [movement],
  zoneId: "123",
}
