' Swaps Desk Switch screen 1 and screen 2. Run it again to swap them back.
Dim folder, cmd
folder = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
cmd = "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\Switch-Desk.ps1"" -FlipScreens"
CreateObject("Wscript.Shell").Run cmd, 0, False
