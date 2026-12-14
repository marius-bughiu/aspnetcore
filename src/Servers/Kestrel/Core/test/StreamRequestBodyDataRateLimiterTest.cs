// Licensed to the .NET Foundation under one or more agreements.
// The .NET Foundation licenses this file to you under the MIT license.

using Microsoft.AspNetCore.Server.Kestrel.Core.Internal.Infrastructure;

namespace Microsoft.AspNetCore.Server.Kestrel.Core.Tests;

public class StreamRequestBodyDataRateLimiterTest
{
    [Fact]
    public void ReportsOnlyTheTimedOutStreamOnce()
    {
        var limiter = new StreamRequestBodyDataRateLimiter();
        var rate = new MinDataRate(100, TimeSpan.FromSeconds(2));
        limiter._streams.Add(1, new(rate) { TimingState = StreamRequestBodyDataRateLimiter.ReadTimingState.AwaitingRead });
        limiter._streams.Add(3, new(rate) { TimingState = StreamRequestBodyDataRateLimiter.ReadTimingState.AwaitingRead, BytesRead = 600 });

        limiter.Tick(TimeSpan.FromSeconds(3));

        Assert.Equal(1L, Assert.Single(limiter.CollectTimedOutStreamIds()));
        Assert.Empty(limiter.CollectTimedOutStreamIds());
    }
}
