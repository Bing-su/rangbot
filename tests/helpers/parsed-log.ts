import { logInput } from "$src/engine/log/log-input";

const parseLine = (line: string): ReturnType<typeof logInput.read>["parsed"] =>
  logInput.read(line).parsed;

export { parseLine };
