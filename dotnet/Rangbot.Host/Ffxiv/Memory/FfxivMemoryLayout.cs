using System;
using System.Globalization;
using System.Text;

namespace Rangbot.Host;

/// <summary>Resolves pinned x64 game data references within a mapped executable.</summary>
internal static class FfxivMemoryLayout
{
    private static readonly char[] LineBreaks = ['\r', '\n'];
    private static readonly byte?[] CombatSignature =
    [
        0x74, null, 0x80, 0x3D, null, null, null, null, null, 0x74, null, 0x48, 0x8B, 0x03,
        0x48, 0x8B, 0xCB, 0xFF, 0x50,
    ];
    private static readonly byte?[] FinderSettingsSignature =
    [
        0x48, 0x8D, 0x0D, null, null, null, null, 0xE8, null, null, null, null, 0x48, 0x8B, 0xF8,
        0x48, 0x85, 0xC0, 0x0F, 0x84, null, null, null, null, 0x48, 0x8B, 0x4B, null, 0x48, 0x89, 0xAC, 0x24,
    ];
    private static readonly byte?[] FinderFlagSignature =
    [
        0x80, 0x3D, null, null, null, null, null, 0x74, null, 0xE8, null, null, null, null, 0x48, 0x8B, 0xC8,
    ];
    private static readonly byte?[] GaugeManagerSignature =
    [
        0x48, 0x8D, 0x0D, null, null, null, null, 0xE8, null, null, null, null,
        0xB8, null, null, null, null, 0x66, 0x3B, 0xF0,
    ];
    private static readonly byte?[] CombatantTableSignature =
    [
        0x48, 0x8B, 0x57, 0x20, 0xB8, 0, 0, 0, 0xE0, 0x48, 0x3B, 0xD0, 0x0F, 0x84,
        null, null, null, null, 0x48, 0x8D, 0x0D, null, null, null, null,
    ];
    private static readonly byte?[] EnmityHudSignature =
    [
        0x48, 0x8B, 0x8F, null, null, null, null, 0x48, 0x89, 0x5C, 0x24, null,
        0x48, 0x89, 0x6C, 0x24, null, 0x48, 0x8B, 0x2D, null, null, null, null,
    ];
    private static readonly byte?[] EnmityTableSignature =
    [
        0x83, 0xF9, 0xFF, 0x74, 0x12, 0x44, 0x8B, 0x04, 0x8E, 0x8B, 0xD3, 0x48, 0x8D, 0x0D,
        null, null, null, null,
    ];
    private static readonly byte?[] TargetSystemSignature =
    [
        0xE8, null, null, null, null, 0x48, 0x3B, 0xC3, 0x74, null, 0x48, 0x8D, 0x0D,
        null, null, null, null,
    ];
    internal const int GaugeManagerSize = 0x60;
    internal const int CombatantTableSize = 629 * sizeof(ulong);

    // Korean signature matches support the layout for these builds and their verified regional opcode matches.
    internal static bool SupportsSharedLayout(string? build, string? region)
        => (build, region) is ("2026.11.25.0000.0000", "Global" or "Korean")
            or ("2026.11.03.0000.0000", "Chinese");

    internal static (int Offset, int Size)? FindTextSection(byte[] header, int moduleSize)
    {
        if (!BitConverter.IsLittleEndian || header.Length < 64 || BitConverter.ToUInt16(header, 0) != 0x5A4D)
        {
            return null;
        }
        int pe = BitConverter.ToInt32(header, 0x3C);
        if (pe < 64 || pe > header.Length - 24 || BitConverter.ToUInt32(header, pe) != 0x4550
            || BitConverter.ToUInt16(header, pe + 4) != 0x8664)
        {
            return null;
        }
        int sections = BitConverter.ToUInt16(header, pe + 6);
        int optionalSize = BitConverter.ToUInt16(header, pe + 20);
        if (optionalSize > header.Length - pe - 24)
        {
            return null;
        }
        int table = pe + 24 + optionalSize;
        if (sections > (header.Length - table) / 40)
        {
            return null;
        }
        for (int index = 0; index < sections; index++)
        {
            int section = table + index * 40;
            if (Encoding.ASCII.GetString(header, section, 8) != ".text\0\0\0")
            {
                continue;
            }
            // Use the mapped virtual range, which can differ from the on-disk raw range.
            int size = BitConverter.ToInt32(header, section + 8);
            int offset = BitConverter.ToInt32(header, section + 12);
            uint flags = BitConverter.ToUInt32(header, section + 36);
            if ((flags & 0x20000000) != 0 && size > 0 && offset > 0 && (long)offset + size <= moduleSize)
            {
                return (offset, size);
            }
            return null;
        }
        return null;
    }

