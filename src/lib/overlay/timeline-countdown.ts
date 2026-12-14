import type { OverlayFrame, TimelineRow } from "./overlay-frame";
import { timelineOptions } from "./timeline-options";
type Entry = TimelineRow;
const imminentMs = 10_000;
type CountdownStep = { value: number; decimals: 0 | 1; delay: number };
function countdownStep(
  remaining: number,
  options: OverlayFrame["timelineOptions"],
  relative = false,
): CountdownStep {
  if (
    !relative &&
    (options ?? timelineOptions.defaults).decimals === "imminent" &&
    remaining >= imminentMs
  ) {
    const value = Math.ceil(remaining / 1000);
    // At exactly ten seconds the precision changes on the next millisecond.
    return {
      decimals: 0,
      value,
      delay: remaining === imminentMs ? 1 : remaining - (value - 1) * 1000,
    };
  }
  const tenths = Math.round(remaining / 100);
  return { decimals: 1, value: tenths / 10, delay: Math.max(1, remaining - tenths * 100 + 51) };
}

const formats = new Map<string, Intl.NumberFormat>(),
  numberFormat = (language: string, decimals = 1): Intl.NumberFormat => {
    const key = `${language}:${decimals}`;
    let format = formats.get(key);
    if (format === undefined) {
      format = new Intl.NumberFormat(language, {
        minimumFractionDigits: decimals,
        maximumFractionDigits: decimals,
        useGrouping: false,
      });
      formats.set(key, format);
    }
    return format;
  },
  remainingTime = ({ remainingMs, relative }: Entry, offset: number): number | undefined => {
    if (remainingMs === undefined || relative === true) {
      return remainingMs;
    }
    return Math.max(0, remainingMs - offset);
  },
  countdown = (frame: OverlayFrame, entry: Entry): string => {
    const remaining = remainingTime(entry, frame.timeOffsetMs ?? 0);
    if (remaining === undefined) {
      return entry.remaining;
    }
    const { decimals, value: seconds } = countdownStep(
      remaining,
      frame.timelineOptions,
      entry.relative,
    );
    const numbers = numberFormat(frame.language ?? "en", decimals);
    let prefix = entry.originBasis === "scheduled" ? "~" : "";
    if (entry.relative === true) {
      prefix = "+";
    }
    const value = `${prefix}${numbers.format(seconds)}`;
    return entry.countdownLabel === undefined ? value : `${entry.countdownLabel} ${value}`;
  };

function progressRange(entry: Entry, options: OverlayFrame["timelineOptions"]): number | undefined {
  if (entry.relative === true || entry.route === "unresolved" || entry.remainingMs === undefined) {
    return undefined;
  }
  if (entry.active === true) {
    return Math.max(1, entry.durationMs ?? entry.remainingMs);
  }
  return (options ?? timelineOptions.defaults).progressSeconds * 1000;
}
export { progressRange, imminentMs, numberFormat, countdown, countdownStep, remainingTime };
