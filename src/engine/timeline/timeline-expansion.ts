import { Document, Entry, Node, format, getLocation, parse } from "@bgotink/kdl";
import { z } from "zod";

import {
  authoredMilliseconds,
  millisecondsPerSecond,
  windowBounds,
  windowOffsets,
} from "./timeline-time";

interface Source {
  id: string;
  offsetMs: number;
}
interface ChoiceTopology {
  id: string;
  stepId: string;
  atMs: number;
  options: { id: string; name: string | undefined }[];

  closeMs: number;
}
const choices = new WeakMap<Node, ChoiceTopology[]>();

const locations = new WeakMap<Node, NonNullable<ReturnType<typeof getLocation>>>();
interface Authoring {
  joinedChoiceId?: string;
  relativeMs?: number;
  shared: boolean;
  selected?: boolean;
  selectionEndMs?: number;
}
const authoring = new WeakMap<Node, Authoring>();
function location(node: Node) {
  return locations.get(node) ?? getLocation(node);
}
function transferLocation(original: Node, target: Node) {
  const metadata = authoring.get(original);
  if (metadata !== undefined) {
    authoring.set(target, metadata);
  }
  const span = location(original);
  if (span !== undefined) {
    locations.set(target, span);
  }
  const originals = original.children?.nodes ?? [];
  for (const [index, child] of (target.children?.nodes ?? []).entries()) {
    const source = originals[index];
    if (source !== undefined) {
      transferLocation(source, child);
    }
  }
}
function cloneNode(node: Node): Node {
  const copy = node.clone();
  transferLocation(node, copy);
  return copy;
}

const text = z.string().nonempty();
const children = (node: Node) => node.children?.nodes ?? [];
const named = (node: Node, name: string) =>
  children(node).filter((child) => child.getName() === name);
const identifier = (node: Node) => z.tuple([text]).parse(node.getArguments())[0];
const requireCondition = (valid: boolean, message: string) => {
  if (!valid) {
    throw new Error(message);
  }
};
const properties = (node: Node) => {
  requireCondition(
    node.getTag() === null && node.entries.every((entry) => entry.getTag() === null),
    "Annotations are unsupported",
  );
  const entries = node.getPropertyEntries();
  requireCondition(
    new Set(entries.map((entry) => entry.getName())).size === entries.length,
    "Duplicate property",
  );
  return Object.fromEntries(node.getProperties());
};

function setChildren(node: Node, body: Node[]) {
  node.children = new Document();
  node.children.nodes = body;
}

function phaseNode(id: string, body: Node[]): Node {
  const node = Node.create("phase");
  node.addArgument(id);
  setChildren(node, body);
  return node;
}

function shiftTime(
  node: Node,
  key: "at" | "argument" | "start" | "open" | "close",
  offsetMs: number,
) {
  if (key !== "argument") {
    const value = node.getProperty(key);
    if (key !== "at" || value !== undefined) {
      node.setProperty(key, (authoredMilliseconds.parse(value) + offsetMs) / millisecondsPerSecond);
    }
    return;
  }
  const index = node.getName() === "event" ? 1 : 0;
  const entry = node.getArgumentEntries()[index];
  requireCondition(entry !== undefined, "Missing time argument");
  if (entry !== undefined) {
    entry.setValue(
      (authoredMilliseconds.parse(entry.getValue()) + offsetMs) / millisecondsPerSecond,
    );
  }
}

function joinRecoveryEntries(join: Node, sourceId: string, atSeconds: number): Node[] {
  return named(join, "when").map((when) => {
    requireCondition(
      !["from", "at", "resume-at"].some((key) => when.hasProperty(key)),
      "join when inherits from and at",
    );
    const enter = cloneNode(when);
    enter.setName("enter");
    enter.setProperty("from", sourceId);
    enter.setProperty("at", atSeconds);
    return enter;
  });
}

