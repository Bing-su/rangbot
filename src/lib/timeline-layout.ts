/* oxlint-disable no-ternary -- Pixel budgets keep the panel small without fixing an event count. */
interface TimelineEntry {
  readonly label: string;
  readonly lang?: string | undefined;
  readonly progress?: number | undefined;
  readonly remaining: string;
  readonly remainingMs?: number | undefined;
}
interface TimelineAlternative {
  readonly label: string;
  readonly entries: readonly TimelineEntry[];
}

const horizonMs = 60_000,
  rowStride = 24,
  maximumHeight = 320,
  fraction = (entry: TimelineEntry) => {
    if (entry.progress !== undefined) {
      return Math.max(0, Math.min(1, 1 - entry.progress));
    }
    if (entry.remainingMs !== undefined) {
      return Math.max(0, Math.min(1, entry.remainingMs / horizonMs));
    }
    return undefined;
  },
  fit = ({
    entries,
    alternatives,
    afterMerge,
    width,
  }: {
    entries: readonly TimelineEntry[];
    alternatives: readonly TimelineAlternative[];
    afterMerge: readonly TimelineEntry[];
    width: number;
  }) => {
    const columns = alternatives.length === 2 && width >= 300 ? 2 : 1,
      headers = Number(alternatives.length > 0) + Number(afterMerge.length > 0),
      slots = Math.max(0, Math.floor((maximumHeight - 8 - headers * 18) / rowStride)),
      groups = Math.ceil(alternatives.length / columns),
      commonCount =
        alternatives.length > 0
          ? Math.min(entries.length, Math.floor(slots / 3))
          : Math.min(entries.length, slots),
      mergeCount = Math.min(
        afterMerge.length,
        Math.max(0, slots - commonCount - groups),
        Math.floor(slots / 3),
      ),
      depth = groups > 0 ? Math.floor((slots - commonCount - mergeCount) / groups) : 0;
    return {
      afterMerge: afterMerge.slice(0, mergeCount),
      alternatives: alternatives
        .slice(0, (slots - commonCount - mergeCount) * columns)
        .map((option) => ({
          entries: option.entries.slice(0, Math.max(1, depth)),
          label: option.label,
        })),
      columns,
      entries: entries.slice(0, commonCount),
    };
  },
  timelineLayout = { fit, fraction, horizonMs, maximumHeight, rowStride };

export default timelineLayout;
