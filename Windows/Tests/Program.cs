using OffComms;

static void Check(bool condition, string label)
{
    if (!condition) throw new Exception(label);
}

var active = new Activity();
var watches = new HashSet<string>(["First", "Second"], StringComparer.OrdinalIgnoreCase);
var mic = new Button();
var lease = new MuteLease();
void Step(long at, string[]? processes) =>
    lease.Update(active.Update(at, processes, watches), () => mic);
Step(0, ["Discord"]);
Check(mic.Presses == 0, "ignore background call");
Step(1, ["first"]);
Step(100, ["FIRST", "Second"]);
Step(300, ["Second"]);
Step(400, []);
Step(551, null);
Check(mic.Presses == 1 && mic.Muted == true, "hold through overlap, tail and failure");
Step(552, []);
Check(mic.Presses == 2 && mic.Muted == false, "restore");
Console.WriteLine("PASS detection, case matching, overlap, release delay, interrupted scan and recovery");
mic.Muted = true;
Step(600, ["First"]);
Step(900, []);
Check(mic.Presses == 2 && mic.Muted == true, "respect existing mute");
mic.Muted = false;
Step(901, ["First"]);
mic.Muted = false;
Step(902, ["First"]);
mic.Muted = true;
Step(1190, []);
Check(mic.Presses == 3 && mic.Muted == true, "respect manual override");
Console.WriteLine("PASS existing mute and manual override");

var lost = new Button();
var other = new Button();
var gone = new MuteLease();
gone.Update(true, () => lost);
lost.Muted = null;
gone.Update(true, () => other);
gone.Update(false, () => other);
Check(gone.NeedsCheck && lost.Presses == 1 && other.Presses == 0, "session replaced");
var refused = new Button { Refuse = true };
var failed = new MuteLease();
failed.Update(true, () => refused);
failed.Update(true, () => refused);
failed.Update(false, () => refused);
Check(failed.NeedsCheck && refused.Presses == 1, "never retry unconfirmed toggle");
var cancelled = new MuteLease();
cancelled.Update(true, () => other);
cancelled.Update(false, () => null);
Check(other.Presses == 2 && other.Muted == false, "clean cancellation");
var crash = new MuteLease();
crash.Update(true, () => other);
other.Broken = true;
crash.Update(false, () => other);
Check(crash.NeedsCheck && other.Presses == 3, "stale UI state on shutdown");
Console.WriteLine("PASS session loss, stale controls, failed writes, cancellation and shutdown");

foreach (bool incomplete in new[] { false, true })
{
    var gate = new Activity();
    var call = new Button();
    var hold = new MuteLease();
    hold.Update(gate.Update(0, ["First"], watches, incomplete:true), () => call);
    if (incomplete) hold.Update(gate.Update(600, [], watches, incomplete:true), () => call);
    hold.Stop();
    Check(hold.NeedsCheck && call.Presses == 1 && call.Muted == true, "stop while busy or ambiguous");
}
var prior = new Button { Muted = true };
var observe = new MuteLease();
observe.Update(true, () => prior);
prior.Muted = false;
Check(observe.Update(true, () => prior) == "Manual override" && prior.Presses == 0, "preexisting mute changed");
observe.Update(false, () => prior);
Check(prior.Presses == 0, "no restore of preexisting mute");
Console.WriteLine("PASS ambiguous capture, interrupted exit and changes to preexisting mute");

var lookup = new Lookup();
var rapid = new Button();
Check(lookup.Find(0, () => rapid) == rapid && lookup.Find(375, () => rapid) == rapid, "no throttle after success");
Check(lookup.Find(380, () => null) == null && lookup.Find(390, () => rapid) == null, "throttle failure");
lookup.Reset();
Check(lookup.Find(660, () => rapid) == rapid, "new recording resets failure throttle");
Console.WriteLine("PASS rapid recordings after successful and failed call lookup");

var uncertain = new MuteLease();
var flicker = new Button();
uncertain.Update(true, () => flicker);
flicker.MissOnce = true;
uncertain.Update(false, () => flicker);
Check(uncertain.NeedsCheck && flicker.Presses == 1 && flicker.Muted == true, "unknown first read blocks restore");
Console.WriteLine("PASS transient unknown state on restore");

sealed class Button : IMic
{
    public int Presses { get; private set; }
    public bool Refuse { get; init; }
    public bool Broken { get; set; }
    public bool MissOnce { get; set; }
    private bool? muted = false;
    public bool? Muted
    {
        get
        {
            if (MissOnce) { MissOnce = false; return null; }
            return Broken ? throw new InvalidOperationException() : muted;
        }
        set => muted = value;
    }
    public bool PressIf(bool expected)
    {
        if (Muted != expected) throw new Exception("Blind press");
        Presses++;
        if (!Refuse) Muted = !expected;
        return !Refuse;
    }
}
