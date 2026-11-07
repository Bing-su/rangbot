import { z } from "zod";

// IDs describe combat meaning so artwork can change without rewriting encounters.
const iconSchema = z.enum([
  "status.info",
  "status.warning",
  "mechanic.spread",
  "mechanic.stack",
  "mechanic.tankbuster",
  "mechanic.raidwide",
  "mechanic.move",
  "structure.choice",
  "structure.merge",
  "structure.loop",
]);

export { iconSchema };
