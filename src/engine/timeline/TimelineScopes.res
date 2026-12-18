type document

@tag("kind")
type condition =
  | @as("literal") Literal({values: array<string>})
  | @as("regex") Regex({values: array<string>, ignoreCase?: bool})

type signalFields = dict<condition>
type signal = {
  kind: string,
  atMs: option<float>,
  afterMs?: float,
  beforeMs: float,
  resumeAtMs: option<float>,
  from: option<string>,
  joinedChoiceId?: string,
  fields: signalFields,
}

external signalTiming: signal => TimelineTime.timing = "%identity"

type recipient
type audience = option<recipient>
type icon
type importance = | @as("low") Low | @as("high") High
type timing = | @as("cast") Cast | @as("impact") Impact

type event = {
  id: string,
  name: string,
  visible: bool,
  atMs: float,
  authoredAtMs: float,
  sourceLine: int,
  sourceOffset: int,
  durationMs: float,
  audience: audience,
  mutable icon?: icon,
  importance: option<importance>,
  timing: option<timing>,
  displayGroup: option<string>,
  shared: bool,
  selected: bool,
  selectionEndMs: option<float>,
  syncs: array<signal>,
}

type timedSignal = {sourceOffset: int, signal: signal}

type phaseExit = {from: string, atMs: float, joinedChoiceId: option<string>}

type sequence = {id: string, events: array<event>, on: array<signal>, syncs: array<timedSignal>}

type merge = {
  events: array<event>,
  @as("when") conditions: array<signal>,
  syncs: array<timedSignal>,
}

type rec branch = {
  @as("id") branchKey: string,
  openMs: float,
  closeMs: float,
  options: array<branchOption>,
  merge: option<merge>,
}
and branchOption = {
  id: string,
  name: option<string>,
  events: array<event>,
  @as("when") conditions: array<signal>,
  syncs: array<timedSignal>,
  requires: array<(string, string)>,
  fallback: bool,
  loops: array<loop>,
}
and loop = {
  @as("id") loopId: string,
  startMs: float,
  everyMs: float,
  count: option<int>,
  sourceOffset: int,
  @as("events") loopEvents: array<event>,
  until: array<signal>,
  @as("syncs") loopSyncs: array<timedSignal>,
  branches: array<branch>,
}

type phase = {
  id: string,
  name: option<string>,
  events: array<event>,
  enter: array<signal>,
  syncs: array<timedSignal>,
  after: array<phaseExit>,
  sequences: array<sequence>,
  branches: array<branch>,
  loops: array<loop>,
}

type events = {events: array<event>}

@tag("kind")
type documentScope =
  | @as("fight") Fight({body: events, phase?: phase})
  | @as("phase") Phase({body: phase, phase: phase})
  | @as("sequence") Sequence({body: sequence, phase: phase})
  | @as("branch") Branch({body: branch, phase: phase, loop: option<loop>})
  | @as("option") Option({body: branchOption, phase: phase, branch: branch, loop: option<loop>})
  | @as("merge") Merge({body: merge, phase: phase, loop: option<loop>})
  | @as("loop") Loop({body: loop, phase: phase})

@get external phases: document => array<phase> = "phases"
external fightEvents: document => events = "%identity"
@get external sequences: phase => array<sequence> = "sequences"
@get external branches: phase => array<branch> = "branches"
@get external loops: phase => array<loop> = "loops"
@get external options: branch => array<branchOption> = "options"
@get external merge: branch => option<merge> = "merge"
@get external opensAt: branch => float = "openMs"
@get external closesAt: branch => float = "closeMs"
@get external optionLoops: branchOption => array<loop> = "loops"
@get external loopBranches: loop => array<branch> = "branches"

let rec addBranch = (scopes, phase, body, loop) => {
  scopes->Array.push(Branch({body, phase, loop}))
  body
  ->options
  ->Array.forEach(option => {
    scopes->Array.push(Option({body: option, phase, branch: body, loop}))
    option->optionLoops->Array.forEach(child => addLoop(scopes, phase, child))
  })
  body->merge->Option.forEach(body => scopes->Array.push(Merge({body, phase, loop})))
}
and addLoop = (scopes, phase, body) => {
  scopes->Array.push(Loop({body, phase}))
  body->loopBranches->Array.forEach(child => addBranch(scopes, phase, child, Some(body)))
}

let timelineScopes = document => {
  let scopes = [Fight({body: fightEvents(document)})]
  document
  ->phases
  ->Array.forEach(phase => {
    scopes->Array.push(Phase({body: phase, phase}))
    phase->sequences->Array.forEach(body => scopes->Array.push(Sequence({body, phase})))
    phase->branches->Array.forEach(body => addBranch(scopes, phase, body, None))
    phase->loops->Array.forEach(body => addLoop(scopes, phase, body))
  })
  scopes
}

@get external branchId: branch => string = "id"
