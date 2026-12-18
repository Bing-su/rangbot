open ZodSchema

type metadata
type recording
type logLanguageChange = {logLanguage: string, inputIndex: float}
type inputs = {
  inputs: array<OrderedInputCodec.source>,
  logLanguageChanges?: array<logLanguageChange>,
}
type codecs = {
  metadata: t<metadata>,
  languageChange: t<logLanguageChange>,
  sizeLimit: t<float>,
  recording: t<recording>,
}

external inputs: recording => inputs = "%identity"

let nonempty = SessionCodecs.nonempty
let logLanguage = SessionCodecs.logLanguage
let contextSchema = SessionCodecs.contextSchema

// The recording starts with session initialization, so it can reproduce earlier mechanic history.
let metadata: t<metadata> = strict({
  "formatVersion": literal(1),
  "revision": nonempty,
  "encounterIds": nonempty->array->readonly,
  "sourceId": nonempty,
  "context": contextSchema,
  "contentLanguage": nonempty,
})
let languageChange: t<logLanguageChange> = strict({
  "logLanguage": logLanguage,
  "inputIndex": finiteNumber()->integral->nonnegativeFloat,
})
let languageChangesAreOrdered = recording => {
  let {inputs, ?logLanguageChanges} = inputs(recording)
  let limit = inputs->Array.length->Int.toFloat
  let previous = ref(-1.0)
  logLanguageChanges->Option.mapOr(true, changes =>
    changes->Array.every(change => {
      let valid = change.inputIndex > previous.contents && change.inputIndex < limit
      previous := change.inputIndex
      valid
    })
  )
}

let replayRecordingSchema: t<recording> =
  metadata
  ->extend({
    "inputs": OrderedInputCodec.inputProtocol->array->readonly,
    "logLanguageChanges": languageChange->array->readonly->optional,
  })
  ->refineMessage(
    languageChangesAreOrdered,
    "Language changes must reference distinct inputs in order",
  )

let replayRecordingSchemas: codecs = {
  metadata,
  languageChange,
  sizeLimit: finiteNumber()->integral->positive,
  recording: replayRecordingSchema,
}

let replayInputs = unknown()->array
