open EncounterDefinition
open! SouthHornState
module Rules = SouthHornRules

let bigMark = "023D"
let smallMark = "0159"

// The first big hit lands just before the second marks. Allow for packet skew between rounds.
let secondMarksFromMs = 12000.0
let secondHitFromMs = 18000.0

let updateRune = (state: state, rune: rune) => {...state, rune: Null.make(rune)}
let hasPrey = (prey: Null.t<runeSize>) => prey->Null.toOption->Option.isSome

let collectRune = (rune: rune, target: target, size, second) =>
  switch size {
  | Big if second && rune.secondBig->Null.toOption->Option.isNone =>
    Some({...rune, secondBig: Null.make(target)})
  | Big if !second && rune.firstBig->Null.toOption->Option.isNone =>
    Some({...rune, firstBig: Null.make(target)})
  | Big => None
  | Small =>
    let targets = second ? rune.secondSmall : rune.firstSmall
    if targets->Array.length >= (second ? 2 : 3) || targets->Array.some(({id}) => id == target.id) {
      None
    } else {
      let targets = targets->Array.concat([target])
      Some(second ? {...rune, secondSmall: targets} : {...rune, firstSmall: targets})
    }
  }

let secondRunePrey = (rune: rune, matches) =>
  switch rune.secondBig->Null.toOption {
  | Some(target) if matches(target.id) => Some(Big)
  | _ if rune.secondSmall->Array.some(({id}) => matches(id)) => Some(Small)
  | _ => rune.secondPrey->Null.toOption
  }
let isFirstSmall = (rune: rune, matches) =>
  rune.firstPrey->Null.toOption == Some(Small) || rune.firstSmall->Array.some(({id}) => matches(id))

let markedTargets = (rune: rune, secondRound, matches) => {
  let targets = switch (
    secondRound,
    rune.secondBig->Null.toOption,
    rune.secondSmall,
    rune.firstSmall,
  ) {
  | (true, Some(first), [second, third], _) => Some((first, second, third))
  | (false, _, _, [first, second, third]) => Some((first, second, third))
  | _ => None
  }
  let firstSmall = isFirstSmall(rune, matches)
  let alreadyNotified = if secondRound {
    firstSmall || secondRunePrey(rune, matches)->Option.isSome
  } else {
    hasPrey(rune.firstPrey) || hasPrey(rune.secondPrey) || firstSmall
  }
  switch targets {
  | Some((first, second, third)) if !alreadyNotified =>
    let key = secondRound ? "runeSecondTargets" : "runeFirstSmallTargets"
    [
      authoredAlert(
        key,
        ~options={
          ...Rules.info,
          values: dict{"first": first.name, "second": second.name, "third": third.name},
        },
      ),
    ]
  | _ => []
  }
}

let magitaurRuneAxe_updateState = ({state, nowMs}: context) =>
  updateRune(
    state,
    {
      startedAtMs: nowMs,
      firstPrey: Null.null,
      secondPrey: Null.null,
      firstBig: Null.null,
      firstSmall: [],
      secondBig: Null.null,
      secondSmall: [],
      anticipatedLanceblow: false,
      firstSmallHitAtMs: Null.null,
      localSmallHit: false,
      followupShown: false,
    },
  )

let magitaurRunePrey_postRun = ({event, state}: context): decision<state> => {
  let size = event.effectId == "10F1" ? Big : Small
  let first = event.durationMs < 15000.0
  let (key, severity) = switch (first, size) {
  | (true, Big) => ("runeBigWall", Alarm)
  | (true, Small) => ("runeFirstSmall", Info)
  | (false, Big) => ("runeBigLater", Info)
  | (false, Small) => ("runeSmallLater", Info)
  }
  let next = switch state.rune->Null.toOption {
  | None => state
  | Some(rune) =>
    let prey = Null.make(size)
    updateRune(state, first ? {...rune, firstPrey: prey} : {...rune, secondPrey: prey})
  }
  {state: next, alerts: [authoredAlert(key, ~options={severity: severity})]}
}

let magitaurRuinousRuneMarks_postRun = ({event, state, nowMs, world}: context): Rules.result =>
  switch state.rune->Null.toOption {
  | Some(rune) if nowMs -. rune.startedAtMs < secondHitFromMs =>
    let target: target = {id: event.targetId, name: event.target}
    let size = event.markerId == bigMark ? Big : Small
    let second = nowMs -. rune.startedAtMs >= secondMarksFromMs
    switch collectRune(rune, target, size, second) {
    | None => None
    | Some(next) =>
      let state = updateRune(state, next)
      if !second && size == Big {
        if hasPrey(rune.firstPrey) || hasPrey(rune.secondPrey) {
          Some({state: state})
        } else {
          let alert = if world.player.matches(target.id) {
            authoredAlert("runeBigWall", ~options={severity: Alarm})
          } else {
            authoredAlert(
              "runeFirstBigTarget",
              ~options={...Rules.info, values: dict{"player": target.name}},
            )
          }
          Some({state, alerts: [alert]})
        }
      } else {
        Some({state, alerts: markedTargets(next, second, world.player.matches)})
      }
    }
  | _ => None
  }