function addJoins(node: Node, sources: Source[], joins: Map<string, Node[]>) {
  for (const join of named(node, "join")) {
    const target = identifier(join);
    const { after: afterMs, "recover-nominal": recoverNominal } = z
      .strictObject({
        after: authoredMilliseconds.refine((value) => value > 0),
        "recover-nominal": z.boolean().default(false),
      })
      .parse(properties(join));
    requireCondition(
      children(join).every((child) => child.getName() === "when"),
      "join permits only when",
    );
    const controls = joins.get(target) ?? [];
    for (const source of sources) {
      const atSeconds = (afterMs + source.offsetMs) / millisecondsPerSecond;
      const deadline = Node.create("after");
      deadline.addArgument(atSeconds);
      deadline.setProperty("from", source.id);
      const metadata = { shared: false, joinedChoiceId: identifier(node) };
      authoring.set(deadline, metadata);
      controls.push(deadline);
      if (source !== sources[0] || recoverNominal) {
        for (const entry of joinRecoveryEntries(join, source.id, atSeconds)) {
          authoring.set(entry, metadata);
          controls.push(entry);
        }
      }
    }
    joins.set(target, controls);
  }
}

function sharedEvents(branch: Node): Node[] {
  const groups = named(branch, "shared");
  requireCondition(groups.length <= 1, "Branch permits one shared body");
  return groups.flatMap((group) => {
    z.tuple([]).parse(group.getArguments());
    z.strictObject({}).parse(properties(group));
    requireCondition(children(group).length > 0, "shared requires events");
    return children(group).map((event) => {
      requireCondition(event.getName() === "event", "shared permits only events");
      const copy = cloneNode(event);
      return copy;
    });
  });
}

function flowBranch(
  node: Node,
  from: string,
  aliases: Map<string, Source[]>,
  joins: Map<string, Node[]>,
) {
  const id = identifier(node);
  const { at: atMs } = z.strictObject({ at: authoredMilliseconds }).parse(properties(node));
  const options = named(node, "option");
  requireCondition(options.length >= 2, "Choice needs at least two options");
  requireCondition(
    children(node).every((child) => ["option", "join", "shared"].includes(child.getName())),
    "Unsupported flow branch child",
  );
  const sources: Source[] = [{ id: from, offsetMs: atMs }];
  const phases = options.map((option) => {
    const optionId = identifier(option);
    z.strictObject({ name: text.optional() }).parse(properties(option));
    const whens = named(option, "when");
    requireCondition(whens.length > 0, "Flow option requires when");
    const enter = whens.map((when) => {
      const copy = cloneNode(when);
      requireCondition(
        !copy.hasProperty("from") && !copy.hasProperty("resume-at"),
        "Flow option when cannot specify from or resume-at",
      );
      copy.setName("enter");
      copy.setProperty("from", from);
      if (!copy.hasProperty("at")) {
        copy.setProperty("at", atMs / millisecondsPerSecond);
      }
      return copy;
    });
    sources.push({ id: optionId, offsetMs: 0 });
    return phaseNode(optionId, [
      ...enter,
      ...sharedEvents(node),
      ...children(option)
        .filter((part) => part.getName() !== "when")
        .map((part) => cloneNode(part)),
    ]);
  });
  requireCondition(!aliases.has(id), `Duplicate flow reference: ${id}`);
  aliases.set(id, sources);
  addJoins(node, sources, joins);
  return {
    phases,
    predictions: sharedEvents(node).map((event) => {
      setChildren(event, []);
      shiftTime(event, "argument", atMs);
      return event;
    }),
  };
}

function inheritPhaseName(phases: readonly Node[], name: string | undefined) {
  if (name !== undefined) {
    for (const phase of phases) {
      phase.setProperty("name", name);
    }
  }
}

function flowPhase(node: Node, aliases: Map<string, Source[]>, joins: Map<string, Node[]>): Node[] {
  const id = identifier(node),
    { name } = z.strictObject({ name: text.optional() }).parse(properties(node));
  requireCondition(
    children(node).every((child) => child.getName() === "sequence"),
    "A flow phase contains only flow sequences",
  );
  const phases: Node[] = [];
  for (const sequence of children(node)) {
    const sequenceId = identifier(sequence);
    z.strictObject({}).parse(properties(sequence));
    const body: Node[] = [];
    const phase = phaseNode(sequenceId, body);
    phases.push(phase);
    for (const part of children(sequence)) {
      if (part.getName() === "branch" && part.hasProperty("at")) {
        const expanded = flowBranch(part, sequenceId, aliases, joins);
        phases.push(...expanded.phases);
        body.push(...expanded.predictions);
      } else {
        body.push(cloneNode(part));
      }
    }
    setChildren(phase, body);
  }
  requireCondition(!aliases.has(id), `Duplicate flow reference: ${id}`);
  aliases.set(
    id,
    phases.map((phase) => ({ id: identifier(phase), offsetMs: 0 })),
  );
  inheritPhaseName(phases, name);
  return phases;
}

