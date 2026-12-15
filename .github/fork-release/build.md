# Building the Linux x64 ASP.NET Core release

Use a fresh x86-64 Ubuntu checkout with recursive submodules, Node.js 20.x (the version used by this branch's upstream CI), npm, Python 3, PowerShell 7, tar, unzip, and the normal C/C++ build tools. The repository bootstraps its pinned .NET SDK and Yarn Classic dependencies. The build downloads the pinned Microsoft runtime as a dependency for upstream redist assembly.

```bash
git submodule update --init --recursive
export RELEASE_STAGE="$(mktemp -d)"
bash .github/fork-release/build.sh
```

`files/` contains a framework-only tarball. Extract it into an installation containing a compatible .NET 8 Linux x64 runtime. It adds `shared/Microsoft.AspNetCore.App/<version>/`. The archive contains the project's license and notices.

`packages/` contains `Microsoft.AspNetCore.App.Ref`, `Microsoft.AspNetCore.App.Runtime.linux-x64`, `Microsoft.AspNetCore.Grpc.JsonTranscoding`, `Microsoft.AspNetCore.Mvc.NewtonsoftJson`, and its `Microsoft.AspNetCore.JsonPatch` dependency. The targeting and runtime packs have identities that the .NET SDK resolves automatically through its configured feeds.

Package and shared-framework versions come from `eng/Versions.props`. The branch stabilizes shipping package versions. The separately pinned base runtime dependency has its own version. Update the product version in source when preparing a new servicing release. Git tags label the resulting artifacts.

The four targeting-pack analyzers and three public standalone packages retain the baseline 8.0.34.0 managed assembly identity; the shared framework uses 8.0.0.0. The archive and package versions follow the servicing train. The build checks the name, version and public key token in the targeting-pack analyzers and each public package for every supported target framework.
