module Content = ContentRuntime
type coverage = {en: array<string>, ko: array<string>}
type alert = {messageKey: string, speechKey?: string}

@get external document: SessionTimelineCues.frame => TimelinePlan.timeline = "document"
@get external ruleAlert: RuleTask.definition => option<alert> = "alert"
external cueAlert: SessionFrame.cueTrigger => alert = "%identity"
@send
external resource: (I18nextRuntime.instance, string, string, string) => option<unknown> =
  "getResource"
@val @scope("JSON") external json: 'value => string = "stringify"

let labels = (current: SessionFrame.t) =>
  current.structured->Option.mapOr([], state => state.frame->document->TimelinePlan.displayLabels)
let unique = values => values->Set.fromArray->Set.values->Array.fromIterator

let inspectTimelineState = (current, catalogs: ContentCatalog.catalogs): coverage => {
  let labels = labels(current)
  let names = labels->Array.map(label => label.name)->unique
  let inspect = (locale, catalog) => {
    let conflicts = Content.content.inspectRules(catalog, Timeline, names)
    if conflicts->Array.length > 0 {
      JsError.throwWithMessage(
        "Conflicting timeline translations in " ++ locale ++ ": " ++ json(conflicts),
      )
    }
    labels
    ->Array.filter(label => !Content.content.timelineText(catalog, label.name).matched)
    ->Array.map(label => label.id)
  }
  {en: inspect("en", catalogs.ContentCatalog.en), ko: inspect("ko", catalogs.ko)}
}

let inspectTimeline = (encounter, catalogs) =>
  inspectTimelineState(CombatSession.create(encounter, None), catalogs)

let messageKeys = (encounter: SessionFrame.encounter, catalogs: ContentCatalog.catalogs) => {
  let cues = encounter.timelineTriggers->Array.map(cueAlert)
  let rules = encounter.encounterLogRules->Array.filterMap(ruleAlert)
  cues
  ->Array.concat(rules)
  ->Array.map(alert => alert.messageKey)
  ->Array.concat(catalogs.en.messages->Dict.keysToArray)
  ->Array.concat(catalogs.ko.messages->Dict.keysToArray)
  ->Array.concat(encounter.messageContract->Dict.keysToArray)
  ->Array.concat(cues->Array.concat(rules)->Array.filterMap(alert => alert.speechKey))
  ->unique
}
let inspect = async (encounter, catalogs) => {
  let current = CombatSession.create(encounter, None)
  let translator = await Content.createI18n("en", catalogs)
  let keys = messageKeys(current.encounter, catalogs)
  inspectTimelineState(current, catalogs)->ignore
  let missing = language =>
    keys->Array.filter(key => translator->resource(language, "translation", key)->Option.isNone)
  {en: missing("en"), ko: missing("ko")}
}
