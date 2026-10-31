using System.Text.Json.Nodes;
using Cactbot3.Host;

namespace Cactbot3.HostChecks;

internal static class Program
{
    private static void Main()
    {
        CheckOverflowAndRecovery();
        CheckClockFailure();
        CheckOversizedLine();
        CheckControlInputs();
        CheckInitialZone();
        CheckProcessSubscription();
        CheckProximity();
        CheckWireFormat();
        CheckLogShapes();
        CheckChatFilters();
        CheckSpikeCounts();
        CheckOverlayMessages();
        CheckOverlayPositions();
        CheckOverlayScale();
        CheckConcurrentOrdering();
        Console.WriteLine("Input buffer checks passed.");
    }

    private interface IRepository
    {
        public System.Diagnostics.Process? GetCurrentFFXIVProcess();
        public uint GetCurrentTerritoryID();
    }

    private delegate void ProcessChangedHandler(System.Diagnostics.Process? process);

    private interface IProcessEvents
    {
        public event ProcessChangedHandler ProcessChanged;
    }

    private sealed class ProcessEvents : IProcessEvents
    {
        public event ProcessChangedHandler? ProcessChanged;
        public void Raise() => ProcessChanged?.Invoke(null);
    }

    private sealed class ProcessPlugin(ProcessEvents events)
    {
        public IProcessEvents DataSubscription { get; } = events;
    }

    private static void CheckProcessSubscription()
    {
        ProcessEvents events = new();
        int calls = 0;
        FfxivProcessSubscription subscription = FfxivProcessSubscription.TryCreate(new ProcessPlugin(events), _ => calls++)
            ?? throw new InvalidOperationException("The process event was not subscribed.");
        events.Raise();
        Require(calls == 1, "process changes must reach the host callback");
        subscription.Dispose();
        subscription.Dispose();
        events.Raise();
        Require(calls == 1, "disposing must detach the process callback");
        Require(FfxivProcessSubscription.TryCreate(new object(), _ => { }) is null, "an unavailable event must fail closed");
    }

    private sealed class Repository(uint territory, bool running) : IRepository
    {
        System.Diagnostics.Process? IRepository.GetCurrentFFXIVProcess() => running ? System.Diagnostics.Process.GetCurrentProcess() : null;
        uint IRepository.GetCurrentTerritoryID() => territory;
    }

