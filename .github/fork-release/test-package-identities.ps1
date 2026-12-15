param([Parameter(Mandatory)][string] $PackageDirectory, [Parameter(Mandatory)][string] $Version)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$expected = @{
    'Microsoft.AspNetCore.Grpc.JsonTranscoding' = @('net8.0')
    'Microsoft.AspNetCore.JsonPatch' = @('net462','net8.0','netstandard2.0')
    'Microsoft.AspNetCore.Mvc.NewtonsoftJson' = @('net8.0')
}
$temp = [IO.Path]::GetTempFileName()
try {
    foreach ($id in $expected.Keys) {
        $package = Join-Path $PackageDirectory "$id.$Version.nupkg"
        $zip = [IO.Compression.ZipFile]::OpenRead($package)
        try {
            foreach ($tfm in $expected[$id]) {
                $entry = $zip.GetEntry("lib/$tfm/$id.dll")
                if ($null -eq $entry) { throw "Missing $id assembly for $tfm" }
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $temp, $true)
                $name = [Reflection.AssemblyName]::GetAssemblyName($temp)
                $token = [Convert]::ToHexString($name.GetPublicKeyToken())
                if ($name.Name -cne $id -or $name.Version.ToString() -ne '8.0.34.0' -or $token -ne 'ADB9793829DDAE60') {
                    throw "Unexpected assembly identity for $tfm in $package - $($name.FullName)"
                }
                Write-Host "$tfm $($name.FullName)"
            }
        } finally { $zip.Dispose() }
    }
} finally { Remove-Item -LiteralPath $temp }
