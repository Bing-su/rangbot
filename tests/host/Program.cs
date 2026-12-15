using System.Diagnostics;
using System.Globalization;
using System.Text.Json;
using System.Text.Json.Nodes;
using Rangbot.Host;

namespace Rangbot.HostChecks;

internal static class Program
{
    private static void Main(string[] args)
    {
        if (args is ["--client-memory", string client])
        {
            ClientMemoryChecks.Check(client);
            return;
        }
        if (args is ["--replay-fixtures"])
        {
            WriteReplayFixtures();
            return;
        }
        CheckSimpleChatPatterns();
        CheckInputNotifications();
        CheckOverflowAndRecovery();
        CheckClockFailure();
        CheckOversizedLine();
        CheckControlInputs();
        CheckPositionQueryInput();
        CheckPositionQueryBatches();
        CheckInitialZone();
        CheckPlayerSnapshot();
        CheckSharedMemoryLayout();
        CheckCombatFlagSignature();
        CheckCombatCodeSection();
        CheckContentFinderReferences();
        CheckContentFinderRecord();
        CheckGaugeMemoryLayout();
        CheckCombatantTable();
        CheckCombatantMemoryFields();
        CheckCombatantTableRead();
        CheckCombatantChanges();
        CheckCombatantJobChanges();
        CheckPartyMemory();
        CheckEnmityHud();
        CheckEnmityTables();
        CheckTargetMemory();
        CheckCombatantEffects();
        CheckAggroSnapshot();
        CheckTargetSnapshot();
        CheckTargetableEnemy();
        CheckTargetSnapshotDelivery();
        CheckJobGaugeInput();
        CheckCombatDataInput();
        CheckCombatTransitions();
        CheckGameVersion();
        CheckProcessSubscription();
        CheckEditableOpcodeProfiles();
        CheckPacketReadBounds();
        CheckPacketProducer();
        CheckSingleMapEffect();
        CheckActorControlPacket();
        CheckActorControlSelfPacket();
        CheckFatePackets();
        CheckActorCastPacket();
        CheckAbilityPackets();
        CheckNpcSpawnPacket();
        CheckPacketCapture();
        CheckSelectedPacketCapture();
        CheckPacketCaptureLifecycle();
        CheckCountdownAndRsvPackets();
        CheckProximity();
        CheckWireFormat();
        CheckOverlayInput();
        CheckImportedLog();
        CheckOverlayInputBounds();
        CheckLargeAggroInput();
        CheckBroadcastInput();
        CheckLogShapes();
        CheckCallbackLineSelection();
        CheckChatFilters();
        CheckInputStarted();
        CheckSpikeCounts();
        CheckSurfaceDescriptors();
        CheckOverlayPositions();
        CheckOverlayScale();
        CheckConcurrentOrdering();
        Console.WriteLine("Input buffer checks passed.");
    }

    private static void WriteReplayFixtures()
    {
        InputBuffer targetable = new("memory", 4, 4096, () => 0);
        Require(targetable.AddOverlayEvent(false, CheckTargetableEnemy()), "queue the native snapshot");

        byte[] mapEffect = ServerPacket(187, 24);
        mapEffect[32] = 1;
        mapEffect[34] = 1;
        mapEffect[42] = 3;
        mapEffect[50] = 4;

        InputBuffer combatantPosition = new("combatant-position", 4, 4096, () => 0);
        combatantPosition.AddZoneSnapshot("123");
        Require(combatantPosition.AddCombatants(new DateTime(2026, 11, 3, 12, 0, 0), true,
            new Dictionary<uint, Dictionary<string, string>>
            {
                [0x40000001] = new() { ["PosX"] = "0.0000", ["PosY"] = "-2.0000", ["PosZ"] = "3.0000", ["Heading"] = "0.0000" },
            }), "queue the first complete combatant position");

        // Keep the original host wire records inside the fixture envelope.
        Console.WriteLine(JsonSerializer.Serialize(new
        {
            mapEffect = new FfxivPacketLogs("2026.11.25.0000.0000", null, "Global").Decode(0, mapEffect).Single(),
            singleMapEffect = CheckSingleMapEffect(),
            targetable = targetable.Drain().Single().ToJson(),
            targetSnapshots = CheckTargetSnapshotDelivery().Select(snapshot => snapshot.ToJson()).ToArray(),
            combatState = CheckCombatTransitions().Select(transition => transition.ToJson()).ToArray(),
            combatantPosition = combatantPosition.Drain().Select(entry => entry.ToJson()).ToArray(),
            packetCapture = CheckPacketCapture(),
        }));
    }

    private static void CheckSharedMemoryLayout()
    {
        const string hotfixBuild = "2026.11.25.0000.0000";
        const string previousBuild = "2026.11.03.0000.0000";
        foreach (string region in new[] { "Global", "Korean", "Chinese", "TC" })
        {
            Require(FfxivMemoryLayout.SupportsSharedLayout(hotfixBuild, region) == (region is "Global" or "Korean")
                && FfxivMemoryLayout.SupportsSharedLayout(previousBuild, region) == (region == "Chinese")
                && !FfxivMemoryLayout.SupportsSharedLayout("2026.10.16.0000.0000", region)
                && !FfxivMemoryLayout.SupportsSharedLayout("2099.01.01.0000.0000", region),
                "use the shared memory layout only for the verified build and region pairs");
        }
        Require(!FfxivMemoryLayout.SupportsSharedLayout(hotfixBuild, null)
            && !FfxivMemoryLayout.SupportsSharedLayout(hotfixBuild, "ko")
            && !FfxivMemoryLayout.SupportsSharedLayout(null, "Global"),
            "unknown build or region and log locales cannot authorize shared memory fields");
    }

    private static void CheckCombatFlagSignature()
    {
        byte[] signature = Convert.FromHexString("7401803D00000000007402488B03488BCBFF50");
        byte[] code = new byte[64];
        BitConverter.GetBytes(-32).CopyTo(signature, 4);
        signature.CopyTo(code, 10);
        Require(FfxivMemoryLayout.FindFlag(code, 100, 256) == 87,
            "resolve the signed displacement relative to the end of CMP");
        Require(FfxivMemoryLayout.FindFlag(code, 0, 64) is null,
            "reject a reference outside the executable image");
        signature.CopyTo(code, 40);
        Require(FfxivMemoryLayout.FindFlag(code, 100, 256) is null,
            "reject ambiguous signatures instead of selecting the first match");
        Require(FfxivMemoryLayout.FindFlag(signature[..^1], 100, 256) is null,
            "truncated instructions cannot establish a flag address");
        byte[] combined = new byte[128];
        signature.CopyTo(combined, 10);
        byte[] gauge = Convert.FromHexString("488D0D00000000E800000000B800000000663BF0");
        gauge.CopyTo(combined, 80);
        Require(FfxivMemoryLayout.FindFlag(combined, 100, 512) == 87
            && FfxivMemoryLayout.FindGaugeManager(combined, 100, 512) == 187,
            "resolve combat state and gauge references independently");
        signature.CopyTo(combined, 40);
        Require(FfxivMemoryLayout.FindFlag(combined, 100, 512) is null
            && FfxivMemoryLayout.FindGaugeManager(combined, 100, 512) == 187,
            "an ambiguous combat signature must not disable the gauge reference");
        combined[40] = 0;
        combined[80] = 0;
        Require(FfxivMemoryLayout.FindFlag(combined, 100, 512) == 87
            && FfxivMemoryLayout.FindGaugeManager(combined, 100, 512) is null,
            "a missing gauge signature must not disable combat state");
    }

    private static void CheckCombatCodeSection()
    {
        byte[] header = new byte[512];
        BitConverter.GetBytes((ushort)0x5A4D).CopyTo(header, 0);
        BitConverter.GetBytes(64).CopyTo(header, 0x3C);
        BitConverter.GetBytes(0x4550u).CopyTo(header, 64);
        BitConverter.GetBytes((ushort)0x8664).CopyTo(header, 68);
        BitConverter.GetBytes((ushort)1).CopyTo(header, 70);
        BitConverter.GetBytes((ushort)112).CopyTo(header, 84);
        const int section = 200;
        ".text"u8.CopyTo(header.AsSpan(section));
        BitConverter.GetBytes(512).CopyTo(header, section + 8);
        BitConverter.GetBytes(4096).CopyTo(header, section + 12);
        BitConverter.GetBytes(0x20000000u).CopyTo(header, section + 36);
        Require(FfxivMemoryLayout.FindTextSection(header, 8192) == (4096, 512),
            "scan only the executable virtual section");
        Require(FfxivMemoryLayout.FindTextSection(header, 4097) is null
            && FfxivMemoryLayout.FindTextSection(header[..230], 8192) is null,
            "reject truncated section tables and virtual ranges outside the image");
        header[section + 39] = 0;
        Require(FfxivMemoryLayout.FindTextSection(header, 8192) is null,
            "data sections cannot supply an instruction signature");
    }

    private static void CheckContentFinderReferences()
    {
        byte[] code = new byte[128];
        byte[] settings = Convert.FromHexString("488D0D00000000E800000000488BF84885C00F8400000000488B4B004889AC24");
        byte[] flag = Convert.FromHexString("803D00000000007400E800000000488BC8");
        BitConverter.GetBytes(200).CopyTo(settings, 3);
        BitConverter.GetBytes(-30).CopyTo(flag, 2);
        settings.CopyTo(code, 10);
        flag.CopyTo(code, 50);
        Require(FfxivMemoryLayout.FindContentFinder(code, 100, 512) == (127, 485),
            "resolve both instructions and apply the offset to the five setting bytes");
        Require(FfxivMemoryLayout.FindContentFinder(code, 100, 489) is null,
            "reject a settings window extending past the mapped image");
        flag.CopyTo(code, 90);
        Require(FfxivMemoryLayout.FindContentFinder(code, 100, 512) is null,
            "do not pair settings with an ambiguous scope flag");
    }

    private static void CheckContentFinderRecord()
    {
        DateTimeOffset time = new(2026, 11, 3, 12, 0, 0, TimeSpan.FromHours(9));
        Require(FfxivMemoryLayout.FormatContentFinder(time, "86", "Middle La Noscea", true, [1, 2, 3, 4, 5])
            == "[12:00:00.000] 265 109:0086:Middle La Noscea:True:1:2:4:5:3",
            "translate memory order to numbered log field order");
        Require(FfxivMemoryLayout.FormatContentFinder(time, "86", "Middle La Noscea", false, [])
            == "[12:00:00.000] 265 109:0086:Middle La Noscea:False:0:0:0:0:0",
            "emit the producer defaults only when the scope flag is known false");
        Require(FfxivMemoryLayout.FormatContentFinder(time, "86", "Zone: Subarea", true, [1, 2, 3, 4, 5])
            == "265|2026-11-03T12:00:00.0000000+09:00|0086|Zone: Subarea|True|1|2|4|5|3|0",
            "preserve a colon in the territory name and all settings using the network form");
        Require(FfxivMemoryLayout.FormatContentFinder(time, "86", "Zone: Subarea", false, [])
            == "265|2026-11-03T12:00:00.0000000+09:00|0086|Zone: Subarea|False|0|0|0|0|0|0",
            "preserve all five outside-content defaults in the network form");
        Require(FfxivMemoryLayout.FormatContentFinder(time, "0", "Unknown", false, []) is null
            && FfxivMemoryLayout.FormatContentFinder(time, "86", "Bad:Delimiter|", false, []) is null
            && FfxivMemoryLayout.FormatContentFinder(time, "86", "Middle La Noscea", true, [1]) is null,
            "skip incomplete snapshots and names that neither record format can represent");
    }

    private static void CheckGaugeMemoryLayout()
    {
        byte[] signature = Convert.FromHexString("488D0D00000000E800000000B800000000663BF0");
        BitConverter.GetBytes(100).CopyTo(signature, 3);
        Require(FfxivMemoryLayout.FindGaugeManager(signature, 40, 243) == 147
            && FfxivMemoryLayout.FindGaugeManager(signature, 40, 242) is null,
            "resolve only a complete gauge manager inside the mapped image");
        byte[] manager = new byte[FfxivMemoryLayout.GaugeManagerSize];
        BitConverter.GetBytes(0x1008ul).CopyTo(manager, 0);
        BitConverter.GetBytes(0x2000ul).CopyTo(manager, 8);
        manager[0x58] = 32;
        manager[0x10] = 0xAB;
        manager[0x19] = 0xCD;
        Require(FfxivMemoryLayout.ReadGaugeSnapshot(manager, 0x1000) is (32, byte[] rawData)
            && rawData.Length == 10 && rawData[0] == 0xAB && rawData[9] == 0xCD,
            "retain the final Dark Knight field without exposing either native pointer");
        Require(FfxivMemoryLayout.ReadGaugeSnapshot(manager, 0x1008) is null,
            "reject an active gauge pointing outside the manager union");
        manager[0x58] = 26;
        Require(FfxivMemoryLayout.ReadGaugeSnapshot(manager, 0x1000) is null,
            "do not assign gauge data to a job absent from the pinned declarations");
    }

    private static void CheckCombatantTable()
    {
        byte[] signature = Convert.FromHexString("488B5720B8000000E0483BD00F8400000000488D0D00000000");
        BitConverter.GetBytes(103).CopyTo(signature, 21);
        int size = FfxivMemoryLayout.CombatantTableSize;
        Require(FfxivMemoryLayout.FindCombatantTable(signature, 100, 228 + size) == 228
            && FfxivMemoryLayout.FindCombatantTable(signature, 100, 227 + size) is null,
            "the full 629-slot table must lie within the mapped executable");
        byte[] table = new byte[size];
        BitConverter.GetBytes(0x1000ul).CopyTo(table, 0);
        BitConverter.GetBytes(0x2000ul).CopyTo(table, size - 8);
        ulong[]? addresses = FfxivMemoryLayout.ReadCombatantPointers(table);
        Require(addresses is { Length: 629 } && addresses[0] == 0x1000 && addresses[1] == 0 && addresses[628] == 0x2000,
            "retain the local slot and gaps in the observed table");
        table[8] = 3;
        Require(FfxivMemoryLayout.ReadCombatantPointers(table) is null
            && FfxivMemoryLayout.ReadCombatantPointers(table[..^1]) is null,
            "reject malformed or partial pointer tables as a whole");
    }

    private static void CheckCombatantMemoryFields()
    {
        byte[] bytes = new byte[FfxivCombatantMemory.SnapshotSize];
        Require(FfxivCombatantMemory.TryRead(bytes, out (uint Id, Dictionary<string, string> Fields)? actor) && actor is null
            && !FfxivCombatantMemory.TryRead(bytes[..^1], out _),
            "distinguish an empty slot from a failed or partial actor read");
        BitConverter.GetBytes(0x40000001u).CopyTo(bytes, 0x78);
        BitConverter.GetBytes(0xE0000000u).CopyTo(bytes, 0x88);
        BitConverter.GetBytes(0xABCDu).CopyTo(bytes, 0x84);
        BitConverter.GetBytes(2.5f).CopyTo(bytes, 0xB4);
        BitConverter.GetBytes(-3.25f).CopyTo(bytes, 0xB8);
        BitConverter.GetBytes(float.NaN).CopyTo(bytes, 0xC0);
        BitConverter.GetBytes(50_000).CopyTo(bytes, 0x1B0);
        bytes[0x90] = 2;
        bytes[0x2790] = 0x81;
        "보스"u8.CopyTo(bytes.AsSpan(0x30));
        Require(FfxivCombatantMemory.TryRead(bytes, out actor) && actor is (0x40000001, Dictionary<string, string> fields)
            && fields["Name"] == "보스" && fields["BNpcID"] == "ABCD" && fields["OwnerID"] == "0"
            && fields["PosY"] == "-3.2500" && fields["PosZ"] == "2.5000"
            && fields["MaxHP"] == "50000" && fields["IsCasting1"] == "1" && !fields.ContainsKey("Heading"),
            "decode IDs, ACT axes, flags and valid fields without fabricating an invalid heading");
        bytes[0x90] = 3;
        Require(FfxivCombatantMemory.TryRead(bytes, out actor) && actor is (_, Dictionary<string, string> npc)
            && !npc.ContainsKey("MaxHP"), "non-combat objects do not expose HP");
    }

    private static void CheckCombatantTableRead()
    {
        byte[] table = new byte[FfxivMemoryLayout.CombatantTableSize];
        BitConverter.GetBytes(0x2000ul).CopyTo(table, 0);
        BitConverter.GetBytes(0x3000ul).CopyTo(table, 8);
        byte[] self = new byte[FfxivCombatantMemory.SnapshotSize];
        BitConverter.GetBytes(0x10000001u).CopyTo(self, 0x78);
        self[0x90] = 1;
        byte[] enemy = new byte[FfxivCombatantMemory.SnapshotSize];
        BitConverter.GetBytes(0x40000001u).CopyTo(enemy, 0x78);
        BitConverter.GetBytes(85).CopyTo(enemy, 0x1AC);
        BitConverter.GetBytes(100).CopyTo(enemy, 0x1B0);
        enemy[0x90] = 2;
        int tableReads = 0;
        bool unstable = false;
        bool failedRead = false;
        bool Read(ulong address, byte[] destination)
        {
            switch (address)
            {
                case 0x1000:
                    table.CopyTo(destination, 0);
                    if (++tableReads % 2 == 0 && unstable)
                    {
                        destination[8] = 0x08;
                    }
                    return true;
                case 0x2000:
                    self.CopyTo(destination, 0);
                    return true;
                case 0x3000:
                    enemy.CopyTo(destination, 0);
                    return !failedRead;
                default:
                    return false;
            }
        }
        Dictionary<uint, Dictionary<string, string>>? snapshot = FfxivCombatantMemory.ReadTable(0x1000, Read);
        InputBuffer buffer = new("combatants", 4, 4096, () => 0);
        DateTime time = new(2026, 11, 3, 12, 0, 0);
        Require(snapshot?.Count == 2 && snapshot[0x40000001]["CurrentHP"] == "85"
            && buffer.AddCombatants(time, true, snapshot), "capture HP only from a complete snapshot");
        IReadOnlyList<InputEvent> deltas = buffer.Drain();
        Require(deltas.Count == 2 && deltas.All(delta => delta.Line?.Contains(":CurrentHP:", StringComparison.Ordinal) == false),
            "the private sample must not add current HP to line 261");
        unstable = true;
        Require(FfxivCombatantMemory.ReadTable(0x1000, Read) is null, "a table changed during the read cannot establish membership");
        failedRead = true;
        Require(FfxivCombatantMemory.ReadTable(0x1000, Read) is null && buffer.AddCombatants(time, true, null)
            && buffer.Drain().Count == 0, "a failed actor read cannot publish removals");
    }

    private static void CheckCombatantChanges()
    {
        CombatantChanges tracker = new();
        DateTime time = new(2026, 11, 3, 12, 0, 0);
        Dictionary<uint, Dictionary<string, string>> snapshot = new()
        {
            [0x40000001] = new() { ["Name"] = "0", ["Type"] = "2", ["PosX"] = "0.0000", ["PosY"] = "0.0000", ["PosZ"] = "0.0000", ["Heading"] = "0.0000" },
        };
        Require(tracker.Observe(time, 0, true, snapshot).Single()
                == "[12:00:00.000] 261 105:Add:40000001:Heading:0.0000:Name:0:PosX:0.0000:PosY:0.0000:PosZ:0.0000:Type:2",
            "preserve measured zero coordinates and a numeric actor name on add");
        snapshot[0x40000001]["PosX"] = "6.0000";
        Require(tracker.Observe(time, 250, true, snapshot).Count == 0
            && tracker.Observe(time, 251, true, snapshot).Single()
                == "[12:00:00.000] 261 105:Change:40000001:Heading:0.0000:PosX:6.0000:PosY:0.0000:PosZ:0.0000",
            "emit the full position group after the movement threshold and delay");
        Require(tracker.Observe(time, 500, true, null).Count == 0
            && tracker.Observe(time, 600, true, snapshot).Count == 0,
            "an unavailable snapshot cannot remove actors or invalidate the last known baseline");
        snapshot.Clear();
        Require(tracker.Observe(time, 750, true, snapshot).Single() == "[12:00:00.000] 261 105:Remove:40000001",
            "only an available snapshot can prove removal");
        snapshot[0x40000001] = new()
        {
            ["PosX"] = "0.0000",
            ["PosZ"] = "0.0000",
            ["Heading"] = "0.0000",
        };
        tracker.Observe(time, 1000, true, snapshot);
        snapshot[0x40000001]["PosY"] = "0.0000";
        snapshot[0x40000001].Remove("PosX");
        snapshot[0x40000001]["BNpcNameID"] = "123";
        Require(tracker.Observe(time, 1001, true, snapshot).Count == 1,
            "report other changes during a partial position read");
        snapshot[0x40000001]["PosX"] = "0.0000";
        Require(tracker.Observe(time, 1002, true, snapshot).Single()
                == "[12:00:00.000] 261 105:Change:40000001:Heading:0.0000:PosX:0.0000:PosY:0.0000:PosZ:0.0000",
            "publish the full position when an omitted coordinate becomes available");
    }

