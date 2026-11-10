using System.Reflection.PortableExecutable;
using System.Security.Cryptography;
using Rangbot.Host;

namespace Rangbot.HostChecks;

internal static class ClientMemoryChecks
{
    internal static void Check(string path)
    {
        using FileStream stream = File.OpenRead(path);
        string hash = Convert.ToHexStringLower(SHA256.HashData(stream));
        stream.Position = 0;
        using PEReader image = new(stream);
        PEHeader header = image.PEHeaders.PEHeader ?? throw new InvalidDataException("Missing PE header.");
        byte[] headers = image.GetEntireImage().GetContent(0, header.SizeOfHeaders).ToArray();
        (int offset, int size) = FfxivMemoryLayout.FindTextSection(headers, header.SizeOfImage)
            ?? throw new InvalidDataException("Missing valid x64 executable .text section.");
        SectionHeader section = image.PEHeaders.SectionHeaders.Single(entry => entry.VirtualAddress == offset);
        // On disk, virtual zero-fill is absent; scan only bytes actually supplied by this section.
        byte[] code = image.GetSectionData(offset).GetContent(0, Math.Min(size, section.SizeOfRawData)).ToArray();
        (int Flag, int Settings)? finder = FfxivMemoryLayout.FindContentFinder(code, offset, header.SizeOfImage);
        (int Aggro, int Enmity)? tables = FfxivMemoryLayout.FindEnmityTables(code, offset, header.SizeOfImage);
        (string Name, int? Rva)[] references =
        [
            ("Combat", FfxivMemoryLayout.FindFlag(code, offset, header.SizeOfImage)),
            ("ContentFinderFlag", finder?.Flag),
            ("ContentFinderSettings", finder?.Settings),
            ("GaugeManager", FfxivMemoryLayout.FindGaugeManager(code, offset, header.SizeOfImage)),
            ("CombatantTable", FfxivMemoryLayout.FindCombatantTable(code, offset, header.SizeOfImage)),
            ("EnmityHud", FfxivMemoryLayout.FindEnmityHud(code, offset, header.SizeOfImage)),
            ("AggroTable", tables?.Aggro),
            ("EnmityTable", tables?.Enmity),
            ("TargetSystem", FfxivMemoryLayout.FindTargetSystem(code, offset, header.SizeOfImage)),
        ];
        Console.WriteLine($"SHA-256: {hash}");
        foreach ((string name, int? rva) in references)
        {
            Console.WriteLine(rva is int value ? $"{name}: RVA 0x{value:X}" : $"{name}: unavailable");
        }
        if (references.Any(reference => reference.Rva is null))
        {
            throw new InvalidDataException("Missing, ambiguous or out-of-image memory references.");
        }
        Console.WriteLine("Static memory references passed; runtime field layouts are not verified.");
    }
}
