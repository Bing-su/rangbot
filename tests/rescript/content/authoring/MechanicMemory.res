module Triple = {
  type t<'a> =
    | Empty
    | First('a)
    | Second('a, 'a)
    | Complete('a, 'a, 'a)
    | Overflow

  let add = (seen, value) =>
    switch seen {
    | Empty => First(value)
    | First(a) => Second(a, value)
    | Second(a, b) => Complete(a, b, value)
    | Complete(_) | Overflow => Overflow
    }
}

module ByTarget = {
  type t<'a> = dict<'a>
  let set = (values, (id, value)) => {
    let next = Dict.copy(values)
    next->Dict.set(id, value)
    next
  }
  let connect = (pairs, (a, b, distance)) => {
    let next = Dict.copy(pairs)
    next->Dict.set(a, (b, distance))
    next->Dict.set(b, (a, distance))
    next
  }
  let lookup = (values, id) => values->Dict.get(id)
}

module Evidence = {
  type t<'a> = {values: ByTarget.t<'a>, conflicting: bool}
  let empty = () => {values: dict{}, conflicting: false}
  let record = (state, (id, value)) =>
    switch ByTarget.lookup(state.values, id) {
    | Some(old) if old == value => state
    | previous => {
        values: ByTarget.set(state.values, (id, value)),
        conflicting: state.conflicting || Option.isSome(previous),
      }
    }
}