    private static void CheckCombatantJobChanges()
    {
        CombatantChanges tracker = new();
        DateTime time = new(2026, 11, 7, 12, 0, 0);
        Dictionary<uint, Dictionary<string, string>> snapshot = new()
        {
            [0x10000001] = new() { ["Job"] = "23" },
        };
        tracker.Observe(time, 0, false, snapshot);
        snapshot[0x10000001]["Job"] = "24";
        Require(tracker.Observe(time, 1, false, snapshot).Single()
                == "[12:00:00.000] 261 105:Change:10000001:Job:24",
            "publish a job-only change immediately while out of combat");
        snapshot[0x10000001]["Job"] = "36";
        Require(tracker.Observe(time, 2, true, snapshot).Single()
                == "[12:00:00.000] 261 105:Change:10000001:Job:36"
                && tracker.Observe(time, 3, true, snapshot).Count == 0,
            "publish a job-only change in combat without refreshing unchanged evidence");
    }

    private static InputEvent[] CheckTargetSnapshotDelivery()
    {
        InputBuffer input = new("targets", 16, 4096, () => 0);
        Require(input.AddTargetSnapshots(null, null, null) && input.Drain().Count == 0,
            "an unreadable initial snapshot does not establish game input");
        string enemies = FfxivTargetSnapshot.FormatTargetableEnemies([]);
        string enmity = FfxivEnmityHud.FormatEvent("[]", "[]")!;
        Require(input.AddTargetSnapshots(enmity, null, enemies), "publish available and partial target snapshots");
        InputEvent[] available = input.Drain().ToArray();
        Require(available.Length == 3 && available[0].Payload == enmity && available[2].Payload == enemies,
            "retain empty lists and producer order");
        Require(input.AddTargetSnapshots(null, null, null), "withdraw all target snapshots after a failed read");
        InputEvent[] unavailable = input.Drain().ToArray();
        Require(unavailable.Length == 3
            && JsonNode.Parse(unavailable[0].Payload!)!["AggroList"] is null
            && JsonNode.Parse(unavailable[0].Payload!)!["EnmityHudList"] is null
            && JsonNode.Parse(unavailable[1].Payload!)!["Target"] is null
            && JsonNode.Parse(unavailable[2].Payload!)!["TargetableEnemyList"] is null,
            "unavailable lists must not become empty observations");
        Require(input.AddTargetSnapshots(null, null, null) && input.Drain().Count == 0,
            "repeated unavailable polls do not repeat withdrawals");
        Require(input.AddTargetSnapshots(enmity, null, enemies), "queue recovered snapshots");
        InputEvent[] recovered = input.Drain().ToArray();
        Require(recovered[2].Payload == enemies,
            "republish observations after source recovery");
        InputBuffer bounded = new("bounded-targets", 2, 4096, () => 0);
        Require(!bounded.AddTargetSnapshots(enmity, null, enemies)
            && bounded.Drain().Single().Kind == "sourceLost",
            "discard partial target delivery on overflow");
        return available.Concat(unavailable).Concat(recovered).ToArray();
    }

    private static void CheckPartyMemory()
    {
        byte[] snapshot = new byte[FfxivPartyMemory.SnapshotSize];
        const int group = 0x20;
        snapshot[group + 0x7FDC] = 1;
        snapshot[group + 0x7FE1] = 1;
        BitConverter.GetBytes(1u).CopyTo(snapshot, group + 0x7FC0);
        BitConverter.GetBytes(long.MaxValue).CopyTo(snapshot, group + 0x7FC8);
        BitConverter.GetBytes(long.MinValue).CopyTo(snapshot, group + 0x7FD0);
        const int allianceSlot = group + 0x2480;
        BitConverter.GetBytes(0x10000001u).CopyTo(snapshot, group + 0x400);
        BitConverter.GetBytes(0x10000002u).CopyTo(snapshot, allianceSlot + 0x400);
        "파티원"u8.CopyTo(snapshot.AsSpan(group + 0x41C));
        snapshot[group + 0x484] = 1;
        snapshot[allianceSlot + 0x484] = 1;
        string? json = FfxivPartyMemory.Read(snapshot);
        JsonNode? result = json is null ? null : JsonNode.Parse(json);
        Require(result?["type"]?.GetValue<string>() == "PartyChanged"
            && result["partyInfo"]?["partyId"]?.GetValue<long>() == long.MaxValue
            && result["partyInfo"]?["partyId_2"]?.GetValue<long>() == long.MinValue
            && result["party"] is JsonArray { Count: 2 } members
            && members[0]?["name"]?.GetValue<string>() == "파티원"
            && members[0]?["partyType"]?.GetValue<string>() == "AllianceB"
            && members[0]?["inParty"]?.GetValue<bool>() == true
            && members[1]?["partyType"]?.GetValue<string>() == "AllianceA"
            && members[1]?["inParty"]?.GetValue<bool>() == false,
            "preserve exact party IDs and distinguish the local alliance group");
        InputBuffer input = new("party", 4, 4096, () => 0);
        Require(input.AddParty(json) && input.AddParty(json) && input.Drain().Single().Payload == json
            && input.AddParty(null) && input.AddParty(null) && input.Drain().Single().Kind == "partyRosterUnavailable"
            && input.AddParty(json) && input.Drain().Single().Payload == json,
            "deduplicate identical party snapshots and republish after an unavailable read");
        input.ClearTerritorySnapshots();
        Require(input.AddParty(json) && input.Drain().Single().Payload == json,
            "republish the same party in a new territory");
        int reads = 0;
        bool Read(ulong address, byte[] output)
        {
            Require(address == 0x1000 && output.Length == snapshot.Length, "read the bounded party window");
            reads++;
            snapshot.CopyTo(output, 0);
            return true;
        }
        Require(FfxivPartyMemory.Read(0x1000, Read) == json && reads == 2,
            "confirm a stable roster before publishing it");
        reads = 0;
        bool ChangeLeader(ulong address, byte[] output)
        {
            Read(address, output);
            output[group + 0x7FD8] = (byte)reads;
            return true;
        }
        Require(FfxivPartyMemory.Read(0x1000, ChangeLeader) is null,
            "a party changing during the scan remains unavailable");
        reads = 0;
        bool ChangePosition(ulong address, byte[] output)
        {
            Read(address, output);
            output[group] = (byte)reads;
            return true;
        }
        Require(FfxivPartyMemory.Read(0x1000, ChangePosition) == json,
            "unpublished position changes do not suppress a stable roster");
        reads = 0;
        Require(FfxivPartyMemory.Read(0x1000, (address, output) => Read(address, output) && reads == 1) is null
            && FfxivPartyMemory.Read(ulong.MaxValue, Read) is null,
            "failed confirmation and invalid addresses cannot publish party data");
        snapshot[group + 0x7FC0] = 0;
        Require(FfxivPartyMemory.Read(snapshot) is null && FfxivPartyMemory.Read(snapshot[..^1]) is null,
            "reject unknown alliance membership and short snapshots");
    }

    private static void CheckEnmityHud()
    {
        byte[] signature = Convert.FromHexString("488B8F0000000048895C240048896C2400488B2D00000000");
        BitConverter.GetBytes(128).CopyTo(signature, 20);
        Require(FfxivMemoryLayout.FindEnmityHud(signature, 100, 260) == 252
            && FfxivMemoryLayout.FindEnmityHud(signature, 100, 259) is null, "validate the entire HUD root pointer");
        Dictionary<ulong, byte[]> memory = new()
        {
            [0x1000] = BitConverter.GetBytes(0x2000ul),
            [0x2030] = BitConverter.GetBytes(0x3000ul),
            [0x3058] = BitConverter.GetBytes(0x4000ul),
            [0x40A8] = BitConverter.GetBytes(0x5000ul),
            [0x5020] = BitConverter.GetBytes(0x6000ul),
            [0x6000] = new byte[208],
        };
        bool Read(ulong address, byte[] output)
        {
            if (!memory.TryGetValue(address, out byte[]? bytes) || bytes.Length != output.Length)
            {
                return false;
            }
            bytes.CopyTo(output, 0);
            return true;
        }
        byte[] hud = memory[0x6000];
        hud[4] = 1;
        hud[20] = 80;
        hud[24] = 101;
        hud[28] = 25;
        BitConverter.GetBytes(0x40000001u).CopyTo(hud, 32);
        string? json = FfxivEnmityHud.FormatEvent(null, FfxivEnmityHud.Read(0x1000, Read));
        JsonNode? payload = json is null ? null : JsonNode.Parse(json);
        Require(payload?["type"]?.GetValue<string>() == "EnmityAggroList" && payload["AggroList"] is null
            && payload["EnmityHudList"]?[0]?["HPPercent"]?.GetValue<int>() == 80
            && payload["EnmityHudList"]?[0]?["EnmityPercent"]?.GetValue<int>() == 0
            && payload["EnmityHudList"]?[0]?["CastPercent"]?.GetValue<int>() == 25,
            "preserve HUD fields and distinguish the unavailable separate aggro list");
        hud[4] = 9;
        Require(FfxivEnmityHud.Read(0x1000, Read) is null, "reject out-of-range entry counts");
        memory.Remove(0x5020);
        Require(FfxivEnmityHud.Read(0x1000, Read) is null, "do not turn a broken pointer chain into an empty HUD");
        string? aggroOnly = FfxivEnmityHud.FormatEvent("[]", null);
        Require(aggroOnly is not null && JsonNode.Parse(aggroOnly)?["AggroList"] is JsonArray { Count: 0 }
            && FfxivEnmityHud.FormatEvent(null, null) is null, "preserve a known empty aggro list without the HUD");
    }

    private static void CheckEnmityTables()
    {
        byte[] signature = Convert.FromHexString("83F9FF7412448B048E8BD3488D0D00000000");
        BitConverter.GetBytes(3000).CopyTo(signature, 14);
        Require(FfxivMemoryLayout.FindEnmityTables(signature, 100, 4096) == (782, 510)
            && FfxivMemoryLayout.FindEnmityTables(signature, 100, 3000) is null,
            "resolve both tables and bound the full windows");
        byte[] aggro = new byte[FfxivEnmityTables.AggroSize];
        aggro[0x8F8] = 2;
        BitConverter.GetBytes(0x40000001u).CopyTo(aggro, 0x38);
        BitConverter.GetBytes(85u).CopyTo(aggro, 0x3C);
        BitConverter.GetBytes(0x40000002u).CopyTo(aggro, 72 + 0x38);
        BitConverter.GetBytes(15u).CopyTo(aggro, 72 + 0x3C);
        Require(FfxivEnmityTables.ReadAggro(aggro) is [(0x40000001, 85), (0x40000002, 15)],
            "preserve aggro slot order and raw hate rates");
        byte[] enmity = new byte[FfxivEnmityTables.EnmitySize];
        enmity[0x100] = 1;
        BitConverter.GetBytes(0x10000001u).CopyTo(enmity, 0);
        BitConverter.GetBytes(uint.MaxValue).CopyTo(enmity, 4);
        Require(FfxivEnmityTables.ReadEnmity(enmity) is [(0x10000001, uint.MaxValue)],
            "retain unsigned enmity independently of the aggro representation");
        aggro[0x8F8] = 32;
        enmity[0x100] = 33;
        Require(FfxivEnmityTables.ReadAggro(aggro) is null && FfxivEnmityTables.ReadEnmity(enmity) is null
            && FfxivEnmityTables.ReadEnmity(enmity[..^1]) is null, "reject excessive counts and incomplete tables");
    }

    private static void CheckTargetMemory()
    {
        byte[] signature = Convert.FromHexString("E800000000483BC37400488D0D00000000");
        BitConverter.GetBytes(100).CopyTo(signature, 13);
        Require(FfxivMemoryLayout.FindTargetSystem(signature, 50, 423) == 167
            && FfxivMemoryLayout.FindTargetSystem(signature, 50, 422) is null,
            "bound all target pointers within the mapped module");
        byte[] pointers = new byte[80];
        BitConverter.GetBytes(0x2000ul).CopyTo(pointers, 0);
        BitConverter.GetBytes(0x3000ul).CopyTo(pointers, 72);
        int pointerReads = 0;
        bool targetChanged = false;
        bool Read(ulong address, byte[] output)
        {
            if (address == 0x10B0)
            {
                pointers.CopyTo(output, 0);
                if (++pointerReads % 2 == 0 && targetChanged)
                {
                    output[1] = 0x40;
                }
                return true;
            }
            if (address is 0x2078 or 0x3078)
            {
                BitConverter.GetBytes(address == 0x2078 ? 0x40000001u : 0x40000002u).CopyTo(output, 0);
                return true;
            }
            return false;
        }
        Require(FfxivTargetMemory.Read(0x1000, Read) == (0x40000001u, 0x40000002u, null),
            "retain current and focus actor identity and distinguish an empty hover slot");
        targetChanged = true;
        Require(FfxivTargetMemory.Read(0x1000, Read) is null && FfxivTargetMemory.Read(0x4000, Read) is null,
            "reject a changed target set or a failed pointer read");
    }

    private static void CheckCombatantEffects()
    {
        byte[] snapshot = new byte[FfxivCombatantMemory.SnapshotSize];
        const int start = 0x23B8;
        const uint local = 0x10000001;
        BitConverter.GetBytes((ushort)0xABCD).CopyTo(snapshot, start);
        BitConverter.GetBytes(ushort.MaxValue).CopyTo(snapshot, start + 2);
        BitConverter.GetBytes(12.5f).CopyTo(snapshot, start + 4);
        BitConverter.GetBytes(local).CopyTo(snapshot, start + 8);
        const int last = start + 59 * 16;
        BitConverter.GetBytes((ushort)0xBCDE).CopyTo(snapshot, last);
        BitConverter.GetBytes(0x10000002u).CopyTo(snapshot, last + 8);
        snapshot[0x90] = 1;
        Require(FfxivCombatantMemory.ReadEffects(snapshot, local) is [(0xABCD, ushort.MaxValue, 12.5f, local, true)],
            "player effects preserve unsigned stack, seconds and source identity");
        snapshot[0x90] = 2;
        Require(FfxivCombatantMemory.ReadEffects(snapshot, local) is [_, (0xBCDE, 0, 0, 0x10000002, false)],
            "a monster snapshot includes the full 60-slot window in order");
        BitConverter.GetBytes(float.PositiveInfinity).CopyTo(snapshot, last + 4);
        Require(FfxivCombatantMemory.ReadEffects(snapshot, local) is [_]
            && FfxivCombatantMemory.ReadEffects(snapshot, 0) is null,
            "reject nonfinite durations and leave ownership unavailable without a local actor");
    }

    private static void CheckAggroSnapshot()
    {
        const uint selfId = 0x10000001;
        const uint enemyId = 0x40000001;
        byte[] self = new byte[FfxivCombatantMemory.SnapshotSize];
        byte[] enemy = new byte[FfxivCombatantMemory.SnapshotSize];
        BitConverter.GetBytes(selfId).CopyTo(self, 0x78);
        BitConverter.GetBytes(enemyId).CopyTo(enemy, 0x78);
        BitConverter.GetBytes(selfId).CopyTo(enemy, 0x2308);
        BitConverter.GetBytes(50_000).CopyTo(enemy, 0x1B0);
        BitConverter.GetBytes(12_345).CopyTo(enemy, 0x1AC);
        "보스 \"A\""u8.CopyTo(enemy.AsSpan(0x30));
        enemy[0x90] = 2;
        enemy[0x98] = 191;
        Dictionary<uint, byte[]> actors = new() { [selfId] = self, [enemyId] = enemy };
        string? json = FfxivAggroSnapshot.Format([(enemyId, 85)], enemyId, selfId, actors);
        JsonNode? entry = json is null ? null : JsonNode.Parse(json)?[0];
        Require(entry?["Name"]?.GetValue<string>() == "보스 \"A\""
            && entry["HateRate"]?.GetValue<int>() == 85
            && entry["CurrentHP"]?.GetValue<int>() == 12_345 && entry["MaxHP"]?.GetValue<int>() == 50_000
            && entry["isCurrentTarget"]?.GetValue<bool>() == true && entry["IsTargetable"]?.GetValue<bool>() == true
            && entry["Target"]?["isMe"]?.GetValue<bool>() == true && entry["Effects"] is JsonArray { Count: 0 },
            "join the raw aggro entry to the target and the observed actor fields");
        const uint missingId = 0x40000002;
        BitConverter.GetBytes(missingId).CopyTo(enemy, 0x2308);
        string? partial = FfxivAggroSnapshot.Format([(missingId, 100), (enemyId, 85)], enemyId, selfId, actors);
        Require(partial is not null && JsonNode.Parse(partial) is JsonArray { Count: 1 } available
            && available[0]?["ID"]?.GetValue<uint>() == enemyId
            && available[0]?["HateRate"]?.GetValue<int>() == 85
            && available[0] is JsonObject enemyEntry && enemyEntry.ContainsKey("Target")
            && enemyEntry["Target"] is null,
            "omit unmatched enemies and keep matched enemies whose target metadata is unavailable");
        Require(FfxivAggroSnapshot.Format([(missingId, 100)], null, selfId, actors) == "[]"
            && FfxivAggroSnapshot.Format([], null, 0, actors) is null,
            "distinguish a readable list with no matching combatants from unavailable local identity");
    }

    private static void CheckTargetSnapshot()
    {
        byte[] self = new byte[FfxivCombatantMemory.SnapshotSize];
        byte[] target = new byte[FfxivCombatantMemory.SnapshotSize];
        BitConverter.GetBytes(0x10000001u).CopyTo(self, 0x78);
        BitConverter.GetBytes(0x40000001u).CopyTo(target, 0x78);
        BitConverter.GetBytes(0x10000001u).CopyTo(target, 0x2308);
        BitConverter.GetBytes(3f).CopyTo(target, 0xB4);
        BitConverter.GetBytes(4f).CopyTo(target, 0xB8);
        BitConverter.GetBytes(2f).CopyTo(target, 0xD0);
        BitConverter.GetBytes((short)-7).CopyTo(target, 0x1C4);
        target[0x90] = 2;
        target[0x98] = 191;
        target[0x2790] = 0x81;
        string? json = FfxivTargetSnapshot.FormatActor(target, self, true);
        JsonNode? actor = json is null ? null : JsonNode.Parse(json);
        Require(actor?["Distance"]?.GetValue<string>() == "5.00" && actor["EffectiveDistance"]?.GetValue<string>() == "3.00"
            && actor["PosY"]?.GetValue<float>() == 4f && actor["PosZ"]?.GetValue<float>() == 3f
            && actor["TargetID"]?.GetValue<uint>() == 0x10000001 && actor["IsTargetable"]?.GetValue<bool>() == true
            && actor["TransformationId"]?.GetValue<short>() == -7 && actor["IsCasting1"]?.GetValue<int>() == 1
            && actor["Effects"] is JsonArray { Count: 0 },
            "preserve ACT coordinates, distances, and pinned actor types");
        Dictionary<uint, byte[]> actors = new() { [0x10000001] = self, [0x40000001] = target };
        string? payload = FfxivTargetSnapshot.FormatEvent((0x40000001, null, null), 0x10000001, actors,
            [(0x10000001, 200), (0x40000002, 400), (0x40000001, 50)]);
        JsonNode? message = payload is null ? null : JsonNode.Parse(payload);
        Require(message?["type"]?.GetValue<string>() == "EnmityTargetData"
            && message["TargetOfTarget"]?["ID"]?.GetValue<uint>() == 0x10000001
            && message["Focus"] is null && message["Entries"]?[0]?["isMe"]?.GetValue<bool>() == true
            && message["Entries"]?[1]?["ID"]?.GetValue<uint>() == 0x40000002
            && message["Entries"]?[1]?["Enmity"]?.GetValue<uint>() == 400
            && message["Entries"]?[1]?["Name"]?.GetValue<string>() == "Unknown"
            && message["Entries"]?[1]?["Job"]?.GetValue<byte>() == 0
            && message["Entries"]?[1]?["OwnerID"]?.GetValue<uint>() == 0
            && message["Entries"]?[2]?["HateRate"]?.GetValue<int>() == 12,
            "retain native enmity and running maximum when actor metadata is unavailable");
        BitConverter.GetBytes(float.NaN).CopyTo(target, 0x27C8);
        Require(FfxivTargetSnapshot.FormatActor(target, self, false) is null,
            "a nonfinite native field cannot produce a valid target object");
    }

