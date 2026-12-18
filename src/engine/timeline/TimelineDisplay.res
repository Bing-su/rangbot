open TimelineState

type eventKind = | @as("event") Event
type choiceKind = | @as("choice") Choice
type markerKind =
  | @as("merge") Merge
  | @as("loop") Loop
  | @as("truncated") Truncated
  | @as("error") Error
  | @as("waiting") Waiting

type eventFields = {
  id: string,
  eventId: string,
  name: string,
  icon: option<TimelineScopes.icon>,
  audience: TimelineScopes.audience,
  importance: option<TimelineScopes.importance>,
  timing: option<TimelineScopes.timing>,
  remainingMs: float,
  durationMs: float,
  active: bool,
  relative: bool,
  originBasis: predictionOrigin,
  route: predictionRoute,
  mutable displayGroup?: string,
  mutable loopMember?: bool,
  mutable group?: string,
}
type eventRow = {...eventFields, kind: eventKind}

type choiceOption = {
  name: option<string>,
  id: string,
  number: int,
  unresolved: bool,
  actions: array<eventRow>,
  omitted: int,
}
type choiceFields = {
  id: string,
  selectionId: option<string>,
  options: array<choiceOption>,
}
type choice = {...choiceFields, kind: choiceKind}

type markerFields = {
  id: string,
  iteration?: int,
  totalIterations?: int,
  loopPreview?: bool,
  relative?: bool,
  group?: string,
}
type marker = {...markerFields, kind: markerKind}

@tag("kind")
type displayRow =
  | @as("event") EventRow({...eventFields})
  | @as("choice") ChoiceRow({...choiceFields})
  | @as("merge") MergeRow({...markerFields})
  | @as("loop") LoopRow({...markerFields})
  | @as("truncated") TruncatedRow({...markerFields})
  | @as("error") ErrorRow({...markerFields})
  | @as("waiting") WaitingRow({...markerFields})

external showEvent: eventRow => displayRow = "%identity"
external showChoice: choice => displayRow = "%identity"
external showMarker: marker => displayRow = "%identity"
@get external kind: displayRow => string = "kind"

type forecastChoice = {
  choice: choice,
  scopeId: string,
  joinScopeId: option<string>,
  mutable atMs: float,
}
type group = {
  mutable atMs: float,
  rows: array<displayRow>,
  scopeId: option<string>,
  loop: option<iteration>,
}

@val @scope("JSON") external key: 'a => string = "stringify"

let eventRow = (
  event: TimelineScopes.event,
  id,
  remainingMs,
  ~relative,
  ~active=false,
  ~group=?,
  ~loopMember=?,
  ~originBasis,
  ~route,
  (),
): eventRow => {
  let row: eventRow = {
    kind: Event,
    id,
    eventId: event.id,
    name: event.name,
    icon: event.icon,
    audience: event.audience,
    importance: event.importance,
    timing: event.timing,
    remainingMs,
    durationMs: event.durationMs,
    active,
    relative,
    originBasis,
    route,
  }
  group->Option.forEach(group => row.group = Some(group))
  loopMember->Option.forEach(member => row.loopMember = Some(member))
  row
}

let branchEvent = (event: TimelineScopes.event, group, ~mergeGroup=?) => {
  let id = group ++ ":" ++ event.id
  eventRow(
    event,
    id,
    event.atMs,
    ~relative=true,
    ~originBasis=UnknownOrigin,
    ~route=UnresolvedRoute,
    ~group=?mergeGroup,
    (),
  )
}

let origin = (frame: frame, scopeId) => {
  let owner = frame.scopes->Array.find(owner => owner.id == scopeId)
  let clock =
    owner->Option.flatMap(owner => frame.clocks->Array.find(clock => clock.id == owner.clockId))
  switch (owner, clock) {
  | (Some(owner), Some(clock)) => clock.originMs +. owner.offsetMs
  | _ => JsError.throwWithMessage("Missing timeline display clock")
  }
}

let rec owningLoop = (frame: frame, scopeId) =>
  switch frame.loops->Array.find(loop => loop.bodyId == Some(scopeId)) {
  | Some(loop) => Some(TimelineUpcoming.loopMarker(loop))
  | None =>
    switch frame.scopes
    ->Array.find(owner => owner.id == scopeId)
    ->Option.flatMap(owner => owner.parentId) {
    | Some(parent) => owningLoop(frame, parent)
    | None => None
    }
  }

