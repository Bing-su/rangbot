external optionLabels: array<TimelineScopes.branchOption> => array<TimelinePlan.displayOption> =
  "%identity"

@tag("kind")
type transition =
  | @as("selected")
  SelectedChoice({
      id: string,
      optionId: string,
      number: int,
      name: option<string>,
    })
  | @as("merged") MergedChoice({id: string})
  | @as("unresolved") UnresolvedChoice({id: string})
  | @as("exited") ExitedLoop({id: string})
  | @as("running") RunningLoop({id: string, count: int, total: option<int>})

let selected = (id, options: array<TimelinePlan.displayOption>, optionId) => {
  let index = options->Array.findIndex(option => option.id == optionId)
  switch options->Array.get(index) {
  | Some(option) => SelectedChoice({id, optionId, number: index + 1, name: option.name})
  | None => JsError.throwWithMessage("Missing selected option")
  }
}

let transitions = (frame: TimelineState.frame, phase) => {
  let result: array<transition> = []
  phase
  ->Option.flatMap((owner: TimelineState.scope) => owner.joinedChoiceId)
  ->Option.forEach(id => result->Array.push(MergedChoice({id: id})))
  frame.branches->Array.forEach(branch => {
    let {id, status, definition} = branch
    switch status {
    | BranchWindow.Merged => result->Array.push(MergedChoice({id: id}))
    | BranchWindow.Unresolved => result->Array.push(UnresolvedChoice({id: id}))
    | BranchWindow.Selected =>
      frame.history
      ->Array.find(item => item.id == id)
      ->Option.flatMap(item => item.optionId)
      ->Option.forEach(optionId =>
        result->Array.push(selected(id, definition->TimelineScopes.options->optionLabels, optionId))
      )
    | Waiting | Open => ()
    }
  })
  frame.loops->Array.forEach(loop => {
    switch loop.status {
    | TimelineState.Exited => result->Array.push(ExitedLoop({id: loop.id}))
    | TimelineState.Running =>
      result->Array.push(
        RunningLoop({
          id: loop.id,
          count: loop.iteration + 1,
          total: loop.definition.count,
        }),
      )
    | TimelineState.Waiting | TimelineState.Blocked => ()
    }
  })
  result
}

type status = {
  generation: int,
  phaseName: option<string>,
  clockId: option<string>,
  originMs: option<float>,
  signals: array<transition>,
  completed: array<TimelineCompletions.recent>,
}

let projectStatus = (frame: TimelineState.frame, includeHistory) => {
  if !frame.running || Option.isSome(frame.timelineError) {
    None
  } else {
    let {root, phase} = TimelineState.activeScopes(frame)
    let owner = phase->Option.orElse(root)
    let clock =
      owner->Option.flatMap(owner => frame.clocks->Array.find(clock => clock.id == owner.clockId))
    let signals = transitions(frame, phase)
    let phaseId = frame.phaseId
    let document = frame.document
    document
    ->TimelinePlan.choices
    ->Array.forEach(choice => {
      switch phaseId {
      | Some(id) if choice.options->Array.some(option => option.id == id) =>
        signals->Array.push(selected(choice.id, choice.options, id))
      | _ => ()
      }
      // Selection windows close even when the display traversal exhausts its budget.
      switch clock {
      | Some(clock) if Some(choice.stepId) == phaseId =>
        let local = frame.atMs -. clock.originMs
        if max(local, clock.elapsedBeforeCorrectionMs->Option.getOr(0.0)) >= choice.closeMs {
          signals->Array.push(UnresolvedChoice({id: choice.id}))
        }
      | _ => ()
      }
    })
    Some({
      generation: frame.generation,
      phaseName: document
      ->TimelinePlan.scopeDocument
      ->TimelineScopes.phases
      ->Array.find(item => Some(item.id) == phaseId)
      ->Option.flatMap(item => item.name),
      clockId: clock->Option.map(clock => clock.id),
      originMs: clock->Option.map(clock => clock.originMs),
      signals,
      completed: includeHistory ? TimelineCompletions.recentCompletions(frame) : [],
    })
  }
}
