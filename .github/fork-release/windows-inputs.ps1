[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('Framework','Installers')][string] $Target)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
function Read-VersionProperty([string] $Name) {
    return ([xml](Get-Content -Raw eng/Versions.props)).SelectSingleNode("//$Name").InnerText
}
$version = ('AspNetCoreMajorVersion','AspNetCoreMinorVersion','AspNetCorePatchVersion' | ForEach-Object { Read-VersionProperty $_ }) -join '.'
$base = Read-VersionProperty 'MicrosoftNETCoreAppRuntimewinx64Version'
if ($version -notmatch '^8\.0\.\d+$' -or $base -notmatch '^8\.0\.\d+$') { throw 'Unexpected source versions' }
$commit = git rev-parse HEAD
if ($LASTEXITCODE -or $commit -ne $env:SOURCE_COMMIT) { throw 'Source commit mismatch' }
$stage = Join-Path $env:RUNNER_TEMP "aspnetcore-inputs/$Target"
New-Item $stage -ItemType Directory -ErrorAction Stop | Out-Null
function Find-Product([string] $Directory, [string] $Pattern) {
    $items = @(Get-ChildItem -LiteralPath $Directory -Filter $Pattern -Recurse -File)
    if ($items.Count -ne 1 -or $items[0].Length -eq 0) { throw "Expected one $Pattern within $Directory, found $($items.Count)" }
    return $items[0].FullName
}
function Invoke-Build([string] $Project, [string[]] $Options) {
    & msbuild $Project -nologo -v:minimal -m:2 @Options
    if ($LASTEXITCODE -ne 0) { throw "MSBuild failed for $Project ($LASTEXITCODE)" }
}
$native = 'src/Servers/IIS/AspNetCoreModuleV2'
$bin = 'artifacts/bin'
$config = '-p:Configuration=Release'
# Derive Arcade’s reproducible file-version date from the checked-out source commit.
$stamp = (git show -s --format=%cs HEAD).Replace('-', '')
$shipping = @('-p:DotNetUseShippingVersions=true','-p:OfficialBuild=false',"-p:OfficialBuildId=$stamp.1")
$packDir = Join-Path $env:RUNNER_TEMP 'aspnetcore-windows-local-packages'
if ($Target -eq 'Framework') {
    Invoke-Build 'eng/tools/GenerateFiles/GenerateFiles.csproj' @('-restore','-t:GenerateDirectoryBuildFiles')
    Invoke-Build 'eng/tools/RepoTasks/RepoTasks.csproj' @('-restore',$config)
    $nativeProjects = @{
        'AspNetCore/AspNetCore.vcxproj' = 'aspnetcorev2.dll'
        'InProcessRequestHandler/InProcessRequestHandler.vcxproj' = 'aspnetcorev2_inprocess.dll'
        'OutOfProcessRequestHandler/OutOfProcessRequestHandler.vcxproj' = 'aspnetcorev2_outofprocess.dll'
    }
    $ancm = Join-Path $env:RUNNER_TEMP 'ancm-win-x64'
    New-Item $ancm -ItemType Directory | Out-Null
    foreach ($project in $nativeProjects.Keys) {
        Invoke-Build "$native/$project" (@('-restore',$config,'-p:Platform=x64') + $shipping)
        $path = Find-Product $bin $nativeProjects[$project]
        if ($path -notmatch '[\\/]x64[\\/]Release[\\/]') { throw "Wrong native architecture/configuration: $path" }
        $info = [Diagnostics.FileVersionInfo]::GetVersionInfo($path)
        if ($info.FileMajorPart -ne 18 -or $info.FilePrivatePart -ne ([version]$version).Build) {
            throw "Unexpected ANCM version $($info.FileVersion) in $path"
        }
        Copy-Item $path $ancm
    }
    Copy-Item "$native/AspNetCore/aspnetcore_schema_v2.xml" $ancm
    Copy-Item LICENSE.txt,THIRD-PARTY-NOTICES.txt $ancm
    [IO.Compression.ZipFile]::CreateFromDirectory($ancm, "$stage/aspnetcore-ancm-$version-win-x64.zip")

    # App.Ref references App.Runtime and the source projects comprising the shared framework.
    # Its managed build picks up the in-process handler built above.
    $ref = 'src/Framework/App.Ref/src/Microsoft.AspNetCore.App.Ref.csproj'
    $opts = $shipping + @($config,"-p:PackageOutputPath=$packDir",'-p:BuildNative=false','-p:UseIisNativeAssets=true','-p:BuildNodeJS=true',
              '-p:TargetArchitecture=x64','-p:TargetOsName=win',
              "-p:DotNetRuntimeDownloadPath=Runtime/$base/dotnet-runtime-$base-win-x64.zip")
    & dotnet msbuild $ref -restore -t:Build -m:2 -v:minimal @opts
    if ($LASTEXITCODE) { throw 'Managed shared framework build failed' }
    & dotnet msbuild $ref -t:Pack -m:2 -v:minimal @opts
    if ($LASTEXITCODE) { throw 'Targeting pack build failed' }
    $layout = (Resolve-Path 'artifacts/obj/SharedFx.Layout/Release/win-x64').Path
    $fx = "$layout/shared/Microsoft.AspNetCore.App/$version"
    foreach ($name in 'Microsoft.AspNetCore.dll','Microsoft.AspNetCore.Server.Kestrel.Core.dll','Microsoft.AspNetCore.App.deps.json','.version','aspnetcorev2_inprocess.dll') {
        if (!(Test-Path -LiteralPath "$fx/$name" -PathType Leaf)) { throw "Missing $name in shared framework" }
    }
    if ((Get-Content -LiteralPath "$fx/.version") -notcontains $version) { throw 'Wrong shared framework .version' }
    $assembly = [Reflection.AssemblyName]::GetAssemblyName("$fx/Microsoft.AspNetCore.dll")
    if ($assembly.Version.ToString() -ne '8.0.0.0' -or [Convert]::ToHexString($assembly.GetPublicKeyToken()) -ne 'ADB9793829DDAE60') {
        throw "Unexpected managed identity: $assembly"
    }
    if ((Get-FileHash "$fx/aspnetcorev2_inprocess.dll").Hash -ne (Get-FileHash "$ancm/aspnetcorev2_inprocess.dll").Hash) {
        throw 'Shared framework did not use the locally built in-process module'
    }
    $stageLayout = Join-Path $env:RUNNER_TEMP 'framework-only'
    New-Item "$stageLayout/shared/Microsoft.AspNetCore.App","$stageLayout/licenses/aspnetcore" -ItemType Directory -Force | Out-Null
    Copy-Item $fx "$stageLayout/shared/Microsoft.AspNetCore.App" -Recurse
    Copy-Item LICENSE.txt,THIRD-PARTY-NOTICES.txt "$stageLayout/licenses/aspnetcore"
    [IO.Compression.ZipFile]::CreateFromDirectory($stageLayout, "$stage/aspnetcore-runtime-$version-win-x64.zip")
    Copy-Item (Find-Product $packDir "Microsoft.AspNetCore.App.Ref.$version.nupkg") $stage
    & "$PSScriptRoot/test-package-identities.ps1" -PackageDirectory $stage -Version $version -TargetingPackOnly

    $runtimeId = 'Microsoft.AspNetCore.App.Runtime.win-x64'
    $runtimePackage = Join-Path $stage "$runtimeId.$version.nupkg"
    Copy-Item (Find-Product $packDir "$runtimeId.$version.nupkg") $runtimePackage
    $unpacked = Join-Path $env:RUNNER_TEMP 'verify-aspnetcore-runtime-pack'
    [IO.Compression.ZipFile]::ExtractToDirectory($runtimePackage, $unpacked)
    $metadata = ([xml](Get-Content -Raw -LiteralPath "$unpacked/$runtimeId.nuspec")).package.metadata
    if ($metadata.id -cne $runtimeId -or $metadata.version -cne $version) { throw 'Wrong Windows runtime package identity' }

    $list = ([xml](Get-Content -Raw -LiteralPath "$unpacked/data/RuntimeList.xml")).FileList
    $sharedDlls = @(Get-ChildItem -LiteralPath $fx -Filter '*.dll' -File)
    $packedDlls = @(Get-ChildItem -LiteralPath "$unpacked/runtimes" -Filter '*.dll' -File -Recurse)
    $listedDlls = @($list.File | ForEach-Object { [IO.Path]::GetFileName($_.Path) })
    if ($list.FrameworkName -cne 'Microsoft.AspNetCore.App' -or
        (Compare-Object $sharedDlls.Name $listedDlls -CaseSensitive) -or
        (Compare-Object $packedDlls.Name $listedDlls -CaseSensitive)) { throw 'Windows runtime pack and shared framework DLL inventories differ' }
    foreach ($asset in $list.File) {
        $name = [IO.Path]::GetFileName($asset.Path)
        $expectedPath = if ($name -ceq 'aspnetcorev2_inprocess.dll') { "runtimes/win-x64/native/$name" } else { "runtimes/win-x64/lib/net8.0/$name" }
        if ($asset.Path -cne $expectedPath -or
            (Get-FileHash "$unpacked/$expectedPath").Hash -ne (Get-FileHash "$fx/$name").Hash) {
            throw "Windows runtime pack does not match the shared framework for $name"
        }
        if ($name -cne 'aspnetcorev2_inprocess.dll') {
            $identity = [Reflection.AssemblyName]::GetAssemblyName("$unpacked/$expectedPath")
            if ($identity.Name -cne $asset.AssemblyName -or $identity.Version.ToString() -cne $asset.AssemblyVersion -or
                [Convert]::ToHexString($identity.GetPublicKeyToken()) -ne $asset.PublicKeyToken) { throw "RuntimeList.xml assembly identity mismatch for $name" }
        }
    }
    Write-Host "Verified $runtimeId $version against $($sharedDlls.Count) shared framework DLLs, including the in-process IIS module."
} else {
    $wix = 'src/Installers/Windows'
    foreach ($project in 'TargetingPack/TargetingPack.wixproj','SharedFrameworkLib/SharedFrameworkLib.wixproj') {
        Invoke-Build "$wix/$project" (@('-restore',$config,'-p:Platform=x64','-p:TargetArchitecture=x64','-p:TargetOsName=win') + $shipping)
    }
    $installers = 'artifacts/installers/Release'
    foreach ($file in "aspnetcore-runtime-$version*-win-x64.msi","aspnetcore-targeting-pack-$version*-win-x64.msi","aspnetcore-runtime-internal-$version-win-x64.wixlib") {
        Copy-Item (Find-Product $installers $file) $stage
    }
}
$hashes = @(Get-ChildItem $stage -File | Sort-Object Name | ForEach-Object {
    [ordered]@{ name=$_.Name; bytes=$_.Length; sha256=(Get-FileHash $_.FullName).Hash.ToLowerInvariant() }
})
[ordered]@{ source_commit=$commit; product_version=$version; rid='win-x64'; files=$hashes } |
    ConvertTo-Json -Depth 4 | Set-Content -Encoding utf8 "$stage/manifest.json"
