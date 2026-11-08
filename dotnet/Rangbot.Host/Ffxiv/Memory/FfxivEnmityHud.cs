using System;
using System.Text;

namespace Rangbot.Host;

internal static class FfxivEnmityHud
{
    private static readonly int[] PointerOffsets = [0, 0x30, 0x58, 0xA8, 0x20];
    private const int EntrySize = 24;
    private const int EntryOffset = 16;
    private const int MaximumEntries = 8;

    internal static string? Read(ulong root, Func<ulong, byte[], bool> read)
    {
        if (!BitConverter.IsLittleEndian || FollowPointers(root, read) is not ulong address)
        {
            return null;
        }
        byte[] snapshot = new byte[EntryOffset + EntrySize * MaximumEntries];
        if (!read(address, snapshot) || FollowPointers(root, read) != address)
        {
            return null;
        }
        int count = BitConverter.ToInt32(snapshot, 4);
        if (count is < 0 or > MaximumEntries)
        {
            return null;
        }
        StringBuilder json = new("[");
        for (int order = 0; order < count; order++)
        {
            int offset = EntryOffset + order * EntrySize;
            if (order != 0)
            {
                json.Append(',');
            }
            uint id = BitConverter.ToUInt32(snapshot, offset + 16);
            json.Append(FormattableString.Invariant($"{{\"Order\":{order},\"ID\":{id},\"HPPercent\":{Percent(snapshot, offset + 4)},\"EnmityPercent\":{Percent(snapshot, offset + 8)},\"CastPercent\":{Percent(snapshot, offset + 12)}}}"));
        }
        return json.Append(']').ToString();
    }

    internal static string? FormatEvent(string? aggro, string? hud)
        => aggro is null && hud is null ? null
            : $"{{\"type\":\"EnmityAggroList\",\"AggroList\":{aggro ?? "null"},\"EnmityHudList\":{hud ?? "null"}}}";

    private static ulong? FollowPointers(ulong root, Func<ulong, byte[], bool> read)
    {
        byte[] pointer = new byte[sizeof(ulong)];
        ulong address = root;
        foreach (int offset in PointerOffsets)
        {
            if (address == 0 || address > (ulong)long.MaxValue - (uint)offset
                || !read(address + (uint)offset, pointer))
            {
                return null;
            }
            address = BitConverter.ToUInt64(pointer, 0);
        }
        return address is > 0 and <= long.MaxValue ? address : null;
    }

    private static uint Percent(byte[] snapshot, int offset)
    {
        uint value = BitConverter.ToUInt32(snapshot, offset);
        return value <= 100 ? value : 0;
    }
}
