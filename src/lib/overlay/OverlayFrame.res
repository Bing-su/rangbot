type style = | @as("light") Light | @as("dark") Dark
type density = | @as("comfortable") Comfortable | @as("compact") Compact
type playback = {sampledAtMs: float, positionMs: float, playing: bool}
type alert = {
  actionKey?: string,
  issuedAtMs?: float,
  remainingMs?: float,
  countdownRemainingMs?: float,
  icon?: CombatIcon.id,
  instruction: option<Instruction.scene>,
  severity?: RuleTask.severity,
  text: string,
}
type appearance = {
  scale: int,
  style: style,
  timelineDensity: density,
  timelineOptions: TimelinePreferences.options,
  surfaceSizes: SurfacePosition.surfaces<SurfacePosition.size>,
  surfaceOpacity: SurfacePosition.surfaces<SurfacePosition.opacity>,
}
type visibility = {overlayTimeline: bool, overlayAlerts: bool}

type t = {
  timelineKey?: string,
  timelineOptions?: TimelinePreferences.options,
  timelineStatus?: OverlayTimelineStatus.status,
  renderAtMs?: float,
  playback?: playback,
  surfaceOpacity: SurfacePosition.surfaces<SurfacePosition.opacity>,
  positioning?: bool,
  surfaceSizes: SurfacePosition.surfaces<SurfacePosition.size>,
  timelineVisible?: bool,
  title?: string,
  elapsedMs?: float,
  language?: string,
  timeOffsetMs?: float,
  maximumHeight?: float,
  alerts: array<alert>,
  scale: float,
  style: style,
  timeline: array<OverlayRows.item>,
  timelineDensity: density,
}

let fps = (frame: t) =>
  Int.toFloat(Option.getOr(frame.timelineOptions, TimelinePreferences.defaults).fps)
