using System.IO;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;

namespace Rangbot.Host;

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
    [DataMember(Name = "zoneId", Order = 6, EmitDefaultValue = false)]
    private readonly string? zoneId;
    [DataMember(Name = "watchId", Order = 7, EmitDefaultValue = false)]
    private readonly long? watchId;
    [DataMember(Name = "distance", Order = 8, EmitDefaultValue = false)]
    private readonly double? distance;
    [DataMember(Name = "payload", Order = 9, EmitDefaultValue = false)]
    private readonly string? payload;
    [DataMember(Name = "playerId", Order = 10, EmitDefaultValue = false)]
    private readonly string? playerId;
    [DataMember(Name = "playerName", Order = 11, EmitDefaultValue = false)]
    private readonly string? playerName;
    [DataMember(Name = "job", Order = 12, EmitDefaultValue = false)]
    private readonly byte? job;

    internal InputEvent(string sourceId, long sequence, long elapsedMs, string kind, bool? imported, string? line, string? zoneId = null, long? watchId = null, double? distance = null, string? payload = null,
        string? playerId = null, string? playerName = null, byte? job = null)
    {
        this.sourceId = sourceId;
        this.sequence = sequence;
        this.elapsedMs = elapsedMs;
        this.kind = kind;
        this.imported = imported;
        this.line = line;
        this.zoneId = zoneId;
        this.watchId = watchId;
        this.distance = distance;
        this.payload = payload;
        this.playerId = playerId;
        this.playerName = playerName;
        this.job = job;
    }

    /// <summary>Identifies one connection lifetime.</summary>
    public string SourceId => sourceId;
    /// <summary>Increases for every captured input, including discarded inputs.</summary>
    public long Sequence => sequence;
    /// <summary>Milliseconds from a source-local monotonic clock.</summary>
    public long ElapsedMs => elapsedMs;
    /// <summary>Input kind understood by the engine adapter.</summary>
    public string Kind => kind;
    /// <summary>Whether input data came from an import; absent for control inputs.</summary>
    public bool? Imported => imported;
    /// <summary>The original log line; absent for control inputs.</summary>
    public string? Line => line;
    /// <summary>The observed territory ID; absent for other input kinds.</summary>
    public string? ZoneId => zoneId;
    /// <summary>Identifies the watch that requested a distance.</summary>
    public long? WatchId => watchId;
    /// <summary>The measured distance in game-coordinate units.</summary>
    public double? Distance => distance;
    /// <summary>Original producer JSON text; a string prevents Int64 precision loss in the outer IPC message.</summary>
    public string? Payload => payload;

    /// <summary>Serializes the input using the engine adapter's JSON contract.</summary>
    public string ToJson()
    {
        using MemoryStream stream = new();
        new DataContractJsonSerializer(typeof(InputEvent)).WriteObject(stream, this);
        return Encoding.UTF8.GetString(stream.ToArray());
    }
}
