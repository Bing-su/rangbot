// Ordered checkpoints are independent of the engine's frame representation.
type checkpoint = {sequence: float, elapsedMs: float, facts: dict<unknown>}
type difference = {
  encounter: string,
  sequence: float,
  elapsedMs: float,
  field: string,
  expected: option<unknown>,
  actual: option<unknown>,
}
@module("node:util") external same: ('a, 'a) => bool = "isDeepStrictEqual"

// A recorded None and a missing checkpoint field carry different information.
let lookup = (facts, key) => facts->Dict.has(key) ? Some(facts->Dict.getUnsafe(key)) : None

let changedField = (expected, actual) => {
  let changed =
    expected->Dict.toArray->Array.find(((key, value)) => !same(Some(value), actual->lookup(key)))
  switch changed {
  | Some((key, _)) => Some(key)
  | None =>
    actual
    ->Dict.toArray
    ->Array.find(((key, _)) => !(expected->Dict.has(key)))
    ->Option.map(((key, _)) => key)
  }
}

let firstDifference = (encounter, expected: array<checkpoint>, actual: array<checkpoint>) => {
  let rec compare = i => {
    let left = expected->Array.get(i)
    let right = actual->Array.get(i)
    switch (left, right) {
    | (None, None) => None
    | (Some(at), None) | (None, Some(at)) =>
      Some({
        encounter,
        sequence: at.sequence,
        elapsedMs: at.elapsedMs,
        field: "frame",
        expected: left->Option.map(Replay.raw),
        actual: right->Option.map(Replay.raw),
      })
    | (Some(a), Some(b)) =>
      let mismatch = (field, expected, actual) => Some({
        encounter,
        sequence: a.sequence,
        elapsedMs: a.elapsedMs,
        field,
        expected,
        actual,
      })
      if a.sequence != b.sequence || a.elapsedMs != b.elapsedMs {
        mismatch(
          "cursor",
          Some(Replay.raw((a.sequence, a.elapsedMs))),
          Some(Replay.raw((b.sequence, b.elapsedMs))),
        )
      } else {
        switch changedField(a.facts, b.facts) {
        | Some(key) => mismatch(key, a.facts->lookup(key), b.facts->lookup(key))
        | None => compare(i + 1)
        }
      }
    }
  }
  compare(0)
}
