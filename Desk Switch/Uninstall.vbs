' Takes this copy off the PC. Removes its page buttons, bins, and sign-in watcher.
' Shortcuts that Install put in Parking are put back on the desktop.
' Saved pages stay in this folder. Program shortcuts stay on the desktop.
' /dry prints what would be removed and does not change the PC.
Dim fso, shell, folder, dry, desktop, startup, otherCopy, problems
Dim places, place, stopped
Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("Wscript.Shell")
folder = fso.GetParentFolderName(WScript.ScriptFullName)
dry = False
If WScript.Arguments.Count > 0 Then
    If LCase(WScript.Arguments(0)) = "/dry" Then dry = True
End If
If Not dry Then
    If MsgBox("Take Desk Switch off this PC?" & vbCrLf & vbCrLf & _
        "This removes the page buttons, the bins, and the sign-in watcher for this folder." & vbCrLf & _
        "Shortcuts that Install put in Parking are put back on the desktop." & vbCrLf & _
        "Your saved pages stay in this folder. Program shortcuts stay on the desktop." & vbCrLf & _
        "Delete this folder afterward if you want the saved pages gone too.", _
        4 + 32 + 256, "Desk Switch") <> 6 Then
        WScript.Quit 0
    End If
End If

desktop = shell.SpecialFolders("Desktop")
startup = shell.SpecialFolders("Startup") & "\Desk Switch Screens.lnk"
otherCopy = False
If fso.FileExists(startup) Then
    If Not RefersToUs(ShortcutBlob(startup)) Then otherCopy = True
End If

stopped = StopOurWatcher()
problems = ""
returned = RestoreOriginal()
places = Array( _
    desktop, _
    shell.ExpandEnvironmentStrings("%PUBLIC%") & "\Desktop", _
    shell.SpecialFolders("Startup"), _
    shell.ExpandEnvironmentStrings("%APPDATA%") & "\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar")
For Each place In places
    RemoveOurShortcuts place
    RemoveOurJunctions place
Next
WriteUninstallLog

' 10-10e: put Windows' "Align icons to grid" back the way it was before install.
If Not dry And Not otherCopy And fso.FileExists(folder & "\Desk-Grid.ps1") Then
    shell.Run "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\Desk-Grid.ps1"" -Mode RestoreOriginal", 0, True
End If

If dry Then WScript.Quit 0
If otherCopy Then
    MsgBox "This copy's buttons and bins were removed." & vbCrLf & _
        "Another folder is still the one that starts with Windows, and that one was left alone." & vbCrLf & _
        "Saved pages stay in this folder." & ProblemText(), 64, "Desk Switch"
Else
    MsgBox "Desk Switch is off this PC." & vbCrLf & _
        "This folder still has your pages. Delete the folder when you want those gone." & vbCrLf & _
        ReturnedText() & _
        "The program shortcuts that were on the screen are still on the desktop." & ProblemText(), 64, "Desk Switch"
End If

Function ReturnedText()
    ReturnedText = ""
    If returned > 0 Then ReturnedText = "Shortcuts from Parking are back on the desktop." & vbCrLf
End Function

Function ProblemText()
    If problems = "" Then
        ProblemText = ""
    Else
        ProblemText = vbCrLf & vbCrLf & "These were still in use. Close their windows and run Uninstall again." & vbCrLf & problems
    End If
End Function

