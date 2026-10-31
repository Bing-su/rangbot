/* oxlint-disable no-magic-numbers -- Field positions follow the ACT party record. */
import { z } from "zod";

const maximumPartySize = 24,
  id = z
    .string()
    .regex(/^[0-9a-f]{1,8}$/i)
    .transform((value) => value.toUpperCase()),
  count = z
    .string()
    .regex(/^\d+$/)
    .transform(Number)
    .pipe(z.number().int().nonnegative().max(maximumPartySize)),
  networkTime = z.iso.datetime({ offset: true }),
  parsedTime = z.string().regex(/^\[(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d\.\d{3}\]$/),
  checksum = z.string().regex(/^(?:[0-9a-f]{16}|[0-9a-f]{32})$/i),
  parsedPattern = /^(?<time>\[[^\]]+\]) PartyList 0B:(?<fields>.*)$/,
  networkFields = (line: string) => {
    const [, time, ...fields] = line.split("|");
    if (!networkTime.safeParse(time).success || !checksum.safeParse(fields.at(-1)).success) {
      return undefined;
    }
    return { fields: fields.slice(0, -1), time };
  },
  parsedFields = (line: string) => {
    const match = parsedPattern.exec(line),
      time = match?.groups?.time,
      fields = match?.groups?.fields;
    if (!parsedTime.safeParse(time).success || fields === undefined) {
      return undefined;
    }
    return { fields: fields.split(":"), time };
  },
  parse = (line: string) => {
    let input = parsedFields(line);
    if (line.startsWith("11|")) {
      input = networkFields(line);
    }
    const size = count.safeParse(input?.fields[0]),
      members = z.array(id).max(maximumPartySize).safeParse(input?.fields.slice(1));
    if (
      !size.success ||
      !members.success ||
      size.data !== members.data.length ||
      new Set(members.data).size !== members.data.length ||
      input?.time === undefined
    ) {
      return { kind: "invalid" as const };
    }
    return {
      event: { kind: "party" as const, members: members.data, time: input.time },
      kind: "event" as const,
    };
  },
  partyLog = { parse };

export default partyLog;
