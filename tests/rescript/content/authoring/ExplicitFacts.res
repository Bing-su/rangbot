open EncounterDefinition
open FactLab
module Input = LabMechanics

let sally = mechanic("models", registry => {
  let sequence = remember(registry, triple(Input.models))
  [
    Local.listen(
      Input.finishers,
      ~resolve=(memory, reverse) => {
        let {steps, cleared} = sequence(memory)
        switch steps {
        | Some(values) => Input.sequence(cleared, reverse, values)
        | None => {state: cleared, diagnostic: InsufficientEvidence}
        }
      },
      (),
    ),
  ]
})

let darkLight = (~round=?, ()) =>
  mechanic("dark-light", ~round?, registry => {
    let colors = remember(registry, byTarget(Input.colors))
    let pairs = remember(registry, partners(Input.pairs))
    [
      Local.listen(
        Input.pairs,
        ~afterFirstMs=500.0,
        ~resolve=(memory, _) =>
          switch (colors(memory)(Input.me), pairs(memory)(Input.me)) {
          | (Some(color), Some(pair)) => Input.partner(color, pair)
          | _ => {diagnostic: InsufficientEvidence}
          },
        (),
      ),
    ]
  })

let replication = mechanic("replication", registry => {
  let consistent = remember(registry, consistent(Input.marks))
  [
    Local.listen(
      Input.marks,
      ~afterFirstMs=1300.0,
      ~resolve=(memory, _) =>
        consistent(memory)
          ? announce("consistent")
          : announce("uncertain", ~diagnostic=InsufficientEvidence),
      (),
    ),
  ]
})
