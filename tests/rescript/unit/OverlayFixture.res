type alert = OverlayFrame.alert
type item = OverlayRows.item
type frame = OverlayFrame.t
let event = row => OverlayRows.Entry(row)
let choice = choice => OverlayRows.Choice(choice)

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
  SurfacePlan.surfacePlan(surface, frame, age, paused, None, None)
