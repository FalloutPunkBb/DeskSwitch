' Keeps desktop icon spots aligned when Win+P changes the screens.
Dim folder, cmd
folder = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\Switch-Desk.ps1"" -WatchDisplays"
CreateObject("Wscript.Shell").Run cmd, 0, False
