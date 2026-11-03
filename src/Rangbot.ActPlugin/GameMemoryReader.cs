using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
using Rangbot.Host;

namespace Rangbot.ActPlugin;

internal sealed class GameMemoryReader(Process process, IntPtr? combatFlag, (IntPtr Flag, IntPtr Settings)? finder,
    IntPtr? gaugeManager, IntPtr? combatantTable, IntPtr? enmityHud, (IntPtr Aggro, IntPtr Enmity)? enmityTables,
    IntPtr? targetSystem, bool readGlobalLayout)
{
    private const uint ProcessVmRead = 0x0010;
    private const int MaximumCodeSize = 64 * 1024 * 1024;
    private IntPtr? partyManager;

    internal bool MatchesProcess(Process? current)
    {
        try
        {
            // A PID alone can be reused after the original process exits.
            return current is not null && !process.HasExited && !current.HasExited
                && process.Id == current.Id && process.StartTime == current.StartTime;
        }
        catch (Exception)
        {
            return false;
        }
    }

    internal static GameMemoryReader? TryCreate(Process process, bool readGlobalLayout)
    {
        try
        {
            ProcessModule? image = process.MainModule;
            if (image is null || !string.Equals(image.ModuleName, "ffxiv_dx11.exe", StringComparison.OrdinalIgnoreCase))
            {
                return null;
            }
            using SafeProcessHandle handle = OpenProcess(ProcessVmRead, false, process.Id);
            byte[] header = new byte[4096];
            if (!TryRead(handle, image.BaseAddress, header)
                || FfxivMemoryLayout.FindTextSection(header, image.ModuleMemorySize) is not (int offset, int size)
                || size > MaximumCodeSize)
            {
                return null;
            }
            byte[] code = new byte[size];
            if (!TryRead(handle, IntPtr.Add(image.BaseAddress, offset), code) || process.HasExited)
            {
                return null;
            }
            IntPtr? combat = FfxivMemoryLayout.FindFlag(code, offset, image.ModuleMemorySize) is int flagOffset
                ? IntPtr.Add(image.BaseAddress, flagOffset) : null;
            (IntPtr Flag, IntPtr Settings)? contentFinder =
                FfxivMemoryLayout.FindContentFinder(code, offset, image.ModuleMemorySize) is (int scope, int settings)
                    ? (IntPtr.Add(image.BaseAddress, scope), IntPtr.Add(image.BaseAddress, settings)) : null;
            IntPtr? gauge = readGlobalLayout && FfxivMemoryLayout.FindGaugeManager(code, offset, image.ModuleMemorySize) is int managerOffset
                ? IntPtr.Add(image.BaseAddress, managerOffset) : null;
            IntPtr? actors = readGlobalLayout && FfxivMemoryLayout.FindCombatantTable(code, offset, image.ModuleMemorySize) is int tableOffset
                ? IntPtr.Add(image.BaseAddress, tableOffset) : null;
            IntPtr? hud = readGlobalLayout && FfxivMemoryLayout.FindEnmityHud(code, offset, image.ModuleMemorySize) is int hudOffset
                ? IntPtr.Add(image.BaseAddress, hudOffset) : null;
            (IntPtr Aggro, IntPtr Enmity)? tables =
                readGlobalLayout && FfxivMemoryLayout.FindEnmityTables(code, offset, image.ModuleMemorySize) is (int aggroOffset, int enmityOffset)
                    ? (IntPtr.Add(image.BaseAddress, aggroOffset), IntPtr.Add(image.BaseAddress, enmityOffset)) : null;
            IntPtr? target = readGlobalLayout && FfxivMemoryLayout.FindTargetSystem(code, offset, image.ModuleMemorySize) is int targetOffset
                ? IntPtr.Add(image.BaseAddress, targetOffset) : null;
            return combat is null && contentFinder is null && !readGlobalLayout
                ? null : new GameMemoryReader(process, combat, contentFinder, gauge, actors, hud, tables, target, readGlobalLayout);
        }
        catch (Exception)
        {
            // Process exit, incompatible headers and denied reads leave the flag unavailable.
            return null;
        }
    }

    internal string? ReadEnmityHud()
    {
        try
        {
            if (enmityHud is not IntPtr root || process.HasExited)
            {
                return null;
            }
            using SafeProcessHandle handle = OpenProcess(ProcessVmRead, false, process.Id);
            string? snapshot = FfxivEnmityHud.Read((ulong)root.ToInt64(),
                (address, buffer) => TryRead(handle, new IntPtr((long)address), buffer));
            return process.HasExited ? null : snapshot;
        }
        catch (Exception)
        {
            return null;
        }
    }

    internal string? ReadParty(object plugin)
    {
        try
        {
            if (!readGlobalLayout || process.HasExited)
            {
                return null;
            }
            if (partyManager is null && FfxivSnapshot.TryGetPartyAddress(plugin) is IntPtr candidate
                && process.MainModule is ProcessModule image)
            {
                long offset = candidate.ToInt64() - image.BaseAddress.ToInt64();
                if (offset >= 0 && offset <= image.ModuleMemorySize - FfxivPartyMemory.SnapshotSize)
                {
                    partyManager = candidate;
                }
            }
            if (partyManager is not IntPtr address)
            {
                return null;
            }
            using SafeProcessHandle handle = OpenProcess(ProcessVmRead, false, process.Id);
            byte[] snapshot = new byte[FfxivPartyMemory.SnapshotSize];
            return TryRead(handle, address, snapshot) && !process.HasExited ? FfxivPartyMemory.Read(snapshot) : null;
        }
        catch (Exception)
        {
            return null;
        }
    }

    internal Dictionary<uint, Dictionary<string, string>>? ReadCombatants(
        out string? aggro, out string? targetData, out string? targetableEnemies)
    {
        aggro = null;
        targetData = null;
        targetableEnemies = null;
        try
        {
            if (combatantTable is not IntPtr table || process.HasExited)
            {
                return null;
            }
            using SafeProcessHandle handle = OpenProcess(ProcessVmRead, false, process.Id);
            bool Read(ulong address, byte[] buffer) => TryRead(handle, new IntPtr((long)address), buffer);
            (uint Actor, uint HateRate)[]? entries = ReadAggro(handle);
            (uint? Current, uint? Focus, uint? Hover)? targets = targetSystem is IntPtr target
                ? FfxivTargetMemory.Read((ulong)target.ToInt64(), Read) : null;
            (uint Actor, uint Enmity)[]? enmity = targets?.Current is not null ? ReadEnmity(handle) : null;
            uint local = 0;
            Dictionary<uint, byte[]> raw = new();
            List<string> enemies = new();
            // shortcut: retain full actor bytes for actor joins until Windows cost is measured.
            void Capture(uint self, uint id, byte[] bytes)
            {
                local = self;
                if (FfxivTargetSnapshot.FormatTargetableEnemy(bytes) is string enemy)
                {
                    enemies.Add(enemy);
                }
                if (targets is not null && (id == self || entries is { Length: > 0 }
                    || targets?.Current is not null || id == targets?.Focus || id == targets?.Hover))
                {
                    raw.Add(id, (byte[])bytes.Clone());
                }
            }
            Dictionary<uint, Dictionary<string, string>>? actors = FfxivCombatantMemory.ReadTable(
                (ulong)table.ToInt64(), Read, Capture);
            if (process.HasExited)
            {
                return null;
            }
            (uint Actor, uint HateRate)[]? aggroConfirmation = entries is not null ? ReadAggro(handle) : null;
            (uint Actor, uint Enmity)[]? enmityConfirmation = enmity is not null ? ReadEnmity(handle) : null;
            if (actors is not null && targets is not null && targetSystem is IntPtr confirmTarget
                && FfxivTargetMemory.Read((ulong)confirmTarget.ToInt64(), Read) == targets)
            {
                if (entries is not null && aggroConfirmation is not null && entries.SequenceEqual(aggroConfirmation))
                {
                    aggro = FfxivAggroSnapshot.Format(entries, targets.Value.Current, local, raw);
                }
                targetData = FfxivTargetSnapshot.FormatEvent(targets.Value, local, raw,
                    enmity is not null && enmityConfirmation is not null && enmity.SequenceEqual(enmityConfirmation) ? enmity : null);
            }
            if (process.HasExited)
            {
                aggro = null;
                targetData = null;
                return null;
            }
            if (actors is not null)
            {
                targetableEnemies = FfxivTargetSnapshot.FormatTargetableEnemies(enemies);
            }
            return actors;
        }
        catch (Exception)
        {
            // Keep the read atomic when formatting fails after one payload was built.
            aggro = null;
            targetData = null;
            targetableEnemies = null;
            return null;
        }
    }

    private (uint Actor, uint HateRate)[]? ReadAggro(SafeProcessHandle handle)
    {
        byte[] snapshot = new byte[FfxivEnmityTables.AggroSize];
        return enmityTables is (IntPtr address, _) && TryRead(handle, address, snapshot)
            ? FfxivEnmityTables.ReadAggro(snapshot) : null;
    }

    private (uint Actor, uint Enmity)[]? ReadEnmity(SafeProcessHandle handle)
    {
        byte[] snapshot = new byte[FfxivEnmityTables.EnmitySize];
        return enmityTables is (_, IntPtr address) && TryRead(handle, address, snapshot)
            ? FfxivEnmityTables.ReadEnmity(snapshot) : null;
    }

    internal (byte Job, byte[] RawData)? ReadJobGauge()
    {
        try
        {
            if (gaugeManager is not IntPtr address || process.HasExited)
            {
                return null;
            }
            using SafeProcessHandle handle = OpenProcess(ProcessVmRead, false, process.Id);
            byte[] snapshot = new byte[FfxivMemoryLayout.GaugeManagerSize];
            ulong pointer = (ulong)address.ToInt64();
            if (!TryRead(handle, address, snapshot) || FfxivMemoryLayout.ReadGaugeSnapshot(snapshot, pointer) is not (byte job, byte[] data)
                || !TryRead(handle, address, snapshot) || FfxivMemoryLayout.ReadGaugeSnapshot(snapshot, pointer) is not (byte currentJob, _)
                || currentJob != job || process.HasExited)
            {
                return null;
            }
            return (job, data);
        }
        catch (Exception)
        {
            return null;
        }
    }

    internal bool? ReadCombat()
    {
        try
        {
            if (combatFlag is not IntPtr flag || process.HasExited)
            {
                return null;
            }
            using SafeProcessHandle handle = OpenProcess(ProcessVmRead, false, process.Id);
            byte[] value = new byte[1];
            if (!TryRead(handle, flag, value) || process.HasExited)
            {
                return null;
            }
            return value[0] switch { 0 => false, 1 => true, _ => null };
        }
        catch (Exception)
        {
            return null;
        }
    }

    internal (bool Inside, byte[] Settings)? ReadContentFinder()
    {
        try
        {
            if (finder is not (IntPtr flag, IntPtr settings) || process.HasExited)
            {
                return null;
            }
            using SafeProcessHandle handle = OpenProcess(ProcessVmRead, false, process.Id);
            byte[] value = new byte[1];
            if (!TryRead(handle, flag, value) || value[0] > 1)
            {
                return null;
            }
            bool inside = value[0] == 1;
            byte[] fields = inside ? new byte[5] : Array.Empty<byte>();
            if ((inside && !TryRead(handle, settings, fields))
                || !TryRead(handle, flag, value) || value[0] != (inside ? 1 : 0) || process.HasExited)
            {
                return null;
            }
            return (inside, fields);
        }
        catch (Exception)
        {
            return null;
        }
    }

    private static bool TryRead(SafeProcessHandle handle, IntPtr address, byte[] buffer)
        => !handle.IsInvalid && ReadProcessMemory(handle, address, buffer, new UIntPtr((uint)buffer.Length), out UIntPtr read)
            && read.ToUInt64() == (uint)buffer.Length;

    // A read-only handle is sufficient for both the instruction scan and the flag byte.
    [DllImport("kernel32.dll", ExactSpelling = true)]
    private static extern SafeProcessHandle OpenProcess(uint access, [MarshalAs(UnmanagedType.Bool)] bool inherit, int processId);

    [DllImport("kernel32.dll", ExactSpelling = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool ReadProcessMemory(SafeProcessHandle processHandle, IntPtr address, [Out] byte[] buffer, UIntPtr size, out UIntPtr read);
}
