// Licensed to the .NET Foundation under one or more agreements.
// The .NET Foundation licenses this file to you under the MIT license.

namespace Microsoft.AspNetCore.Identity.Test;

public class UpperInvariantLookupNormalizerTest
{
    [Fact]
    public void NormalizesNamesAtTheDefaultUnicodeLengthLimit()
    {
        var normalizer = new UpperInvariantLookupNormalizer();
        var name = new string('a', 254) + "e\u0301";
        var expected = new string('A', 254) + "É";
        Assert.Equal(expected, normalizer.NormalizeName(name));
        Assert.Equal(expected, normalizer.NormalizeEmail(name));
        Assert.Throws<InvalidOperationException>(() => normalizer.NormalizeName(name + "a"));
        Assert.Throws<InvalidOperationException>(() => normalizer.NormalizeEmail(name + "a"));
        Assert.Equal(new string('A', 257), normalizer.NormalizeEmail(new string('a', 257)));
    }
}
