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
type sequences = Set.t<string>
type actions = Map.t<string, sequences>

type history = Map.t<string, actions>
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

@new external copyHistory: history => history = "Map"
@new external copyActions: option<actions> => actions = "Map"
@new external copySequences: option<sequences> => sequences = "Set"

let actionExecutionIdentity = (event: fields): identity => (
  HexFields.hexKey(event.sourceId),
  HexFields.hexKey(event.abilityId),
  HexFields.hexKey(event.actionSequence),
)

let actionExecutionKey = event => {
  let (source, ability, sequence) = actionExecutionIdentity(event)
  source ++ ":" ++ ability ++ ":" ++ sequence
}

let firstExecution = (
  history: history,
  event: effect,
  (sourceId, abilityId, sequence): identity,
): observation => {
  let actions = history->Map.get(sourceId)
  let sequences = actions->Option.flatMap(actions => actions->Map.get(abilityId))
  if sequences->Option.mapOr(false, sequences => sequences->Set.has(sequence)) {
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
    let nextSequences = copySequences(sequences)
    nextSequences->Set.add(sequence)
    let nextActions = copyActions(actions)
    nextActions->Map.set(abilityId, nextSequences)
    let nextHistory = copyHistory(history)
    nextHistory->Map.set(sourceId, nextActions)
    {history: nextHistory, execution: Some(observed)}
  }
}
