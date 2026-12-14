import { z } from "zod";

// IDs describe meaning so artwork can change without rewriting callers.
const iconSchema = z.enum([
  "ui.clock",
  "ui.timer",
  "status.info",
  "status.warning",
  "mechanic.spread",
  "mechanic.stack",
  "mechanic.tankbuster",
  "mechanic.raidwide",
  "mechanic.move",
  "structure.choice",
  "structure.selected",
  "structure.merge",
  "structure.loop",
]);

export { iconSchema };
