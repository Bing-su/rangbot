import { stringify } from "smol-toml";

import { type Field, inspectTimeline } from "./inspect";
import type { Source } from "./static-source";
import { lowerTimeline } from "./timeline-lowering";
import type { TimelineOptions } from "./timeline-lowering";
import { parseTimeline } from "./timeline-parser";
import { renderTimeline } from "./timeline-render";

// Keep unsupported source visible for manual authoring; never publish a partially lowered schedule.
type TimelineDraft = { complete: boolean; files: Record<string, string> };

const timelineDraft = (
  source: Source,
  triggerFields: readonly Field[],
  options: TimelineOptions,
): TimelineDraft => {
  const parsed = parseTimeline(source),
    lowered = lowerTimeline(parsed, options);
  let diagnostics = lowered.diagnostics;
  if (lowered.timeline !== undefined) {
    try {
      const generated = renderTimeline(lowered.timeline, options, triggerFields);
      return {
        complete: true,
        files: {
          "timeline.kdl": generated.kdl,
          "en.toml": generated.english,
          "ko.toml": generated.korean,
          "conversion.toml": generated.sourceMap,
        },
      };
    } catch (error) {
      diagnostics = [
        {
          path: source.path,
          line: 1,
          reason: error instanceof Error ? error.message : String(error),
          implementation:
            "Review the source conditions and translations, then author the final KDL manually.",
        },
      ];
    }
  }
  return {
    complete: false,
    files: {
      "conversion.toml": stringify({
        diagnostics,
        events: parsed.rows
          .filter((row) => row.kind === "event")
          .map(({ id, line, name, atMs, visible }) => ({ id, line, name, atMs, visible })),
        rows: inspectTimeline(source),
      }),
    },
  };
};

export { timelineDraft };
