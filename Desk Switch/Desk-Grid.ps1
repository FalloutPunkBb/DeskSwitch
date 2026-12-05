# Reads and sets Windows' "Align icons to grid" for the desktop.
# Dot-source it for the functions, or run it:
#   Desk-Grid.ps1 -Mode Get | On | Off | Record | RestoreOriginal
# Output: "on", "off" or "unknown" (the state read back after the change).
# Order of methods: 1) the desktop shell view (IFolderView2.SetCurrentFolderFlags),
# 2) the desktop's own "Align icons to grid" menu command, 3) the saved view
# setting in the registry (FFlags), which Explorer may only pick up after sign-out.
param([ValidateSet('', 'Get', 'On', 'Off', 'Record', 'RestoreOriginal')][string]$Mode = '')

$GridRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$GridStateFile = Join-Path $GridRoot 'original-grid.txt'
$GridLog = Join-Path $GridRoot 'switch.log'

if (-not ('DeskAlign' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class DeskAlign {
    const uint FWF_SNAPTOGRID = 0x4;
    const int SWC_DESKTOP = 8;
    const int SWFO_NEEDDISPATCH = 1;
    const uint WM_COMMAND = 0x0111;
    const uint LVM_GETEXTENDEDLISTVIEWSTYLE = 0x1037;
    const int LVS_EX_SNAPTOGRID = 0x00080000;
    const int CMD_ALIGN_TO_GRID = 0x7052;

    [ComImport, Guid("85CB6900-4D95-11CF-960C-0080C7F4EE85"), InterfaceType(ComInterfaceType.InterfaceIsDual)]
    interface IShellWindows {
        // Slots before FindWindowSW; never called, only keep the vtable order.
        void _Count(); void _Item(); void _NewEnum(); void _Register(); void _RegisterPending();
        void _Revoke(); void _OnNavigate(); void _OnActivated();
        [PreserveSig]
        int FindWindowSW([In] ref object pvarLoc, [In] ref object pvarLocRoot, int swClass,
            out int phwnd, int swfwOptions, [MarshalAs(UnmanagedType.IDispatch)] out object ppdispOut);
    }

    [ComImport, Guid("6D5140C1-7436-11CE-8034-00AA006009FA"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IServiceProvider {
        [PreserveSig]
        int QueryService([In] ref Guid guidService, [In] ref Guid riid, out IntPtr ppvObject);
    }

    [ComImport, Guid("000214E2-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IShellBrowser {
        void _GetWindow(); void _ContextSensitiveHelp();
        void _InsertMenusSB(); void _SetMenuSB(); void _RemoveMenusSB(); void _SetStatusTextSB();
        void _EnableModelessSB(); void _TranslateAcceleratorSB(); void _BrowseObject();
        void _GetViewStateStream(); void _GetControlWindow(); void _SendControlMsg();
        [PreserveSig]
        int QueryActiveShellView(out IntPtr ppshv);
    }

    [ComImport, Guid("1AF3A467-214F-4298-908E-06B03E0B39F9"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IFolderView2 {
        // IFolderView (14 methods)
        void _GetCurrentViewMode(); void _SetCurrentViewMode(); void _GetFolder(); void _Item();
        void _ItemCount(); void _Items(); void _GetSelectionMarkedItem(); void _GetFocusedItem();
        void _GetItemPosition(); void _GetSpacing(); void _GetDefaultSpacing(); void _GetAutoArrange();
        void _SelectItem(); void _SelectAndPositionItems();
        // IFolderView2, up to the two we use
        void _SetGroupBy(); void _GetGroupBy(); void _SetViewProperty(); void _GetViewProperty();
        void _SetTileViewProperties(); void _SetExtendedTileViewProperties(); void _SetText();
        [PreserveSig] int SetCurrentFolderFlags(uint dwMask, uint dwFlags);
        [PreserveSig] int GetCurrentFolderFlags(out uint pdwFlags);
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string title);
    [DllImport("user32.dll")]
    static extern IntPtr SendMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    static IFolderView2 DesktopView() {
        object shellWindows = null, disp = null;
        try {
            Type t = Type.GetTypeFromCLSID(new Guid("9BA05972-F6A8-11CF-A442-00A0C90A8F39"));
            shellWindows = Activator.CreateInstance(t);
            IShellWindows sw = (IShellWindows)shellWindows;
            object loc = 0;            // CSIDL_DESKTOP as VT_I4
            object root = null;        // VT_EMPTY
            int hwnd;
            if (sw.FindWindowSW(ref loc, ref root, SWC_DESKTOP, out hwnd, SWFO_NEEDDISPATCH, out disp) != 0 || disp == null) return null;
            IServiceProvider sp = (IServiceProvider)disp;
            Guid sid = new Guid("4C96BE40-915C-11CF-99D3-00AA004AE837");   // SID_STopLevelBrowser
            Guid iid = typeof(IShellBrowser).GUID;
            IntPtr pBrowser;
            if (sp.QueryService(ref sid, ref iid, out pBrowser) != 0 || pBrowser == IntPtr.Zero) return null;
            IShellBrowser browser = (IShellBrowser)Marshal.GetObjectForIUnknown(pBrowser);
            Marshal.Release(pBrowser);
            IntPtr pView;
            if (browser.QueryActiveShellView(out pView) != 0 || pView == IntPtr.Zero) return null;
            object view = Marshal.GetObjectForIUnknown(pView);
            Marshal.Release(pView);
            return view as IFolderView2;
        }
        catch { return null; }
    }

    static IntPtr DefView() {
        IntPtr def = FindWindowEx(FindWindow("Progman", null), IntPtr.Zero, "SHELLDLL_DefView", null);
        if (def != IntPtr.Zero) return def;
        IntPtr worker = IntPtr.Zero;
        while ((worker = FindWindowEx(IntPtr.Zero, worker, "WorkerW", null)) != IntPtr.Zero) {
            def = FindWindowEx(worker, IntPtr.Zero, "SHELLDLL_DefView", null);
            if (def != IntPtr.Zero) return def;
        }
        return IntPtr.Zero;
    }

    // 1 = on, 0 = off, -1 = could not read. The view's own flags first, then the
    // live desktop list's snap style.
    public static int Get() {
        IFolderView2 fv = DesktopView();
        uint flags;
        try { if (fv != null && fv.GetCurrentFolderFlags(out flags) == 0) return (flags & FWF_SNAPTOGRID) != 0 ? 1 : 0; } catch { }
        IntPtr def = DefView();
        IntPtr list = def == IntPtr.Zero ? IntPtr.Zero : FindWindowEx(def, IntPtr.Zero, "SysListView32", null);
        if (list != IntPtr.Zero) {
            int ex = (int)SendMessage(list, LVM_GETEXTENDEDLISTVIEWSTYLE, IntPtr.Zero, IntPtr.Zero);
            return (ex & LVS_EX_SNAPTOGRID) != 0 ? 1 : 0;
        }
        return -1;
    }

    // Returns the method that worked: "view", "menu", or "" (caller falls back to the registry).
    public static string Set(bool on) {
        IFolderView2 fv = DesktopView();
        if (fv != null) {
            try {
                if (fv.SetCurrentFolderFlags(FWF_SNAPTOGRID, on ? FWF_SNAPTOGRID : 0) == 0 && Get() == (on ? 1 : 0)) return "view";
            }
            catch { }
        }
        // The menu command toggles, so only send it when the state is wrong.
        int now = Get();
        if (now == (on ? 1 : 0)) return "menu";
        if (now == -1) return "";
        IntPtr def = DefView();
        if (def == IntPtr.Zero) return "";
        SendMessage(def, WM_COMMAND, (IntPtr)CMD_ALIGN_TO_GRID, IntPtr.Zero);
        return Get() == (on ? 1 : 0) ? "menu" : "";
    }

    public static void RefreshDesktop() {
        IntPtr def = DefView();
        if (def != IntPtr.Zero) SendMessage(def, WM_COMMAND, (IntPtr)0x7103, IntPtr.Zero);
    }
}
'@
}

function Write-GridLog([string]$Text) {
    try { Add-Content -LiteralPath $GridLog -Value ("{0} {1}" -f (Get-Date -Format s), $Text) } catch { }
}

function Get-DeskAlign {
    $v = [DeskAlign]::Get()
    if ($v -eq 1) { return 'on' }
    if ($v -eq 0) { return 'off' }
    # Last resort: the saved desktop view setting.
    try {
        $f = (Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\Shell\Bags\1\Desktop' -Name FFlags -ErrorAction Stop).FFlags
        if (([uint32]$f -band 4) -ne 0) { return 'on' } else { return 'off' }
    } catch { return 'unknown' }
}

function Set-DeskAlign([bool]$On) {
    $how = [DeskAlign]::Set($On)
    if (-not $how) {
        # Registry only as a last resort; Explorer may need a sign-out to pick it up.
        try {
            $key = 'HKCU:\Software\Microsoft\Windows\Shell\Bags\1\Desktop'
            $f = [uint32](Get-ItemProperty -LiteralPath $key -Name FFlags -ErrorAction Stop).FFlags
            $f = if ($On) { $f -bor 4 } else { $f -band (-bnot [uint32]4) }
            Set-ItemProperty -LiteralPath $key -Name FFlags -Value ([int]$f) -Type DWord
            [DeskAlign]::RefreshDesktop()
            $how = 'registry'
        } catch { $how = 'failed' }
    }
    $state = Get-DeskAlign
    Write-GridLog "GRID set=$(if ($On) { 'on' } else { 'off' }) via=$how now=$state"
    return $state
}

if ($Mode) {
    switch ($Mode) {
        'Get' { Get-DeskAlign }
        'On'  { Set-DeskAlign $true }
        'Off' { Set-DeskAlign $false }
        'Record' {
            # Only the first install records, so a re-install can't overwrite the real original.
            if (-not (Test-Path -LiteralPath $GridStateFile)) {
                $now = Get-DeskAlign
                [System.IO.File]::WriteAllText($GridStateFile, $now)
                Write-GridLog "GRID original=$now"
            }
            Set-DeskAlign $false
        }
        'RestoreOriginal' {
            $orig = if (Test-Path -LiteralPath $GridStateFile) { ([System.IO.File]::ReadAllText($GridStateFile)).Trim() } else { '' }
            if ($orig -eq 'on' -or $orig -eq 'off') {
                Set-DeskAlign ($orig -eq 'on')
                Remove-Item -LiteralPath $GridStateFile -Force -ErrorAction SilentlyContinue
            }
            else { Write-GridLog "GRID restore skipped (no record)"; Get-DeskAlign }
        }
    }
}
