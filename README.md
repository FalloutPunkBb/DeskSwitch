# Desk Switch

A small offline Windows tool that swaps which shortcuts are on the desktop. Layouts are folders next to the program. Buttons and hotkeys switch between them.

This is an early pre-release. It has been tested only on the author's own Windows 10/11 PC, with Windows PowerShell 5.1. Treat it as a personal project that is being shared, not as a polished product.

This project was built with Grok (AI-assisted).

**Back up your Desktop first.** The first install moves shortcuts that were already on the desktop into Parking. Uninstall can put those back, but a copy of the Desktop is the safe starting point.

## Requirements

- Windows 10 or 11
- Windows PowerShell 5.1 (the copy that ships with Windows)
- No network connection is required. The program does not make network calls.

## Install

1. Copy or unzip the `Desk Switch` folder somewhere temporary. You can leave it in Downloads.
2. Double-click `Install.vbs`.
3. On a new PC, Install copies the folder to `Desk Switch Main Install` in your user folder (next to Documents and Downloads), then sets that copy up. The unzipped copy can be deleted afterward. Leave `Desk Switch Main Install`; your layouts are stored there.
4. If this PC already starts Desk Switch from another folder, Install leaves that copy alone. Use Update on the new files to update the existing install.

Install puts layout buttons on the desktop and creates a sign-in shortcut that starts the screen watcher. Existing desktop shortcuts go into Parking (open Parking Bin to use them). You start with two layouts:

- **Clear** — only the buttons. It cannot be removed, and it does not save shortcuts.
- **Settings and Configs** — Add layout, Remove layout, Start here, About, and the other tools. It cannot be removed.

The Control Panel opens after a successful install.

## Hotkeys

Hotkeys do not use the Windows key.

- `Ctrl+Alt+1` — Clear
- `Ctrl+Alt+2` — Settings and Configs
- A new layout (Add layout) gets the next number, up through `Ctrl+Alt+9`.

## Use

On Settings and Configs, open Start here or About for the short in-app guide. In brief: open a layout, put shortcuts on the desktop (drag a shortcut, not a program's `.exe`), then click a different layout button. That click saves them. You can also drop a shortcut onto another layout's button to move it there.

## Update

Unzip the new Desk Switch somewhere else. Do not unzip it on top of the copy you already use. Double-click `Update.vbs` inside the new copy. That replaces the program files in the installed copy. Layouts, shortcuts, and saved positions stay. The unzipped copy can be deleted afterward. Running Update inside the copy you already use does not change it.

If you deleted the installed folder, the saved layouts went with it. Unzip a new copy and double-click Install.

## Uninstall

Double-click `Uninstall.vbs` in the installed folder. That removes this copy's layout buttons, bins, and sign-in watcher. Shortcuts that Install put in Parking are put back on the desktop. Saved layouts stay in the folder until you delete the folder. Program shortcuts stay on the desktop. A taskbar pin is removed when it points at this folder. If another folder is the one that starts with Windows, that copy is left alone.

## Build

The program in this tree is build **11a** (10j plus an unsaved-icon fix), dated 2026-10-27. `Switch-Desk.ps1` SHA-256 starts with `11544045`.
