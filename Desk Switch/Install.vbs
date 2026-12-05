' First run.
' From a download, copies this folder into the user folder as Desk Switch Main Install,
' then that copy puts the page buttons on the desktop and starts the screen watcher.
' A folder that already starts with Windows is left where it is.
' /dry prints the plan and does not change the PC.
' /selftest copies into a temp folder and deletes it. It does not install.
Dim fso, shell, folder, startup, existing, lnk, cmd, placed, home, dest
Dim startupPath, problems, runner
Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("Wscript.Shell")
folder = CleanPath(fso.GetParentFolderName(WScript.ScriptFullName))
placed = HasArg("/placed")
home = shell.ExpandEnvironmentStrings("%USERPROFILE%")
dest = CleanPath(home & "\Desk Switch Main Install")
startup = shell.SpecialFolders("Startup") & "\Desk Switch Screens.lnk"

If HasArg("/selftest") Then
    RunSelfTest
    WScript.Quit 0
End If

If HasArg("/dry") Then
    WScript.Echo "HERE " & folder
    WScript.Echo "DEST " & dest
    If SameFolder(folder, dest) Then
        WScript.Echo "INPLACE"
    Else
        startupPath = StartupVbsPath()
        If startupPath <> "" And fso.FileExists(startupPath) And RefersToFolder(StartupArgs(), folder) Then
            WScript.Echo "INPLACE-LIVE"
        ElseIf startupPath <> "" And fso.FileExists(startupPath) Then
            WScript.Echo "REFUSE " & CleanPath(fso.GetParentFolderName(startupPath))
        ElseIf InstallIsLive(dest) Then
            WScript.Echo "ALREADY " & dest
        Else
            WScript.Echo "PLACE " & dest
        End If
    End If
    WScript.Quit 0
End If

If Not SameFolder(folder, dest) Then
    startupPath = StartupVbsPath()
    If startupPath <> "" And fso.FileExists(startupPath) And RefersToFolder(StartupArgs(), folder) Then
        startupPath = startupPath
    ElseIf startupPath <> "" And fso.FileExists(startupPath) Then
        MsgBox "Desk Switch is already installed from another folder." & vbCrLf & vbCrLf & _
            CleanPath(fso.GetParentFolderName(startupPath)) & vbCrLf & vbCrLf & _
            "This copy was left alone." & vbCrLf & _
            "To update that install, double-click Update in this copy.", 48, "Desk Switch"
        OfferClear fso.GetParentFolderName(startupPath)
        WScript.Quit 0
    ElseIf InstallIsLive(dest) Then
        MsgBox "Desk Switch is already installed in your user folder." & vbCrLf & vbCrLf & _
            dest & vbCrLf & vbCrLf & _
            "This download was left alone." & vbCrLf & _
            "Double-click Update in this copy to update it." & vbCrLf & _
            "You can delete this download after that. Leave Desk Switch Main Install.", 64, "Desk Switch"
        OfferClear dest
        WScript.Quit 0
    Else
        problems = PlaceCopy(folder, dest)
        If problems <> "" Then
            MsgBox "Desk Switch could not be copied into your user folder." & vbCrLf & vbCrLf & _
                dest & vbCrLf & vbCrLf & problems, 48, "Desk Switch"
            WScript.Quit 1
        End If
        shell.CurrentDirectory = dest
        runner = shell.ExpandEnvironmentStrings("%SystemRoot%\System32\wscript.exe")
        shell.Run """" & runner & """ //Nologo """ & dest & "\Install.vbs"" /placed", 1, False
        WScript.Quit 0
    End If
End If

If fso.FileExists(startup) Then
    Set existing = shell.CreateShortcut(startup)
    startupPath = FirstQuoted(existing.Arguments)
    If startupPath <> "" And fso.FileExists(startupPath) Then
        If Not RefersToFolder(existing.Arguments, folder) Then
            MsgBox "Desk Switch is already installed from another folder. This copy was left alone.", 48, "Desk Switch"
            OfferClear fso.GetParentFolderName(startupPath)
            WScript.Quit 0
        End If
    ElseIf startupPath <> "" Then
        ' The folder that used to start with Windows was deleted.
        StopWatcher fso.GetParentFolderName(startupPath)
    End If
