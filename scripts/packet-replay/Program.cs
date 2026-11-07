using System.Buffers.Binary;
using System.Text.Json;
using Rangbot.Host;

// Capture metadata is validated upstream; the decoder bounds every field by the retained prefix.
ReplayRequest request = JsonSerializer.Deserialize<ReplayRequest>(Console.In.ReadToEnd())
    ?? throw new InvalidDataException("Missing replay input.");
FfxivPacketLogs decoder = new(request.Build, request.Locale, request.Region);
if (!decoder.HasProfile)
{
    throw new InvalidDataException("The host decoder has no matching build profile.");
}

// Capture times are relative. Use local midnight so records preserve the elapsed clock.
DateTimeOffset origin = new(new DateTime(2000, 1, 1, 0, 0, 0, DateTimeKind.Local));
long epoch = origin.ToUnixTimeMilliseconds();
// A positive local offset reaches the last representable display time before UTC does.
long finalLocalOffset = (long)TimeZoneInfo.Local.GetUtcOffset(DateTime.MaxValue).TotalMilliseconds;
long maximumElapsed = DateTimeOffset.MaxValue.ToUnixTimeMilliseconds() - Math.Max(0, finalLocalOffset) - epoch;
// Validate the clock before emitting any records so an out-of-range capture cannot look partially valid.
if (request.Packets.Any(packet => packet.Time < 0 || packet.Time > maximumElapsed))
{
    Console.Error.WriteLine("Capture elapsed time is outside the replay clock range.");
    return 1;
}
int emittedPackets = 0;
int rejectedPackets = 0;
SortedDictionary<ushort, int> silentOpcodes = new();
SortedDictionary<ushort, int> rejectedOpcodes = new();
foreach (ReplayPacket packet in request.Packets)
{
    byte[] bytes = Convert.FromHexString(packet.Hex);
    IReadOnlyList<string> lines = decoder.DecodeCaptured(epoch + packet.Time, bytes, out string? overlayEvent, out bool rejected);
    if (rejected)
    {
        rejectedPackets++;
    }
    if (overlayEvent is not null || lines.Count != 0)
    {
        emittedPackets++;
    }
    else if (bytes.Length >= 20)
    {
        // Report opcode counts without exposing captured header or payload data.
        ushort opcode = BinaryPrimitives.ReadUInt16LittleEndian(bytes.AsSpan(18));
        SortedDictionary<ushort, int> counts = rejected ? rejectedOpcodes : silentOpcodes;
        counts[opcode] = counts.GetValueOrDefault(opcode) + 1;
    }
    if (overlayEvent is not null)
    {
        Console.WriteLine(overlayEvent);
    }
    foreach (string line in lines)
    {
        Console.WriteLine(line);
    }
}
int silentPackets = request.Packets.Length - emittedPackets - rejectedPackets;
Console.Error.WriteLine(FormattableString.Invariant($"Decoder output: {emittedPackets} emitted records, {silentPackets} emitted none, {rejectedPackets} rejected."));
foreach ((ushort opcode, int count) in silentOpcodes)
{
    Console.Error.WriteLine(FormattableString.Invariant($"No decoder output: opcode {opcode}, packets {count}."));
}
foreach ((ushort opcode, int count) in rejectedOpcodes)
{
    Console.Error.WriteLine(FormattableString.Invariant($"Decoder rejected payload or frame: opcode {opcode}, packets {count}."));
}
return 0;

internal sealed record ReplayRequest(string Build, string Locale, string Region, ReplayPacket[] Packets);
internal sealed record ReplayPacket(long Time, string Hex);
