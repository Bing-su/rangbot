open EncounterDefinition
module Fight = AloaloCriterionState
module Input = CombatContext
type state = Fight.state
type context = Fight.context

let source = "Statice"
let marchDirection = dict{"DD2": "front", "DD3": "back", "DD4": "left", "DD5": "right"}
let reloadPreviewId = action => "reload-preview:" ++ action
let atChamber = (key, num, ~options: calloutOptions={}, ()) =>
  authoredAlert(key, ~options)->withValues(dict{"number": Numeric(Int.toFloat(num))})

type outcome = {statice: Fight.statice, alerts: array<authoredAlert>}
let loadedBullet = (statice: Fight.statice, action, dud): outcome =>
  switch statice.bullets->Null.toOption {
  | Some(loaded)
    if loaded->Array.length < 8 && !(loaded->Array.some(bullet => bullet.action == action)) =>
    let bullets = loaded->Array.concat([{Fight.action, dud}])
    let next = {...statice, bullets: Null.make(bullets)}
    let id = reloadPreviewId(action)
    switch bullets->Array.length {
    | 1 =>
      let key = dud ? "global.stackThenSpread" : "global.spreadThenStack"
      {statice: next, alerts: [authoredAlert(key, ~options={id: id})]}
    | length if length < 8 =>
      let firstMiddleDud =
        dud && !(loaded->Array.slice(~start=1, ~end=length)->Array.some(bullet => bullet.dud))
      let alerts = firstMiddleDud
        ? [atChamber("safeLater", loaded->Array.length, ~options={id, severity: Info}, ())]
        : []
      {statice: next, alerts}
    | _ =>
      // Early previews assume continuous input. The complete pattern confirms both assignments.
      let safe =
        bullets
        ->Array.slice(~start=1, ~end=7)
        ->Array.mapWithIndex((bullet, index) => bullet.dud ? Some(index + 1) : None)
        ->Array.filterMap(value => value)
      switch (bullets->Array.get(0), safe) {
      | (Some(first), [chamber]) if first.dud != dud =>
        let trapshooting: array<Fight.grouping> = first.dud ? [Stack, Spread] : [Spread, Stack]
        {statice: {...next, trapshooting, chamber: Null.make(chamber)}, alerts: []}
      | _ => {statice: next, alerts: []}
      }
    }
  | _ => {statice, alerts: []}
  }

let trickReloadStart_updateState = ({state}: context) => {
  ...state,
  statice: {
    ...state.statice,
    bullets: Null.make([]),
    trapshooting: [],
    chamber: Null.null,
    popChamber: Null.null,
  },
}
let trickReloadBullet_postRun = ({state, event}: context): decision<state> => {
  let outcome = loadedBullet(state.statice, Input.executionKey(event), event.abilityId == "8926")
  {state: {...state, statice: outcome.statice}, alerts: outcome.alerts}
}
let trickReloadComplete_postRun = ({state}: context): decision<state> =>
  switch state.statice.bullets->Null.toOption {
  | None => {}
  | Some(bullets) =>
    let next = {...state, statice: {...state.statice, bullets: Null.null}}
    if Option.isSome(state.statice.chamber->Null.toOption) {
      {state: next}
    } else {
      let firstDud = bullets->Array.slice(~start=1, ~end=7)->Array.find(bullet => bullet.dud)
      let previews =
        [bullets->Array.get(0), firstDud]->Array.filterMap(bullet =>
          bullet->Option.map(bullet => reloadPreviewId(bullet.action))
        )
      {state: next, retract: previews, alerts: [authoredAlert("checkReload")]}
    }
  }

let afterFirst = values => values->Array.slice(~start=1, ~end=values->Array.length)
let trapshooting_postRun = ({state}: context): decision<state> =>
  switch state.statice.trapshooting->Array.get(0) {
  | None => {}
  | Some(group) =>
    let key = group == Stack ? "global.stackMarker" : "global.spread"
    {
      state: {
        ...state,
        statice: {...state.statice, trapshooting: afterFirst(state.statice.trapshooting)},
      },
      alerts: [authoredAlert(key)],
    }
  }
