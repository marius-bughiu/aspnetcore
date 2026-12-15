using Microsoft.AspNetCore.Grpc.JsonTranscoding;
using Microsoft.AspNetCore.JsonPatch;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.DependencyInjection;
using System.Reflection;


var services = new ServiceCollection();
services.AddMvc().AddNewtonsoftJson();
services.AddGrpc().AddJsonTranscoding();
var value = new Example { Name = "old" };
var change = new JsonPatchDocument<Example>();
change.Replace(x => x.Name, "updated");
change.ApplyTo(value);
if (value.Name != "updated") throw new Exception("JSON Patch did not update the ordinary model");
foreach (var type in new[] { typeof(GrpcJsonTranscodingOptions), typeof(MvcNewtonsoftJsonOptions), typeof(JsonPatchDocument) })
{
    var a = type.Assembly;
    var info = a.GetCustomAttribute<AssemblyInformationalVersionAttribute>()!.InformationalVersion;
    Console.WriteLine($"{a.GetName().FullName} ({info})");
    if (a.GetName().Version!.ToString() != "8.0.34.0" || info.Split('+')[0] != args[0]) throw new Exception($"Unexpected package identity on {a}");
}
var framework = typeof(ControllerBase).Assembly;
Console.WriteLine($"MVC loaded from {framework.Location}");
if (!Path.GetFullPath(framework.Location).StartsWith(Path.GetFullPath(args[1]) + Path.DirectorySeparatorChar, StringComparison.Ordinal))
    throw new Exception("MVC did not come from the supplied candidate shared framework");
public sealed class Example { public string Name { get; set; } = ""; }
