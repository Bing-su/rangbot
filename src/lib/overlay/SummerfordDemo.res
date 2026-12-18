module Router = EncounterRouter
module Scenario = SummerfordScenario

type advanced = {
  state: RoutedSession.state,
  alerts: array<AlertPresentation.alert>,
  announcements: array<AlertPresentation.alert>,
}
type demo = {registered: EncounterRegistry.registration, advance: float => advanced}

type input = {
  kind: string,
  sourceId: string,
  sequence: int,
  elapsedMs: float,
  imported?: bool,
  line?: string,
  zoneId?: string,
}
external raw: 'value => unknown = "%identity"
external published: array<SessionFrame.alert> => array<AlertPresentation.alert> = "%identity"
external changes: array<SessionFrame.alertChange> => array<AlertPresentation.change> = "%identity"
@get external duration: AlertPresentation.alert => option<float> = "durationMs"

let sourceId = "summerford-demo"
let registration = () =>
  switch EncounterRegistry.registry->Array.find(entry => entry.id == "summerford") {
  | Some(registered) => registered
  | None => JsError.throwWithMessage("Summerford content is unavailable")
  }

let create = scene => {
  let registered = registration()
  let route: Router.route = {
    id: registered.id,
    encounter: raw(registered.encounter),
    zoneIds: registered.zoneIds,
  }
  let seed = Router.create([route], sourceId, Some({logLanguage: "en"}))
  let opening: input = {kind: "zoneSnapshot", sourceId, sequence: 1, elapsedMs: 0.0, zoneId: "86"}
  let state = ref(Router.router.step(seed, raw(opening)).state)
  let visible = ref([])
  let sequence = ref(1)
  let commands = Scenario.createCursor(scene)
  let step = (elapsedMs, text) => {
    sequence := sequence.contents + 1
    let input: input = {kind: "tick", sourceId, sequence: sequence.contents, elapsedMs}
    let input = switch text {
    | None => input
    | Some(text) => {
        ...input,
        kind: "log",
        imported: false,
        line: "[12:00:00.000] ChatLog 00:0038::" ++ text,
      }
    }
    let next = Router.router.step(state.contents, raw(input)).state
    let presented = AlertPresentation.presentAlerts(
      visible.contents,
      next.session.alertChanges->changes,
    )
    let emitted = next.session.alerts->published
    state := next
    visible :=
      presented.visible
      ->Array.concat(emitted->Array.filter(AlertPresentation.canDisplay))
      ->Array.filter(alert =>
        elapsedMs < AlertPresentation.dueMs(alert) +. duration(alert)->Option.getOr(4000.0)
      )
    emitted->Array.concat(presented.announce)
  }
  {
    registered,
    advance: elapsedMs => {
      let announcements =
        commands(elapsedMs)
        ->Array.flatMap(command => step(command.at, Some(command.text)))
        ->Array.concat(step(elapsedMs, None))
      {state: state.contents, alerts: visible.contents, announcements}
    },
  }
}

type api = {
  create: Scenario.scene => demo,
  scenes: array<Scenario.scene>,
  checkpoint: Scenario.scene => float,
  durationMs: float,
}
let summerfordDemo: api = {
  create,
  scenes: Scenario.scenes,
  checkpoint: Scenario.checkpoint,
  durationMs: Scenario.durationMs,
}
