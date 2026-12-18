module Rows = OverlayRows
module NativeTimeline = RoutedTimeline
module Display = TimelineDisplay
module Text = LocalizedText

type catalog = I18nextRuntime.instance
type numberFormat
type values = ContentRuntime.values
type instruction
type sizes
type opacity

type locale = {
  uiLanguage: string,
  contentLanguage: string,
  translate: Text.t,
  numbers: numberFormat,
  contentFor: option<string> => catalog,
}
type options = {
  scale: float,
  style: string,
  timelineDensity: string,
  timelineOptions?: OverlayCountdown.options,
  surfaceSizes: sizes,
  surfaceOpacity: opacity,
  overlayTimeline: bool,
  overlayAlerts: bool,
  timelineAtMs?: float,
  alertDurationMs: float,
}
type alert = {
  contentId?: string,
  messageKey: string,
  speechKey?: string,
  values?: values,
  dueMs: float,
  durationMs?: float,
  countdownMs?: float,
  instruction: option<instruction>,
  icon?: CombatIcon.id,
  severity?: string,
}
type translation = ContentRuntime.translation
type alerts = array<alert>
type translationOptions = ContentRuntime.messageOptions
type translatedAlert = {alert: alert, translation: translation}
type renderedAlert = {
  actionKey: option<string>,
  issuedAtMs: float,
  instruction: option<instruction>,
  icon: option<CombatIcon.id>,
  severity: option<string>,
  text: string,
  remainingMs: float,
  countdownRemainingMs?: float,
}
type displayHeader = {title: option<string>, elapsedMs: option<float>}
type surfaces = {
  alerts: array<renderedAlert>,
  timeline: array<Rows.item>,
  language: string,
  scale: float,
  style: string,
  timelineDensity: string,
  timelineOptions: option<OverlayCountdown.options>,
  surfaceSizes: sizes,
  surfaceOpacity: opacity,
  timelineVisible: bool,
}
type model = {
  alerts: array<translatedAlert>,
  timeline: array<TimelineLayout.entry>,
  frame: OverlayPreview.frame,
}

let translateContent = (catalog, key, options: translationOptions) =>
  ContentRuntime.translate(catalog, key, Some(options))
let translateTimeline = (catalog, key, options: translationOptions) =>
  ContentRuntime.translateTimeline(catalog, key, Some(options))

@get external role: NativeTimeline.session => option<string> = "role"
@get external elapsedMs: NativeTimeline.session => float = "elapsedMs"
@send external formatNumber: (numberFormat, float) => string = "format"
@val @scope("Math") external ceil: float => float = "ceil"
@val @scope("JSON") external jsonKey: 'value => string = "stringify"
@val @scope("Object")
external frameFrom: (
  displayHeader,
  OverlayTimelineStatus.timelineState,
  surfaces,
) => OverlayPreview.frame = "assign"

let mechanicIcons = Map.fromArray([
  ("global.aoe", CombatIcon.Raidwide),
  ("global.bigAoe", CombatIcon.Raidwide),
  ("global.spread", CombatIcon.Spread),
  ("global.stack", CombatIcon.Stack),
  ("global.stackOnYou", CombatIcon.Stack),
  ("global.stackOnPlayer", CombatIcon.Stack),
  ("global.tankBuster", CombatIcon.Tankbuster),
  ("global.tankBusterOnYou", CombatIcon.Tankbuster),
  ("global.tankBusterOnPlayer", CombatIcon.Tankbuster),
  ("global.sharedTankBuster", CombatIcon.Tankbuster),
  ("global.sharedTankBusterOnYou", CombatIcon.Tankbuster),
  ("global.sharedTankBusterOnPlayer", CombatIcon.Tankbuster),
])

let missingTranslation = (locale, key) =>
  Text.format(locale.translate, "live.missingTranslation", dict{"key": key})

let translateAlerts = (alerts, locale) =>
  alerts->Array.map(alert => {
    let translation = translateContent(
      locale.contentFor(alert.contentId),
      alert.messageKey,
      {language: locale.contentLanguage, values: ?alert.values},
    )
    {alert, translation}
  })

let alertMessage = ({alert, translation}, elapsedMs, durationMs, locale): renderedAlert => {
  let message: renderedAlert = {
    // Countdown alerts keep their distinct timing even when the action has the same text.
    actionKey: Option.isNone(alert.countdownMs)
      ? Some(jsonKey((alert.contentId, alert.messageKey, alert.values)))
      : None,
    issuedAtMs: alert.dueMs,
    instruction: alert.instruction,
    icon: alert.icon->Option.orElse(mechanicIcons->Map.get(alert.messageKey)),
    severity: alert.severity,
    text: switch translation {
    | ContentRuntime.Translated({text}) => text
    | ContentRuntime.Missing(_) => missingTranslation(locale, alert.messageKey)
    },
    remainingMs: alert.dueMs +. alert.durationMs->Option.getOr(durationMs) -. elapsedMs,
  }
  switch alert.countdownMs {
  | None => message
  | Some(countdownMs) => {...message, countdownRemainingMs: alert.dueMs +. countdownMs -. elapsedMs}
  }
}