    private static string CheckTargetableEnemy()
    {
        byte[] enemy = new byte[FfxivCombatantMemory.SnapshotSize];
        "보스 \"A\""u8.CopyTo(enemy.AsSpan(0x30));
        BitConverter.GetBytes(0x40000001u).CopyTo(enemy, 0x78);
        BitConverter.GetBytes(500).CopyTo(enemy, 0x1AC);
        BitConverter.GetBytes(1000).CopyTo(enemy, 0x1B0);
        enemy[0x90] = 2;
        enemy[0x96] = 17;
        enemy[0x98] = 191;
        enemy[0x1D4] = 3;
        string engaged = FfxivTargetSnapshot.FormatTargetableEnemy(enemy)!;
        JsonNode? entry = JsonNode.Parse(engaged);
        Require(entry?["ID"]?.GetValue<uint>() == 0x40000001
            && entry["CurrentHP"]?.GetValue<int>() == 500 && entry["MaxHP"]?.GetValue<int>() == 500
            && entry["IsEngaged"]?.GetValue<bool>() == true && entry["EffectiveDistance"]?.GetValue<int>() == 17,
            "preserve the targetable-enemy payload, including the pinned producer's HP alias");
        enemy[0x1D4] = 1;
        BitConverter.GetBytes(0x40000002u).CopyTo(enemy, 0x78);
        string idle = FfxivTargetSnapshot.FormatTargetableEnemy(enemy)!;
        Require(JsonNode.Parse(idle)?["IsEngaged"]?.GetValue<bool>() == false,
            "hostile and engaged are independent flags");
        enemy[0x98] = 189;
        Require(FfxivTargetSnapshot.FormatTargetableEnemy(enemy) is null, "omit untargetable monsters");
        enemy[0x98] = 191;
        enemy[0x1D4] = 2;
        Require(FfxivTargetSnapshot.FormatTargetableEnemy(enemy) is null, "omit nonhostile monsters even during combat");
        return FfxivTargetSnapshot.FormatTargetableEnemies([engaged, idle]);
    }

    private static void CheckJobGaugeInput()
    {
        InputBuffer buffer = new("gauge", 4, 512, () => 0);
        byte[] bytes = [0, 1, 2, 3, 4, 5, 6, 7, 8, 255];
        Require(buffer.AddJobGauge((32, bytes)) && buffer.AddJobGauge((32, bytes)),
            "accept and deduplicate an unchanged memory observation");
        InputEvent first = buffer.Drain().Single();
        JsonNode? payload = JsonNode.Parse(first.Payload!);
        Require(first.Kind == "overlayEvent" && payload?["type"]?.GetValue<string>() == "JobGaugeChanged"
            && payload["Job"]?.GetValue<int>() == 32 && payload["RawData"]?[9]?.GetValue<int>() == 255
            && payload["GaugeLayout"]?.GetValue<string>() == "FFXIVClientStructs:b69073ae2d789527fc1b9a78aa7aa590e0f299dc",
            "publish numeric byte data with the exact layout identity");
        Require(buffer.AddJobGauge(null) && buffer.AddJobGauge(null)
            && buffer.Drain().Single().Kind == "jobGaugeUnavailable"
            && buffer.AddJobGauge((32, bytes)) && buffer.Drain().Single().Kind == "overlayEvent",
            "the next known gauge after an unavailable read is a fresh observation");
        buffer.AddZoneSnapshot("123");
        Require(buffer.AddJobGauge((32, bytes))
            && buffer.Drain() is [InputEvent { Kind: "zoneSnapshot" }, InputEvent restored]
            && restored.Payload == first.Payload,
            "republish the same gauge after the initial territory snapshot");
        Require(buffer.ObservePrimaryPlayer(0x10000001) && buffer.AddJobGauge((32, bytes))
            && buffer.Drain().Single().Payload == first.Payload,
            "republish the same gauge when player identity is established");
        Require(!buffer.ObservePrimaryPlayer(0x10000001) && buffer.AddJobGauge((32, bytes))
            && buffer.Drain().Count == 0,
            "a name update for the same player does not invalidate the gauge");
        Require(buffer.ObservePrimaryPlayer(0x10000002) && buffer.AddJobGauge((32, bytes))
            && buffer.Drain().Single().Payload == first.Payload,
            "republish the same gauge for a replacement player");
    }

    private static void CheckCombatDataInput()
    {
        InputBuffer buffer = new("combat-exports", 4, 512, () => 0);
        Dictionary<string, string?> encounter = new() { ["DURATION"] = "00:42", ["plugin export"] = null };
        Dictionary<string, Dictionary<string, string?>> combatants = new()
        {
            ["플레이어"] = new() { ["damage"] = "1,200", ["Last10DPS"] = "" },
        };
        Require(buffer.AddCombatData(true, encounter, combatants), "publish a complete ACT export envelope");
        InputEvent item = buffer.Drain().Single();
        JsonNode? payload = JsonNode.Parse(item.Payload!);
        Require(item.Kind == "overlayEvent" && payload?["type"]?.GetValue<string>() == "CombatData"
            && payload["isActive"]?.GetValue<string>() == "true"
            && payload["Encounter"] is JsonObject summary && summary.ContainsKey("plugin export") && summary["plugin export"] is null
            && payload["Combatant"]?["플레이어"]?["damage"]?.GetValue<string>() == "1,200"
            && payload["Combatant"]?["플레이어"]?["Last10DPS"]?.GetValue<string>() == "",
            "preserve dictionary keys, formatted numbers, nulls and empty export strings");
    }

    private static IReadOnlyList<InputEvent> CheckCombatTransitions()
    {
        InputBuffer buffer = new("combat", 8, 256, () => 0);
        DateTime time = new(2026, 11, 3, 12, 0, 0);
        Require(buffer.AddCombatState(time, true, null) && buffer.Drain().Count == 0,
            "ACT combat alone cannot supply the game flag");
        buffer.AddCombatState(time, true, false);
        buffer.AddCombatState(time, true, false);
        buffer.AddCombatState(time, true, true);
        buffer.AddCombatState(time, false, true);
        buffer.AddCombatState(time, false, null);
        buffer.AddCombatState(time, false, null);
        buffer.AddCombatState(time, false, true);
        string[] expected =
        [
            "[12:00:00.000] 260 104:1:0:1:1",
            "[12:00:00.000] 260 104:1:1:0:1",
            "[12:00:00.000] 260 104:0:1:1:0",
            "[12:00:00.000] 260 104:0:1:1:1",
        ];
        IReadOnlyList<InputEvent> transitions = buffer.Drain();
        Require(transitions.Select(entry => entry.Kind).SequenceEqual(
                ["log", "log", "log", "combatStateUnavailable", "log"]),
            "withdraw known combat flags once before recovery");
        Require(transitions.Where(entry => entry.Kind == "log").Select(entry => entry.Line).SequenceEqual(expected),
            "keep flags independent, suppress duplicates and reestablish both flags after an unavailable read");
        buffer.ClearTerritorySnapshots();
        Require(buffer.AddCombatState(time, false, true) && buffer.Drain().Single().Line == expected[^1],
            "republish unchanged combat flags in a new territory");
        buffer.AddSourceLost();
        Require(buffer.Drain().Single().Kind == "sourceLost", "report the broken combat stream");
        Require(!buffer.AddCombatState(time, false, true) && buffer.Drain().Count == 0,
            "a retired source cannot republish combat flags");
        InputBuffer replacement = new("combat-replacement", 8, 256, () => 0);
        Require(replacement.AddCombatState(time, false, true)
            && replacement.Drain().Single().Line == "[12:00:00.000] 260 104:0:1:1:1",
            "a fresh source must establish both combat flags");
        return transitions;
    }

    private interface IRepository
    {
        public System.Diagnostics.Process? GetCurrentFFXIVProcess();
        public uint GetCurrentTerritoryID();
        public string? GetGameVersion();
    }

    private delegate void ProcessChangedHandler(System.Diagnostics.Process? process);
    private delegate void NetworkReceivedHandler(string connection, long epoch, byte[] packet);

    private interface IProcessEvents
    {
        public event ProcessChangedHandler ProcessChanged;
        public event NetworkReceivedHandler NetworkReceived;
    }

    private sealed class ProcessEvents : IProcessEvents
    {
        public event ProcessChangedHandler? ProcessChanged;
        public event NetworkReceivedHandler? NetworkReceived;
        public void Raise() => ProcessChanged?.Invoke(null);
        public void Receive(byte[] packet) => NetworkReceived?.Invoke("game", 0, packet);
    }

    private sealed class ProcessPlugin(ProcessEvents events)
    {
        public IProcessEvents DataSubscription { get; } = events;
    }

    private static void CheckProcessSubscription()
    {
        ProcessEvents events = new();
        int calls = 0;
        FfxivSubscription subscription = FfxivSubscription.TryCreateProcess(new ProcessPlugin(events), _ => calls++)
            ?? throw new InvalidOperationException("The process event was not subscribed.");
        events.Raise();
        Require(calls == 1, "process changes must reach the host callback");
        subscription.Dispose();
        subscription.Dispose();
        events.Raise();
        Require(calls == 1, "disposing must detach the process callback");
        Require(FfxivSubscription.TryCreateProcess(new object(), _ => { }) is null, "an unavailable event must fail closed");
    }

    private static void CheckActorControlPacket()
    {
        foreach ((string build, string region, ushort opcode) in new (string, string, ushort)[]
        {
            ("2026.11.25.0000.0000", "Global", 373),
            ("2026.09.14.0000.0000", "TC", 0x325),
            ("2026.11.03.0000.0000", "Chinese", 735),
            ("2026.11.25.0000.0000", "Korean", 373),
        })
        {
            FfxivPacketLogs decoder = new(build, null, region);
            byte[] packet = ServerPacket(opcode, 24, 0x400000AB);
            BitConverter.GetBytes(0x89ABCDEFu).CopyTo(packet, 36);
            BitConverter.GetBytes(0xFFFFFFFFu).CopyTo(packet, 40);
            BitConverter.GetBytes(0x1234u).CopyTo(packet, 44);
            BitConverter.GetBytes(42u).CopyTo(packet, 48);
            // Pinned OverlayPlugin LineActorControlExtra admits exactly these extension categories.
            foreach (ushort category in new ushort[] { 0x0031, 0x003E, 0x003F, 0x00B8, 0x0197, 0x019D, 0x0834 })
            {
                BitConverter.GetBytes(category).CopyTo(packet, 32);
                Require(decoder.Decode(0, packet, out string? message, out bool rejected).Single()
                        .EndsWith(FormattableString.Invariant($"273 111:400000AB:{category:X4}:89ABCDEF:FFFFFFFF:1234:2A"), StringComparison.Ordinal)
                    && message is null && !rejected,
                    "preserve all four unsigned parameters in each permitted category and region");
            }
            BitConverter.GetBytes((ushort)0x01F8).CopyTo(packet, 32);
            BitConverter.GetBytes(17u).CopyTo(packet, 36);
            Require(decoder.Decode(0, packet, out string? status, out bool statusRejected).Count == 0
                && status == """{"type":"OnlineStatusChanged","target":1073741995,"rawStatus":17,"status":"AFK"}"""
                && !statusRejected,
                "route online status separately from line 273 in each region");
            BitConverter.GetBytes(ushort.MaxValue).CopyTo(packet, 32);
            Require(decoder.Decode(0, packet, out string? unrelated, out bool unrelatedRejected).Count == 0
                && unrelated is null && !unrelatedRejected, "filter unrelated categories");
            byte[] wrongSize = ServerPacket(opcode, 19);
            BitConverter.GetBytes((ushort)0x003E).CopyTo(wrongSize, 32);
            Require(decoder.Decode(0, wrongSize, out string? wrongSizeEvent).Count == 0 && wrongSizeEvent is null,
                "ignore an incompatible packet size even when the category is permitted");
        }
    }

    private static void CheckActorControlSelfPacket()
    {
        foreach ((string build, string region, ushort opcode, int size) in new (string, string, ushort, int)[]
        {
            ("2026.11.25.0000.0000", "Global", 846, 32),
            ("2026.09.14.0000.0000", "TC", 0x111, 32),
            ("2026.11.03.0000.0000", "Chinese", 169, 32),
            ("2026.11.25.0000.0000", "Korean", 846, 40),
        })
        {
            FfxivPacketLogs decoder = new(build, null, region);
            byte[] packet = ServerPacket(opcode, size, 0x100000AB);
            BitConverter.GetBytes(0x129Du).CopyTo(packet, 36);
            BitConverter.GetBytes(0xABu).CopyTo(packet, 40);
            BitConverter.GetBytes(0xCDEFu).CopyTo(packet, 44);
            BitConverter.GetBytes(0x9876u).CopyTo(packet, 48);
            BitConverter.GetBytes(0xFFFFu).CopyTo(packet, 52);
            BitConverter.GetBytes(0xFEDCBA98u).CopyTo(packet, 56);
            BitConverter.GetBytes(0xFFFFFFFFu).CopyTo(packet, 60);
            foreach (ushort category in new ushort[] { 0x020F, 0x0210 })
            {
                BitConverter.GetBytes(category).CopyTo(packet, 32);
                Require(decoder.Decode(0, packet, out string? message, out bool rejected).Single()
                        .EndsWith(FormattableString.Invariant($"274 112:100000AB:{category:X4}:129D:AB:CDEF:9876:FFFF:FEDCBA98"), StringComparison.Ordinal)
                    && message is null && !rejected,
                    "preserve six unsigned parameters for both self-control categories without emitting padding");
            }
            byte[] wrongSize = ServerPacket(opcode, size == 40 ? 32 : 40);
            BitConverter.GetBytes((ushort)0x0210).CopyTo(wrongSize, 32);
            Require(decoder.Decode(0, wrongSize).Count == 1, "regional trailing padding does not change the shared fields");
            BitConverter.GetBytes((ushort)0x01F8).CopyTo(packet, 32);
            Require(decoder.Decode(0, packet, out string? status).Count == 0 && status is null
                && decoder.Decode(0, ServerPacket(opcode, 24)).Count == 0,
                "the self packet must not use the ordinary ActorControl status path");
        }
    }

    private static void CheckFatePackets()
    {
        FfxivPacketLogs decoder = new("2026.11.25.0000.0000", null, "Korean");
        byte[] packet = ServerPacket(846, 40);
        BitConverter.GetBytes((ushort)0xE601).CopyTo(packet, 34);
        BitConverter.GetBytes(0xDEu).CopyTo(packet, 36);
        BitConverter.GetBytes(7u).CopyTo(packet, 60);
        BitConverter.GetBytes((ushort)0x0935).CopyTo(packet, 32);
        Require(decoder.Decode(0, packet).Count == 0, "ignore removals for unobserved fates");
        BitConverter.GetBytes((ushort)0x0942).CopyTo(packet, 32);
        Require(decoder.Decode(0, packet).Single().EndsWith("258 102:Add:E601:000000DE:00000000:00000000:00000000:00000000:00000000:00000007", StringComparison.Ordinal)
            && decoder.Decode(0, packet).Count == 0, "preserve FATE fields and suppress duplicate additions");
        BitConverter.GetBytes((ushort)0x093C).CopyTo(packet, 32);
        Require(decoder.Decode(0, packet).Count == 0, "suppress unchanged progress after addition");
        BitConverter.GetBytes(50u).CopyTo(packet, 40);
        Require(decoder.Decode(0, packet).Single().Contains(":Update:E601:000000DE:00000032:", StringComparison.Ordinal)
            && decoder.Decode(0, packet).Count == 0, "emit only changed progress");
        BitConverter.GetBytes((ushort)0x0935).CopyTo(packet, 32);
        Require(decoder.Decode(0, packet).Single().Contains(":Remove:", StringComparison.Ordinal)
            && decoder.Decode(0, packet).Count == 0, "emit removal only once");
        BitConverter.GetBytes((ushort)0x093C).CopyTo(packet, 32);
        Require(decoder.Decode(0, packet).Count == 1, "an update can establish an observation without a prior add");
        decoder.ResetTerritory();
        Require(decoder.Decode(0, packet).Count == 1, "a new territory must not inherit FATE progress");
    }

    private static void CheckPacketReadBounds()
    {
        foreach ((string region, string build) in new[]
        {
            ("Global", "2026.11.25.0000.0000"), ("Chinese", "2026.11.03.0000.0000"),
            ("Korean", "2026.11.25.0000.0000"), ("TC", "2026.09.14.0000.0000"),
        })
        {
            foreach (KeyValuePair<ushort, FfxivOpcodeProfiles.Layout> entry in FfxivOpcodeProfiles.ForBuild(build, region)!)
            {
                FfxivOpcodeProfiles.Layout layout = entry.Value;
                byte[] minimum = ServerPacket(entry.Key, layout.MinimumBytes);
                if (layout.Code == 257 && layout.Slots > 1)
                {
                    minimum[32] = 1;
                }
                byte[] extended = ServerPacket(entry.Key, layout.MinimumBytes + 64);
                Array.Copy(minimum, 32, extended, 32, layout.MinimumBytes);
                for (int index = 32 + layout.MinimumBytes; index < extended.Length; index++)
                {
                    extended[index] = 0xAB;
                }
                FfxivPacketLogs decoder = new(build, null, region);
                IReadOnlyList<string> expected = decoder.Decode(0, minimum, out string? expectedEvent, out bool minimumRejected);
                FfxivPacketLogs extendedDecoder = new(build, null, region);
                IReadOnlyList<string> actual = extendedDecoder.Decode(0, extended, out string? actualEvent, out bool extendedRejected);
                Require(!minimumRejected && !extendedRejected && expected.SequenceEqual(actual) && expectedEvent == actualEvent,
                    $"{region}.{layout.Name}: unused trailing bytes must not affect output");
                Require(decoder.Decode(0, ServerPacket(entry.Key, layout.MinimumBytes - 1), out _, out bool shortRejected).Count == 0 && shortRejected,
                    $"{region}.{layout.Name}: reject a missing required byte before reading");
                byte[] prefix = extended.Take(minimum.Length).ToArray();
                Require(new FfxivPacketLogs(build, null, region).DecodeCaptured(0, prefix, out _, out bool prefixRejected).SequenceEqual(expected)
                    && !prefixRejected && !FfxivPacketLogs.HasValidFrame(0, prefix),
                    "capture prefixes share field validation without weakening live frame-length checks");
                PacketCapture capture = PacketCapture.StartSelected(build, region, new Version(3, 0), 0, true,
                    [FfxivOpcodeProfiles.CaptureGroup(layout.Name)])!;
                capture.Add(0, minimum);
                capture.Add(1, extended);
                capture.Add(2, ServerPacket(entry.Key, layout.MinimumBytes - 1));
                Require(capture.Samples.Single(sample => sample.Family == layout.Name) is { Matching: 2, Mismatched: 1 },
                    "capture quotas use the decoder's minimum, including valid longer payloads");
            }
        }
        FfxivPacketLogs global = new("2026.11.25.0000.0000", null, "Global");
        byte[] batch = ServerPacket(187, 19);
        batch[32] = 2;
        Require(global.Decode(0, batch, out _, out bool batchRejected).Count == 0 && batchRejected,
            "a valid batch capacity cannot authorize missing declared location entries");
        byte[] rsv = ServerPacket(360, 53);
        BitConverter.GetBytes(2u).CopyTo(rsv, 32);
        Require(global.Decode(0, rsv, out _, out bool rsvRejected).Count == 0 && rsvRejected,
            "a readable RSV header cannot authorize a value longer than the available bytes");
        BitConverter.GetBytes(1029u).CopyTo(rsv, 32);
        Require(global.Decode(0, rsv, out _, out bool oversizeRejected).Count == 0 && oversizeRejected,
            "RSV values beyond the protocol capacity are rejected rather than silently shortened");
        PacketCapture tailOnly = new("Global", "2026.11.25.0000.0000", new Version(3, 0), 0);
        tailOnly.Add(0, ServerPacket(105, 3000));
        tailOnly.Stop();
        using StringWriter writer = new();
        tailOnly.Write(writer);
        using StringReader reader = new(writer.ToString());
        PacketCapture.ReplayEvidence replay = PacketCapture.Replay(reader);
        Require(replay is { Produced: 1, Rejected: 0, Truncated: 0 },
            "saved replay may omit an unused tail beyond the capture cap without inventing bytes");
    }