End If
Set lnk = shell.CreateShortcut(startup)
lnk.TargetPath = shell.ExpandEnvironmentStrings("%SystemRoot%\System32\wscript.exe")
lnk.Arguments = "//B //Nologo """ & folder & "\Watch-Screens.vbs"""
lnk.WorkingDirectory = folder
lnk.WindowStyle = 7
lnk.Description = "Keep Desk Switch icon spots aligned when the screens change"
lnk.Save
' Run everything from the installed folder so the download folder can be deleted.
UnblockFolder folder
shell.CurrentDirectory = folder
' 10-10e: record the user's "Align icons to grid" setting (first install only), then turn it off.
If fso.FileExists(folder & "\Desk-Grid.ps1") Then
    shell.Run "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\Desk-Grid.ps1"" -Mode Record", 0, True
End If
' GLITCH fix: the first switch runs through Run-FirstSwitch.ps1, which stops waiting after 30 seconds (exit 124) but leaves the switch running.
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\Run-FirstSwitch.ps1"" -TimeoutSeconds 30"
' CORE v2: wait for the first switch so a failure is known before the panel opens.
Dim firstRun
firstRun = shell.Run(cmd, 0, True)
If firstRun = 124 Then
    ' Still running after 30 seconds. It was NOT stopped. Open the panel so the user lands somewhere useful;
    ' its buttons report "still busy, wait and click again" until the switch lets go of the lock.
    MsgBox "Desk Switch is still finishing your first setup." & vbCrLf & vbCrLf & _
        "The Control Panel opens next. In a minute, click Clear in the panel if your icons look off.", 64, "Desk Switch"
    If fso.FileExists(folder & "\Control Panel.vbs") Then
        shell.Run """" & shell.ExpandEnvironmentStrings("%SystemRoot%\System32\wscript.exe") & """ //Nologo """ & folder & "\Control Panel.vbs""", 1, False
    End If
    WScript.Quit 0
End If
If firstRun <> 0 Then
    MsgBox "Desk Switch could not set up the desktop." & vbCrLf & vbCrLf & _
        "Details are in switch.log in this folder:" & vbCrLf & folder, 48, "Desk Switch"
    WScript.Quit 1
End If
MsgBox "Desk Switch is on the desktop." & vbCrLf & vbCrLf & _
    "Clear is an empty layout. It does not save shortcuts." & vbCrLf & _
    "Shortcuts that were already on the desktop are in Parking. Open Parking Bin to use them." & vbCrLf & _
    "Uninstall puts those back on the desktop." & vbCrLf & _
    "Settings and Configs has Control Panel, Add layout, Start here, and About." & vbCrLf & vbCrLf & _
    "Icons can go anywhere now. Use Snap to grid to tidy them up." & vbCrLf & _
    "The Control Panel opens next. It shows your layouts and explains the rest." & vbCrLf & vbCrLf & _
    "Add a layout. It opens on screen. Put shortcuts on the desktop, then click a different layout button. That click saves them." & vbCrLf & vbCrLf & _
    KeepLine(), 64, "Desk Switch"
' CORE v2: open the Control Panel (welcome guide shows on its first run) only after a good install.
If fso.FileExists(folder & "\Control Panel.vbs") Then
    shell.Run """" & shell.ExpandEnvironmentStrings("%SystemRoot%\System32\wscript.exe") & """ //Nologo """ & folder & "\Control Panel.vbs""", 1, False
End If

Function KeepLine()
    If placed Then
        KeepLine = "The downloaded copy can be deleted." & vbCrLf & _
            "Leave this folder. It holds your layouts:" & vbCrLf & folder
    Else
        KeepLine = "Leave this folder. It is the program, and your layouts are stored here:" & vbCrLf & folder
    End If
End Function

Function HasArg(flag)
    Dim i
    HasArg = False
    For i = 0 To WScript.Arguments.Count - 1
        If LCase(WScript.Arguments(i)) = LCase(flag) Then
            HasArg = True
            Exit Function
        End If
    Next
End Function

Function CleanPath(path)
    CleanPath = ""
    If path = "" Then Exit Function
    On Error Resume Next
    CleanPath = fso.GetAbsolutePathName(path)
    If Err.Number <> 0 Or CleanPath = "" Then CleanPath = path
    On Error GoTo 0
    If Right(CleanPath, 1) = "\" Then CleanPath = Left(CleanPath, Len(CleanPath) - 1)
End Function

Function SameFolder(a, b)
    SameFolder = False
    If a = "" Or b = "" Then Exit Function
    SameFolder = (LCase(CleanPath(a)) = LCase(CleanPath(b)))
End Function

