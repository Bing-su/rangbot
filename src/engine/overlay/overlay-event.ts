import { jobGauge } from "$src/engine/job-gauge/job-gauge";
import { sameHex } from "$src/engine/log/hex-field";
import { z } from "zod";

const json = z.json(),
  uint = z.number().int().min(0).max(4_294_967_295),
  byte = z.number().int().min(0).max(255),
  ushort = z.number().int().min(0).max(65_535),
  integer = z.int32(),
  finite = z.number().finite(),
  text = z.string().nullable(),
  signed64 = z.union([
    z.number().int().safe(),
    z.string().refine((value) => {
      if (!/^-?\d+$/.test(value)) {
        return false;
      }
      const number = BigInt(value);
      return number >= -9_223_372_036_854_775_808n && number <= 9_223_372_036_854_775_807n;
    }),
  ]),
  effect = z
    .object({ BuffID: ushort, Stack: ushort, Timer: finite, ActorID: uint, isOwner: z.boolean() })
    .catchall(json)
    .readonly(),
  combatant = z
    .object({
      ID: uint,
      OwnerID: uint,
      Type: byte,
      MonsterType: byte,
      Status: byte,
      ModelStatus: integer,
      AggressionStatus: byte,
      TargetID: uint,
      IsTargetable: z.boolean(),
      Job: byte,
      Name: text,
      CurrentHP: integer,
      MaxHP: integer,
      PosX: finite,
      PosY: finite,
      PosZ: finite,
      Heading: finite,
      Radius: finite,
      Distance: text,
      EffectiveDistance: text,
      Effects: z.array(effect).nullable(),
      BNpcID: uint,
      CurrentMP: integer,
      MaxMP: integer,
      Level: byte,
      BNpcNameID: uint,
      WorldID: ushort,
      CurrentWorldID: ushort,
      NPCTargetID: uint,
      CurrentGP: ushort,
      MaxGP: ushort,
      CurrentCP: ushort,
      MaxCP: ushort,
      PCTargetID: uint,
      IsCasting1: byte,
      IsCasting2: byte,
      CastBuffID: uint,
      CastTargetID: uint,
      CastGroundTargetX: finite,
      CastGroundTargetY: finite,
      CastGroundTargetZ: finite,
      CastDurationCurrent: finite,
      CastDurationMax: finite,
      TransformationId: z.number().int().min(-32_768).max(32_767),
      WeaponId: byte,
    })
    .catchall(json)
    .readonly(),
  enmity = z
    .object({
      ID: uint,
      OwnerID: uint,
      Name: text,
      Enmity: uint,
      isMe: z.boolean(),
      HateRate: integer,
      Job: byte,
    })
    .catchall(json)
    .readonly(),
  aggro = z
    .object({
      ID: uint,
      Name: text,
      HateRate: integer,
      Order: integer,
      isCurrentTarget: z.boolean(),
      IsTargetable: z.boolean(),
      CurrentHP: integer,
      MaxHP: integer,
      Target: enmity.nullable(),
      Effects: z.array(effect).nullable(),
    })
    .catchall(json)
    .readonly(),
  enmityHud = z
    .object({ Order: integer, ID: uint, HPPercent: uint, EnmityPercent: uint, CastPercent: uint })
    .catchall(json)
    .readonly(),
  targetable = z
    .object({
      ID: uint,
      Name: text,
      CurrentHP: integer,
      MaxHP: integer,
      IsEngaged: z.boolean(),
      EffectiveDistance: byte,
    })
    .catchall(json)
    .readonly(),
  partyMember = z
    .object({
      id: z.string().regex(/^[0-9a-f]+$/i),
      name: text,
      worldId: ushort,
      job: byte,
      level: byte,
      inParty: z.boolean(),
      contentId: signed64,
      flags: byte,
      objectId: uint,
      territoryType: ushort,
      partyType: z.enum([
        "Solo",
        "Party",
        "AllianceA",
        "AllianceB",
        "AllianceC",
        "AllianceD",
        "AllianceE",
        "AllianceF",
      ]),
    })
    .catchall(json)
    // The producer formats id from objectId, so the two representations must identify the same actor.
    .refine((member) => sameHex(member.id, member.objectId.toString(16)), {
      message: "Party member id does not match objectId",
      path: ["id"],
    })
    // The producer emits only occupied slots. Retain the other bits as raw evidence.
    .refine((member) => member.flags % 2 === 1, {
      message: "Party member slot is not present",
      path: ["flags"],
    })
    .readonly(),
  partyInfo = z
    .object({
      allianceFlags: byte,
      memberCount: byte,
      partyId: signed64,
      partyId_2: signed64,
      partyLeaderIndex: uint,
      currentPartyFlags: uint,
    })
    .catchall(json)
    .readonly(),
  exports = z.record(z.string(), text),
  object = z.record(z.string(), json),
  // Status labels come from the pinned ActorControl StatusMap, including its fallback for new codes.
  onlineStatusLabels = new Map<number, string>([
    [0, "Online"],
    [12, "Busy"],
    [15, "InCutscene"],
    [17, "AFK"],
    [21, "LookingToMeld"],
    [22, "RP"],
    [23, "LookingForParty"],
  ]),
  // Data/BaseObject and ACT export keys are producer/version-specific; retain JSON rather than guessing their layout.
  schemas = [
    z
      .object({ type: z.literal("LogLine"), line: z.array(z.string()), rawLine: z.string() })
      .catchall(json)
      // The pinned producer splits rawLine verbatim; inconsistent copies must not drive different consumers.
      .refine((event) => {
        const fields = event.rawLine.split("|");
        return (
          fields.length === event.line.length &&
          fields.every((field, index) => field === event.line[index])
        );
      }, "LogLine fields do not match rawLine"),
    z.object({ type: z.literal("ChangeZone"), zoneID: uint, zoneName: text }).catchall(json),
    z
      .object({
        type: z.literal("ChangeMap"),
        mapID: uint,
        regionName: text,
        placeName: text,
        placeNameSub: text,
      })
      .catchall(json),
    z
      .object({ type: z.literal("ChangePrimaryPlayer"), charID: uint, charName: text })
      .catchall(json),
    z.object({ type: z.literal("GameVersion"), gameVersion: text }).catchall(json),
    z
      .object({
        type: z.literal("OnlineStatusChanged"),
        target: uint,
        rawStatus: uint,
        status: z.string(),
      })
      .catchall(json)
      .refine((event) => event.status === (onlineStatusLabels.get(event.rawStatus) ?? "Unknown"), {
        message: "Online status label does not match rawStatus",
        path: ["status"],
      }),
    z
      .object({
        type: z.literal("PartyChanged"),
        party: z.array(partyMember),
        partyInfo,
        debugPartyStruct: json.optional(),
      })
      .catchall(json)
      .refine(
        (event) => {
          // Missing actors can share a sentinel, e.g. two occupied slots with objectId 0.
          const ids = event.party
            .map((member) => member.objectId)
            .filter((id) => id !== 0 && id !== 0xe0000000);
          return new Set(ids).size === ids.length;
        },
        {
          message: "Party roster contains duplicate actor IDs",
          path: ["party"],
        },
      ),
    jobGauge.schema
      .extend({
        type: z.literal("JobGaugeChanged"),
        Data: object.nullable(),
        BaseObject: json.optional(),
      })
      .catchall(json)
      // Only our explicitly identified capture extends the producer's eight-byte window; never guess from job ID alone.
      .refine(
        (event) => event.GaugeLayout === jobGauge.layout || event.RawData.length === 8,
        "Unidentified job gauge capture must retain the producer's eight-byte shape",
      ),
    z
      .object({
        type: z.literal("EnmityTargetData"),
        Target: combatant.nullable(),
        Focus: combatant.nullable(),
        Hover: combatant.nullable(),
        TargetOfTarget: combatant.nullable(),
        Entries: z.array(enmity).nullable(),
      })
      .catchall(json),
    z
      .object({
        type: z.literal("EnmityAggroList"),
        AggroList: z.array(aggro).nullable(),
        EnmityHudList: z.array(enmityHud).nullable(),
      })
      .catchall(json),
    z
      .object({
        type: z.literal("TargetableEnemies"),
        TargetableEnemyList: z.array(targetable).nullable(),
      })
      .catchall(json),
    z
      .object({ type: z.literal("InCombat"), inACTCombat: z.boolean(), inGameCombat: z.boolean() })
      .catchall(json),
    z
      .object({
        type: z.literal("CombatData"),
        Encounter: exports,
        Combatant: z.record(z.string(), exports),
        isActive: z.enum(["true", "false"]),
      })
      .catchall(json),
    z.object({ type: z.literal("ImportedLogLines"), logLines: z.array(z.string()) }).catchall(json),
    z.object({ type: z.literal("BroadcastMessage"), source: z.string(), msg: json }).catchall(json),
  ] as const,
  schema = z.discriminatedUnion("type", schemas).readonly(),
  envelope = z.object({ type: z.string() }),
  envelopeInput = z.custom<z.output<typeof envelope>>((value) => envelope.safeParse(value).success),
  jsonText = z.string(),
  // oxlint-disable-next-line anti-slop/no-shape-in-symbol-names -- Derive the supported event types from the Zod schemas.
  types = new Set<string>(schemas.map((entry) => entry.shape.type.value));

