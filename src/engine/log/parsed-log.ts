import { logInput } from "./log-input";

// Preserve the observation-only entry point while live/replay consumers also receive the complete source record.
const parseLine = (line: string): ReturnType<typeof logInput.read>["parsed"] =>
  logInput.read(line).parsed;

export { parseLine };
