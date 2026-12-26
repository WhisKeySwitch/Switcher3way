using System;
using System.Runtime.CompilerServices;
using Switcher3way.Core;

namespace Switcher3way.Core.Tests;

/// <summary>
/// Lets a whole run be measured with a rule's switch on, without editing its default.
/// SIBLING_PAIRS = uk-on-ru | ru-on-uk | both (ukrainian-on-the-russian-layout, task 3.1/3.2);
/// SIBLING_NEARMISS = 1 adds the near-miss variant (3.4); SIBLING_PROTECT = 1 the pairs-still-protect one (3.5).
/// Unset, nothing changes. Tests that set a switch themselves restore it to this value.
/// </summary>
static class GateSwitches
{
    [ModuleInitializer]
    internal static void Apply()
    {
        switch (Environment.GetEnvironmentVariable("SIBLING_PAIRS"))
        {
            case "uk-on-ru": NWayResolver.SiblingPairsUkOnRu = true; break;
            case "ru-on-uk": NWayResolver.SiblingPairsRuOnUk = true; break;
            case "both": NWayResolver.SiblingPairsUkOnRu = NWayResolver.SiblingPairsRuOnUk = true; break;
        }
        if (Environment.GetEnvironmentVariable("SIBLING_NEARMISS") == "1") NWayResolver.SiblingEvidenceSkipsNearMiss = true;
        if (Environment.GetEnvironmentVariable("SIBLING_PROTECT") == "1") PhraseTracker.SiblingPairsStillProtect = true;
    }
}
