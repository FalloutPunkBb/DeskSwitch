' Shows the layouts and removes the one you pick. Clear and Settings and Configs stay.
Dim folder, cmd
folder = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
cmd = "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\Switch-Desk.ps1"" -PickRemove"
CreateObject("Wscript.Shell").Run cmd, 0, False
