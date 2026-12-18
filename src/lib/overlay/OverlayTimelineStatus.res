type completed = {age: float, label: string}
type status = {
  phase: option<string>,
  nowLabel: string,
  gapLabel: string,
  originMs: option<float>,
  clockKey: string,
  synchronizationLabel: string,
  completed: dict<completed>,
  signals: array<OverlayRowMotion.signal>,
}
type timelineState = {timelineKey?: string, timelineStatus?: status}
type completedEvent = {...TimelineCompletions.recent, contentId: string}

@val @scope("JSON") external jsonKey: 'value => string = "stringify"

let timelineOptionKey = (contentId, choiceId, optionId) => jsonKey((contentId, choiceId, optionId))

let describe = (signal, contentId, translate, label, language): OverlayRowMotion.signal => {
  let text = LocalizedText.text(translate, _)
  let format = (key, values) => LocalizedText.format(translate, key, values)
  switch signal {
  | TimelineStatus.MergedChoice({id}) => {
      id: RoutedTimeline.contentOwner(contentId, id),
      icon: CombatIcon.Merge,
      label: text("overlay.timeline.mergePoint"),
    }
  | UnresolvedChoice({id}) => {
      id: RoutedTimeline.contentOwner(contentId, id),
      icon: CombatIcon.Choice,
      label: text("overlay.timeline.pathUnresolved"),
    }
  | SelectedChoice({id, optionId, number, name}) =>
    let name = name->Option.mapOr("", label(contentId, _))
    let text =
      name == ""
        ? format("overlay.timeline.pathSelected", dict{"count": number})
        : format("overlay.timeline.namedSelected", dict{"name": name, "lng": language})
    {
      id: RoutedTimeline.contentOwner(contentId, id),
      icon: CombatIcon.Selected,
      confirmedOption: timelineOptionKey(contentId, id, optionId),
      compactLabel: "#" ++ Int.toString(number),
      persistent: true,
      label: text,
    }
  | ExitedLoop({id}) => {
      id: RoutedTimeline.contentOwner(contentId, id),
      icon: CombatIcon.Loop,
      label: text("overlay.timeline.loopExited"),
    }
  | RunningLoop({id, count, total}) =>
    let first = Int.toString(count)
    let (text, compactLabel) = switch total {
    | None => (format("overlay.timeline.loopIteration", dict{"count": count}), "×" ++ first)
    | Some(total) =>
      let key = total == count ? "overlay.timeline.loopLast" : "overlay.timeline.loopOfTotal"
      (format(key, dict{"count": count, "total": total}), first ++ "/" ++ Int.toString(total))
    }
    {
      id: RoutedTimeline.contentOwner(contentId, id),
      icon: CombatIcon.Loop,
      label: text,
      compactLabel,
      persistent: true,
      iteration: count,
    }
  }
}

let timelineStatus = (
  projection: option<RoutedTimeline.view>,
  translate,
  label,
  language,
  eventLabel,
): timelineState =>
  switch projection {
  | None => {}
  | Some({active, key}) =>
    switch active->Array.get(0) {
    | None => {}
    | Some(first) =>
      let completed = Dict.make()
      let signals = []
      active->Array.forEach((current: RoutedTimeline.status) => {
        current.signals->Array.forEach(signal =>
          signals->Array.push(describe(signal, current.id, translate, label, language))
        )
        current.completed->Array.forEach(item => {
          let text = eventLabel({
            id: item.id,
            name: item.name,
            eventId: item.eventId,
            audience: item.audience,
            age: item.age,
            contentId: current.id,
          })
          if text != "" {
            completed->Dict.set(
              RoutedTimeline.contentOwner(current.id, item.id),
              {age: item.age, label: text},
            )
          }
        })
      })
      {
        timelineKey: jsonKey((key, language)),
        timelineStatus: {
          phase: first.phaseName->Option.map(name => label(first.id, name)),
          nowLabel: LocalizedText.text(translate, "overlay.timeline.now"),
          gapLabel: LocalizedText.format(translate, "overlay.timeline.gap", dict{"time": "{time}"}),
          clockKey: jsonKey((first.id, first.clockId)),
          originMs: first.originMs,
          synchronizationLabel: LocalizedText.format(
            translate,
            "overlay.timeline.syncChange",
            dict{"delta": "{time}"},
          ),
          signals,
          completed,
        },
      }
    }
  }
