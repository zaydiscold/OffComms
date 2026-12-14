using System.Diagnostics;
using System.Runtime.InteropServices;

namespace OffComms;

// Only session identity and activity are queried. Capture volume is endpoint-wide.
internal sealed class Capture : IDisposable
{
    private readonly IDevices devices = (IDevices)Activator.CreateInstance(
        Type.GetTypeFromCLSID(new Guid("BCDE0395-E52F-467C-8E3D-C4579291692E"), true)!)!;

    public bool Incomplete { get; private set; }

    public HashSet<string> Scan()
    {
        Incomplete = false;
        var active = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        devices.EnumAudioEndpoints(1, 1, out var endpoints); // capture, active devices
        try
        {
            endpoints.GetCount(out int count);
            if (count == 0) throw new InvalidOperationException("No capture endpoints");
            for (int i = 0; i < count; i++)
            {
                endpoints.Item(i, out var endpoint);
                try { ReadDevice(endpoint, active); }
                finally { Marshal.ReleaseComObject(endpoint); }
            }
        }
        finally { Marshal.ReleaseComObject(endpoints); }
        return active;
    }

    private void ReadDevice(IDevice endpoint, HashSet<string> active)
    {
        var iid = typeof(IManager).GUID;
        endpoint.Activate(ref iid, 23, IntPtr.Zero, out var manager);
        try
        {
            ((IManager)manager).GetSessionEnumerator(out var list);
            try
            {
                list.GetCount(out var n);
                for (int j = 0; j < n; j++)
                {
                    list.GetSession(j, out var raw);
                    try
                    {
                        var control = (IControl2)raw;
                        control.GetState(out var state);
                        if (state != 1) continue;
                        int hr = control.GetProcessId(out int pid);
                        Marshal.ThrowExceptionForHR(hr);
                        // A shared session only reports one of its processes.
                        if (hr != 0 || pid == 0) { Incomplete = true; continue; }
                        using var process = Process.GetProcessById(pid);
                        active.Add(process.ProcessName);
                    }
                    finally { Marshal.ReleaseComObject(raw); }
                }
            }
            finally { Marshal.ReleaseComObject(list); }
        }
        finally { Marshal.ReleaseComObject(manager); }
    }

    public void Dispose() => Marshal.ReleaseComObject(devices);

    // Vtable order from mmdeviceapi.h and audiopolicy.h. The session enumerator
    // returns a base interface, so query IAudioSessionControl2 explicitly.
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDevices { void EnumAudioEndpoints(int flow, int flags, out ICollection endpoints); }

    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface ICollection { void GetCount(out int count); void Item(int i, out IDevice device); }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDevice
    {
        void Activate(ref Guid id, int context, IntPtr parameters, [MarshalAs(UnmanagedType.IUnknown)] out object result);
    }

    [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IManager
    {
        void GetAudioSessionControl(IntPtr guid, int flags, out IntPtr control);
        void GetSimpleAudioVolume(IntPtr guid, int flags, out IntPtr volume);
        void GetSessionEnumerator(out ISessions sessions);
    }

    [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface ISessions
    {
        void GetCount(out int count);
        void GetSession(int index, [MarshalAs(UnmanagedType.IUnknown)] out object session);
    }

    [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IControl2
    {
        void GetState(out int state);
        void GetDisplayName(out IntPtr name);
        void SetDisplayName(IntPtr name, IntPtr context);
        void GetIconPath(out IntPtr path);
        void SetIconPath(IntPtr path, IntPtr context);
        void GetGroupingParam(out Guid guid);
        void SetGroupingParam(ref Guid guid, IntPtr context);
        void RegisterAudioSessionNotification(IntPtr client);
        void UnregisterAudioSessionNotification(IntPtr client);
        void GetSessionIdentifier(out IntPtr id);
        void GetSessionInstanceIdentifier(out IntPtr id);
        [PreserveSig] int GetProcessId(out int pid);
    }
}
