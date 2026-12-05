' Starts a desk page with no console window.
' Argument 0 is the layout name. Further arguments are shortcuts dropped on its button.
If WScript.Arguments.Count < 1 Then WScript.Quit 1
Dim fso, shell, folder, page, i, arg, list, tmp, tf, cmd, dropped
Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("Wscript.Shell")
folder = fso.GetParentFolderName(WScript.ScriptFullName)
page = WScript.Arguments(0)
dropped = False
list = ""
For i = 1 To WScript.Arguments.Count - 1
    arg = WScript.Arguments(i)
    If fso.FileExists(arg) Or fso.FolderExists(arg) Then
        dropped = True
        list = list & arg & vbCrLf
    End If
Next
If dropped Then
    tmp = shell.ExpandEnvironmentStrings("%TEMP%") & "\desk-switch-drop-" & Replace(CStr(Timer), ".", "") & ".txt"
    Set tf = fso.CreateTextFile(tmp, True)
    tf.Write list
    tf.Close
    cmd = "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\Switch-Desk.ps1"" -TakePage """ & page & """ -TakeList """ & tmp & """"
Else
    cmd = "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\Switch-Desk.ps1"" -Profile """ & page & """"
End If
shell.Run cmd, 0, False