function resolveSources(node: Node, aliases: ReadonlyMap<string, Source[]>): Node[] {
  const role = node.getName();
  if (!["enter", "after", "boss-complete"].includes(role)) {
    if (node.children !== null) {
      setChildren(
        node,
        children(node).flatMap((child) => resolveSources(child, aliases)),
      );
    }
    return [node];
  }
  const lists = named(node, "from");
  requireCondition(
    lists.length <= 1 && !(lists.length > 0 && node.hasProperty("from")),
    "Specify one from property or list",
  );
  const list = lists[0];
  let names: string[] = [];
  if (list !== undefined) {
    names = z.array(text).nonempty().parse(list.getArguments());
  } else if (node.hasProperty("from")) {
    names = [text.parse(node.getProperty("from"))];
  }
  if (list !== undefined) {
    requireCondition(
      role === "enter" && children(list).length === 0,
      "Only enter supports a from list",
    );
    z.strictObject({}).parse(properties(list));
  }
  requireCondition(new Set(names).size === names.length, "Duplicate phase in from list");
  if (names.length === 0) {
    return [node];
  }
  return names.flatMap((name) =>
    (aliases.get(name) ?? [{ id: name, offsetMs: 0 }]).map((source) => {
      requireCondition(
        !name.includes("/") || !aliases.has(name),
        "from must name a step or option, not a choice",
      );
      const copy = cloneNode(node);
      copy.setProperty("from", source.id);
      if (lists.length > 0) {
        setChildren(
          copy,
          children(copy).filter((child) => child.getName() !== "from"),
        );
      }
      if (source.offsetMs !== 0) {
        shiftTime(copy, role === "after" ? "argument" : "at", source.offsetMs);
      }
      return copy;
    }),
  );
}

function expandEventSyncs(node: Node): boolean {
  let changed = false;
  requireCondition(
    node.getName() !== "sequence" || !node.hasProperty("at"),
    "Use section for scheduled groups",
  );
  if (node.getName() === "section") {
    identifier(node);
    z.strictObject({ at: authoredMilliseconds }).parse(properties(node));
    requireCondition(children(node).length > 0, "section requires a body");
    changed = true;
  }
  if (node.getName() === "event") {
    for (const sync of named(node, "sync")) {
      if (sync.getArguments().length === 1) {
        const atMs = authoredMilliseconds.parse(node.getArgument(1));
        sync.entries.unshift(Entry.createArgument(atMs / millisecondsPerSecond));
        changed = true;
      }
    }
  }
  for (const child of children(node)) {
    changed = expandEventSyncs(child) || changed;
  }
  if (node.children !== null) {
    setChildren(
      node,
      children(node).flatMap((child) => {
        if (child.getName() !== "section") {
          return [child];
        }
        const offsetMs = authoredMilliseconds.parse(child.getProperty("at"));
        return children(child).map((part) => {
          if (part.getName() === "event" || part.getName() === "sync") {
            shiftTime(part, "argument", offsetMs);
            for (const sync of named(part, "sync")) {
              shiftTime(sync, "argument", offsetMs);
            }
          } else {
            const keys =
              part.getName() === "loop" ? (["start"] as const) : (["open", "close"] as const);
            for (const key of keys) {
              shiftTime(part, key, offsetMs);
            }
            const controls =
              part.getName() === "loop"
                ? named(part, "until")
                : children(part).flatMap((option) => named(option, "when"));
            for (const control of controls) {
              shiftTime(control, "at", offsetMs);
            }
          }
          return part;
        });
      }),
    );
  }
  return changed;
}

function applyJoins(root: Node, joins: ReadonlyMap<string, Node[]>) {
  for (const [target, controls] of joins) {
    const phase = named(root, "phase").find((node) => identifier(node) === target);
    requireCondition(phase !== undefined, `Unknown join target: ${target}`);
    if (phase !== undefined) {
      setChildren(phase, [...controls, ...children(phase)]);
    }
  }
}

function localId(node: Node): string {
  const id = text.parse(node.getArgument(0));
  requireCondition(!id.includes("/"), `Local ID cannot contain '/': ${id}`);
  requireCondition(
    ["event", "reaction", "loop"].includes(node.getName()) ||
      !["shared", "reaction", "loop"].includes(id),
    `Reserved local ID: ${id}`,
  );
  return id;
}

