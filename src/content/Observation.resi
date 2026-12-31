type t<'value>
type partnership<'value> = {
  id: string,
  role: Null.t<string>,
  name: string,
  link: 'value,
  others: array<(string, 'value)>,
}
type targetedPlayers = {me: string, targets: array<string>}

type subject
let player: subject
let actorOf: t<partnership<'value>> => subject
let pair: (t<'a>, t<'b>) => t<('a, 'b)>
let optional: t<'value> => t<option<'value>>
let personalEffect: (~fromBoss: EncounterDefinition.enemy=?, array<(string, 'value)>) => t<'value>
let effectOn: (
  EncounterDefinition.enemy,
  EncounterDefinition.effectEvent,
  array<(string, 'value)>,
) => t<'value>
let byTarget: array<(string, 'value)> => subject => t<'value>
let partnerOf: (subject, array<(string, 'value)>) => t<partnership<'value>>
let castTargets: (EncounterDefinition.enemy, string) => t<targetedPlayers>
let latest: EncounterDefinition.castSource<'value> => t<'value>
type guidance = RaidTrigger.guidance<array<EncounterDefinition.authoredAlert>>
let outcome: (guidance, ~state: 'state=?) => EncounterDefinition.decision<'state>
type decision<'value> = 'value => guidance
let latestMarker: array<(string, 'value)> => t<'value>
type input<'state, 'value> = State('state => 'value) | Observed(t<'value>)
type receipt<'state> = {state: 'state, nowMs: float}
type cast<'attack> = {attack: 'attack, position: option<CompassGeometry.point>}
let at: (
  EncounterDefinition.castSource<'attack>,
  EncounterDefinition.castTime,
  string,
  ~condition: 'state => bool=?,
  ~suppressGroupMs: float=?,
  ~updateState: receipt<'state> => 'state=?,
  ~capture: input<'state, 'locked>,
  ~guard: ('locked, 'state) => bool=?,
  ~read: input<'state, 'current>,
  (cast<'attack>, 'locked, 'current) => EncounterDefinition.decision<'state>,
) => EncounterDefinition.trigger
type access = Once | Repeat
type assignmentTrigger = OnCast(EncounterDefinition.castTime) | OnImpact
let onEach: (
  string,
  EncounterDefinition.castSource<'attack>,
  ~latest: EncounterDefinition.castSource<'value>,
  ~access: access,
  ~trigger: assignmentTrigger=?,
  ~suppressMs: float=?,
  ~cancelOn: EncounterDefinition.taskCancellation=?,
  decision<('attack, option<'value>)>,
) => EncounterDefinition.trigger
let sequence: (EncounterDefinition.castSource<'value>, ~limit: int) => t<array<'value>>
type rule<'value> = {
  consume: (string, decision<'value>) => EncounterDefinition.trigger,
  oncePerPhase: 'state. (
    string,
    ~phase: 'state => option<string>,
    ~cancelOn: EncounterDefinition.taskCancellation,
    decision<'value>,
  ) => EncounterDefinition.trigger,
}
let on: (t<'value>, ~afterFirstMs: float=?) => rule<'value>

let onEffectLoss: (EncounterDefinition.enemy, string, ~read: t<'value>) => rule<'value>
let show: (string, ~options: EncounterDefinition.calloutOptions=?) => guidance

type targetSource = Casts(EncounterDefinition.castMatch) | Markers(EncounterDefinition.markerMatch)
let onTargets: (
  string,
  targetSource,
  ~afterFirstMs: float,
  ~suppressMs: float,
  ~cancelOn: EncounterDefinition.taskCancellation=?,
  ~onStart: 'state => 'state=?,
  ('state, option<bool>) => EncounterDefinition.decision<'state>,
) => EncounterDefinition.trigger
