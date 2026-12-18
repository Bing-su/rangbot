open EncounterDefinition

type context<'state> = {state: 'state, event: targetEvent, world: targetWorld}

let rule = (~abilityId, ~personal, ~away, ~field: RaidCollector.field<'state, array<string>>) =>
  bindAbility({
    id: "deep-freeze",
    eventKind: StartsUsing,
    match: {abilityId: One(abilityId), source: "Enuo"},
    delayMs: Fixed(100.0),
    task: {policy: KeepPending},
    updateState: ({state, event}: context<'state>) =>
      RaidCollector.update(field, state, targets =>
        EncounterActors.addDistinctPlayer(targets, event.targetId)->Option.getOr(targets)
      ),
    postRun: ({state, world}: context<'state>): decision<'state> => {
      let targets = field.read(state)
      let next = field.write(state, [])
      switch world.player.id {
      | Some(id) if targets->Array.length >= 2 =>
        let key = targets->Array.includes(id) ? personal : away
        {state: next, alerts: [authoredAlert(key, ~options={severity: Info, durationMs: 6000.0})]}
      | _ => {state: next, diagnostic: InsufficientEvidence}
      }
    },
  })
