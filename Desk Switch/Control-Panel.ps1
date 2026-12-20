# Desk Switch Control Panel (Core, Oct 9). Lives next to Switch-Desk.ps1.
# A friendly window over the existing engine. It only calls Switch-Desk.ps1 with the
# same switches the .vbs files already use, so the engine stays the single source of truth.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$Root   = Split-Path -Parent $MyInvocation.MyCommand.Path
$Engine = Join-Path $Root 'Switch-Desk.ps1'
$PagesFile = Join-Path $Root 'pages.psd1'
$SeenFile  = Join-Path $Root 'panel-welcome-seen.txt'
$LogPath   = Join-Path $Root 'switch.log'

function Say([string]$Text, [string]$Icon = 'Information') {
    [void][System.Windows.Forms.MessageBox]::Show($Text, 'Desk Switch', 'OK', $Icon)
}
function Ask([string]$Text) {
    return [System.Windows.Forms.MessageBox]::Show($Text, 'Desk Switch', 'YesNo', 'Question') -eq 'Yes'
}

if (-not (Test-Path -LiteralPath $Engine)) {
    Say "Desk Switch can't find Switch-Desk.ps1 next to this panel.`r`n`r`nKeep the Control Panel in the installed Desk Switch folder." 'Error'
    exit 1
}

function Get-Pages {
    try { return @((Import-PowerShellDataFile -LiteralPath $PagesFile).Pages) }
    catch {
        # Warn once; the window re-reads this on every activation and a popup would re-activate it.
        if (-not $script:pagesWarned) { $script:pagesWarned = $true; Say "pages.psd1 couldn't be read, so the layout list is empty.`r`n`r`n$($_.Exception.Message)" 'Warning' }
        return @()
    }
}

