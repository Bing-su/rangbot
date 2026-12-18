type numbers
type presentation = {frame: OverlayPreview.frame}
type locale = {
  contentFor: option<string> => ReplayCatalogs.catalog,
  uiLanguage: string,
  contentLanguage: string,
  translate: LocalizedText.t,
  numbers: numbers,
}
type options = {
  timelineAtMs: float,
  overlayTimeline: bool,
  overlayAlerts: bool,
  alertDurationMs: float,
}

@new @scope("Intl") external formatter: string => numbers = "NumberFormat"
@module("../overlay/OverlayModel.res.js")
external project: (
  ReplayTimeline.state,
  array<unit>,
  locale,
  SummerfordPort.options,
) => presentation = "create"
@val @scope("Object")
external playbackOptions: (
  dict<unit>,
  OverlayPreview.appearance,
  options,
) => SummerfordPort.options = "assign"
@get external frameTitle: OverlayPreview.frame => option<string> = "title"
@get external frameRows: OverlayPreview.frame => array<unit> = "timeline"
let openPainter = PreviewPainter.openPainter

@module("lucide") external pause: ShellIcon.icon = "Pause"
@module("lucide") external play: ShellIcon.icon = "Play"
@module("lucide") external restart: ShellIcon.icon = "RotateCcw"

let pauseIcon = ShellIcon.render(pause)
let playIcon = ShellIcon.render(play)
let restartIcon = ShellIcon.render(restart)

let contentFor = (catalogs, id) =>
  switch ReplayCatalogs.get(catalogs, id->Option.getOr("")) {
  | Some(catalog) => catalog
  | None => JsError.throwWithMessage("Replay timeline content has no catalog")
  }

@react.component
let make = (
  ~timeline: ReplayTimeline.timeline,
  ~appearance: OverlayPreview.appearance,
  ~contentLanguage: string,
  ~uiLanguage: string,
  ~catalogs: ReplayCatalogs.t,
  ~translate: LocalizedText.t,
) => {
  let text = key => LocalizedText.text(translate, key)
  let (playback, _) = React.useState(() => ReplayPlaybackStore.createReplayPlayback(timeline))
  React.useLayoutEffect1(() => Some(playback.dispose), [playback])
  let active = React.useSyncExternalStore(
    ~subscribe=playback.subscribe,
    ~getSnapshot=playback.getSnapshot,
  )
  let numbers = React.useMemo1(() => formatter(uiLanguage), [uiLanguage])
  let {frame} = project(
    active.routed,
    [],
    {
      contentFor: id => contentFor(catalogs, id),
      uiLanguage,
      contentLanguage,
      translate,
      numbers,
    },
    playbackOptions(
      Dict.make(),
      appearance,
      {
        timelineAtMs: active.positionMs,
        overlayTimeline: true,
        overlayAlerts: false,
        alertDurationMs: 0.0,
      },
    ),
  )
  let preview = if frame->frameTitle->Option.isNone && frame->frameRows->Array.length == 0 {
    <p className="text-muted-foreground"> {React.string(text("replay.timeline.noTimeline"))} </p>
  } else {
    let prefix = "replay:" ++ Int.toString(active.seekRevision) ++ ":"
    <OverlayPreview
      presentation={OverlayPreview.withPlayback(
        frame,
        prefix,
        {
          playing: active.playing,
          sampledAtMs: active.sampledAtMs,
          positionMs: active.positionMs,
        },
      )}
      width={OverlayPreview.width(frame, Timeline)}
      surface=Timeline
      errorText={text("replay.timeline.renderFailed")}
      label={text("replay.timeline.preview")}
      openPainter
    />
  }
  <ReplayPlayback
    labels={{
      title: text("replay.timeline.title"),
      toggle: text(active.playing ? "replay.timeline.pause" : "replay.timeline.play"),
      restart: text("replay.timeline.restart"),
      position: text("replay.timeline.position"),
    }}
    position={active.positionMs}
    startMs={timeline.startMs}
    endMs={timeline.endMs}
    firstTimelineMs={timeline.firstTimelineMs}
    seek={playback.seek}
    toggle={playback.toggle}
    restartIcon
    toggleIcon={active.playing ? pauseIcon : playIcon}
    preview
  />
}
