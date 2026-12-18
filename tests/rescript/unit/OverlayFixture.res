type alert = {
  actionKey?: string,
  issuedAtMs?: float,
  remainingMs?: float,
  countdownRemainingMs?: float,
  icon?: CombatIcon.id,
  instruction: option<Instruction.scene>,
  severity?: OverlayVisibility.severity,
  text: string,
}
type choice = {kind: string, id: string, options: TimelineChoiceLayout.options}
type item
external event: OverlayRows.row => item = "%identity"
external choice: choice => item = "%identity"
type frame = {
  timelineKey?: string,
  timelineOptions?: TimelinePreferences.options,
  timelineStatus?: OverlayTimelineStatus.status,
  renderAtMs?: float,
  playback?: OverlayClock.playback,
  surfaceOpacity: SurfacePosition.surfaces<SurfaceGeometry.opacity>,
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
  style: OverlayTheme.style,
  timeline: array<item>,
  timelineDensity: SurfaceOptions.density,
}

// Fixtures author the renderer's data at the same wire boundary as the overlay model.
external preview: frame => OverlayPreview.frame = "%identity"
external rowItem: OverlayRows.row => OverlayRows.item = "%identity"
external items: array<item> => array<OverlayRows.item> = "%identity"

let blank: frame = {
  alerts: [],
  timeline: [],
  scale: 100.0,
  style: Light,
  timelineDensity: Comfortable,
  surfaceSizes: SurfaceOptions.surfaceSize.defaults,
  surfaceOpacity: SurfaceOptions.surfaceOpacity.defaults,
}
let textAlert = (text): alert => {text, instruction: None}
let row = (label): OverlayRows.row => {label, remaining: ""}
let plan = (surface, frame, age, paused) =>
  SurfacePlan.surfacePlan(surface, preview(frame), age, paused, None, None)