type Result =
  | { readonly kind: "event"; readonly event: z.output<typeof schema> }
  | { readonly kind: "ignored" }
  | { readonly kind: "invalid"; readonly reason: string };

const hasUnsupportedStructure = (input: z.output<typeof envelope>): boolean => {
    const pending: { exit: boolean; value: unknown }[] = [{ exit: false, value: input }],
      seen = new WeakSet(),
      active = new WeakSet();
    while (pending.length > 0) {
      const frame = pending.pop();
      if (frame === undefined) {
        break;
      }
      const { value, exit } = frame;
      // oxlint-disable-next-line anti-slop/no-runtime-typeof -- Inspect raw objects across realms, including null-prototype objects.
      if (typeof value === "object" && value !== null) {
        if (exit) {
          active.delete(value);
        } else if (active.has(value) || Object.hasOwn(value, "__proto__")) {
          // Zod deliberately drops this key; reject instead of reporting a lossy payload as preserved.
          return true;
        } else if (!seen.has(value)) {
          seen.add(value);
          active.add(value);
          pending.push({ exit: true, value });
          for (const child of Object.values(value)) {
            pending.push({ exit: false, value: child });
          }
        }
      }
    }
    return false;
  },
  // Reviver source text preserves 64-bit integer tokens; older engines fail explicitly rather than round IDs.
  exactInteger = (
    _key: string,
    value: z.output<z.ZodJSONSchema>,
    context?: { source?: string },
  ): z.output<z.ZodJSONSchema> => {
    if (Number.isInteger(value) && !Number.isSafeInteger(value)) {
      if (context?.source === undefined) {
        throw new Error("Cannot preserve unsafe integer precision from this JSON representation");
      }
      if (/^-?\d+$/.test(context.source)) {
        return context.source;
      }
      // Explicit decimal/exponent tokens remain floating-point values, e.g. a producer Single field.
      return value;
    }
    return value;
  },
  // oxlint-disable-next-line anti-slop/no-unknown-parameters -- This decoder accepts raw host JSON text or a decoded producer value.
  parse = (input: unknown): Result => {
    let raw: unknown = input;
    const encoded = jsonText.safeParse(input);
    if (encoded.success) {
      try {
        raw = JSON.parse(encoded.data, exactInteger);
      } catch {
        return { kind: "invalid", reason: "Invalid JSON or unavailable integer precision" };
      }
    }
    const header = envelopeInput.safeParse(raw);
    if (!header.success) {
      return { kind: "invalid", reason: "Missing event type" };
    }
    if (!types.has(header.data.type)) {
      return { kind: "ignored" };
    }
    if (hasUnsupportedStructure(header.data)) {
      return { kind: "invalid", reason: "Cyclic payload or unsupported __proto__ key" };
    }
    try {
      const result = schema.safeParse(raw);
      if (!result.success) {
        return { kind: "invalid", reason: result.error.message };
      }
      return { event: result.data, kind: "event" };
    } catch {
      return { kind: "invalid", reason: "Cyclic or unsupported payload structure" };
    }
  },
  overlayEvent = { combatant, effect, parse, schema, schemas, signed64 };

export { overlayEvent };
