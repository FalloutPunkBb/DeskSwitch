' Replaces the program files in an already installed Desk Switch.
' Layouts, shortcuts, and saved spots stay. Layout buttons are pointed at that folder.
' Run this from a newly unzipped copy.
' /dry prints the plan and does not change the PC.
Dim fso, shell, dry, source, dest, detected, answer, problems
Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("Wscript.Shell")
source = fso.GetParentFolderName(WScript.ScriptFullName)
dry = False
If WScript.Arguments.Count > 0 Then
    If LCase(WScript.Arguments(0)) = "/dry" Then dry = True
End If

detected = FolderFromStartup()
dest = ""
If dry Then
    If detected = "" Then
        If StartupWasDeleted() Then WScript.Echo "GONE" Else WScript.Echo "NODEST"
        WScript.Quit 0
    End If
    dest = detected
ElseIf detected <> "" Then
    answer = MsgBox("Update this installed Desk Switch?" & vbCrLf & vbCrLf & detected & vbCrLf & vbCrLf & _
        "Yes updates it. No lets you choose a folder. Cancel stops." & vbCrLf & _
        "Layouts, shortcuts, and saved spots stay.", 3 + 32, "Desk Switch")
    If answer = 2 Then WScript.Quit 0
    If answer = 6 Then dest = detected
    If answer = 7 Then dest = PickFolder()
ElseIf StartupWasDeleted() Then
    Say "The installed Desk Switch folder is gone, so there is nothing to update." & vbCrLf & vbCrLf & _
        "Saved layouts were in that folder." & vbCrLf & _
        "Double-click Install in this copy to start again."
    WScript.Quit 0
Else
    If MsgBox("Choose the Desk Switch folder you already installed." & vbCrLf & _
        "Layouts and shortcuts in that folder stay.", 1 + 32, "Desk Switch") <> 1 Then WScript.Quit 0
    dest = PickFolder()
End If
If dest = "" Then WScript.Quit 0
dest = CleanPath(dest)
source = CleanPath(source)

If SameFolder(source, dest) Then
    Say "Unzip the new Desk Switch somewhere else, then double-click Update inside that copy." & vbCrLf & _
        "Running Update inside the copy you already use leaves it as it is."
    WScript.Quit 0
End If
If Not fso.FileExists(dest & "\Switch-Desk.ps1") Then
    Say "That folder is not a Desk Switch install."
    WScript.Quit 0
End If
If (Not dry) And (Not SameFolder(dest, CleanPath(detected))) Then
    If MsgBox("Update this folder?" & vbCrLf & vbCrLf & dest & vbCrLf & vbCrLf & _
        "Layouts, shortcuts, and saved spots stay. The program files are replaced.", _
        4 + 32 + 256, "Desk Switch") <> 6 Then WScript.Quit 0
End If

If dry Then WScript.Echo "SOURCE " & source
If dry Then WScript.Echo "DEST " & dest
If StartupPointsAt(dest) Then StopWatcher dest
problems = CopyEngine(source, dest)
If problems <> "" Then
    Say "These files could not be replaced. Close Desk Switch and run Update again." & vbCrLf & vbCrLf & problems
    WScript.Quit 1
End If
If StartupPointsAt(dest) Then StartWatcher dest
WriteUpdateLog dest
If RepairButtons(dest) <> 0 Then
    Say "Desk Switch is updated, but the layout buttons could not be pointed at this folder." & vbCrLf & vbCrLf & _
        "Close Desk Switch and run Update again."
    WScript.Quit 1
End If
Say "Desk Switch is updated." & vbCrLf & _
    "The layout buttons point at this folder again." & vbCrLf & _
    "Your layouts and shortcuts were left as they were." & vbCrLf & _
    "The unzipped copy can be deleted. Leave the installed folder. That one holds your layouts."

Sub Say(text)
    If dry Then
        WScript.Echo text
    Else
        MsgBox text, 64, "Desk Switch"
    End If
End Sub

Function CleanPath(path)
    CleanPath = ""
    If path = "" Then Exit Function
    On Error Resume Next
    CleanPath = fso.GetAbsolutePathName(path)
    If Err.Number <> 0 Then CleanPath = path
    On Error GoTo 0
    If Right(CleanPath, 1) = "\" Then CleanPath = Left(CleanPath, Len(CleanPath) - 1)
End Function

Function SameFolder(a, b)
    SameFolder = False
    If a = "" Or b = "" Then Exit Function
    SameFolder = (LCase(CleanPath(a)) = LCase(CleanPath(b)))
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

