import { z } from "zod";

const schema = z.enum(["textAndSound", "sound", "text", "none"]);
type AlertOutputMode = z.infer<typeof schema>;

const alertOutput = {
  schema,
  defaultMode: "textAndSound",
  includesSound: (mode: AlertOutputMode) => mode === "textAndSound" || mode === "sound",
  includesText: (mode: AlertOutputMode) => mode === "textAndSound" || mode === "text",
} as const;

export { alertOutput };
export type { AlertOutputMode };
