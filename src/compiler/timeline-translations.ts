import { Node } from "@bgotink/kdl";
import { z } from "zod";

import { content } from "../engine/content";
import { CompiledTimeline, timelineDocument } from "../engine/timeline/timeline-document";
import { translationRules } from "../engine/translation-rules";

type LogText = ReturnType<typeof content.readCatalog>["logText"];
type Catalog = ReturnType<typeof content.readCatalog>;

type ResolveText = (key: string) => string[];

type ResolveName = (name: string, literal?: boolean) => string[] | undefined;

const referencePrefix = "@logText:",
  textArgument = z.string(),
  nameArguments = z.tuple([textArgument], textArgument),
  timeArgument = z.number(),
  timelineNameFields: ReadonlySet<string> = new Set([
    "source",
    "target",
    "name",
    "ability",
    "effect",
  ]),
  signalNodes = new Set([
    "start",
    "wipe",
    "finish",
    "boss-complete",
    "zone-exit",
    "enter",
    "sync",
    "when",
    "until",
    "on",
    "merge-when",
  ]),
  matchingValues = (dictionaries: readonly LogText[], key: string, label: string) => [
    ...new Set(
      dictionaries.flatMap((catalog) => {
        const value = Object.hasOwn(catalog, key) ? catalog[key] : undefined;
        if (value === undefined) {
          throw new Error(`Missing timeline ${label}: ${key}`);
        }
        return value;
      }),
    ),
  ],
  expandField = (field: Node, resolveText: ResolveText) => {
    const [name, argument] = field.getArguments();
    const parsed = textArgument.safeParse(argument);
    if (name !== "line" || !parsed.success || !parsed.data.startsWith(referencePrefix)) {
      return;
    }
    const reference = parsed.data;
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
  nameValues = (
    catalogs: readonly Catalog[],
    key: string,
    literal = true,
  ): string[] | undefined => {
    const source = literal ? translationRules.escape(key) : key,
      patterns = catalogs.map((catalog, locale) => {
        const conflicts = content.inspectRules(catalog, "names", [source]);
        if (conflicts.length > 0) {
          throw new Error(
            `Conflicting name translations in catalog ${locale}: ${JSON.stringify(conflicts)}`,
          );
        }
        return content.namePattern(catalog, source);
      });
    if (patterns.every((pattern) => pattern === undefined)) {
      return undefined;
    }
    if (patterns.some((pattern) => pattern === undefined)) {
      throw new Error(`Missing timeline name: ${key}`);
    }
    return [...new Set(patterns.filter((pattern): pattern is string => pattern !== undefined))];
  },
  expandNameField = (field: Node, resolveName: ResolveName): void => {
    const parsed = nameArguments.safeParse(field.getArguments());
    if (!parsed.success || !timelineNameFields.has(parsed.data[0])) {
      return;
    }
    const [, ...values] = parsed.data;
    const literal = field.getName() === "field",
      expansions = values.map((value) => resolveName(value, literal));
    if (expansions.every((value) => value === undefined)) {
      return;
    }
    const originals = new Set(field.getArgumentEntries().slice(1)),
      aliases = values.flatMap(
        (value, index) => expansions[index] ?? [literal ? translationRules.escape(value) : value],
      );
    field.setName("regex");
    field.setProperty("ignore-case", true);
    field.entries = field.entries.filter((entry) => !originals.has(entry));
    for (const alias of aliases) {
      field.addArgument(alias);
    }
  },
  expandNames = (node: Node, resolveName: ResolveName): void => {
    const originalFields = [...node.findNodesByName("field"), ...node.findNodesByName("regex")];
    for (const entry of node.getPropertyEntries()) {
      const name = entry.getName(),
        value = textArgument.safeParse(entry.getValue());
      if (name === null || !timelineNameFields.has(name) || !value.success) {
        continue;
      }
      const aliases = resolveName(value.data);
      if (aliases === undefined) {
        continue;
      }
      const field = Node.create("regex");
      field.setProperty("ignore-case", true);
      field.addArgument(name);
      for (const alias of aliases) {
        field.addArgument(alias);
      }
      // Remove this entry only: duplicate authored conditions must still fail validation.
      node.entries = node.entries.filter((candidate) => candidate !== entry);
      node.appendNode(field);
    }
    for (const field of originalFields) {
      expandNameField(field, resolveName);
    }
  },
  expandNode = (node: Node, resolveText: ResolveText, resolveName: ResolveName): void => {
    const explicitSyncTime =
      node.getName() === "sync" && timeArgument.safeParse(node.getArgument(0)).success;
    const signalKind = node.getArgument(explicitSyncTime ? 1 : 0);
    if (signalKind === "GameLog") {
      for (const field of [...node.findNodesByName("field"), ...node.findNodesByName("regex")]) {
        expandField(field, resolveText);
      }
    }
    if (signalNodes.has(node.getName())) {
      expandNames(node, resolveName);
    }
    for (const child of node.children?.nodes ?? []) {
      expandNode(child, resolveText, resolveName);
    }
  },
  resolveLogText =
    (logTexts: readonly LogText[]): ResolveText =>
    (key) =>
      matchingValues(logTexts, key, "log text"),
  resolveTimelineTranslations = (
    source: string,
    catalogs: readonly Catalog[],
  ): CompiledTimeline => {
    const resolveText = resolveLogText(catalogs.map((catalog) => catalog.logText));
    const literals = new Map<string, string[] | undefined>();
    const patterns = new Map<string, string[] | undefined>();
    const resolveName: ResolveName = (name, literal = true) => {
      const cache = literal ? literals : patterns;
      if (!cache.has(name)) {
        cache.set(name, nameValues(catalogs, name, literal));
      }
      return cache.get(name);
    };
    const plan = timelineDocument.compile(source, (root) =>
      expandNode(root, resolveText, resolveName),
    );
    return new CompiledTimeline(source, plan);
  };

export { nameValues, resolveLogText, resolveTimelineTranslations, timelineNameFields };
