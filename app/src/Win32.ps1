# Win32 helpers for driving the Mengtai auto-layout window. Dot-source this file.

Add-Type -AssemblyName System.Drawing, System.Windows.Forms

if (-not ('MtWin' -as [type])) {
Add-Type -ReferencedAssemblies System.Drawing, System.Windows.Forms -TypeDefinition @"
using System;
using System.Text;
using System.Threading;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows.Forms;

[ComImport, Guid("000214E6-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IMtShellFolder {
    void ParseDisplayName(IntPtr hwnd, IntPtr pbc, [MarshalAs(UnmanagedType.LPWStr)] string name, out uint eaten, out IntPtr pidl, ref uint attrs);
    void EnumObjects(IntPtr hwnd, int flags, out IntPtr enumIDList);
    void BindToObject(IntPtr pidl, IntPtr pbc, ref Guid riid, out IntPtr ppv);
    void BindToStorage(IntPtr pidl, IntPtr pbc, ref Guid riid, out IntPtr ppv);
    [PreserveSig] int CompareIDs(IntPtr lParam, IntPtr pidl1, IntPtr pidl2);
    void CreateViewObject(IntPtr hwnd, ref Guid riid, out IntPtr ppv);
    void GetAttributesOf(uint cidl, [MarshalAs(UnmanagedType.LPArray)] IntPtr[] apidl, ref uint rgfInOut);
    void GetUIObjectOf(IntPtr hwnd, uint cidl, [MarshalAs(UnmanagedType.LPArray)] IntPtr[] apidl, ref Guid riid, IntPtr rgfReserved, out IntPtr ppv);
    void GetDisplayNameOf(IntPtr pidl, uint flags, IntPtr pName);
    void SetNameOf(IntPtr hwnd, IntPtr pidl, [MarshalAs(UnmanagedType.LPWStr)] string name, uint flags, out IntPtr ppidlOut);
}

public static class MtWin {
    [DllImport("shell32.dll", CharSet=CharSet.Unicode)] static extern int SHParseDisplayName(string name, IntPtr bc, out IntPtr pidl, uint sfgaoIn, out uint sfgaoOut);
    [DllImport("shell32.dll")] static extern int SHBindToParent(IntPtr pidl, ref Guid riid, [MarshalAs(UnmanagedType.Interface)] out IMtShellFolder ppv, out IntPtr ppidlLast);

    // The same drag data Explorer produces for these files (file list plus shell item list).
    // All files must be in one folder. Returns the data and the item lists to free afterwards.
    public static object ShellDataObject(string[] paths, List<IntPtr> toFree) {
        Guid iidFolder = new Guid("000214E6-0000-0000-C000-000000000046");
        Guid iidData = new Guid("0000010e-0000-0000-C000-000000000046");
        IMtShellFolder parent = null;
        var lasts = new IntPtr[paths.Length];
        for (int i = 0; i < paths.Length; i++) {
            IntPtr pidl; uint outAttrs;
            int hr = SHParseDisplayName(paths[i], IntPtr.Zero, out pidl, 0, out outAttrs);
            if (hr != 0) throw new Exception("SHParseDisplayName failed for " + paths[i] + " (0x" + hr.ToString("X") + ")");
            toFree.Add(pidl);
            IMtShellFolder folder; IntPtr last;
            hr = SHBindToParent(pidl, ref iidFolder, out folder, out last);
            if (hr != 0) throw new Exception("SHBindToParent failed (0x" + hr.ToString("X") + ")");
            if (parent == null) parent = folder;
            lasts[i] = last;
        }
        IntPtr ppv;
        parent.GetUIObjectOf(IntPtr.Zero, (uint)lasts.Length, lasts, ref iidData, IntPtr.Zero, out ppv);
        object data = Marshal.GetObjectForIUnknown(ppv);
        Marshal.Release(ppv);
        return data;
    }
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, EnumProc cb, IntPtr l);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, int dx, int dy, uint data, UIntPtr extra);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint f, UIntPtr extra);
    [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
    [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr h, int id);
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
    [DllImport("user32.dll")] public static extern short GetAsyncKeyState(int vk);
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(POINT p);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr h, uint flags);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out RECT r, int size);
    [DllImport("user32.dll", CharSet=CharSet.Unicode, EntryPoint="SendMessageTimeoutW")]
    static extern IntPtr SendMessageTimeoutS(IntPtr h, uint msg, IntPtr w, StringBuilder l, uint flags, uint timeout, out IntPtr res);
    [DllImport("user32.dll", CharSet=CharSet.Unicode, EntryPoint="SendMessageTimeoutW")]
    static extern IntPtr SendMessageTimeoutStr(IntPtr h, uint msg, IntPtr w, string l, uint flags, uint timeout, out IntPtr res);
    [DllImport("user32.dll", EntryPoint="SendMessageTimeoutW")]
    static extern IntPtr SendMessageTimeoutI(IntPtr h, uint msg, IntPtr w, IntPtr l, uint flags, uint timeout, out IntPtr res);

    public static string ClassOf(IntPtr h) { var sb = new StringBuilder(256); GetClassName(h, sb, 256); return sb.ToString(); }
    public static uint PidOf(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return pid; }

    public static long Msg(IntPtr h, uint msg) {
        IntPtr res;
        if (SendMessageTimeoutI(h, msg, IntPtr.Zero, IntPtr.Zero, 2, 1000, out res) == IntPtr.Zero) return -1;
        return res.ToInt64();
    }
    public static string TextOf(IntPtr h) {
        long len = Msg(h, 0x000E);
        if (len <= 0) return "";
        if (len > 1000) len = 1000;
        var sb = new StringBuilder((int)len + 1);
        IntPtr res;
        SendMessageTimeoutS(h, 0x000D, new IntPtr(len + 1), sb, 2, 1000, out res);
        return sb.ToString();
    }
    // Title of a window as Windows stores it. Unlike TextOf it never waits for a busy program.
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int InternalGetWindowText(IntPtr h, StringBuilder s, int n);
    public static string Caption(IntPtr h) { var sb = new StringBuilder(512); InternalGetWindowText(h, sb, 512); return sb.ToString(); }
    public static bool SetText(IntPtr h, string text) {
        IntPtr res;
        return SendMessageTimeoutStr(h, 0x000C, IntPtr.Zero, text, 2, 2000, out res) != IntPtr.Zero;
    }
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern IntPtr GetParent(IntPtr h);
    [DllImport("user32.dll")] public static extern int GetDlgCtrlID(IntPtr h);
    // Menu command to a window (like choosing it from its menu). Posted: never blocks on dialogs it opens.
    public static bool PostCommand(IntPtr h, int id) { return PostMessage(h, 0x0111, new IntPtr(id), IntPtr.Zero); }
    // Press a dialog button without the mouse: WM_COMMAND/BN_CLICKED to its parent. Posted, so a dialog it opens does not block us.
    public static bool PostButton(IntPtr button) {
        int id = GetDlgCtrlID(button);
        return PostMessage(GetParent(button), 0x0111, new IntPtr(id & 0xFFFF), button);
    }
    // First visible Button among all descendants whose text contains the given text (the & of shortcuts ignored).
    public static IntPtr FindButton(IntPtr parent, string text) {
        foreach (var h in Children(parent))
            if (IsWindowVisible(h) && ClassOf(h) == "Button" && TextOf(h).Replace("&", "").Contains(text)) return h;
        return IntPtr.Zero;
    }
    public static IntPtr FindStaticContaining(IntPtr parent, string text) {
        foreach (var h in Children(parent))
            if (ClassOf(h) == "Static" && TextOf(h).Contains(text)) return h;
        return IntPtr.Zero;
    }
    public static void Click(IntPtr h) { IntPtr res; SendMessageTimeoutI(h, 0x00F5, IntPtr.Zero, IntPtr.Zero, 2, 2000, out res); }

    public static List<IntPtr> TopWindows() {
        var list = new List<IntPtr>();
        EnumWindows((h, l) => { list.Add(h); return true; }, IntPtr.Zero);
        return list;
    }
    public static List<IntPtr> Children(IntPtr p) {
        var list = new List<IntPtr>();
        EnumChildWindows(p, (h, l) => { list.Add(h); return true; }, IntPtr.Zero);
        return list;
    }
    public static IntPtr FindTopByClass(string cls) {
        foreach (var h in TopWindows()) if (IsWindowVisible(h) && ClassOf(h) == cls) return h;
        return IntPtr.Zero;
    }
    public static IntPtr FindTopDialog(string title, uint pid) {
        foreach (var h in TopWindows())
            if (IsWindowVisible(h) && ClassOf(h) == "#32770" && PidOf(h) == pid && TextOf(h) == title) return h;
        return IntPtr.Zero;
    }
    public static IntPtr FindChildByClass(IntPtr p, string cls) {
        foreach (var h in Children(p)) if (ClassOf(h) == cls) return h;
        return IntPtr.Zero;
    }

    // Visible frame of a window (without the invisible resize border Windows 10 adds).
    public static int[] Bounds(IntPtr h) {
        RECT r;
        if (DwmGetWindowAttribute(h, 9, out r, Marshal.SizeOf(typeof(RECT))) != 0) GetWindowRect(h, out r);
        return new int[] { r.L, r.T, r.R - r.L, r.B - r.T };
    }

    // From here on this thread works in real screen pixels on every monitor, whatever scaling each one has.
    // Returns the old setting for LeaveRealPixels; Zero when this Windows cannot do it (older than 10).
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr c);
    public static IntPtr EnterRealPixels() {
        try {
            IntPtr old = SetThreadDpiAwarenessContext(new IntPtr(-4));
            return old != IntPtr.Zero ? old : SetThreadDpiAwarenessContext(new IntPtr(-3));
        } catch (EntryPointNotFoundException) { return IntPtr.Zero; }
    }
    public static void LeaveRealPixels(IntPtr old) { if (old != IntPtr.Zero) SetThreadDpiAwarenessContext(old); }

    [StructLayout(LayoutKind.Sequential)] struct MONITORINFO { public int Size; public RECT Monitor, Work; public uint Flags; }
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO mi);
    [DllImport("shcore.dll")] static extern int GetDpiForMonitor(IntPtr m, int type, out uint x, out uint y);
    // Usable part (without the taskbar) of the screen a window is on: left, top, width, height.
    public static int[] WorkArea(IntPtr h) {
        var mi = new MONITORINFO(); mi.Size = Marshal.SizeOf(typeof(MONITORINFO));
        GetMonitorInfo(MonitorFromWindow(h, 2), ref mi);
        return new int[] { mi.Work.L, mi.Work.T, mi.Work.R - mi.Work.L, mi.Work.B - mi.Work.T };
    }
    // Display scaling of the screen a window is on: 1 = 100%, 1.25 = 125%. 0 when unknown.
    public static double MonitorScale(IntPtr h) {
        try {
            uint x, y;
            return GetDpiForMonitor(MonitorFromWindow(h, 2), 0, out x, out y) == 0 ? x / 96.0 : 0;
        } catch (Exception) { return 0; }
    }
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int hh, uint flags);
    [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
    public static void MoveBy(IntPtr h, int dx, int dy) {
        RECT r; GetWindowRect(h, out r);
        SetWindowPos(h, IntPtr.Zero, r.L + dx, r.T + dy, 0, 0, 0x0015);   // keep size, order and focus
    }
    // Number of rows when the window has a standard Windows list; -1 when it has none.
    public static long ListCount(IntPtr h) {
        foreach (var c in Children(h)) if (IsWindowVisible(c) && ClassOf(c) == "SysListView32") return Msg(c, 0x1004);
        return -1;
    }

    // Top-level window under a screen point.
    public static IntPtr RootAt(int x, int y) {
        POINT p; p.X = x; p.Y = y;
        IntPtr h = WindowFromPoint(p);
        return h == IntPtr.Zero ? IntPtr.Zero : GetAncestor(h, 2);
    }
    // Works on every monitor (virtual desktop coordinates).
    static void MoveAbs(int x, int y) {
        int vx = GetSystemMetrics(76), vy = GetSystemMetrics(77), vw = GetSystemMetrics(78), vh = GetSystemMetrics(79);
        SetCursorPos(x, y);
        mouse_event(0x0001 | 0x8000 | 0x4000, (int)(((x - vx) * 65535.0) / (vw - 1)), (int)(((y - vy) * 65535.0) / (vh - 1)), 0, UIntPtr.Zero);
    }
    public static void ClickAt(int x, int y) {
        MoveAbs(x, y); Thread.Sleep(60);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(40);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
    }
    public static void CtrlA() {
        keybd_event(0x11, 0x1D, 0, UIntPtr.Zero); Thread.Sleep(50);
        keybd_event(0x41, 0x1E, 0, UIntPtr.Zero); Thread.Sleep(50);
        keybd_event(0x41, 0x1E, 2, UIntPtr.Zero); Thread.Sleep(50);
        keybd_event(0x11, 0x1D, 2, UIntPtr.Zero);
    }
    // Lets a background program bring another window to the front.
    public static void Activate(IntPtr h) {
        if (IsIconic(h)) ShowWindow(h, 9);
        keybd_event(0x12, 0, 0, UIntPtr.Zero);
        keybd_event(0x12, 0, 2, UIntPtr.Zero);
        SetForegroundWindow(h);
    }

    // Real OLE drag-and-drop of files, the same as a person dragging them from Explorer.
    // Presses the mouse on a small window of ours, then a background thread carries the
    // cursor to (tx,ty) and releases. Must be called on an STA thread.
    // Returns "Blocked" when another window covers the drop point; the drag is then cancelled.
    public static string DropFiles(string[] paths, IntPtr target, int tx, int ty, int fx, int fy) {
        // Build the drag data before touching the mouse, so a failure here presses nothing.
        var toFree = new List<IntPtr>();
        DataObject data;
        try { data = new DataObject(ShellDataObject(paths, toFree)); }
        catch { foreach (var p in toFree) Marshal.FreeCoTaskMem(p); throw; }
        var f = new Form();
        f.FormBorderStyle = FormBorderStyle.None;
        f.StartPosition = FormStartPosition.Manual;
        f.ShowInTaskbar = false;
        f.TopMost = true;
        f.BackColor = System.Drawing.Color.Orange;
        // Start point: empty bottom-right corner of the file list, so the whole drag stays inside the list
        // and never passes over the settings on the left.
        f.Bounds = new System.Drawing.Rectangle(fx, fy, 60, 30);
        f.Show();
        Application.DoEvents();
        int sx = f.Left + 30, sy = f.Top + 15;
        if (RootAt(sx, sy) != f.Handle) { f.Close(); f.Dispose(); foreach (var p in toFree) Marshal.FreeCoTaskMem(p); return "NoSpot"; }
        MoveAbs(sx, sy); Thread.Sleep(80);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        Application.DoEvents(); Thread.Sleep(80);
        bool blocked = false;
        var t = new Thread(() => {
            EnterRealPixels();
            Thread.Sleep(250);
            for (int i = 1; i <= 15; i++) {
                MoveAbs(sx + (tx - sx) * i / 15, sy + (ty - sy) * i / 15);
                Thread.Sleep(30);
            }
            Thread.Sleep(400);
            MoveAbs(tx + 2, ty + 2);
            Thread.Sleep(300);
            if (RootAt(tx + 2, ty + 2) != target) {
                blocked = true;
                keybd_event(0x1B, 0, 0, UIntPtr.Zero);
                keybd_event(0x1B, 0, 2, UIntPtr.Zero);
                Thread.Sleep(150);
                MoveAbs(sx, sy);
                Thread.Sleep(100);
            }
            mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
        });
        t.IsBackground = true;
        t.Start();
        DragDropEffects r;
        try {
            r = f.DoDragDrop(data, DragDropEffects.Copy);
        } finally {
            t.Join(5000);
            f.Close();
            f.Dispose();
            foreach (var p in toFree) Marshal.FreeCoTaskMem(p);
        }
        return blocked ? "Blocked" : r.ToString();
    }
}
"@
}

