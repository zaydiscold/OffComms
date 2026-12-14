namespace OffComms;

internal interface IMic
{
    // null means that this exact call control can no longer be identified.
    bool? Muted { get; }
    bool PressIf(bool expected);
}

internal sealed class Activity
{
    private long holdUntil;
    public bool? Update(long now, IEnumerable<string>? active, HashSet<string> watches, bool incomplete = false)
    {
        if (active == null) return null;
        if (active.Any(watches.Contains)) holdUntil = now + 250;
        if (now < holdUntil) return true;
        return incomplete ? null : false;
    }
}

internal sealed class Lookup
{
    private long retry;
    public void Reset() => retry = 0;
    public IMic? Find(long now, Func<IMic?> find)
    {
        if (now < retry) return null;
        var mic = find();
        retry = mic == null ? now + 750 : 0;
        return mic;
    }
}

internal sealed class MuteLease
{
    private IMic? owner;
    private IMic? observed;
    private bool attempted;
    // A normal all-clear already released any owned mute. On interruption
    // there is no evidence that it is safe to open the microphone.
    public void Stop()
    {
        if (owner != null) Uncertain();
        owner = observed = null;
    }

    private string status = "Ready";
    public bool NeedsCheck { get; private set; }

    public string Update(bool? recording, Func<IMic?> find)
    {
        if (recording == null) return "Detection interrupted. Check your call.";
        if (recording == false)
        {
            attempted = false;
            observed = null;
            var mic = owner;
            owner = null;
            if (mic != null)
            {
                try
                {
                    var state = mic.Muted;
                    if (state == null || (state == true && !mic.PressIf(true))) return Uncertain();
                }
                catch (Exception) { return Uncertain(); }
            }
            return status = NeedsCheck ? "Check mute manually" : "Ready";
        }

        if ((owner ?? observed) is { } tracked)
        {
            try
            {
                var muted = tracked.Muted;
                if (muted == true) return status;
                owner = observed = null;
                if (muted == false) return status = "Manual override";
            }
            catch (Exception) { owner = observed = null; }
            return Uncertain();
        }
        if (attempted) return status;
        try
        {
            var mic = find();
            if (mic == null) return status = "No unique active call. No protection.";
            var before = mic.Muted;
            if (before == null) return status = "Unknown mute state. No protection.";
            attempted = true;
            if (before == true) { observed = mic; return status = "Already muted"; }
            if (!mic.PressIf(false)) return Uncertain();
            owner = mic;
            return status = "Mute confirmed";
        }
        catch (Exception) { attempted = true; return Uncertain(); }
    }

    private string Uncertain()
    {
        NeedsCheck = true;
        return status = "Check mute manually";
    }
}
