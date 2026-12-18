type style = | @as("light") Light | @as("dark") Dark

// Settings uses these keys for persisted theme preferences.
let styles = [Light, Dark]

@get external style: OverlayPreview.frame => style = "style"

let font = "\"Inter Variable\", \"Malgun Gothic\", sans-serif"
let numberFont = "\"Inter Tabular\", " ++ font

type severityColors = {alarm: string, alert: string, info: string}

type palette = {
  background: string,
  foreground: string,
  muted: string,
  forecast: string,
  border: string,
  progress: string,
  focus: string,
  focusTrack: string,
  focusFill: string,
  transition: string,
  transitionFill: string,
  track: string,
  progressFill: string,
  alertBackground: string,
  severity: severityColors,
}

let dark: palette = {
  background: "#11161c",
  foreground: "#f8fafc",
  muted: "#b7bec8",
  forecast: "#aecaf3",
  border: "#56606b",
  progress: "#7ddcdf",
  focus: "#ffbd76",
  focusTrack: "#ffba461f",
  focusFill: "#ffba4638",
  transition: "#c4a7ff",
  transitionFill: "#ac86ff30",
  track: "#7ddcdf18",
  progressFill: "#7ddcdf30",
  alertBackground: "#0f1319",
  severity: {alarm: "#ff9692", alert: "#ffe08a", info: "#f1f5f9"},
}

let light: palette = {
  background: "#f8fafc",
  foreground: "#0f172a",
  muted: "#526070",
  forecast: "#355b8a",
  border: "#c1c9d0",
  progress: "#227a83",
  focus: "#a45806",
  focusTrack: "#ffb52127",
  focusFill: "#f59e0b45",
  transition: "#7040b8",
  transitionFill: "#8b5cf624",
  track: "#227a8312",
  progressFill: "#227a8324",
  alertBackground: "#0f1319",
  severity: {alarm: "#ff9692", alert: "#ffe08a", info: "#f1f5f9"},
}

let palette = frame =>
  switch style(frame) {
  | Light => light
  | Dark => dark
  }
