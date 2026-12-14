// Licensed to the .NET Foundation under one or more agreements.
// The .NET Foundation licenses this file to you under the MIT license.

namespace Microsoft.AspNetCore.Identity.Test;

public class UpperInvariantLookupNormalizerTest
{
    [Fact]
    public void NormalizesNamesAtTheDefaultUnicodeLengthLimit()
    {
        var normalizer = new UpperInvariantLookupNormalizer();
        var name = new string('é', 256);
        Assert.Equal(name.ToUpperInvariant(), normalizer.NormalizeName(name));
        Assert.Throws<InvalidOperationException>(() => normalizer.NormalizeName(name + "a"));
        Assert.Equal(new string('A', 257), normalizer.NormalizeEmail(new string('a', 257)));
    }
}
