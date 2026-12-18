type fields = {sourceId: string, abilityId: string, actionSequence: string}

type effect = {
  sourceId: string,
  source: string,
  abilityId: string,
  ability: string,
  actionSequence: string,
  time: string,
}

type identity = (string, string, string)
// Replay branches retain earlier snapshots. Share unchanged tree nodes instead
// of copying every sequence for the same action on each new observation.
module History = Belt.Set.String
type history = History.t
let emptyHistory = History.empty

type executionKind = ActionExecution

type execution = {
  kind: executionKind,
  sourceId: string,
  source: string,
  abilityId: string,
  ability: string,
  actionSequence: string,
  time: string,
}

type observation = {history: history, execution: option<execution>}

let executionSchema: ZodSchema.t<execution> = {
  open ZodSchema
  let hex = text()->matchText(HexFields.hexDigits)
  strict({
    "kind": literal("ActionExecution"),
    "sourceId": LogHexSchema.field(hex, 8),
    "source": text(),
    "abilityId": LogHexSchema.field(hex->transform(String.toUpperCase), 0),
    "ability": text(),
    "actionSequence": LogHexSchema.field(LogCodecFields.clone(hex), 0),
    "time": LogWireFields.time,
  })
}

let actionExecutionIdentity = (event: fields): identity => (
  HexFields.hexKey(event.sourceId),
  HexFields.hexKey(event.abilityId),
  HexFields.hexKey(event.actionSequence),
)

let identityKey = ((source, ability, sequence): identity) =>
  source ++ ":" ++ ability ++ ":" ++ sequence

let actionExecutionKey = event => identityKey(actionExecutionIdentity(event))

let firstExecution = (history: history, event: effect, identity: identity): observation => {
  let key = identityKey(identity)
  if history->History.has(key) {
    {history, execution: None}
  } else {
    let observed: execution = {
      kind: ActionExecution,
      sourceId: event.sourceId,
      source: event.source,
      abilityId: event.abilityId,
      ability: event.ability,
      actionSequence: event.actionSequence,
      time: event.time,
    }
    {history: history->History.add(key), execution: Some(observed)}
  }
}