    private static void CheckActorCastPacket()
    {
        FfxivPacketLogs global = new("2026.11.25.0000.0000", null, "Global");
        byte[] packet = ServerPacket(804, 32, 0x400000AB);
        BitConverter.GetBytes((ushort)0xA123).CopyTo(packet, 32);
        BitConverter.GetBytes(ushort.MaxValue).CopyTo(packet, 56);
        BitConverter.GetBytes((ushort)32767).CopyTo(packet, 58);
        Require(global.Decode(0, packet).Single().EndsWith("263 107:400000AB:A123:1000.000:-1000.000:-0.015:-3.142", StringComparison.Ordinal),
            "cast position must use ACT axis order, normalized heading and three decimal places");
        Require(global.Registrations(new DateTime(2026, 11, 3)).Contains("[00:00:00.000] 256 100:263:rangbot:ActorCastExtra:1"),
            "advertise the supported cast layout");
        const string chineseBuild = "2026.11.03.0000.0000";
        const string koreanBuild = "2026.11.25.0000.0000";
        FfxivPacketLogs korean = new(koreanBuild, "en", "Korean");
        FfxivPacketLogs chinese = new(chineseBuild, "en", "Chinese");
        Require(korean.Decode(0, packet).Single().EndsWith("263 107:400000AB:A123:1000.000:-1000.000:-0.015:-3.142", StringComparison.Ordinal)
            && korean.Registrations(new DateTime(2026, 11, 3)).Contains("[00:00:00.000] 256 100:263:rangbot:ActorCastExtra:1"),
            "use the packed Korean cast layout independently of locale");
        BitConverter.GetBytes((ushort)352).CopyTo(packet, 18);
        Require(chinese.Decode(0, packet).Single().EndsWith("263 107:400000AB:A123:1000.000:-1000.000:-0.015:-3.142", StringComparison.Ordinal)
            && chinese.Registrations(new DateTime(2026, 11, 3)).Contains("[00:00:00.000] 256 100:263:rangbot:ActorCastExtra:1"),
            "the Chinese cast shares the packed position and heading independently of locale");
        FfxivPacketLogs tc = new("2026.09.14.0000.0000", null);
        BitConverter.GetBytes((ushort)0x35D).CopyTo(packet, 18);
        Require(tc.Decode(0, packet).Single().EndsWith("263 107:400000AB:A123:1000.000:-1000.000:-0.015:-3.142", StringComparison.Ordinal)
            && tc.Registrations(DateTime.Now).Any(line => line.Contains(":263:")),
            "use the Global packed cast struct selected by the pinned TC runtime helper");
        foreach ((string build, string region, ushort opcode) in new[]
        {
            (chineseBuild, "Chinese", (ushort)352),
            (koreanBuild, "Korean", (ushort)804),
            ("2026.09.14.0000.0000", "TC", (ushort)0x35D),
        })
        {
            PacketCapture capture = PacketCapture.StartSelected(build, region, new Version(3, 0), 0, true, ["ActorCast"])
                ?? throw new InvalidOperationException("Expected a regional cast capture.");
            capture.Add(0, ServerPacket(opcode, 29));
            capture.Add(1, ServerPacket(opcode, 30));
            capture.Add(2, ServerPacket(opcode, 32));
            capture.Add(3, ServerPacket((ushort)(opcode + 1), 32));
            PacketCapture.SampleCount sample = capture.Samples.Single();
            Require(sample.Family == "ActorCast" && !sample.CaptureOnly
                && sample.Matching == 2 && sample.Mismatched == 1,
                "decoded casts accept the minimum prefix and full body while rejecting missing required fields");
        }
    }

    private static void CheckAbilityPackets()
    {
        foreach ((string region, string build, ushort[] opcodes) in new (string, string, ushort[])[]
        {
            ("Global", "2026.11.25.0000.0000", [842, 872, 700, 120, 105]),
            ("Chinese", "2026.11.03.0000.0000", [400, 563, 281, 924, 221]),
            ("Korean", "2026.11.25.0000.0000", [842, 872, 700, 120, 105]),
            ("TC", "2026.09.14.0000.0000", [0x1BE, 0x13C, 0x133, 0x7A, 0x1DF]),
        })
        {
            FfxivPacketLogs decoder = new(build, null, region);
            PacketCapture capture = PacketCapture.StartSelected(build, region, new Version(3, 0), 0, true,
                ["AbilityExtra"]) ?? throw new InvalidOperationException("Expected regional ability capture.");
            int index = 0;
            foreach ((int slots, int size) in new[] { (1, 28), (8, 630), (16, 1206), (24, 1782), (32, 2358) })
            {
                ushort opcode = opcodes[index++];
                byte[] packet = ServerPacket(opcode, size);
                BitConverter.GetBytes(0x10000002u).CopyTo(packet, 32);
                BitConverter.GetBytes(0xA123u).CopyTo(packet, 40);
                BitConverter.GetBytes(0x11223344u).CopyTo(packet, 44);
                BitConverter.GetBytes((ushort)32768).CopyTo(packet, 58);
                string position = "0:::";
                if (slots > 1)
                {
                    int offset = 32 + 48 + slots * 72;
                    BitConverter.GetBytes(ushort.MaxValue).CopyTo(packet, offset);
                    BitConverter.GetBytes((ushort)32767).CopyTo(packet, offset + 2);
                    position = "1:1000.000:-1000.000:-0.015";
                }
                Require(decoder.Decode(0, packet).Single().EndsWith($"264 108:40000001:A123:11223344:{position}:0.000:10000002", StringComparison.Ordinal),
                    "preserve regional effect identity, packed heading and ACT position axis order for every slot count");
                byte[] shortPacket = ServerPacket(opcode, size - 1);
                Require(decoder.Decode(0, shortPacket).Count == 0,
                    "reject missing bytes in the heading or position window");
                capture.Add(0, packet);
                capture.Add(1, shortPacket);
                Require(capture.Samples.Single(sample => sample.Family == $"Ability{slots}") is
                { CaptureOnly: false, Matching: 1, Mismatched: 1 },
                    "the AbilityExtra capture group must include all decoded slot families with strict length diagnostics");
            }
            Require(decoder.Registrations(DateTime.Now).Any(line => line.EndsWith(":264:rangbot:AbilityExtra:1", StringComparison.Ordinal)),
                "advertise the regional AbilityExtra producer");
        }
    }

    private static void CheckNpcSpawnPacket()
    {
        const string chineseBuild = "2026.11.03.0000.0000";
        const string koreanBuild = "2026.11.25.0000.0000";
        foreach ((string region, string build, ushort opcode, int payloadSize) in new (string, string, ushort, int)[]
        {
            ("Chinese", chineseBuild, 374, 624), ("Korean", koreanBuild, 300, 656),
        })
        {
            FfxivPacketLogs decoder = new(build, null, region);
            byte[] packet = ServerPacket(opcode, payloadSize, 0x400000AB);
            BitConverter.GetBytes(0x400000CDu).CopyTo(packet, 32 + 0x58);
            BitConverter.GetBytes((ushort)0x00E4).CopyTo(packet, 32 + 0x7C);
            packet[32 + 0x95] = 0xAB;
            Require(decoder.Decode(0, packet).Single().EndsWith("272 110:400000AB:400000CD:00E4:AB", StringComparison.Ordinal),
                "preserve spawn identity, nonzero parent/tether and both raw animation nibbles");
            Require(decoder.Decode(0, ServerPacket(opcode, 149)).Count == 0
                && decoder.Decode(0, ServerPacket(opcode, region == "Chinese" ? 656 : 624)).Count == 1,
                "require the field prefix while allowing unconsumed trailing bytes");
        }
        foreach ((string regionBuild, string region, ushort opcode, int payloadSize, bool captureOnly) in new (string, string, ushort, int, bool)[]
        {
            ("2026.11.25.0000.0000", "Global", 300, 624, false),
            (chineseBuild, "Chinese", 374, 624, false),
            (koreanBuild, "Korean", 300, 656, false),
            ("2026.09.14.0000.0000", "TC", 0x374, 624, false),
        })
        {
            PacketCapture capture = PacketCapture.StartSelected(regionBuild, region, new Version(3, 0), 0, true, ["NpcSpawn"])
                ?? throw new InvalidOperationException("Expected regional spawn capture.");
            byte[] expectedLength = ServerPacket(opcode, payloadSize);
            byte[] longer = ServerPacket(opcode, payloadSize + 4);
            capture.Add(0, expectedLength);
            capture.Add(1, longer);
            PacketCapture.SampleCount sample = capture.Samples.Single();
            FfxivPacketLogs decoder = new(regionBuild, null, region);
            Require(sample.CaptureOnly == captureOnly && sample.Matching == 2
                && sample.Mismatched == 0
                && decoder.Decode(0, expectedLength).Count == (captureOnly ? 0 : 1)
                && decoder.Decode(0, longer).Count == 1,
                "all regions decode the source-backed spawn prefix without an exact full-body length gate");
        }
    }

    private static byte[] ServerPacket(ushort opcode, int payloadSize, uint actor = 0x40000001)
    {
        byte[] packet = new byte[32 + payloadSize];
        BitConverter.GetBytes(packet.Length).CopyTo(packet, 0);
        BitConverter.GetBytes(actor).CopyTo(packet, 4);
        BitConverter.GetBytes(opcode).CopyTo(packet, 18);
        return packet;
    }

    private static void CheckEditableOpcodeProfiles()
    {
        using Stream stream = typeof(FfxivPacketLogs).Assembly.GetManifestResourceStream("Rangbot.Host.ffxiv-opcodes.toml")
            ?? throw new InvalidOperationException("Missing opcode table.");
        using StreamReader reader = new(stream);
        string table = reader.ReadToEnd();
        const string globalBuild = "2026.11.25.0000.0000";
        const string nextBuild = "2099.01.01.0000.0000";
        const string originalMapping = "ActorMove = { opcode = 962, minimum_payload_bytes = 12 }";
        const string updatedMapping = "ActorMove = { opcode = 0xD431, minimum_payload_bytes = 12 }";
        string edited = table.Replace(originalMapping, updatedMapping, StringComparison.Ordinal)
            .Replace(globalBuild, nextBuild, StringComparison.Ordinal);
        Dictionary<(string Build, string Region), Dictionary<ushort, FfxivOpcodeProfiles.Layout>> updated = FfxivOpcodeProfiles.Read(edited);
        Require(updated.Values.SelectMany(profile => profile.Values).All(layout => layout.MinimumBytes <= PacketCapture.PrefixSize),
            "the capture must retain complete payloads for all bundled opcode mappings");
        if (updated.ContainsKey((globalBuild, "Global")) || updated[(nextBuild, "Global")][0xD431].Code != 270)
        {
            throw new InvalidOperationException("Manual opcode profile edit did not replace the active mapping.");
        }

        RequireInvalidOpcodeTable(edited.Replace(updatedMapping, "ActorMove = { opcode = 939, minimum_payload_bytes = 12 }", StringComparison.Ordinal));
        RequireInvalidOpcodeTable(edited.Replace(updatedMapping, "ActorMove = { opcode = 0xD431, minimum_payload_bytes = 13 }", StringComparison.Ordinal));
        RequireInvalidOpcodeTable(edited.Replace(updatedMapping, "ActorMove = { opcode =", StringComparison.Ordinal));

        const string sharedBuild = "2026.11.25.0000.0000";
        foreach (string region in new[] { "Global", "Korean" })
        {
            FfxivPacketLogs decoder = new(sharedBuild, "en", region);
            Require(decoder.Decode(0, ServerPacket(612, 48)).Count == 0
                && decoder.Decode(0, ServerPacket(612, 64)).Count == 1,
                "both hotfix regions use the verified prefixed countdown");
            Require(!new FfxivPacketLogs("2026.10.06.0000.0000", "en", region).HasProfile
                && !new FfxivPacketLogs("2026.10.16.0000.0000", "en", region).HasProfile,
                "replaced regional builds must not inherit new opcodes");
            IReadOnlyDictionary<ushort, FfxivOpcodeProfiles.Layout> profile = FfxivOpcodeProfiles.ForBuild(sharedBuild, region)!;
            IReadOnlyDictionary<ushort, FfxivOpcodeProfiles.Layout> korean = FfxivOpcodeProfiles.ForBuild(sharedBuild, "Korean")!;
            Require(profile.All(packet => korean.TryGetValue(packet.Key, out FfxivOpcodeProfiles.Layout expected)
                && packet.Value.Name == expected.Name), "same-build named opcodes must agree across regions");
        }
        Require(!new FfxivPacketLogs(sharedBuild, "ko").HasProfile
            && FfxivOpcodeProfiles.NeedsRegion(sharedBuild)
            && FfxivOpcodeProfiles.ResolveRegion(sharedBuild, null) is null,
            "shared opcodes cannot authorize a regional layout from build or locale alone");
        const string chineseBuild = "2026.11.03.0000.0000";
        FfxivPacketLogs chinese = new(chineseBuild, "en", "Chinese");
        Require(chinese.Decode(0, ServerPacket(604, 64)).Count == 1
            && !new FfxivPacketLogs(sharedBuild, "en", "Chinese").HasProfile,
            "the Chinese profile requires its own exact build and retains the earlier countdown opcode");
        Require(FfxivOpcodeProfiles.NeedsRegion(chineseBuild)
            && FfxivOpcodeProfiles.ResolveRegion(chineseBuild, null) is null
            && !new FfxivPacketLogs(chineseBuild, "en", "Global").HasProfile
            && !new FfxivPacketLogs(chineseBuild, "en", "Korean").HasProfile,
            "a previously shared build still needs explicit metadata to select the retained Chinese profile");
        Require(FfxivOpcodeProfiles.ResolveRegion("2026.09.14.0000.0000", null) == "TC",
            "a unique build can still resolve its region");
    }

    private static void RequireInvalidOpcodeTable(string table)
    {
        try
        {
            FfxivOpcodeProfiles.Read(table);
        }
        catch (InvalidDataException)
        {
            return;
        }
        throw new InvalidOperationException("Accepted an invalid opcode table.");
    }

    private static void CheckPacketCaptureLifecycle()
    {
        PacketCaptureLifecycle state = new();
        PacketCapture sample = new("KR", "2026.11.25.0000.0000", new Version(3, 0), 0);
        state.TryStart(() => null);
        Require(state.GetStatus() == "Unavailable" && !state.Started, "reject an unavailable source");
        state.TryStart(() => sample);
        Require(state.GetStatus() == "Recording" && state.Started, "start a new sample");

        sample.ObserveSource(null, null);
        Require(state.GetStatus() == "Ready", "source loss freezes the sample");
        Require(ReferenceEquals(state.BeginSave(), sample) && state.Stopped, "begin saving a stopped sample");
        state.Discard();
        state.CompleteSave(sample, PacketCaptureLifecycle.SaveOutcome.Canceled);
        Require(state.GetStatus() == "Ready" && ReferenceEquals(state.Sample, sample), "cancel retains the sample");
        state.BeginSave();
        state.CompleteSave(sample, PacketCaptureLifecycle.SaveOutcome.Failed);
        Require(state.GetStatus() == "SaveFailed" && ReferenceEquals(state.Sample, sample), "failure retains the sample");
        state.BeginSave();
        state.CompleteSave(sample, PacketCaptureLifecycle.SaveOutcome.Saved);
        Require(state.GetStatus() == "Saved" && state.Saved && state.Sample is null, "successful retry clears the sample");

        state.TryStart(() => new("KR", "2026.11.25.0000.0000", new Version(3, 0), 0));
        PacketCapture pending = state.BeginSave() ?? throw new InvalidOperationException("Expected a pending sample.");
        state.Reset();
        state.TryStart(() => throw new InvalidOperationException("The pending dialog still owns the save slot."));
        state.CompleteSave(pending, PacketCaptureLifecycle.SaveOutcome.Saved);
        Require(state.GetStatus() == "Idle" && !state.Started && !state.Stopped && !state.Saved,
            "a save completion from before reset cannot change the new session");
    }

    private static void CheckSelectedPacketCapture()
    {
        const string build = "2026.11.25.0000.0000";
        Require(PacketCapture.StartSelected(build, "Korean", new Version(3, 0), 0, true,
            ["Unknown"]) is null, "reject unknown capture groups");
        Require(PacketCapture.StartSelected(build, "TC", new Version(3, 0), 0, true,
            ["ActorControlSelf"]) is null, "reject a different build and region");
        Require(FfxivOpcodeProfiles.ResolveRegion(build, null) is null
            && FfxivOpcodeProfiles.ResolveRegion("2026.09.14.0000.0000", null) == "TC",
            "a unique build profile supplies the region when packet metadata does not");
        PacketCapture capture = PacketCapture.StartSelected(build, "Korean", new Version(3, 0), 0, false,
            ["ActorControlSelf", "RSVData", "MapEffectSingle"]) ?? throw new InvalidOperationException("Expected selected capture.");
        FfxivPacketLogs decoder = new(build, "ko", "Korean");
        foreach (int size in new[] { 8, 16 })
        {
            byte[] candidate = ServerPacket(334, size);
            capture.Add(0, candidate);
            Require(decoder.Decode(0, candidate).Count == (size == 16 ? 1 : 0),
                "reject only sizes below the required Korean field prefix");
        }
        FfxivPacketLogs.PacketEvidence self = decoder.ReadEvidence().Single(layout => layout.Family == "ActorControlSelf");
        for (int index = 0; index < 100; index++)
        {
            capture.Add(index, ServerPacket(self.Opcode, self.MinimumPayloadBytes));
            capture.Add(index, ServerPacket(self.Opcode, self.MinimumPayloadBytes - 1));
        }
        Require(capture.IsRecording(), "selection remains open for sparse packets");
        capture.Add(60_000, ServerPacket(360, 1080));
        capture.Add(60_001, ServerPacket(65535, 0));
        PacketCapture.SampleCount[] samples = capture.Samples.ToArray();
        Require(samples.Single(sample => sample.Family == "ActorControlSelf") is { Matching: 64, Mismatched: 16 }
            && samples.Single(sample => sample.Family == "RSVData") is { Matching: 1, Mismatched: 0 }
            && samples.Single(sample => sample.Family == "MapEffect") is { Matching: 1, Mismatched: 1 },
            "reserve separate quotas for expected lengths, changed lengths, and each selected opcode");
        capture.Stop();
        using StringWriter writer = new();
        capture.Write(writer);
        using StringReader reader = new(writer.ToString());
        PacketCapture.ReplayEvidence replay = PacketCapture.Replay(reader);
        JsonNode selectedJson = JsonNode.Parse(writer.ToString()) ?? throw new InvalidDataException("Missing capture JSON.");
        Require(selectedJson["source"]?["region_source"]?.GetValue<string>() == "profile" && replay.Packets == 83 && replay.ElapsedMs == 60_000,
            "the selected JSON preserves inferred provenance and excludes unselected packets");
    }

