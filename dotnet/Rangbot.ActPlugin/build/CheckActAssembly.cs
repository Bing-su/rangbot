using System.IO;
using System.Linq;
using System.Reflection;
using System.Reflection.Metadata;
using System.Reflection.PortableExecutable;
using Microsoft.Build.Framework;
using Microsoft.Build.Utilities;

namespace Rangbot.Build;

public sealed class CheckActAssembly : Task
{
    [Required]
    public string Plugin { get; set; } = string.Empty;

    public override bool Execute()
    {
        // The SDK and ACT can target different architectures. Never load the DLL into MSBuild.
        using FileStream stream = File.OpenRead(Plugin);
        using PEReader pe = new(stream, PEStreamOptions.PrefetchMetadata);
        MetadataReader reader = pe.GetMetadataReader();
        return CheckInteropVisibility(reader) && CheckReferences(reader);
    }

    private bool CheckInteropVisibility(MetadataReader reader)
    {
        // .NET Framework rejects non-public type-equivalent COM types during ACT's GetTypes().
        foreach (CustomAttributeHandle handle in reader.CustomAttributes)
        {
            CustomAttribute attribute = reader.GetCustomAttribute(handle);
            if (attribute.Parent.Kind != HandleKind.TypeDefinition || !IsTypeIdentifier(reader, attribute))
            {
                continue;
            }

            TypeDefinition type = reader.GetTypeDefinition((TypeDefinitionHandle)attribute.Parent);
            if ((type.Attributes & TypeAttributes.VisibilityMask) != TypeAttributes.Public)
            {
                Log.LogError("ACT cannot scan non-public interop type: " + reader.GetString(type.Name));
                return false;
            }
        }
        return true;
    }

    private static bool IsTypeIdentifier(MetadataReader reader, CustomAttribute attribute)
    {
        if (attribute.Constructor.Kind != HandleKind.MemberReference)
        {
            return false;
        }
        MemberReference constructor = reader.GetMemberReference((MemberReferenceHandle)attribute.Constructor);
        if (constructor.Parent.Kind != HandleKind.TypeReference)
        {
            return false;
        }
        TypeReference type = reader.GetTypeReference((TypeReferenceHandle)constructor.Parent);
        return reader.StringComparer.Equals(type.Name, "TypeIdentifierAttribute")
            && reader.StringComparer.Equals(type.Namespace, "System.Runtime.InteropServices");
    }

    private bool CheckReferences(MetadataReader reader)
    {
        // Other plugins can resolve by simple name before Rangbot starts. Share only ACT and the framework.
        string[] sharedAssemblies =
        [
            "Advanced Combat Tracker", "mscorlib", "netstandard", "System", "System.Core",
            "System.Drawing", "System.Numerics", "System.Runtime.Serialization", "System.ValueTuple",
            "System.Windows.Forms", "System.Xml",
        ];
        foreach (AssemblyReferenceHandle handle in reader.AssemblyReferences)
        {
            AssemblyReference reference = reader.GetAssemblyReference(handle);
            string name = reader.GetString(reference.Name);
            if (!sharedAssemblies.Contains(name))
            {
                Log.LogError($"Unmerged ACT dependency: {name}, Version={reference.Version}");
                return false;
            }
        }
        return true;
    }
}