Function RefersToUs(text)
    Dim pos, n, ch
    RefersToUs = False
    If IsNull(text) Then Exit Function
    If text = "" Then Exit Function
    pos = 1
    n = Len(folder)
    Do
        pos = InStr(pos, text, folder, 1)
        If pos = 0 Then Exit Function
        If pos + n > Len(text) Then
            RefersToUs = True
            Exit Function
        End If
        ch = Mid(text, pos + n, 1)
        If ch = "\" Or ch = """" Then
            RefersToUs = True
            Exit Function
        End If
        pos = pos + 1
    Loop
End Function

Function ShortcutBlob(path)
    Dim sc
    On Error Resume Next
    Set sc = shell.CreateShortcut(path)
    ShortcutBlob = sc.TargetPath & " " & sc.Arguments & " " & sc.WorkingDirectory
    If Err.Number <> 0 Then ShortcutBlob = ""
    On Error GoTo 0
End Function

Function StopOurWatcher()
    Dim wmi, procs, proc, cl, hit
    hit = False
    On Error Resume Next
    Set wmi = GetObject("winmgmts:\\.\root\cimv2")
    Set procs = wmi.ExecQuery("SELECT ProcessId, Name, CommandLine FROM Win32_Process")
    For Each proc In procs
        cl = ""
        Err.Clear
        cl = proc.CommandLine & ""
        If Err.Number = 0 Then
            If InStr(1, cl, folder, 1) > 0 Then
                If InStr(1, cl, "Switch-Desk.ps1", 1) > 0 Or InStr(1, cl, "Watch-Screens.vbs", 1) > 0 Then
                    hit = True
                    If dry Then
                        WScript.Echo "STOP " & proc.ProcessId & " " & proc.Name
                    Else
                        proc.Terminate
                    End If
                End If
            End If
        End If
        Err.Clear
    Next
    On Error GoTo 0
    StopOurWatcher = hit
End Function

Function RestoreOriginal()
    Dim listFile, ts, name, src, dest, n
    RestoreOriginal = 0
    n = 0
    listFile = folder & "\original-parked.txt"
    If Not fso.FileExists(listFile) Then Exit Function
    Set ts = fso.OpenTextFile(listFile, 1)
    Do Until ts.AtEndOfStream
        name = Trim(ts.ReadLine)
        If name <> "" Then
            src = FindStash(name)
            dest = desktop & "\" & name
            If src <> "" Then
                If fso.FileExists(dest) Or fso.FolderExists(dest) Then
                    If dry Then WScript.Echo "KEEP " & dest
                ElseIf dry Then
                    WScript.Echo "RESTORE " & src
                    n = n + 1
                Else
                    On Error Resume Next
                    If fso.FileExists(src) Then
                        fso.MoveFile src, dest
                    ElseIf fso.FolderExists(src) Then
                        fso.MoveFolder src, dest
                    End If
                    If Err.Number <> 0 Then
                        problems = problems & src & vbCrLf
                        Err.Clear
                    Else
                        n = n + 1
                    End If
                    On Error GoTo 0
                End If
            End If
        End If
    Loop
    ts.Close
    RestoreOriginal = n
End Function

Function FindStash(name)
    Dim parked, child, hit
    FindStash = ""
    parked = folder & "\Parked\" & name
    If fso.FileExists(parked) Or fso.FolderExists(parked) Then
        FindStash = parked
        Exit Function
    End If
    For Each child In fso.GetFolder(folder).SubFolders
        If LCase(child.Name) <> "parked" And LCase(child.Name) <> "icons" And LCase(child.Name) <> "launch" And LCase(child.Name) <> "positions" Then
            hit = child.Path & "\" & name
            If fso.FileExists(hit) Or fso.FolderExists(hit) Then
                FindStash = hit
                Exit Function
            End If
        End If
    Next
End Function

Sub RemoveOurShortcuts(dirPath)
    Dim fold, file, list, path
    If Not fso.FolderExists(dirPath) Then Exit Sub
    Set fold = fso.GetFolder(dirPath)
    list = ""
    For Each file In fold.Files
        If LCase(fso.GetExtensionName(file.Name)) = "lnk" Then
            If RefersToUs(ShortcutBlob(file.Path)) Then list = list & file.Path & vbLf
        End If
    Next
    If list = "" Then Exit Sub
    For Each path In Split(list, vbLf)
        If path <> "" Then
            If dry Then
                WScript.Echo "SHORTCUT " & path
            Else
                On Error Resume Next
                fso.DeleteFile path, True
                If Err.Number <> 0 Then
                    problems = problems & path & vbCrLf
                    Err.Clear
                End If
                On Error GoTo 0
            End If
        End If
    Next
End Sub

Sub RemoveOurJunctions(dirPath)
    Dim fold, child, list, path, targets, part, ours
    If Not fso.FolderExists(dirPath) Then Exit Sub
    Set fold = fso.GetFolder(dirPath)
    list = ""
    For Each child In fold.SubFolders
        If (child.Attributes And 1024) <> 0 Then list = list & child.Path & vbLf
    Next
    If list = "" Then Exit Sub
    For Each path In Split(list, vbLf)
        If path <> "" Then
            targets = JunctionTargetList(path)
            ours = False
            If targets <> "" Then
                For Each part In Split(targets, "|")
                    If RefersToUs(Trim(part)) Then ours = True
                Next
            End If
            If ours Then
                If dry Then
                    WScript.Echo "JUNCTION " & path
                Else
                    shell.Run "cmd /c rmdir """ & path & """", 0, True
                    If fso.FolderExists(path) Then problems = problems & path & vbCrLf
                End If
            End If
        End If
    Next
End Sub

Function JunctionTargetList(path)
    Dim tmp, cmd, ts
    tmp = shell.ExpandEnvironmentStrings("%TEMP%") & "\desk-switch-link.txt"
    If fso.FileExists(tmp) Then fso.DeleteFile tmp, True
    cmd = "powershell.exe -NoProfile -Command " & Chr(34) & _
        "$i = Get-Item -LiteralPath '" & Replace(path, "'", "''") & "' -Force; " & _
        "$out = ''; " & _
        "if ($i.Attributes -band [IO.FileAttributes]::ReparsePoint) { $out = @($i.Target) -join '|' }; " & _
        "Set-Content -LiteralPath '" & Replace(tmp, "'", "''") & "' -Value $out -Encoding ASCII" & Chr(34)
    shell.Run cmd, 0, True
    JunctionTargetList = ""
    If fso.FileExists(tmp) Then
        Set ts = fso.OpenTextFile(tmp, 1)
        If Not ts.AtEndOfStream Then JunctionTargetList = Trim(ts.ReadAll())
        ts.Close
        fso.DeleteFile tmp, True
    End If
End Function

Sub WriteUninstallLog()
    Dim log
    If dry Then Exit Sub
    On Error Resume Next
    Set log = fso.OpenTextFile(folder & "\switch.log", 8, True)
    log.WriteLine Year(Now) & "-" & Right("0" & Month(Now), 2) & "-" & Right("0" & Day(Now), 2) & " " & _
        Right("0" & Hour(Now), 2) & ":" & Right("0" & Minute(Now), 2) & ":" & Right("0" & Second(Now), 2) & " UNINSTALL"
    log.Close
    On Error GoTo 0
End Sub
