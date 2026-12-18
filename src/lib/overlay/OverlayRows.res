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

type item

@get external kind: item => option<string> = "kind"
external asRow: item => row = "%identity"

let entry = item =>
  switch kind(item) {
  | Some("choice") => None
  | _ => Some(asRow(item))
  }

let isChoice = item =>
  switch kind(item) {
  | Some("choice") => true
  | _ => false
  }