function qualify(node: Node, owner: string): string {
  const id = [owner, localId(node)].filter(Boolean).join("/");
  node.getArgumentEntries()[0]?.setValue(id);
  return id;
}

function markSelected(node: Node) {
  const metadata = authoring.get(node);
  if (metadata !== undefined) {
    authoring.set(node, { ...metadata, selected: true });
  }
  for (const child of children(node)) {
    markSelected(child);
  }
}

function normalizeBody(node: Node, owner: string, allowed: readonly string[]) {
  for (const child of children(node)) {
    const role = child.getName();
    requireCondition(allowed.includes(role), `Unsupported ${node.getName()} child: ${role}`);
    if (role === "event") {
      qualify(child, owner);
    } else if (role === "section") {
      localId(child);
      normalizeBody(child, owner, ["event", "sync", "branch", "loop"]);
    } else if (role === "reaction") {
      const id = qualify(child, `${owner}/reaction`);
      normalizeBody(child, id, ["on", "event", "sync", "section"]);
      child.setName("sequence");
    } else if (role === "loop") {
      normalizeBody(child, qualify(child, `${owner}/loop`), ["until", "event", "sync", "branch"]);
    } else if (role === "branch") {
      requireCondition(!child.hasProperty("at"), "Use choice for progression selection");
      const id = qualify(child, owner);
      for (const option of children(child)) {
        if (option.getName() === "option") {
          const optionId = localId(option);
          normalizeBody(option, `${id}/${optionId}`, [
            "when",
            "requires",
            "event",
            "sync",
            "loop",
            "section",
          ]);
          markSelected(option);
        } else if (option.getName() === "merge") {
          normalizeBody(option, `${id}/merge`, ["when", "event", "sync"]);
        }
      }
    } else if (role === "choice") {
      // Schedule and choice normalization recurse into one another.
      // oxlint-disable-next-line no-use-before-define
      normalizeChoice(child, owner);
    }
  }
}

function optionSelectionEndMs(option: Node, nominalAtMs: number): number {
  let optionAtMs: number | undefined;
  let closeMs = 0;
  for (const when of named(option, "when")) {
    const atMs =
      authoredMilliseconds.optional().parse(when.getProperty("at") ?? undefined) ?? nominalAtMs;
    requireCondition(
      optionAtMs === undefined || optionAtMs === atMs,
      "Option when times must agree",
    );
    optionAtMs = atMs;
    const afterMs = authoredMilliseconds.optional().parse(when.getProperty("after"));
    const bounds = windowBounds(windowOffsets("when", undefined, afterMs), atMs);
    closeMs = Math.max(closeMs, bounds.endMs);
  }
  return closeMs;
}

function normalizeChoice(node: Node, owner: string) {
  const id = qualify(node, owner);
  const nominalAtMs = authoredMilliseconds.parse(node.getProperty("at"));
  let selectionEndMs = 0;
  for (const option of named(node, "option")) {
    const optionId = qualify(option, id);
    normalizeBody(option, optionId, ["when", "event", "sync", "section"]);
    markSelected(option);
    selectionEndMs = Math.max(
      selectionEndMs,
      optionSelectionEndMs(option, nominalAtMs) - nominalAtMs,
    );
  }
  for (const join of named(node, "join")) {
    requireCondition(
      authoredMilliseconds.parse(join.getProperty("after")) >= selectionEndMs,
      "Nominal join precedes choice selection close",
    );
  }
  for (const group of named(node, "shared")) {
    normalizeBody(group, `${id}/shared`, ["event"]);
    for (const event of named(group, "event")) {
      const metadata = authoring.get(event);
      requireCondition(metadata !== undefined, "Missing authoring metadata");
      if (metadata !== undefined) {
        authoring.set(event, { ...metadata, shared: true, selectionEndMs });
      }
      requireCondition(
        authoredMilliseconds.parse(event.getArgument(1)) >= selectionEndMs,
        `Shared event precedes selection close: ${event.getArgument(0)}`,
      );
    }
  }
  node.setName("branch");
}

