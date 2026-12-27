# How the tool looks on the taskbar: its own button, and what Windows keeps when that button is pinned.
# The window belongs to powershell.exe, so without this a pin would open PowerShell. Dot-source this file first.
# Rules: https://learn.microsoft.com/windows/win32/shell/appids

$script:AppId = 'MARKYangL.MengtaiBatchLayout'
$script:AppName = '蒙泰批量排版'

if (-not ('MtTaskbar' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;

[ComImport, Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IMtPropertyStore {
    void GetCount(out uint n);
    void GetAt(uint i, out MtTaskbar.Key key);
    void GetValue(ref MtTaskbar.Key key, out MtTaskbar.Value v);
    void SetValue(ref MtTaskbar.Key key, ref MtTaskbar.Value v);
    void Commit();
}
[ComImport, Guid("000214F9-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IMtShellLink {
    [PreserveSig] int GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n, IntPtr find, uint flags);
    void GetIDList(out IntPtr pidl);
    void SetIDList(IntPtr pidl);
    void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n);
    void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string s);
    void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n);
    void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string s);
    void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n);
    void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string s);
    void GetHotkey(out short k);
    void SetHotkey(short k);
    void GetShowCmd(out int c);
    void SetShowCmd(int c);
    void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] StringBuilder s, int n, out int i);
    void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string s, int i);
    void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string s, uint reserved);
    void Resolve(IntPtr h, uint flags);
    void SetPath([MarshalAs(UnmanagedType.LPWStr)] string s);
}

public static class MtTaskbar {
    [StructLayout(LayoutKind.Sequential)] public struct Key { public Guid Format; public int Id; }
    [StructLayout(LayoutKind.Sequential)] public struct Value { public ushort Type, R1, R2, R3; public IntPtr Data, Rest; }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);
    [DllImport("shell32.dll")] static extern int SHGetPropertyStoreForWindow(IntPtr h, ref Guid iid, out IMtPropertyStore store);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] static extern void SHChangeNotify(int what, uint flags, string path, IntPtr none);
    [DllImport("ole32.dll")] static extern int PropVariantClear(ref Value v);

    const int Command = 2, Icon = 3, Name = 4, Id = 5;   // System.AppUserModel.Relaunch*, System.AppUserModel.ID
    static Key KeyOf(int id) { return new Key { Format = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"), Id = id }; }

    // An empty text removes the value.
    static void Put(IMtPropertyStore s, int id, string text) {
        var k = KeyOf(id); var v = new Value();
        if (!string.IsNullOrEmpty(text)) { v.Type = 31; v.Data = Marshal.StringToCoTaskMemUni(text); }
        try { s.SetValue(ref k, ref v); } finally { PropVariantClear(ref v); }
    }
    static string Take(IMtPropertyStore s, int id) {
        var k = KeyOf(id); Value v;
        s.GetValue(ref k, out v);
        try { return v.Type == 31 ? Marshal.PtrToStringUni(v.Data) : ""; } finally { PropVariantClear(ref v); }
    }
    static IMtPropertyStore StoreOf(IntPtr window) {
        var iid = typeof(IMtPropertyStore).GUID; IMtPropertyStore s;
        int hr = SHGetPropertyStoreForWindow(window, ref iid, out s);
        if (hr != 0) Marshal.ThrowExceptionForHR(hr);
        return s;
    }

    // The id goes last: Windows reads the others when it changes.
    public static void SetWindow(IntPtr window, string command, string name, string icon, string id) {
        var s = StoreOf(window);
        try { Put(s, Command, command); Put(s, Name, name); Put(s, Icon, icon); Put(s, Id, id); } finally { Marshal.ReleaseComObject(s); }
    }
    public static string WindowValue(IntPtr window, int id) {
        var s = StoreOf(window);
        try { return Take(s, id); } finally { Marshal.ReleaseComObject(s); }
    }

    static object Open(string lnk, int mode) {
        object link = Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("00021401-0000-0000-C000-000000000046")));
        try { ((IPersistFile)link).Load(lnk, mode); return link; } catch { Marshal.ReleaseComObject(link); throw; }
    }
    // What a shortcut opens, its id, the arguments and the icon.
    public static string[] ReadShortcut(string lnk) {
        object link = Open(lnk, 0);
        try {
            var l = (IMtShellLink)link; int n;
            var path = new StringBuilder(1024); var arguments = new StringBuilder(1024); var icon = new StringBuilder(1024);
            l.GetPath(path, path.Capacity, IntPtr.Zero, 4);   // as written, without looking for the file
            l.GetArguments(arguments, arguments.Capacity); l.GetIconLocation(icon, icon.Capacity, out n);
            return new string[] { path.ToString(), Take((IMtPropertyStore)link, Id), arguments.ToString(), icon + "," + n };
        } finally { Marshal.ReleaseComObject(link); }
    }
    // A new shortcut. Unlike WScript.Shell it takes Chinese names on a Windows that is not set to Chinese.
    public static void NewShortcut(string lnk, string target, string folder, string id) {
        object link = Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("00021401-0000-0000-C000-000000000046")));
        try {
            var l = (IMtShellLink)link;
            l.SetPath(target); l.SetWorkingDirectory(folder); l.SetIconLocation(target, 0);
            try { var s = (IMtPropertyStore)link; Put(s, Id, id); s.Commit(); } catch { }
            ((IPersistFile)link).Save(lnk, true);
        } finally { Marshal.ReleaseComObject(link); }
    }
    // Gives a shortcut the id. With a target it also opens that from now on.
    public static void FixShortcut(string lnk, string id, string target, string folder) {
        object link = Open(lnk, 2);
        try {
            if (!string.IsNullOrEmpty(target)) {
                var l = (IMtShellLink)link;
                l.SetPath(target); l.SetArguments(""); l.SetWorkingDirectory(folder); l.SetIconLocation(target, 0);
            }
            var s = (IMtPropertyStore)link;
            Put(s, Id, id); s.Commit();
            ((IPersistFile)link).Save(lnk, true);
        } finally { Marshal.ReleaseComObject(link); }
        SHChangeNotify(0x2000, 5, lnk, IntPtr.Zero);
    }
}
"@
}

