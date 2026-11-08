using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace Rangbot.Host;

internal static class FfxivTargetSnapshot
{
    private static readonly int[] FloatOffsets = [0xB0, 0xB4, 0xB8, 0xC0, 0xD0, 0x27B0, 0x27B4, 0x27B8, 0x27C4, 0x27C8];

    internal static string FormatTargetableEnemies(IReadOnlyList<string> entries)
        => "{\"type\":\"TargetableEnemies\",\"TargetableEnemyList\":[" + string.Join(",", entries) + "]}";

    internal static string? FormatTargetableEnemy(byte[] actor)
    {
        // CharacterData begins at 0x1A0. Its Flags byte carries hostility and combat independently.
        if (!BitConverter.IsLittleEndian || actor.Length != FfxivCombatantMemory.SnapshotSize
            || actor[0x90] != 2 || (actor[0x1D4] & 1) == 0
            || BitConverter.ToInt32(actor, 0x118) != 0 || actor[0x98] is not (190 or 191))
        {
            return null;
        }
        uint id = BitConverter.ToUInt32(actor, 0x78);
        if (id is 0 or 0xE0000000)
        {
            return null;
        }
        int hp = BitConverter.ToInt32(actor, 0x1AC);
        // The pinned producer copies CurrentHP into MaxHP. Keep that wire behavior for this event.
        return FormattableString.Invariant($"{{\"ID\":{id},\"Name\":{FfxivAggroSnapshot.Name(actor)},\"CurrentHP\":{hp},\"MaxHP\":{hp},\"IsEngaged\":{FfxivAggroSnapshot.Boolean((actor[0x1D4] & 2) != 0)},\"EffectiveDistance\":{actor[0x96]}}}");
    }

    internal static string? FormatEvent((uint? Current, uint? Focus, uint? Hover) targets, uint localId,
        IReadOnlyDictionary<uint, byte[]> actors, (uint Actor, uint Enmity)[]? entries)
    {
        if (!FfxivAggroSnapshot.TryFindActor(actors, localId, out byte[] local))
        {
            return null;
        }
        string Actor(uint? id, bool distance) => id is uint value && FfxivAggroSnapshot.TryFindActor(actors, value, out byte[] actor)
            ? FormatActor(actor, local, distance) ?? "null" : "null";
        uint? targetOfTarget = null;
        string? enmity = null;
        if (targets.Current is uint target && FfxivAggroSnapshot.TryFindActor(actors, target, out byte[] current))
        {
            byte type = current[0x90];
            uint linked = BitConverter.ToUInt32(current, type == 1 ? 0xDD0 : 0x2308);
            if (linked is not (0 or 0xE0000000))
            {
                targetOfTarget = linked;
            }
            if (type == 2 && entries is not null)
            {
                enmity = FormatEntries(entries, actors, localId);
            }
        }
        return $"{{\"type\":\"EnmityTargetData\",\"Target\":{Actor(targets.Current, true)},\"Focus\":{Actor(targets.Focus, true)},\"Hover\":{Actor(targets.Hover, true)},\"TargetOfTarget\":{Actor(targetOfTarget, true)},\"Entries\":{enmity ?? "null"}}}";
    }

    private static string FormatEntries((uint Actor, uint Enmity)[] entries, IReadOnlyDictionary<uint, byte[]> actors, uint localId)
    {
        List<string> results = new(entries.Length);
        uint highest = 0;
        foreach ((uint id, uint enmity) in entries)
        {
            highest = Math.Max(highest, enmity);
            int rate = highest == 0 ? 0 : (int)((double)enmity / highest * 100);
            // The table still supplies identity and enmity when the actor lookup misses.
            // Use the pinned producer's unknown metadata values for that entry.
            byte[]? actor = id != 0 && FfxivAggroSnapshot.TryFindActor(actors, id, out byte[] found)
                ? found : null;
            uint owner = actor is null ? 0 : BitConverter.ToUInt32(actor, 0x88);
            string name = actor is null ? "\"Unknown\"" : FfxivAggroSnapshot.Name(actor);
            byte job = actor is null ? (byte)0 : actor[0x1CA];
            results.Add(FormattableString.Invariant($"{{\"ID\":{id},\"OwnerID\":{(owner == 0xE0000000 ? 0 : owner)},\"Name\":{name},\"Enmity\":{enmity},\"isMe\":{FfxivAggroSnapshot.Boolean(id == localId)},\"HateRate\":{rate},\"Job\":{job}}}"));
        }
        return "[" + string.Join(",", results) + "]";
    }

