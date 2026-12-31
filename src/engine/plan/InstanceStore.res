module Index = Belt.Map.String
type t = {plan: MechanicPlan.t, rows: Index.t<RuleTask.local>, count: int}

let create = plan => {plan, rows: Index.empty, count: 0}
let clear = store => create(store.plan)
let get = (store, key) => store.rows->Index.get(key)
let size = store => store.count
let set = (store, key, value) => {
  let count = store.rows->Index.has(key) ? store.count : store.count + 1
  {...store, rows: store.rows->Index.set(key, value), count}
}
let retain = (store, keep) =>
  store.rows->Index.reduce(store, (next, key, row) =>
    keep(row) ? next : {...next, rows: next.rows->Index.remove(key), count: next.count - 1}
  )

let inspect = store => {
  let copy = Map.make()
  store.rows->Index.forEach((key, row) => copy->Map.set(key, row))
  copy
}
