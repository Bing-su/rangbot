open EncounterDefinition
open ObservationLab
open LabMechanics

type models = {seen: array<string>}
let empty = () => {seen: []}
let sally = {
  initial: empty,
  rules: [
    collect("model", models, (state, step) => {seen: HuntCasts.collectTriple(state.seen, step)}),
    decide("finish", finishers, (state, reverse) =>
      switch state.seen {
      | [a, b, c] => sequence(empty(), reverse, (a, b, c))
      | _ => {state: empty(), diagnostic: InsufficientEvidence}
      }
    ),
  ],
}

type assignments = {colors: dict<string>, bonds: dict<(string, string)>}
let darkLight = {
  initial: () => {colors: dict{}, bonds: dict{}},
  rules: [
    collect("color", colors, (state, (id, color)) => {
      let colors = Dict.copy(state.colors)
      colors->Dict.set(id, color)
      {...state, colors}
    }),
    observe(
      "pair",
      pairs,
      ~collect=(state, (a, b, distance)) => {
        let bonds = Dict.copy(state.bonds)
        bonds->Dict.set(a, (b, distance))
        bonds->Dict.set(b, (a, distance))
        {...state, bonds}
      },
      ~timing=AfterFirst(500.0),
      ~decide=(state, _) =>
        switch (state.colors->Dict.get(me), state.bonds->Dict.get(me)) {
        | (Some(color), Some(bond)) => partner(color, bond)
        | _ => {diagnostic: InsufficientEvidence}
        },
      (),
    ),
  ],
}

type evidence = {seenMarks: dict<string>, conflict: bool}
let replication = {
  initial: () => {seenMarks: dict{}, conflict: false},
  rules: [
    observe(
      "mark",
      marks,
      ~collect=(state, (id, mark)) => {
        let previous = state.seenMarks->Dict.get(id)
        let seenMarks = Dict.copy(state.seenMarks)
        seenMarks->Dict.set(id, mark)
        {seenMarks, conflict: state.conflict || previous->Option.mapOr(false, old => old != mark)}
      },
      ~timing=AfterFirst(1300.0),
      ~decide=(state, _) =>
        state.conflict
          ? announce("uncertain", ~diagnostic=InsufficientEvidence)
          : announce("consistent"),
      (),
    ),
  ],
}
