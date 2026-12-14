import { router } from "$src/engine/encounter-router";
import type { replayRecordingSchema } from "$src/engine/replay-recording";
import type { z } from "zod";

type Inputs = z.output<typeof replayRecordingSchema>["inputs"];
type State = ReturnType<typeof router.create>;
type Checkpoint = { index: number; state: State };
type ReplayTimeline = {
  startMs: number;
  endMs: number;
  firstTimelineMs: number;
  createCursor: () => {
    seek: (timeMs: number) => State;
    nextInputMs: () => number | undefined;
  };
};

function lastInputAt(times: readonly number[], target: number): number {
  let first = 0;
  let end = times.length;
  while (first < end) {
    const candidate = Math.floor((first + end) / 2);
    if ((times[candidate] ?? Infinity) <= target) {
      first = candidate + 1;
    } else {
      end = candidate;
    }
  }
  return first - 1;
}

function createCursor(
  inputs: Inputs,
  times: readonly number[],
  checkpoints: readonly Checkpoint[],
  initial: Checkpoint,
  stride: number,
): ReturnType<ReplayTimeline["createCursor"]> {
  let current = initial;
  function seek(timeMs: number): State {
    const target = Math.max(0, lastInputAt(times, timeMs));
    // Prefer the nearest retained state. Normal playback usually continues from the last input.
    const nearest = checkpoints[Math.floor(target / stride)] ?? initial;
    if (target < current.index || nearest.index > current.index) {
      current = nearest;
    }
    while (current.index < target) {
      const index = current.index + 1;
      current = { index, state: router.step(current.state, inputs[index]).state };
    }
    return current.state;
  }
  return { seek, nextInputMs: () => times[current.index + 1] };
}

type TimelineCollector = {
  append: (state: State, timeMs: number) => void;
  finish: () => ReplayTimeline | undefined;
};

function collectReplayTimeline(inputs: Inputs): TimelineCollector {
  const times: number[] = [];
  const checkpoints: Checkpoint[] = [];
  // Keep long recordings seekable without retaining a routed state for each input.
  const stride = Math.max(128, Math.ceil(inputs.length / 127));
  let firstTimelineMs: number | undefined;
  return {
    append(state, timeMs) {
      const index = times.length;
      const at = Math.max(timeMs, times.at(-1) ?? 0);
      times.push(at);
      if (index % stride === 0) {
        checkpoints.push({ index, state });
      }
      if (
        firstTimelineMs === undefined &&
        state.sessions.some(
          ({ session }) =>
            session.structured?.frame.running === true ||
            session.structured?.frame.awaitingSync === true,
        )
      ) {
        firstTimelineMs = at;
      }
    },
    finish() {
      const startMs = times[0];
      const endMs = times.at(-1);
      const initial = checkpoints[0];
      if (
        startMs === undefined ||
        endMs === undefined ||
        initial === undefined ||
        firstTimelineMs === undefined
      ) {
        return undefined;
      }
      return {
        startMs,
        endMs,
        firstTimelineMs,
        createCursor: () => createCursor(inputs, times, checkpoints, initial, stride),
      };
    },
  };
}

export { collectReplayTimeline };
export type { ReplayTimeline };
