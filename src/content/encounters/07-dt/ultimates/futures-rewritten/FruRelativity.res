open EncounterDefinition
open! FruState
module Rules = FruRules

type role = Dps | Support
type movement = Middle | Assigned | MiddleAssigned | OutsideAssigned
let stack = ("stack", Middle)
let fire = ("fire", Assigned)
let bait = ("bait", Assigned)
let avoid = ("avoid", Middle)
let rewindIn = ("rewind", MiddleAssigned)
let rewindOut = ("rewind", OutsideAssigned)
let shortFire = [fire, rewindOut, stack, bait, stack, avoid]
let mediumFireDps = [stack, rewindIn, fire, avoid, stack, bait]
let mediumFireSupport = [stack, rewindOut, fire, avoid, stack, bait]
let longFire = [stack, bait, stack, rewindIn, fire, avoid]
let iceDps = [stack, bait, stack, rewindIn, stack, avoid]
let iceSupport = [stack, rewindOut, stack, bait, stack, avoid]

let roleGroup = (world: world, id) => {
  let role = world.player.matches(id) ? world.player.role() : world.actor(Some(id)).role()
  role->Option.map(role => role == "dps" ? Dps : Support)
}
let relativityDebuff = (effectId, durationMs): relativityDebuff =>
  if effectId == "99E" {
    Ice
  } else if durationMs < 12000.0 {
    ShortFire
  } else if durationMs < 22000.0 {
    MediumFire
  } else {
    LongFire
  }

let relativityNorth = (state: relativity) => {
  let seen = state.yellow->Array.map(id => state.lights->Dict.get(id))->Set.fromArray
  if seen->Set.size != 3 || seen->Set.has(None) {
    None
  } else {
    // Relative north sits between the two arms of the yellow Y.
    let north =
      directions8->Array.filter(dir =>
        seen->Set.has(Some(rotate8(dir, -1.0))) && seen->Set.has(Some(rotate8(dir, 1.0)))
      )
    switch north {
    | [direction] => Some(direction)
    | _ => None
    }
  }
}

let instruction = (debuff: relativityDebuff, role, step) => {
  let plan = switch (debuff, role) {
  | (Ice, None) if step == 1 || step == 3 => []
  | (Ice, Some(Dps)) => iceDps
  | (Ice, _) => iceSupport
  | (MediumFire, Some(Dps)) => mediumFireDps
  | (MediumFire, _) => mediumFireSupport
  | (ShortFire, _) => shortFire
  | (LongFire, _) => longFire
  }
  plan->Array.get(step)
}

let offsets = (role, debuff: relativityDebuff) =>
  switch (role, debuff) {
  | (Dps, ShortFire) => [3.0, 5.0]
  | (Dps, MediumFire) => [2.0]
  | (Dps, LongFire | Ice) => [4.0]
  | (Support, ShortFire | Ice) => [0.0]
  | (Support, MediumFire) => [6.0]
  | (Support, LongFire) => [1.0, 7.0]
  }

let actionOnly = ("relativityActionOnly", dict{})
let relativityPosition = (movement, role, debuff, state) =>
  switch (movement, role, relativityNorth(state)) {
  | (Middle, _, _) => ("relativityMiddle", dict{})
  | (_, Some(role), Some(north)) =>
    let spots = offsets(role, debuff)->Array.map(offset => rotate8(north, offset))
    let qualifier = movement == MiddleAssigned ? "middle" : "outside"
    switch (movement, spots) {
    | (Assigned, [first]) => ("relativityAssigned", dict{"first": first})
    | (Assigned, [first, second]) => (
        "relativityAssignedPair",
        dict{"first": first, "second": second},
      )
    | (_, [first]) => ("relativityQualified", dict{"first": first, "qualifier": qualifier})
    | (_, [first, second]) => (
        "relativityQualifiedPair",
        dict{"first": first, "second": second, "qualifier": qualifier},
      )
    | _ => actionOnly
    }
  | _ => actionOnly
  }

let active = ({state}: context) => FruOraclePhase.current(state) == Some(Relativity)
let localRelativity = context => active(context) && isYou(context)
let endOracleMechanic = FruOraclePhase.endOracleMechanic
let relativityStep = (delayMs, step) =>
  bindEffectDecision({
    id: "relativity-step-" ++ Int.toString(step + 1),
    eventKind: GainsEffect,
    match: {effectId: One("9A0")},
    condition: localRelativity,
    suppressMs: Fixed(35000.0),
    delayMs: Fixed(delayMs),
    task: {cancelOn: endOracleMechanic},
    postRun: ({event, state, world, context}: context): option<Rules.decision> => {
      let role = roleGroup(world, event.targetId)
      switch state.relativity.debuffs->Dict.get(event.targetId) {
      | None => None
      | Some({debuff}) =>
        switch instruction(debuff, role, step) {
        | None => None
        | Some((action, movement)) =>
          let (key, values) =
            context.options.ultimateRel == "yNorthDPSEast"
              ? relativityPosition(movement, role, debuff, state.relativity)
              : actionOnly
          let values = Input.collect(values, "action", action)
          let durationMs = step == 0 ? 7000.0 : 3000.0
          Some(Rules.alerts([authoredAlert(key, ~options={values, durationMs})]))
        }
      }
    },
  })

