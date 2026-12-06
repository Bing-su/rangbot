import { z } from "zod";

import { type ActionExecution, actionExecutionSchema } from "./action-execution";
import { contentHex, hexFieldWidth, sameHex } from "./hex-field";
import { type LogEvent, logEvent } from "./log-event";

type Fields = Readonly<Record<string, z.ZodType>>;
type HexProjection = readonly (readonly [name: string, width: number])[];
type Literal = string | number | boolean | null;

const stringValue = z.string();

function hexProjection(fields: Fields): HexProjection {
  const hexFields: [string, number][] = [];
  for (const [name, field] of Object.entries(fields)) {
    const width = hexFieldWidth(field);
    if (width !== undefined) {
      hexFields.push([name, width]);
    }
  }
  return hexFields;
}

const byKind = new Map<string, { fields: Fields; hexFields: HexProjection }>(
  // oxlint-disable-next-line anti-slop/no-shape-in-symbol-names -- Read field definitions from the registered log schemas.
  [...logEvent.schema.options, actionExecutionSchema].map(({ shape: fields }) => [
    fields.kind.value,
    { fields, hexFields: hexProjection(fields) },
  ]),
);

function fieldsOf(kind: string): Fields | undefined {
  return byKind.get(kind)?.fields;
}

function fieldOf(kind: string, name: string): z.ZodType | undefined {
  const fields = fieldsOf(kind);
  return fields !== undefined && Object.hasOwn(fields, name) ? fields[name] : undefined;
}

// oxlint-disable-next-line anti-slop/no-unknown-parameters -- Dynamic field reads enter the string comparison only after validation.
function sameLiteral(field: z.ZodType | undefined, observed: unknown, literal: Literal): boolean {
  if (observed === literal) {
    return true;
  }
  if (hexFieldWidth(field) === undefined) {
    return false;
  }
  const left = stringValue.safeParse(observed).data;
  const right = stringValue.safeParse(literal).data;
  return left !== undefined && right !== undefined && sameHex(left, right);
}

function contentEvent<Event extends LogEvent | ActionExecution>(event: Event): Event {
  const values = { ...event };
  for (const [name, width] of byKind.get(event.kind)?.hexFields ?? []) {
    const value: unknown = Object.getOwnPropertyDescriptor(event, name)?.value;
    Object.defineProperty(values, name, { value: contentHex(stringValue.parse(value), width) });
  }
  return values;
}

export { contentEvent, fieldOf, fieldsOf, sameLiteral };