function Run-Engine([string[]]$EngineArgs, [string]$Doing) {
    $status.Text = "$Doing..."
    $script:inRun = $true
    $form.Cursor = 'WaitCursor'; $form.Enabled = $false
    $form.Refresh()
    try {
        $all = @('-NoProfile','-STA','-ExecutionPolicy','Bypass','-WindowStyle','Hidden','-File',"`"$Engine`"") + $EngineArgs
        $p = Start-Process powershell.exe -ArgumentList $all -WindowStyle Hidden -PassThru -Wait
        if ($p.ExitCode -eq 0) { $status.Text = "Done: $Doing." }
        elseif ($p.ExitCode -eq 3) { $status.Text = "Desk Switch is still busy finishing a switch (first setup can take a minute). Wait a moment, then click again." }
        elseif ($p.ExitCode -eq 4) { $status.Text = 'Not saved.' }
        else { $status.Text = "That didn't go through. If a switch was still running, wait a few seconds and try again. Details are in switch.log." }
    }
    catch { $status.Text = "Couldn't start Desk Switch: $($_.Exception.Message)" }
    finally { $form.Cursor = 'Default'; $form.Enabled = $true; $script:inRun = $false; Refresh-List }
}

function Get-Active {
    $f = Join-Path $Root 'active-page.txt'
    if (Test-Path -LiteralPath $f) { return (Get-Content -LiteralPath $f -Raw).Trim() }
    return ''
}

# ---------- window ----------
$form = New-Object System.Windows.Forms.Form
$form.Text = 'Desk Switch'
$form.Size = New-Object System.Drawing.Size(560, 556)
$form.MinimumSize = $form.Size
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
$form.KeyPreview = $true

$title = New-Object System.Windows.Forms.Label
$title.Text = 'Your layouts'
$title.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 13)
$title.Location = '16,12'; $title.AutoSize = $true

$hint = New-Object System.Windows.Forms.Label
$hint.Text = 'Double-click a layout to show it. The one marked "On screen" is showing now.'
$hint.Location = '18,42'; $hint.Size = '510,22'; $hint.ForeColor = 'DimGray'

$list = New-Object System.Windows.Forms.ListView
$list.View = 'Details'; $list.FullRowSelect = $true; $list.MultiSelect = $false; $list.HideSelection = $false
$list.Location = '16,68'; $list.Size = '370,336'; $list.Anchor = 'Top,Left,Bottom,Right'
[void]$list.Columns.Add('Layout', 170)
[void]$list.Columns.Add('Hotkey', 100)
[void]$list.Columns.Add('', 90)

function Refresh-List {
    $keep = Selected
    $keepName = if ($keep) { $keep.Name } else { '' }
    $list.BeginUpdate()
    $list.Items.Clear()
    $active = Get-Active
    foreach ($pg in Get-Pages) {
        $it = New-Object System.Windows.Forms.ListViewItem($pg.Name)
        [void]$it.SubItems.Add([string]$pg.Hotkey)
        $tag = if ($pg.Name -eq $active) { 'On screen' } elseif ($pg.Fixed) { 'Built-in' } else { '' }
        [void]$it.SubItems.Add($tag)
        $it.Tag = $pg
        if ($pg.Name -eq $active) { $it.Font = New-Object System.Drawing.Font($list.Font, 'Bold') }
        [void]$list.Items.Add($it)
        if ($keepName -and $pg.Name -eq $keepName) { $it.Selected = $true }
    }
    $list.EndUpdate()
    Update-Buttons
    Show-SaveNote
}
# AXION 10-10d: the engine leaves save-note.txt when it skipped a save because
# the screen size changed. Show it in the status line, no popup.
function Show-SaveNote {
    $f = Join-Path $Root 'save-note.txt'
    if (-not (Test-Path -LiteralPath $f)) { return }
    try { $n = ([System.IO.File]::ReadAllText($f)).Trim() } catch { return }
    if (-not $n -or -not $status) { return }
    if ($status.Text -like "*$n*") { return }
    $status.Text = if ($status.Text) { "$($status.Text)  $n" } else { $n }
}
function Selected { if ($list.SelectedItems.Count) { return $list.SelectedItems[0].Tag } }

function New-Btn([string]$Text, [int]$Y, [string]$Tip) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $Text; $b.Location = "400,$Y"; $b.Size = '130,32'; $b.Anchor = 'Top,Right'
    $tips.SetToolTip($b, $Tip)
    $form.Controls.Add($b); return $b
}
$tips = New-Object System.Windows.Forms.ToolTip

$bShow   = New-Btn 'Show layout'   68  'Switch the desktop to the selected layout. Leaving a layout saves its shortcuts and spots.'
$bAdd    = New-Btn 'Add layout...' 108 'Make a new layout with the next Ctrl+Alt number.'
$bRemove = New-Btn 'Remove'        148 'Remove the selected layout. Clear and Settings and Configs cannot be removed.'
$bReset  = New-Btn 'Sort A-Z'      188 'Line up the selected layout''s icons in alphabetical order, top to bottom. Shortcuts are kept; only their spots change.'
$bSnap   = New-Btn 'Snap to grid'  224 'Keep icons where you put them, just straighten each one into the nearest grid spot. Works on the layout that is on screen.'
$bSave   = New-Btn 'Save current page' 260 'Save icon positions for the layout on screen right now, for this screen setup. Switching layouts still saves too; this is the peace-of-mind save (handy with Free placement on).'
$bFlip   = New-Btn 'Swap screens'  300 'Swap which screen Desk Switch calls 1 and 2. Windows'' own numbers are not changed.'
$bFix    = New-Btn 'Fix buttons'   336 'Put missing or broken layout buttons back on the desktop.'
$bPark   = New-Btn 'Open Parking'  372 'Open the Parked folder, where Parking Bin keeps things.'

function Update-Buttons {
    $s = Selected
    $bShow.Enabled = [bool]$s
    $bReset.Enabled = [bool]$s -and $s.Name -ne 'Clear'
    $act = Get-Active
    $bSnap.Enabled = [bool]$act -and $act -ne 'Clear'   # greyed only when Clear is really on screen
    $bSave.Enabled = [bool]$act
    $bRemove.Enabled = [bool]$s -and -not $s.Fixed
}

# bottom row
$bHelp = New-Object System.Windows.Forms.Button
$bHelp.Text = 'How it works'; $bHelp.Location = '16,416'; $bHelp.Size = '120,30'; $bHelp.Anchor = 'Bottom,Left'
$bLog = New-Object System.Windows.Forms.Button
$bLog.Text = 'Open log'; $bLog.Location = '142,416'; $bLog.Size = '90,30'; $bLog.Anchor = 'Bottom,Left'
$bAll = New-Object System.Windows.Forms.Button
$bAll.Text = 'Reset all layouts...'; $bAll.Location = '238,416'; $bAll.Size = '148,30'; $bAll.Anchor = 'Bottom,Left'
$bAll.ForeColor = 'Firebrick'
$tips.SetToolTip($bAll, 'Reset icon spots and button spots on every layout. Shortcuts are kept.')

$status = New-Object System.Windows.Forms.Label
$status.Text = 'Ready.'; $status.Location = '16,460'; $status.Size = '514,40'; $status.Anchor = 'Bottom,Left,Right'
$status.ForeColor = 'DimGray'

# 10-10e: Free placement = Windows' "Align icons to grid" turned OFF for the desktop.
# Desk-Grid.ps1 sets it through the desktop view itself and reads the real state back.
. (Join-Path $Root 'Desk-Grid.ps1')
$chkFree = New-Object System.Windows.Forms.CheckBox
$chkFree.Text = 'Free placement (icons can go anywhere; Snap to grid tidies up)'
$chkFree.Location = '18,448'; $chkFree.Size = '512,22'; $chkFree.Anchor = 'Bottom,Left'
$tips.SetToolTip($chkFree, 'On: Windows'' "Align icons to grid" is off, so icons stay exactly where you drop them. Off: Windows snaps icons to its grid (saved off-grid spots get snapped).')
$status.Location = '16,474'; $status.Size = '514,34'
$form.Height = $form.Height + 16; $form.MinimumSize = $form.Size
# 12b: room for about 4 lines, so a status plus a multi-sentence save note is not cut off.
$status.Size = '514,68'
$form.Height = $form.Height + 34; $form.MinimumSize = $form.Size

function Sync-FreeBox {
    $state = try { Get-DeskAlign } catch { Write-GridLog "GRID panel-read failed: $($_.Exception.Message)"; 'unknown' }
    $script:loadingFree = $true
    $chkFree.Checked = ($state -eq 'off')
    $chkFree.Enabled = ($state -ne 'unknown')
    $script:loadingFree = $false
    return $state
}
$chkFree.Add_CheckedChanged({
    if ($script:loadingFree) { return }
    $want = $chkFree.Checked
    # AXION: updated installs never ran Install's Record step; save the starting grid setting once so Uninstall can put it back.
    if (-not (Test-Path -LiteralPath $GridStateFile)) {
        $orig = try { Get-DeskAlign } catch { 'unknown' }
        if ($orig -eq 'on' -or $orig -eq 'off') {
            [System.IO.File]::WriteAllText($GridStateFile, $orig)
            Write-GridLog "GRID original=$orig (recorded by panel)"
        }
    }
    try { $state = Set-DeskAlign (-not $want) } catch { Write-GridLog "GRID panel-set failed: $($_.Exception.Message)"; $state = 'unknown' }
    $got = Sync-FreeBox
    if (($want -and $got -eq 'off') -or (-not $want -and $got -eq 'on')) {
        $status.Text = if ($want) { 'Free placement is on. Icons can go anywhere; use Snap to grid to tidy up.' } else { 'Free placement is off. Windows aligns icons to its grid.' }
    }
    else { $status.Text = "Windows didn't take that setting (Align to grid is $got). Details are in switch.log." }
})

$form.Controls.AddRange(@($title, $hint, $list, $bHelp, $bLog, $bAll, $chkFree, $status))

# ---------- actions ----------
$HelpText = @"
How Desk Switch works

1. Each layout is its own set of desktop shortcuts. Only one set shows at a time.
2. To fill a layout: show it, put shortcuts on the desktop (drag a shortcut, not a program), then switch to any other layout. Switching away is what saves.
3. To move a shortcut to another layout, drop it on that layout's button.
4. Clear never keeps shortcuts. Settings and Configs holds the tools.
5. Hotkeys: Ctrl+Alt+1, Ctrl+Alt+2, and so on, in the order shown here.

Each screen setup (desk + TV, TV only) keeps its own icon spots. The first visit on a
new setup borrows your other setup's layout; switch layouts or press Save current page
to keep it. Save current page saves the layout on screen any time.

If icons land in odd spots, select the layout and press Sort A-Z (alphabetical)
or Snap to grid (keeps your arrangement, just straightens it).
Open this panel any time from Control Panel on Settings and Configs.

Free placement turns off Windows' "Align icons to grid", so icons can sit anywhere.
If you turn Align to grid back on (here or in the desktop's View menu), icons saved
off the grid get snapped to the nearest grid spot.
"@

$bShow.Add_Click({ $s = Selected; if ($s) { Run-Engine @('-Profile', "`"$($s.Name)`"") "Showing $($s.Name)" } })
$list.Add_DoubleClick({ $bShow.PerformClick() })
$list.Add_SelectedIndexChanged({ Update-Buttons })

$bAdd.Add_Click({
    Add-Type -AssemblyName Microsoft.VisualBasic
    $name = [Microsoft.VisualBasic.Interaction]::InputBox('Name the new layout. One word is enough, such as Games.', 'Add a layout')
    $name = ($name -replace '"', '').Trim()
    if (-not $name) { return }
    if ((Get-Pages).Name -contains $name) { Say "There's already a layout named $name."; return }
    if ($name -match '[\\/:*?<>|]') { Say 'Layout names can''t use these characters: \ / : * ? < > |'; return }
    Run-Engine @('-AddPage', "`"$name`"") "Adding $name"
})

$bRemove.Add_Click({
    $s = Selected; if (-not $s -or $s.Fixed) { return }
    if (Ask "Remove the layout $($s.Name)?`r`n`r`nIts shortcuts are not deleted. They move to Parking, in a folder named after the layout.") {
        Run-Engine @('-RemovePage', "`"$($s.Name)`"") "Removing $($s.Name)"
    }
})

$bReset.Add_Click({
    $s = Selected; if (-not $s) { return }
    if (Ask "Sort the icons on $($s.Name) A to Z?`r`n`r`nShortcuts stay. Only their positions change, into a neat alphabetical grid.") {
        Run-Engine @('-ResetPage', "`"$($s.Name)`"") "Sorting $($s.Name)"
    }
})

$bSnap.Add_Click({
    $act = Get-Active; if (-not $act -or $act -eq 'Clear') { return }
    Run-Engine @('-SnapPage', "`"$act`"") "Snapping $act to the grid"
})

# 12a: manual save of the layout on screen, for the current screen setup.
$bSave.Add_Click({
    $act = Get-Active; if (-not $act) { return }
    Run-Engine @('-SaveCurrent') "Saving $act"
})

$bAll.Add_Click({
    if (Ask "Reset icon and button spots on every layout?`r`n`r`nShortcuts are kept. This can't be undone.") {
        Run-Engine @('-ResetAll') 'Resetting all layouts'
    }
})

$bFlip.Add_Click({ Run-Engine @('-FlipScreens') 'Swapping screens' })
$bFix.Add_Click({ Run-Engine @('-RepairButtons') 'Fixing layout buttons' })
$bPark.Add_Click({ $p = Join-Path $Root 'Parked'; if (Test-Path $p) { Start-Process explorer.exe "`"$p`"" } else { Say 'Parking is empty so far.' } })
$bLog.Add_Click({ if (Test-Path $LogPath) { Start-Process notepad.exe "`"$LogPath`"" } else { Say 'No log yet. It appears after the first switch.' } })
$bHelp.Add_Click({ Say $HelpText })

$form.Add_KeyDown({
    if ($_.KeyCode -eq 'F1') { $bHelp.PerformClick() }
    elseif ($_.KeyCode -eq 'Enter' -and $list.Focused) { $bShow.PerformClick() }
    elseif ($_.KeyCode -eq 'Escape') { $form.Close() }
})

# 10-10e: re-read the active page and pages.psd1 whenever the window comes to the front,
# so a switch made from the desktop (or a hotkey) shows up here.
$form.Add_Activated({
    if ($script:inRun) { return }
    try { Refresh-List; [void](Sync-FreeBox) } catch { }
})

$form.Add_Shown({
    Refresh-List
    [void](Sync-FreeBox)
    if (-not (Test-Path -LiteralPath $SeenFile)) {
        Say ("Welcome to Desk Switch.`r`n`r`n" + $HelpText + "`r`n`r`nPress F1 any time to see this again.")
        Set-Content -LiteralPath $SeenFile -Value 'shown' -Encoding ASCII
    }
})

[void]$form.ShowDialog()
