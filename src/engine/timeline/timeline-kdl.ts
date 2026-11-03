import { parse } from "@bgotink/kdl";
// Keep the type import separate as required by the TypeScript import rule.
import type { Node } from "@bgotink/kdl";
import { z } from "zod";

import { timeline } from "./timeline";
import { timelineDocument } from "./timeline-document";

const formatVersion = 1,
  maximumRoleNodes = 1,
  fields = z.strictObject({
    durationMs: z.number().int().positive().optional(),
    hidden: z.boolean().optional(),
    key: z.string().nonempty(),
    requiresPlayer: z.boolean().optional(),
  }),
  offset = z.tuple([z.number().int().nonnegative()]),
  roles = z.array(z.enum(["tank", "healer", "dps"])).nonempty(),
  properties = (node: Node) => {
    const entries = node.getPropertyEntries(),
      names = entries.map((entry) => entry.getName());
    if (new Set(names).size !== names.length) {
      throw new Error(`Duplicate property in ${node.getName()}`);
    }
    if (node.getTag() !== null || node.entries.some((entry) => entry.getTag() !== null)) {
      throw new Error(`Annotations are not supported in ${node.getName()}`);
    }
    return Object.fromEntries(node.getProperties());
  },
  readRoles = (node: Node) => {
    if (node.getName() !== "roles" || node.children !== null) {
      throw new Error("Only roles are supported as timeline entry children");
    }
    z.strictObject({}).parse(properties(node));
    return roles.parse(node.getArguments());
  },
  readEntry = (node: Node) => {
    if (node.getName() !== "entry") {
      throw new Error(`Unknown timeline node: ${node.getName()}`);
    }
    const [offsetMs] = offset.parse(node.getArguments()),
      { key, ...options } = fields.parse(properties(node)),
      children = node.children?.nodes ?? [],
      [child] = children,
      result = { id: key, offsetMs, ...options };
    if (children.length > maximumRoleNodes) {
      throw new Error("A timeline entry can have at most one roles node");
    }
    if (child !== undefined) {
      return { ...result, roles: readRoles(child) };
    }
    return result;
  },
  read = (source: string) => {
    const [version, ...entries] = parse(source).nodes;
    if (version === undefined || version.getName() !== "version" || version.children !== null) {
      throw new Error("A timeline must start with version 1");
    }
    z.strictObject({}).parse(properties(version));
    z.tuple([z.literal(formatVersion)]).parse(version.getArguments());
    return timeline.create(entries.map(readEntry)).entries;
  },
  readSchedule = (source: string) => {
    const document = timelineDocument.read(source);
    if (
      document.phases.length > 0 ||
      Object.values(document.lifecycle).some((signals) => signals.length > 0) ||
      document.events.some((event) => event.syncs.length > 0)
    ) {
      throw new Error("A row-only timeline cannot declare clock controls");
    }
    return timeline.create(
      document.events.map((event) =>
        Object.assign(
          { id: event.id.split("@", 1)[0] ?? event.id, offsetMs: event.atMs },
          event.durationMs > 0 ? { durationMs: event.durationMs } : {},
          event.visible ? {} : { hidden: true },
        ),
      ),
    ).entries;
  },
  timelineKdl = { read, readSchedule };

export { timelineKdl };