    private static string CheckPacketCapture()
    {
        Require(PacketCapture.MatchesRegion("KR", "Korean") && PacketCapture.MatchesRegion("CN", "Chinese")
            && PacketCapture.MatchesRegion("TC", "TC") && PacketCapture.MatchesRegion("Global", null)
            && !PacketCapture.MatchesRegion("KR", "Chinese"),
            "capture labels must match the reported region when it is available");
        PacketCapture capture = new("KR", "2026.11.25.0000.0000", new Version(3, 0, 0, 0), 100);
        PacketCapture switched = new("KR", "2026.11.25.0000.0000", new Version(3, 0, 0, 0), 100);
        switched.ObserveSource("2026.11.25.0000.0000", "Korean");
        Require(switched.IsRecording(), "matching metadata keeps a capture running");
        switched.ObserveSource("2026.11.25.0000.0000", "Chinese");
        switched.ObserveSource("2026.11.25.0000.0000", "Korean");
        Require(!switched.IsRecording(), "conflicting metadata freezes the sample permanently");
        PacketCapture confirmed = new("KR", "2026.11.25.0000.0000", new Version(3, 0, 0, 0), 100, regionConfirmed: true);
        confirmed.Add(100, ServerPacket(360, 1080));
        confirmed.ObserveSource("2026.11.25.0000.0000", null);
        Require(!confirmed.IsRecording(), "freeze a packet-confirmed capture when the region disappears");
        confirmed.ObserveSource("2026.11.25.0000.0000", "Korean");
        confirmed.Add(102, ServerPacket(962, 0));
        using StringWriter confirmedWriter = new();
        confirmed.Write(confirmedWriter);
        JsonNode confirmedJson = JsonNode.Parse(confirmedWriter.ToString()) ?? throw new InvalidDataException("Missing capture JSON.");
        Require(confirmedJson["packets"]?.AsArray().Count == 1 && confirmedJson["source"]?["region_source"]?.GetValue<string>() == "packet"
            && confirmedJson["packets"]?[0]?["elapsed_ms"]?.GetValue<long>() == 0
            && confirmedJson["packets"]?[0]?["opcode"]?.GetValue<int>() == 360,
            "retain the confirmed sample without appending packets after metadata loss");
        PacketCapture missingBuild = new("KR", "2026.11.25.0000.0000", new Version(3, 0, 0, 0), 100);
        missingBuild.ObserveSource(null, null);
        Require(!missingBuild.IsRecording(), "an operator label cannot replace missing build evidence");
        capture.ObserveSource("2026.11.25.0000.0000", null);
        Require(capture.IsRecording(), "an operator-labeled capture can continue without a packet region");
        byte[] packet = ServerPacket(360, 1080);
        packet[32] = 0xAB;
        packet[packet.Length - 1] = 0xCD;
        capture.Add(104, packet);
        packet[32] = 0;
        capture.Add(105, ServerPacket(962, 0));
        capture.Add(105, ServerPacket(999, 2500));
        capture.Add(106, new byte[32]);
        capture.Stop();
        capture.Add(107, packet);
        using StringWriter writer = new();
        capture.Write(writer);
        JsonNode json = JsonNode.Parse(writer.ToString()) ?? throw new InvalidDataException("Missing capture JSON.");
        Require(json["format_version"]?.GetValue<int>() == 1 && json["kind"]?.GetValue<string>() == "packet_capture"
            && json["source"]?["region"]?.GetValue<string>() == "Korean"
            && json["source"]?["region_source"]?.GetValue<string>() == "operator"
            && json["source"]?["build"]?.GetValue<string>() == "2026.11.25.0000.0000"
            && json["payload_prefix_bytes"]?.GetValue<int>() == 2364 && json["packets"]?.AsArray().Count == 3,
            "capture must include provenance and only admitted packets");
        JsonNode fields = json["packets"]?[0] ?? throw new InvalidDataException("Missing captured packet.");
        Require(fields["elapsed_ms"]?.GetValue<long>() == 4 && fields["opcode"]?.GetValue<int>() == 360
            && fields["payload_bytes"]?.GetValue<int>() == 1080 && fields["header_hex"]?.GetValue<string>().Split('-').Length == 32,
            "capture must record relative time, opcode, payload size and full header");
        string payloadHex = fields["payload_prefix_hex"]?.GetValue<string>() ?? throw new InvalidDataException("Missing payload.");
        Require(payloadHex.StartsWith("AB-", StringComparison.Ordinal) && payloadHex.EndsWith("-CD", StringComparison.Ordinal)
            && payloadHex.Split('-').Length == 1080, "capture must retain the full RSVData payload");
        Require(json["packets"]?[1]?["payload_prefix_hex"]?.GetValue<string>() == string.Empty, "a header-only packet has an empty payload prefix");
        JsonNode unknown = json["packets"]?[2] ?? throw new InvalidDataException("Missing unmapped packet.");
        Require(unknown["opcode"]?.GetValue<int>() == 999 && unknown["payload_bytes"]?.GetValue<int>() == 2500
            && unknown["payload_prefix_hex"]?.GetValue<string>().Split('-').Length == 2364,
            "unmapped opcodes must be recorded with their actual length and a bounded prefix");
        using StringReader replayReader = new(writer.ToString());
        PacketCapture.ReplayEvidence replay = PacketCapture.Replay(replayReader);
        Require(replay.ProfileMatched && replay.Packets == 3 && replay.UnknownOpcode == 1 && replay.Truncated == 0
            && replay.LengthMismatch == 1 && replay.Produced == 1 && replay.EmittingPackets == 1,
            "isolated replay must decode complete rows and report prefixes without inventing payloads");
        PacketCapture mixed = new("KR", "2026.11.25.0000.0000", new Version(3, 0), 0);
        mixed.Add(0, ServerPacket(360, 1080));
        mixed.Add(1, ServerPacket(360, 51));
        mixed.Stop();
        using StringWriter mixedWriter = new();
        mixed.Write(mixedWriter);
        using StringReader mixedReader = new(mixedWriter.ToString());
        PacketCapture.ReplayEvidence mixedReplay = PacketCapture.Replay(mixedReader);
        Require(mixedReplay.Produced == 1 && mixedReplay.LengthMismatch == 1,
            "a valid decoded row must not hide missing required fields in another known packet");

        PacketCapture full = new("KR", "2026.11.25.0000.0000", new Version(3, 0), 0);
        for (int index = 0; index < 2048; index++)
        {
            full.Add(0, packet);
        }
        Require(!full.IsRecording(), "capture must also stop at the packet limit");

        // Reject malformed documents at the reader boundary, before they can look like replay evidence.
        foreach (string mutation in new[] { "version", "kind", "missing", "unknown", "source-unknown", "null-source",
            "null-packets", "null-packet", "null-hex", "fraction", "string-number", "opcode", "payload", "clock", "time-order", "hex", "header", "prefix", "count", "region", "build", "plugin", "provenance" })
        {
            JsonNode invalid = JsonNode.Parse(writer.ToString()) ?? throw new InvalidDataException("Missing capture JSON.");
            JsonNode first = invalid["packets"]?[0] ?? throw new InvalidDataException("Missing packet.");
            switch (mutation)
            {
                case "version": invalid["format_version"] = 2; break;
                case "kind": invalid["kind"] = "opcode_inventory"; break;
                case "missing": invalid.AsObject().Remove("packets"); break;
                case "unknown": invalid["unexpected"] = true; break;
                case "source-unknown": invalid["source"]!["unexpected"] = true; break;
                case "null-source": invalid["source"] = null; break;
                case "null-packets": invalid["packets"] = null; break;
                case "null-packet": invalid["packets"]![0] = null; break;
                case "null-hex": first["header_hex"] = null; break;
                case "fraction": first["elapsed_ms"] = 0.5; break;
                case "string-number": first["elapsed_ms"] = "4"; break;
                case "opcode": first["opcode"] = 65536; break;
                case "payload": first["payload_bytes"] = -1; break;
                case "clock": first["elapsed_ms"] = 253_402_300_800_000L; break;
                case "time-order": invalid["packets"]![1]!["elapsed_ms"] = 3; break;
                case "hex": first["header_hex"] = "GG"; break;
                case "header": first["opcode"] = 1; break;
                case "prefix": invalid["payload_prefix_bytes"] = 42; break;
                case "count": invalid["packets"] = new JsonArray(Enumerable.Range(0, 2049).Select(_ => first.DeepClone()).ToArray()); break;
                case "region": invalid["source"]!["region"] = "KR"; break;
                case "build": invalid["source"]!["build"] = "invalid"; break;
                case "plugin": invalid["source"]!["plugin_version"] = "invalid"; break;
                case "provenance": invalid["source"]!["region_source"] = "unknown"; break;
            }
            bool rejected = false;
            try
            {
                using StringReader invalidReader = new(invalid.ToJsonString());
                PacketCapture.Replay(invalidReader);
            }
            catch (InvalidDataException)
            {
                rejected = true;
            }
            Require(rejected, "reject invalid capture JSON: " + mutation);
        }
        return writer.ToString();
    }

    private static string CheckSingleMapEffect()
    {
        FfxivPacketLogs korean = new("2026.11.25.0000.0000", "ko", "Korean");
        byte[] packet = ServerPacket(334, 16);
        BitConverter.GetBytes(0x80000001u).CopyTo(packet, 32);
        BitConverter.GetBytes((ushort)0x0020).CopyTo(packet, 36);
        BitConverter.GetBytes((ushort)0x8001).CopyTo(packet, 38);
        packet[40] = 0xFE;
        packet[41] = 0xAA;
        string line = korean.Decode(0, packet).Single();
        Require(line.EndsWith("257 101:80000001:80010020:FE::", StringComparison.Ordinal),
            "preserve instance, high/low flags, index and the producer's empty padding fields");
        Array.Clear(packet, 32, 4);
        Require(korean.Decode(0, packet).Single().EndsWith("257 101::80010020:FE::", StringComparison.Ordinal),
            "a zero instance uses the original empty sentinel");
        foreach (int size in new[] { 0, 8 })
        {
            Require(korean.Decode(0, ServerPacket(334, size)).Count == 0,
                "reject uncorroborated single-entry lengths");
        }
        foreach ((string build, string region, ushort opcode) in new (string, string, ushort)[]
        {
            ("2026.11.25.0000.0000", "Global", 334), ("2026.11.03.0000.0000", "Chinese", 151),
            ("2026.11.25.0000.0000", "Korean", 334), ("2026.09.14.0000.0000", "TC", 593),
        })
        {
            BitConverter.GetBytes(opcode).CopyTo(packet, 18);
            Require(new FfxivPacketLogs(build, null, region).Decode(0, packet).Count == 1,
                "the pinned producer uses the same single-entry struct in all four regions");
        }
        Require(new FfxivPacketLogs(null, "ko", "Korean").Decode(0, packet).Count == 0
            && new FfxivPacketLogs("2026.11.25.0000.0000", "ko", "Korean").Decode(0, packet).Count == 0,
            "unknown builds and the TC opcode outside its region cannot decode");
        Require(FfxivOpcodeProfiles.CaptureGroups.Distinct(StringComparer.Ordinal).Count() == FfxivOpcodeProfiles.CaptureGroups.Length,
            "a decoded single-entry family retains one separate capture group");
        return line;
    }

    private static void CheckPacketProducer()
    {
        static string? DecodeOne(string? build, long epoch, byte[] packet)
            => new FfxivPacketLogs(build, null, build == "2026.09.14.0000.0000" ? "TC" : "Global")
                .Decode(epoch, packet).SingleOrDefault();

        const string global = "2026.11.25.0000.0000";
        const string traditionalChinese = "2026.09.14.0000.0000";
        FfxivPacketLogs diagnosed = new(global, null, "Global");
        byte[] shortBatch = ServerPacket(187, 18);
        FfxivPacketLogs.PacketEvidence mismatch = diagnosed.ObservePacket(shortBatch)
            ?? throw new InvalidOperationException("A known opcode must retain its size mismatch.");
        Require(mismatch.Family == "MapEffect4" && mismatch.MinimumPayloadBytes == 19
            && mismatch.LastMismatchBytes == 18 && mismatch.LengthMismatches == 1,
            "packet diagnostics must preserve both expected and observed lengths");
        Require(diagnosed.ObservePacket(ServerPacket(ushort.MaxValue, 24)) is null
            && diagnosed.ReadEvidence().Any(entry => entry.Family == "Ability32" && entry.Received == 0),
            "unknown traffic must not expand configured coverage or fabricate observed families");
        byte[] invalidBatch = ServerPacket(187, 24);
        invalidBatch[32] = 5;
        Require(diagnosed.Decode(0, invalidBatch, out _, out bool rejected).Count == 0 && rejected,
            "an overfull batch must be reported as a decoder rejection");
        invalidBatch[0] = 0;
        Require(!FfxivPacketLogs.HasValidFrame(0, invalidBatch) && diagnosed.ObservePacket(invalidBatch)?.Family == "MapEffect4",
            "known opcodes with malformed framing must still be attributable to a family");
        byte[] move = ServerPacket(962, 16);
        BitConverter.GetBytes((ushort)0x12).CopyTo(move, 36);
        BitConverter.GetBytes(ushort.MaxValue).CopyTo(move, 42);
        Require(DecodeOne(global, 0, move)?.EndsWith("270 10E:40000001:-3.1416:0000:0012:-1000.0000:999.9999:-1000.0000", StringComparison.Ordinal) == true, "movement must preserve the source flags and ACT axis order");
        Require(DecodeOne(traditionalChinese, 0, move) is null, "opcodes must be matched to the exact build");
        const string chineseBuild = "2026.11.03.0000.0000";
        FfxivPacketLogs chinese = new(chineseBuild, null, "Chinese");
        byte[] chineseMove = (byte[])move.Clone();
        BitConverter.GetBytes((ushort)174).CopyTo(chineseMove, 18);
        Require(chinese.Decode(0, chineseMove).Single() == DecodeOne(global, 0, move)
            && chinese.Decode(0, move).Count == 0 && DecodeOne(global, 0, chineseMove) is null,
            "both builds use the same movement layout with distinct opcodes");
        Require(DecodeOne(null, 0, move) is null, "an unknown build must not decode packets");
        Require(DecodeOne(global, 0, move[..^1]) is null, "truncated packets must be ignored");
        Require(DecodeOne(global, 0, ServerPacket(962, 17)) is not null, "unused trailing bytes must be accepted");
        Require(DecodeOne(global, 0, ServerPacket(962, 16, 0x10000001)) is null, "player movement must be filtered");
        Require(DecodeOne(global, long.MaxValue, move) is null, "invalid packet clocks must be ignored");

        byte[] position = ServerPacket(633, 24);
        BitConverter.GetBytes(1.5f).CopyTo(position, 40);
        BitConverter.GetBytes(2.5f).CopyTo(position, 44);
        BitConverter.GetBytes(-3.5f).CopyTo(position, 48);
        Require(DecodeOne(traditionalChinese, 0, position)?.EndsWith("271 10F:40000001:-3.1416:00:00:1.5000:-3.5000:2.5000", StringComparison.Ordinal) == true, "set-position must use the packet floats in ACT order");
        BitConverter.GetBytes(float.NaN).CopyTo(position, 40);
        Require(DecodeOne(traditionalChinese, 0, position) is null, "nonfinite positions must be ignored");

        foreach ((ushort opcode, int size, string displayHeader) in new (ushort, int, string)[]
        {
            (549, 24, "257 101:"), (369, 44, "257 101:"), (345, 64, "257 101:"),
            (770, 16, "259 103:"), (845, 32, "266 10A:"), (540, 40, "267 10B:"),
            (553, 16, "270 10E:"), (633, 24, "271 10F:"),
        })
        {
            byte[] packet = ServerPacket(opcode, size);
            packet[32] = 1; // One entry for MapEffect batches.
            packet[42] = 1; // Active status for CEDirector.
            Require(DecodeOne(traditionalChinese, 0, packet)?.Contains(displayHeader, StringComparison.Ordinal) == true,
                "the TC profile must produce the expected display record");
            Require(DecodeOne(global, 0, packet) is null, "TC packet opcodes must stay scoped to their own build");
        }

        byte[] yell = ServerPacket(185, 32);
        BitConverter.GetBytes(0x4001F001u).CopyTo(yell, 32);
        BitConverter.GetBytes((ushort)0x02D2).CopyTo(yell, 40);
        BitConverter.GetBytes((ushort)0x07AF).CopyTo(yell, 44);
        Require(DecodeOne(global, 0, yell)?.EndsWith("266 10A:4001F001:02D2:07AF", StringComparison.Ordinal) == true, "NPC yell must use the payload actor and text IDs");

        byte[] talk = ServerPacket(847, 40);
        BitConverter.GetBytes(0x80034E2Bu).CopyTo(talk, 40);
        BitConverter.GetBytes(0x02CEu).CopyTo(talk, 44);
        BitConverter.GetBytes(0x840Cu).CopyTo(talk, 48);
        BitConverter.GetBytes(5000u).CopyTo(talk, 52);
        Require(DecodeOne(global, 0, talk)?.EndsWith("267 10B:00000000:80034E2B:02CE:840C:5000:0:0:0:0", StringComparison.Ordinal) == true, "battle dialogue must preserve IDs, milliseconds, and parameter words");
        FfxivPacketLogs korean = new("2026.11.25.0000.0000", "ko", "Korean");
        Require(korean.Decode(0, talk).Single().EndsWith("267 10B:00000000:80034E2B:02CE:840C:5000:0:0:0:0", StringComparison.Ordinal),
            "the new Korean 40-byte BattleTalk branch preserves the decoded fields");
        Require(korean.Decode(0, ServerPacket(286, 48)).Count == 0
            && korean.Decode(0, ServerPacket(916, 64)).Count == 0,
            "the shared native case must not admit the other BattleTalk variants");

        Require(new FfxivPacketLogs(global, null, "Global").Decode(0, ServerPacket(334, 11)).Count == 1,
            "single effects need only the nine bytes consumed by the producer");
        foreach ((ushort opcode, int slots) in new (ushort, int)[] { (187, 4), (955, 8), (780, 12) })
        {
            byte[] batch = ServerPacket(opcode, 4 + slots * 5);
            BitConverter.GetBytes((ushort)2).CopyTo(batch, 32);
            BitConverter.GetBytes((ushort)1).CopyTo(batch, 34);
            BitConverter.GetBytes((ushort)2).CopyTo(batch, 36);
            BitConverter.GetBytes((ushort)3).CopyTo(batch, 34 + slots * 2);
            batch[34 + slots * 4] = 4;
            batch[35 + slots * 4] = 5;
            FfxivPacketLogs mapDecoder = new(global, null, "Global");
            IReadOnlyList<string> decoded = mapDecoder.Decode(0, batch, out _, out bool batchRejected);
            Require(decoded.Count == 2 && decoded[0].EndsWith("257 101::00030001:04::", StringComparison.Ordinal)
                && decoded[1].EndsWith("257 101::00000002:05::", StringComparison.Ordinal) && !batchRejected,
                "map batches must preserve packet order and unavailable instance IDs");
            BitConverter.GetBytes((ushort)(slots + 1)).CopyTo(batch, 32);
            Require(mapDecoder.Decode(0, batch, out _, out batchRejected).Count == 0 && batchRejected,
                "overfull batches must be rejected as a unit");
            BitConverter.GetBytes((ushort)0).CopyTo(batch, 32);
            Require(mapDecoder.Decode(0, batch, out _, out batchRejected).Count == 0 && batchRejected,
                "an empty batch is malformed and must be counted as a rejection");
        }

        InputBuffer buffer = new("packet-source", 4, 200, () => 100);
        FfxivPacketLogs engagementDecoder = new(global, null, "Global");
        byte[] engagement = ServerPacket(772, 16);
        engagement[40] = 7;
        Require(engagementDecoder.Decode(0, engagement).Count == 0, "unknown engagement removals must be ignored");
        engagement[42] = 2;
        Require(engagementDecoder.Decode(0, engagement).Single().EndsWith("259 103:00000000:0000:0000:07:00:02:00:00:00:00:00", StringComparison.Ordinal),
            "engagements must retain their original status words");
        Require(engagementDecoder.Decode(1000, engagement).Count == 0, "identical engagement states must be suppressed across timestamps");
        engagementDecoder.ResetTerritory();
        Require(engagementDecoder.Decode(1000, engagement).Count == 1, "emit an identical CE update in a new territory");
        engagement[44] = 42;
        Require(engagementDecoder.Decode(1000, engagement).Count == 1, "changed engagement progress must be delivered");
        engagement[42] = 0;
        Require(engagementDecoder.Decode(1000, engagement).Count == 1 && engagementDecoder.Decode(2000, engagement).Count == 0,
            "each known engagement must be removed once");
        engagement[42] = 2;
        Require(engagementDecoder.Decode(2000, engagement).Count == 1, "observe a new engagement before changing territory");
        engagementDecoder.ResetTerritory();
        engagement[42] = 0;
        Require(engagementDecoder.Decode(2000, engagement).Count == 0, "ignore removal for a CE known only in the previous territory");

        buffer.AddGameVersion(global);
        ProcessEvents events = new();
        using FfxivSubscription subscription = FfxivSubscription.TryCreateNetwork(new ProcessPlugin(events), (_, epoch, packet) =>
        {
            string? line = DecodeOne(global, epoch, packet);
            if (line is not null)
            {
                buffer.AddLog(false, line);
            }
        }) ?? throw new InvalidOperationException("The public network event could not be subscribed.");
        events.Receive(yell);
        subscription.Dispose();
        events.Receive(talk);
        IReadOnlyList<InputEvent> delivered = buffer.Drain();
        Require(delivered.Count == 2 && delivered[0].Kind == "overlayEvent" && delivered[1].Sequence == 2
            && delivered[1].Line?.EndsWith("266 10A:4001F001:02D2:07AF", StringComparison.Ordinal) == true,
            "the callback must deliver decoded records in source order and detach on disposal");
    }