let relativityDebuffs_postRun = ({event, state, world}: context): option<Rules.decision> => {
  let collected = state.relativity.debuffs
  if collected->Dict.has(event.targetId) || collected->Dict.keysToArray->Array.length >= 8 {
    None
  } else {
    let entry: relativityAssignment = {
      name: event.target,
      debuff: relativityDebuff(event.effectId, event.durationMs),
    }
    let debuffs = Input.collect(collected, event.targetId, entry)
    let next = {...state, relativity: {...state.relativity, debuffs}}
    let local =
      world.player.id->Option.flatMap(id =>
        debuffs->Dict.get(id)->Option.map(debuff => (id, debuff))
      )
    switch local {
    | Some((player, local)) if debuffs->Dict.keysToArray->Array.length == 8 =>
      let role = roleGroup(world, player)
      let shares =
        (role == Some(Dps) && local.debuff == ShortFire) ||
          (role == Some(Support) && local.debuff == LongFire)
      let other = if shares {
        debuffs
        ->Dict.toArray
        ->Array.find(((id, record)) =>
          record.debuff == local.debuff && !world.player.matches(id) && roleGroup(world, id) == role
        )
        ->Option.map(((_, record)) => record.name)
      } else {
        None
      }
      let (key, values) = switch other {
      | None => ("relativityDebuff", dict{"debuff": relativityKey(local.debuff)})
      | Some(other) => (
          "relativityDebuffPartner",
          dict{"debuff": relativityKey(local.debuff), "other": other},
        )
      }
      Some({
        state: next,
        alerts: [authoredAlert(key, ~options={...Rules.info, durationMs: 8000.0, values})],
      })
    | _ => Some({state: next})
    }
  }
}
let relativityHourglass_updateState = ({state, event}: context) =>
  switch Input.point(event.x, event.y)->Option.flatMap(octant) {
  | None => state
  | Some(direction) =>
    let lights = Input.collect(state.relativity.lights, event.id, direction)
    {...state, relativity: {...state.relativity, lights}}
  }
let relativityYellowHourglass_condition = ({state, event} as context: context) =>
  active(context) &&
  state.relativity.yellow->Array.length < 3 &&
  !(state.relativity.yellow->Array.includes(event.sourceId))
let relativityYellowHourglass_updateState = ({state, event}: context) => {
  ...state,
  relativity: {
    ...state.relativity,
    yellow: state.relativity.yellow->Array.concat([event.sourceId]),
  },
}

let rules =
  [
    onCast(
      "ultimate-relativity-raidwide",
      {abilityId: One("9D4A"), source: oracle},
      bigAoe(),
      ~delayMs=Fixed(4000.0),
    ),
    bindEffectDecision({
      id: "relativity-debuffs",
      eventKind: GainsEffect,
      match: {effectId: Many(["997", "99E"])},
      condition: active,
      postRun: relativityDebuffs_postRun,
    }),
    bindCombatant({
      id: "relativity-hourglass",
      eventKind: AddedCombatant,
      match: {npcBaseId: One("17832")},
      condition: active,
      updateState: relativityHourglass_updateState,
    }),
    bindTether({
      id: "relativity-yellow-hourglass",
      eventKind: Tether,
      match: {id: One("0086")},
      condition: relativityYellowHourglass_condition,
      updateState: relativityYellowHourglass_updateState,
    }),
  ]
  ->Array.concat(
    [4000.0, 11000.0, 16000.0, 21000.0, 26000.0, 31000.0]->Array.mapWithIndex(relativityStep),
  )
  ->Array.concat([
    bindEffect({
      id: "relativity-rewind-gaze",
      eventKind: GainsEffect,
      match: {effectId: One("994")},
      condition: FruOraclePhase.personalReminder(Relativity, _),
      delayMs: EffectReminder.beforeExpiry(4000.0),
      task: EffectReminder.replaceOnRefresh(~cancelOn=endOracleMechanic, ()),
      guard: EffectReminder.isActive,
      alert: authoredAlert(
        "lookAway",
        ~options={severity: Alarm, durationMs: 4000.0, countdownMs: 4000.0},
      ),
    }),
  ])
