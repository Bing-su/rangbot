import { z } from "zod";

interface Palette {
  background: string;
  foreground: string;
  muted: string;
  forecast: string;
  border: string;
  progress: string;
  focus: string;
  focusTrack: string;
  focusFill: string;
  transition: string;
  transitionFill: string;
  track: string;
  progressFill: string;
  alertBackground: string;
  severity: { alarm: string; alert: string; info: string };
}

// Add theme IDs here; the picker uses this schema and every ID requires a palette below.
const style = z.enum(["light", "dark"]),
  palettes = {
    dark: {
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
      severity: { alarm: "#ff9692", alert: "#ffe08a", info: "#f1f5f9" },
    },
    light: {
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
      severity: { alarm: "#ff9692", alert: "#ffe08a", info: "#f1f5f9" },
    },
  } as const satisfies Record<z.infer<typeof style>, Palette>,
  timelineDensity = z.enum(["comfortable", "compact"]),
  presentation = { palettes, style, timelineDensity };
export { presentation };