    internal static int? FindFlag(byte[] code, int codeOffset, int moduleSize)
        // CMP byte ptr [RIP + disp32], imm8 ends at signature byte 9.
        => ResolveReference(code, codeOffset, moduleSize, CombatSignature, 4, 9);

    internal static int? FindGaugeManager(byte[] code, int codeOffset, int moduleSize)
    {
        int? manager = ResolveReference(code, codeOffset, moduleSize, GaugeManagerSignature, 3, 7);
        return manager is int offset && offset <= moduleSize - GaugeManagerSize ? offset : null;
    }

    internal static int? FindCombatantTable(byte[] code, int codeOffset, int moduleSize)
    {
        // The character table is addressed by the final LEA, whose displacement follows the pinned prefix.
        int? table = ResolveReference(code, codeOffset, moduleSize, CombatantTableSignature, 21, 25);
        return table is int offset && offset <= moduleSize - CombatantTableSize ? offset : null;
    }

    internal static int? FindEnmityHud(byte[] code, int codeOffset, int moduleSize)
    {
        int? pointer = ResolveReference(code, codeOffset, moduleSize, EnmityHudSignature, 20, 24);
        return pointer is int offset && offset <= moduleSize - sizeof(ulong) ? offset : null;
    }

    internal static int? FindTargetSystem(byte[] code, int codeOffset, int moduleSize)
    {
        int? reference = ResolveReference(code, codeOffset, moduleSize, TargetSystemSignature, 13, 17);
        return reference is int offset && offset <= moduleSize - FfxivTargetMemory.RequiredSize ? offset : null;
    }

    internal static (int Aggro, int Enmity)? FindEnmityTables(byte[] code, int codeOffset, int moduleSize)
    {
        int? reference = ResolveReference(code, codeOffset, moduleSize, EnmityTableSignature, 14, 18);
        // Both pinned readers use the same LEA target with different backward offsets.
        const int aggroDistance = 2336;
        const int enmityDistance = 2608;
        if (reference is not int offset || offset < enmityDistance
            || offset - aggroDistance > moduleSize - FfxivEnmityTables.AggroSize
            || offset - enmityDistance > moduleSize - FfxivEnmityTables.EnmitySize)
        {
            return null;
        }
        return (offset - aggroDistance, offset - enmityDistance);
    }

    internal static ulong[]? ReadCombatantPointers(byte[] table)
    {
        if (!BitConverter.IsLittleEndian || table.Length != CombatantTableSize)
        {
            return null;
        }
        // Preserve slot zero for the local actor and leave empty slots in place.
        ulong[] addresses = new ulong[CombatantTableSize / sizeof(ulong)];
        for (int slot = 0; slot < addresses.Length; slot++)
        {
            ulong address = BitConverter.ToUInt64(table, slot * sizeof(ulong));
            if (address > long.MaxValue || address % sizeof(ulong) != 0)
            {
                return null;
            }
            addresses[slot] = address;
        }
        return addresses;
    }