Function FolderFromStartup()
    Dim startup, sc, args, q1, q2, vbsPath
    FolderFromStartup = ""
    startup = shell.SpecialFolders("Startup") & "\Desk Switch Screens.lnk"
    If Not fso.FileExists(startup) Then Exit Function
    On Error Resume Next
    Set sc = shell.CreateShortcut(startup)
    args = sc.Arguments & ""
    On Error GoTo 0
    q1 = InStr(args, """")
    If q1 > 0 Then
        q2 = InStr(q1 + 1, args, """")
        If q2 > q1 Then vbsPath = Mid(args, q1 + 1, q2 - q1 - 1)
    End If
    If vbsPath = "" Then Exit Function
    If Not fso.FileExists(vbsPath) Then Exit Function
    FolderFromStartup = CleanPath(fso.GetParentFolderName(vbsPath))
End Function

Function StartupWasDeleted()
    Dim startup, sc, vbsPath
    StartupWasDeleted = False
    startup = shell.SpecialFolders("Startup") & "\Desk Switch Screens.lnk"
    If Not fso.FileExists(startup) Then Exit Function
    On Error Resume Next
    Set sc = shell.CreateShortcut(startup)
    vbsPath = FirstQuoted(sc.Arguments & "")
    On Error GoTo 0
    If vbsPath = "" Then Exit Function
    StartupWasDeleted = Not fso.FileExists(vbsPath)
End Function

Function FirstQuoted(text)
    Dim q1, q2
    FirstQuoted = ""
    q1 = InStr(text & "", """")
    If q1 = 0 Then Exit Function
    q2 = InStr(q1 + 1, text, """")
    If q2 > q1 Then FirstQuoted = Mid(text, q1 + 1, q2 - q1 - 1)
End Function

Function StartupPointsAt(folderPath)
    Dim startup, sc
    StartupPointsAt = False
    startup = shell.SpecialFolders("Startup") & "\Desk Switch Screens.lnk"
    If Not fso.FileExists(startup) Then Exit Function
    On Error Resume Next
    Set sc = shell.CreateShortcut(startup)
    StartupPointsAt = RefersToFolder(sc.Arguments & "", folderPath)
    On Error GoTo 0
End Function

Function PickFolder()
    Dim picked
    PickFolder = ""
    Set picked = CreateObject("Shell.Application").BrowseForFolder(0, "Choose the Desk Switch folder you already installed.", 0)
    If picked Is Nothing Then Exit Function
    On Error Resume Next
    PickFolder = picked.Self.Path
    On Error GoTo 0
End Function

Function IsUserState(name)
    Dim key
    key = " " & LCase(name) & " "
    IsUserState = (InStr(1, " pages.psd1 active-page.txt screen-snapshot.txt screen-owned.txt screen-flip.txt icon-home.txt original-wallpaper.txt original-gathered.txt original-parked.txt save-explained.txt size-dirty.txt save-note.txt restore-failed.txt original-grid.txt switch.log desktop.ini thumbs.db ", key, 1) > 0)
End Function

Function CopyEngine(fromFolder, toFolder)
    Dim fold, file, iconFolder, iconDest, failed
    failed = ""
    Set fold = fso.GetFolder(fromFolder)
    For Each file In fold.Files
        If LCase(fso.GetExtensionName(file.Name)) = "lnk" Or IsUserState(file.Name) Then
            If dry Then WScript.Echo "KEEP " & file.Name
        Else
            If dry Then
                WScript.Echo "COPY " & file.Name
            ElseIf Not CopyOne(file.Path, toFolder & "\" & file.Name) Then
                failed = failed & file.Name & vbCrLf
            End If
        End If
    Next
    For Each file In fold.SubFolders
        If LCase(file.Name) <> "icons" Then
            If dry Then WScript.Echo "SKIP DIR " & file.Name
        End If
    Next
    iconFolder = fromFolder & "\icons"
    iconDest = toFolder & "\icons"
    If fso.FolderExists(iconFolder) Then
        If (Not dry) And (Not fso.FolderExists(iconDest)) Then fso.CreateFolder iconDest
        For Each file In fso.GetFolder(iconFolder).Files
            If fso.FileExists(iconDest & "\" & file.Name) Then
                If dry Then WScript.Echo "KEEP ICON " & file.Name
            ElseIf dry Then
                WScript.Echo "COPY ICON " & file.Name
            ElseIf Not CopyOne(file.Path, iconDest & "\" & file.Name) Then
                failed = failed & "icons\" & file.Name & vbCrLf
            End If
        Next
    End If
    CopyEngine = failed
End Function

Function CopyOne(fromPath, toPath)
    On Error Resume Next
    fso.CopyFile fromPath, toPath, True
    CopyOne = (Err.Number = 0)
    Err.Clear
    On Error GoTo 0
End Function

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
End Sub

Function RepairButtons(folderPath)
    Dim cmd
    RepairButtons = 0
    If dry Then
        WScript.Echo "REPAIR " & folderPath & "\Switch-Desk.ps1 -RepairButtons"
        Exit Function
    End If
    UnblockFolder folderPath
    cmd = "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folderPath & "\Switch-Desk.ps1"" -RepairButtons"
    shell.CurrentDirectory = folderPath
    RepairButtons = shell.Run(cmd, 0, True)
End Function

Sub StartWatcher(folderPath)
    If dry Then
        WScript.Echo "START " & folderPath & "\Watch-Screens.vbs"
        Exit Sub
    End If
    shell.CurrentDirectory = folderPath
    shell.Run "wscript.exe //B //Nologo """ & folderPath & "\Watch-Screens.vbs""", 0, False
End Sub

Sub WriteUpdateLog(folderPath)
    Dim log
    If dry Then Exit Sub
    On Error Resume Next
    Set log = fso.OpenTextFile(folderPath & "\switch.log", 8, True)
    log.WriteLine Year(Now) & "-" & Right("0" & Month(Now), 2) & "-" & Right("0" & Day(Now), 2) & " " & _
        Right("0" & Hour(Now), 2) & ":" & Right("0" & Minute(Now), 2) & ":" & Right("0" & Second(Now), 2) & " UPDATE"
    log.Close
    On Error GoTo 0
End Sub

' 10-10i: strip the "downloaded from the internet" tag so buttons and the hidden watcher don't stop at a security prompt.
Sub UnblockFolder(folderPath)
    On Error Resume Next
    CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command ""Get-ChildItem -LiteralPath '" & Replace(folderPath, "'", "''") & "' -Recurse -File | Unblock-File""", 0, True
    On Error GoTo 0
End Sub
