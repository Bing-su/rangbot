type t<'state, 'patch> = {
  getSnapshot: unit => 'state,
  subscribe: (unit => unit) => unit => unit,
  patch: 'patch => unit,
  update: ('state => 'state) => unit,
  batch: 'result. (unit => 'result) => 'result,
}

@val @scope("Object") external keys: 'object => array<string> = "keys"
@val @scope("Object") external same: (unknown, unknown) => bool = "is"
@val @scope("Object") external merge: (dict<unit>, 'state, 'patch) => 'state = "assign"
external fields: 'value => dict<unknown> = "%identity"

let different = (snapshot, changes) =>
  keys(changes)->Array.some(key =>
    !same(snapshot->fields->Dict.getUnsafe(key), changes->fields->Dict.getUnsafe(key))
  )

let create = initial => {
  let snapshot = ref(initial)
  let listeners = Set.make()
  let depth = ref(0)
  let pending = ref(false)

  let notify = () => {
    if depth.contents == 0 && pending.contents {
      pending := false
      listeners->Set.forEach(listener => listener())
    }
  }
  let publish = next => {
    snapshot := next
    pending := true
    notify()
  }
  let batch = action => {
    depth := depth.contents + 1
    let result = try Ok(action()) catch {
    | error => Error(error)
    }
    depth := depth.contents - 1
    notify()
    switch result {
    | Ok(value) => value
    | Error(JsExn(error)) => JsExn.throw(error)
    | Error(error) => throw(error)
    }
  }

  {
    getSnapshot: () => snapshot.contents,
    subscribe: listener => {
      listeners->Set.add(listener)->ignore
      () => listeners->Set.delete(listener)->ignore
    },
    patch: changes => {
      if different(snapshot.contents, changes) {
        publish(merge(Dict.make(), snapshot.contents, changes))
      }
    },
    update: transform => {
      let next = transform(snapshot.contents)
      if (
        next !== snapshot.contents &&
          (different(snapshot.contents, next) ||
          keys(next)->Array.length != keys(snapshot.contents)->Array.length)
      ) {
        publish(next)
      }
    },
    batch,
  }
}
