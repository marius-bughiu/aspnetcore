// Licensed to the .NET Foundation under one or more agreements.
// The .NET Foundation licenses this file to you under the MIT license.

using Microsoft.AspNetCore.Testing;
using Microsoft.DotNet.RemoteExecutor;

namespace Microsoft.AspNetCore.Identity.Test;

public class UpperInvariantLookupNormalizerTest
{
    [ConditionalTheory]
    [RemoteExecutionSupported]
    [InlineData("unset")]
    [InlineData("false")]
    [InlineData("true")]
    public void NormalizationCompatibilityOptionAppliesToNamesAndEmails(string setting)
    {
        var options = new RemoteInvokeOptions();
        if (setting != "unset")
        {
            options.RuntimeConfigurationOptions.Add("Microsoft.AspNetCore.Identity.InsecureAllowArbitraryLengthNormalization", setting);
        }

        using var remote = RemoteExecutor.Invoke(static expectedSetting =>
        {
            var normalizer = new UpperInvariantLookupNormalizer();
            var name = new string('a', 255) + "e\u0301";
            if (expectedSetting == "true")
            {
                var expected = new string('A', 255) + "É";
                Assert.Equal(expected, normalizer.NormalizeName(name));
                Assert.Equal(expected, normalizer.NormalizeEmail(name));
            }
            else
            {
                Assert.Throws<InvalidOperationException>(() => normalizer.NormalizeName(name));
                Assert.Throws<InvalidOperationException>(() => normalizer.NormalizeEmail(name));
            }
        }, setting, options);
    }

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