let timelineText = (locale, id, name) =>
  translateTimeline(locale.contentFor(Some(id)), name, {language: locale.contentLanguage})

let diagnosticRow = (entry: NativeTimeline.upcomingRow, locale): TimelineLayout.entry => {
  let translated = timelineText(locale, entry.contentId, entry.name)
  let fallback = missingTranslation(locale, entry.id)
  let (label, lang) = switch translated {
  | ContentRuntime.Translated({text, language}) => (text, language)
  | ContentRuntime.Missing(_) => (fallback, locale.uiLanguage)
  }
  let row: TimelineLayout.entry = {
    label,
    lang,
    remaining: locale.numbers->formatNumber(ceil(entry.remainingMs /. 1000.0)),
    remainingMs: entry.remainingMs,
  }
  switch entry.progress {
  | None => row
  | Some(progress) => {...row, progress}
  }
}

let timelineLabel = (locale, id, name) => {
  let result = timelineText(locale, id, name)
  switch result {
  | ContentRuntime.Translated({text}) => text
  | ContentRuntime.Missing(_) => missingTranslation(locale, name)
  }
}

let optionLabel = (locale, id, option: Display.choiceOption) => {
  let name = option.name->Option.mapOr("", timelineLabel(locale, id, _))
  if name != "" {
    let key = option.unresolved
      ? "overlay.timeline.namedUnresolved"
      : "overlay.timeline.namedOption"
    Text.format(locale.translate, key, dict{"name": name, "lng": locale.contentLanguage})
  } else {
    let key = option.unresolved ? "overlay.timeline.optionUnresolved" : "overlay.timeline.option"
    Text.format(locale.translate, key, dict{"count": option.number})
  }
}

external recipientName: TimelineScopes.recipient => string = "%identity"
external timingName: TimelineScopes.timing => string = "%identity"

let eventLabel = (locale, id, name, eventId, audience: TimelineScopes.audience) => {
  let translated = timelineText(locale, id, name)
  let label = switch translated {
  | ContentRuntime.Translated({text}) => text
  | ContentRuntime.Missing(_) => missingTranslation(locale, eventId)
  }
  switch audience {
  | Some(audience) if label != "" =>
    let key = "overlay.timeline.audience." ++ recipientName(audience)
    label ++ " · " ++ Text.format(locale.translate, key, dict{"lng": locale.contentLanguage})
  | _ => label
  }
}

type decoration = {
  contentId: string,
  id: string,
  transitionId: string,
  displayGroup: option<string>,
  countdownLabel: option<string>,
  importance: option<TimelineScopes.importance>,
  label: string,
  remaining: string,
}
@val @scope("Object")
external decorate: (dict<unit>, Display.eventRow, decoration) => Rows.row = "assign"

let displayEvent = (row: Display.eventRow, contentId, locale, role) => {
  let addressed = row.audience->Option.mapOr(false, audience => {
    let recipient = recipientName(audience)
    recipient == "personal" || Some(recipient) == role
  })
  let countdownLabel = switch row.timing {
  | Some(timing) if !row.active && !row.relative && row.route != TimelineState.UnresolvedRoute =>
    let key = "overlay.timeline.timer." ++ timingName(timing)
    Some(Text.format(locale.translate, key, dict{"lng": locale.contentLanguage}))
  | _ => None
  }
  decorate(
    Dict.make(),
    row,
    {
      contentId,
      id: NativeTimeline.contentOwner(contentId, row.id),
      transitionId: NativeTimeline.contentOwner(contentId, row.eventId),
      displayGroup: row.displayGroup->Option.map(NativeTimeline.contentOwner(contentId, _)),
      countdownLabel,
      importance: addressed ? Some(High) : row.importance,
      label: eventLabel(locale, contentId, row.name, row.eventId, row.audience),
      remaining: "",
    },
  )
}

type optionRow = {
  id: string,
  confirmationKey: option<string>,
  label: string,
  actions: array<Rows.row>,
  omitted: int,
}
type choice = {kind: string, id: string, options: array<optionRow>}
type marker = {id: string, label: string, remaining: string}
external asDisplay: NativeTimeline.displayRow => Display.displayRow = "%identity"
external asEvent: NativeTimeline.displayRow => Display.eventRow = "%identity"
external asChoice: choice => Rows.item = "%identity"
external asItem: Rows.row => Rows.item = "%identity"
@get external owner: NativeTimeline.displayRow => string = "contentId"
@val @scope("Object")
external decorateMarker: (dict<unit>, NativeTimeline.displayRow, marker) => Rows.row = "assign"

