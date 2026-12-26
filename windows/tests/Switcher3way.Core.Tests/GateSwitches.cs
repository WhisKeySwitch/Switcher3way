using System;
using System.Runtime.CompilerServices;
using Switcher3way.Core;

namespace Switcher3way.Core.Tests;

/// <summary>
/// Lets a whole run be measured with a rule's switches set, without editing their defaults (all on).
/// SIBLING_PAIRS = off | uk-on-ru | ru-on-uk | both (ukrainian-on-the-russian-layout, task 3.1/3.2);
/// SIBLING_NEARMISS = 0 | 1 (3.4); SIBLING_PROTECT = 0 | 1 (3.5). Unset, nothing changes. Tests that set a switch themselves restore it to this value.
/// </summary>
static class GateSwitches
{
    [ModuleInitializer]
    internal static void Apply()
    {
        switch (Environment.GetEnvironmentVariable("SIBLING_PAIRS"))
        {
            case "off": Set(false, false); break;
            case "uk-on-ru": Set(true, false); break;
            case "ru-on-uk": Set(false, true); break;
            case "both": Set(true, true); break;
        }
        switch (Environment.GetEnvironmentVariable("SIBLING_NEARMISS"))
        {
            case "0": NWayResolver.SiblingEvidenceSkipsNearMiss = false; break;
            case "1": NWayResolver.SiblingEvidenceSkipsNearMiss = true; break;
        }
        switch (Environment.GetEnvironmentVariable("SIBLING_PROTECT"))
        {
            case "0": PhraseTracker.SiblingPairsStillProtect = false; break;
            case "1": PhraseTracker.SiblingPairsStillProtect = true; break;
        }
    }

    private static void Set(bool ukOnRu, bool ruOnUk) =>
        (NWayResolver.SiblingPairsUkOnRu, NWayResolver.SiblingPairsRuOnUk) = (ukOnRu, ruOnUk);
}