let branchChoice = (frame, branch: branchExecution) => {
  switch branch.status {
  | BranchWindow.Waiting | BranchWindow.Open =>
    let options = branch.definition.TimelineScopes.options->Array.filterMapWithIndex((
      option,
      index,
    ) => {
      if requirements(frame, option) != BranchWindow.Satisfied {
        None
      } else {
        let actions =
          option.events
          ->Array.filter(event => event.visible)
          ->Array.map(event => branchEvent(event, branch.id ++ ":" ++ option.id))
        if actions->Array.length == 0 {
          None
        } else {
          Some({
            id: option.id,
            name: option.name,
            number: index + 1,
            unresolved: true,
            actions,
            omitted: 0,
          })
        }
      }
    })
    options->Array.length == 0
      ? None
      : Some({
          kind: Choice,
          id: "branch:" ++ branch.id,
          selectionId: Some(branch.id),
          options,
        })
  | _ => None
  }
}

let mergeAvailable = (frame: frame, scopeId, merge: TimelineScopes.merge) =>
  merge.conditions->Array.some(signal =>
    switch (signal.atMs, signal.afterMs) {
    | (Some(atMs), Some(afterMs)) => frame.atMs < origin(frame, scopeId) +. atMs +. afterMs
    | _ => true
    }
  )

let branchGroups = (frame: frame) =>
  frame.branches->Array.filterMap(branch => {
    if branch.status == BranchWindow.Merged {
      None
    } else {
      let rows = switch branchChoice(frame, branch) {
      | Some(choice) => [showChoice(choice)]
      | None => []
      }
      switch branch.definition.TimelineScopes.merge {
      | Some(merge) if mergeAvailable(frame, branch.scopeId, merge) =>
        let events = merge.events->Array.filter(event => event.visible)
        if events->Array.length > 0 {
          let group = "merge:" ++ branch.id
          rows->Array.push(showMarker({kind: Merge, id: group, group, relative: true}))
          events->Array.forEach(event =>
            rows->Array.push(showEvent(branchEvent(event, group, ~mergeGroup=group)))
          )
        }
      | _ => ()
      }
      if rows->Array.length == 0 {
        None
      } else {
        let anchor = if branch.status == BranchWindow.Selected {
          branch.definition.TimelineScopes.closeMs
        } else {
          branch.definition.TimelineScopes.openMs
        }
        Some({
          atMs: origin(frame, branch.scopeId) +. anchor,
          rows,
          loop: owningLoop(frame, branch.scopeId),
          scopeId: None,
        })
      }
    }
  })

let findEvent = (definitions, id, message) =>
  switch definitions->Map.get(id) {
  | Some(event) => event
  | None => JsError.throwWithMessage(message)
  }

let forecastOption = (alternative: TimelineUpcoming.alternative, definition, definitions) => {
  let options: array<TimelinePlan.displayOption> =
    definition->Option.mapOr([], definition => definition.TimelineExpansion.options)
  let index = options->Array.findIndex(option => option.id == alternative.optionId)
  switch options->Array.get(index) {
  | None => JsError.throwWithMessage("Missing choice option")
  | Some(option) =>
    let actions = alternative.rows->Array.map(candidate => {
      let event = findEvent(definitions, candidate.eventId, "Missing choice event")
      eventRow(
        event,
        candidate.occurrenceId,
        candidate.remainingMs,
        ~relative=false,
        ~originBasis=ScheduledOrigin,
        ~route=UnresolvedRoute,
        (),
      )
    })
    {
      id: alternative.optionId,
      name: option.name,
      number: index + 1,
      actions,
      unresolved: alternative.state == TimelineUpcoming.UnresolvedOption,
      omitted: alternative.omitted,
    }
  }
}

let forecastChoices = (frame: frame, projection: TimelineUpcoming.forecast, definitions) => {
  let pending = Map.make()
  let topology =
    frame.document->TimelinePlan.choices->Array.map(choice => (choice.id, choice))->Map.fromArray
  projection.alternatives->Array.forEach(alternative => {
    if alternative.rows->Array.length > 0 {
      let {choiceId, choiceAtMs, scopeId, joinScopeId, current} = alternative
      let id = key((choiceId, choiceAtMs))
      let forecast = switch pending->Map.get(id) {
      | Some(forecast) => forecast
      | None =>
        let forecast = {
          scopeId,
          joinScopeId,
          atMs: Float.Constants.positiveInfinity,
          choice: {kind: Choice, id, selectionId: current ? Some(choiceId) : None, options: []},
        }
        pending->Map.set(id, forecast)
        forecast
      }
      let option = forecastOption(alternative, topology->Map.get(choiceId), definitions)
      forecast.choice.options->Array.push(option)
      option.actions->Array.forEach(action =>
        forecast.atMs = min(forecast.atMs, frame.atMs +. action.remainingMs)
      )
    }
  })
  pending->Map.values->Array.fromIterator
}

