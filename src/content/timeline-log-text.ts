import { content } from "$src/engine/content";
import { format, parse } from "@bgotink/kdl";
import type { Node } from "@bgotink/kdl";

type LogText = ReturnType<typeof content.readCatalog>["logText"];

type ResolveText = (key: string) => string[];

const referencePrefix = "@logText:",
  matchingLines = (logTexts: readonly LogText[], key: string) => [
    ...new Set(
      logTexts.flatMap((catalog) => {
        const value = Object.hasOwn(catalog, key) ? catalog[key] : undefined;
        if (value === undefined) {
          throw new Error(`Missing timeline log text: ${key}`);
        }
        return value;
      }),
    ),
  ],
  expandField = (field: Node, resolveText: ResolveText) => {
    const [name, reference] = field.getArguments();
    if (
      name !== "line" ||
      typeof reference !== "string" ||
      !reference.startsWith(referencePrefix)
    ) {
      return;
    }
    const entry = field.getArgumentEntry(1);
    if (entry === undefined || field.getArguments().length !== 2) {
      throw new Error("A timeline log text reference must be the only value in its line field");
    }
    // The KDL node decides whether the catalog values are literal text or patterns.
    const [first, ...alternatives] = resolveText(reference.slice(referencePrefix.length));
    if (first === undefined) {
      throw new Error(`Timeline log text has no translations: ${reference}`);
    }
    entry.setValue(first);
    for (const alternative of alternatives) {
      field.addArgument(alternative);
    }
  },
  expandNode = (node: Node, resolveText: ResolveText): void => {
    // Sync nodes lead with a timestamp before the signal kind.
    const signalKind = node.getArgument(node.getName() === "sync" ? 1 : 0);
    if (signalKind === "GameLog") {
      for (const field of [...node.findNodesByName("field"), ...node.findNodesByName("regex")]) {
        expandField(field, resolveText);
      }
    }
    for (const child of node.children?.nodes ?? []) {
      expandNode(child, resolveText);
    }
  },
  resolveLogText =
    (logTexts: readonly LogText[]): ResolveText =>
    (key) =>
      matchingLines(logTexts, key),
  resolveTimelineLogText = (source: string, resolveText: ResolveText): string => {
    const document = parse(source);
    for (const node of document.nodes) {
      expandNode(node, resolveText);
    }
    return format(document);
  };

export { resolveLogText, resolveTimelineLogText };
