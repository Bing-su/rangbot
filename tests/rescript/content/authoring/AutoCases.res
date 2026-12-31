open EncounterDefinition
open AutoFacts
module Input = LabMechanics

let sally = mechanic(
  "models",
  [
    on(Input.finishers, ~using=Facts.triple(Input.models), ({steps, cleared}, reverse) =>
      switch steps {
      | Some(values) => Input.sequence(cleared, reverse, values)
      | None => {state: cleared, diagnostic: InsufficientEvidence}
      }
    ),
  ],
)

let myColor = at(Facts.byTarget(Input.colors), Input.me)
let myPartner = at(Facts.partners(Input.pairs), Input.me)
let darkLight = (~round=?, ()) =>
  mechanic(
    "dark-light",
    ~round?,
    [
      on(Input.pairs, ~using=both(myColor, myPartner), ~afterFirstMs=500.0, (assignment, _) =>
        switch assignment {
        | (Some(color), Some(pair)) => Input.partner(color, pair)
        | _ => {diagnostic: InsufficientEvidence}
        }
      ),
    ],
  )

let replication = mechanic(
  "replication",
  [
    on(Input.marks, ~using=Facts.consistent(Input.marks), ~afterFirstMs=1300.0, (consistent, _) =>
      consistent ? announce("consistent") : announce("uncertain", ~diagnostic=InsufficientEvidence)
    ),
  ],
)
