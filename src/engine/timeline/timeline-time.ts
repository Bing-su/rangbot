import { z } from "zod";

const millisecondsPerSecond = 1000;
const ticksPerSecond = 10;
const maximumSeconds = 10_000_000_000;
const defaultWindowMs = 2500;

const seconds = z
  .number()
  .finite()
  .nonnegative()
  .max(maximumSeconds)
  .refine(
    (value) => Math.abs(value * ticksPerSecond - Math.round(value * ticksPerSecond)) <= 1e-7,
    "Time must use 0.1-second units, for example 42.5",
  );

function toMilliseconds(value: number) {
  return Math.round(value * ticksPerSecond) * (millisecondsPerSecond / ticksPerSecond);
}

const authoredMilliseconds = seconds.transform(toMilliseconds);
const milliseconds = z
  .number()
  .int()
  .nonnegative()
  .max(maximumSeconds * millisecondsPerSecond);

function windowOffsets(
  role: string,
  beforeMs?: number,
  afterMs?: number,
): { beforeMs: number; afterMs: number | undefined } {
  return role === "until"
    ? { beforeMs: beforeMs ?? 0, afterMs }
    : { beforeMs: beforeMs ?? defaultWindowMs, afterMs: afterMs ?? defaultWindowMs };
}

interface Timing {
  readonly atMs?: number | undefined;
  readonly beforeMs: number;
  readonly afterMs?: number | undefined;
}

type TimeWindowBounds = { startMs: number; endMs: number };

function windowBounds(timing: Timing, atMs = timing.atMs): TimeWindowBounds {
  if (atMs === undefined) {
    return { startMs: Number.NEGATIVE_INFINITY, endMs: Number.POSITIVE_INFINITY };
  }
  return {
    startMs: atMs - timing.beforeMs,
    endMs: atMs + (timing.afterMs ?? Number.POSITIVE_INFINITY),
  };
}

function inWindow(timing: Timing, localMs: number): boolean {
  const { startMs, endMs } = windowBounds(timing);
  return localMs >= startMs && localMs < endMs;
}

export {
  authoredMilliseconds,
  defaultWindowMs,
  inWindow,
  milliseconds,
  millisecondsPerSecond,
  windowBounds,
  windowOffsets,
};
