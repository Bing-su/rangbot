using System;

namespace Rangbot.Host;

internal static class FfxivTargetMemory
{
    private const int CurrentTarget = 176;
    private const int HoverTarget = 208;
    private const int FocusTarget = 248;
    internal const int RequiredSize = FocusTarget + sizeof(ulong);

    internal static (uint? Current, uint? Focus, uint? Hover)? Read(ulong root, Func<ulong, byte[], bool> read)
    {
        byte[] pointers = new byte[RequiredSize - CurrentTarget];
        if (!BitConverter.IsLittleEndian || root == 0 || root > long.MaxValue - RequiredSize
            || !read(root + CurrentTarget, pointers)
            || !ReadTarget(pointers, CurrentTarget, read, out uint? current)
            || !ReadTarget(pointers, FocusTarget, read, out uint? focus)
            || !ReadTarget(pointers, HoverTarget, read, out uint? hover))
        {
            return null;
        }
        // A changed pointer set could pair the wrong target with an enmity read.
        byte[] confirmation = new byte[pointers.Length];
        return read(root + CurrentTarget, confirmation)
            && SamePointer(pointers, confirmation, CurrentTarget)
            && SamePointer(pointers, confirmation, FocusTarget)
            && SamePointer(pointers, confirmation, HoverTarget)
            ? (current, focus, hover) : null;
    }

    private static bool SamePointer(byte[] first, byte[] second, int offset)
        => BitConverter.ToUInt64(first, offset - CurrentTarget) == BitConverter.ToUInt64(second, offset - CurrentTarget);

    private static bool ReadTarget(byte[] pointers, int offset, Func<ulong, byte[], bool> read, out uint? target)
    {
        target = null;
        ulong actor = BitConverter.ToUInt64(pointers, offset - CurrentTarget);
        if (actor == 0)
        {
            return true;
        }
        const int actorIdOffset = 0x78;
        byte[] id = new byte[sizeof(uint)];
        if (actor % sizeof(ulong) != 0 || actor > long.MaxValue - actorIdOffset - sizeof(uint)
            || !read(actor + actorIdOffset, id))
        {
            return false;
        }
        uint value = BitConverter.ToUInt32(id, 0);
        if (value is 0 or 0xE0000000)
        {
            return false;
        }
        target = value;
        return true;
    }
}
