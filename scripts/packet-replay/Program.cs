using System.Buffers.Binary;
using System.Text.Json;
using Rangbot.Host;

// The capture command validates TSV and sends only complete, profile-matched packets here.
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
int emittedPackets = 0;
SortedDictionary<ushort, int> silentOpcodes = new();
foreach (ReplayPacket packet in request.Packets)
{
    byte[] bytes = Convert.FromHexString(packet.Hex);
    IReadOnlyList<string> lines = decoder.Decode(epoch + packet.Time, bytes, out string? overlayEvent);
    // A layout match does not guarantee the decoder handles the packet's category.
    if (overlayEvent is not null || lines.Count != 0)
    {
        emittedPackets++;
    }
    else if (bytes.Length >= 20)
    {
        // Report opcode counts without exposing captured header or payload data.
        ushort opcode = BinaryPrimitives.ReadUInt16LittleEndian(bytes.AsSpan(18));
        silentOpcodes[opcode] = silentOpcodes.GetValueOrDefault(opcode) + 1;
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
Console.Error.WriteLine(FormattableString.Invariant($"Decoder output: {emittedPackets} packets emitted records, {request.Packets.Length - emittedPackets} emitted none."));
foreach ((ushort opcode, int count) in silentOpcodes)
{
    Console.Error.WriteLine(FormattableString.Invariant($"No decoder output: opcode {opcode}, packets {count}."));
}

internal sealed record ReplayRequest(string Build, string Locale, string Region, ReplayPacket[] Packets);
internal sealed record ReplayPacket(int Time, string Hex);
