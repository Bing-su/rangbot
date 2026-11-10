import type { OverlayFrame } from "./overlay-frame";

type Entry = OverlayFrame["timeline"][number];
interface Row {
  entry: Entry;
  top: number;
  height: number;
  ordinal: number;
  left?: number;
  width?: number;
}
function columnsFor(width: number) {
  if (width >= 1000) {
    return 4;
  }
  return width >= 500 ? 2 : 1;
}
function optionRows(
  option: Entry[],
  top: number,
  left: number,
  width: number,
  depth: number,
  stride: number,
): Row[] {
  const header = option[0];
  if (header === undefined) {
    return [];
  }
  const shown = option.slice(1, depth + 1),
    hidden = option.length - 1 - shown.length;
  const rows: Row[] = [
    {
      entry: { ...header, label: hidden > 0 ? `${header.label} (+${hidden})` : header.label },
      top,
      left,
      width,
      height: 22,
      ordinal: 2,
    },
  ];
  for (const [index, entry] of shown.entries()) {
    rows.push({ entry, top: top + 22 + index * stride, left, width, height: stride, ordinal: 2 });
  }
  return rows;
}
function reportHiddenOptions(rows: Row[], count: number, maximumHeight: number, top: number) {
  if (top + 22 > maximumHeight - 8) {
    return;
  }
  if (rows.filter((row) => row.entry.kind === "choice").length === count) {
    return;
  }
  while (rows.length > 0 && (rows.at(-1)?.top ?? 0) + 22 > maximumHeight - 30) {
    rows.pop();
  }
  const hidden = count - rows.filter((row) => row.entry.kind === "choice").length;
  rows.push({
    entry: { kind: "truncated", label: `… (+${hidden})`, remaining: "" },
    top: maximumHeight - 30,
    height: 22,
    ordinal: 2,
  });
}
function timelineChoiceLayout(
  entries: readonly Entry[],
  top: number,
  width: number,
  maximumHeight: number,
  stride: number,
): { rows: Row[]; bottom: number } {
  const options = new Map<string, Entry[]>();
  for (const entry of entries) {
    const id = entry.group ?? "",
      option = options.get(id) ?? [];
    option.push(entry);
    options.set(id, option);
  }
  const columns = columnsFor(width),
    bands = Math.ceil(options.size / columns);
  const available = maximumHeight - top - 8 - stride - 22;
  const longest = Math.max(0, ...[...options.values()].map((option) => option.length - 1));
  const depth = Math.min(longest, Math.max(0, Math.floor((available / bands - 22) / stride)));
  const bandHeight = 22 + depth * stride;
  const rows: Row[] = [];
  for (const [index, option] of [...options.values()].entries()) {
    const optionTop = top + Math.floor(index / columns) * bandHeight;
    if (optionTop + 22 <= maximumHeight - 8) {
      rows.push(
        ...optionRows(
          option,
          optionTop,
          ((index % columns) * width) / columns,
          width / columns,
          depth,
          stride,
        ),
      );
    }
  }
  reportHiddenOptions(rows, options.size, maximumHeight, top);
  return { rows, bottom: top + bands * bandHeight };
}
export { timelineChoiceLayout };
export type { Row };