    private static void CheckCountdownAndRsvPackets()
    {
        foreach ((string build, string region, ushort start, ushort cancel, int prefix) in new (string, string, ushort, ushort, int)[]
        {
            ("2026.11.25.0000.0000", "Global", 612, 981, 16),
            ("2026.11.25.0000.0000", "Korean", 612, 981, 16),
            ("2026.11.03.0000.0000", "Chinese", 604, 137, 16),
            ("2026.09.14.0000.0000", "TC", 336, 743, 0),
        })
        {
            FfxivPacketLogs decoder = new(build, null, region);
            byte[] countdown = ServerPacket(start, 48 + prefix);
            byte[] cancellation = ServerPacket(cancel, 40 + prefix);
            int body = 32 + prefix;
            foreach (byte[] packet in new[] { countdown, cancellation })
            {
                BitConverter.GetBytes(0x10FF0001u).CopyTo(packet, body);
                BitConverter.GetBytes((ushort)0x36).CopyTo(packet, body + 4);
            }
            BitConverter.GetBytes((ushort)13).CopyTo(countdown, body + 6);
            System.Text.Encoding.UTF8.GetBytes("玩家").CopyTo(countdown, body + 11);
            System.Text.Encoding.UTF8.GetBytes("玩家").CopyTo(cancellation, body + 8);
            Require(decoder.Decode(0, countdown).Single().EndsWith("268 10C:10FF0001:0036:13:00:玩家", StringComparison.Ordinal),
                "the countdown must use the producer's build-specific prefix");
            Require(decoder.Decode(0, cancellation).Single().EndsWith("269 10D:10FF0001:0036:玩家", StringComparison.Ordinal),
                "the cancellation must use the producer's build-specific prefix");
        }
        Require(new FfxivPacketLogs("2026.11.25.0000.0000", null, "Global").Decode(0, ServerPacket(612, 48)).Count == 0,
            "the Global opcode table's shorter size cannot decode the current producer layout");

        FfxivPacketLogs tc = new("2026.09.14.0000.0000", "tc");
        IReadOnlyList<string> registrations = tc.Registrations(new DateTime(2026, 11, 3));
        Require(registrations.Count == 16 && registrations.Contains("[00:00:00.000] 256 100:268:rangbot:Countdown:1"),
            "supported builds must announce the independent producer's numbered layouts");
        foreach ((string build, string region) in new[]
        {
            ("2026.11.25.0000.0000", "Global"), ("2026.11.03.0000.0000", "Chinese"),
            ("2026.11.25.0000.0000", "Korean"), ("2026.09.14.0000.0000", "TC"),
        })
        {
            IReadOnlyList<string> memoryRegistrations = new FfxivPacketLogs(build, null, region).MemoryRegistrations(new DateTime(2026, 11, 3));
            Require(memoryRegistrations.Contains("[00:00:00.000] 256 100:260:rangbot:InCombat:1")
                && memoryRegistrations.Contains("[00:00:00.000] 256 100:265:rangbot:ContentFinderSettings:1")
                && memoryRegistrations.Contains("[00:00:00.000] 256 100:261:rangbot:CombatantMemory:1") == (region != "TC"),
                "register shared memory formats in Global, Chinese and Korean while leaving TC unchanged");
        }
        Require(new FfxivPacketLogs(null, null).Registrations(DateTime.Now).Count == 0,
            "an unknown build must not announce packet layouts");
        Require(new FfxivPacketLogs(null, null).MemoryRegistrations(DateTime.Now).Count == 0,
            "an unknown build must not announce memory layouts");
        byte[] rsv = ServerPacket(834, 1080);
        byte[] value = System.Text.Encoding.UTF8.GetBytes("字:句\n");
        BitConverter.GetBytes(value.Length).CopyTo(rsv, 32);
        System.Text.Encoding.UTF8.GetBytes("_rsv_test").CopyTo(rsv, 36);
        value.CopyTo(rsv, 84);
        Require(tc.Decode(0, rsv).Single().EndsWith("262 106:tc:00000008:_rsv_test:字:句\\n", StringComparison.Ordinal),
            "RSV must preserve locale, original byte count, and escaped value");
        byte[] koreanRsv = (byte[])rsv.Clone();
        BitConverter.GetBytes((ushort)360).CopyTo(koreanRsv, 18);
        Require(new FfxivPacketLogs("2026.11.25.0000.0000", "ko", "Korean").Decode(0, koreanRsv).Single()
            .EndsWith("262 106:ko:00000008:_rsv_test:字:句\\n", StringComparison.Ordinal),
            "the new Korean RSV consumer retains length, key and value offsets");
        tc.UpdateLocale("ko");
        Require(tc.Decode(0, rsv).Single().EndsWith("262 106:ko:00000008:_rsv_test:字:句\\n", StringComparison.Ordinal),
            "RSV must use the latest reported locale on the same decoder");
        tc.UpdateLocale(null);
        Require(tc.Decode(0, rsv).Single().EndsWith("262 106::00000008:_rsv_test:字:句\\n", StringComparison.Ordinal),
            "RSV must leave the locale blank when the source no longer reports it");
        Array.Clear(rsv, 36, 48);
        System.Text.Encoding.UTF8.GetBytes("_rsv:key").CopyTo(rsv, 36);
        byte[] delimiterValue = System.Text.Encoding.UTF8.GetBytes("A|B:C");
        BitConverter.GetBytes(delimiterValue.Length).CopyTo(rsv, 32);
        delimiterValue.CopyTo(rsv, 84);
        string networkRecord = tc.Decode(0, rsv).Single();
        Require(networkRecord.StartsWith("262|", StringComparison.Ordinal)
            && networkRecord.EndsWith("||00000005|_rsv:key|A|B:C|0", StringComparison.Ordinal),
            "use a lossless record form for a colon in the key and preserve delimiters in the value");
        Require(DateTimeOffset.TryParseExact(networkRecord.Split('|')[1], "O", CultureInfo.InvariantCulture,
                DateTimeStyles.None, out DateTimeOffset networkTimestamp) && networkTimestamp.ToUnixTimeMilliseconds() == 0,
            "the fallback timestamp must retain the packet epoch and a numeric offset");
        System.Text.Encoding.UTF8.GetBytes("_rsv:|key").CopyTo(rsv, 36);
        Require(tc.Decode(0, rsv, out _, out bool ambiguous).Count == 0 && ambiguous,
            "reject a key that neither record format can carry unambiguously");
        BitConverter.GetBytes(-1).CopyTo(rsv, 32);
        Require(tc.Decode(0, rsv).Count == 0, "negative RSV lengths must not read payload data");
    }

    private sealed class Repository(uint territory, bool running, string? version = null, int? detachAfterProcessReads = null) : IRepository
    {
        private bool attached = running;
        private int processReads;

        System.Diagnostics.Process? IRepository.GetCurrentFFXIVProcess()
        {
            System.Diagnostics.Process? observed = attached ? System.Diagnostics.Process.GetCurrentProcess() : null;
            if (++processReads == detachAfterProcessReads)
            {
                // Simulate the plugin detaching while the observed process is still alive.
                attached = false;
            }
            return observed;
        }
        uint IRepository.GetCurrentTerritoryID() => territory;
        string? IRepository.GetGameVersion() => version;
    }

    private sealed class FakePlugin(bool started, uint territory, bool running, string? version = null, int? detachAfterProcessReads = null)
    {
        public bool PluginStarted => started;
        public IRepository DataRepository { get; } = new Repository(territory, running, version, detachAfterProcessReads);
    }

    private sealed class StoppingPlugin
    {
        private int checks;
        public bool PluginStarted => ++checks == 1;
        public IRepository DataRepository { get; } = new Repository(134, true);
    }

    private interface IProximityRepository
    {
        public System.Diagnostics.Process GetCurrentFFXIVProcess();
        public uint GetCurrentTerritoryID();
        public uint GetCurrentPlayerID();
        public IReadOnlyList<Combatant> GetCombatantList();
    }

    private sealed record Combatant(uint ID, string Name, float PosX, float PosY);

    private sealed class ProximityRepository(IReadOnlyList<Combatant> combatants, uint playerId) : IProximityRepository
    {
        System.Diagnostics.Process IProximityRepository.GetCurrentFFXIVProcess() => System.Diagnostics.Process.GetCurrentProcess();
        uint IProximityRepository.GetCurrentTerritoryID() => 134;
        uint IProximityRepository.GetCurrentPlayerID() => playerId;
        IReadOnlyList<Combatant> IProximityRepository.GetCombatantList() => combatants;
    }

    private sealed class ProximityPlugin(IReadOnlyList<Combatant> combatants, uint playerId = 1)
    {
        public bool PluginStarted { get; } = true;
        public IProximityRepository DataRepository { get; } = new ProximityRepository(combatants, playerId);
    }

    private static void CheckProximity()
    {
        Combatant player = new(1, "Player", 10, 20);
        Combatant[] combatants = [new(2, "Dummy", 13, 24), player, new(3, "Dummy", 30, 20), new(4, "Other", 10, 20)];
        ProximityPlugin plugin = new(combatants);
        Require(FfxivProximity.TryGetDistance(plugin, "Dummy", "86") == 5, "distance must use the closest matching combatant in game coordinates");
        Require(FfxivProximity.TryGetDistance(plugin, "Dummy", "87") is null, "a different territory must not supply a distance");
        Require(FfxivProximity.TryGetDistance(plugin, "Missing", "86") is null, "a missing target must not produce a distance");
        Require(FfxivProximity.TryGetDistance(new ProximityPlugin([new(2, "Dummy", 0, 0)]), "Dummy", "86") is null, "a missing player must not produce a distance");
        Require(FfxivProximity.TryGetDistance(new ProximityPlugin([player, new(2, "Dummy", float.NaN, 0)]), "Dummy", "86") is null, "invalid positions must not produce a distance");
        Require(FfxivProximity.TryGetDistance(new ProximityPlugin([new(0xE0000000, "Unknown", 0, 0), new(2, "Dummy", 0, 0)], 0xE0000000), "Dummy", "86") is null, "the null actor sentinel must not identify a player");
    }

