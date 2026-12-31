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
let latestExecution: EncounterDefinition.castSource<'value> => t<'value>
type history
type reaction<'message> = {...MechanicMachine.output<'message>, consume?: bool}
let react: (
  ~id: string,
  ~read: t<'value>,
  ~react: (option<'value>, 'message, MechanicMachine.environment<'message>) => reaction<'message>,
  array<MechanicMachine.listener<history, 'message>>,
) => EncounterDefinition.trigger
type guidance = RaidTrigger.guidance<array<EncounterDefinition.authoredAlert>>
let outcome: (guidance, ~state: 'state=?) => EncounterDefinition.decision<'state>
type guidanceFor<'value> = 'value => guidance
let consumeOnCast: (
  EncounterDefinition.castSource<'cast>,
  string,
  ~read: t<'value>,
  guidanceFor<('cast, 'value)>,
) => EncounterDefinition.trigger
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
type consumption = OnAttempt | OnSuccess | Never
type castRule<'attack, 'value> = {
  id: string,
  on: EncounterDefinition.castSource<'attack>,
  at: EncounterDefinition.castTime,
  read: t<'value>,
  consume: consumption,
  decide: (('attack, option<'value>)) => MechanicHandler.output,
}
let rule: castRule<'attack, 'value> => EncounterDefinition.trigger
let onEach: (
  string,
  EncounterDefinition.castSource<'attack>,
  ~latest: EncounterDefinition.castSource<'value>,
  ~access: access,
  ~trigger: assignmentTrigger=?,
  ~suppressMs: float=?,
  ~cancelOn: EncounterDefinition.taskCancellation=?,
  guidanceFor<('attack, option<'value>)>,
) => EncounterDefinition.trigger
let sequence: (EncounterDefinition.castSource<'value>, ~limit: int) => t<array<'value>>
type windowRule<'value> = {
  consume: (string, guidanceFor<'value>) => EncounterDefinition.trigger,
  oncePerPhase: 'state. (
    string,
    ~phase: 'state => option<string>,
    ~cancelOn: EncounterDefinition.taskCancellation,
    guidanceFor<'value>,
  ) => EncounterDefinition.trigger,
}
type windowStart<'value> = {
  ...windowRule<'value>,
  read: 'result. t<'result> => windowRule<'result>,
}
let on: (t<'value>, ~afterFirstMs: float=?) => windowStart<'value>

let onEffectLoss: (EncounterDefinition.enemy, string, ~read: t<'value>) => windowRule<'value>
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
