type PresentedTimelineFrame = {
  atMs: number;
  copyMs: number;
  acknowledgementMs: number;
  width: number;
  height: number;
  preview: boolean;
  sourceId: string;
};
type TimelineFrameRecorder = (sample: PresentedTimelineFrame) => void;

type TimelineDelivery = {
  frames: number;
  fps: number;
  durationMs: number;
  maxGapMs: number;
  intervalP95: number;
  copyP95: number;
  acknowledgementP95: number;
  width: number;
  height: number;
};

function percentile95(values: number[]): number {
  values.sort((left, right) => left - right);
  return values[Math.ceil(values.length * 0.95) - 1] ?? 0;
}

function summarizeTimelineDelivery(
  samples: readonly PresentedTimelineFrame[],
  startMs: number,
  endMs: number,
): TimelineDelivery | undefined {
  const first = samples[0];
  const last = samples.at(-1);
  if (
    samples.length < 2 ||
    first === undefined ||
    last === undefined ||
    endMs <= startMs ||
    first.atMs < startMs ||
    last.atMs > endMs
  ) {
    return undefined;
  }
  const intervals: number[] = [];
  let previous = first.atMs;
  for (const sample of samples.slice(1)) {
    intervals.push(sample.atMs - previous);
    previous = sample.atMs;
  }
  return {
    frames: samples.length,
    width: last.width,
    height: last.height,
    durationMs: endMs - startMs,
    fps: (samples.length * 1000) / (endMs - startMs),
    maxGapMs: Math.max(first.atMs - startMs, ...intervals, endMs - last.atMs),
    intervalP95: percentile95(intervals),
    copyP95: percentile95(samples.map(({ copyMs }) => copyMs)),
    acknowledgementP95: percentile95(samples.map(({ acknowledgementMs }) => acknowledgementMs)),
  };
}

type TimelineDeliveryMeter = {
  recorder: () => TimelineFrameRecorder | undefined;
  measure: (signal: AbortSignal) => Promise<TimelineDelivery | undefined>;
  dispose: () => void;
};

function appendSample(samples: PresentedTimelineFrame[], sample: PresentedTimelineFrame) {
  const previous = samples.at(-1);
  // Resizing or switching between training and live output starts a separate series.
  if (
    previous !== undefined &&
    (sample.width !== previous.width ||
      sample.height !== previous.height ||
      sample.preview !== previous.preview ||
      sample.sourceId !== previous.sourceId)
  ) {
    samples.length = 0;
  }
  samples.push(sample);
}

function createTimelineDeliveryMeter(): TimelineDeliveryMeter {
  let recorder: TimelineFrameRecorder | undefined;
  let cancel: (() => void) | undefined;
  async function measure(signal: AbortSignal): Promise<TimelineDelivery | undefined> {
    cancel?.();
    if (signal.aborted) {
      return undefined;
    }
    return new Promise((resolve) => {
      const samples: PresentedTimelineFrame[] = [];
      let startMs = performance.now();
      let timer: ReturnType<typeof setTimeout>;
      let abort: () => void;
      function done(report: boolean) {
        const result = report
          ? summarizeTimelineDelivery(samples, startMs, performance.now())
          : undefined;
        clearTimeout(timer);
        signal.removeEventListener("abort", abort);
        recorder = undefined;
        cancel = undefined;
        resolve(result);
      }
      const current: TimelineFrameRecorder = (sample) => {
        if (recorder === current) {
          const hadSamples = samples.length > 0;
          appendSample(samples, sample);
          if (hadSamples && samples.length === 1) {
            startMs = sample.atMs;
            clearTimeout(timer);
            timer = setTimeout(() => done(true), 5000);
          }
        }
      };
      recorder = current;
      timer = setTimeout(() => done(true), 5000);
      abort = () => done(false);
      cancel = abort;
      signal.addEventListener("abort", abort, { once: true });
    });
  }
  return { recorder: () => recorder, measure, dispose: () => cancel?.() };
}

export { createTimelineDeliveryMeter, summarizeTimelineDelivery };
export type {
  PresentedTimelineFrame,
  TimelineDelivery,
  TimelineDeliveryMeter,
  TimelineFrameRecorder,
};
