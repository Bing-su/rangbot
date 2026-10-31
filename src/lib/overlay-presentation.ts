import { z } from "zod";

const style = z.enum(["light", "dark"]),
  palettes = {
    dark: {
      background: "#17212b",
      foreground: "#f8fafc",
      progress: "#a5b4c2",
      row: "#293745",
      severity: { alarm: "#fca5a5", alert: "#fcd34d", info: "#7dd3fc" },
    },
    light: {
      background: "#f8fafc",
      foreground: "#0f172a",
      progress: "#64748b",
      row: "#e2e8f0",
      severity: { alarm: "#b91c1c", alert: "#b45309", info: "#0284c7" },
    },
  } as const,
  presentation = { palettes, style };
export default presentation;