let choiceRows = (
  contentId,
  rowId,
  selectionId,
  options: array<Display.choiceOption>,
  locale,
  role,
) =>
  options->Array.filterMap(option => {
    let label = optionLabel(locale, contentId, option)
    let actions =
      option.actions
      ->Array.map(action => displayEvent(action, contentId, locale, role))
      ->Array.filter(action => action.label != "")
    if actions->Array.length == 0 {
      None
    } else {
      Some({
        id: jsonKey((rowId, option.id)),
        confirmationKey: selectionId->Option.map(selection =>
          OverlayTimelineStatus.timelineOptionKey(contentId, selection, option.id)
        ),
        label,
        actions,
        omitted: option.omitted,
      })
    }
  })

let loopLabel = (locale, iteration, total, preview) =>
  switch iteration {
  | None => ""
  | Some(count) =>
    let key = Option.isSome(total)
      ? "overlay.timeline.loopOfTotal"
      : "overlay.timeline.loopIteration"
    let values = {"count": count, "total": total}
    let text = Text.format(locale.translate, key, values)
    preview == Some(true) && text != ""
      ? Text.format(locale.translate, "overlay.timeline.loopPreview", dict{"iteration": text})
      : text
  }

let displayItem = (item, locale, role) => {
  let contentId = owner(item)
  let visible = (row: Rows.row) => row.label == "" ? None : Some(asItem(row))
  let marker = (id, label) =>
    visible(
      decorateMarker(
        Dict.make(),
        item,
        {id: NativeTimeline.contentOwner(contentId, id), label, remaining: ""},
      ),
    )
  let named = (id, key) => marker(id, Text.text(locale.translate, key))
  switch asDisplay(item) {
  | Display.EventRow(_) => visible(displayEvent(asEvent(item), contentId, locale, role))
  | ChoiceRow({id, selectionId, options}) =>
    let options = choiceRows(contentId, id, selectionId, options, locale, role)
    options->Array.length == 0 ? None : Some(asChoice({kind: "choice", id, options}))
  | LoopRow({id, ?iteration, ?totalIterations, ?loopPreview}) =>
    marker(id, loopLabel(locale, iteration, totalIterations, loopPreview))
  | MergeRow({id, ?relative}) =>
    named(id, relative == Some(false) ? "overlay.timeline.mergePoint" : "overlay.timeline.merge")
  | TruncatedRow({id}) => named(id, "overlay.timeline.truncated")
  | ErrorRow({id}) => named(id, "overlay.timeline.error")
  | WaitingRow({id}) => named(id, "overlay.timeline.waiting")
  }
}

let create = (state, alerts: alerts, locale, options): model => {
  let translated = translateAlerts(alerts, locale)
  let projection = state->Option.map(state =>
    NativeTimeline.routeTimeline(
      state,
      Some({
        atMs: ?options.timelineAtMs,
        includeHistory: options.timelineOptions->Option.mapOr(true, settings =>
          settings.history != 0
        ),
      }),
    )
  )
  let header = projection->Option.flatMap(view => view.header)
  let timeline = projection->Option.mapOr([], view =>
    view.upcoming
    ->Array.map(entry => diagnosticRow(entry, locale))
    ->Array.filter(row => row.label != "")
  )
  let current = state->Option.map(NativeTimeline.projected)
  let role = current->Option.flatMap(role)
  let rows =
    projection->Option.mapOr([], view =>
      view.display->Array.filterMap(item => displayItem(item, locale, role))
    )
  let translateName = (id, name) => timelineLabel(locale, id, name)
  // Visibility only changes what is sent to the game. Diagnostics keep the same history.
  let timelineState = OverlayTimelineStatus.timelineStatus(
    projection,
    locale.translate,
    translateName,
    locale.contentLanguage,
    (item: OverlayTimelineStatus.completedEvent) =>
      eventLabel(locale, item.contentId, item.name, item.eventId, item.audience),
  )
  let alerts = options.overlayAlerts
    ? translated->Array.map(alert =>
        alertMessage(alert, current->Option.mapOr(0.0, elapsedMs), options.alertDurationMs, locale)
      )
    : []
  let frame = frameFrom(
    {
      title: header->Option.map(header => translateName(header.id, header.name)),
      elapsedMs: header->Option.map(header => header.elapsedMs),
    },
    timelineState,
    {
      alerts,
      timeline: options.overlayTimeline ? rows : [],
      language: locale.uiLanguage,
      scale: options.scale,
      style: options.style,
      timelineDensity: options.timelineDensity,
      timelineOptions: options.timelineOptions,
      surfaceSizes: options.surfaceSizes,
      surfaceOpacity: options.surfaceOpacity,
      timelineVisible: options.overlayTimeline,
    },
  )
  {alerts: translated, timeline, frame}
}
