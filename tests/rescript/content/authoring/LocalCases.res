open EncounterDefinition
open LocalMechanic
module Input = LabMechanics

let sally = consumeTriple("models", Input.models, Input.finishers, Input.sequence)

let darkLight = (~round=?, ()) => {
  let (color, rememberColor) = column("color")
  let (bond, connect) = partners("bond")
  let resolve = (memory, _) =>
    switch (color(memory, Input.me), bond(memory, Input.me)) {
    | (Some(color), Some(pair)) => Input.partner(color, pair)
    | _ => {diagnostic: InsufficientEvidence}
    }
  mechanic(
    "dark-light",
    ~round?,
    [
      listen(Input.colors, ~write=rememberColor, ()),
      listen(Input.pairs, ~write=connect, ~afterFirstMs=500.0, ~resolve, ()),
    ],
  )
}

let replication = {
  let (consistent, record) = consistentByTarget("mark")
  let resolve = (memory, _) =>
    consistent(memory)
      ? announce("consistent")
      : announce("uncertain", ~diagnostic=InsufficientEvidence)
  mechanic("replication", [listen(Input.marks, ~write=record, ~afterFirstMs=1300.0, ~resolve, ())])
}
