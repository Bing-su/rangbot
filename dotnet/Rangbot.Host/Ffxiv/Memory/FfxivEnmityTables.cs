using System;

namespace Rangbot.Host;

internal static class FfxivEnmityTables
{
    internal const int AggroSize = 0x900;
    internal const int EnmitySize = 0x102;

    internal static (uint Actor, uint HateRate)[]? ReadAggro(byte[] bytes)
        => ReadEntries(bytes, AggroSize, 0x8F8, 31, 72, 0x38);

    internal static (uint Actor, uint Enmity)[]? ReadEnmity(byte[] bytes)
        => ReadEntries(bytes, EnmitySize, 0x100, 32, 8, 0);

    private static (uint Actor, uint Value)[]? ReadEntries(byte[] bytes, int size, int countOffset, int limit, int stride, int entryOffset)
    {
        if (!BitConverter.IsLittleEndian || bytes.Length != size)
        {
            return null;
        }
        int count = BitConverter.ToInt16(bytes, countOffset);
        if (count < 0 || count > limit)
        {
            return null;
        }
        // Preserve slot order and unsigned values; the two tables assign different meanings to the value.
        (uint Actor, uint Value)[] result = new (uint, uint)[count];
        for (int index = 0; index < count; index++)
        {
            int offset = entryOffset + index * stride;
            result[index] = (BitConverter.ToUInt32(bytes, offset), BitConverter.ToUInt32(bytes, offset + 4));
        }
        return result;
    }
}
