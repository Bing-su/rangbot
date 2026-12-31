open EncounterDefinition
open ObservationLab
open MechanicMemory
module Input = LabMechanics

type sequence = {steps: Triple.t<string>}
let empty = () => {steps: Triple.Empty}
let remember = (state, step) => {steps: Triple.add(state.steps, step)}
let finish = (state, reverse) =>
  switch state.steps {
  | Complete(a, b, c) => Input.sequence(empty(), reverse, (a, b, c))
  | Empty | First(_) | Second(_) | Overflow => {state: empty(), diagnostic: InsufficientEvidence}
  }
let sally = {
  initial: empty,
  rules: [collect("model", Input.models, remember), decide("finish", Input.finishers, finish)],
}

type assignment = {colors: ByTarget.t<string>, bonds: ByTarget.t<(string, string)>}
let unassigned = () => {colors: dict{}, bonds: dict{}}
let color = (state, entry) => {...state, colors: ByTarget.set(state.colors, entry)}
let link = (state, entry) => {...state, bonds: ByTarget.connect(state.bonds, entry)}
let resolve = (state, _) =>
  switch (ByTarget.lookup(state.colors, Input.me), ByTarget.lookup(state.bonds, Input.me)) {
  | (Some(color), Some(bond)) => Input.partner(color, bond)
  | _ => {diagnostic: InsufficientEvidence}
  }
let darkLight = {
  initial: unassigned,
  rules: [
    collect("color", Input.colors, color),
    observe("pair", Input.pairs, ~collect=link, ~timing=AfterFirst(500.0), ~decide=resolve, ()),
  ],
}
let assess = (evidence: Evidence.t<string>, _) =>
  evidence.conflicting
    ? announce("uncertain", ~diagnostic=InsufficientEvidence)
    : announce("consistent")
let replication = {
  initial: Evidence.empty,
  rules: [
    observe(
      "mark",
      Input.marks,
      ~collect=Evidence.record,
      ~timing=AfterFirst(1300.0),
      ~decide=assess,
      (),
    ),
  ],
}