let triggerHappy_postRun = ({state}: context): decision<state> =>
  switch state.statice.chamber->Null.toOption {
  | None => {}
  | Some(num) => {
      state: {...state, statice: {...state.statice, chamber: Null.null}},
      alerts: [atChamber("number", num, ())],
    }
  }
let balloonReminder_postRun = ({state}: context): decision<state> =>
  switch state.statice.chamber->Null.toOption {
  | None => {}
  | Some(num) => {
      state: {
        ...state,
        statice: {...state.statice, chamber: Null.null, popChamber: Null.make(num)},
      },
      alerts: [atChamber("safeSoon", num, ~options={severity: Info}, ())],
    }
  }
let pop_postRun = ({state}: context): decision<state> => {
  let alert = switch state.statice.popChamber->Null.toOption {
  | None => authoredAlert("global.knockback")
  | Some(num) => atChamber("knockbackToNumber", num, ())
  }
  {state: {...state, statice: {...state.statice, popChamber: Null.null}}, alerts: [alert]}
}
let staticeFace_delayMs = ({event}: context) => ReactionTiming.remaining(event.durationMs, 7000.0)
let staticeFace_postRun = ({state, event}: context): decision<state> =>
  switch (marchDirection->Dict.get(event.effectId), state.statice.chamber->Null.toOption) {
  | (None, _) => {}
  | (Some(direction), Some(chamber)) => {
      state: {...state, statice: {...state.statice, chamber: Null.null}},
      alerts: [
        authoredAlert("faceToNumber", ~options={durationMs: 5000.0})->withValues(
          dict{"direction": Text(direction), "number": Numeric(Int.toFloat(chamber))},
        ),
      ],
    }
  | (Some(direction), None) =>
    let trapshooting = state.statice.trapshooting
    let group = trapshooting->Array.get(0)->Option.mapOr("unknown", Fight.groupingKey)
    {
      state: {...state, statice: {...state.statice, trapshooting: afterFirst(trapshooting)}},
      alerts: [
        authoredAlert(
          "faceToGrouping",
          ~options={durationMs: 5000.0, values: dict{"direction": direction, "group": group}},
        ),
      ],
    }
  }

let rules = (idFor: CriterionActions.idFor) => [
  bindAbility({
    id: "trick-reload-start",
    eventKind: StartsUsing,
    match: {abilityId: One(idFor("894A")), source},
    updateState: trickReloadStart_updateState,
  }),
  bindAbility({
    id: "trick-reload-bullet",
    eventKind: ActionEffect,
    match: {abilityId: Many(["8925", "8926"]), source},
    postRun: trickReloadBullet_postRun,
  }),
  bindAbility({
    id: "trick-reload-complete",
    eventKind: ActionEffect,
    match: {abilityId: One(idFor("894A")), source},
    postRun: trickReloadComplete_postRun,
  }),
  bindAbility({
    id: "trapshooting",
    eventKind: StartsUsing,
    match: {abilityId: Many([idFor("8D1A"), idFor("8959")]), source},
    postRun: trapshooting_postRun,
  }),
  bindAbility({
    id: "trigger-happy",
    eventKind: StartsUsing,
    match: {abilityId: One(idFor("894B")), source},
    postRun: triggerHappy_postRun,
  }),
  bindAbility({
    id: "balloon-reminder",
    eventKind: StartsUsing,
    match: {abilityId: One(idFor("894D")), source},
    postRun: balloonReminder_postRun,
  }),
  bindAbility({
    id: "pop",
    eventKind: StartsUsing,
    match: {abilityId: One(idFor("894E")), source},
    suppressMs: Fixed(20000.0),
    postRun: pop_postRun,
  }),
  bindEffect({
    id: "statice-face",
    eventKind: GainsEffect,
    match: {effectId: Many(["DD2", "DD3", "DD4", "DD5"])},
    condition: Input.isYou,
    delayMs: Computed(staticeFace_delayMs),
    postRun: staticeFace_postRun,
  }),
]
