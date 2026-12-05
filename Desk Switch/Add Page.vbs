' Asks for a page name, then adds a button for it.
Dim folder, name, cmd
folder = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
name = InputBox("Name the new layout. A single word is enough, such as Games.", "Add a layout")
If IsEmpty(name) Then WScript.Quit 0
name = Trim(name)
If name = "" Then WScript.Quit 0
name = Replace(name, """", "")
cmd = "powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & folder & "\Switch-Desk.ps1"" -AddPage """ & name & """"
CreateObject("Wscript.Shell").Run cmd, 0, False
