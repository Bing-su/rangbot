using System.Text;
using Rangbot.Host;

if (args.Length != 1 || args[0] is not ("en" or "fr" or "de" or "ja" or "cn" or "ko" or "tc"))
{
    Console.Error.WriteLine("Provide a game-log locale: en, fr, de, ja, cn, ko or tc.");
    return 1;
}

// Capture times are relative. Use local midnight so records preserve the elapsed clock.
DateTimeOffset origin = new(new DateTime(2000, 1, 1, 0, 0, 0, DateTimeKind.Local));
long epoch = origin.ToUnixTimeMilliseconds();
// A positive local offset reaches the last representable display time before UTC does.
long finalLocalOffset = (long)TimeZoneInfo.Local.GetUtcOffset(DateTime.MaxValue).TotalMilliseconds;
long maximumElapsed = DateTimeOffset.MaxValue.ToUnixTimeMilliseconds() - Math.Max(0, finalLocalOffset) - epoch;
List<string> records = new();
PacketCapture.ReplayEvidence replay;
try
{
    using StreamReader input = new(Console.OpenStandardInput(), Encoding.UTF8);
    replay = PacketCapture.Replay(input, args[0], epoch, maximumElapsed, records);
    if (!replay.ProfileMatched)
    {
        throw new InvalidDataException($"No exact replay profile for {replay.Region} {replay.Build}.");
    }
}
catch (InvalidDataException error)
{
    Console.Error.WriteLine(error.Message);
    return 1;
}

foreach (string record in records)
{
    Console.WriteLine(record);
}
Console.Error.WriteLine(FormattableString.Invariant($"Decoder output: {replay.Produced} records from {replay.EmittingPackets} packets, {replay.NoOutput} emitted none, {replay.Rejected} rejected."));
foreach ((ushort opcode, int count) in replay.SilentOpcodes)
{
    Console.Error.WriteLine(FormattableString.Invariant($"No decoder output: opcode {opcode}, packets {count}."));
}
foreach ((ushort opcode, int count) in replay.RejectedOpcodes)
{
    Console.Error.WriteLine(FormattableString.Invariant($"Decoder rejected payload or frame: opcode {opcode}, packets {count}."));
}
Console.Error.WriteLine(FormattableString.Invariant($"Read {replay.Packets} packets; skipped {replay.UnknownOpcode} unknown opcode, {replay.LengthMismatch} length mismatch, {replay.Truncated} truncated. Region source: {replay.RegionSource}."));
return 0;
