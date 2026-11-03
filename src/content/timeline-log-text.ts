import { content } from "$src/engine/content";
import { format, parse } from "@bgotink/kdl";
import type { Node } from "@bgotink/kdl";

type LogText = ReturnType<typeof content.readCatalog>["logText"];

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
  expandField = (field: Node, logTexts: readonly LogText[]) => {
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
    const [first, ...alternatives] = matchingLines(
      logTexts,
      reference.slice(referencePrefix.length),
    );
    if (first === undefined) {
      throw new Error(`Timeline log text has no translations: ${reference}`);
    }
    // Preserve the authored node and its validation while adding exact match alternatives.
    entry.setValue(first);
    for (const alternative of alternatives) {
      field.addArgument(alternative);
    }
  },
  expandNode = (node: Node, logTexts: readonly LogText[]): void => {
    // Sync nodes lead with a timestamp before the signal kind.
    const signalKind = node.getArgument(node.getName() === "sync" ? 1 : 0);
    if (signalKind === "GameLog") {
      for (const field of node.findNodesByName("field")) {
        expandField(field, logTexts);
      }
    }
    for (const child of node.children?.nodes ?? []) {
      expandNode(child, logTexts);
    }
  },
  resolveTimelineLogText = (source: string, catalogs: { en: string; ko: string }): string => {
    const document = parse(source),
      logTexts = [
        content.readCatalog(catalogs.en).logText,
        content.readCatalog(catalogs.ko).logText,
      ];
    for (const node of document.nodes) {
      expandNode(node, logTexts);
    }
    return format(document);
  };

export { resolveTimelineLogText };
