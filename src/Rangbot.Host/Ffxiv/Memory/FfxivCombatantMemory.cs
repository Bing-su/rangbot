using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;

namespace Rangbot.Host;

internal static class FfxivCombatantMemory
{
    internal const int SnapshotSize = 0x27CC;
    private const uint EmptyActor = 0xE0000000;
    private static readonly char[] DisplayDelimiters = [':', '\r', '\n'];

    internal static (ushort BuffId, ushort Stack, float Timer, uint ActorId, bool IsOwner)[]? ReadEffects(byte[] bytes, uint localActor)
    {
        if (!BitConverter.IsLittleEndian || bytes.Length != SnapshotSize || localActor is 0 or EmptyActor)
        {
            return null;
        }
        const int effectStart = 0x23B8;
        const int effectSize = 16;
        int slots = bytes[0x90] == 1 ? 30 : 60;
        List<(ushort BuffId, ushort Stack, float Timer, uint ActorId, bool IsOwner)> effects = new(slots);
        for (int slot = 0; slot < slots; slot++)
        {
            int offset = effectStart + slot * effectSize;
            ushort buff = BitConverter.ToUInt16(bytes, offset);
            float timer = BitConverter.ToSingle(bytes, offset + 4);
            uint actor = BitConverter.ToUInt32(bytes, offset + 8);
            if (buff == 0 || actor == 0 || timer < 0 || float.IsNaN(timer) || float.IsInfinity(timer))
            {
                continue;
            }
            // The last four bytes are outside the pinned effect fields.
            effects.Add((buff, BitConverter.ToUInt16(bytes, offset + 2), timer, actor, actor == localActor));
        }
        return effects.ToArray();
    }

    internal static Dictionary<uint, Dictionary<string, string>>? ReadTable(ulong tableAddress, Func<ulong, byte[], bool> read,
        Action<uint, uint, byte[]>? observe = null)
    {
        byte[] table = new byte[FfxivMemoryLayout.CombatantTableSize];
        if (!read(tableAddress, table) || FfxivMemoryLayout.ReadCombatantPointers(table) is not ulong[] addresses
            || addresses[0] == 0)
        {
            return null;
        }
        Dictionary<uint, Dictionary<string, string>> actors = new();
        byte[] snapshot = new byte[SnapshotSize];
        uint localActor = 0;
        foreach (ulong address in addresses.Where(address => address != 0).Distinct())
        {
            if (!read(address, snapshot) || !TryRead(snapshot, out (uint Id, Dictionary<string, string> Fields)? actor))
            {
                return null;
            }
            if (address == addresses[0] && (actor is null || snapshot[0x90] != 1))
            {
                return null;
            }
            if (actor is (uint id, Dictionary<string, string> fields) && !actors.ContainsKey(id))
            {
                actors.Add(id, fields);
                if (address == addresses[0])
                {
                    localActor = id;
                }
                // The caller must discard observations if the table confirmation fails.
                observe?.Invoke(localActor, id, snapshot);
            }
        }
        // A changed table cannot establish membership or prove an actor was removed.
        byte[] confirmation = new byte[table.Length];
        return read(tableAddress, confirmation) && table.SequenceEqual(confirmation) ? actors : null;
    }

    internal static bool TryRead(byte[] bytes, out (uint Id, Dictionary<string, string> Fields)? actor)
    {
        actor = null;
        if (!BitConverter.IsLittleEndian || bytes.Length != SnapshotSize)
        {
            return false;
        }
        uint id = BitConverter.ToUInt32(bytes, 0x78);
        if (id is 0 or EmptyActor)
        {
            return true;
        }
        byte type = bytes[0x90];
        uint owner = BitConverter.ToUInt32(bytes, 0x88);
        Dictionary<string, string> fields = new(StringComparer.Ordinal)
        {
            ["BNpcID"] = Hex(BitConverter.ToUInt32(bytes, 0x84)),
            ["BNpcNameID"] = Hex(BitConverter.ToUInt32(bytes, 0x2338)),
            ["CastBuffID"] = Decimal(BitConverter.ToUInt32(bytes, 0x2794)),
            ["CastTargetID"] = Hex(BitConverter.ToUInt32(bytes, 0x27A0)),
            ["CurrentMP"] = Decimal(BitConverter.ToInt32(bytes, 0x1B4)),
            ["CurrentWorldID"] = Decimal(BitConverter.ToUInt16(bytes, 0x2360)),
            ["IsCasting1"] = Decimal(bytes[0x2790] & 1),
            ["IsCasting2"] = Decimal(bytes[0x2791]),
            ["Job"] = Decimal(bytes[0x1CA]),
            ["Level"] = Decimal(bytes[0x1CB]),
            ["MaxMP"] = Decimal(BitConverter.ToInt32(bytes, 0x1B8)),
            ["ModelStatus"] = Decimal(BitConverter.ToInt32(bytes, 0x118)),
            ["NPCTargetID"] = Hex(BitConverter.ToUInt32(bytes, 0x2308)),
            ["OwnerID"] = Hex(owner == EmptyActor ? 0 : owner),
            ["PCTargetID"] = Hex(BitConverter.ToUInt32(bytes, 0xDD0)),
            ["Status"] = Decimal(bytes[0x98]),
            ["TransformationId"] = Decimal(BitConverter.ToInt16(bytes, 0x1C4)),
            ["Type"] = Decimal(type),
            ["WeaponId"] = Decimal(bytes[0xCF0]),
            ["WorldID"] = Decimal(BitConverter.ToUInt16(bytes, 0x2362)),
        };
        if (type is 1 or 2)
        {
            // Other object types do not carry reliable HP.
            fields["CurrentHP"] = Decimal(BitConverter.ToInt32(bytes, 0x1AC));
            fields["MaxHP"] = Decimal(BitConverter.ToInt32(bytes, 0x1B0));
        }
        string name = ReadName(bytes);
        if (name.IndexOfAny(DisplayDelimiters) < 0)
        {
            fields["Name"] = name;
        }
        // ACT swaps the game's elevation and north-south axes for both positions.
        AddFloat(fields, bytes, "PosX", 0xB0);
        AddFloat(fields, bytes, "PosY", 0xB8);
        AddFloat(fields, bytes, "PosZ", 0xB4);
        AddFloat(fields, bytes, "Heading", 0xC0);
        AddFloat(fields, bytes, "Radius", 0xD0);
        AddFloat(fields, bytes, "CastGroundTargetX", 0x27B0);
        AddFloat(fields, bytes, "CastGroundTargetY", 0x27B8);
        AddFloat(fields, bytes, "CastGroundTargetZ", 0x27B4);
        AddFloat(fields, bytes, "CastDurationCurrent", 0x27C4);
        AddFloat(fields, bytes, "CastDurationMax", 0x27C8);
        actor = (id, fields);
        return true;
    }

    internal static string ReadName(byte[] actor)
    {
        const int start = 0x30;
        int end = Array.IndexOf(actor, (byte)0, start, 64);
        return Encoding.UTF8.GetString(actor, start, end < 0 ? 64 : end - start);
    }

    private static string Decimal(long value) => value.ToString(CultureInfo.InvariantCulture);
    private static string Hex(uint value) => value.ToString("X", CultureInfo.InvariantCulture);

    private static void AddFloat(Dictionary<string, string> fields, byte[] bytes, string key, int offset)
    {
        float value = BitConverter.ToSingle(bytes, offset);
        if (!float.IsNaN(value) && !float.IsInfinity(value))
        {
            fields[key] = value.ToString("F4", CultureInfo.InvariantCulture);
        }
    }
}
