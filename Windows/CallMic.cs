using System.Diagnostics;
using System.Windows.Automation;

namespace OffComms;

internal sealed class CallMic(AutomationElement mic, AutomationElement call, AutomationElement? deafen) : IMic
{
    private static Condition Name(string name) => new PropertyCondition(AutomationElement.NameProperty, name);
    private static Condition Id(string id) => new PropertyCondition(AutomationElement.AutomationIdProperty, id);
    private static readonly Condition Button = new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.Button);
    private static readonly Condition Switch = new OrCondition(Button,
        new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.CheckBox));

    private static AutomationElement? Unique(AutomationElement root, Condition condition)
    {
        var result = root.FindAll(TreeScope.Descendants, condition);
        return result.Count == 1 ? result[0] : null;
    }

    public static IMic? Find(string app)
    {
        var teams = app == "ms-teams";
        var matches = new List<IMic>();
        var roots = AutomationElement.RootElement.FindAll(TreeScope.Children,
            new PropertyCondition(AutomationElement.ClassNameProperty, teams ? "TeamsWebView" : "Chrome_WidgetWin_1"));
        foreach (AutomationElement root in roots)
        {
            using var proc = Process.GetProcessById(root.Current.ProcessId);
            if (!app.Equals(proc.ProcessName, StringComparison.OrdinalIgnoreCase)) continue;
            var calls = root.FindAll(TreeScope.Descendants, new AndCondition(Button, teams ?
                new OrCondition(Id("hangup-button"), Id("hangup-button-secondary"), Name("Leave")) :
                Name("Disconnect")));
            if (calls.Count == 0) continue;
            if (calls.Count != 1 || matches.Count > 0) return null;
            var call = calls[0];
            var mute = Unique(root, new AndCondition(Switch, teams ? Id("microphone-button") :
                new OrCondition(Name("Mute"), Name("Unmute"))));
            if (mute == null) return null;
            var deafen = teams ? null : Unique(root, new AndCondition(Switch,
                new OrCondition(Name("Deafen"), Name("Undeafen"))));
            if (!teams && deafen == null) return null;
            matches.Add(new CallMic(mute, call, deafen));
        }
        return matches.Count == 1 ? matches[0] : null;
    }

    private static bool? Toggle(AutomationElement element)
    {
        if (!element.TryGetCurrentPattern(TogglePattern.Pattern, out var p)) return null;
        return ((TogglePattern)p).Current.ToggleState switch
        {
            ToggleState.On => true,
            ToggleState.Off => false,
            _ => null
        };
    }

    public bool? Muted
    {
        get
        {
            if (!call.Current.IsEnabled || !mic.Current.IsEnabled) return null;
            if (deafen != null)
            {
                if (call.Current.Name != "Disconnect" || mic.Current.Name is not ("Mute" or "Unmute")
                    || deafen.Current.Name is not ("Deafen" or "Undeafen") || Toggle(deafen) != false) return null;
                return Toggle(mic);
            }
            if (mic.Current.AutomationId != "microphone-button"
                || (call.Current.AutomationId is not ("hangup-button" or "hangup-button-secondary") && call.Current.Name != "Leave")
                || !mic.TryGetCurrentPattern(InvokePattern.Pattern, out _)) return null;
            var action = mic.Current.Name.Split(' ', '(')[0];
            return action switch { "Mute" => false, "Unmute" => true, _ => null };
        }
    }

    public bool PressIf(bool expected)
    {
        var pattern = deafen != null ? TogglePattern.Pattern : InvokePattern.Pattern;
        if (!mic.TryGetCurrentPattern(pattern, out var p) || Muted != expected) return false;
        if (p is TogglePattern toggle) toggle.Toggle();
        else ((InvokePattern)p).Invoke();
        for (int i = 0; i < 15; ++i)
        {
            Thread.Sleep(20);
            if (Muted == !expected) return true;
        }
        return false;
    }
}
