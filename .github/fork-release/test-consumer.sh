#!/usr/bin/env bash
# Verify a versioned prepared preview against a Linux x64 host directory or runtime archive.
set -euo pipefail
prepared=$(realpath "${1:?prepared-release directory}")
runtime=$(realpath "${2:?runtime directory or tar.gz}")
compiler=$(realpath "${3:?path to the .NET SDK dotnet executable}")
here=$(cd "$(dirname "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
cd "$scratch"
cp "$here/consumer/Consumer.csproj" "$here/consumer/Program.cs" .
version=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["product_version"])' "$prepared/inventory.json")
mkdir -p host/shared
if [[ -d "$runtime" ]]; then
    cp "$runtime/dotnet" host/
    cp -a "$runtime/host" host/
    cp -a "$runtime/shared/Microsoft.NETCore.App" host/shared/
else
    tar -xzf "$runtime" -C host
fi
tar -xzf "$prepared/files/aspnetcore-shared-framework-$version-linux-x64.tar.gz" -C host
export DOTNET_CLI_HOME="$scratch/cli-home" NUGET_PACKAGES="$scratch/nuget"
export DOTNET_NOLOGO=1 DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_GENERATE_ASPNET_CERTIFICATE=false
python3 - "$prepared" <<'PYTHON'
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
root = ET.Element('configuration')
sources = ET.SubElement(root, 'packageSources')
ET.SubElement(sources, 'clear')
mapping = ET.SubElement(root, 'packageSourceMapping')
path = Path(sys.argv[1])
for key, value, pattern in [('public',path/'nuget-org','Forever.*'),
                            ('packs',path/'github-packages','Microsoft.AspNetCore.App.Ref'),
                            ('upstream','https://api.nuget.org/v3/index.json','*')]:
    ET.SubElement(sources, 'add',key=key,value=str(value))
    ET.SubElement(ET.SubElement(mapping,'packageSource', key=key), 'package', pattern=pattern)
ET.ElementTree(root).write('NuGet.Config', encoding='utf-8')
PYTHON
"$compiler" restore Consumer.csproj -p:TrainVersion="$version" --configfile NuGet.Config
"$compiler" build Consumer.csproj -c Release -p:TrainVersion="$version" --no-restore
ref=$(awk '/\/ref\/net8.0\/Microsoft.AspNetCore.Mvc.Core.dll$/{print}' obj/Release/net8.0/compile-references.txt)
[[ -f "$ref" ]]
unzip -p "$prepared/github-packages/Microsoft.AspNetCore.App.Ref.$version.nupkg" ref/net8.0/Microsoft.AspNetCore.Mvc.Core.dll | cmp - "$ref"
host/dotnet --list-runtimes
host/dotnet bin/Release/net8.0/Consumer.dll "$version" "$PWD/host/shared/Microsoft.AspNetCore.App/$version"