    internal static (byte Job, byte[] RawData)? ReadGaugeSnapshot(byte[] manager, ulong address)
    {
        const int gaugeOffset = 0x08;
        const int dataOffset = gaugeOffset + 0x08;
        if (!BitConverter.IsLittleEndian || manager.Length != GaugeManagerSize || address == 0
            || address > ulong.MaxValue - gaugeOffset || BitConverter.ToUInt64(manager, 0) != address + gaugeOffset
            || BitConverter.ToUInt64(manager, gaugeOffset) == 0)
        {
            return null;
        }
        byte job = manager[0x58];
        int size = job switch
        {
            32 => 10,
            41 or 43 => 9,
            >= 19 and <= 25 or 27 or 28 or >= 30 and <= 35 or >= 37 and <= 40 or 42 => 8,
            _ => 0,
        };
        if (size == 0)
        {
            return null;
        }
        // Only copy the declared byte window. The manager pointer and gauge vtable are internal.
        byte[] rawData = new byte[size];
        Array.Copy(manager, dataOffset, rawData, 0, size);
        return (job, rawData);
    }

    internal static (int Flag, int Settings)? FindContentFinder(byte[] code, int codeOffset, int moduleSize)
    {
        int? flag = ResolveReference(code, codeOffset, moduleSize, FinderFlagSignature, 2, 7);
        int? settingsBase = ResolveReference(code, codeOffset, moduleSize, FinderSettingsSignature, 3, 7);
        // The five settings bytes follow the pinned LEA target at offset 0xA8.
        const int settingsOffset = 0xA8;
        if (flag is not int flagOffset || settingsBase is not int baseOffset || baseOffset > moduleSize - settingsOffset - 5)
        {
            return null;
        }
        return (flagOffset, baseOffset + settingsOffset);
    }

    internal static string? FormatContentFinder(DateTimeOffset time, string zoneId, string zoneName, bool inside, byte[] fields)
    {
        if (!uint.TryParse(zoneId, NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out uint zone) || zone == 0
            || string.IsNullOrWhiteSpace(zoneName) || zoneName.IndexOfAny(LineBreaks) >= 0
            || fields.Length != (inside ? 5 : 0))
        {
            return null;
        }
        // A colon in the territory name requires the network delimiter to preserve the following fields.
#pragma warning disable CA1847 // The ACT host also targets .NET Framework 4.8.
        bool network = zoneName.Contains(":");
        if (network && zoneName.Contains("|"))
        {
            return null;
        }
#pragma warning restore CA1847
        char separator = network ? '|' : ':';
        // Outside Content Finder the producer emits the five protocol defaults.
        string settings = inside
            ? FormattableString.Invariant($"{fields[0]}{separator}{fields[1]}{separator}{fields[3]}{separator}{fields[4]}{separator}{fields[2]}")
            : $"0{separator}0{separator}0{separator}0{separator}0";
        return network
            ? FormattableString.Invariant($"265|{time:O}|{zone:X4}|{zoneName}|{inside}|{settings}|0")
            : FormattableString.Invariant($"[{time:HH:mm:ss.fff}] 265 109:{zone:X4}:{zoneName}:{inside}:{settings}");
    }

    private static int? ResolveReference(byte[] code, int codeOffset, int moduleSize, byte?[] signature, int displacementOffset, int instructionEnd)
    {
        if (!BitConverter.IsLittleEndian || codeOffset < 0 || moduleSize < codeOffset
            || code.Length > moduleSize - codeOffset)
        {
            return null;
        }
        int? flag = null;
        for (int offset = 0; offset <= code.Length - signature.Length; offset++)
        {
            if (!Matches(code, offset, signature))
            {
                continue;
            }
            int displacement = BitConverter.ToInt32(code, offset + displacementOffset);
            long target = (long)codeOffset + offset + instructionEnd + displacement;
            if (flag is not null || target < 0 || target >= moduleSize)
            {
                return null;
            }
            flag = (int)target;
        }
        return flag;
    }

    private static bool Matches(byte[] code, int offset, byte?[] signature)
    {
        for (int index = 0; index < signature.Length; index++)
        {
            if (signature[index] is byte expected && code[offset + index] != expected)
            {
                return false;
            }
        }
        return true;
    }
}