let addChoiceGroups = (frame, projection, groups, definitions) => {
  let pending = forecastChoices(frame, projection, definitions)
  if pending->Array.length > 0 {
    let firstByScope: Map.t<string, group> = Map.make()
    let remember = (group: group) =>
      group.scopeId->Option.forEach(scopeId => {
        switch firstByScope->Map.get(scopeId) {
        | Some(first) if first.atMs <= group.atMs => ()
        | _ => firstByScope->Map.set(scopeId, group)
        }
      })
    groups->Array.forEach(remember)
    // Resolve successors first. Another choice may be the first visible item after a join.
    let rec insert = () =>
      switch pending->Array.pop {
      | None => ()
      | Some(item) =>
        let {choice, scopeId, joinScopeId, atMs} = item
        let group: group = {atMs, scopeId: Some(scopeId), rows: [showChoice(choice)], loop: None}
        switch joinScopeId->Option.flatMap(scopeId => firstByScope->Map.get(scopeId)) {
        | None => groups->Array.push(group)
        | Some(joined) =>
          // Keep the outgoing candidates before their merge when display times tie.
          group.atMs = min(atMs, joined.atMs)
          joined.rows->Array.unshift(
            showMarker({kind: Merge, id: "merge:" ++ choice.id, relative: false}),
          )
          let index = groups->Array.indexOf(joined)
          groups->Array.splice(~start=index, ~remove=0, ~insert=[group])
        }
        remember(group)
        insert()
      }
    insert()
  }
}

let scheduledGroups = (frame: frame, projection: TimelineUpcoming.forecast) => {
  let definitions = TimelinePlan.byId(frame.document)
  let seen = Set.make()
  let groups = projection.rows->Array.map(row => {
    let event = findEvent(definitions, row.eventId, "Missing timeline display definition")
    let rows = []
    switch frame.branches->Array.find(branch =>
      branch.status == BranchWindow.Merged && branch.childId == Some(row.scopeId)
    ) {
    | Some(merge) if !(seen->Set.has(merge.id)) =>
      rows->Array.push(showMarker({kind: Merge, id: "merge:" ++ merge.id, relative: false}))
      seen->Set.add(merge.id)
    | _ => ()
    }
    let loop = switch row.loop {
    | Some(_) as loop => loop
    | None => owningLoop(frame, row.scopeId)
    }
    let visible = eventRow(
      event,
      row.occurrenceId,
      row.remainingMs,
      ~relative=false,
      ~active=row.active,
      ~originBasis=row.originBasis,
      ~route=row.route,
      ~loopMember=Option.isSome(loop),
      (),
    )
    event.displayGroup->Option.forEach(group =>
      visible.displayGroup = Some(key((row.scopeId, group)))
    )
    rows->Array.push(showEvent(visible))
    {
      atMs: frame.atMs +. row.remainingMs,
      scopeId: row.previewPhaseScopeId->Option.orElse(Some(row.scopeId)),
      rows,
      loop,
    }
  })
  addChoiceGroups(frame, projection, groups, definitions)
  if projection.truncated {
    groups->Array.push({
      atMs: Float.Constants.positiveInfinity,
      rows: [showMarker({kind: Truncated, id: "projection-truncated"})],
      scopeId: None,
      loop: None,
    })
  }
  groups
}

let display = (frame: frame, projection) => {
  if !frame.running {
    frame.awaitingSync ? [showMarker({kind: Waiting, id: "awaiting-sync"})] : []
  } else {
    switch frame.timelineError {
    | Some(error) => [showMarker({kind: Error, id: error.id})]
    | None =>
      let projection = switch projection {
      | Some(projection) => projection
      | None => TimelineUpcoming.forDisplay(frame)
      }
      let groups = scheduledGroups(frame, projection)->Array.concat(branchGroups(frame))
      let seen = Set.make()
      // Sorting presentation groups must leave execution scopes and cues untouched.
      groups->Array.sort((left, right) => Float.compare(left.atMs, right.atMs))
      groups->Array.flatMap(({rows, loop}) => {
        switch loop {
        | Some(loop) if !(seen->Set.has(loop.id)) =>
          seen->Set.add(loop.id)
          let afterMerges = rows->Array.findIndex(row =>
            switch row {
            | MergeRow(_) => false
            | _ => true
            }
          )
          let index = afterMerges == -1 ? rows->Array.length : afterMerges
          let totalIterations = loop.total
          rows->Array.splice(
            ~start=index,
            ~remove=0,
            ~insert=[
              showMarker({
                kind: Loop,
                id: "loop:" ++ loop.id,
                iteration: loop.iteration + 1,
                ?totalIterations,
                loopPreview: loop.scheduled,
              }),
            ],
          )
        | _ => ()
        }
        rows
      })
    }
  }
}

let timelineDisplay = frame => display(frame, None)

let displayProjection = (frame, projection) => display(frame, Some(projection))
