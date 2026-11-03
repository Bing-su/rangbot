using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.Serialization.Json;
using System.Text;

namespace Rangbot.Host;

internal static class FfxivAggroSnapshot
{
    internal static string? Format((uint Actor, uint HateRate)[] entries, uint? currentTarget, uint localActor,
        IReadOnlyDictionary<uint, byte[]> actors)
    {
        if (!BitConverter.IsLittleEndian || localActor is 0 or 0xE0000000 || !TryFindActor(actors, localActor, out _))
        {
            return null;
        }
        List<string> results = new(entries.Length);
        foreach ((uint id, uint hateRate) in entries)
        {
            if (id == 0)
            {
                continue;
            }
            if (!TryFindActor(actors, id, out byte[] actor))
            {
                // The producer includes only actors present in the combatant snapshot.
                continue;
            }
            byte type = actor[0x90];
            uint targetId = BitConverter.ToUInt32(actor, type == 1 ? 0xDD0 : 0x2308);
            // Missing target metadata leaves the target unknown without dropping the enemy.
            string target = targetId is 0 or 0xE0000000 ? "null" : FormatTarget(actors, targetId, localActor);
            if (FfxivCombatantMemory.ReadEffects(actor, localActor) is not { } effects)
            {
                return null;
            }
            int model = BitConverter.ToInt32(actor, 0x118);
            bool targetable = model == 0 && actor[0x98] is 190 or 191;
            int hp = type is 1 or 2 ? BitConverter.ToInt32(actor, 0x1AC) : 0;
            int maxHp = type is 1 or 2 ? BitConverter.ToInt32(actor, 0x1B0) : 0;
            // The pinned producer leaves Order at its protocol default and preserves order in the array.
            results.Add(FormattableString.Invariant($"{{\"ID\":{id},\"Name\":{Name(actor)},\"HateRate\":{unchecked((int)hateRate)},\"Order\":0,\"isCurrentTarget\":{Boolean(id == currentTarget)},\"IsTargetable\":{Boolean(targetable)},\"CurrentHP\":{hp},\"MaxHP\":{maxHp},\"Target\":{target},\"Effects\":{FormatEffects(effects)}}}"));
        }
        return "[" + string.Join(",", results) + "]";
    }

    private static string FormatTarget(IReadOnlyDictionary<uint, byte[]> actors, uint id, uint localActor)
    {
        if (!TryFindActor(actors, id, out byte[] target))
        {
            return "null";
        }
        uint owner = BitConverter.ToUInt32(target, 0x88);
        return FormattableString.Invariant($"{{\"ID\":{id},\"OwnerID\":{(owner == 0xE0000000 ? 0 : owner)},\"Name\":{Name(target)},\"Enmity\":0,\"isMe\":{Boolean(id == localActor)},\"HateRate\":0,\"Job\":{target[0x1CA]}}}");
    }

    internal static string FormatEffects((ushort BuffId, ushort Stack, float Timer, uint ActorId, bool IsOwner)[] effects)
    {
        List<string> results = new(effects.Length);
        foreach ((ushort buff, ushort stack, float timer, uint actor, bool isOwner) in effects)
        {
            results.Add(FormattableString.Invariant($"{{\"BuffID\":{buff},\"Stack\":{stack},\"Timer\":{timer:R},\"ActorID\":{actor},\"isOwner\":{Boolean(isOwner)}}}"));
        }
        return "[" + string.Join(",", results) + "]";
    }

    internal static bool TryFindActor(IReadOnlyDictionary<uint, byte[]> actors, uint id, out byte[] actor)
    {
        if (actors.TryGetValue(id, out byte[]? bytes) && bytes.Length == FfxivCombatantMemory.SnapshotSize
            && BitConverter.ToUInt32(bytes, 0x78) == id)
        {
            actor = bytes;
            return true;
        }
        actor = Array.Empty<byte>();
        return false;
    }

    internal static string Name(byte[] actor)
    {
        using MemoryStream stream = new();
        new DataContractJsonSerializer(typeof(string)).WriteObject(stream, FfxivCombatantMemory.ReadName(actor));
        return Encoding.UTF8.GetString(stream.ToArray());
    }

    internal static string Boolean(bool value) => value ? "true" : "false";
}