    internal static string? FormatActor(byte[] actor, byte[] local, bool includeDistance)
    {
        if (!BitConverter.IsLittleEndian || actor.Length != FfxivCombatantMemory.SnapshotSize
            || local.Length != FfxivCombatantMemory.SnapshotSize)
        {
            return null;
        }
        uint id = BitConverter.ToUInt32(actor, 0x78);
        uint localId = BitConverter.ToUInt32(local, 0x78);
        if (id is 0 or 0xE0000000 || FfxivCombatantMemory.ReadEffects(actor, localId) is not { } effects)
        {
            return null;
        }
        foreach (int offset in FloatOffsets)
        {
            if (!IsFinite(BitConverter.ToSingle(actor, offset)))
            {
                return null;
            }
        }
        string distance = "null";
        string effective = "null";
        float radius = BitConverter.ToSingle(actor, 0xD0);
        if (includeDistance)
        {
            double x = (double)BitConverter.ToSingle(actor, 0xB0) - BitConverter.ToSingle(local, 0xB0);
            double y = (double)BitConverter.ToSingle(actor, 0xB4) - BitConverter.ToSingle(local, 0xB4);
            double z = (double)BitConverter.ToSingle(actor, 0xB8) - BitConverter.ToSingle(local, 0xB8);
            double length = Math.Sqrt(x * x + y * y + z * z);
            if (!double.IsNaN(length) && !double.IsInfinity(length))
            {
                distance = FormattableString.Invariant($"\"{length:0.00}\"");
                effective = FormattableString.Invariant($"\"{(radius == 0 ? local[0x96] : length - radius):0.00}\"");
            }
        }
        byte type = actor[0x90];
        byte status = actor[0x98];
        int model = BitConverter.ToInt32(actor, 0x118);
        uint owner = BitConverter.ToUInt32(actor, 0x88);
        uint pcTarget = BitConverter.ToUInt32(actor, 0xDD0);
        uint npcTarget = BitConverter.ToUInt32(actor, 0x2308);
        int hp = type is 1 or 2 ? BitConverter.ToInt32(actor, 0x1AC) : 0;
        int maxHp = type is 1 or 2 ? BitConverter.ToInt32(actor, 0x1B0) : 0;
        StringBuilder json = new();
        void Append(FormattableString value) => json.Append(value.ToString(CultureInfo.InvariantCulture));
        // The pinned 7.5 producer leaves monster type and aggression at their protocol defaults.
        Append($"{{\"ID\":{id},\"OwnerID\":{(owner == 0xE0000000 ? 0 : owner)},\"Type\":{type},\"MonsterType\":0,\"Status\":{status},\"ModelStatus\":{model},\"AggressionStatus\":0,");
        Append($"\"TargetID\":{(type == 1 ? pcTarget : npcTarget)},\"IsTargetable\":{FfxivAggroSnapshot.Boolean(model == 0 && status is 190 or 191)},\"Job\":{actor[0x1CA]},\"Name\":{FfxivAggroSnapshot.Name(actor)},\"CurrentHP\":{hp},\"MaxHP\":{maxHp},");
        // Game Y is elevation, which ACT exposes as Z.
        Append($"\"PosX\":{BitConverter.ToSingle(actor, 0xB0):R},\"PosY\":{BitConverter.ToSingle(actor, 0xB8):R},\"PosZ\":{BitConverter.ToSingle(actor, 0xB4):R},\"Heading\":{BitConverter.ToSingle(actor, 0xC0):R},\"Radius\":{radius:R},");
        Append($"\"Distance\":{distance},\"EffectiveDistance\":{effective},\"Effects\":{FfxivAggroSnapshot.FormatEffects(effects)},\"BNpcID\":{BitConverter.ToUInt32(actor, 0x84)},\"BNpcNameID\":{BitConverter.ToUInt32(actor, 0x2338)},");
        Append($"\"CurrentMP\":{BitConverter.ToInt32(actor, 0x1B4)},\"MaxMP\":{BitConverter.ToInt32(actor, 0x1B8)},\"Level\":{actor[0x1CB]},\"WorldID\":{BitConverter.ToUInt16(actor, 0x2362)},\"CurrentWorldID\":{BitConverter.ToUInt16(actor, 0x2360)},");
        Append($"\"NPCTargetID\":{npcTarget},\"CurrentGP\":{BitConverter.ToUInt16(actor, 0x1BC)},\"MaxGP\":{BitConverter.ToUInt16(actor, 0x1BE)},\"CurrentCP\":{BitConverter.ToUInt16(actor, 0x1C0)},\"MaxCP\":{BitConverter.ToUInt16(actor, 0x1C2)},\"PCTargetID\":{pcTarget},");
        Append($"\"IsCasting1\":{actor[0x2790] & 1},\"IsCasting2\":{actor[0x2791]},\"CastBuffID\":{BitConverter.ToUInt32(actor, 0x2794)},\"CastTargetID\":{BitConverter.ToUInt32(actor, 0x27A0)},");
        Append($"\"CastGroundTargetX\":{BitConverter.ToSingle(actor, 0x27B0):R},\"CastGroundTargetY\":{BitConverter.ToSingle(actor, 0x27B8):R},\"CastGroundTargetZ\":{BitConverter.ToSingle(actor, 0x27B4):R},");
        Append($"\"CastDurationCurrent\":{BitConverter.ToSingle(actor, 0x27C4):R},\"CastDurationMax\":{BitConverter.ToSingle(actor, 0x27C8):R},\"TransformationId\":{BitConverter.ToInt16(actor, 0x1C4)},\"WeaponId\":{actor[0xCF0]}}}");
        return json.ToString();
    }

    private static bool IsFinite(float value) => !float.IsNaN(value) && !float.IsInfinity(value);
}