# What a pin has to open. Without the exe (it could not be built on this PC) the start script does the same.
function Get-OpenCommand([string]$base) {
    $exe = Join-Path $base "$($script:AppName).exe"
    if (Test-Path -LiteralPath $exe) { return @{ Command = "`"$exe`""; Icon = "$exe,0" } }
    return @{
        Command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$base\app\start.ps1`""
        Icon = "$base\app\app.ico,0"
    }
}
function Set-TaskbarWindow([IntPtr]$window, [string]$base) {
    $o = Get-OpenCommand $base
    [MtTaskbar]::SetWindow($window, $o.Command, $script:AppName, $o.Icon, $script:AppId)
}
# Windows wants the values removed before the window is gone.
function Clear-TaskbarWindow([IntPtr]$window) { [MtTaskbar]::SetWindow($window, '', '', '', '') }

# Desktop icon, Start menu, and icons already pinned: with the id of the window they and the window are one button.
# A pin made from the window by an older version opens PowerShell; it has our id, so it is ours to correct.
function Repair-Shortcuts([string]$base, [string[]]$dirs) {
    $exe = Join-Path $base "$($script:AppName).exe"
    if (-not (Test-Path -LiteralPath $exe)) { return }
    foreach ($d in $dirs) {
        foreach ($f in @(Get-ChildItem -LiteralPath $d -Filter '*.lnk' -File -ErrorAction SilentlyContinue)) {
            try {
                $target, $id = [MtTaskbar]::ReadShortcut($f.FullName)[0, 1]
                if ($target -eq $exe) { if ($id -ne $script:AppId) { [MtTaskbar]::FixShortcut($f.FullName, $script:AppId, '', '') } }
                elseif ($id -eq $script:AppId -and $target -like '*\powershell.exe') { [MtTaskbar]::FixShortcut($f.FullName, $script:AppId, $exe, $base) }
            } catch { }
        }
    }
}
function Get-ShortcutFolders {
    return @(
        [Environment]::GetFolderPath('Desktop')
        [Environment]::GetFolderPath('Programs')
        (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar')
    )
}