    private static void CheckPlayerSnapshot()
    {
        Require(LogShapeClassifier.IsPlayerStats("12|time|24|0")
            && LogShapeClassifier.IsPlayerStats("[12:00:00.000] PlayerStats 0C:24:0")
            && !LogShapeClassifier.IsPlayerStats("[12:00:00.000] ChatLog 00:0038::] PlayerStats 0C:24:0"),
            "only actual player-stat records invalidate an in-flight repository job read");
        InputBuffer buffer = new("act-1", 8, 200, () => 0);
        buffer.ObservePrimaryPlayer(0x10000001);
        Require(buffer.AddPlayerSnapshot(0x10000001, "Player", 23), "publish current repository player evidence");
        JsonNode? actual = JsonNode.Parse(buffer.Drain().Single().ToJson());
        JsonNode? expected = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "player-snapshot.json")));
        Require(JsonNode.DeepEquals(actual, expected), "player snapshots must use the shared engine wire fixture");
        Require(buffer.AddPlayerSnapshot(0x10000001, "Player", 23) && buffer.Drain().Count == 0,
            "unchanged polls must not republish current player evidence");
        Require(buffer.AddPlayerSnapshot(0x10000001, "Player", 24) && buffer.Drain().Count == 1,
            "stationary job changes must publish immediately");
        buffer.ClearTerritorySnapshots();
        buffer.ObservePrimaryPlayer(0x10000001);
        Require(buffer.AddPlayerSnapshot(0x10000001, "Player", 24) && buffer.Drain().Count == 1,
            "territory invalidation must republish unchanged player evidence");
        buffer.AddSourceLost();
        buffer.Drain();
        Require(!buffer.AddPlayerSnapshot(0x10000001, "Player", 24) && buffer.Drain().Count == 0,
            "a lost stream must not regain player readiness from a late snapshot");
    }

    private static void CheckInitialZone()
    {
        Require(FfxivSnapshot.TryGetTerritory(new FakePlugin(true, 134, true)) == "86", "snapshot must use the public repository and hexadecimal IDs");
        Require(FfxivSnapshot.TryGetTerritory(new FakePlugin(false, 134, true)) is null, "stopped plugins must not supply a zone");
        Require(FfxivSnapshot.TryGetTerritory(new FakePlugin(true, 0, true)) is null, "zero territory must remain unknown");
        Require(FfxivSnapshot.TryGetTerritory(new FakePlugin(true, 134, false)) is null, "a missing game process must remain unknown");
        Require(FfxivSnapshot.TryGetTerritory(new StoppingPlugin()) is null, "a plugin that stops during the query must not supply a zone");
        Require(FfxivSnapshot.TryGetTerritory(new FakePlugin(true, 134, true, detachAfterProcessReads: 1)) is null,
            "a detached process must not supply a territory even if it is still alive");
        Require(FfxivSnapshot.TryGetTerritory(new object()) is null, "incompatible plugins must remain unknown");
        InputBuffer buffer = new("act-1", 2, 100, () => 0);
        buffer.AddZoneSnapshot("000086");
        JsonNode? zone = JsonNode.Parse(buffer.Drain()[0].ToJson());
        Require(zone?["kind"]?.GetValue<string>() == "zoneSnapshot" && zone["zoneId"]?.GetValue<string>() == "86" && zone["sequence"]?.GetValue<int>() == 1, "snapshot must use the ordered wire format");
        JsonNode? shared = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "zone-snapshot.json")));
        Require(JsonNode.DeepEquals(zone, shared), "the host snapshot must match the shared wire fixture");
        Require(!buffer.HasLostInput, "a snapshot must not mark input as lost");
        buffer.AddSourceLost();
        Require(buffer.HasLostInput, "source loss must invalidate a pending snapshot");
        try
        {
            buffer.AddZoneSnapshot("0");
            throw new InvalidOperationException("A zero territory was accepted.");
        }
        catch (ArgumentException)
        {
            // Invalid snapshots must never reach the input stream.
        }
    }

    private static void CheckGameVersion()
    {
        const string build = "2026.11.25.0000.0000";
        string? version = FfxivSnapshot.TryGetGameVersion(new FakePlugin(true, 0, true, build));
        Require(version == build, "an active public repository must supply the exact build before a territory is known");
        Require(FfxivSnapshot.TryGetGameVersion(new FakePlugin(false, 0, true, build)) is null, "a stopped plugin must not supply a build");
        Require(FfxivSnapshot.TryGetGameVersion(new FakePlugin(true, 0, false, build)) is null, "an inactive process must not supply a build");
        Require(FfxivSnapshot.TryGetGameVersion(new FakePlugin(true, 0, true, " ")) is null, "an unavailable build must stay unknown");
        Require(FfxivSnapshot.TryGetGameVersion(new StoppingPlugin()) is null, "a plugin that stops during the query must not supply a build");
        Require(FfxivSnapshot.TryGetGameVersion(new FakePlugin(true, 0, true, build, detachAfterProcessReads: 1)) is null,
            "a detached process must not supply a build even if it is still alive");
        FfxivSnapshot.GameMetadata stableMetadata = FfxivSnapshot.ReadGameMetadata(new FakePlugin(true, 134, true, build), readZone: true, readVersion: true);
        Require(stableMetadata.Zone == "86" && stableMetadata.Version == build && !stableMetadata.Detached,
            "separate Process objects for the same running game must still produce coherent metadata");
        // The process and territory reads complete before detachment, but the combined observation must be discarded.
        FfxivSnapshot.GameMetadata metadata = FfxivSnapshot.ReadGameMetadata(
            new FakePlugin(true, 134, true, build, detachAfterProcessReads: 4), readZone: true, readVersion: true);
        Require(metadata.Detached && metadata.Process is null && metadata.Zone is null && metadata.Version is null,
            "detachment between metadata reads must discard the earlier territory");
        Require(FfxivSnapshot.ReadGameMetadata(new FakePlugin(true, 134, false), readZone: false, readVersion: false).Detached,
            "a started repository can confirm no attached process without reading build or territory");
        Require(!FfxivSnapshot.ReadGameMetadata(new object(), readZone: false, readVersion: false).Detached
            && !FfxivSnapshot.ReadGameMetadata(new StoppingPlugin(), readZone: false, readVersion: false).Detached,
            "unavailable repository reads must not be treated as an observed detach");
        InputBuffer buffer = new("act-1", 3, 100, () => 42);
        buffer.AddLog(false, "before");
        Require(buffer.AddGameVersion(version!), "the repository observation must fit the ordered input buffer");
        buffer.AddTick();
        IReadOnlyList<InputEvent> events = buffer.Drain();
        InputEvent observed = events[1];
        Require(observed.Sequence == 2 && observed.ElapsedMs == 42 && observed.Imported == false && observed.Kind == "overlayEvent", "game versions must share live input ordering");
        JsonNode? payload = JsonNode.Parse(observed.Payload!);
        Require(payload?["type"]?.GetValue<string>() == "GameVersion" && payload["gameVersion"]?.GetValue<string>() == build, "game versions must match the overlay event contract");
    }

    private static void CheckCallbackLineSelection()
    {
        const string original = "20|timestamp|original fields";
        const string display = "[12:00:00.000] StartsCasting 14:display fields";
        Require(LogShapeClassifier.SelectCallbackLine(original, display, null, out LogShape shape) == original
            && shape == LogShape.NetworkCast, "use the original network record once when both representations exist");
        Require(LogShapeClassifier.SelectCallbackLine("unrelated input", display, null, out shape) == display
            && shape == LogShape.ParsedCast, "fall back when the original record is not a numbered candidate");
        Require(LogShapeClassifier.SelectCallbackLine(display, null, null, out shape) == display
            && shape == LogShape.ParsedCast, "a parsed original remains usable when the display field is absent");
        const string chat = "00|timestamp|0038||private text|checksum";
        const string displayChat = "[12:00:00.000] ChatLog 00:0038::test command";
        ChatFilter? filter = ChatFilter.Parse("[{\"code\":\"0038\",\"mode\":\"exact\",\"text\":\"test command\"}]");
        Require(filter is not null && LogShapeClassifier.SelectCallbackLine(chat, displayChat, filter, out shape) == chat
            && shape == LogShape.Other, "display text must not bypass the original chat filter");
    }

    private static void CheckSimpleChatPatterns()
    {
        const string rules = """
            [{"code":"001D","mode":"regex","text":".*나무인형에게 공손하게 인사합니다\\.?"},
             {"code":"0044","mode":"regex","text":"No more games!.*?"}]
            """;
        using ChatFilter filter = ChatFilter.Parse(rules) ?? throw new InvalidOperationException("Simple chat patterns must connect.");
        Require(filter.Matches("001d", "나무인형에게 공손하게 인사합니다")
            && filter.Matches("001D", "Player가 나무인형에게 공손하게 인사합니다.")
            && !filter.Matches("001D", "나무인형에게 공손하게 인사합니다..")
            && filter.Matches("0044", "No more games!")
            && filter.Matches("0044", "No more games!\u0085extra")
            && !filter.Matches("0044", "prefix No more games!"), "simple patterns must match the whole field");
        foreach (char newline in "\r\n\u2028\u2029")
        {
            Require(!filter.Matches("001D", $"Player{newline}나무인형에게 공손하게 인사합니다.")
                && !filter.Matches("0044", $"No more games!{newline}"), "JavaScript dots exclude all four line terminators");
        }
    }

    private static void CheckChatFilters()
    {
        string shared = File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "chat-rules.json"));
        ChatFilter sharedFilter = ChatFilter.Parse(shared) ?? throw new InvalidOperationException("The shared filter fixture was rejected.");
        Require(sharedFilter.Matches("0038", "rangbot start") && sharedFilter.Matches("001D", "Player가 나무인형을 쿡쿡 찌릅니다."), "shared rules must match both forms");
        Require(sharedFilter.Matches("0038", "rangbot probe extra") && !sharedFilter.Matches("0038", "other rangbot probe"), "prefix rules must match only from the beginning");
        const string json = "[{\"code\":\"0038\",\"mode\":\"exact\",\"text\":\"test command\"},{\"code\":\"001D\",\"mode\":\"suffix\",\"text\":\"dummy.\"}]";
        ChatFilter filter = ChatFilter.Parse(json) ?? throw new InvalidOperationException("Valid chat filters were rejected.");
        Require(filter.Matches("0038", "test command") && filter.Matches("001d", "Player greets dummy."), "exact and suffix filters must match their codes");
        Require(!filter.Matches("0038", "private text") && !filter.Matches("0039", "test command"), "unmatched chat must not pass");
        ChatFilter regexFilter = ChatFilter.Parse("""[{"code":"001D","mode":"regex","text":".*나무인형에게 공손하게 인사합니다\\.|wave[.!]"}]""")
            ?? throw new InvalidOperationException("The regex filter was rejected.");
        Require(regexFilter.Matches("001d", "Player가 나무인형에게 공손하게 인사합니다.") && regexFilter.Matches("001D", "wave!"),
            "the host must evaluate escaped literals and alternatives as regex");
        Require(!regexFilter.Matches("0038", "wave!") && !regexFilter.Matches("001D", "wave!\n")
            && !regexFilter.Matches("001D", "a wave!") && !regexFilter.Matches("001D", "wave! extra")
            && !regexFilter.Matches("001D", "Player가 나무인형에게 공손하게 인사합니다!"),
            "regex rules must check the code, the whole field, and escaped punctuation");
        Require(ChatFilter.Parse("""[{"code":"001D","mode":"regex","text":"("}]""") is null, "invalid regex must be rejected");
        Require(ChatFilter.Parse("""[{"code":"001D","mode":"regex","text":")|(?:"}]""") is null,
            "malformed regex must not be able to escape the whole-field wrapper");
        ChatFilter whitespaceFilter = ChatFilter.Parse("""[{"code":"001D","mode":"regex","text":"a\\sb"}]""")
            ?? throw new InvalidOperationException("The ECMAScript whitespace filter was rejected.");
        Require(whitespaceFilter.Matches("001D", "a\u00A0b") && whitespaceFilter.Matches("001D", "a\uFEFFb"),
            "ECMAScript whitespace must include NBSP and BOM");
        using ChatFilter referenceFilter = ChatFilter.Parse("""[{"code":"001D","mode":"regex","text":"(?:(a)|(b))+\\1|(?<word>x)\\k<word>"}]""")
            ?? throw new InvalidOperationException("The backreference filter was rejected.");
        Require(referenceFilter.Matches("001D", "ab") && !referenceFilter.Matches("001D", "aba")
            && referenceFilter.Matches("001D", "xx"), "backreferences must use JavaScript capture semantics");
        using ChatFilter legacyEscapeFilter = ChatFilter.Parse("""[{"code":"001D","mode":"regex","text":"(?i:\\k)|(?i:[\\k])x|\\\\k"}]""")
            ?? throw new InvalidOperationException("The legacy identity escape filter was rejected.");
        Require(legacyEscapeFilter.Matches("001D", "K") && legacyEscapeFilter.Matches("001D", "Kx")
            && legacyEscapeFilter.Matches("001D", @"\k"),
            "the legacy identity escape must fold case without changing a literal backslash");
        ChatFilter modifierFilter = ChatFilter.Parse("""[{"code":"001D","mode":"regex","text":".*\\b(?i:wave)\\b.*|.*\\Bwave.*|\\b."}]""")
            ?? throw new InvalidOperationException("The modifier filter was rejected.");
        Require(modifierFilter.Matches("001D", "a WAVE!") && modifierFilter.Matches("001D", "prewave")
            && !modifierFilter.Matches("001D", "preWAVE") && !modifierFilter.Matches("001D", "İ"),
            "word boundaries and inline modifiers must match ECMAScript");
        ChatFilter escapedFilter = ChatFilter.Parse("""[{"code":"001D","mode":"regex","text":"\\\\1|[\\b]"}]""")
            ?? throw new InvalidOperationException("The escaped literal filter was rejected.");
        Require(escapedFilter.Matches("001D", @"\1") && escapedFilter.Matches("001D", "\b"),
            "literal escapes and character classes must not be mistaken for unsupported constructs");
        ChatFilter slowFilter = ChatFilter.Parse("""[{"code":"001D","mode":"regex","text":"(a+)+b"}]""")
            ?? throw new InvalidOperationException("The slow regex filter was rejected.");
        string longNonMatch = new string('a', 4000) + "bx";
        Stopwatch timer = Stopwatch.StartNew();
        Require(!slowFilter.Matches("001D", longNonMatch) && timer.Elapsed < TimeSpan.FromSeconds(1),
            "a slow regex must respect the callback time budget");
        Require(slowFilter.Matches("001D", "aab"), "a timeout must leave the compiled pattern reusable");
        slowFilter.Dispose();
        Require(!slowFilter.Matches("001D", "aab") && referenceFilter.Matches("001D", "xx"),
            "disposing one subscription must leave another subscription usable");
        string slowInput = new string('a', 100) + "b";
        ChatFilter literalAfterRegex = ChatFilter.Parse(
            $$"""[{"code":"001D","mode":"regex","text":"(a+)+$"},{"code":"001D","mode":"exact","text":"{{slowInput}}"}]""")
            ?? throw new InvalidOperationException("The mixed filter was rejected.");
        Require(literalAfterRegex.Matches("001D", slowInput), "a slow regex must not suppress an independent literal rule");
        JsonNode bow = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "summerford-bow.json")))!;
        ChatFilter bowFilter = ChatFilter.Parse("[" + bow["rule"]!.ToJsonString() + "]")
            ?? throw new InvalidOperationException("The Summerford bow filter was rejected.");
        foreach (JsonNode? sample in bow["samples"]!.AsArray())
        {
            string code = sample!["code"]!.GetValue<string>();
            string text = sample["text"]!.GetValue<string>();
            Require(bowFilter.Matches(code, text) == sample["matches"]!.GetValue<bool>(), $"Unexpected Summerford bow match for {code}: {text}");
        }
        Require(ChatFilter.Parse("[{\"code\":\"0038\",\"mode\":\"suffix\",\"text\":\"\"}]") is null, "empty suffixes must be rejected");
        Require(ChatFilter.Parse("not json") is null, "malformed filters must be rejected");
        Require(ChatFilter.Prepare("[{}]", out string failure) is null && failure == "ChatFilter[0]: InvalidRule",
            "invalid filter diagnostics must identify the rejected rule");
        Require(ChatFilter.Prepare("""[{"code":"0038","mode":"exact","text":"ok"},{"code":"001D","mode":"regex","text":"(private"}]""", out failure) is null
            && failure.StartsWith("ChatFilter[1]: ", StringComparison.Ordinal) && !failure.Contains("private", StringComparison.Ordinal),
            "regex failures must identify the rule without exposing text");
        using ChatFilter? emptyFilter = ChatFilter.Prepare("[]", out failure);
        Require(emptyFilter is not null && failure == string.Empty,
            "encounters with no chat rules must connect without a preparation error");
        Require(ChatFilter.Parse("[{\"code\":1234,\"mode\":\"exact\",\"text\":\"value\"}]") is null, "non-string rule fields must be rejected");
        Require(ChatFilter.Parse("[{\"code\":\"XYZ\",\"mode\":\"exact\",\"text\":\"value\"}]") is null, "non-hex codes must be rejected");
        Require(ChatFilter.Parse("[{\"code\":\"0038\",\"mode\":\"exact\",\"text\":\"value\",\"extra\":\"ignored\"}]") is null, "unknown fields must be rejected");
        Require(ChatFilter.Parse("[{\"code\":\"0038\",\"mode\":\"exact\",\"mode\":\"suffix\",\"text\":\"value\"}]") is null, "duplicate fields must be rejected");
        Require(ChatFilter.Parse(new string(' ', 65537)) is null, "oversized filter payloads must be rejected");
        string many = "[" + string.Join(",", Enumerable.Repeat("{\"code\":\"0038\",\"mode\":\"exact\",\"text\":\"x\"}", 257)) + "]";
        Require(ChatFilter.Parse(many) is null, "too many rules must be rejected");
    }

    private static void CheckOverlayScale()
    {
        Require(OverlayScale.TryGetSize("75", out System.Drawing.Size small) && small == new System.Drawing.Size(285, 330), "75 percent must preserve the frame aspect ratio");
        Require(OverlayScale.TryGetSize("150", out System.Drawing.Size large) && large == new System.Drawing.Size(570, 660), "150 percent must preserve the frame aspect ratio");
        Require(!OverlayScale.TryGetSize("0", out _) && !OverlayScale.TryGetSize("125.5", out _) && !OverlayScale.TryGetSize("999999999999999999999999", out _), "unsupported and overflowing scales must fail closed");
    }

    private static void CheckOverlayPositions()
    {
        System.Drawing.Rectangle display = new(-1920, 0, 1920, 1080);
        Require(OverlayPosition.IsVisible(new System.Drawing.Rectangle(-1300, 200, 380, 440), display), "negative monitor coordinates must be supported");
        Require(OverlayPosition.IsVisible(new System.Drawing.Rectangle(-32, 100, 380, 440), display), "32 pixels of visible width must be accepted");
        Require(!OverlayPosition.IsVisible(new System.Drawing.Rectangle(-31, 100, 380, 440), display), "mostly off-screen overlays must not be restored");
        Require(!OverlayPosition.IsVisible(new System.Drawing.Rectangle(int.MaxValue, 100, 380, 440), display), "extreme coordinates must not overflow");
    }

    private static void CheckInputNotifications()
    {
        int notifications = 0;
        InputBuffer buffer = new("notifications", 2, 200, () => 0, available: () => notifications++);
        buffer.AddTick();
        Require(notifications == 0, "heartbeats must not schedule their own delivery loop");
        buffer.Drain();
        buffer.AddImportedLog("imported evidence");
        Require(notifications > 0, "an import batch must wake delivery before the next heartbeat");
        Require(buffer.Drain().Single().Kind == "overlayEvent", "the notified import must retain its batch protocol");
        buffer.AddLog(false, "first");
        buffer.AddLog(false, "second");
        int beforeOverflow = notifications;
        buffer.AddLog(false, "overflow");
        Require(notifications > beforeOverflow, "overflow must notify the terminal source loss");
        InputEvent loss = buffer.Drain().Single();
        Require(loss.Kind == "sourceLost" && loss.Sequence == 5, "notification must not change input sequence or overflow semantics");
        int beforeRetry = notifications;
        buffer.RetrySourceLost(loss);
        Require(notifications == beforeRetry, "transport failure retries must wait for the heartbeat instead of spinning");
        Require(ReferenceEquals(buffer.Drain().Single(), loss), "the retry must preserve the terminal record");
    }

    private static void CheckOverflowAndRecovery()
    {
        long time = 0;
        InputBuffer buffer = new("act-1", 2, 100, () => time++);
        buffer.AddLog(false, "first");
        buffer.AddLog(true, "second");
        buffer.AddTick();
        Require(!buffer.AddLog(false, "late log") && !buffer.AddImportedLog("late import"),
            "late callbacks must not append behind source loss");
        buffer.AddSourceLost();
        IReadOnlyList<InputEvent> loss = buffer.Drain();
        Require(loss.Count == 1 && loss[0].Kind == "sourceLost" && loss[0].Sequence == 3, "overflow must replace unseen inputs with loss");
        buffer.RetrySourceLost(loss[0]);
        buffer.RetrySourceLost(loss[0]);
        Require(ReferenceEquals(buffer.Drain().Single(), loss[0]), "retry must preserve the original loss without duplicating it");
        buffer.AddTick();
        Require(buffer.Drain().Count == 0, "draining source loss must not reopen the buffer");
        InputBuffer replacement = new("act-2", 2, 100, () => time++);
        Require(replacement.AddLog(false, "fresh zone"), "a new source must accept input");
        InputEvent recovered = replacement.Drain().Single();
        Require(recovered.SourceId == "act-2" && recovered.Sequence == 1 && recovered.Line == "fresh zone",
            "input must resume with a fresh source and sequence");
    }

    private static void CheckClockFailure()
    {
        long time = 10;
        InputBuffer buffer = new("act-1", 2, 100, () => time);
        buffer.AddLog(true, "imported");
        time = 9;
        try
        {
            buffer.AddTick();
            throw new InvalidOperationException("A backwards clock was accepted.");
        }
        catch (InvalidOperationException error) when (error.Message.Contains("clock", StringComparison.Ordinal))
        {
            // The rejected input must not change the buffered sequence.
        }
        IReadOnlyList<InputEvent> remaining = buffer.Drain();
        Require(remaining.Count == 1 && remaining[0].Imported == true && remaining[0].Sequence == 1, "clock failure must preserve queued input");
    }

    private static void CheckOversizedLine()
    {
        InputBuffer buffer = new("act-1", 2, 3, () => 0);
        Require(buffer.AddLog(false, "old"), "the earlier line must be accepted");
        Require(!buffer.AddLog(false, "long"), "oversized input must be rejected");
        IReadOnlyList<InputEvent> events = buffer.Drain();
        Require(events.Count == 1 && events[0].Kind == "sourceLost" && events[0].Sequence == 2 && events[0].Line is null, "oversized input must discard unseen lines and signal loss");
    }

    private static void CheckControlInputs()
    {
        InputBuffer buffer = new("act-1", 2, 100, () => 0);
        buffer.AddReset();
        IReadOnlyList<InputEvent> events = buffer.Drain();
        Require(events.Count == 1 && events[0].Kind == "reset", "reset must be retained");
        Require(events[0].SourceId == "act-1" && events[0].Imported is null && events[0].Line is null, "control inputs must not carry a log line");
        buffer.AddSourceLost();
        Require(buffer.Drain()[0].Kind == "sourceLost", "explicit source loss must be delivered");
    }

    private static void CheckPositionQueryInput()
    {
        const string sourceId = "0123456789abcdef0123456789abcdef";
        PositionQueryRequest request = PositionQueryRequest.Parse(sourceId + "|2|2:0|1000|10000|0||10FF0001")
            ?? throw new InvalidOperationException("Position request did not parse.");
        Require(request.MaxAgeMs == 1000 && request.AcceptsSample(100, 1100)
            && !request.AcceptsSample(100, 1101) && !request.AcceptsSample(101, 100)
            && !request.AcceptsSample(-1, 0), "cache freshness includes its boundary but rejects stale and future samples");
        foreach (string invalidAge in new[] { "-1", "1.5", "9007199254740992", "", "word" })
        {
            Require(PositionQueryRequest.Parse(sourceId + "|2|query|" + invalidAge + "|10000|0||10FF0001") is null,
                "freshness must be a nonnegative JavaScript safe integer");
        }
        PositionQueryRequest immediate = PositionQueryRequest.Parse(sourceId + "|2|query|0|10000|0||10FF0001")
            ?? throw new InvalidOperationException("Zero-age requests must remain valid.");
        Require(immediate.AcceptsSample(100, 100) && !immediate.AcceptsSample(99, 100),
            "zero age requires a sample from the current instant");
        Require(request.ExpiresAtMs == 10000, "the source-clock deadline must reach acquisition unchanged");
        foreach (string invalidDeadline in new[] { "-1", "1.5", "9007199254740992", "", "word" })
        {
            Require(PositionQueryRequest.Parse(sourceId + "|2|query|1000|" + invalidDeadline + "|0||10FF0001") is null,
                "acquisition deadlines must be nonnegative JavaScript safe integers");
        }
        Require(!request.TryFormatReply(null, 0, out _), "unavailable samples cannot complete acquisition");
        PositionQueryRequest constrained = PositionQueryRequest.Parse(sourceId + "|2|query|1000|10000|500|heading,health|10FF0001")
            ?? throw new InvalidOperationException("Evidence requirements must parse.");
        Require(!constrained.AcceptsSample(499, 600) && constrained.AcceptsSample(500, 600),
            "the lower measurement bound is inclusive and independent of freshness");
        Dictionary<uint, Dictionary<string, string>> incomplete = new()
        {
            [0x10FF0001] = new() { ["PosX"] = "1", ["PosY"] = "2" },
        };
        Require(!constrained.TryFormatReply(incomplete, 500, out _), "coordinates alone do not satisfy required fields");
        incomplete[0x10FF0001]["Heading"] = "0";
        Require(!constrained.TryFormatReply(incomplete, 500, out _), "all required fields must belong to the sample");
        incomplete[0x10FF0001]["CurrentHP"] = "0";
        incomplete[0x10FF0001]["MaxHP"] = "100";
        Require(constrained.TryFormatReply(incomplete, 500, out _), "zero heading and zero current HP remain valid");
        foreach (string fields in new[] { "unknown", "heading,", ",health" })
        {
            Require(PositionQueryRequest.Parse(sourceId + "|2|query|1000|10000|0|" + fields + "|10FF0001") is null,
                "unknown and empty field names must not silently weaken requirements");
        }
        Require(PositionQueryRequest.Parse(sourceId + "|2|query|1000|10000|-1||10FF0001") is null
            && PositionQueryRequest.Parse(sourceId + "|2|query|1000|10000|0|heading|name:86:Dummy") is null,
            "invalid time bounds and position fields on distance selections must be rejected");
        InputBuffer distanceBuffer = new("act-1", 2, 1024, () => 0);
        Require(distanceBuffer.AddPositionQueryResult(request.FormatDistance(4.5, 0)), "queue a shared distance reply");
        InputEvent distanceInput = distanceBuffer.Drain().Single();
        JsonNode? distanceReply = JsonNode.Parse(distanceInput.Payload ?? "");
        JsonNode? distanceFixture = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "position-query-input.json")));
        Require(distanceInput.Kind == distanceFixture?["kind"]?.GetValue<string>()
            && distanceInput.SourceId == distanceFixture?["sourceId"]?.GetValue<string>()
            && distanceInput.Sequence == distanceFixture?["sequence"]?.GetValue<long>()
            && distanceInput.ElapsedMs == distanceFixture?["elapsedMs"]?.GetValue<long>()
            && JsonNode.DeepEquals(distanceReply?["requestId"], distanceFixture?["requestId"])
            && JsonNode.DeepEquals(distanceReply?["result"], distanceFixture?["result"]),
            "the shared distance reply must agree with the engine fixture after bridge normalization");
        Require(PositionQueryRequest.Parse(sourceId + "|2|2:0|1000|10000|0||10FF0001,10ff0001") is null, "duplicate actor IDs must be rejected");
        Require(PositionQueryRequest.Parse(sourceId + "|7|2:0:1|1000|10000|0||10FF0001")?.Id == "2:0:1"
            && PositionQueryRequest.Parse(sourceId + "|-1|2:0:1|1000|10000|0||10FF0001") is null,
            "ordering must be validated independently of the correlation token");
        PositionQueryRequest opaque = PositionQueryRequest.Parse(sourceId + "|7|query-A_1.2|1000|10000|0||10FF0001")
            ?? throw new InvalidOperationException("Opaque request ID did not parse.");
        Require(opaque.Id == "query-A_1.2" && opaque.Sequence == 7,
            "correlation IDs do not encode sequence or invocation numbers");
        foreach (string invalid in new[] { "-1", "1.5", "9007199254740992", "", "word" })
        {
            Require(PositionQueryRequest.Parse(sourceId + "|" + invalid + "|query-A|1000|10000|0||10FF0001") is null,
                "query order must be a nonnegative JavaScript safe integer");
        }
        foreach (string invalid in new[] { "", "quote\"", "line\n", "pipe|", new string('x', 129) })
        {
            Require(PositionQueryRequest.Parse(sourceId + "|7|" + invalid + "|1000|10000|0||10FF0001") is null,
                "query IDs must remain bounded and safe in the wire and JSON reply");
        }
        Require(PositionQueryRequest.Parse(sourceId + "|7|2:0:1|1000|10000|0||name:0086:Dummy: A|B")?.NamedTarget == ("86", "Dummy: A|B")
            && PositionQueryRequest.Parse(sourceId + "|7|2:0:1|1000|10000|0||name:0:Dummy") is null,
            "split the named selection without interpreting delimiters inside the exact name");
        InputBuffer buffer = new(sourceId, 4, 1024, () => 15);
        Dictionary<uint, Dictionary<string, string>> actors = new()
        {
            [0x10FF0001] = new() { ["PosX"] = "-1.5", ["PosY"] = "2.5", ["PosZ"] = "0", ["Heading"] = "0", ["CurrentHP"] = "0", ["MaxHP"] = "100" },
        };
        Require(buffer.AddPositionQueryResult(request.FormatReply(actors, 10)), "position reply must enter the ordered queue");
        InputEvent input = buffer.Drain().Single();
        Require(input.Kind == "positionQueryResult" && input.ElapsedMs == 15 && input.Sequence == 1, "reply must keep source order");
        JsonNode? reply = JsonNode.Parse(input.Payload ?? "");
        Require(reply?["requestId"]?.GetValue<string>() == "2:0"
            && reply["result"]?["positions"]?[0]?["sampledAtMs"]?.GetValue<int>() == 10
            && reply["result"]?["positions"]?[0]?["x"]?.GetValue<double>() == -1.5
            && reply["result"]?["positions"]?[0]?["z"]?.GetValue<double>() == 0
            && reply["result"]?["positions"]?[0]?["heading"]?.GetValue<double>() == 0
            && reply["result"]?["positions"]?[0]?["health"]?["current"]?.GetValue<uint>() == 0
            && reply["result"]?["positions"]?[0]?["health"]?["maximum"]?.GetValue<uint>() == 100,
            "reply must retain sample time, coordinates including zero height, zero heading, and zero current HP");
        actors[0x10FF0001]["Heading"] = "-1.5707963267948966";
        Require(JsonNode.Parse(request.FormatReply(actors, 10))?["result"]?["positions"]?[0]?["heading"]?.GetValue<double>() == -Math.PI / 2,
            "query headings retain ACT radians without changing orientation");
        foreach (string? heading in new string?[] { null, "", "NaN", "Infinity", "-Infinity", "invalid" })
        {
            if (heading is null)
            {
                actors[0x10FF0001].Remove("Heading");
            }
            else
            {
                actors[0x10FF0001]["Heading"] = heading;
            }
            JsonNode? sample = JsonNode.Parse(request.FormatReply(actors, 10))?["result"]?["positions"]?[0];
            Require(sample?["heading"] is null && sample?["x"]?.GetValue<double>() == -1.5,
                "missing or nonfinite heading must not discard valid coordinates");
        }
        actors[0x10FF0001]["CurrentHP"] = "101";
        JsonNode? invalidHealth = JsonNode.Parse(request.FormatReply(actors, 10))?["result"]?["positions"]?[0];
        Require(invalidHealth?["x"]?.GetValue<double>() == -1.5 && invalidHealth["health"] is null,
            "inconsistent HP must stay unavailable without suppressing valid coordinates");
        Require(JsonNode.Parse(request.FormatReply(null, 0))?["result"]?["kind"]?.GetValue<string>() == "unavailable",
            "unavailable snapshots must not invent coordinates");
        PositionQueryRequest discovery = PositionQueryRequest.Parse(sourceId + "|2|2:0|1000|10000|0||npc:43AF")
            ?? throw new InvalidOperationException("NPC selector did not parse.");
        foreach (string invalid in new[] { "0", "", "-1", "100000000", "xyz", "43AF,43B0" })
        {
            Require(PositionQueryRequest.Parse(sourceId + "|2|2:0|1000|10000|0||npc:" + invalid) is null,
                "invalid NPC kinds must be rejected");
        }
        Require(JsonNode.Parse(discovery.FormatReply(null, 0))?["result"]?["kind"]?.GetValue<string>() == "unavailable",
            "missing snapshots are not empty discoveries");
        Require(JsonNode.Parse(discovery.FormatReply(actors, 10))?["result"]?["positions"]?.AsArray().Count == 0,
            "a valid snapshot with no matching NPCs is empty");
        Require(JsonNode.Parse(discovery.FormatReply(actors, 10))?["result"]?["sampledAtMs"]?.GetValue<long>() == 10,
            "empty discoveries retain the actor table measurement time");
        actors[0x10FF0001]["BNpcID"] = "43af";
        actors[0x40000002] = new() { ["BNpcID"] = "43B0", ["PosX"] = "2", ["PosY"] = "3" };
        JsonArray? discovered = JsonNode.Parse(discovery.FormatReply(actors, 10))?["result"]?["positions"]?.AsArray();
        Require(discovered?.Count == 1 && discovered[0]?["bnpcId"]?.GetValue<uint>() == 17327
            && discovered[0]?["actorId"]?.GetValue<string>() == "10FF0001",
            "discovery filters hexadecimal memory IDs and returns numeric NPC kinds");
        actors[0x40000002]["BNpcID"] = "43AF";
        actors[0x40000002]["PosX"] = "NaN";
        Require(JsonNode.Parse(discovery.FormatReply(actors, 10))?["result"]?["kind"]?.GetValue<string>() == "unavailable",
            "an unreadable matching actor must not silently produce a partial discovery");
    }

    private static void CheckPositionQueryBatches()
    {
        const string prefix = "0123456789abcdef0123456789abcdef|2|2:0|1000|10000|0||";
        foreach (int count in new[] { 48, 629 })
        {
            uint[] ids = Enumerable.Range(1, count).Select(index => (uint)index).ToArray();
            string selection = string.Join(",", ids.Select(id => id.ToString("X8", CultureInfo.InvariantCulture)));
            PositionQueryRequest request = PositionQueryRequest.Parse(prefix + selection)
                ?? throw new InvalidOperationException("The native table query must not be limited to party size.");
            Dictionary<uint, Dictionary<string, string>> actors = ids.ToDictionary(id => id,
                _ => new Dictionary<string, string> { ["PosX"] = "1", ["PosY"] = "2" });
            JsonArray? positions = JsonNode.Parse(request.FormatReply(actors, 10))?["result"]?["positions"]?.AsArray();
            Require(positions?.Count == count, "the reply must retain every requested actor");
            Require(JsonNode.Parse(request.FormatReply(null, 0))?["result"]?["kind"]?.GetValue<string>() == "unavailable",
                "larger queries must still report missing snapshots explicitly");
        }
        string oversized = string.Join(",", Enumerable.Range(1, 630).Select(id => id.ToString("X8", CultureInfo.InvariantCulture)));
        Require(PositionQueryRequest.Parse(prefix + oversized) is null, "requests must stay within native table capacity");
    }

    private static void CheckConcurrentOrdering()
    {
        long time = 0;
        InputBuffer buffer = new("act-1", 128, 100, () => time++);
        Parallel.For(0, 100, index => buffer.AddLog(false, index.ToString(System.Globalization.CultureInfo.InvariantCulture)));
        IReadOnlyList<InputEvent> events = buffer.Drain();
        Require(events.Count == 100, "concurrent input must not be lost within capacity");
        for (int index = 0; index < events.Count; index++)
        {
            Require(events[index].Sequence == index + 1 && events[index].ElapsedMs == index, "order and clock must advance together");
        }
    }

    private static void CheckWireFormat()
    {
        JsonArray expected = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "ordered-input.json")))?.AsArray()
            ?? throw new InvalidOperationException("The shared input fixture is missing.");
        long time = 0;
        InputBuffer buffer = new("act-1", 2, 200, () => time++);
        buffer.AddLog(false, "01|2026-10-30T12:00:00.1234567+09:00|123|예시 \"A\"|0123456789abcdef");
        InputEvent first = buffer.Drain().Single();
        buffer.AddTick();
        InputEvent second = buffer.Drain().Single();
        buffer.AddSourceLost();
        InputEvent third = buffer.Drain().Single();
        InputEvent[] actual = [first, second, third];
        Require(expected.Count == actual.Length, "shared fixture length must match");
        for (int index = 0; index < actual.Length; index++)
        {
            Require(JsonNode.DeepEquals(expected[index], JsonNode.Parse(actual[index].ToJson())), "serialized input must match the shared fixture");
        }
    }

    private static void CheckOverlayInput()
    {
        // The same fixture exercises C# IPC serialization and TypeScript replay, including intact Int64 source tokens.
        JsonArray expected = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "overlay-input.json")))!.AsArray();
        long time = 0;
        InputBuffer buffer = new("overlay-fixture", 4, 4096, () => time);
        Require(buffer.AddOverlayEvent(false, expected[0]!["payload"]!.GetValue<string>()), "party payload must be queued");
        buffer.AddLog(false, expected[1]!["line"]!.GetValue<string>());
        time = 100;
        buffer.AddOverlayEvent(false, expected[2]!["payload"]!.GetValue<string>());
        time = 1100;
        buffer.AddTick();
        IReadOnlyList<InputEvent> actual = buffer.Drain();
        Require(actual.Count == expected.Count, "mixed payload/log/control inputs share one queue");
        for (int index = 0; index < actual.Count; index++)
        {
            Require(JsonNode.DeepEquals(expected[index], JsonNode.Parse(actual[index].ToJson())), "overlay IPC text must match the shared replay fixture");
        }
    }

    private static void CheckImportedLog()
    {
        InputBuffer buffer = new("import", 4, 256, () => 0);
        const string original = "00|timestamp|0038||한글 \"test\"|checksum";
        Require(buffer.AddImportedLog(original) && buffer.AddImportedLog("second"), "the import batch must fit the queue");
        Require(buffer.AddLog(false, "live") && buffer.AddImportedLog("third"), "live input must separate import batches");
        IReadOnlyList<InputEvent> events = buffer.Drain();
        Require(events.Count == 3 && events[1].Line == "live" && events[2].Payload?.Contains("third", StringComparison.Ordinal) == true,
            "flush imports before live input and at drain");
        InputEvent item = events[0];
        JsonNode? payload = JsonNode.Parse(item.Payload!);
        Require(item.Kind == "overlayEvent" && item.Imported == false && item.Line is null
            && payload?["type"]?.GetValue<string>() == "ImportedLogLines"
            && payload["logLines"]?[0]?.GetValue<string>() == original
            && payload["logLines"]?[1]?.GetValue<string>() == "second", "preserve the originals in order as evidence only");
        Require(buffer.AddImportedLog(new string('"', 80)) && buffer.AddImportedLog(new string('"', 80))
            && buffer.Drain().Count == 2, "split batches based on escaped JSON size");
        Require(buffer.AddImportedLog("discard me"), "accept the batch before loss");
        Require(!buffer.AddImportedLog(new string('x', 257)) && buffer.Drain().Single().Kind == "sourceLost",
            "oversized imports must signal loss instead of truncating the original");
    }

    private static void CheckOverlayInputBounds()
    {
        InputBuffer buffer = new("overlay-fixture", 1, 3, () => 0);
        Require(buffer.AddOverlayEvent(true, "{}"), "imported payload must retain its metadata");
        InputEvent imported = buffer.Drain().Single();
        Require(imported.Imported == true && imported.Payload == "{}" && imported.Line is null, "payloads must not be relabeled as numbered log lines");
        buffer.AddLog(false, "old");
        Require(!buffer.AddOverlayEvent(false, "long"), "oversized payload must signal loss");
        InputEvent lost = buffer.Drain().Single();
        Require(lost.Kind == "sourceLost" && lost.Payload is null && lost.Sequence == 3, "oversized payloads must discard unseen data without leaking its body");
        InputBuffer mixed = new("mixed-fixture", 1, 3, () => 0);
        mixed.AddOverlayEvent(false, "{}");
        mixed.AddTick();
        Require(mixed.Drain().Single().Kind == "sourceLost", "mixed queue overflow must also invalidate payloads");
        try
        {
            buffer.AddOverlayEvent(false, null!);
            throw new InvalidOperationException("Null overlay input was accepted.");
        }
        catch (ArgumentNullException)
        {
            // Rejected arguments must not consume the source sequence or queue an input.
            Require(buffer.Drain().Count == 0, "null payload rejection must preserve the queue");
        }
    }

    private static void CheckLargeAggroInput()
    {
        const uint local = 0x10000001;
        byte[] self = new byte[FfxivCombatantMemory.SnapshotSize];
        BitConverter.GetBytes(local).CopyTo(self, 0x78);
        Dictionary<uint, byte[]> actors = new() { [local] = self };
        (uint Actor, uint HateRate)[] entries = new (uint, uint)[31];
        for (int index = 0; index < entries.Length; index++)
        {
            uint id = 0x40000001u + (uint)index;
            byte[] actor = new byte[FfxivCombatantMemory.SnapshotSize];
            Array.Fill(actor, (byte)1, 0x30, 64); // All 64 name bytes require JSON escaping.
            BitConverter.GetBytes(id).CopyTo(actor, 0x78);
            BitConverter.GetBytes(local).CopyTo(actor, 0x2308);
            actor[0x90] = 2;
            for (int slot = 0; slot < 60; slot++)
            {
                int offset = 0x23B8 + slot * 16;
                BitConverter.GetBytes(ushort.MaxValue).CopyTo(actor, offset);
                BitConverter.GetBytes(ushort.MaxValue).CopyTo(actor, offset + 2);
                BitConverter.GetBytes(float.MaxValue).CopyTo(actor, offset + 4);
                BitConverter.GetBytes(uint.MaxValue).CopyTo(actor, offset + 8);
            }
            actors[id] = actor;
            entries[index] = (id, uint.MaxValue);
        }
        string? payload = FfxivEnmityHud.FormatEvent(FfxivAggroSnapshot.Format(entries, null, local, actors), "[]");
        InputBuffer buffer = new("large-aggro", 32, 16 * 1024, () => 0, maxOverlayCharacters: 256 * 1024);
        Require(payload is not null && payload.Length > 16 * 1024 && buffer.AddOverlayEvent(false, payload)
            && buffer.Drain().Single().Payload == payload, "pass a full aggro snapshot without truncating effects");
        Require(!buffer.AddLog(false, new string('x', 16 * 1024 + 1))
            && buffer.Drain().Single().Kind == "sourceLost", "leave the numbered-log limit in place");

        InputBuffer aggregate = new("text-budget", 3, 4, () => 0, maxOverlayCharacters: 10);
        Require(aggregate.AddOverlayEvent(false, "12345678") && aggregate.Drain().Count == 1,
            "draining a live queue must release its text budget");
        Require(aggregate.AddOverlayEvent(false, "12345678") && aggregate.AddLog(false, "1234")
            && !aggregate.AddOverlayEvent(false, "{}") && aggregate.Drain().Single().Kind == "sourceLost",
            "exceeding the total queue text budget must retire the source");
    }

    private static void CheckBroadcastInput()
    {
        const string message = """{"type":"BroadcastMessage","source":"test","msg":{"nested":[true,null,9223372036854775807]}}""";
        Require(BroadcastInput.IsValid(message)
            && BroadcastInput.IsValid("""{"msg":null,"source":"","type":"BroadcastMessage"}"""),
            "accept raw JSON messages without altering integer precision");
        Require(!BroadcastInput.IsValid("""{"type":"BroadcastMessage","source":"x","msg":{"__proto__":{}}}"""), "reject prototype keys");
        Require(!BroadcastInput.IsValid("""{"type":"BroadcastMessage","source":"x","msg":1e999}"""), "reject nonfinite numbers");
        Require(!BroadcastInput.IsValid("""{"type":"BroadcastMessage","source":null,"msg":0}"""), "reject a nonstring source");
        Require(!BroadcastInput.IsValid("""{"type":"BroadcastMessage","source":"x","source":"y","msg":0}"""), "reject duplicate envelope keys");
        Require(!BroadcastInput.IsValid(message + "{}"), "reject trailing objects");
    }

    private static void CheckLogShapes()
    {
        Require(LogShapeClassifier.ReadPrimaryPlayerId("02|time|10000001|Player|hash") == 0x10000001
            && LogShapeClassifier.ReadPrimaryPlayerId("[12:00:00.000] ChangePrimaryPlayer 02:E0000000:") == 0xE0000000
            && LogShapeClassifier.ReadPrimaryPlayerId("[12:00:00.000] ChatLog 00:0038::ChangePrimaryPlayer 02:10000001:Player") is null,
            "inspect only real primary-player records and preserve the unavailable sentinel");
        // Reuse producer-derived parser examples so expanding syntax support cannot leave the host dropping its inputs.
        JsonArray examples = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "protocol-log-examples.json")))!.AsArray();
        foreach (JsonNode? example in examples)
        {
            if (example!["name"]!.GetValue<string>() != "GameLog")
            {
                Require(LogShapeClassifier.Classify(example["line"]!.GetValue<string>()) != LogShape.Other, "every non-chat source example reaches the parser");
            }
        }
        // These opaque catalog entries have no guide examples; classify only their envelopes, never guessed payload fields.
        foreach (int type in new[] { 32, 249, 250, 251, 252, 253, 254 })
        {
            Require(LogShapeClassifier.Classify($"{type:D2}|anything") == LogShape.NonGameRecord, "opaque network records must not establish game input");
            Require(LogShapeClassifier.Classify($"[12:00:00.000] Opaque {type:X2}:anything") == LogShape.NonGameRecord, "opaque display records must not establish game input");
        }
        Require(LogShapeClassifier.Classify("256|anything") == LogShape.NonGameRecord,
            "line registration is forwarded without establishing game input");
        Require(LogShapeClassifier.Classify("255|anything") == LogShape.Other && LogShapeClassifier.Classify("[12:00:00.000] Unknown FF:anything") == LogShape.Other, "catalog gaps are not invented as supported types");
        Require(LogShapeClassifier.Classify("[]") == LogShape.Other && LogShapeClassifier.Classify("[12:00:00.000]") == LogShape.Other, "truncated display headers do not throw");
        Require(LogShapeClassifier.Classify("01|anything") == LogShape.NetworkZone, "network zone prefix");
        Require(LogShapeClassifier.Classify("11|anything") == LogShape.NetworkEncounter, "network party prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] PartyList 0B:0") == LogShape.NetworkEncounter, "parsed party prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] TargetIcon 1B:10000001:Player:0000:0000:00A9:0000:0000:0000") == LogShape.NetworkEncounter, "parsed head-marker prefix");
        Require(LogShapeClassifier.Classify("20|anything") == LogShape.NetworkCast, "network cast prefix");
        Require(LogShapeClassifier.Classify("26|anything") == LogShape.NetworkEncounter && LogShapeClassifier.Classify("30|anything") == LogShape.NetworkEncounter, "status network records reach the common parser");
        Require(LogShapeClassifier.Classify("[12:00:00.000] StatusAdd 1A:...") == LogShape.NetworkEncounter && LogShapeClassifier.Classify("[12:00:00.000] StatusRemove 1E:...") == LogShape.NetworkEncounter, "status display records reach the common parser");
        Require(LogShapeClassifier.Classify("[12:00:00.000] Chat: ] StatusAdd 1A:...") == LogShape.Other, "status-like chat does not bypass the chat filter");
        Require(LogShapeClassifier.Classify("[12:00:00.000] Territory 01:123:Zone") == LogShape.ParsedZone, "parsed zone prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] StartsCasting 14:... ") == LogShape.ParsedCast, "parsed cast prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] Chat: ] Territory 01:123") == LogShape.Other, "later text must not be treated as a record prefix");
        Require(LogShapeClassifier.Classify("21|anything") == LogShape.NetworkEncounter && LogShapeClassifier.Classify("27|anything") == LogShape.NetworkEncounter, "encounter records are forwarded");
        Require(LogShapeClassifier.Classify("12|anything") == LogShape.NetworkEncounter && LogShapeClassifier.Classify("[12:00:00.000] PlayerStats 0C:21:...") == LogShape.NetworkEncounter, "candidate player stats reach the engine");
        Require(LogShapeClassifier.Classify("[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player") == LogShape.NetworkEncounter, "parsed player identity reaches the engine");
        Require(LogShapeClassifier.Classify("[23:52:29.585] ActionEffect 15:...") == LogShape.NetworkEncounter && LogShapeClassifier.Classify("[23:52:29.585] AOEActionEffect 16:...") == LogShape.NetworkEncounter, "parsed action effects are forwarded");
        ChatFilter filter = ChatFilter.Parse("[{\"code\":\"0038\",\"mode\":\"exact\",\"text\":\"rangbot start\"},{\"code\":\"001D\",\"mode\":\"suffix\",\"text\":\"나무인형에게 공손하게 인사합니다.\"}]")!;
        Require(LogShapeClassifier.Classify("00|time|0038||rangbot start|hash", filter) == LogShape.MatchedGameLog, "a matching network echo is forwarded");
        Require(LogShapeClassifier.Classify("[23:52:34.000] ChatLog 00:0038::rangbot start", filter) == LogShape.MatchedGameLog, "the observed parsed echo is forwarded");
        Require(LogShapeClassifier.Classify("[12:00:00.000] ChatLog 00:001D::Test Player가 나무인형에게 공손하게 인사합니다.", filter) == LogShape.MatchedGameLog, "matching emotes are forwarded");
        Require(LogShapeClassifier.Classify("00|time|0038||private message|hash", filter) == LogShape.Other && LogShapeClassifier.Classify("00|time|0039||rangbot start|hash", filter) == LogShape.Other, "unrelated chat and other codes are not forwarded");
        Require(LogShapeClassifier.Classify("00|time|0038||rangbot start|hash") == LogShape.Other, "chat is blocked until filters are installed");
        Require(LogShapeClassifier.Classify("[12:00:00.000] ChatLog 00:0038::rangbot start") == LogShape.Other, "generic display routing must not bypass the chat filter");
        ChatFilter pipeFilter = ChatFilter.Parse("[{\"code\":\"0038\",\"mode\":\"exact\",\"text\":\"test|command\"}]")!;
        Require(LogShapeClassifier.Classify("00|time|0038||test|command|hash", pipeFilter) == LogShape.MatchedGameLog, "literal pipe text is matched as one field before the checksum");
        Require(LogShapeClassifier.Classify("00|time|0038||test|private|hash", pipeFilter) == LogShape.Other, "a partial match must not forward unrelated pipe text");
        Require(LogShapeClassifier.Classify("99|anything") == LogShape.Other && LogShapeClassifier.Classify(null) == LogShape.Other, "unknown inputs remain other");
    }

    private static void CheckInputStarted()
    {
        JsonNode? expected = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "input-started.json")));
        Require(JsonNode.DeepEquals(expected?[0], JsonNode.Parse(InputStarted.ToJson("act-1", "ko"))), "initial language must match the shared fixture");
        Require(JsonNode.DeepEquals(expected?[1], JsonNode.Parse(InputStarted.ToJson("act-2", null))), "missing language must be explicit");
    }

    private static void CheckSpikeCounts()
    {
        JsonNode? expected = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "spike-counts.json")));
        Require(JsonNode.DeepEquals(expected, JsonNode.Parse(SpikeCounts.ToJson(5, 2, 1, 2, 0, 0, PacketProfileStatus.Active, "act-1", "ko"))), "diagnostic message must match the shared fixture");
        JsonNode? undetected = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "spike-counts-undetected.json")));
        Require(JsonNode.DeepEquals(undetected, JsonNode.Parse(SpikeCounts.ToJson(5, 2, 1, 2, 0, 0, PacketProfileStatus.Active, "act-1", null))), "missing locale must clear a previous observation");
        Require(JsonNode.Parse(SpikeCounts.ToJson(5, 2, 1, 2, 0, 0, PacketProfileStatus.Active))?.AsObject().ContainsKey("gameLogLanguage") is false, "inactive sources must omit the observation");
    }

    private static void CheckSurfaceDescriptors()
    {
        const string live = """{"surface":"alerts","sourceId":"act-1","sequence":5,"frameId":6,"width":560,"height":440,"expiresMs":5000,"preview":false}""";
        SurfaceUpdate? frame = SurfaceUpdate.Parse(live);
        Require(frame is not null && !frame.Diagnostic && frame.CanPresent("act-1", 4, 5, 5, 2000) is true, "current live frame must be accepted");
        Require(frame?.CanPresent("act-2", 4, 5, 5, 2000) is null && frame?.CanPresent("act-1", 6, 6, 5, 2000) is null,
            "replaced sources and older frames must be ignored");
        Require(frame?.CanPresent("act-1", 4, 5, 5, 5000) is null, "expired frames must be ignored");
        Require(frame?.CanPresent("act-1", 4, 5, 5, 999) is false, "overlong lifetime must be rejected");
        Require(frame is { IsClear: false } && SurfaceUpdate.Parse(live.Replace("440", "2", StringComparison.Ordinal)) is { IsClear: true },
            "a clear frame remains valid without presenting live content");
        const string diagnostic = """{"surface":"diagnostic","sourceId":"diagnostic","sequence":0,"frameId":1,"width":560,"height":520,"expiresMs":null,"preview":true}""";
        Require(SurfaceUpdate.Parse(diagnostic) is { Diagnostic: true, Width: 560, Height: 520 }, "diagnostics must support configured window sizes");
        Require(SurfaceUpdate.Parse(diagnostic.Replace("true", "false", StringComparison.Ordinal)) is null, "diagnostic frames require preview mode");
        Require(SurfaceUpdate.Parse(diagnostic.Replace("null", "4000", StringComparison.Ordinal)) is null, "diagnostics use the host preview lifetime");
        Require(SurfaceUpdate.Parse(diagnostic.Replace("520", "2", StringComparison.Ordinal)) is null, "an empty diagnostic frame cannot be displayed");
        Require(SurfaceUpdate.Parse("{}") is null && SurfaceUpdate.Parse("{invalid") is null, "missing fields and malformed JSON must be rejected");
    }

    private static void Require(bool condition, string message)
    {
        if (!condition)
        {
            throw new InvalidOperationException(message);
        }
    }
}
