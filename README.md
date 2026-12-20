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

## Screens

**Now Supports Multiple Monitors Cleanly.** Each screen setup keeps its own icon spots. A screen setup is the set of screens that are on, with their resolution, scaling and which one is the main display. For example, desk + TV extended, desk only, and TV only are three setups. When you switch setups with Win+P or by unplugging a screen, the watcher waits until the new setup has held steady for a couple of seconds, then puts back the spots saved for that setup.

The first time you use a setup, there are no saved spots yet. Desk Switch borrows the layout from a setup you already arranged, preferring one that uses the same home screen, and maps it onto the new setup. Icons that were on a screen that is now off go into free grid spots. If there is no free spot, they stay where Windows put them, and the Control Panel says how many didn't fit. Arrange them, then switch layouts or press **Save current page** in the Control Panel to keep the new arrangement.

By default the icons' home screen is the main display. To keep them on one particular monitor, put that monitor's hardware ID in `icon-home.txt` next to the program. The older value `desk` still works.

Resetting positions, or Reset all layouts, only clears the spots for the screen setup you are on. Spots saved for other setups stay.

## Known limits

- Tested only on the author's own two-monitor desk (one 1080p desk monitor at 100% scaling and one 4K TV at 250% scaling), on Windows with PowerShell 5.1.
- Laptops, docks, and other display scaling (such as 125% or 150%) have not been tested yet.

## Build

The program in this tree is build **12b** (12a, per-screen-setup layouts, plus fixes for borrowing layouts and for layout-button spots), dated 2026-12-19. `Switch-Desk.ps1` SHA-256 starts with `be042bde`.

