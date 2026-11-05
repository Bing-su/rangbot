using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;

namespace Rangbot.Host;

internal static class FfxivPartyMemory
{
    internal const int SnapshotSize = 0x10000;
    private const int MainGroup = 0x20;
    private const int SecondaryGroup = 0x8010;
    private const int AllianceMembers = 0x2480;
    private const int MemberSize = 0x490;
    private static readonly string[] Alliances = ["AllianceA", "AllianceB", "AllianceC", "AllianceD", "AllianceE", "AllianceF"];

    [DataContract]
    private sealed class PartyMember
    {
        [DataMember(Name = "id")] internal string Id { get; set; } = "";
        [DataMember(Name = "name")] internal string Name { get; set; } = "";
        [DataMember(Name = "worldId")] internal ushort WorldId { get; set; }
        [DataMember(Name = "job")] internal byte Job { get; set; }
        [DataMember(Name = "level")] internal byte Level { get; set; }
        [DataMember(Name = "inParty")] internal bool InParty { get; set; }
        [DataMember(Name = "contentId")] internal long ContentId { get; set; }
        [DataMember(Name = "flags")] internal byte Flags { get; set; }
        [DataMember(Name = "objectId")] internal uint ObjectId { get; set; }
        [DataMember(Name = "territoryType")] internal ushort TerritoryType { get; set; }
        [DataMember(Name = "partyType")] internal string PartyType { get; set; } = "";
    }

    [DataContract]
    private sealed class PartyInfo
    {
        [DataMember(Name = "allianceFlags")] internal byte AllianceFlags { get; set; }
        [DataMember(Name = "memberCount")] internal byte MemberCount { get; set; }
        [DataMember(Name = "partyId")] internal long PartyId { get; set; }
        [DataMember(Name = "partyId_2")] internal long SecondaryPartyId { get; set; }
        [DataMember(Name = "partyLeaderIndex")] internal uint LeaderIndex { get; set; }
        [DataMember(Name = "currentPartyFlags")] internal uint PartyFlags { get; set; }
    }

    [DataContract]
    private sealed class PartyChanged
    {
        [DataMember(Name = "type")] internal string Type { get; set; } = "PartyChanged";
        [DataMember(Name = "party")] internal List<PartyMember> Party { get; set; } = new();
        [DataMember(Name = "partyInfo")] internal PartyInfo Info { get; set; } = new();
    }

    internal static string? Read(ulong address, Func<ulong, byte[], bool> read)
    {
        if (address == 0 || address > long.MaxValue - SnapshotSize)
        {
            return null;
        }
        byte[] snapshot = new byte[SnapshotSize];
        if (!read(address, snapshot) || Read(snapshot) is not string party)
        {
            return null;
        }
        // Confirm only published fields: unrelated HP or position changes must not hide a stable roster.
        return read(address, snapshot) && Read(snapshot) == party ? party : null;
    }

    internal static string? Read(byte[] snapshot)
    {
        if (!BitConverter.IsLittleEndian || snapshot.Length != SnapshotSize)
        {
            return null;
        }
        PartyInfo info = new()
        {
            PartyFlags = BitConverter.ToUInt32(snapshot, MainGroup + 0x7FC0),
            PartyId = BitConverter.ToInt64(snapshot, MainGroup + 0x7FC8),
            SecondaryPartyId = BitConverter.ToInt64(snapshot, MainGroup + 0x7FD0),
            LeaderIndex = BitConverter.ToUInt32(snapshot, MainGroup + 0x7FD8),
            MemberCount = snapshot[MainGroup + 0x7FDC],
            AllianceFlags = snapshot[MainGroup + 0x7FE1],
        };
        if (info.MemberCount > 8)
        {
            return null;
        }
        PartyChanged result = new() { Info = info };
        if ((info.AllianceFlags & 1) == 0)
        {
            ReadMembers(snapshot, MainGroup, info.MemberCount, info.MemberCount <= 1 ? "Solo" : "Party", true, result.Party);
        }
        else
        {
            int own = (info.PartyFlags & 0x10101) switch { 0x100 => 0, 1 => 1, 0x10000 => 2, _ => -1 };
            if (own < 0)
            {
                // A missing or ambiguous alliance identity cannot label other members.
                return null;
            }
            ReadMembers(snapshot, MainGroup, info.MemberCount, Alliances[own], true, result.Party);
            int[] otherGroups =
            [
                MainGroup + AllianceMembers, MainGroup + AllianceMembers + 8 * MemberSize,
                SecondaryGroup, SecondaryGroup + AllianceMembers, SecondaryGroup + AllianceMembers + 8 * MemberSize,
            ];
            int group = 0;
            for (int index = 0; index < Alliances.Length; index++)
            {
                if (index != own)
                {
                    ReadMembers(snapshot, otherGroups[group++], 8, Alliances[index], false, result.Party);
                }
            }
        }
        using MemoryStream stream = new();
        new DataContractJsonSerializer(typeof(PartyChanged)).WriteObject(stream, result);
        return Encoding.UTF8.GetString(stream.ToArray());
    }

    private static void ReadMembers(byte[] bytes, int start, int count, string partyType, bool inParty, List<PartyMember> output)
    {
        for (int index = 0; index < count; index++)
        {
            int offset = start + index * MemberSize;
            byte flags = bytes[offset + 0x484];
            if ((flags & 1) == 0)
            {
                continue;
            }
            uint id = BitConverter.ToUInt32(bytes, offset + 0x400);
            int nameStart = offset + 0x41C;
            int nameEnd = Array.IndexOf(bytes, (byte)0, nameStart, 64);
            output.Add(new PartyMember
            {
                Id = id.ToString("X", CultureInfo.InvariantCulture),
                Name = Encoding.UTF8.GetString(bytes, nameStart, nameEnd < 0 ? 64 : nameEnd - nameStart),
                WorldId = BitConverter.ToUInt16(bytes, offset + 0x41A),
                Job = bytes[offset + 0x469],
                Level = bytes[offset + 0x46A],
                InParty = inParty,
                ContentId = BitConverter.ToInt64(bytes, offset + 0x3F8),
                Flags = flags,
                ObjectId = id,
                TerritoryType = BitConverter.ToUInt16(bytes, offset + 0x418),
                PartyType = partyType,
            });
        }
    }
}