let magitaurRuneLanceblowPreview_postRun = ({state, nowMs, world}: context): Rules.result =>
  switch state.rune->Null.toOption {
  | Some(rune) if nowMs -. rune.startedAtMs < secondMarksFromMs =>
    let key = isFirstSmall(rune, world.player.matches) ? "runeStayThenIn" : "magitaurIn"
    Some({
      state: updateRune(state, {...rune, anticipatedLanceblow: true}),
      alerts: [authoredAlert(key)],
    })
  | _ => None
  }

let magitaurRuneSmallHits_postRun = ({event, state, nowMs, world}: context): Rules.result =>
  switch state.rune->Null.toOption {
  | Some(rune) if nowMs -. rune.startedAtMs < secondHitFromMs && !rune.followupShown =>
    let firstHitAtMs = rune.firstSmallHitAtMs->Null.toOption->Option.getOr(nowMs)
    if rune.localSmallHit || nowMs -. firstHitAtMs >= 1000.0 {
      None
    } else {
      let local = world.player.matches(event.targetId)
      let next = updateRune(
        state,
        {...rune, firstSmallHitAtMs: Null.make(firstHitAtMs), localSmallHit: local},
      )
      if !local {
        Some({state: next})
      } else {
        let complete =
          rune.secondBig->Null.toOption->Option.isSome && rune.secondSmall->Array.length == 2
        let key = switch secondRunePrey(rune, world.player.matches) {
        | Some(Big) => "runeInThenWall"
        | Some(Small) => "runeInThenSolo"
        | None if complete => "runeInThenSquare"
        | None => "magitaurIn"
        }
        Some({state: next, alerts: [authoredAlert(key)]})
      }
    }
  | _ => None
  }

let magitaurRuneSecondReminder_postRun = ({state, nowMs, world}: context): Rules.result =>
  switch state.rune->Null.toOption {
  | Some(rune)
    if !rune.followupShown &&
    nowMs -. rune.startedAtMs >= secondMarksFromMs &&
    nowMs -. rune.startedAtMs < secondHitFromMs &&
    nowMs -. rune.firstSmallHitAtMs->Null.toOption->Option.getOr(rune.startedAtMs) >= 1000.0 =>
    let next = updateRune(state, {...rune, followupShown: true})
    switch (
      secondRunePrey(rune, world.player.matches),
      rune.secondBig->Null.toOption,
      rune.secondSmall,
    ) {
    | (Some(Big), _, _) => Some({state: next, alerts: [authoredAlert("runeBigWall")]})
    | (Some(Small), _, _) => Some({state: next, alerts: [authoredAlert("runeSmallSolo")]})
    | (None, Some(_), [first, second]) =>
      Some({
        state: next,
        alerts: [
          authoredAlert(
            "runeAvoidSmallTargets",
            ~options={values: dict{"first": first.name, "second": second.name}},
          ),
        ],
      })
    | _ => Some({state: next})
    }
  | _ => None
  }

let rules = [
  bindAbility({
    id: "magitaur-rune-axe",
    eventKind: ActionEffect,
    match: {source: "Magitaur", abilityId: One("A24F")},
    suppressMs: Fixed(1000.0),
    updateState: magitaurRuneAxe_updateState,
  }),
  bindEffect({
    id: "magitaur-rune-prey",
    eventKind: GainsEffect,
    match: {effectId: Many(["10F0", "10F1"])},
    condition: you,
    postRun: magitaurRunePrey_postRun,
  }),
  bindMarkerDecision({
    id: "magitaur-ruinous-rune-marks",
    eventKind: HeadMarker,
    match: {markerId: Many([bigMark, smallMark])},
    postRun: magitaurRuinousRuneMarks_postRun,
  }),
  bindAbilityDecision({
    id: "magitaur-rune-lanceblow-preview",
    eventKind: ActionEffect,
    match: {source: "Magitaur", abilityId: One("A251")},
    suppressMs: Fixed(1000.0),
    postRun: magitaurRuneLanceblowPreview_postRun,
  }),
  bindAbilityDecision({
    id: "magitaur-rune-small-hits",
    eventKind: ActionEffect,
    match: {source: "Magitaur", abilityId: One("A250")},
    postRun: magitaurRuneSmallHits_postRun,
  }),
  bindAbilityDecision({
    id: "magitaur-rune-second-reminder",
    eventKind: ActionEffect,
    match: {source: "Magitaur", abilityId: Many(["A24D", "A24E"])},
    postRun: magitaurRuneSecondReminder_postRun,
  }),
]