[void][MtWin]::SetProcessDPIAware()

function Find-LayoutWindow {
    return [MtWin]::FindTopByClass('Maintop Auto Layout')
}

# Display scaling of the screen the window is on: 1 = 100%, 1.25 = 125%.
function Get-SystemScale([IntPtr]$h = [IntPtr]::Zero) {
    $s = 0
    if ($h -ne [IntPtr]::Zero) { $s = [MtWin]::MonitorScale($h) }
    if ($s -le 0) {
        $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
        try { $s = $g.DpiX / 96.0 } finally { $g.Dispose() }
    }
    return [Math]::Round($s, 2)
}

function Get-WindowBounds([IntPtr]$h) {
    $b = [MtWin]::Bounds($h)
    return New-Object System.Drawing.Rectangle $b[0], $b[1], $b[2], $b[3]
}

# Picture of a region of a window. $region is relative to the window's visible top-left.
# Method 'Screen' copies what is on screen (window must be in front); 'Print' asks the window to draw itself.
function Get-WindowImage([IntPtr]$h, [System.Drawing.Rectangle]$region, [string]$method = 'Screen') {
    $b = Get-WindowBounds $h
    if ($region.IsEmpty) { $region = New-Object System.Drawing.Rectangle 0, 0, $b.Width, $b.Height }
    $bmp = New-Object System.Drawing.Bitmap $region.Width, $region.Height
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    if ($method -eq 'Print') {
        $full = New-Object System.Drawing.Bitmap $b.Width, $b.Height
        $gf = [System.Drawing.Graphics]::FromImage($full)
        $hdc = $gf.GetHdc()
        [void][MtWin]::PrintWindow($h, $hdc, 2)
        $gf.ReleaseHdc($hdc); $gf.Dispose()
        $g.DrawImage($full, (New-Object System.Drawing.Rectangle 0, 0, $region.Width, $region.Height), $region, [System.Drawing.GraphicsUnit]::Pixel)
        $full.Dispose()
    } else {
        $g.CopyFromScreen($b.X + $region.X, $b.Y + $region.Y, 0, 0, $region.Size)
    }
    $g.Dispose()
    return $bmp
}
