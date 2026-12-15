param(
    [Parameter(Mandatory)][string] $PackageDirectory,
    [Parameter(Mandatory)][string] $Version,
    [switch] $TargetingPackOnly
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$expected = @{
    'Microsoft.AspNetCore.App.Ref' = @(
        'analyzers/dotnet/cs/Microsoft.AspNetCore.App.Analyzers.dll',
        'analyzers/dotnet/cs/Microsoft.AspNetCore.App.CodeFixes.dll',
        'analyzers/dotnet/cs/Microsoft.AspNetCore.Components.Analyzers.dll',
        'analyzers/dotnet/cs/Microsoft.AspNetCore.Http.RequestDelegateGenerator.dll'
    )
}
if (!$TargetingPackOnly) {
    $expected['Microsoft.AspNetCore.Grpc.JsonTranscoding'] = @('lib/net8.0/Microsoft.AspNetCore.Grpc.JsonTranscoding.dll')
    $expected['Microsoft.AspNetCore.Mvc.NewtonsoftJson'] = @('lib/net8.0/Microsoft.AspNetCore.Mvc.NewtonsoftJson.dll')
    $expected['Microsoft.AspNetCore.JsonPatch'] = @('net462','net8.0','netstandard2.0' | ForEach-Object {
        "lib/$_/Microsoft.AspNetCore.JsonPatch.dll"
    })
}
$temp = [IO.Path]::GetTempFileName()
try {
    foreach ($id in $expected.Keys) {
        $package = Join-Path $PackageDirectory "$id.$Version.nupkg"
        $zip = [IO.Compression.ZipFile]::OpenRead($package)
        try {
            foreach ($path in $expected[$id]) {
                $entry = $zip.GetEntry($path)
                if ($null -eq $entry) { throw "Missing $path in $package" }
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $temp, $true)
                $name = [Reflection.AssemblyName]::GetAssemblyName($temp)
                $token = [Convert]::ToHexString($name.GetPublicKeyToken())
                if ($name.Name -cne [IO.Path]::GetFileNameWithoutExtension($path) -or
                    $name.Version.ToString() -ne '8.0.34.0' -or $token -ne 'ADB9793829DDAE60') {
                    throw "Unexpected assembly identity for $path in $package - $($name.FullName)"
                }
                Write-Host "$path $($name.FullName)"
            }
        } finally { $zip.Dispose() }
    }
} finally { Remove-Item -LiteralPath $temp }
