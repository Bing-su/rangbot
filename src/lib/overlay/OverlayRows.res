type row = {
  id?: string,
  transitionId?: string,
  label: string,
  icon?: CombatIcon.id,
  remaining: string,
  remainingMs?: float,
  relative?: bool,
  originBasis?: string,
  countdownLabel?: string,
  route?: string,
  active?: bool,
  importance?: string,
  loopMember?: bool,
  durationMs?: float,
  kind?: string,
  group?: string,
  displayGroup?: string,
}

type optionRow = {
  id?: string,
  label: string,
  actions: array<row>,
  omitted: int,
  confirmationKey?: string,
}
type choice = {id: string, options: array<optionRow>}
type item = Entry(row) | Choice(choice)

let entry = item =>
  switch item {
  | Entry(row) => Some(row)
  | Choice(_) => None
  }

let isChoice = item =>
  switch item {
  | Entry(_) => false
  | Choice(_) => true
  }