Function FirstQuoted(text)
    Dim q1, q2
    FirstQuoted = ""
    q1 = InStr(text & "", """")
    If q1 = 0 Then Exit Function
    q2 = InStr(q1 + 1, text, """")
    If q2 > q1 Then FirstQuoted = Mid(text, q1 + 1, q2 - q1 - 1)
End Function

Function RefersToFolder(text, folderPath)
    Dim pos, n, ch
    RefersToFolder = False
    If text = "" Or folderPath = "" Then Exit Function
    pos = 1
    n = Len(folderPath)
    Do
        pos = InStr(pos, text, folderPath, 1)
        If pos = 0 Then Exit Function
        If pos + n > Len(text) Then
            RefersToFolder = True
            Exit Function
        End If
        ch = Mid(text, pos + n, 1)
        If ch = "\" Or ch = """" Then
            RefersToFolder = True
            Exit Function
        End If
        pos = pos + 1
    Loop
End Function

Function StartupArgs()
    Dim sc
    StartupArgs = ""
    If Not fso.FileExists(startup) Then Exit Function
    On Error Resume Next
    Set sc = shell.CreateShortcut(startup)
    StartupArgs = sc.Arguments & ""
    On Error GoTo 0
End Function

Function StartupVbsPath()
    StartupVbsPath = FirstQuoted(StartupArgs())
End Function

Function InstallIsLive(folderPath)
    InstallIsLive = False
    If folderPath = "" Then Exit Function
    If Not fso.FolderExists(folderPath) Then Exit Function
    If Not fso.FileExists(folderPath & "\Switch-Desk.ps1") Then Exit Function
    If fso.FileExists(folderPath & "\active-page.txt") Then
        InstallIsLive = True
        Exit Function
    End If
    If fso.FileExists(StartupVbsPath()) And RefersToFolder(StartupArgs(), folderPath) Then
        InstallIsLive = True
    End If
End Function

Function SkipRootFile(name, toFolder)
    Dim key
    SkipRootFile = False
    key = " " & LCase(name) & " "
    If LCase(fso.GetExtensionName(name)) = "lnk" Then
        SkipRootFile = True
        Exit Function
    End If
    If InStr(1, " active-page.txt screen-snapshot.txt screen-owned.txt screen-flip.txt icon-home.txt original-wallpaper.txt original-gathered.txt original-parked.txt save-explained.txt panel-welcome-seen.txt size-dirty.txt save-note.txt restore-failed.txt original-grid.txt switch.log desktop.ini thumbs.db ", key, 1) > 0 Then
        SkipRootFile = True
        Exit Function
    End If
    If LCase(name) = "pages.psd1" Then
        If fso.FileExists(toFolder & "\pages.psd1") Then SkipRootFile = True
    End If
End Function

Function SkipPlaceDir(fold)
    Dim n
    SkipPlaceDir = False
    n = LCase(fold.Name)
    If n = "positions" Or n = "launch" Or n = "parked" Then
        SkipPlaceDir = True
        Exit Function
    End If
    If IsReparse(fold) Then SkipPlaceDir = True
End Function

Function IsReparse(fold)
    Dim attr
    IsReparse = False
    On Error Resume Next
    attr = fold.Attributes
    If Err.Number <> 0 Then
        IsReparse = True
        Err.Clear
        On Error GoTo 0
        Exit Function
    End If
    On Error GoTo 0
    If (attr And 1024) <> 0 Then IsReparse = True
End Function

Function SkipTreeFile(name)
    Dim key
    SkipTreeFile = False
    key = " " & LCase(name) & " "
    If LCase(fso.GetExtensionName(name)) = "lnk" Then
        SkipTreeFile = True
        Exit Function
    End If
    If InStr(1, " desktop.ini thumbs.db ", key, 1) > 0 Then SkipTreeFile = True
End Function

Function CopyOne(fromPath, toPath)
    On Error Resume Next
    fso.CopyFile fromPath, toPath, True
    CopyOne = (Err.Number = 0)
    Err.Clear
    On Error GoTo 0
End Function

Function CopyTree(fromFold, toPath)
    Dim file, child, failed
    failed = ""
    If IsReparse(fromFold) Then
        CopyTree = ""
        Exit Function
    End If
    If Not fso.FolderExists(toPath) Then
        On Error Resume Next
        fso.CreateFolder toPath
        If Err.Number <> 0 Then
            CopyTree = fromFold.Name & vbCrLf
            Err.Clear
            On Error GoTo 0
            Exit Function
        End If
        On Error GoTo 0
    End If
    For Each file In fromFold.Files
        If Not SkipTreeFile(file.Name) Then
            If Not CopyOne(file.Path, toPath & "\" & file.Name) Then
                failed = failed & file.Name & vbCrLf
            End If
        End If
    Next
    For Each child In fromFold.SubFolders
        If Not IsReparse(child) Then failed = failed & CopyTree(child, toPath & "\" & child.Name)
    Next
    CopyTree = failed
End Function

Function CopyMissingIcons(fromFolder, toFolder)
    Dim iconFolder, iconDest, file, failed
    failed = ""
    iconFolder = fromFolder & "\icons"
    iconDest = toFolder & "\icons"
    If Not fso.FolderExists(iconFolder) Then
        CopyMissingIcons = ""
        Exit Function
    End If
    If Not fso.FolderExists(iconDest) Then
        On Error Resume Next
        fso.CreateFolder iconDest
        If Err.Number <> 0 Then
            CopyMissingIcons = "icons" & vbCrLf
            Err.Clear
            On Error GoTo 0
            Exit Function
        End If
        On Error GoTo 0
    End If
    For Each file In fso.GetFolder(iconFolder).Files
        If Not fso.FileExists(iconDest & "\" & file.Name) Then
            If Not CopyOne(file.Path, iconDest & "\" & file.Name) Then
                failed = failed & "icons\" & file.Name & vbCrLf
            End If
        End If
    Next
    CopyMissingIcons = failed
End Function

Function PlaceCopy(fromFolder, toFolder)
    Dim fresh, failed, fold, file, child
    PlaceCopy = ""
    failed = ""
    If Not fso.FolderExists(toFolder) Then
        On Error Resume Next
        fso.CreateFolder toFolder
        If Err.Number <> 0 Then
            PlaceCopy = toFolder & vbCrLf
            Err.Clear
            On Error GoTo 0
            Exit Function
        End If
        On Error GoTo 0
    End If
    fresh = Not fso.FileExists(toFolder & "\Switch-Desk.ps1")
    Set fold = fso.GetFolder(fromFolder)
    For Each file In fold.Files
        If Not SkipRootFile(file.Name, toFolder) Then
            If Not CopyOne(file.Path, toFolder & "\" & file.Name) Then
                failed = failed & file.Name & vbCrLf
            End If
        End If
    Next
    If fresh Then
        For Each child In fold.SubFolders
            If Not SkipPlaceDir(child) Then failed = failed & CopyTree(child, toFolder & "\" & child.Name)
        Next
    Else
        failed = failed & CopyMissingIcons(fromFolder, toFolder)
    End If
    PlaceCopy = failed
End Function

Function FileHas(path, needle)
    Dim ts, text
    FileHas = False
    If Not fso.FileExists(path) Then Exit Function
    On Error Resume Next
    Set ts = fso.OpenTextFile(path, 1)
    If Err.Number <> 0 Then
        Err.Clear
        On Error GoTo 0
        Exit Function
    End If
    text = ts.ReadAll
    ts.Close
    On Error GoTo 0
    FileHas = (InStr(1, text, needle, 1) > 0)
End Function

Function CountLnk(folderPath)
    Dim fold, file, child, n
    n = 0
    If Not fso.FolderExists(folderPath) Then
        CountLnk = 0
        Exit Function
    End If
    Set fold = fso.GetFolder(folderPath)
    For Each file In fold.Files
        If LCase(fso.GetExtensionName(file.Name)) = "lnk" Then n = n + 1
    Next
    For Each child In fold.SubFolders
        If Not IsReparse(child) Then n = n + CountLnk(child.Path)
    Next
    CountLnk = n
End Function

Sub RunSelfTest
    Dim parent, testDest, failed, ok
    parent = CleanPath(shell.ExpandEnvironmentStrings("%TEMP%") & "\desk-switch-placetest")
    If InStr(1, parent, "\desk-switch-placetest", 1) = 0 Then
        WScript.Echo "SELFTEST-FAIL path"
        WScript.Quit 1
    End If
    If fso.FolderExists(parent) Then
        On Error Resume Next
        fso.DeleteFolder parent, True
        If Err.Number <> 0 Then
            WScript.Echo "SELFTEST-FAIL locked"
            WScript.Quit 1
        End If
        On Error GoTo 0
    End If
    On Error Resume Next
    fso.CreateFolder parent
    If Err.Number <> 0 Then
        WScript.Echo "SELFTEST-FAIL create"
        WScript.Quit 1
    End If
    On Error GoTo 0
    testDest = parent & "\Desk Switch Main Install"
    failed = PlaceCopy(folder, testDest)
    ok = (failed = "")
    ok = ok And fso.FileExists(testDest & "\Switch-Desk.ps1")
    ok = ok And fso.FileExists(testDest & "\pages.psd1")
    ok = ok And fso.FileExists(testDest & "\Install.vbs")
    ok = ok And fso.FolderExists(testDest & "\icons")
    ok = ok And fso.FolderExists(testDest & "\Clear")
    ok = ok And fso.FolderExists(testDest & "\Settings and Configs")
    ok = ok And (Not fso.FolderExists(testDest & "\positions"))
    ok = ok And (Not fso.FolderExists(testDest & "\Parked"))
    ok = ok And (Not fso.FolderExists(testDest & "\launch"))
    ok = ok And (Not fso.FileExists(testDest & "\active-page.txt"))
    ok = ok And (Not fso.FileExists(testDest & "\original-gathered.txt"))
    ok = ok And (Not fso.FileExists(testDest & "\original-parked.txt"))
    ok = ok And (Not fso.FileExists(testDest & "\screen-flip.txt"))
    ok = ok And (Not fso.FileExists(testDest & "\icon-home.txt"))
    ok = ok And (CountLnk(testDest) = 0)
    ok = ok And FileHas(testDest & "\Install.vbs", "Desk Switch Main Install")
    ok = ok And FileHas(testDest & "\Install.vbs", "PlaceCopy")
    ok = ok And FileHas(testDest & "\Switch-Desk.ps1", "PARK-ORIGINAL")
    ok = ok And (Not FileHas(testDest & "\Switch-Desk.ps1", "Add-DeskPage 'Original Desktop'"))
    WScript.Echo "SELFTEST-ENGINE " & fso.FileExists(testDest & "\Switch-Desk.ps1")
    WScript.Echo "SELFTEST-PAGES " & fso.FileExists(testDest & "\pages.psd1")
    WScript.Echo "SELFTEST-LNK " & CountLnk(testDest)
    If fso.FolderExists(parent) Then
        On Error Resume Next
        fso.DeleteFolder parent, True
        If Err.Number <> 0 Then ok = False
        Err.Clear
        On Error GoTo 0
    End If
    WScript.Echo "SELFTEST-CLEAN " & (Not fso.FolderExists(parent))
    If ok And (Not fso.FolderExists(parent)) Then
        WScript.Echo "SELFTEST-OK"
    Else
        WScript.Echo "SELFTEST-FAIL"
        If failed <> "" Then WScript.Echo failed
        WScript.Quit 1
    End If
End Sub

Sub StopWatcher(folderPath)
    Dim wmi, procs, proc, cl
    On Error Resume Next
    Set wmi = GetObject("winmgmts:\\.\root\cimv2")
    Set procs = wmi.ExecQuery("SELECT ProcessId, Name, CommandLine FROM Win32_Process")
    For Each proc In procs
        cl = ""
        Err.Clear
        cl = proc.CommandLine & ""
        If Err.Number = 0 Then
            If RefersToFolder(cl, folderPath) Then
                If InStr(1, cl, "Switch-Desk.ps1", 1) > 0 Or InStr(1, cl, "Watch-Screens.vbs", 1) > 0 Then
                    proc.Terminate
                End If
            End If
        End If
        Err.Clear
    Next
    On Error GoTo 0
End Sub


' Re-running Install on an existing install: offer to switch that install to Clear instead of just exiting.
Sub OfferClear(installFolder)
    If installFolder = "" Then Exit Sub
    If Not fso.FileExists(installFolder & "\Switch-Desk.ps1") Then Exit Sub
    If MsgBox("Switch the desktop to Clear now?", 4 + 32, "Desk Switch") <> 6 Then Exit Sub
    shell.CurrentDirectory = installFolder
    shell.Run "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & installFolder & "\Switch-Desk.ps1"" -Profile ""Clear""", 0, False
End Sub

' 10-10i: strip the "downloaded from the internet" tag so buttons and the hidden watcher don't stop at a security prompt.
Sub UnblockFolder(folderPath)
    On Error Resume Next
    CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command ""Get-ChildItem -LiteralPath '" & Replace(folderPath, "'", "''") & "' -Recurse -File | Unblock-File""", 0, True
    On Error GoTo 0
End Sub
