import { z } from "zod";

interface Palette {
  background: string;
  foreground: string;
  muted: string;
  border: string;
  progress: string;
  active: string;
  track: string;
  progressFill: string;
  activeFill: string;
  row: string;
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
      border: "#56606b",
      progress: "#7ddcdf",
      active: "#ffbd76",
      track: "#7ddcdf18",
      progressFill: "#7ddcdf30",
      activeFill: "#ffbd7630",
      row: "#ffffff12",
      alertBackground: "#0f1319",
      severity: { alarm: "#ff9692", alert: "#ffe08a", info: "#f1f5f9" },
    },
    light: {
      background: "#f8fafc",
      foreground: "#0f172a",
      muted: "#526070",
      border: "#c1c9d0",
      progress: "#227a83",
      active: "#994a06",
      track: "#227a8312",
      progressFill: "#227a8324",
      activeFill: "#994a0624",
      row: "#0f172a0a",
      alertBackground: "#0f1319",
      severity: { alarm: "#ff9692", alert: "#ffe08a", info: "#f1f5f9" },
    },
  } as const satisfies Record<z.infer<typeof style>, Palette>,
  presentation = { palettes, style };
export { presentation };