    private sealed class FakePlugin(bool started, uint territory, bool running)
    {
        public bool PluginStarted => started;
        public IRepository DataRepository { get; } = new Repository(territory, running);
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
        const string source = "0123456789abcdef0123456789abcdef";
        ProximityRequest? request = ProximityRequest.Parse(source + ":12:0086:Dummy:Name");
        Require(request is not null && request.WatchId == 12 && request.ZoneId == "86" && request.TargetName == "Dummy:Name", "requests must preserve target names and normalize territory");
        Require(ProximityRequest.Parse(source + ":0:86:Dummy") is null && ProximityRequest.Parse(source + ":12:0:Dummy") is null
            && ProximityRequest.Parse(source + ":12:86:") is null && ProximityRequest.Parse("other:12:86:Dummy") is null, "invalid proximity requests must fail closed");
        InputBuffer buffer = new("act-1", 2, 100, () => 0);
        buffer.AddProximity(1, 4.5);
        JsonNode? wire = JsonNode.Parse(buffer.Drain()[0].ToJson());
        JsonNode? fixture = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "proximity-input.json")));
        Require(JsonNode.DeepEquals(wire, fixture), "a proximity result must match the shared wire fixture");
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

    private static void CheckInitialZone()
    {
        Require(FfxivSnapshot.TryGetTerritory(new FakePlugin(true, 134, true)) == "86", "snapshot must use the public repository and hexadecimal IDs");
        Require(FfxivSnapshot.TryGetTerritory(new FakePlugin(false, 134, true)) is null, "stopped plugins must not supply a zone");
        Require(FfxivSnapshot.TryGetTerritory(new FakePlugin(true, 0, true)) is null, "zero territory must remain unknown");
        Require(FfxivSnapshot.TryGetTerritory(new FakePlugin(true, 134, false)) is null, "a missing game process must remain unknown");
        Require(FfxivSnapshot.TryGetTerritory(new StoppingPlugin()) is null, "a plugin that stops during the query must not supply a zone");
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

    private static void CheckChatFilters()
    {
        string shared = File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "chat-rules.json"));
        ChatFilter sharedFilter = ChatFilter.Parse(shared) ?? throw new InvalidOperationException("The shared filter fixture was rejected.");
        Require(sharedFilter.Matches("0038", "testNetRegexTimeline") && sharedFilter.Matches("001D", "Player가 나무인형을 쿡쿡 찌릅니다."), "shared rules must match both forms");
        Require(sharedFilter.Matches("0038", "cactbot lang extra") && !sharedFilter.Matches("0038", "other cactbot lang"), "prefix rules must match only from the beginning");
        const string json = "[{\"code\":\"0038\",\"mode\":\"exact\",\"text\":\"test command\"},{\"code\":\"001D\",\"mode\":\"suffix\",\"text\":\"dummy.\"}]";
        ChatFilter filter = ChatFilter.Parse(json) ?? throw new InvalidOperationException("Valid chat filters were rejected.");
        Require(filter.Matches("0038", "test command") && filter.Matches("001d", "Player greets dummy."), "exact and suffix filters must match their codes");
        Require(!filter.Matches("0038", "private text") && !filter.Matches("0039", "test command"), "unmatched chat must not pass");
        Require(ChatFilter.Parse("[{\"code\":\"0038\",\"mode\":\"suffix\",\"text\":\"\"}]") is null, "empty suffixes must be rejected");
        Require(ChatFilter.Parse("not json") is null, "malformed filters must be rejected");
        Require(ChatFilter.Parse("[]") is not null, "encounters with no chat rules must connect");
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
        Require(!OverlayScale.IsSupportedSize(uint.MaxValue, uint.MaxValue), "oversized frame dimensions must be rejected");
    }

    private static void CheckOverlayPositions()
    {
        JsonNode? status = JsonNode.Parse(OverlayPosition.ToStatusJson(-1200, 45));
        Require(status?["kind"]?.GetValue<string>() == "positionStatus" && status["position"]?["left"]?.GetValue<int>() == -1200 && status["position"]?["top"]?.GetValue<int>() == 45, "position status must match the web protocol");
        System.Drawing.Rectangle display = new(-1920, 0, 1920, 1080);
        Require(OverlayPosition.IsVisible(new System.Drawing.Rectangle(-1300, 200, 380, 440), display), "negative monitor coordinates must be supported");
        Require(OverlayPosition.IsVisible(new System.Drawing.Rectangle(-32, 100, 380, 440), display), "32 pixels of visible width must be accepted");
        Require(!OverlayPosition.IsVisible(new System.Drawing.Rectangle(-31, 100, 380, 440), display), "mostly off-screen overlays must not be restored");
        Require(!OverlayPosition.IsVisible(new System.Drawing.Rectangle(int.MaxValue, 100, 380, 440), display), "extreme coordinates must not overflow");
    }

    private static void CheckOverflowAndRecovery()
    {
        long time = 0;
        InputBuffer buffer = new("act-1", 2, 100, () => time++);
        buffer.AddLog(false, "first");
        buffer.AddLog(true, "second");
        buffer.AddTick();
        IReadOnlyList<InputEvent> loss = buffer.Drain();
        Require(loss.Count == 1 && loss[0].Kind == "sourceLost" && loss[0].Sequence == 3, "overflow must replace unseen inputs with loss");
        buffer.AddLog(false, "fresh zone");
        IReadOnlyList<InputEvent> recovered = buffer.Drain();
        Require(recovered.Count == 1 && recovered[0].Sequence == 4 && recovered[0].Line == "fresh zone", "input must continue after loss");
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

    private static void CheckLogShapes()
    {
        Require(LogShapeClassifier.Classify("01|anything") == LogShape.NetworkZone, "network zone prefix");
        Require(LogShapeClassifier.Classify("11|anything") == LogShape.NetworkEncounter, "network party prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] PartyList 0B:0") == LogShape.NetworkEncounter, "parsed party prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] TargetIcon 1B:10000001:Player:0000:0000:00A9:0000:0000:0000") == LogShape.NetworkEncounter, "parsed head-marker prefix");
        Require(LogShapeClassifier.Classify("20|anything") == LogShape.NetworkCast, "network cast prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] Territory 01:123:Zone") == LogShape.ParsedZone, "parsed zone prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] StartsCasting 14:... ") == LogShape.ParsedCast, "parsed cast prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] Chat: ] Territory 01:123") == LogShape.Other, "later text must not be treated as a record prefix");
        Require(LogShapeClassifier.Classify("21|anything") == LogShape.NetworkEncounter && LogShapeClassifier.Classify("27|anything") == LogShape.NetworkEncounter, "encounter records are forwarded");
        Require(LogShapeClassifier.Classify("12|anything") == LogShape.NetworkEncounter && LogShapeClassifier.Classify("[12:00:00.000] PlayerStats 0C:21:...") == LogShape.NetworkEncounter, "candidate player stats reach the engine");
        Require(LogShapeClassifier.Classify("[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player") == LogShape.NetworkEncounter, "parsed player identity reaches the engine");
        Require(LogShapeClassifier.Classify("[23:52:29.585] ActionEffect 15:...") == LogShape.NetworkEncounter && LogShapeClassifier.Classify("[23:52:29.585] AOEActionEffect 16:...") == LogShape.NetworkEncounter, "parsed action effects are forwarded");
        ChatFilter filter = ChatFilter.Parse("[{\"code\":\"0038\",\"mode\":\"exact\",\"text\":\"testNetRegexTimeline\"},{\"code\":\"001D\",\"mode\":\"suffix\",\"text\":\"나무인형에게 공손하게 인사합니다.\"}]")!;
        Require(LogShapeClassifier.Classify("00|time|0038||testNetRegexTimeline|hash", filter) == LogShape.MatchedGameLog, "a matching network echo is forwarded");
        Require(LogShapeClassifier.Classify("[23:52:34.000] ChatLog 00:0038::testNetRegexTimeline", filter) == LogShape.MatchedGameLog, "the observed parsed echo is forwarded");
        Require(LogShapeClassifier.Classify("[12:00:00.000] ChatLog 00:001D::Test Player가 나무인형에게 공손하게 인사합니다.", filter) == LogShape.MatchedGameLog, "matching emotes are forwarded");
        Require(LogShapeClassifier.Classify("00|time|0038||private message|hash", filter) == LogShape.Other && LogShapeClassifier.Classify("00|time|0039||testNetRegexTimeline|hash", filter) == LogShape.Other, "unrelated chat and other codes are not forwarded");
        Require(LogShapeClassifier.Classify("00|time|0038||testNetRegexTimeline|hash") == LogShape.Other, "chat is blocked until filters are installed");
        Require(LogShapeClassifier.Classify("99|anything") == LogShape.Other && LogShapeClassifier.Classify(null) == LogShape.Other, "unknown inputs remain other");
    }

    private static void CheckSpikeCounts()
    {
        JsonNode? expected = JsonNode.Parse(File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "spike-counts.json")));
        Require(JsonNode.DeepEquals(expected, JsonNode.Parse(SpikeCounts.ToJson(5, 2, 1, 2, 0, 0))), "diagnostic message must match the shared fixture");
    }

    private static void CheckOverlayMessages()
    {
        byte[] header = [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 1, 124, 0, 0, 1, 184];
        string valid = "{\"sourceId\":\"act-1\",\"sequence\":5,\"expiresMs\":5000,\"image\":\"" + Convert.ToBase64String(header) + "\"}";
        OverlayMessage? message = OverlayMessage.Parse(valid, "act-1", 4, 2000);
        Require(message?.Image is not null && message.ExpiresMs == 5000, "valid frame header must be accepted");
        byte[] larger = [137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 1, 219, 0, 0, 2, 38];
        string scaled = "{\"sourceId\":\"act-1\",\"sequence\":5,\"expiresMs\":5000,\"image\":\"" + Convert.ToBase64String(larger) + "\"}";
        Require(OverlayMessage.Parse(scaled, "act-1", 4, 2000)?.Image is not null, "125 percent frame must be accepted");
        larger[23]++;
        string invalidSize = "{\"sourceId\":\"act-1\",\"sequence\":5,\"expiresMs\":5000,\"image\":\"" + Convert.ToBase64String(larger) + "\"}";
        Require(OverlayMessage.Parse(invalidSize, "act-1", 4, 2000) is null, "unsupported frame dimensions must be rejected");
        Require(OverlayMessage.Parse(valid, "act-2", 4, 2000) is null, "wrong source must be rejected");
        Require(OverlayMessage.Parse(valid, "act-1", 6, 2000) is null, "old sequence must be rejected");
        Require(OverlayMessage.Parse(valid, "act-1", 4, 5000) is null, "expired alert must be rejected");
        Require(OverlayMessage.Parse(valid, "act-1", 4, 999) is null, "overlong lifetime must be rejected");
        Require(OverlayMessage.Parse("{}", "act-1", 0, 0) is null, "missing fields must be rejected");
        Require(OverlayMessage.Parse("{invalid", "act-1", 0, 0) is null, "malformed JSON must be rejected");
        OverlayMessage? empty = OverlayMessage.Parse("{\"sourceId\":\"act-1\",\"sequence\":6,\"expiresMs\":null,\"image\":null}", "act-1", 5, 2000);
        Require(empty is not null && empty.Image is null, "empty display must be accepted");
        Require(OverlayMessage.Parse("{\"sourceId\":\"act-1\",\"sequence\":6,\"expiresMs\":5000,\"image\":\"aGVsbG8=\"}", "act-1", 5, 2000) is null, "non-PNG data must be rejected");
    }

    private static void Require(bool condition, string message)
    {
        if (!condition)
        {
            throw new InvalidOperationException(message);
        }
    }
}
