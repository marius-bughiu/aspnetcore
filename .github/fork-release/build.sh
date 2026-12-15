#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
stage=${RELEASE_STAGE:?Set RELEASE_STAGE to an empty absolute directory}
[[ "$stage" == /* && -d "$stage" && -z "$(ls -A -- "$stage")" ]]
[[ "$(uname -s)-$(uname -m)" == Linux-x86_64 ]]
shipping=artifacts/packages/Release/Shipping
[[ ! -e "$shipping" ]] || { echo "Use a clean checkout for release packaging." >&2; exit 1; }

read_version() {
    python3 -c 'import sys, xml.etree.ElementTree as ET
root = ET.parse("eng/Versions.props")
print(".".join(root.findtext(".//" + name) for name in sys.argv[1:]))' "$@"
}
version=$(read_version AspNetCoreMajorVersion AspNetCoreMinorVersion AspNetCorePatchVersion)
base=$(read_version MicrosoftNETCoreAppRuntimewinx64Version)
[[ "$version" =~ ^8\.0\.[0-9]+$ && "$base" =~ ^8\.0\.[0-9]+$ ]]

# The upstream build downloads a base runtime to produce and test its combined
# redist. Use the public stable download for the repository's pinned dependency.
# Use upstream CI logging for Yarn so a mutex wait stays a warning.
./eng/build.sh --configuration Release --arch x64 --restore --build --pack \
    --build-managed --build-nodejs --no-build-java --no-build-installers \
    /p:IgnoreYarnWarnings=true /p:BuildMainlyReferenceProviders=true /p:SkipTestBuild=true /p:DotNetUseShippingVersions=true /p:OfficialBuild=false \
    "/p:OfficialBuildId=$(git show -s --format=%cs HEAD | tr -d -).1" \
    "/p:DotNetRuntimeDownloadPath=Runtime/$base/dotnet-runtime-$base-linux-x64.tar.gz"

# Stage the ASP.NET shared framework alone. The upstream RedistSharedFx layout
# also contains the downloaded Microsoft.NETCore.App host and runtime.
layout=artifacts/obj/SharedFx.Layout/Release/linux-x64
framework="shared/Microsoft.AspNetCore.App/$version"
for file in Microsoft.AspNetCore.dll Microsoft.AspNetCore.Server.Kestrel.Core.dll \
            Microsoft.AspNetCore.App.deps.json Microsoft.AspNetCore.App.runtimeconfig.json; do
    [[ -s "$layout/$framework/$file" ]]
done

packages=()
for id in Microsoft.AspNetCore.App.Ref Microsoft.AspNetCore.App.Runtime.linux-x64 \
          Microsoft.AspNetCore.JsonPatch Microsoft.AspNetCore.Mvc.NewtonsoftJson \
          Microsoft.AspNetCore.Grpc.JsonTranscoding; do
    package="$shipping/$id.$version.nupkg"
    unzip -tq "$package"
    if unzip -Z1 "$package" '.signature.p7s' >/dev/null 2>&1; then
        echo "Expected a locally built unsigned package: $package" >&2
        exit 1
    fi
    packages+=("$package")
done

mkdir "$stage/files" "$stage/packages"
archive="$stage/files/aspnetcore-shared-framework-$version-linux-x64.tar.gz"
licenses=$(mktemp -d)
trap 'rm -rf -- "$licenses"' EXIT
mkdir -p "$licenses/licenses/aspnetcore"
cp -- LICENSE.txt THIRD-PARTY-NOTICES.txt "$licenses/licenses/aspnetcore/"
tar -czf "$archive" -C "$layout" "$framework" -C "$licenses" licenses/aspnetcore
tar -tzf "$archive" > /dev/null
cp -- "${packages[@]}" "$stage/packages/"

pwsh -NoLogo -NoProfile -File .github/fork-release/test-package-identities.ps1 "$stage/packages" "$version"
