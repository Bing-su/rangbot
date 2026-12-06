import { z } from "zod";

const hexDigits = /^[0-9a-f]+$/i;
const hexString = z.string().regex(hexDigits);
const widths = new WeakMap<z.ZodType, number>();

function hexField<Schema extends z.ZodType<string>>(schema: Schema, width = 0): Schema {
  widths.set(schema, width);
  return schema;
}

function hexKey(value: string): string {
  return value.toUpperCase().replace(/^0+(?=[0-9A-F])/, "");
}

function contentHex(value: string, width: number): string {
  return value === "" ? value : hexKey(value).padStart(width, "0");
}

function hexFieldWidth(field: z.ZodType | undefined): number | undefined {
  return field === undefined ? undefined : widths.get(field);
}

function hexLiteralSchema<Schema extends z.ZodType>(
  field: Schema,
): Schema | z.ZodPreprocess<Schema> {
  const width = hexFieldWidth(field);
  if (width === undefined) {
    return field;
  }
  return z.preprocess((value) => {
    const parsed = hexString.safeParse(value);
    return parsed.success ? contentHex(parsed.data, width) : value;
  }, field);
}

function sameHex(left: string, right: string): boolean {
  return (
    left === right ||
    (hexDigits.test(left) && hexDigits.test(right) && hexKey(left) === hexKey(right))
  );
}

export { contentHex, hexDigits, hexField, hexFieldWidth, hexKey, hexLiteralSchema, sameHex };
