type state = {
  mementoCasts: int,
  reapingCasts: int,
  reapingDirections: array<string>,
  grandCrossTargets: array<string>,
  specterCasts: int,
  specterRows: array<string>,
  circleCasts: int,
  cropActors: dict<PositionEvidence.reference>,
  cropOrder: array<string>,
  macabreReminderHits: array<string>,
}
type context = {state: state}
type cast = {abilityId: string}
type castContext = {state: state, event: cast}

let initialState = () => {
  mementoCasts: 0,
  reapingCasts: 0,
  reapingDirections: [],
  grandCrossTargets: [],
  specterCasts: 0,
  specterRows: [],
  circleCasts: 0,
  cropActors: Dict.make(),
  cropOrder: [],
  macabreReminderHits: [],
}
