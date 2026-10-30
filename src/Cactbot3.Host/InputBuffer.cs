using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;

#pragma warning disable CA1510, CA1512 // The shared source also targets .NET Framework 4.8.

namespace Cactbot3.Host;

/// <summary>A single ordered input captured at the source boundary.</summary>
[DataContract]
public sealed class InputEvent
{
    [DataMember(Name = "sourceId", Order = 0)]
    private readonly string sourceId;
    [DataMember(Name = "sequence", Order = 1)]
    private readonly long sequence;
    [DataMember(Name = "elapsedMs", Order = 2)]
    private readonly long elapsedMs;
    [DataMember(Name = "kind", Order = 3)]
    private readonly string kind;
    [DataMember(Name = "imported", Order = 4, EmitDefaultValue = false)]
    private readonly bool? imported;
    [DataMember(Name = "line", Order = 5, EmitDefaultValue = false)]
    private readonly string? line;

    internal InputEvent(string sourceId, long sequence, long elapsedMs, string kind, bool? imported, string? line)
    {
        this.sourceId = sourceId;
        this.sequence = sequence;
        this.elapsedMs = elapsedMs;
        this.kind = kind;
        this.imported = imported;
        this.line = line;
    }

    /// <summary>Identifies one connection lifetime.</summary>
    public string SourceId => sourceId;
    /// <summary>Increases for every captured input, including discarded inputs.</summary>
    public long Sequence => sequence;
    /// <summary>Milliseconds from a source-local monotonic clock.</summary>
    public long ElapsedMs => elapsedMs;
    /// <summary>Input kind understood by the engine adapter.</summary>
    public string Kind => kind;
    /// <summary>Whether a log came from an import; absent for control inputs.</summary>
    public bool? Imported => imported;
    /// <summary>The original log line; absent for control inputs.</summary>
    public string? Line => line;

    /// <summary>Serializes the input using the engine adapter's JSON contract.</summary>
    public string ToJson()
    {
        using MemoryStream stream = new();
        new DataContractJsonSerializer(typeof(InputEvent)).WriteObject(stream, this);
        return Encoding.UTF8.GetString(stream.ToArray());
    }
}

/// <summary>Buffers ordered input and signals loss if the bounded queue overflows.</summary>
public sealed class InputBuffer
{
    private const long MaxSafeInteger = 9_007_199_254_740_991;
    private readonly object gate = new();
    private readonly Queue<InputEvent> pending = new();
    private readonly string sourceId;
    private readonly int capacity;
    private readonly int maxLineCharacters;
    private readonly Func<long> clock;
    private long sequence;
    private long lastElapsed;

    /// <summary>Creates a queue for one source connection and its monotonic clock.</summary>
    public InputBuffer(string sourceId, int capacity, int maxLineCharacters, Func<long> clock)
    {
        if (string.IsNullOrWhiteSpace(sourceId))
        {
            throw new ArgumentException("A source ID is required.", nameof(sourceId));
        }
        if (capacity <= 0)
        {
            throw new ArgumentOutOfRangeException(nameof(capacity));
        }
        if (maxLineCharacters <= 0)
        {
            throw new ArgumentOutOfRangeException(nameof(maxLineCharacters));
        }
        this.sourceId = sourceId;
        this.capacity = capacity;
        this.maxLineCharacters = maxLineCharacters;
        this.clock = clock ?? throw new ArgumentNullException(nameof(clock));
    }

    /// <summary>Captures one live or imported ACT log line.</summary>
    /// <returns>False when the line was discarded and source loss was queued.</returns>
    public bool AddLog(bool imported, string line)
    {
        if (line is null)
        {
            throw new ArgumentNullException(nameof(line));
        }
        if (line.Length > maxLineCharacters)
        {
            Add("sourceLost", null, null);
            return false;
        }
        return Add("log", imported, line);
    }

    /// <summary>Captures an explicit clock update.</summary>
    public void AddTick() => Add("tick", null, null);

    /// <summary>Discards unseen inputs and signals that the source is no longer continuous.</summary>
    public void AddSourceLost() => Add("sourceLost", null, null);

    /// <summary>Requests a fight reset without discarding the known zone.</summary>
    public void AddReset() => Add("reset", null, null);

    /// <summary>Removes and returns the currently buffered inputs in order.</summary>
    public IReadOnlyList<InputEvent> Drain()
    {
        lock (gate)
        {
            InputEvent[] result = pending.ToArray();
            pending.Clear();
            return result;
        }
    }

    private bool Add(string kind, bool? imported, string? line)
    {
        lock (gate)
        {
            long elapsed = clock();
            if (elapsed < lastElapsed || elapsed > MaxSafeInteger)
            {
                throw new InvalidOperationException("The source clock is outside its monotonic safe range.");
            }
            if (sequence >= MaxSafeInteger)
            {
                throw new InvalidOperationException("The input sequence is exhausted.");
            }
            sequence++;
            lastElapsed = elapsed;
            if (kind == "sourceLost" || pending.Count == capacity)
            {
                // Invalidate all unseen data so consumers cannot continue from a partial stream.
                pending.Clear();
                pending.Enqueue(new InputEvent(sourceId, sequence, elapsed, "sourceLost", null, null));
                return false;
            }
            pending.Enqueue(new InputEvent(sourceId, sequence, elapsed, kind, imported, line));
            return true;
        }
    }
}
