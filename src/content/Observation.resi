type t<'value>
type partnership<'value> = {
  actor: WorldState.actor,
  name: string,
  link: 'value,
  others: array<(string, 'value)>,
}
type targetedPlayers = {me: string, targets: array<string>}

type subject
let player: subject
let actorOf: t<partnership<'value>> => subject
let byTarget: array<(string, 'value)> => subject => t<'value>
let partnerOf: (subject, array<(string, 'value)>) => t<partnership<'value>>
let castTargets: (EncounterDefinition.enemy, string) => t<targetedPlayers>
let latestCast: (EncounterDefinition.enemy, array<(string, 'value)>) => t<'value>
let sequence: (EncounterDefinition.enemy, array<(string, 'value)>, ~limit: int) => t<array<'value>>
type guidance = RaidTrigger.guidance<array<EncounterDefinition.authoredAlert>>
type decision<'value> = 'value => guidance
type rec rule<'value> = {
  withLatest: 'other. t<'other> => rule<('value, 'other)>,
  consume: (string, ~afterFirstMs: float=?, decision<'value>) => EncounterDefinition.trigger,
  oncePerPhase: 'state. (
    string,
    ~phase: 'state => option<string>,
    ~cancelOn: EncounterDefinition.taskCancellation,
    ~afterFirstMs: float=?,
    decision<'value>,
  ) => EncounterDefinition.trigger,
}
let on: t<'value> => rule<'value>

let show: (string, ~options: EncounterDefinition.calloutOptions=?) => guidance
