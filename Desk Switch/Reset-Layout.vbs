' Resets saved icon positions. Argument is a page name, or ALL.
If WScript.Arguments.Count < 1 Then WScript.Quit 1
Dim folder, name, cmd
folder = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
name = WScript.Arguments(0)
If UCase(name) = "ALL" Then
    cmd = "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\Switch-Desk.ps1"" -ResetAll"
Else
    cmd = "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\Switch-Desk.ps1"" -ResetPage """ & name & """"
End If
CreateObject("Wscript.Shell").Run cmd, 0, False
