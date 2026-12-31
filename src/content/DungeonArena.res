open EncounterDefinition

let openingId = "arena-opening"
let cancelOnOpening: taskCancellation = {triggerId: One(openingId)}

// 7DD can confirm the seal after mechanics have started. Only 7DC opens a pull.
let openingMatch = (rooms): systemMatch => {id: One("7DC"), param1: rooms}
let onOpening = (rooms, ~updateState=?, ()) =>
  bindSystemLog({
    id: openingId,
    eventKind: SystemLogMessage,
    match: openingMatch(rooms),
    ?updateState,
    postRun: _ => {},
  })

let opening = (rooms, initialState) => onOpening(rooms, ~updateState=_ => initialState(), ())
let boundary = rooms => onOpening(rooms, ())
