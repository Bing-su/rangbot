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
        CheckWireFormat();
        CheckLogShapes();
        CheckSpikeCounts();
        CheckOverlayMessages();
        CheckConcurrentOrdering();
        Console.WriteLine("Input buffer checks passed.");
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
        Require(LogShapeClassifier.Classify("20|anything") == LogShape.NetworkCast, "network cast prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] Territory 01:123:Zone") == LogShape.ParsedZone, "parsed zone prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] StartsCasting 14:... ") == LogShape.ParsedCast, "parsed cast prefix");
        Require(LogShapeClassifier.Classify("[12:00:00.000] Chat: ] Territory 01:123") == LogShape.Other, "later text must not be treated as a record prefix");
        Require(LogShapeClassifier.Classify("21|anything") == LogShape.NetworkEncounter && LogShapeClassifier.Classify("27|anything") == LogShape.NetworkEncounter, "encounter records are forwarded");
        Require(LogShapeClassifier.Classify("00|time|0038||testNetRegexTimeline|hash") == LogShape.NetworkTestEcho, "the test echo is forwarded");
        Require(LogShapeClassifier.Classify("[23:52:34.000] ChatLog 00:0038::testNetRegexTimeline") == LogShape.NetworkTestEcho, "the observed parsed test echo is forwarded");
        Require(LogShapeClassifier.Classify("00|time|0038||private message|hash") == LogShape.Other, "unrelated echo content remains private");
        Require(LogShapeClassifier.Classify("00|time|0039||testNetRegexTimeline|hash") == LogShape.Other, "other chat categories are not forwarded");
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
