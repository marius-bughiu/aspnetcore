// Licensed to the .NET Foundation under one or more agreements.
// The .NET Foundation licenses this file to you under the MIT license.

using System;
using System.Net.WebSockets;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Server.IIS.FunctionalTests;
using Microsoft.AspNetCore.Server.IIS.FunctionalTests.Utilities;
using Microsoft.AspNetCore.Server.IntegrationTesting;
using Microsoft.AspNetCore.Testing;
using Xunit;

namespace Microsoft.AspNetCore.Server.IIS.IISExpress.FunctionalTests;

[Collection(PublishedSitesCollection.Name)]
public class WebSocketLifetimeTests : IISFunctionalTestBase
{
    public WebSocketLifetimeTests(PublishedSitesFixture fixture) : base(fixture)
    {
    }

    [ConditionalFact]
    [RequiresIIS(IISCapability.Websockets)]
    public async Task OutOfProcessWebSocketCompletesNormalClose()
    {
        var parameters = Fixture.GetBaseDeploymentParameters(Fixture.OutOfProcessTestSite, HostingModel.OutOfProcess);
        var deployment = await DeployAsync(parameters);
        using var socket = new ClientWebSocket();
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(30));
        var address = new UriBuilder(new Uri(new Uri(deployment.ApplicationBaseUri), "WebSocketEcho")) { Scheme = "ws" };

        await socket.ConnectAsync(address.Uri, timeout.Token);
        await socket.CloseAsync(WebSocketCloseStatus.NormalClosure, "Finished", timeout.Token);

        Assert.Equal(WebSocketState.Closed, socket.State);
        Assert.Equal(WebSocketCloseStatus.NormalClosure, socket.CloseStatus);
        (await deployment.HttpClient.GetAsync("/HelloWorld")).EnsureSuccessStatusCode();
    }
}