function normalize(root: Node) {
  requireCondition(root.getArgument(0) === 2, "Expected timeline version 2");
  const record = (node: Node) => {
    const relativeMs =
      node.getName() === "event"
        ? authoredMilliseconds.safeParse(node.getArgument(1)).data
        : undefined;
    const metadata: Authoring = { shared: false };
    if (relativeMs !== undefined) {
      metadata.relativeMs = relativeMs;
    }
    authoring.set(node, metadata);
    for (const child of children(node)) {
      record(child);
    }
  };
  record(root);
  const groups = new Set<string>();
  for (const phase of named(root, "phase")) {
    const id = localId(phase);
    requireCondition(!groups.has(id), `Duplicate phase: ${id}`);
    groups.add(id);
    requireCondition(
      children(phase).length > 0 && children(phase).every((child) => child.getName() === "step"),
      "phase contains only steps",
    );
    for (const step of children(phase)) {
      const stepId = qualify(step, id);
      requireCondition(named(step, "choice").length <= 1, "step permits at most one choice");
      normalizeBody(step, stepId, [
        "enter",
        "after",
        "event",
        "sync",
        "section",
        "reaction",
        "loop",
        "branch",
        "choice",
      ]);
      step.setName("sequence");
    }
  }
  for (const event of named(root, "event")) {
    localId(event);
  }
  const references = (node: Node) => {
    const group = node.getProperty("from-phase");
    if (group !== undefined) {
      properties(node);
      requireCondition(
        !node.hasProperty("from") && named(node, "from").length === 0,
        "from-phase and from are mutually exclusive",
      );
      const groupId = text.safeParse(group).data;
      requireCondition(
        groupId !== undefined && groups.has(groupId),
        `Unknown from-phase: ${group}`,
      );
      node.deleteProperty("from-phase");
      node.setProperty("from", group);
    } else {
      const refs = [
        node.getProperty("from"),
        ...named(node, "from").flatMap((child) => child.getArguments()),
      ];
      requireCondition(
        refs.every((ref) => ref === undefined || text.safeParse(ref).data?.includes("/") === true),
        "from requires a canonical progression reference; use from-phase for groups",
      );
    }
    for (const child of children(node)) {
      references(child);
    }
  };
  references(root);
}

const isFlow = (node: Node) => node.getName() === "phase";
function choiceTopology(root: Node): ChoiceTopology[] {
  const topology: ChoiceTopology[] = [];
  for (const phase of named(root, "phase")) {
    for (const step of children(phase)) {
      for (const branch of named(step, "branch")) {
        if (branch.hasProperty("at")) {
          const atMs = authoredMilliseconds.parse(branch.getProperty("at"));
          const options = named(branch, "option");
          topology.push({
            id: identifier(branch),
            stepId: identifier(step),
            atMs,
            options: options.map((option) => ({
              id: identifier(option),
              name: text.optional().parse(option.getProperty("name")),
            })),

            closeMs: Math.max(0, ...options.map((option) => optionSelectionEndMs(option, atMs))),
          });
        }
      }
    }
  }
  return topology;
}
function read(source: string, transform?: (root: Node) => void): Document {
  const document = parse(source, { storeLocations: true });
  const root = document.nodes[0];
  if (root === undefined || document.nodes.length !== 1 || root.getName() !== "timeline") {
    return document;
  }
  normalize(root);
  const implicitSyncs = expandEventSyncs(root);
  transform?.(root);
  choices.set(root, choiceTopology(root));
  if (!children(root).some(isFlow) && !implicitSyncs) {
    return document;
  }
  const aliases = new Map<string, Source[]>();
  const joins = new Map<string, Node[]>();
  setChildren(
    root,
    children(root).flatMap((node) => (isFlow(node) ? flowPhase(node, aliases, joins) : [node])),
  );
  const phaseIds = new Set(named(root, "phase").map(identifier));
  applyJoins(root, joins);
  for (const alias of aliases.keys()) {
    requireCondition(!phaseIds.has(alias), `Flow reference conflicts with phase: ${alias}`);
  }
  setChildren(
    root,
    children(root).flatMap((node) => resolveSources(node, aliases)),
  );
  return document;
}

function expand(source: string): string {
  read(source);
  const document = parse(source);
  for (const root of document.nodes) {
    expandEventSyncs(root);
  }
  return format(document);
}

const timelineExpansion = {
  expand,
  read,
  location,
  authoring: (node: Node): Authoring | undefined => authoring.get(node),
  choices: (node: Node): ChoiceTopology[] => choices.get(node) ?? [],
};
export { timelineExpansion };
