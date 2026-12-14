namespace OffComms;

internal static class Program
{
    private static volatile bool stopping;
    private static readonly string[] Calls = ["Discord", "DiscordCanary", "DiscordPTB", "ms-teams"];

    [MTAThread]
    private static int Main(string[] args)
    {
        if (args.Length == 0 || args is ["--help"])
        {
            Console.WriteLine("""
                OffComms Windows · experimental
                --list                         Show current capture process names once.
                --check Discord                Read the current call controls once.
                --watch "name1,name2"          Observe dictation without pressing any buttons.
                --watch "name1,name2" --apply Discord
                Use one call target per run. Targets: Discord, DiscordCanary, DiscordPTB, ms-teams.
                Use --list to identify the exact dictation processes. Ctrl+C to stop.
                """);
            return 0;
        }
        if (args is ["--check", var nameToCheck])
        {
            var requested = Calls.SingleOrDefault(x => x.Equals(nameToCheck, StringComparison.OrdinalIgnoreCase));
            if (requested == null) return Invalid();
            try
            {
                if (CallMic.Find(requested)?.Muted is bool muted)
                {
                    Console.WriteLine(muted ? "Muted" : "Unmuted");
                    return 0;
                }
            }
            catch (Exception) { /* An inaccessible or stale element has no trustworthy state. */ }
            Console.Error.WriteLine("No unique, readable call control. No change made.");
            return 1;
        }
        bool list = args is ["--list"];
        if (!list && args is not ["--watch", _] and not ["--watch", _, "--apply", _]) return Invalid();
        var target = args.Length == 4 ? Calls.SingleOrDefault(x => x.Equals(args[3], StringComparison.OrdinalIgnoreCase)) : null;
        if (args.Length == 4 && target == null) return Invalid();
        var names = list ? [] : args[1].Split(',', StringSplitOptions.TrimEntries);
        var watches = names.ToHashSet(StringComparer.OrdinalIgnoreCase);
        if (names.Any(x => x.Length == 0 || x.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) ||
            watches.Overlaps(Calls)) return Invalid();

        using var mutex = new Mutex(false, @"Local\OffComms.ButtonOwner");
        bool locked = false;
        if (target != null)
        {
            try { locked = mutex.WaitOne(0); }
            catch (AbandonedMutexException)
            {
                Console.Error.WriteLine("The previous run exited unexpectedly. Check your call before starting again.");
                mutex.ReleaseMutex();
                return 1;
            }
            if (!locked) { Console.Error.WriteLine("Another OffComms process controls call buttons."); return 1; }
        }
        Console.CancelKeyPress += (_, e) => { e.Cancel = true; stopping = true; };
        var lease = new MuteLease();
        try
        {
            using var source = new Capture();
            if (list)
            {
                foreach (var name in source.Scan().Order()) Console.WriteLine(name);
                if (source.Incomplete) Console.Error.WriteLine("At least one capture session had no unique owner.");
                return 0;
            }
            var activity = new Activity();
            string? previous = null;
            var lookup = new Lookup();
            IMic? Find()
            {
                if (stopping || target == null) return null;
                return lookup.Find(Environment.TickCount64, () => CallMic.Find(target));
            }

            Console.WriteLine(target == null ? "Read-only mode" : $"Experimental button control for {target}. Speech can leak before detection.");
            while (!stopping)
            {
                HashSet<string>? active;
                try { active = source.Scan(); }
                catch (Exception) { active = null; }
                if (stopping) break;
                var recording = activity.Update(Environment.TickCount64, active, watches, source.Incomplete);
                if (recording == false) lookup.Reset();
                var status = target != null ? lease.Update(recording, Find) :
                    recording switch { true => "Watched capture active", false => "Idle", _ => "Detection interrupted" };
                if (status != previous) Console.WriteLine(status);
                previous = status;
                Thread.Sleep(active == null ? 250 : 75);
            }
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine($"Capture unavailable ({ex.GetType().Name}). Check your call.");
            return 1;
        }
        finally
        {
            if (locked)
            {
                lease.Stop();
                if (lease.NeedsCheck) Console.Error.WriteLine("Mute may still be on. Check your call now.");
                mutex.ReleaseMutex();
            }
        }
        return lease.NeedsCheck ? 1 : 0;
    }

    private static int Invalid()
    {
        Console.Error.WriteLine("Use --help. Specify exact process names without .exe. Never watch a call target.");
        return 2;
    }
}
