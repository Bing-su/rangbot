module Index = Belt.Map.String
type t = {byId: Index.t<Actor.t>}
@module("immer") external freezeTree: (t, bool) => t = "freeze"

// Freeze the new path only. Shared subtrees already belong to immutable worlds.
let publish = tree => freezeTree({byId: tree}, true)
let empty = publish(Index.empty)
type state = {records: t, issues: array<Actor.Job.issue>}
let emptyIssues: array<Actor.Job.issue> = WorldLog.freeze([])
let initial: state = WorldLog.freeze({records: empty, issues: emptyIssues})

let read = (store, id) => store.byId->Index.get(id)->Option.getOr(Actor.empty)
let write = (store, id, row) => publish(store.byId->Index.set(id, row))

let job = (store, id) => read(store, id).job
let position = (store, id) => read(store, id).position
let effects = (store, id) => read(store, id).effects
let snapshots = (store, id) => read(store, id).snapshots
let assign = (store, id, job) => write(store, id, {...read(store, id), job})
let move = (store, id, position) => write(store, id, {...read(store, id), position})
let setEffects = (store, id, effects) => write(store, id, {...read(store, id), effects})
let setSnapshots = (store, id, snapshots) => write(store, id, {...read(store, id), snapshots})

let clearStatus = (store, id) => {
  let row = read(store, id)
  switch (row.effects, row.snapshots) {
  | (None, None) => store
  | _ => write(store, id, {job: ?row.job, position: ?row.position})
  }
}

let jobs = store =>
  store.byId->Index.toArray->Array.filterMap(((id, row)) => row.job->Option.map(job => (id, job)))
let clearJobs = store => {
  let byId = store.byId->Index.reduce(store.byId, (index, id, row) =>
    switch (row.job, row.position, row.effects, row.snapshots) {
    | (None, _, _, _) => index
    | (_, None, None, None) => index->Index.remove(id)
    | _ => index->Index.set(id, {...row, job: ?None})
    }
  )
  byId === store.byId ? store : publish(byId)
}
