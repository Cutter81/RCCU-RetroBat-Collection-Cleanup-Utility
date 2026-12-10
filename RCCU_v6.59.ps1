# RCCU v6.59
$script:RccuVersion = '6.59'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

if (-not ("RetroBatWindowApi" -as [type])) {
    Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class RetroBatWindowApi
{
    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

}
"@
}

# RichTextBox scroll-position support.  EM_GETFIRSTVISIBLELINE lets RCCU
# remember the exact line the user was reading while live output continues.
# EM_LINESCROLL then restores that viewport after new text is appended.
if (-not ("RCCURichEditApi" -as [type])) {
    Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class RCCURichEditApi
{
    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern IntPtr SendMessage(
        IntPtr hWnd,
        int msg,
        IntPtr wParam,
        IntPtr lParam
    );

    public const int EM_GETFIRSTVISIBLELINE = 0x00CE;
    public const int EM_LINESCROLL = 0x00B6;
}
"@
}

# ------------------------------------------------------------
# WINDOWS THEME
# ------------------------------------------------------------
# RCCU has no theme switch.  It reads the Windows 10/11 app-theme setting
# directly and applies the matching palette to the WinForms controls.
# This is necessary because classic WinForms does not automatically inherit
# the Windows 11 Settings-app dark/light preference.
if (-not ("RCCUThemeApi" -as [type])) {
    Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class RCCUThemeApi
{
    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(
        IntPtr hwnd, int attribute, ref int value, int size);

    [DllImport("uxtheme.dll", EntryPoint="SetPreferredAppMode")]
    public static extern int SetPreferredAppMode(int mode);

    [DllImport("uxtheme.dll", EntryPoint="AllowDarkModeForWindow")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool AllowDarkModeForWindow(IntPtr hwnd, bool allow);
}
"@
}

function Test-RccuWindowsDarkMode {
    try {
        $path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
        $apps = Get-ItemPropertyValue -LiteralPath $path -Name 'AppsUseLightTheme' -ErrorAction Stop
        return ([int]$apps -eq 0)
    }
    catch {
        return $false
    }
}

$script:RccuWindowsDarkMode = Test-RccuWindowsDarkMode

# Tell the native Windows common controls that RCCU is allowed to use the
# system dark theme.  This preserves normal Windows button/control rendering
# instead of replacing it with a custom RCCU-painted style.
try { [void][RCCUThemeApi]::SetPreferredAppMode(1) } catch { }

function Set-RccuWindowDarkMode {
    param([System.Windows.Forms.Form]$Window)
    if ($null -eq $Window -or $null -eq $Window.Handle) { return }
    try {
        [void][RCCUThemeApi]::AllowDarkModeForWindow($Window.Handle,[bool]$script:RccuWindowsDarkMode)
        $dark = if ($script:RccuWindowsDarkMode) { 1 } else { 0 }
        [void][RCCUThemeApi]::DwmSetWindowAttribute($Window.Handle,20,[ref]$dark,4)
        [void][RCCUThemeApi]::DwmSetWindowAttribute($Window.Handle,19,[ref]$dark,4)
    }
    catch { }
}

function Apply-WindowsThemeToControl {
    param($Control)
    if ($null -eq $Control) { return }

    $dark = [bool]$script:RccuWindowsDarkMode
    if ($dark) {
        $formBack = [System.Drawing.Color]::FromArgb(32,32,32)
        $panelBack = [System.Drawing.Color]::FromArgb(37,37,37)
        $windowBack = [System.Drawing.Color]::FromArgb(30,30,30)
        $controlBack = [System.Drawing.Color]::FromArgb(45,45,45)
        $text = [System.Drawing.Color]::FromArgb(241,241,241)
        $muted = [System.Drawing.Color]::FromArgb(200,200,200)
    }
    else {
        $formBack = [System.Drawing.SystemColors]::Control
        $panelBack = [System.Drawing.SystemColors]::Control
        $windowBack = [System.Drawing.SystemColors]::Window
        $controlBack = [System.Drawing.SystemColors]::Window
        $text = [System.Drawing.SystemColors]::ControlText
        $muted = [System.Drawing.SystemColors]::ControlText
    }

    if ($Control -is [System.Windows.Forms.Form]) {
        $Control.BackColor = $formBack
        $Control.ForeColor = $text
        Set-RccuWindowDarkMode $Control
    }
    elseif ($Control -is [System.Windows.Forms.RichTextBox] -or
            $Control -is [System.Windows.Forms.TextBoxBase] -or
            $Control -is [System.Windows.Forms.CheckedListBox] -or
            $Control -is [System.Windows.Forms.ListBox] -or
            $Control -is [System.Windows.Forms.ComboBox] -or
            $Control -is [System.Windows.Forms.ListView]) {
        $Control.BackColor = $windowBack
        $Control.ForeColor = $text
    }
    elseif ($Control -is [System.Windows.Forms.Button]) {
        # Keep a real WinForms Standard button so Windows supplies the raised,
        # hover, focus and pressed interaction.  RCCU owns the transport-symbol
        # colors so the play/pause/stop controls remain visually distinct.
        $Control.FlatStyle = [System.Windows.Forms.FlatStyle]::Standard
        $Control.UseVisualStyleBackColor = $false
        if ($dark) {
            $Control.BackColor = [System.Drawing.Color]::FromArgb(55,55,55)
        }
        else {
            $Control.BackColor = [System.Drawing.SystemColors]::Control
        }

        switch ([string]$Control.AccessibleName) {
            'Start' { $Control.ForeColor = [System.Drawing.Color]::LimeGreen; break }
            'Pause' { $Control.ForeColor = [System.Drawing.Color]::DarkOrange; break }
            'Stop'  { $Control.ForeColor = [System.Drawing.Color]::Red; break }
            default {
                if ($dark) { $Control.ForeColor = [System.Drawing.Color]::FromArgb(245,245,245) }
                else { $Control.ForeColor = [System.Drawing.Color]::Black }
            }
        }
    }
    elseif ($Control -is [System.Windows.Forms.Panel] -or
            $Control -is [System.Windows.Forms.GroupBox] -or
            $Control -is [System.Windows.Forms.SplitContainer]) {
        $Control.BackColor = $panelBack
        $Control.ForeColor = $text
    }
    elseif ($Control -is [System.Windows.Forms.Label] -or
            $Control -is [System.Windows.Forms.CheckBox] -or
            $Control -is [System.Windows.Forms.RadioButton]) {
        $Control.ForeColor = $text
        if ($Control -is [System.Windows.Forms.CheckBox] -or $Control -is [System.Windows.Forms.RadioButton]) {
            $Control.BackColor = $panelBack
        }
    }
    else {
        $Control.ForeColor = $muted
    }

    if ($Control.Controls) {
        foreach ($child in @($Control.Controls)) {
            Apply-WindowsThemeToControl $child
        }
    }
}

function Set-WindowsThemeForForm {
    param([System.Windows.Forms.Form]$Window)
    if ($null -eq $Window) { return }
    Apply-WindowsThemeToControl $Window
    Set-RccuWindowDarkMode $Window
    [System.Windows.Forms.Application]::DoEvents()
}

$ErrorActionPreference = "Stop"

# ============================================================
# CREATE A SIMPLE FLAT RAZOR/SCRAPER BLADE ICON
# ============================================================
# Flat single-edge scraper/razor silhouette — no knife handle or knife profile.
$razorBitmap = New-Object System.Drawing.Bitmap(64,64)
$razorGraphics = [System.Drawing.Graphics]::FromImage($razorBitmap)
$razorGraphics.Clear([System.Drawing.Color]::Transparent)
$razorGraphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias

$razorOutline = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(25,25,25),2)
$razorSteel = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(218,220,224))
$razorEdgeBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(135,138,144))
$razorHolder = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(55,58,62))

# Broad flat blade with a shallow trapezoid shoulder and one exposed cutting edge.
$blade = @(
    [System.Drawing.Point]::new(9,12),
    [System.Drawing.Point]::new(55,12),
    [System.Drawing.Point]::new(52,43),
    [System.Drawing.Point]::new(12,43)
)
$razorGraphics.FillPolygon($razorSteel,$blade)
$razorGraphics.DrawPolygon($razorOutline,$blade)

# Exposed single cutting edge.
$edge = @(
    [System.Drawing.Point]::new(12,38),
    [System.Drawing.Point]::new(52,38),
    [System.Drawing.Point]::new(52,43),
    [System.Drawing.Point]::new(12,43)
)
$razorGraphics.FillPolygon($razorEdgeBrush,$edge)
$razorGraphics.DrawLine($razorOutline,12,43,52,43)

# Small central mounting slot and holes make it read as a razor/scraper blade.
$slotPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(95,98,103),2)
$razorGraphics.DrawLine($slotPen,25,20,39,20)
$razorGraphics.DrawLine($slotPen,25,24,39,24)
$razorGraphics.FillEllipse($razorHolder,17,20,5,5)
$razorGraphics.FillEllipse($razorHolder,42,20,5,5)

# Short holder strip behind the lower edge.
$razorGraphics.FillRectangle($razorHolder,16,43,32,7)
$razorGraphics.DrawRectangle($razorOutline,16,43,32,7)

$slotPen.Dispose()
$razorGraphics.Dispose()
$razorOutline.Dispose()
$razorSteel.Dispose()
$razorEdgeBrush.Dispose()
$razorHolder.Dispose()

$script:RazorIcon = [System.Drawing.Icon]::FromHandle($razorBitmap.GetHicon())

# ============================================================
# RETROBAT COLLECTION CLEANUP UTILITY
# ============================================================

# RCCU starts in the configured default directory when it is still available;
# otherwise it falls back to the directory containing this script.
# UI settings are stored in a portable INI beside the script.
$script:RccuIniPath = Join-Path $(if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) { $PSScriptRoot } else { (Get-Location).Path }) 'RCCU.ini'
function Read-RccuIni {
    param([string]$Path)
    $values = @{}
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $values }
    $section = ''
    foreach ($line in @(Get-Content -LiteralPath $Path -ErrorAction SilentlyContinue)) {
        $trimmed = ([string]$line).Trim()
        if (-not $trimmed -or $trimmed.StartsWith(';') -or $trimmed.StartsWith('#')) { continue }
        if ($trimmed -match '^\[(?<section>[^\]]+)\]$') { $section = $Matches.section; continue }
        if ($section -ne 'RCCU' -or $trimmed -notmatch '^(?<key>[^=]+)=(?<value>.*)$') { continue }
        $values[$Matches.key.Trim()] = $Matches.value.Trim()
    }
    return $values
}
function Write-RccuIni {
    param([string]$Path,[hashtable]$Values)
    $directory = Split-Path -Parent $Path
    if ($directory -and -not (Test-Path -LiteralPath $directory -PathType Container)) { [void](New-Item -ItemType Directory -Path $directory -Force -ErrorAction Stop) }
    $lines = @('[RCCU]')
    foreach ($key in (@('DefaultPath','ScanScope','Operation','StageOrderVersion') + @(1..13 | ForEach-Object { "Stage$_" }) + @(1..10 | ForEach-Object { "RecentPath$_" }))) {
        if ($Values.ContainsKey($key)) { $lines += ($key + '=' + [string]$Values[$key]) }
    }
    $tempPath = $Path + '.tmp'
    Set-Content -LiteralPath $tempPath -Value $lines -Encoding UTF8 -ErrorAction Stop
    Move-Item -LiteralPath $tempPath -Destination $Path -Force -ErrorAction Stop
}
$script:RccuSettings = Read-RccuIni -Path $script:RccuIniPath
# Stage order changed in v6.33: Duplicate ROM Review is Stage 2 and ROM
# Compression is Stage 3. Stage reports, sidecars, and generated review files
# use this order; preserve selections from v6.32 and older INI layouts.
$stageOrderVersion = [string]$script:RccuSettings['StageOrderVersion']
if ($stageOrderVersion -eq '2') {
    $oldStage2 = if ($script:RccuSettings.ContainsKey('Stage2')) { $script:RccuSettings['Stage2'] } else { $null }
    $oldStage3 = if ($script:RccuSettings.ContainsKey('Stage3')) { $script:RccuSettings['Stage3'] } else { $null }
    if ($null -ne $oldStage2) { $script:RccuSettings['Stage3'] = $oldStage2 }
    if ($null -ne $oldStage3) { $script:RccuSettings['Stage2'] = $oldStage3 }
    $script:RccuSettings['StageOrderVersion'] = '3'
} elseif ($stageOrderVersion -ne '3') {
    # Legacy layout: Stage 2 was duplicate review, Stage 3 media placement,
    # ... Stage 12 XML repair, and Stage 13 was the newly added compressor.
    $oldStageValues = @{}
    foreach ($oldN in 2..13) {
        $oldKey = "Stage$oldN"
        if ($script:RccuSettings.ContainsKey($oldKey)) { $oldStageValues[$oldN] = $script:RccuSettings[$oldKey] }
    }
    if ($oldStageValues.ContainsKey(2)) { $script:RccuSettings['Stage2'] = $oldStageValues[2] }
    if ($oldStageValues.ContainsKey(13)) { $script:RccuSettings['Stage3'] = $oldStageValues[13] }
    for ($oldN = 3; $oldN -le 12; $oldN++) {
        if ($oldStageValues.ContainsKey($oldN)) { $script:RccuSettings[('Stage' + ($oldN + 1))] = $oldStageValues[$oldN] }
    }
    $script:RccuSettings['StageOrderVersion'] = '3'
}

# Remember the ten most recently used valid processing directories.  This is
# deliberately kept in the main script and in RCCU.ini alongside other settings.
function Add-RccuRecentPath {
    param([Parameter(Mandatory=$true)][string]$Path)
    try {
        if ([string]::IsNullOrWhiteSpace($Path)) { return }
        $fullPath = [System.IO.Path]::GetFullPath($Path.Trim())
        if (-not (Test-Path -LiteralPath $fullPath -PathType Container)) { return }

        $settings = Read-RccuIni -Path $script:RccuIniPath
        $paths = New-Object System.Collections.Generic.List[string]
        [void]$paths.Add($fullPath)
        foreach ($i in 1..10) {
            $key = "RecentPath$i"
            if (-not $settings.ContainsKey($key)) { continue }
            $oldPath = [string]$settings[$key]
            if ([string]::IsNullOrWhiteSpace($oldPath) -or -not (Test-Path -LiteralPath $oldPath -PathType Container)) { continue }
            try { $oldPath = [System.IO.Path]::GetFullPath($oldPath) } catch { continue }
            $alreadyThere = $false
            foreach ($existing in $paths) {
                if ([string]::Equals($existing, $oldPath, [System.StringComparison]::OrdinalIgnoreCase)) { $alreadyThere = $true; break }
            }
            if (-not $alreadyThere -and $paths.Count -lt 10) { [void]$paths.Add($oldPath) }
        }

        foreach ($i in 1..10) { $settings.Remove("RecentPath$i") }
        for ($i = 0; $i -lt $paths.Count; $i++) { $settings["RecentPath$($i + 1)"] = $paths[$i] }
        Write-RccuIni -Path $script:RccuIniPath -Values $settings
        $script:RccuSettings = $settings

        # Rebuild the dropdown in MRU order without changing the selected path.
        if ($null -ne $RootSelector) {
            $selectedText = $RootSelector.Text
            $RootSelector.BeginUpdate()
            try {
                $RootSelector.Items.Clear()
                foreach ($recentPath in $paths) { [void]$RootSelector.Items.Add($recentPath) }
                if ($RootSelector.Items.IndexOf($selectedText) -lt 0 -and -not [string]::IsNullOrWhiteSpace($selectedText)) {
                    [void]$RootSelector.Items.Add($selectedText)
                }
                $RootSelector.Text = $selectedText
            } finally { $RootSelector.EndUpdate() }
        }
    } catch {
        Write-Host "WARNING: Could not update RCCU recent-directory history: $($_.Exception.Message)"
    }
}
$Root = if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) { [System.IO.Path]::GetFullPath($PSScriptRoot) } else { (Get-Location).Path }
if ($script:RccuSettings.ContainsKey('DefaultPath')) {
    $configuredDefault = [string]$script:RccuSettings['DefaultPath']
    if (-not [string]::IsNullOrWhiteSpace($configuredDefault) -and (Test-Path -LiteralPath $configuredDefault -PathType Container)) {
        try { $Root = [System.IO.Path]::GetFullPath($configuredDefault) } catch { }
    }
}
$script:AutomaticRecursiveRoot = $false
$script:AutomaticYesAll = $false
$script:ScanOnlyMode = $false
$script:ScanScope = "System"
$script:RootScanStartedAt = $null
$script:RootScanOriginalStartedAt = $null
$script:PreviousImportSelections = @{}
$script:PreviousImportDecisions = @{}
$script:PreviousImportYesAll = $false
$script:PreviousImportNoAll = $false

# Determine the recycle strategy once before any cleanup begins.
# The function is declared later; PowerShell resolves function definitions before execution.

$RealXml = Join-Path $Root "gamelist.xml"
$TestXml = Join-Path $Root "gamelist_rccu.xml"
$DuplicateLog = Join-Path $Root "000-Stage_2_Duplicates.txt"
                $DuplicateMediaLog = Join-Path $Root "000-Stage_5_Duplicate_Media.txt"
$UniformLog = Join-Path $Root "000-Stage_6_Uniform_Images.txt"
$MediaLocationLog = Join-Path $Root "000-Stage_4_Media_Location.txt"
$IllegalMediaDirectoryLog = Join-Path $Root "000-Stage_4_Illegal_Media_Directory_Structures.txt"
$MediaLog = Join-Path $Root "000-Stage_11_Media_Audit.txt"
$VerificationLog = Join-Path $Root "000-Stage_13_Final_Verification.txt"
$OutputLog = Join-Path $Root "000-Output.txt"
$StaleXmlLog = Join-Path $Root "000-Stage_10_Stale_XML_Audit.txt"
$XmlRepairLog = Join-Path $Root "000-Stage_12_XML_Repair.txt"
$NormalizedGameListLog = Join-Path $Root "000-GameList.txt"
                $VideoNormalizationLog = Join-Path $Root "000-Stage_9_Video_Normalization.txt"

$UniformThreshold = 100
$GreenTolerance = 12

$Stage6Threads = [math]::Min(
    8,
    [math]::Max(
        2,
        [Environment]::ProcessorCount - 1
    )
)

# Parallel workers for CPU-heavy image/video analysis.  Video encoding gets
# fewer concurrent jobs because each FFmpeg process is itself multithreaded.
$Stage7Threads = $Stage6Threads
$Stage8Threads = [math]::Min(8, [math]::Max(2, [Environment]::ProcessorCount - 1))
$Stage9Threads = [math]::Min(
    4,
    [math]::Max(
        2,
        [Environment]::ProcessorCount - 1
    )
)
$Stage9FfmpegThreadsPerJob = [math]::Max(1, [int][math]::Floor([Environment]::ProcessorCount / [double]$Stage9Threads))

$ImageExtensions = @(
    ".png",
    ".jpg",
    ".jpeg",
    ".webp",
    ".bmp",
    ".gif",
    ".tif",
    ".tiff"
)

$MediaTagMap = @{
    # Physical folder -> logical media category.  The physical names are kept
    # separate from XML tag spelling (for example images -> image, videos -> video).
    "images" = "image"
    "image" = "image"
    "videos" = "video"
    "video" = "video"
    "marquee" = "marquee"
    "thumbnail" = "thumbnail"
    "thumbnails" = "thumbnail"
    "thumb" = "thumbnail"
    "fanart" = "fanart"
    "fanarts" = "fanart"
    "manual" = "manual"
    "manuals" = "manual"
    "titleshot" = "titleshot"
    "title" = "title"
    "titles" = "title"
    "screenshot" = "screenshot"
    "screenshots" = "screenshot"
    "screenshottitle" = "screenshottitle"
    "screenshotlille" = "screenshotlille"
    "bezel" = "bezel"
    "bezels" = "bezel"
    "magazine" = "magazine"
    "boxart" = "boxart"
    "boxback" = "boxback"
    "box2d" = "box2d"
    "box2dback" = "box2dback"
    "box2dfront" = "box2dfront"
    "box2dside" = "box2dside"
    "box3d" = "box3d"
    "boxtexture" = "boxtexture"
    "boxspine" = "boxspine"
    "wheel" = "wheel"
    "wheelcarbon" = "wheelcarbon"
    "wheelsteel" = "wheelsteel"
    "mix" = "mix"
    "miximages" = "miximage"
    "miximage" = "miximage"
    "cover" = "cover"
    "covers" = "cover"
    "back" = "back"
    "front" = "front"
    "clearlogo" = "clearlogo"
    "logo" = "logo"
    "logos" = "logo"
    "artwork" = "artwork"
    "art" = "art"
    "map" = "map"
    "maps" = "map"
    "snap" = "snap"
    "snaps" = "snap"
    "screenmarquee" = "screenmarquee"
    "screenmarqueesmall" = "screenmarqueesmall"
    "screenmarquees" = "screenmarquee"
    "steamgrid" = "steamgrid"
    "support" = "support"
    "supporttexture" = "supporttexture"
    "skraper" = "skraper"
    "cartridges" = "cartridge"
    "cartridge" = "cartridge"
    "overlay" = "overlay"
    "overlays" = "overlay"
    "texture" = "texture"
    "textures" = "texture"
    "shader" = "shader"
    "shaders" = "shader"
}

$IgnoredSuffixes = @(
    "-map",
    "-bezel",
    "-overlay",
    "-texture",
    "-gametexture",
    "-screen-gametexture"
)

# Game/source directories whose names are the authoritative identity for
# media matching.  These are intentional collection naming conventions, not
# arbitrary punctuation.  RCCU must preserve the full directory name when
# deciding which game's media a file belongs to.
$RccuAuthoritativeSourceDirectoryPatterns = @(
    '(?i)\s*CD\s*-\s*MSU\s*$',
    '(?i)\s*CD\s+MSU\s*$',
    '(?i)\s*CD\s*-\s*MD\+\s*-\s*Mametiny\s+Emulator\s*$',
    '(?i)\s*CD\s*-\s*MSU\s*-\s*Mametiny\s+Emulator\s*$',
    '(?i)\s*CD\s*-\s*MSU\s+Arcade\s*$',
    '(?i)\s*CD\s*-\s*MSU\s+FullGameZone\s*$'
)

# ============================================================
# GUI
# ============================================================

$Form = New-Object System.Windows.Forms.Form
$Form.Text = "RCCU - RetroBat Collection Cleanup Utility   |   v$($script:RccuVersion)"
$Form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
$Form.Size = [System.Drawing.Size]::new(1200,900)
$Form.StartPosition = "CenterScreen"
$Form.MinimumSize = [System.Drawing.Size]::new(1400,700)
$Form.ShowInTaskbar = $true
$Form.MinimizeBox = $true
$Form.MaximumSize = [System.Drawing.Size]::new(0,0)
$Form.MaximizeBox = $false
$Form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedSingle

$Title = New-Object System.Windows.Forms.Label
$Title.Text = "RetroBat Collection Cleanup Utility   —   v$($script:RccuVersion)"
$Title.Font = [System.Drawing.Font]::new("Segoe UI",16,[System.Drawing.FontStyle]::Bold)
$Title.Location = [System.Drawing.Point]::new(20,10)
$Title.Size = [System.Drawing.Size]::new(720,38)
$Title.AutoSize = $false
$Title.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$Form.Controls.Add($Title)


# Current processing directory selector.  It starts on the directory containing
# RCCU, but remains editable so the user can switch roots without a separate
# startup directory window.  Browse adds the selected directory to the
# dropdown history and makes it the active choice.
$RootSelector = New-Object System.Windows.Forms.ComboBox
$RootSelector.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDown
$RootSelector.Location = [System.Drawing.Point]::new(15,53)
$RootSelector.Size = [System.Drawing.Size]::new(650,30)
$RootSelector.Font = [System.Drawing.Font]::new("Segoe UI",10,[System.Drawing.FontStyle]::Regular)
$RootSelector.AutoCompleteMode = [System.Windows.Forms.AutoCompleteMode]::SuggestAppend
$RootSelector.AutoCompleteSource = [System.Windows.Forms.AutoCompleteSource]::ListItems
[void]$RootSelector.Items.Add($Root)
foreach ($i in 1..10) {
    $key = "RecentPath$i"
    if (-not $script:RccuSettings.ContainsKey($key)) { continue }
    $recentPath = [string]$script:RccuSettings[$key]
    if ([string]::IsNullOrWhiteSpace($recentPath) -or -not (Test-Path -LiteralPath $recentPath -PathType Container)) { continue }
    try { $recentPath = [System.IO.Path]::GetFullPath($recentPath) } catch { continue }
    $alreadyListed = $false
    foreach ($listedPath in $RootSelector.Items) {
        if ([string]::Equals([string]$listedPath, $recentPath, [System.StringComparison]::OrdinalIgnoreCase)) { $alreadyListed = $true; break }
    }
    if (-not $alreadyListed) { [void]$RootSelector.Items.Add($recentPath) }
}
$RootSelector.Text = $Root
$Form.Controls.Add($RootSelector)

$BrowseRootButton = New-Object System.Windows.Forms.Button
$BrowseRootButton.Text = "Browse..."
$BrowseRootButton.Font = [System.Drawing.Font]::new("Segoe UI",9,[System.Drawing.FontStyle]::Bold)
$BrowseRootButton.Location = [System.Drawing.Point]::new(675,53)
$BrowseRootButton.Size = [System.Drawing.Size]::new(105,30)
$BrowseRootButton.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$Form.Controls.Add($BrowseRootButton)

$SetDefaultButton = New-Object System.Windows.Forms.Button
$SetDefaultButton.Text = "Set as Default"
$SetDefaultButton.Font = [System.Drawing.Font]::new("Segoe UI",8,[System.Drawing.FontStyle]::Bold)
$SetDefaultButton.Location = [System.Drawing.Point]::new(790,53)
# Keep the button within the same right edge as the Stop control below.
$SetDefaultButton.Size = [System.Drawing.Size]::new(77,30)
$SetDefaultButton.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$SetDefaultButton.AccessibleDescription = "Save the current directory as RCCU's startup default"
$Form.Controls.Add($SetDefaultButton)

$BrowseRootButton.Add_Click({
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = "Select the RetroBat system directory to process"
    $dialog.ShowNewFolderButton = $false
    try {
        $candidate = $RootSelector.Text.Trim()
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Container)) {
            $dialog.SelectedPath = [System.IO.Path]::GetFullPath($candidate)
        }
    } catch { }
    if ($dialog.ShowDialog($Form) -eq [System.Windows.Forms.DialogResult]::OK) {
        $selectedRoot = [System.IO.Path]::GetFullPath($dialog.SelectedPath)
        $existingIndex = $RootSelector.Items.IndexOf($selectedRoot)
        if ($existingIndex -lt 0) { [void]$RootSelector.Items.Add($selectedRoot) }
        $RootSelector.Text = $selectedRoot
        Add-RccuRecentPath -Path $selectedRoot
        $RootSelector.SelectionStart = $RootSelector.Text.Length
        $RootSelector.SelectionLength = 0
    }
    $dialog.Dispose()
})

# ============================================================
# SCAN SCOPE / OPERATION
# ============================================================
$ScopeGroup = New-Object System.Windows.Forms.GroupBox
$ScopeGroup.Text = "Scan Scope"
$ScopeGroup.Location = [System.Drawing.Point]::new(15,84)
$ScopeGroup.Size = [System.Drawing.Size]::new(329,76)
$ScopeGroup.Font = [System.Drawing.Font]::new("Segoe UI",9,[System.Drawing.FontStyle]::Bold)
$SystemScopeCheck = New-Object System.Windows.Forms.CheckBox
$SystemScopeCheck.Text = "System"
$SystemScopeCheck.Location = [System.Drawing.Point]::new(23,25)
$SystemScopeCheck.AutoSize = $true
$SystemScopeCheck.Checked = $true
$RootScopeCheck = New-Object System.Windows.Forms.CheckBox
$RootScopeCheck.Text = "ROMs Root"
$RootScopeCheck.Location = [System.Drawing.Point]::new(166,25)
$RootScopeCheck.AutoSize = $true
$RootScopeCheck.Checked = $false
# Even visual spacing: equal left / between / right gaps based on each checkbox's actual text width.
$ScopeGap = 24
$ScopeTotal = $SystemScopeCheck.PreferredSize.Width + $RootScopeCheck.PreferredSize.Width
$ScopeFree = [int]$ScopeGroup.ClientSize.Width - $ScopeTotal
$ScopeGap = [int][math]::Max(1,[math]::Floor($ScopeFree / 3))
$SystemScopeCheck.Location = [System.Drawing.Point]::new($ScopeGap,25)
$RootScopeCheck.Location = [System.Drawing.Point]::new($ScopeGap * 2 + $SystemScopeCheck.PreferredSize.Width,25)
$ScopeChanged = {
    if ($this -eq $SystemScopeCheck -and $SystemScopeCheck.Checked) { $RootScopeCheck.Checked = $false }
    elseif ($this -eq $RootScopeCheck -and $RootScopeCheck.Checked) { $SystemScopeCheck.Checked = $false }
    elseif (-not $SystemScopeCheck.Checked -and -not $RootScopeCheck.Checked) { $SystemScopeCheck.Checked = $true }
    $script:ScanScope = if ($RootScopeCheck.Checked) { "Root" } else { "System" }
}
$SystemScopeCheck.Add_CheckedChanged($ScopeChanged)
$RootScopeCheck.Add_CheckedChanged($ScopeChanged)
$ScopeGroup.Controls.Add($SystemScopeCheck)
$ScopeGroup.Controls.Add($RootScopeCheck)
$Form.Controls.Add($ScopeGroup)

$OperationGroup = New-Object System.Windows.Forms.GroupBox
$OperationGroup.Text = "Operation"
$OperationGroup.Location = [System.Drawing.Point]::new(335,84)
$OperationGroup.Size = [System.Drawing.Size]::new(329,76)
$OperationGroup.Font = [System.Drawing.Font]::new("Segoe UI",9,[System.Drawing.FontStyle]::Bold)
$ScanOnlyCheck = New-Object System.Windows.Forms.CheckBox
$ScanOnlyCheck.Text = "Scan Only"
$ScanOnlyCheck.Location = [System.Drawing.Point]::new(166,27)
$ScanOnlyCheck.AutoSize = $true
$ScanOnlyCheck.Checked = $false
$InteractiveCheck = New-Object System.Windows.Forms.CheckBox
$InteractiveCheck.Text = "Interactive"
$InteractiveCheck.Location = [System.Drawing.Point]::new(23,27)
$InteractiveCheck.AutoSize = $true
$InteractiveCheck.Checked = $true
# Even visual spacing: equal left / between / right gaps based on each checkbox's actual text width.
$OperationGap = 24
$OperationTotal = $ScanOnlyCheck.PreferredSize.Width + $InteractiveCheck.PreferredSize.Width
$OperationFree = [int]$OperationGroup.ClientSize.Width - $OperationTotal
$OperationGap = [int][math]::Max(1,[math]::Floor($OperationFree / 3))
$InteractiveCheck.Location = [System.Drawing.Point]::new($OperationGap,27)
$ScanOnlyCheck.Location = [System.Drawing.Point]::new($OperationGap * 2 + $InteractiveCheck.PreferredSize.Width,27)
$OperationChanged = {
    if ($this -eq $ScanOnlyCheck -and $ScanOnlyCheck.Checked) { $InteractiveCheck.Checked = $false }
    elseif ($this -eq $InteractiveCheck -and $InteractiveCheck.Checked) { $ScanOnlyCheck.Checked = $false }
    elseif (-not $ScanOnlyCheck.Checked -and -not $InteractiveCheck.Checked) { $InteractiveCheck.Checked = $true }
    $script:ScanOnlyMode = [bool]$ScanOnlyCheck.Checked
}
$ScanOnlyCheck.Add_CheckedChanged($OperationChanged)
$InteractiveCheck.Add_CheckedChanged($OperationChanged)
$OperationGroup.Controls.Add($ScanOnlyCheck)
$OperationGroup.Controls.Add($InteractiveCheck)
$Form.Controls.Add($OperationGroup)

$ModeHint = New-Object System.Windows.Forms.Label
$ModeHint.Text = "System + Interactive is the normal RCCU workflow. Root + Scan Only is unattended collection-wide discovery."
$ModeHint.Location = [System.Drawing.Point]::new(665,91)
$ModeHint.Size = [System.Drawing.Size]::new(240,58)
$ModeHint.Font = [System.Drawing.Font]::new("Segoe UI",8,[System.Drawing.FontStyle]::Italic)
$ModeHint.AutoEllipsis = $true
$ModeHint.Visible = $false
$Form.Controls.Add($ModeHint)

$StagePanel = New-Object System.Windows.Forms.Panel
$StagePanel.Location = [System.Drawing.Point]::new(11,158)
$StagePanel.Size = [System.Drawing.Size]::new(895,681)
$StagePanel.AutoScroll = $false
$StagePanel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right

# Keep the stage geometry unchanged while moving only the scrollbar viewport
# down by 7 px. Stage content is compensated upward by 2 px, so Stage 1
# through Stage 9 retain their exact absolute positions.
$StageScrollPanel = New-Object System.Windows.Forms.Panel
$StageScrollPanel.Location = [System.Drawing.Point]::new(0,11)
$StageScrollPanel.Size = [System.Drawing.Size]::new(895,678)
$StageScrollPanel.AutoScroll = $true
$StageScrollPanel.HorizontalScroll.Enabled = $true
$StageScrollPanel.HorizontalScroll.Visible = $true
$StageScrollPanel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
$StagePanel.Controls.Add($StageScrollPanel)
$Form.Controls.Add($StagePanel)

$OutputLabel = New-Object System.Windows.Forms.Label
$OutputLabel.Text = "Current status"
$OutputLabel.Font = [System.Drawing.Font]::new("Segoe UI",12,[System.Drawing.FontStyle]::Bold)
$OutputLabel.Location = [System.Drawing.Point]::new(20,770)
$OutputLabel.Size = [System.Drawing.Size]::new(155,20)
$OutputLabel.AutoSize = $false
$OutputLabel.AutoEllipsis = $false
$OutputLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$OutputLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Bottom
$Form.Controls.Add($OutputLabel)

$StatusLabel = New-Object System.Windows.Forms.Label
$StatusLabel.Text = "Idle"
$StatusLabel.Font = [System.Drawing.Font]::new("Segoe UI",10,[System.Drawing.FontStyle]::Regular)
$StatusLabel.Location = [System.Drawing.Point]::new(20,806)
$StatusLabel.Size = [System.Drawing.Size]::new(875,50)
$StatusLabel.AutoEllipsis = $true
$StatusLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor (([System.Windows.Forms.AnchorStyles]::Right -bor [System.Windows.Forms.AnchorStyles]::Bottom))
$Form.Controls.Add($StatusLabel)
$script:StatusLabel = $StatusLabel

# Compact CD-player-style transport controls.  These live beneath Browse so
# the former bottom control strip can be reclaimed by the stage area.
$StartButton = New-Object System.Windows.Forms.Button
$StartButton.Text = "▶"
$StartButton.Font = [System.Drawing.Font]::new("Segoe UI Symbol",11,[System.Drawing.FontStyle]::Bold)
$StartButton.Size = [System.Drawing.Size]::new(60,34)
$StartButton.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$StartButton.ForeColor = [System.Drawing.Color]::Green
$StartButton.Location = [System.Drawing.Point]::new(675,107)
$StartButton.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left
$StartButton.TabStop = $true
$StartButton.AccessibleName = "Start"
$StartButton.AccessibleDescription = "Start RCCU processing"
$Form.Controls.Add($StartButton)

$PauseButton = New-Object System.Windows.Forms.Button
$PauseButton.Text = "Ⅱ"
$PauseButton.Font = [System.Drawing.Font]::new("Segoe UI Symbol",10,[System.Drawing.FontStyle]::Bold)
$PauseButton.Size = [System.Drawing.Size]::new(60,34)
$PauseButton.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$PauseButton.ForeColor = [System.Drawing.Color]::DarkOrange
$PauseButton.Enabled = $false
$PauseButton.Location = [System.Drawing.Point]::new(741,107)
$PauseButton.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left
$PauseButton.AccessibleName = "Pause"
$PauseButton.AccessibleDescription = "Pause or resume RCCU processing"
$Form.Controls.Add($PauseButton)

$StopButton = New-Object System.Windows.Forms.Button
$StopButton.Text = "■"
$StopButton.Font = [System.Drawing.Font]::new("Segoe UI Symbol",10,[System.Drawing.FontStyle]::Bold)
$StopButton.Size = [System.Drawing.Size]::new(60,34)
$StopButton.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
$StopButton.ForeColor = [System.Drawing.Color]::Red
$StopButton.Enabled = $false
$StopButton.Location = [System.Drawing.Point]::new(807,107)
$StopButton.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left
$StopButton.AccessibleName = "Stop"
$StopButton.AccessibleDescription = "Stop RCCU processing"
$Form.Controls.Add($StopButton)

# ------------------------------------------------------------
# APPLICATION ICON
# ------------------------------------------------------------
$Form.Icon = $script:RazorIcon

# ------------------------------------------------------------
# SINGLE-WINDOW SPLIT UI - v5.45 MODERN DISPLAY REVISION
# ------------------------------------------------------------
# The utility is deliberately one top-level window.  The existing
# cleanup UI remains on the left and the live output is a child
# control on the right.  There is no second output Form and no window
# ownership/z-order relationship to fight with PowerShell ISE.
$MainSplit = New-Object System.Windows.Forms.SplitContainer
$MainSplit.Dock = [System.Windows.Forms.DockStyle]::Fill
$MainSplit.Orientation = [System.Windows.Forms.Orientation]::Vertical
$MainSplit.SplitterWidth = 6
$MainSplit.IsSplitterFixed = $false
# The proven 1920x1080 RCCU layout is the minimum left-pane footprint.
# Larger displays may give the left pane more room, but the splitter may never
# be dragged left far enough to clip the controls/stages.  Keep the output pane
# usable as well, while letting it consume all remaining width automatically.
# Locked modern-layout baseline: at 1920x1080 the left pane must retain
# enough width for the established control/stage geometry.  Larger displays
# may expand it; the splitter is never allowed to shrink below this baseline.
# Keep this independent of the current monitor width so a later resize cannot
# silently redefine what the proven 1920x1080 layout means.
$script:ProvenBaselineClientWidth = 1920
$script:ProvenBaselineLeftFraction = 0.48
$script:MinimumLeftPaneWidth = [int][math]::Round($script:ProvenBaselineClientWidth * $script:ProvenBaselineLeftFraction)
$script:MinimumOutputPaneWidth = 450
# Do not assign the real minimums yet.  SplitContainer is created at its
# design-time/default width, so applying 922 + 450 px here would be invalid
# before the form has been shown/maximized.  The real minimums are applied
# after SplitterDistance has been seeded from the actual client width.
$MainSplit.Panel1MinSize = 0
$MainSplit.Panel2MinSize = 0
$Form.Controls.Add($MainSplit)
# SplitterDistance is intentionally assigned only after the form has its
# real fullscreen client width.  Never assign a design-time distance here.
$MainSplit.BringToFront()

# Move the complete existing cleanup UI into the left pane without
# rebuilding any of its controls or stage definitions.
$leftControls = @(
    $Title,
    $RootSelector,
    $BrowseRootButton,
    $SetDefaultButton,
    $ScopeGroup,
    $OperationGroup,
    $ModeHint,
    $StagePanel,
    $OutputLabel,
    $StatusLabel,
    $StartButton,
    $StopButton,
    $PauseButton
)
foreach ($control in $leftControls) {
    $Form.Controls.Remove($control)
    $MainSplit.Panel1.Controls.Add($control)
}

$OutputTitle = New-Object System.Windows.Forms.Label
$OutputTitle.Text = "Full live output"
$OutputTitle.Font = [System.Drawing.Font]::new("Segoe UI",11,[System.Drawing.FontStyle]::Bold)
$OutputTitle.Location = [System.Drawing.Point]::new(12,8)
$OutputTitle.Size = [System.Drawing.Size]::new(300,24)
$OutputTitle.AutoSize = $false
$OutputTitle.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$MainSplit.Panel2.Controls.Add($OutputTitle)

$OutputBox = New-Object System.Windows.Forms.RichTextBox
$OutputBox.Location = [System.Drawing.Point]::new(10,44)
$OutputBox.Size = [System.Drawing.Size]::new(580,850)
$OutputBox.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
$OutputBox.ReadOnly = $true
$OutputBox.WordWrap = $false
$OutputBox.ScrollBars = [System.Windows.Forms.RichTextBoxScrollBars]::Both
$OutputBox.Font = [System.Drawing.Font]::new("Consolas",11,[System.Drawing.FontStyle]::Regular,[System.Drawing.GraphicsUnit]::Point)
$OutputBox.ZoomFactor = 1.0
$OutputBox.ContextMenuStrip = $null
$OutputCopyTip = New-Object System.Windows.Forms.ToolTip
$OutputCopyTip.AutoPopDelay = 1800
$OutputCopyTip.InitialDelay = 0
$OutputCopyTip.ReshowDelay = 0
$OutputCopyTip.ShowAlways = $true
$OutputBox.BackColor = if ($script:RccuWindowsDarkMode) { [System.Drawing.Color]::FromArgb(30,30,30) } else { [System.Drawing.SystemColors]::Window }
$OutputBox.ForeColor = if ($script:RccuWindowsDarkMode) { [System.Drawing.Color]::FromArgb(241,241,241) } else { [System.Drawing.SystemColors]::WindowText }
# Cache the output fonts once. Creating Font objects and repeatedly forcing
# RichTextBox selection/layout was a surprisingly expensive part of live output.
$script:RccuOutputFont = $OutputBox.Font
$script:RccuOutputLinkFont = New-Object System.Drawing.Font(
    "Consolas", 11, [System.Drawing.FontStyle]::Underline,
    [System.Drawing.GraphicsUnit]::Point
)
$script:RccuOutputUiCounter = 0
# Right-clicking a detected file link opens a small file-action menu.
# Normal right-clicks elsewhere in the output remain inert; Ctrl+C still works
# normally for selected text.
$script:OutputContextPath = $null
$script:OutputContextSelectedText = $null
$script:OutputContextAction = $null
$script:OutputContextMenu = New-Object System.Windows.Forms.ContextMenuStrip
$script:OutputContextMenu.ShowImageMargin = $false

$copyFileItem = $script:OutputContextMenu.Items.Add("Copy name and location to clipboard")
$openFileItem = $script:OutputContextMenu.Items.Add("Open file")
$openDirItem = $script:OutputContextMenu.Items.Add("Open directory and highlight file")
$copySelectionItem = $script:OutputContextMenu.Items.Add("Copy selected text")

$copyFileItem.Add_Click({
    try {
        $path = [string]$script:OutputContextPath
        if (-not [string]::IsNullOrWhiteSpace($path)) {
            $fileName = [System.IO.Path]::GetFileName($path)
            $fullPath = [System.IO.Path]::GetFullPath($path)
            [System.Windows.Forms.Clipboard]::SetText(("Name: {0}`r`nLocation: {1}" -f $fileName,$fullPath))
            if ($null -ne $script:StatusLabel) { $script:StatusLabel.Text = "Copied file name and location to clipboard." }
        }
    }
    catch {
        if ($null -ne $script:StatusLabel) { $script:StatusLabel.Text = "Could not copy file information: $($_.Exception.Message)" }
    }
    finally { $script:OutputContextMenu.Hide() }
})

$openFileItem.Add_Click({
    try {
        $path = [string]$script:OutputContextPath
        if (-not [string]::IsNullOrWhiteSpace($path)) { Open-OutputFilePath $path }
    }
    catch {}
    finally { $script:OutputContextMenu.Hide() }
})

$openDirItem.Add_Click({
    try {
        $path = [string]$script:OutputContextPath
        if (-not [string]::IsNullOrWhiteSpace($path)) { Open-PathInExplorerHighlight $path }
    }
    catch {}
    finally { $script:OutputContextMenu.Hide() }
})

$copySelectionItem.Add_Click({
    try {
        $selected = [string]$script:OutputContextSelectedText
        if (-not [string]::IsNullOrEmpty($selected)) {
            [System.Windows.Forms.Clipboard]::SetText($selected)
            if ($null -ne $script:StatusLabel) { $script:StatusLabel.Text = "Copied selected text to clipboard." }
        }
    }
    catch {
        if ($null -ne $script:StatusLabel) { $script:StatusLabel.Text = "Could not copy selected text: $($_.Exception.Message)" }
    }
    finally { $script:OutputContextMenu.Hide() }
})

$OutputBox.Add_MouseUp({
    param($sender,$e)

    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Right) {
        try {
            $script:OutputContextPath = $null
            $script:OutputContextSelectedText = [string]$sender.SelectedText

            $charIndex = $sender.GetCharIndexFromPosition($e.Location)
            $link = Get-OutputLinkAtPosition $charIndex

            if ($null -ne $link) {
                $script:OutputContextPath = [string]$link.Path
                $script:OutputContextSelectedText = $null
                $copyFileItem.Visible = $true
                $openFileItem.Visible = $true
                $openDirItem.Visible = $true
                $copySelectionItem.Visible = $false
                $script:OutputContextMenu.Show($sender,$e.Location)
            }
            elseif (-not [string]::IsNullOrEmpty($script:OutputContextSelectedText)) {
                $copyFileItem.Visible = $false
                $openFileItem.Visible = $false
                $openDirItem.Visible = $false
                $copySelectionItem.Visible = $true
                $script:OutputContextMenu.Show($sender,$e.Location)
            }
        }
        catch {
        }
        return
    }

    if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) {
        try {
            $charIndex = $sender.GetCharIndexFromPosition($e.Location)
            $link = Get-OutputLinkAtPosition $charIndex
            if ($null -ne $link) {
                Open-OutputFilePath $link.Path
            }
        }
        catch {
        }
    }
})

$OutputBox.Add_MouseMove({
    param($sender,$e)

    try {
        $charIndex = $sender.GetCharIndexFromPosition($e.Location)
        $link = Get-OutputLinkAtPosition $charIndex
        if ($null -ne $link) {
            $sender.Cursor = [System.Windows.Forms.Cursors]::Hand
        }
        else {
            $sender.Cursor = [System.Windows.Forms.Cursors]::IBeam
        }
    }
    catch {
        $sender.Cursor = [System.Windows.Forms.Cursors]::IBeam
    }
})
$MainSplit.Panel2.Controls.Add($OutputBox)

# Keep RichTextBox text at one fixed size. Ctrl+mouse-wheel must not zoom it.
$OutputBox.Add_MouseWheel({
    if ([System.Windows.Forms.Control]::ModifierKeys -band [System.Windows.Forms.Keys]::Control) {
        $OutputBox.ZoomFactor = 1.0
        $OutputBox.Font = [System.Drawing.Font]::new("Consolas",11,[System.Drawing.FontStyle]::Regular,[System.Drawing.GraphicsUnit]::Point)
    }
})

$OutputHint = New-Object System.Windows.Forms.Label
$OutputHint.Text = "Everything displayed here is also saved to 000-Output.txt"
$OutputHint.Location = [System.Drawing.Point]::new(12,895)
$OutputHint.Size = [System.Drawing.Size]::new(580,25)
$OutputHint.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Bottom
$MainSplit.Panel2.Controls.Add($OutputHint)

$Stages = @{}
$StageSkipRequested = @{}
$StageY = 1

function Add-Stage {
    param(
        [int]$Number,
        [string]$Name
    )

    $panel = New-Object System.Windows.Forms.Panel
    $panel.Location = [System.Drawing.Point]::new(5,$script:StageY)
    $panel.Size = [System.Drawing.Size]::new(850,100)
    $panel.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle

    $label = New-Object System.Windows.Forms.Label
    $label.Text = "Stage $Number - $Name"
    $label.Font = [System.Drawing.Font]::new("Segoe UI",10,[System.Drawing.FontStyle]::Bold)
    $runCheck = New-Object System.Windows.Forms.CheckBox
    $runCheck.Text = ""
    $runCheck.Font = [System.Drawing.Font]::new("Segoe UI",9,[System.Drawing.FontStyle]::Regular)
    $runCheck.Location = [System.Drawing.Point]::new(8,6)
    $runCheck.Size = [System.Drawing.Size]::new(22,28)
    $runCheck.Checked = $true
    $panel.Controls.Add($runCheck)

    $label.Location = [System.Drawing.Point]::new(38,6)
    $label.Size = [System.Drawing.Size]::new(590,30)
    $label.AutoSize = $false
    $label.AutoEllipsis = $false
    $label.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $panel.Controls.Add($label)

    $percent = New-Object System.Windows.Forms.Label
    $percent.Text = "0%"
    $percent.Location = [System.Drawing.Point]::new(780,6)
    $percent.Size = [System.Drawing.Size]::new(70,30)
    $percent.TextAlign = [System.Drawing.ContentAlignment]::MiddleRight
    $panel.Controls.Add($percent)

    $skip = New-Object System.Windows.Forms.Button
    $skip.Text = "SKIP"
    $skip.Font = [System.Drawing.Font]::new("Segoe UI",10,[System.Drawing.FontStyle]::Regular)
    $skip.Location = [System.Drawing.Point]::new(740,37)
    $skip.Size = [System.Drawing.Size]::new(105,30)

    $skip.Tag = $Number

    $skip.Add_Click({
        $stageNumber = [int]$this.Tag
        $script:StageSkipRequested[$stageNumber] = $true
        $this.Enabled = $false
        $script:StatusLabel.Text = "Skip requested for Stage $stageNumber."
        [System.Windows.Forms.Application]::DoEvents()
    })

    $panel.Controls.Add($skip)

    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.Location = [System.Drawing.Point]::new(10,37)
    $bar.Size = [System.Drawing.Size]::new(720,20)
    $bar.Minimum = 0
    $bar.Maximum = 100
    $bar.Value = 0
    $panel.Controls.Add($bar)

    $info = New-Object System.Windows.Forms.Label
    $info.Text = "Waiting..."
    $info.Location = [System.Drawing.Point]::new(10,69)
    $info.Size = [System.Drawing.Size]::new(815,20)
    $info.AutoEllipsis = $true
    $panel.Controls.Add($info)

    $script:StageScrollPanel.Controls.Add($panel)

    $script:Stages[$Number] = @{
        Panel = $panel
        Label = $label
        Run = $runCheck
        Percent = $percent
        Bar = $bar
        Info = $info
        Skip = $skip
    }

    $script:StageSkipRequested[$Number] = $false
    $script:StageY += 100
}

Add-Stage 1 "File & Folder Permissions"
Add-Stage 2 "Duplicate ROM Review"
Add-Stage 3 "ROM Compression"
Add-Stage 4 "Media Location & Placement Review"
Add-Stage 5 "Duplicate Media Scanner"
Add-Stage 6 "Empty / Uniform Image Scan"
Add-Stage 7 "Black-Bar Image Review"
Add-Stage 8 "PNG Image Conversion"
Add-Stage 9 "Video Normalization"
Add-Stage 10 "Stale XML Audit"
Add-Stage 11 "Media Audit"
Add-Stage 12 "XML Repair"
Add-Stage 13 "Final Verification & Promotion"

# Manual mode: permission repair and video normalization are opt-in.
# Automatic mode from the first window enables both automatically.
if (-not $script:AutomaticYesAll) {
    $script:Stages[1].Run.Checked = $false
    $script:Stages[9].Run.Checked = $false
    $script:Stages[3].Run.Checked = $false
}

# Restore saved options after built-in first-run defaults are assigned.
$script:LoadingRccuSettings = $true
try {
    if ($script:RccuSettings.ContainsKey('ScanScope')) {
        if ([string]$script:RccuSettings['ScanScope'] -eq 'Root') { $RootScopeCheck.Checked = $true; $SystemScopeCheck.Checked = $false }
        else { $SystemScopeCheck.Checked = $true; $RootScopeCheck.Checked = $false }
    }
    if ($script:RccuSettings.ContainsKey('Operation')) {
        if ([string]$script:RccuSettings['Operation'] -eq 'ScanOnly') { $ScanOnlyCheck.Checked = $true; $InteractiveCheck.Checked = $false }
        else { $InteractiveCheck.Checked = $true; $ScanOnlyCheck.Checked = $false }
    }
    foreach ($n in 1..13) {
        $key = "Stage$n"
        if ($script:RccuSettings.ContainsKey($key)) {
            $script:Stages[$n].Run.Checked = ([string]$script:RccuSettings[$key] -match '^(?i:true|1|yes)$')
        }
    }
} finally { $script:LoadingRccuSettings = $false }

function Save-RccuUiSettings {
    param([switch]$SetDefaultPath)
    if ($script:LoadingRccuSettings) { return }
    try {
        $settings = Read-RccuIni -Path $script:RccuIniPath
        if ($SetDefaultPath) {
            $candidate = $RootSelector.Text.Trim()
            if ([string]::IsNullOrWhiteSpace($candidate) -or -not (Test-Path -LiteralPath $candidate -PathType Container)) {
                [System.Windows.Forms.MessageBox]::Show($Form, "Select an existing directory before setting the default path.", "RCCU - Invalid Default Path", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
                return
            }
            $settings['DefaultPath'] = [System.IO.Path]::GetFullPath($candidate)
        }
        $settings['ScanScope'] = if ($RootScopeCheck.Checked) { 'Root' } else { 'System' }
        $settings['Operation'] = if ($ScanOnlyCheck.Checked) { 'ScanOnly' } else { 'Interactive' }
        $settings['StageOrderVersion'] = '3'
        foreach ($n in 1..13) { $settings["Stage$n"] = [string][bool]$script:Stages[$n].Run.Checked }
        Write-RccuIni -Path $script:RccuIniPath -Values $settings
        $script:RccuSettings = $settings
        if ($SetDefaultPath) { $StatusLabel.Text = "Default directory and current options saved to RCCU.ini." }
    } catch {
        Write-Host "WARNING: Could not save RCCU settings to '$($script:RccuIniPath)': $($_.Exception.Message)"
        if ($SetDefaultPath) {
            [System.Windows.Forms.MessageBox]::Show($Form, "Could not save settings:`r`n$($_.Exception.Message)", "RCCU - Settings Error", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
        }
    }
}

# Save option selections only at deliberate checkpoints, not on every checkbox
# toggle. This keeps the WinForms UI responsive when the user changes many stages.
# The selected options become the next launch defaults when Play is clicked.
$SetDefaultButton.Add_Click({ Save-RccuUiSettings -SetDefaultPath })

function Wait-IfPaused {
    while ($script:MaintenanceRunning -and $script:Paused -and -not $script:StopRequested) {
        $StatusLabel.Text = "Paused."
        [System.Windows.Forms.Application]::DoEvents()
        [System.Threading.Thread]::Sleep(100)
    }
}

function Update-Stage {
    param(
        [int]$Number,
        [int]$Percent,
        [string]$Info
    )

    if ($Percent -lt 0) {
        $Percent = 0
    }

    if ($Percent -gt 100) {
        $Percent = 100
    }

    $s = $script:Stages[$Number]

    $s.Bar.Value = $Percent
    $s.Percent.Text = "$Percent%"
    $s.Info.Text = $Info

    if (
        $script:StageSkipRequested.ContainsKey($Number) -and
        $script:StageSkipRequested[$Number]
    ) {
        $baseName = $s.Label.Text -replace " - RUNNING$",""
        $baseName = $baseName -replace " - COMPLETE$",""
        $baseName = $baseName -replace " - SKIPPED$",""
        $s.Label.Text = "$baseName - SKIPPED"
        $s.Skip.Enabled = $false
    }
    elseif ($Percent -lt 100) {
        $baseName = $s.Label.Text -replace " - RUNNING$",""
        $baseName = $baseName -replace " - COMPLETE$",""
        $baseName = $baseName -replace " - SKIPPED$",""
        $s.Label.Text = "$baseName - RUNNING"
    }
    else {
        $baseName = $s.Label.Text -replace " - RUNNING$",""
        $baseName = $baseName -replace " - COMPLETE$",""
        $baseName = $baseName -replace " - SKIPPED$",""
        $s.Label.Text = "$baseName - COMPLETE"
        $s.Skip.Enabled = $false
    }

    $script:StatusLabel.Text = $Info

    [System.Windows.Forms.Application]::DoEvents()
    Wait-IfPaused
}

function Set-StageSkipped {
    param(
        [int]$Number,
        [string]$Info
    )

    $s = $script:Stages[$Number]

    $s.Skip.Enabled = $false
    $s.Percent.Text = "SKIP"
    $s.Info.Text = $Info

    $baseName = $s.Label.Text -replace " - RUNNING$",""
    $baseName = $baseName -replace " - COMPLETE$",""
    $baseName = $baseName -replace " - SKIPPED$",""

    $s.Label.Text = "$baseName - SKIPPED"

    $script:StatusLabel.Text = $Info

    [System.Windows.Forms.Application]::DoEvents()
}

# ============================================================
# GENERAL HELPERS
# ============================================================

Add-Type -AssemblyName Microsoft.VisualBasic

# Recycle strategy is determined once per processing root/drive instead of
# probing Windows Recycle Bin for every single deleted file.  A failed Windows
# Recycle Bin attempt permanently switches the current drive to the safe RCCU
# recovery bin for the remainder of the run.
$script:RecycleMode = 'Uninitialized'       # WINDOWS or RCCU
$script:RecycleRoot = $null
$script:RecycleDriveRoot = $null
$script:RecycleError = $null
$script:RecycleCreatedDirectories = @{}
$script:RecycleLogWriter = $null

function Initialize-RecycleStrategy {
    param([Parameter(Mandatory=$true)][string]$RootPath)

    $fullRoot = [System.IO.Path]::GetFullPath($RootPath)
    $driveRoot = [System.IO.Path]::GetPathRoot($fullRoot)
    if ([string]::IsNullOrWhiteSpace($driveRoot)) {
        throw "Could not determine drive root for cleanup root: $fullRoot"
    }

    $driveInfo = [System.IO.DriveInfo]::new($driveRoot)
    $script:RecycleDriveRoot = $driveRoot
    $script:RecycleRoot = Join-Path $driveRoot 'RCCU_RecycleBin'
    $script:RecycleError = $null
    $script:RecycleCreatedDirectories = @{}

    if ($driveInfo.DriveType -eq [System.IO.DriveType]::Removable) {
        # Never use Windows Recycle Bin on removable/SD media.  It can appear
        # to accept a recycle request while still permanently deleting files.
        $script:RecycleMode = 'RCCU'
        $script:RecycleError = 'Removable volume; RCCU recovery bin selected at startup.'
    }
    else {
        # Fixed/network/etc. drives start with the normal Windows Recycle Bin.
        # If the first real recycle operation fails, Move-FileToRecycleBin
        # switches the cached mode to RCCU so every later file avoids the same
        # failed Windows check.
        $script:RecycleMode = 'WINDOWS'
    }

    Write-Host "Recycle strategy initialized: $($script:RecycleMode)"
    Write-Host "Recycle/recovery root: $($script:RecycleRoot)"
}

# Fast recovery-bin path: removable media never uses the Windows Shell
# recycle operation. Files are moved directly within the same volume while
# preserving their complete relative path.
# Aggregate timings for the RCCU recovery-bin path. These are deliberately
# collected in memory so diagnostics do not add one log write per file.
$script:RecycleTiming = [ordered]@{ MoveMs = 0.0; ManifestMs = 0.0; FileCount = 0; MaxMoveMs = 0.0; MaxManifestMs = 0.0 }

function Move-FileToRecycleBin {
    param([Parameter(Mandatory=$true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "File not found for recycle operation: $Path"
    }

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $root = [System.IO.Path]::GetPathRoot($fullPath)

    # The strategy is initialized when each processing root starts.  This is a
    # safety fallback for any unusual call made before that initialization.
    if ($script:RecycleMode -eq 'Uninitialized' -or
        $script:RecycleDriveRoot -ne $root) {
        Initialize-RecycleStrategy -RootPath $fullPath
    }

    if ($script:RecycleMode -eq 'WINDOWS') {
        try {
            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile(
                $fullPath,
                [Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs,
                [Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin
            )
            return
        }
        catch {
            # Cache the failure.  Do not make every subsequent deletion pay
            # the cost of another Windows Recycle Bin attempt.
            $script:RecycleError = $_.Exception.Message
            $script:RecycleMode = 'RCCU'
            Write-Host "Windows Recycle Bin unavailable on $root; switching to RCCU recovery bin for the rest of this drive."
        }
    }

    try {
        if ([string]::IsNullOrWhiteSpace($script:RecycleRoot)) {
            throw "RCCU recovery root is not initialized."
        }

        # RCCU's fallback bin lives on the same drive, so moving the file is
        # reversible and preserves the complete original relative path.
        $fallbackRoot = $script:RecycleRoot
        $relative = $fullPath.Substring($root.Length).TrimStart('\')
        $destination = Join-Path $fallbackRoot $relative
        $destinationDir = Split-Path -Parent $destination

        # Directory.CreateDirectory is substantially cheaper than invoking the
        # PowerShell provider for every abandoned file. Cache directories we
        # have already created so large media cleanups do not repeatedly touch
        # the filesystem just to verify the same destination exists.
        if (-not $script:RecycleCreatedDirectories.ContainsKey($destinationDir)) {
            if (-not [System.IO.Directory]::Exists($destinationDir)) {
                [System.IO.Directory]::CreateDirectory($destinationDir) | Out-Null
            }
            $script:RecycleCreatedDirectories[$destinationDir] = $true
        }

        if ([System.IO.File]::Exists($destination)) {
            $base = [System.IO.Path]::GetFileNameWithoutExtension($destination)
            $ext  = [System.IO.Path]::GetExtension($destination)
            $n = 1
            do {
                $candidate = Join-Path $destinationDir ("{0} (RCCU {1}){2}" -f $base,$n,$ext)
                $n++
            } while ([System.IO.File]::Exists($candidate))
            $destination = $candidate
        }

        # Same-volume move: use .NET directly instead of the PowerShell
        # provider. This avoids a large amount of provider overhead when RCCU
        # is recycling hundreds/thousands of abandoned media files.
        $moveTimer = [System.Diagnostics.Stopwatch]::StartNew()
        [System.IO.File]::Move($fullPath, $destination)
        $moveTimer.Stop()
        $moveMs = $moveTimer.Elapsed.TotalMilliseconds
        $script:RecycleTiming.MoveMs += $moveMs
        $script:RecycleTiming.FileCount++
        if ($moveMs -gt $script:RecycleTiming.MaxMoveMs) { $script:RecycleTiming.MaxMoveMs = $moveMs }

        # Keep the recovery log, but append with .NET rather than invoking the
        # Add-Content cmdlet for every file. The log is intentionally opened
        # only for this write so the file remains immediately readable/recoverable.
        $manifest = Join-Path $fallbackRoot 'RCCU_RecycleBin_Log.txt'
        $logLine = "{0} | ORIGINAL={1} | STORED={2} | WINDOWS_RECYCLE_BIN_ERROR={3}" -f `
            (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $fullPath, $destination, $script:RecycleError
        $manifestTimer = [System.Diagnostics.Stopwatch]::StartNew()
        [System.IO.File]::AppendAllText($manifest, $logLine + [Environment]::NewLine)
        $manifestTimer.Stop()
        $manifestMs = $manifestTimer.Elapsed.TotalMilliseconds
        $script:RecycleTiming.ManifestMs += $manifestMs
        if ($manifestMs -gt $script:RecycleTiming.MaxManifestMs) { $script:RecycleTiming.MaxManifestMs = $manifestMs }

        # Only announce the switch once; individual deletions stay quiet.
        if ($script:RecycleError -and $script:RecycleError -ne 'Removable volume; RCCU recovery bin selected at startup.') {
            # The switch message was already printed above.
        }
    }
    catch {
        throw "RCCU could not safely recover the file. Original Windows Recycle Bin error: $script:RecycleError | Recovery error: $($_.Exception.Message)"
    }
}

function Move-DirectoryToRecycleBin {
    param([Parameter(Mandatory=$true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        throw "Directory not found for recycle operation: $Path"
    }

    $fullPath = [System.IO.Path]::GetFullPath($Path).TrimEnd('\')
    $root = [System.IO.Path]::GetPathRoot($fullPath)

    if ($script:RecycleMode -eq 'Uninitialized' -or
        $script:RecycleDriveRoot -ne $root) {
        Initialize-RecycleStrategy -RootPath $fullPath
    }

    if ($script:RecycleMode -eq 'WINDOWS') {
        try {
            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory(
                $fullPath,
                [Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs,
                [Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin
            )
            return
        }
        catch {
            $script:RecycleError = $_.Exception.Message
            $script:RecycleMode = 'RCCU'
            Write-Host "Windows Recycle Bin unavailable on $root; switching to RCCU recovery bin for the rest of this drive."
        }
    }

    try {
        if ([string]::IsNullOrWhiteSpace($script:RecycleRoot)) {
            throw "RCCU recovery root is not initialized."
        }

        $fallbackRoot = $script:RecycleRoot
        $relative = $fullPath.Substring($root.Length).TrimStart('\')
        $destination = Join-Path $fallbackRoot $relative
        $destinationParent = Split-Path -Parent $destination

        if (-not [System.IO.Directory]::Exists($destinationParent)) {
            [System.IO.Directory]::CreateDirectory($destinationParent) | Out-Null
        }

        if ([System.IO.Directory]::Exists($destination)) {
            $base = [System.IO.Path]::GetFileName($destination)
            $parent = [System.IO.Path]::GetDirectoryName($destination)
            $n = 1
            do {
                $candidate = Join-Path $parent ("{0} (RCCU {1})" -f $base,$n)
                $n++
            } while ([System.IO.Directory]::Exists($candidate) -or [System.IO.File]::Exists($candidate))
            $destination = $candidate
        }

        [System.IO.Directory]::Move($fullPath, $destination)

        $manifest = Join-Path $fallbackRoot 'RCCU_RecycleBin_Log.txt'
        $logLine = "{0} | ORIGINAL={1} | STORED={2} | TYPE=EMPTY_DIRECTORY | WINDOWS_RECYCLE_BIN_ERROR={3}" -f `
            (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $fullPath, $destination, $script:RecycleError
        [System.IO.File]::AppendAllText($manifest, $logLine + [Environment]::NewLine)
    }
    catch {
        throw "RCCU could not safely recover the empty directory. Original Windows Recycle Bin error: $script:RecycleError | Recovery error: $($_.Exception.Message)"
    }
}

function Get-RccuCurrentUserName {
    try { return [System.Security.Principal.WindowsIdentity]::GetCurrent().Name }
    catch { throw "Could not determine the current Windows user: $($_.Exception.Message)" }
}

function Test-RccuUserModifyAccess {
    param([string]$Path,[string]$UserName)
    try {
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        $userSid = ([System.Security.Principal.NTAccount]$UserName).Translate([System.Security.Principal.SecurityIdentifier])
        $allowModify = $false
        $denyModify = $false
        foreach ($rule in $acl.Access) {
            try { $ruleSid = $rule.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]) } catch { continue }
            if ($ruleSid.Value -ne $userSid.Value) { continue }
            $rights = [System.Security.AccessControl.FileSystemRights]$rule.FileSystemRights
            if (($rights -band [System.Security.AccessControl.FileSystemRights]::Modify) -ne 0 -or
                ($rights -band [System.Security.AccessControl.FileSystemRights]::FullControl) -ne 0) {
                if ($rule.AccessControlType -eq [System.Security.AccessControl.AccessControlType]::Deny) { $denyModify = $true }
                elseif ($rule.AccessControlType -eq [System.Security.AccessControl.AccessControlType]::Allow) { $allowModify = $true }
            }
        }
        $ownerMatches = $false
        try {
            $ownerSid = ([System.Security.Principal.NTAccount]$acl.Owner).Translate([System.Security.Principal.SecurityIdentifier])
            $ownerMatches = ($ownerSid.Value -eq $userSid.Value)
        } catch { $ownerMatches = ($acl.Owner -ieq $UserName) }
        return [pscustomobject]@{ Path=$Path; OwnerMatches=$ownerMatches; ModifyAllow=$allowModify; ModifyDeny=$denyModify; Sufficient=($ownerMatches -and $allowModify -and -not $denyModify) }
    }
    catch {
        return [pscustomobject]@{ Path=$Path; OwnerMatches=$false; ModifyAllow=$false; ModifyDeny=$false; Sufficient=$false; Error=$_.Exception.Message }
    }
}

function Get-RccuPermissionItems {
    $items = New-Object System.Collections.ArrayList
    [void]$items.Add([System.IO.Path]::GetFullPath($Root))
    foreach ($dir in @(Get-ChildItem -LiteralPath $Root -Directory -Recurse -Force -ErrorAction SilentlyContinue |
        Where-Object { -not (Test-IsRccuRecoveryPath $_.FullName) })) {
        [void]$items.Add([System.IO.Path]::GetFullPath($dir.FullName))
    }
    foreach ($file in @(Get-ChildItem -LiteralPath $Root -File -Recurse -Force -ErrorAction SilentlyContinue |
        Where-Object { -not (Test-IsRccuRecoveryPath $_.FullName) })) {
        [void]$items.Add([System.IO.Path]::GetFullPath($file.FullName))
    }
    return @($items)
}

function Invoke-FileFolderPermissions {
    $previousChoice = Invoke-RccuStagePreviousDecision 1
    $PermissionsLog = Join-Path $Root '000-Stage_1_Permissions.txt'
    Set-Content -LiteralPath $PermissionsLog -Value "RCCU Stage 1 - File & Folder Permissions - $(Get-Date)`r`nSystem: $Root`r`n" -ErrorAction SilentlyContinue
    if ($previousChoice -eq 'YES') {
        Add-Content -LiteralPath $PermissionsLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | PREVIOUS RESULTS IMPORT REQUESTED | Previous permission report acknowledged; current permission state will still be checked for safety."
    }
    if ($script:ScanOnlyMode) {
        Update-Stage 1 100 "Scan Only: permissions were not changed."
        Add-Content -LiteralPath $OutputLog -Value "SCAN ONLY: Stage 1 permission repair was not performed."
        Add-Content -LiteralPath $PermissionsLog -Value 'RESULT: SCAN ONLY | Permission changes were not attempted.'
        return $true
    }
    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 1 - FILE & FOLDER PERMISSIONS"
    Write-Host "============================================================"
    $currentUser = Get-RccuCurrentUserName
    Write-Host "Current Windows user: $currentUser"
    Write-Host "Checking ownership and Modify access recursively under: $Root"
    $items = @(Get-RccuPermissionItems)
    $total = $items.Count
    $bad = New-Object System.Collections.ArrayList
    $checked = 0
    foreach ($item in $items) {
        if ($script:StopRequested) { return $false }
        Wait-IfPaused
        $result = Test-RccuUserModifyAccess -Path $item -UserName $currentUser
        if (-not $result.Sufficient) { [void]$bad.Add($result) }
        $checked++
        Update-Stage 1 ([int](($checked / [double][math]::Max(1,$total)) * 100)) "Checking permissions $checked of $total"
    }
    if ($bad.Count -eq 0) {
        Add-Content -LiteralPath $PermissionsLog -Value "RCCU Stage 1 - File & Folder Permissions - $(Get-Date)" -ErrorAction SilentlyContinue
        Add-Content -LiteralPath $PermissionsLog -Value "System: $Root" -ErrorAction SilentlyContinue
        Add-Content -LiteralPath $PermissionsLog -Value "User: $currentUser" -ErrorAction SilentlyContinue
        Add-Content -LiteralPath $PermissionsLog -Value "RESULT: OK | Items checked=$total" -ErrorAction SilentlyContinue
        Update-Stage 1 100 "Permissions OK. $total items checked for $currentUser."
        Write-Host "Permissions already meet the required ownership/Modify check for $currentUser."
        Write-RccuStageSidecar 1 ([pscustomobject]@{Stage=1;Version=$script:RccuVersion;Root=$Root;Status='Clean';Checked=$total;User=$currentUser;Items=@()})
        return $true
    }
    Write-Host "Permission problems found: $($bad.Count) of $total items."
    $answer = [System.Windows.Forms.DialogResult]::Yes
    if (-not $script:AutomaticYesAll) {
        $answer = [System.Windows.Forms.MessageBox]::Show($Form,
            "RCCU found $($bad.Count) permission problem(s).`r`n`r`nCurrent user: $currentUser`r`n`r`nRepair ownership and grant Modify access recursively?",
            "Repair File & Folder Permissions",
            [System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Warning)
    }
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) {
        Update-Stage 1 100 "Permission repair declined. Stage 2 will not be allowed to start."
        Add-Content -LiteralPath $PermissionsLog -Value "RESULT: INCOMPLETE | Repair declined."
        return $false
    }
    Update-Stage 1 0 "Repairing ownership and Modify access..."
    $ownerOutput = & icacls.exe $Root /setowner $currentUser /T /C 2>&1
    $ownerExit = $LASTEXITCODE
    $ownerOutput | ForEach-Object { Write-Host $_ }
    $grantSpec = "$($currentUser):(OI)(CI)M"
    $grantOutput = & icacls.exe $Root /grant $grantSpec /T /C 2>&1
    $grantExit = $LASTEXITCODE
    $grantOutput | ForEach-Object { Write-Host $_ }
    Write-Host "icacls owner exit code: $ownerExit; Modify grant exit code: $grantExit"

    $remaining = 0
    $checked = 0
    foreach ($item in $items) {
        if ($script:StopRequested) { return $false }
        Wait-IfPaused
        if (-not (Test-RccuUserModifyAccess -Path $item -UserName $currentUser).Sufficient) { $remaining++ }
        $checked++
        Update-Stage 1 ([int](($checked / [double][math]::Max(1,$total)) * 100)) "Verifying repaired permissions $checked of $total"
    }
    if ($remaining -gt 0) {
        Update-Stage 1 100 "FAILED. $remaining item(s) still do not meet the required ownership/Modify check."
        Write-Host "PERMISSION CHECK FAILED: $remaining item(s) remain."
        Add-Content -LiteralPath $PermissionsLog -Value "RESULT: FAILED | Items remaining=$remaining"
        return $false
    }
    Add-Content -LiteralPath $PermissionsLog -Value "RCCU Stage 1 - File & Folder Permissions - $(Get-Date)" -ErrorAction SilentlyContinue
    Add-Content -LiteralPath $PermissionsLog -Value "System: $Root" -ErrorAction SilentlyContinue
    Add-Content -LiteralPath $PermissionsLog -Value "User: $currentUser" -ErrorAction SilentlyContinue
    Add-Content -LiteralPath $PermissionsLog -Value "RESULT: REPAIRED AND VERIFIED | Items checked=$total" -ErrorAction SilentlyContinue
    Update-Stage 1 100 "Permissions repaired and verified for $currentUser. $total items checked."
    Write-Host "Permission repair complete and verified for $currentUser. $total items checked."
    Write-RccuStageSidecar 1 ([pscustomobject]@{Stage=1;Version=$script:RccuVersion;Root=$Root;Status='Repaired';Checked=$total;User=$currentUser;Items=@($bad | ForEach-Object { [pscustomobject]@{Path=$_.Path;OwnerMatches=$_.OwnerMatches;ModifyAllow=$_.ModifyAllow;ModifyDeny=$_.ModifyDeny;Sufficient=$_.Sufficient} })})
    return $true
}

function Test-RccuPermissionsPrerequisite {
    $currentUser = Get-RccuCurrentUserName
    foreach ($item in @(Get-RccuPermissionItems)) {
        if (-not (Test-RccuUserModifyAccess -Path $item -UserName $currentUser).Sufficient) { return $false }
    }
    return $true
}

function Get-RccuCompressionInventoryFingerprint {
    param([Parameter(Mandatory=$true)][string]$SystemRoot)
    try {
        $excludedDirs = @('media','images','image','video','videos','marquee','marquees','screenshot','screenshots','manual','manuals','cover','covers','title','titles','miximage','miximages','wheel','wheels','fanart','thumbnail','thumbnails','snap','snaps','titlescreen','titlescreens','boxart','boxarts','3dbox','3dboxes','backcover','backcovers','map','maps','music','sound','sounds','logo','logos','bezel','bezels','overlay','overlays','shader','shaders','cheat','cheats','bios','config','configs','database','databases','theme','themes','cache','downloaded_media','art','artwork','flyer','flyers','cabinet','cabinetart','recycle_bin','recycle bin','lost+found')
        $records = New-Object System.Collections.Generic.List[string]
        foreach ($item in @(Get-ChildItem -LiteralPath $SystemRoot -Force -ErrorAction SilentlyContinue)) {
            if ($item.Name -match '^000-Stage_.*\.(txt|rccu)$' -or $item.Name -match '^000-Output\.txt$' -or $item.Name -match '^gamelist_rccu\.xml$' -or $item.Name -match '^gamelist\.xml\.RCCU_Stage3_.*\.bak$' -or $item.Name -match '\.RCCU_(CompressTemp|Backup)' -or $item.Name -match '\.tmp$') { continue }
            if ($item.PSIsContainer -and $excludedDirs -contains $item.Name.ToLowerInvariant()) { continue }
            if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { continue }
            if ($item.PSIsContainer) {
                foreach ($child in @(Get-ChildItem -LiteralPath $item.FullName -File -Recurse -Force -ErrorAction SilentlyContinue)) {
                    if ($child.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { continue }
                    $relative = $child.FullName.Substring($SystemRoot.TrimEnd('\').Length).TrimStart('\')
                    $records.Add(('F|{0}|{1}|{2}' -f $relative,$child.Length,$child.LastWriteTimeUtc.Ticks))
                }
                $records.Add(('D|{0}|{1}' -f $item.Name,$item.LastWriteTimeUtc.Ticks))
            } else {
                $records.Add(('F|{0}|{1}|{2}' -f $item.Name,$item.Length,$item.LastWriteTimeUtc.Ticks))
            }
        }
        $payload = [string]::Join("`n", @($records | Sort-Object))
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { $bytes = [System.Text.Encoding]::UTF8.GetBytes($payload); return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-','').ToLowerInvariant() }
        finally { $sha.Dispose() }
    } catch { return ('unavailable-' + [guid]::NewGuid().ToString('N')) }
}

function Show-RccuCompressionChoice {
    param(
        [Parameter(Mandatory=$true)][string]$ItemName,
        [Parameter(Mandatory=$true)][string]$ItemType,
        [Parameter(Mandatory=$true)][int]$FileCount,
        [Parameter(Mandatory=$true)][long]$TotalBytes,
        [string]$Details = ''
    )
    # Directory/archive repacking is deliberately opt-in per item. In automatic
    # mode, RCCU skips these ambiguous/destructive conversions rather than guess.
    if ($script:AutomaticYesAll) { return 'SKIP' }
    $choiceForm = New-Object System.Windows.Forms.Form
    $choiceForm.Text = 'RCCU - ROM Compression Choice'
    $choiceForm.StartPosition = 'CenterScreen'
    $choiceForm.Size = [System.Drawing.Size]::new(650,310)
    $choiceForm.MinimumSize = $choiceForm.Size
    $choiceForm.MaximizeBox = $false; $choiceForm.MinimizeBox = $false; $choiceForm.FormBorderStyle = 'FixedDialog'; $choiceForm.TopMost = $true
    $title = New-Object System.Windows.Forms.Label
    $title.Text = "Compress $ItemType?"
    $title.Font = New-Object System.Drawing.Font('Segoe UI',14,[System.Drawing.FontStyle]::Bold)
    $title.Location = [System.Drawing.Point]::new(18,14); $title.Size = [System.Drawing.Size]::new(600,30)
    $title.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $body = New-Object System.Windows.Forms.Label
    $sizeText = if ($TotalBytes -ge 1GB) { '{0:N2} GB' -f ($TotalBytes / 1GB) } elseif ($TotalBytes -ge 1MB) { '{0:N2} MB' -f ($TotalBytes / 1MB) } elseif ($TotalBytes -ge 1KB) { '{0:N1} KB' -f ($TotalBytes / 1KB) } else { "$TotalBytes bytes" }
    $body.Text = "$ItemName`r`n$FileCount file(s) | $sizeText`r`n$Details`r`nZIP and 7z will contain the item's contents at the archive root. The original is retained unless the archive verifies, is smaller, and XML can be updated safely."
    $body.Font = New-Object System.Drawing.Font('Segoe UI',10)
    $body.Location = [System.Drawing.Point]::new(22,54); $body.Size = [System.Drawing.Size]::new(590,125)
    $body.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    [void]$choiceForm.Controls.Add($title); [void]$choiceForm.Controls.Add($body)
    $buttons = @()
    foreach ($spec in @(@('ZIP','Create ZIP',35),@('7Z','Create 7z',225),@('SKIP','Skip',415))) {
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $spec[1]; $b.Tag = $spec[0]; $b.Location = [System.Drawing.Point]::new([int]$spec[2],205); $b.Size = [System.Drawing.Size]::new(165,42)
        $b.Add_Click({ param($sender,$e); $choiceForm.Tag = [string]$sender.Tag; $choiceForm.Close() })
        [void]$choiceForm.Controls.Add($b); $buttons += $b
    }
    $choiceForm.CancelButton = $buttons[2]
    Set-WindowsThemeForForm $choiceForm
    $choiceForm.ShowDialog($Form) | Out-Null
    $choice = [string]$choiceForm.Tag
    try { $choiceForm.Dispose() } catch { }
    if ($choice -notin @('ZIP','7Z')) { return 'SKIP' }
    return $choice
}

function Get-RccuArchiveFileList {
    param([Parameter(Mandatory=$true)][string]$SevenZip,[Parameter(Mandatory=$true)][string]$ArchivePath)
    $output = @(& $SevenZip l -slt -bd $ArchivePath 2>$null)
    if ($LASTEXITCODE -ne 0) { throw "Could not list archive contents (7-Zip exit $LASTEXITCODE)." }
    $paths = New-Object System.Collections.Generic.List[string]
    $entryPath = $null; $entryFolder = $null
    foreach ($line in $output) {
        if ([string]$line -match '^Path = (.*)$') {
            if ($entryPath -and $entryFolder -eq '-') { $paths.Add(([string]$entryPath).Replace('\','/')) }
            $entryPath = $Matches[1]; $entryFolder = $null
        } elseif ([string]$line -match '^Folder = (.*)$') { $entryFolder = $Matches[1] }
    }
    if ($entryPath -and $entryFolder -eq '-') { $paths.Add(([string]$entryPath).Replace('\','/')) }
    return @($paths | Sort-Object -Unique)
}

function Test-RccuArchiveMatchesFiles {
    param([string]$SevenZip,[string]$ArchivePath,[string]$SourceDirectory)
    $expected = @(Get-ChildItem -LiteralPath $SourceDirectory -File -Recurse -Force -ErrorAction Stop | ForEach-Object { $_.FullName.Substring($SourceDirectory.TrimEnd('\').Length).TrimStart('\').Replace('\','/') } | Sort-Object -Unique)
    $actual = @(Get-RccuArchiveFileList -SevenZip $SevenZip -ArchivePath $ArchivePath)
    if ($expected.Count -ne $actual.Count) { return $false }
    for ($i=0; $i -lt $expected.Count; $i++) { if (-not [string]::Equals([string]$expected[$i],[string]$actual[$i],[System.StringComparison]::OrdinalIgnoreCase)) { return $false } }
    return ($expected.Count -gt 0)
}

function Invoke-RomZipCompression {
    param(
        [Parameter(Mandatory=$true)][string]$SystemRoot,
        [Parameter(Mandatory=$true)][string]$RealXmlPath
    )

    Write-Host ""
    Write-Host "STAGE 3 - ROM COMPRESSION"
    Write-Host "ZIP/7z compression target: maximum compression (-mx=9)."
    Write-Host "CHD, disc images, and standard media directories are excluded. Directory and archive conversions require an explicit choice."

    $inputFingerprint = Get-RccuCompressionInventoryFingerprint -SystemRoot $SystemRoot
    $previousSidecar = Read-RccuStageSidecar 3
    if ($previousSidecar -and [string]$previousSidecar.InputFingerprint -and [string]$previousSidecar.InputFingerprint -eq $inputFingerprint) {
        $previousChoice = Invoke-RccuStagePreviousDecision 3
        if ($previousChoice -eq 'YES') {
            $summaryText = [string]$previousSidecar.Summary
            Write-Host "Imported previous Stage 3 compression results (inventory unchanged): $summaryText"
            Update-Stage 3 100 "Imported previous results: $summaryText"
            return $true
        }
    } elseif (Test-Path -LiteralPath (Join-Path $SystemRoot '000-Stage_03_Results.rccu') -PathType Leaf) {
        # Destructive/action stages are reusable only when the current inventory
        # exactly matches the inventory that produced the prior result.
        Write-Host 'Previous Stage 3 results found, but the ROM inventory changed; performing a fresh compression scan.'
    }

    $logPath = Join-Path $SystemRoot '000-Stage_3_ROM_Compression.txt'
    try { Set-Content -LiteralPath $logPath -Encoding UTF8 -Value @("RCCU Stage 3 - ROM Compression - $(Get-Date)","System root: $SystemRoot","Archive engine: pending detection","Compression: maximum (-mx=9)","Inventory fingerprint: $inputFingerprint",'') } catch { }

    if ($script:ScanOnlyMode) {
        Write-Host "SCAN ONLY: ROM compression and XML/file changes are disabled."
        Update-Stage 3 100 "Scan Only: no ROMs compressed or changed."
        Add-Content -LiteralPath $logPath -Value 'SCAN ONLY: no ROMs compressed or changed.' -ErrorAction SilentlyContinue
        Write-RccuStageSidecar 3 ([pscustomobject]@{Stage=3;Version=$script:RccuVersion;Root=$SystemRoot;Completed=$false;ScanOnly=$true;InputFingerprint=$inputFingerprint;Summary='Scan Only: no ROMs compressed or changed.';Compressed=0;Skipped=0;Failed=0;SavedBytes=0;Results=@()})
        return $true
    }

    $sevenZip = $null
    $toolsDir = if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) { Join-Path $PSScriptRoot 'Tools' } else { Join-Path (Get-Location).Path 'Tools' }
    # Prefer full-format engines: 7z.exe / 7zz.exe can unpack RAR; 7za.exe
    # intentionally supports fewer formats and cannot unpack RAR.
    foreach ($candidate in @('7z.exe','7zz.exe')) {
        $localCandidate = Join-Path $toolsDir $candidate
        if ((Test-Path -LiteralPath $localCandidate -PathType Leaf) -and ($candidate -ne '7z.exe' -or (Test-Path -LiteralPath (Join-Path $toolsDir '7z.dll') -PathType Leaf))) { $sevenZip = $localCandidate; break }
    }
    if (-not $sevenZip) {
        foreach ($candidate in @('7z.exe','7zz.exe')) {
            $cmd = Get-Command $candidate -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($cmd) { $sevenZip = $cmd.Source; break }
        }
    }
    if (-not $sevenZip) {
        foreach ($candidatePath in @((Join-Path $env:ProgramFiles '7-Zip\7z.exe'),(Join-Path ${env:ProgramFiles(x86)} '7-Zip\7z.exe'))) {
            if ($candidatePath -and (Test-Path -LiteralPath $candidatePath -PathType Leaf)) { $sevenZip = $candidatePath; break }
        }
    }
    if (-not $sevenZip) {
        foreach ($candidate in @('7za.exe')) {
            $localCandidate = Join-Path $toolsDir $candidate
            if (Test-Path -LiteralPath $localCandidate -PathType Leaf) { $sevenZip = $localCandidate; break }
            $cmd = Get-Command $candidate -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($cmd) { $sevenZip = $cmd.Source; break }
        }
    }
    $sevenZipSupportsRar = ($sevenZip -and [System.IO.Path]::GetFileName($sevenZip) -notmatch '^7za\.exe$')
    if ($sevenZip) {
        $engineLine = "Archive engine: $sevenZip | full-format/RAR extraction: $sevenZipSupportsRar"
        Write-Host $engineLine
        Add-Content -LiteralPath $logPath -Value $engineLine -ErrorAction SilentlyContinue
        if (-not $sevenZipSupportsRar) { Add-Content -LiteralPath $logPath -Value 'NOTE: 7za.exe supports ZIP/7z and several other formats, but not RAR extraction. 7za.dll and 7zxa.dll do not extend the command-line executable to RAR; use full 7z.exe with 7z.dll or 7zz.exe for RAR conversion.' -ErrorAction SilentlyContinue }
    }
    if (-not $sevenZip) {
        $message = '7-Zip command-line tool not found. Place 7z.exe (recommended) or 7zz.exe in Tools, or use 7za.exe for ZIP/7z-only operations; no ROMs were changed.'
        Write-Host "Stage 3 skipped: $message"
        Update-Stage 3 100 'Skipped: 7-Zip command-line tool not found.'
        Add-Content -LiteralPath $logPath -Value $message -ErrorAction SilentlyContinue
        return $true
    }
    if (-not (Test-Path -LiteralPath $RealXmlPath -PathType Leaf)) {
        $message = 'gamelist.xml not found; refusing to delete or replace ROM sources without being able to update the game paths.'
        Write-Host "Stage 3 skipped: $message"
        Update-Stage 3 100 'Skipped: gamelist.xml is required for safe path updates.'
        Add-Content -LiteralPath $logPath -Value $message -ErrorAction SilentlyContinue
        return $true
    }

    # Only single-file ROMs in this system folder are eligible.  Excluding
    # directories avoids breaking multi-file disc sets and unrelated subtrees.
    $skipExtensions = @('.zip','.7z','.rar','.rccu','.chd','.iso','.cso','.gcz','.wbfs','.wud','.wux','.nsp','.nsz','.xci','.3ds','.cia','.gz','.bz2','.xz','.zst','.lz','.lzma','.z','.cab','.arj','.ace','.sit','.sitx','.dmg','.img','.bin','.cue','.ccd','.sub','.mdf','.mds','.nrg','.cdi','.gdi','.vhd','.vhdx','.vmdk','.qcow2','.mp3','.flac','.ogg','.opus','.mp4','.mkv','.avi','.png','.jpg','.jpeg','.webp','.gif','.xml','.txt','.log','.pdf','.exe','.dll','.sys','.ini','.json','.ps1','.psm1','.bat','.cmd','.com','.lnk','.url','.torrent','.db','.sqlite','.datx')
    $files = @(Get-ChildItem -LiteralPath $SystemRoot -File -ErrorAction SilentlyContinue | Where-Object {
        $_.Extension -and ($skipExtensions -notcontains $_.Extension.ToLowerInvariant()) -and $_.Name -notmatch '(?i)xml' -and $_.Name -notmatch '(?i)\.rccu(?:\.|$)' -and $_.Name -notmatch '\.tmp$'
    })
    # ZIP metadata does not reliably disclose the compression level originally
    # used. Repack a random sample at -mx=9 and compare actual archive sizes.
    $zipFiles = @(Get-ChildItem -LiteralPath $SystemRoot -File -Filter '*.zip' -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '^\.' -and $_.Name -notmatch 'RCCU' })
    $xml = Load-XmlSafe $RealXmlPath
    if ($null -eq $xml) {
        Write-Host 'Stage 3 skipped: gamelist.xml could not be loaded. No ROMs were changed.'
        Update-Stage 3 100 'Skipped: gamelist.xml could not be loaded.'
        Add-Content -LiteralPath $logPath -Value 'SKIP: gamelist.xml could not be loaded.' -ErrorAction SilentlyContinue
        return $true
    }
    $allZipFiles = @($zipFiles)
    $zipFiles = @()
    foreach ($zipCandidate in $allZipFiles) {
        $zipReferenced = $false
        foreach ($game in @(Get-XmlGameNodes $xml)) {
            $pathNode = $game.SelectSingleNode("./*[local-name()='path']")
            if ($null -eq $pathNode) { continue }
            $resolved = Resolve-XmlPath ([string]$pathNode.InnerText)
            if ($resolved -and [System.IO.File]::Exists($resolved) -and [string]::Equals([System.IO.Path]::GetFullPath($resolved),[System.IO.Path]::GetFullPath($zipCandidate.FullName),[System.StringComparison]::OrdinalIgnoreCase)) { $zipReferenced = $true; break }
        }
        if ($zipReferenced) { $zipFiles += $zipCandidate }
        else { Add-Content -LiteralPath $logPath -Value "SKIP | ZIP | $($zipCandidate.FullName) | not referenced by an exact gamelist.xml game path; left untouched." -ErrorAction SilentlyContinue }
    }
    $excludedDirectoryNames = @('media','images','image','video','videos','marquee','marquees','screenshot','screenshots','manual','manuals','cover','covers','title','titles','miximage','miximages','wheel','wheels','fanart','thumbnail','thumbnails','snap','snaps','titlescreen','titlescreens','boxart','boxarts','3dbox','3dboxes','backcover','backcovers','map','maps','music','sound','sounds','logo','logos','bezel','bezels','overlay','overlays','shader','shaders','cheat','cheats','bios','config','configs','database','databases','theme','themes','cache','downloaded_media','art','artwork','flyer','flyers','cabinet','cabinetart','recycle_bin','recycle bin','lost+found')
    $directoryCandidates = @()
    foreach ($dir in @(Get-ChildItem -LiteralPath $SystemRoot -Directory -Force -ErrorAction SilentlyContinue)) {
        if ($excludedDirectoryNames -contains $dir.Name.ToLowerInvariant() -or ($dir.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { continue }
        $dirPathNodes = @()
        foreach ($game in @(Get-XmlGameNodes $xml)) {
            $pathNode = $game.SelectSingleNode("./*[local-name()='path']")
            if ($null -eq $pathNode) { continue }
            $resolved = Resolve-XmlPath ([string]$pathNode.InnerText)
            if ($resolved -and [System.IO.Directory]::Exists($resolved) -and [string]::Equals([System.IO.Path]::GetFullPath($resolved).TrimEnd('\'),[System.IO.Path]::GetFullPath($dir.FullName).TrimEnd('\'),[System.StringComparison]::OrdinalIgnoreCase)) { $dirPathNodes += $pathNode }
        }
        if ($dirPathNodes.Count -eq 0) { continue }
        $dirFiles = @(Get-ChildItem -LiteralPath $dir.FullName -File -Recurse -Force -ErrorAction SilentlyContinue)
        if ($dirFiles.Count -eq 0) { continue }
        $directoryCandidates += [pscustomobject]@{ Directory=$dir; Files=$dirFiles; Nodes=$dirPathNodes; TotalBytes=[long](($dirFiles | Measure-Object -Property Length -Sum).Sum) }
    }
    $archiveCandidates = @()
    foreach ($archive in @(Get-ChildItem -LiteralPath $SystemRoot -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension.ToLowerInvariant() -in @('.7z','.rar') -and $_.Name -notmatch '^\.' -and $_.Name -notmatch 'RCCU' })) {
        $archiveNodes = @()
        foreach ($game in @(Get-XmlGameNodes $xml)) {
            $pathNode = $game.SelectSingleNode("./*[local-name()='path']")
            if ($null -eq $pathNode) { continue }
            $resolved = Resolve-XmlPath ([string]$pathNode.InnerText)
            if ($resolved -and [System.IO.File]::Exists($resolved) -and [string]::Equals([System.IO.Path]::GetFullPath($resolved),[System.IO.Path]::GetFullPath($archive.FullName),[System.StringComparison]::OrdinalIgnoreCase)) { $archiveNodes += $pathNode }
        }
        if ($archiveNodes.Count -eq 0) {
            Add-Content -LiteralPath $logPath -Value "SKIP | ARCHIVE | $($archive.FullName) | not referenced by an exact gamelist.xml game path; left untouched." -ErrorAction SilentlyContinue
            continue
        }
        if ($archive.Extension.ToLowerInvariant() -eq '.rar') {
            $multiVolume = ($archive.BaseName -match '\.part\d+$') -or (Test-Path -LiteralPath (Join-Path $SystemRoot ($archive.BaseName + '.r00')) -PathType Leaf) -or (@(Get-ChildItem -LiteralPath $SystemRoot -File -Filter ($archive.BaseName + '.part*.rar') -ErrorAction SilentlyContinue).Count -gt 0)
            if ($multiVolume) { Add-Content -LiteralPath $logPath -Value "SKIP | MULTI-VOLUME RAR | $($archive.FullName) | multi-part archive sets are left untouched." -ErrorAction SilentlyContinue; continue }
        }
        $archiveCandidates += [pscustomobject]@{ Archive=$archive; Nodes=$archiveNodes }
    }
    if ($files.Count -eq 0 -and $zipFiles.Count -eq 0 -and $directoryCandidates.Count -eq 0 -and $archiveCandidates.Count -eq 0) {
        $emptySummary = 'Stage 3 complete: no eligible ROMs or existing ZIP archives found.'
        Write-Host $emptySummary
        Add-Content -LiteralPath $logPath -Value $emptySummary -ErrorAction SilentlyContinue
        Write-RccuStageSidecar 3 ([pscustomobject]@{Stage=3;Version=$script:RccuVersion;Root=$SystemRoot;Completed=$true;InputFingerprint=$inputFingerprint;Summary=$emptySummary;Compressed=0;DirectoriesConverted=0;ArchivesConverted=0;XmlPathsUpdated=0;Skipped=0;Failed=0;SavedBytes=0;Results=@()})
        Update-Stage 3 100 $emptySummary
        return $true
    }

    $sampleZipNames = @()
    if ($zipFiles.Count -gt 0) {
        $sampleZipNames = @($zipFiles | Get-Random -Count ([Math]::Min(3,$zipFiles.Count)) | ForEach-Object { $_.FullName })
        Write-Host "Testing $($sampleZipNames.Count) random existing ZIP archive(s) against -mx=9."
    } else {
        Write-Host 'No existing ZIP archives to sample; eligible raw ROMs will be tested at -mx=9.'
    }
    Write-Host 'ZIP format does not reliably disclose the original compression level; RCCU measures whether -mx=9 produces a meaningfully smaller, valid archive.'

    $completed = 0; $skipped = 0; $failed = 0; $savedBytes = 0; $directoryConverted = 0; $archiveConverted = 0; $xmlUpdates = 0
    $xmlBackupCreated = $false
    $xmlBackupPath = Join-Path $SystemRoot ('gamelist.xml.RCCU_Stage3_' + (Get-Date -Format 'yyyyMMdd_HHmmss_fff') + '_' + [guid]::NewGuid().ToString('N').Substring(0,6) + '.bak')

    # Repack existing ZIPs only when maximum compression yields meaningful
    # savings. The original archive is kept as a same-folder backup until the
    # replacement passes an integrity test.
    foreach ($existingZip in $zipFiles) {
        if ($script:StopRequested) { break }
        Wait-IfPaused
        $workDir = Join-Path $env:TEMP ('RCCU_ZipWork_' + [guid]::NewGuid().ToString('N'))
        $repackZip = Join-Path $env:TEMP ('RCCU_ZipRepack_' + [guid]::NewGuid().ToString('N') + '.zip')
        $backupZip = $existingZip.FullName + '.RCCU_Backup'
        try {
            [void](New-Item -ItemType Directory -Path $workDir -Force -ErrorAction Stop)
            & $sevenZip x -y -bd ('-o' + $workDir) $existingZip.FullName | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Could not extract existing ZIP (7-Zip exit $LASTEXITCODE)." }
            $extractedFiles = @(Get-ChildItem -LiteralPath $workDir -File -Recurse -ErrorAction SilentlyContinue)
            if ($extractedFiles.Count -eq 0) { throw 'Archive contains no extractable files.' }
            Push-Location $workDir
            try { & $sevenZip a -tzip -mx=9 -y -bd $repackZip '*' -r | Out-Null; $repackExit = $LASTEXITCODE }
            finally { Pop-Location }
            if ($repackExit -ne 0 -or -not (Test-Path -LiteralPath $repackZip -PathType Leaf)) { throw "Maximum-compression ZIP creation failed (exit $repackExit)." }
            & $sevenZip t -y -bd $repackZip | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'Repacked ZIP failed its integrity test.' }
            if (-not (Test-RccuArchiveMatchesFiles -SevenZip $sevenZip -ArchivePath $repackZip -SourceDirectory $workDir)) { throw 'Repacked ZIP content list differs from extracted source contents.' }
            $oldBytes = $existingZip.Length
            $newBytes = (Get-Item -LiteralPath $repackZip).Length
            $isSample = $sampleZipNames -contains $existingZip.FullName
            $savingPct = if ($oldBytes -gt 0) { [Math]::Round((1 - ($newBytes / [double]$oldBytes)) * 100,1) } else { 0 }
            if ($isSample) {
                $sampleLine = "ZIP SAMPLE | $($existingZip.Name) | existing=$oldBytes bytes | -mx=9=$newBytes bytes | savings=$savingPct%"
                Write-Host $sampleLine
                Add-Content -LiteralPath $logPath -Value $sampleLine -ErrorAction SilentlyContinue
            }
            if (($oldBytes - $newBytes) -ge 64 -and $savingPct -ge 1.0) {
                if (Test-Path -LiteralPath $backupZip) { throw "Recovery backup already exists: $backupZip; refusing to overwrite it." }
                Move-Item -LiteralPath $existingZip.FullName -Destination $backupZip -ErrorAction Stop
                try {
                    Move-Item -LiteralPath $repackZip -Destination $existingZip.FullName -ErrorAction Stop
                    & $sevenZip t -y -bd $existingZip.FullName | Out-Null
                    if ($LASTEXITCODE -ne 0) { throw 'Replacement ZIP failed its post-install integrity test.' }
                    Remove-Item -LiteralPath $backupZip -Force -ErrorAction Stop
                    $completed++
                    $savedBytes += ($oldBytes - $newBytes)
                    $line = "REPACKED | $($existingZip.Name) | $oldBytes -> $newBytes bytes | saved $savingPct% at -mx=9."
                    Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue
                } catch {
                    if (Test-Path -LiteralPath $existingZip.FullName) { Remove-Item -LiteralPath $existingZip.FullName -Force -ErrorAction SilentlyContinue }
                    if (Test-Path -LiteralPath $backupZip) { Move-Item -LiteralPath $backupZip -Destination $existingZip.FullName -Force -ErrorAction SilentlyContinue }
                    throw
                }
            } else {
                $line = "ALREADY EFFICIENT / NO GAIN | $($existingZip.Name) | existing=$oldBytes bytes | -mx=9=$newBytes bytes | savings=$savingPct%; original retained."
                Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue
                $skipped++
            }
        } catch {
            $failed++
            $line = "ZIP REPACK FAILED | $($existingZip.FullName) | $($_.Exception.Message) | original retained where possible."
            Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue
            if ((Test-Path -LiteralPath $backupZip) -and -not (Test-Path -LiteralPath $existingZip.FullName)) { Move-Item -LiteralPath $backupZip -Destination $existingZip.FullName -Force -ErrorAction SilentlyContinue }
        } finally {
            if (Test-Path -LiteralPath $workDir) { Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue }
            if (Test-Path -LiteralPath $repackZip) { Remove-Item -LiteralPath $repackZip -Force -ErrorAction SilentlyContinue }
            if (Test-Path -LiteralPath $backupZip) {
                if (-not (Test-Path -LiteralPath $existingZip.FullName)) { Move-Item -LiteralPath $backupZip -Destination $existingZip.FullName -Force -ErrorAction SilentlyContinue }
                else {
                    # Keep a recovery copy if replacement validation/rollback was inconclusive.
                    try { & $sevenZip t -y -bd $existingZip.FullName | Out-Null; $installedOk = ($LASTEXITCODE -eq 0) } catch { $installedOk = $false }
                    if ($installedOk) { Remove-Item -LiteralPath $backupZip -Force -ErrorAction SilentlyContinue }
                    else { Add-Content -LiteralPath $logPath -Value "RECOVERY BACKUP RETAINED | $backupZip | installed ZIP did not pass validation." -ErrorAction SilentlyContinue }
                }
            }
        }
    }

    # Directory-based ROMs are only candidates when an XML <path> explicitly
    # points to that exact top-level directory. Reserved RetroBat media/system
    # directories are excluded before matching and are never traversed as ROMs.
    foreach ($candidate in $directoryCandidates) {
        if ($script:StopRequested) { break }
        Wait-IfPaused
        $dir = $candidate.Directory
        $line = "DIRECTORY CANDIDATE | $($dir.FullName) | files=$($candidate.Files.Count) | bytes=$($candidate.TotalBytes) | exact XML path match."
        Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue
        if ($script:AutomaticYesAll) {
            $line = "SKIP | DIRECTORY | $($dir.FullName) | manual ZIP/7z choice required; automatic mode does not guess."
            Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++; continue
        }
        $choice = Show-RccuCompressionChoice -ItemName $dir.Name -ItemType 'directory-based ROM' -FileCount $candidate.Files.Count -TotalBytes $candidate.TotalBytes -Details 'The parent folder itself will NOT be stored as an extra wrapper directory.'
        if ($choice -eq 'SKIP') { $line = "SKIP | DIRECTORY | $($dir.FullName) | user skipped."; Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++; continue }
        $format = if ($choice -eq '7Z') { '7z' } else { 'zip' }
        $extension = if ($format -eq '7z') { '.7z' } else { '.zip' }
        $targetArchive = Join-Path $SystemRoot ($dir.Name + $extension)
        $tempArchive = Join-Path $SystemRoot ('.' + $dir.Name + '.RCCU_' + [guid]::NewGuid().ToString('N') + $extension)
        $reparseFound = @($candidate.Files | Where-Object { $_.Attributes -band [System.IO.FileAttributes]::ReparsePoint }).Count -gt 0
        if ($reparseFound) { $line = "SKIP | DIRECTORY | $($dir.FullName) | reparse-point/symlink content detected; source retained."; Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++; continue }
        if (Test-Path -LiteralPath $targetArchive) { $line = "SKIP | DIRECTORY | $($dir.FullName) | target already exists: $targetArchive"; Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++; continue }
        $xmlCommittedForDirectory = $false
        $oldDirectoryPaths = @($candidate.Nodes | ForEach-Object { [string]$_.InnerText })
        try {
            Push-Location $dir.FullName
            try { & $sevenZip a (('-t' + $format)) -mx=9 -y -bd $tempArchive '*' -r | Out-Null; $createExit = $LASTEXITCODE }
            finally { Pop-Location }
            if ($createExit -ne 0 -or -not (Test-Path -LiteralPath $tempArchive -PathType Leaf)) { throw "Archive creation failed (exit $createExit)." }
            & $sevenZip t -y -bd $tempArchive | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'Archive integrity test failed.' }
            if (-not (Test-RccuArchiveMatchesFiles -SevenZip $sevenZip -ArchivePath $tempArchive -SourceDirectory $dir.FullName)) { throw 'Archive content list did not exactly match the source files; refusing to remove source directory.' }
            $newBytes = (Get-Item -LiteralPath $tempArchive).Length
            if ($newBytes -ge $candidate.TotalBytes) { Remove-Item -LiteralPath $tempArchive -Force -ErrorAction SilentlyContinue; $line = "SKIP | DIRECTORY | $($dir.FullName) | archive ($newBytes bytes) was not smaller than contents ($($candidate.TotalBytes) bytes); source retained."; Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++; continue }
            Move-Item -LiteralPath $tempArchive -Destination $targetArchive -ErrorAction Stop
            foreach ($pathNode in $candidate.Nodes) {
                $oldPath = [string]$pathNode.InnerText; $oldPathText = $oldPath.Trim()
                if ([System.IO.Path]::IsPathRooted($oldPathText)) { $pathNode.InnerText = $targetArchive }
                elseif ($oldPathText.StartsWith('./') -or $oldPathText.StartsWith('.\')) { $pathNode.InnerText = './' + ($dir.Name + $extension) }
                else { $pathNode.InnerText = $dir.Name + $extension }
            }
            if (-not $xmlBackupCreated) { Copy-Item -LiteralPath $RealXmlPath -Destination $xmlBackupPath -ErrorAction Stop; $xmlBackupCreated = $true; Add-Content -LiteralPath $logPath -Value "XML BACKUP | $xmlBackupPath" -ErrorAction SilentlyContinue }
            Save-XmlSafe $xml $RealXmlPath
            $xmlCommittedForDirectory = $true
            $xmlUpdates += $candidate.Nodes.Count
            try { Remove-Item -LiteralPath $dir.FullName -Recurse -Force -ErrorAction Stop; $sourceDisposition = 'source directory removed after archive/content/XML verification' }
            catch { $sourceDisposition = "WARNING: source directory could not be removed ($($_.Exception.Message)); archive and XML path are valid, source retained" }
            $directoryConverted++; $completed++; $savedBytes += ($candidate.TotalBytes - $newBytes)
            $line = "DIRECTORY COMPRESSED | $($dir.Name) -> $([System.IO.Path]::GetFileName($targetArchive)) | format=$format | files=$($candidate.Files.Count) | contents=$($candidate.TotalBytes) bytes | archive=$newBytes bytes | $sourceDisposition."
            Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue
        } catch {
            if (Test-Path -LiteralPath $tempArchive) { Remove-Item -LiteralPath $tempArchive -Force -ErrorAction SilentlyContinue }
            if (-not $xmlCommittedForDirectory) {
                for ($nodeIndex=0; $nodeIndex -lt $candidate.Nodes.Count; $nodeIndex++) { $candidate.Nodes[$nodeIndex].InnerText = $oldDirectoryPaths[$nodeIndex] }
                if (Test-Path -LiteralPath $targetArchive -PathType Leaf) { Remove-Item -LiteralPath $targetArchive -Force -ErrorAction SilentlyContinue }
            }
            $failed++; $line = "DIRECTORY COMPRESSION FAILED | $($dir.FullName) | $($_.Exception.Message) | source retained where possible."
            Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue
        }
    }

    # Convert supported, XML-referenced .7z/.rar archives only with an explicit
    # per-archive choice. Multi-volume RAR sets are excluded during discovery.
    foreach ($candidate in $archiveCandidates) {
        if ($script:StopRequested) { break }
        Wait-IfPaused
        $archive = $candidate.Archive
        if ($archive.Extension.ToLowerInvariant() -eq '.rar' -and -not $sevenZipSupportsRar) {
            $line = "SKIP | RAR | $($archive.FullName) | selected engine '$([System.IO.Path]::GetFileName($sevenZip))' has reduced format support and cannot unpack RAR; use full 7z.exe/7zz.exe."
            Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++; continue
        }
        if ($script:AutomaticYesAll) { $line = "SKIP | ARCHIVE CONVERSION | $($archive.FullName) | manual ZIP/7z choice required; automatic mode does not guess."; Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++; continue }
        $archiveChoice = Show-RccuCompressionChoice -ItemName $archive.Name -ItemType 'existing archive conversion' -FileCount 1 -TotalBytes ([long]$archive.Length) -Details 'The archive will be extracted to a temporary folder and rebuilt only if smaller and verified.'
        if ($archiveChoice -eq 'SKIP') { $line = "SKIP | ARCHIVE CONVERSION | $($archive.FullName) | user skipped."; Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++; continue }
        $format = if ($archiveChoice -eq '7Z') { '7z' } else { 'zip' }
        $extension = if ($format -eq '7z') { '.7z' } else { '.zip' }
        $targetArchive = Join-Path $SystemRoot ($archive.BaseName + $extension)
        $tempArchive = Join-Path $SystemRoot ('.' + $archive.BaseName + '.RCCU_' + [guid]::NewGuid().ToString('N') + $extension)
        $workDir = Join-Path $env:TEMP ('RCCU_ArchiveWork_' + [guid]::NewGuid().ToString('N'))
        $backupArchive = $archive.FullName + '.RCCU_Backup'
        $sameTarget = [string]::Equals([System.IO.Path]::GetFullPath($targetArchive),[System.IO.Path]::GetFullPath($archive.FullName),[System.StringComparison]::OrdinalIgnoreCase)
        $xmlCommittedForArchive = $false
        $oldArchivePaths = @($candidate.Nodes | ForEach-Object { [string]$_.InnerText })
        try {
            if (-not $sameTarget -and (Test-Path -LiteralPath $targetArchive)) { throw "Target already exists: $targetArchive" }
            [void](New-Item -ItemType Directory -Path $workDir -Force -ErrorAction Stop)
            & $sevenZip x -y -bd ('-o' + $workDir) $archive.FullName | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Could not extract source archive (exit $LASTEXITCODE)." }
            $unpackedFiles = @(Get-ChildItem -LiteralPath $workDir -File -Recurse -Force -ErrorAction Stop)
            if ($unpackedFiles.Count -eq 0) { throw 'Archive contains no files.' }
            if (@($unpackedFiles | Where-Object { $_.Attributes -band [System.IO.FileAttributes]::ReparsePoint }).Count -gt 0) { throw 'Extracted reparse-point content detected; conversion refused.' }
            Push-Location $workDir
            try { & $sevenZip a (('-t' + $format)) -mx=9 -y -bd $tempArchive '*' -r | Out-Null; $createExit = $LASTEXITCODE }
            finally { Pop-Location }
            if ($createExit -ne 0 -or -not (Test-Path -LiteralPath $tempArchive -PathType Leaf)) { throw "Target archive creation failed (exit $createExit)." }
            & $sevenZip t -y -bd $tempArchive | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'Target archive integrity test failed.' }
            if (-not (Test-RccuArchiveMatchesFiles -SevenZip $sevenZip -ArchivePath $tempArchive -SourceDirectory $workDir)) { throw 'Target archive content list did not match extracted source contents.' }
            $oldBytes = [long]$archive.Length; $newBytes = [long](Get-Item -LiteralPath $tempArchive).Length
            $savingPct = if ($oldBytes -gt 0) { [Math]::Round((1 - ($newBytes / [double]$oldBytes)) * 100,1) } else { 0 }
            if (($oldBytes - $newBytes) -lt 64 -or $savingPct -lt 1.0) { Remove-Item -LiteralPath $tempArchive -Force -ErrorAction SilentlyContinue; $line = "SKIP | ARCHIVE CONVERSION | $($archive.Name) | target=$format $newBytes bytes; source=$oldBytes bytes; savings=$savingPct%; no worthwhile gain, source retained."; Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++; continue }
            if ($sameTarget) {
                if (Test-Path -LiteralPath $backupArchive) { throw "Backup already exists: $backupArchive" }
                Move-Item -LiteralPath $archive.FullName -Destination $backupArchive -ErrorAction Stop
                try { Move-Item -LiteralPath $tempArchive -Destination $targetArchive -ErrorAction Stop; & $sevenZip t -y -bd $targetArchive | Out-Null; if ($LASTEXITCODE -ne 0) { throw 'Installed replacement archive failed integrity testing.' }; Remove-Item -LiteralPath $backupArchive -Force -ErrorAction Stop }
                catch { if (Test-Path -LiteralPath $targetArchive) { Remove-Item -LiteralPath $targetArchive -Force -ErrorAction SilentlyContinue }; if (Test-Path -LiteralPath $backupArchive) { Move-Item -LiteralPath $backupArchive -Destination $archive.FullName -Force -ErrorAction SilentlyContinue }; throw }
            } else {
                Move-Item -LiteralPath $tempArchive -Destination $targetArchive -ErrorAction Stop
                foreach ($pathNode in $candidate.Nodes) {
                    $oldPathText = ([string]$pathNode.InnerText).Trim()
                    if ([System.IO.Path]::IsPathRooted($oldPathText)) { $pathNode.InnerText = $targetArchive }
                    elseif ($oldPathText.StartsWith('./') -or $oldPathText.StartsWith('.\')) { $pathNode.InnerText = './' + ($archive.BaseName + $extension) }
                    else { $pathNode.InnerText = $archive.BaseName + $extension }
                }
                if (-not $xmlBackupCreated) { Copy-Item -LiteralPath $RealXmlPath -Destination $xmlBackupPath -ErrorAction Stop; $xmlBackupCreated = $true; Add-Content -LiteralPath $logPath -Value "XML BACKUP | $xmlBackupPath" -ErrorAction SilentlyContinue }
                Save-XmlSafe $xml $RealXmlPath
                $xmlCommittedForArchive = $true
                $xmlUpdates += $candidate.Nodes.Count
                Remove-Item -LiteralPath $archive.FullName -Force -ErrorAction Stop
            }
            $archiveConverted++; $completed++; $savedBytes += ($oldBytes - $newBytes)
            $line = "ARCHIVE CONVERTED | $($archive.Name) -> $([System.IO.Path]::GetFileName($targetArchive)) | format=$format | $oldBytes -> $newBytes bytes | saved=$savingPct% | archive/content/XML verification passed."
            Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue
        } catch {
            if (Test-Path -LiteralPath $tempArchive) { Remove-Item -LiteralPath $tempArchive -Force -ErrorAction SilentlyContinue }
            if (-not $xmlCommittedForArchive -and -not $sameTarget) {
                for ($nodeIndex=0; $nodeIndex -lt $candidate.Nodes.Count; $nodeIndex++) { $candidate.Nodes[$nodeIndex].InnerText = $oldArchivePaths[$nodeIndex] }
                if (Test-Path -LiteralPath $targetArchive -PathType Leaf) { Remove-Item -LiteralPath $targetArchive -Force -ErrorAction SilentlyContinue }
            }
            if ((Test-Path -LiteralPath $backupArchive) -and -not (Test-Path -LiteralPath $archive.FullName)) { Move-Item -LiteralPath $backupArchive -Destination $archive.FullName -Force -ErrorAction SilentlyContinue }
            $failed++; $line = "ARCHIVE CONVERSION FAILED | $($archive.FullName) | $($_.Exception.Message) | source retained where possible."
            Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue
        } finally {
            if (Test-Path -LiteralPath $workDir) { Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue }
            if (Test-Path -LiteralPath $tempArchive) { Remove-Item -LiteralPath $tempArchive -Force -ErrorAction SilentlyContinue }
        }
    }

    $total = [Math]::Max(1, ($files.Count + $zipFiles.Count + $directoryCandidates.Count + $archiveCandidates.Count))
    foreach ($file in $files) {
        if ($script:StopRequested) { break }
        Wait-IfPaused

        # Tiny standalone ROMs are not worth wrapping in a ZIP. Skip files
        # smaller than 32 KiB, while leaving existing archive optimization and
        # explicitly selected directory-based ROM conversions unaffected.
        $minimumStandaloneRomBytes = 32KB
        if ([long]$file.Length -lt $minimumStandaloneRomBytes) {
            $line = "SKIP | $($file.FullName) | source is smaller than the 32 KB standalone-ROM compression minimum ($($file.Length) bytes); left uncompressed."
            Write-Host $line
            Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue
            $skipped++
            continue
        }

        $targetZip = Join-Path $file.DirectoryName ($file.BaseName + '.zip')
        $tempZip = Join-Path $file.DirectoryName ('.' + $file.BaseName + '.RCCU_CompressTemp.zip')
        if (Test-Path -LiteralPath $targetZip) {
            $line = "SKIP | $($file.FullName) | target ZIP already exists; source retained."
            Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++; continue
        }

        # Require an exact XML source-path match before compressing. This means
        # RCCU can update the path in this stage before it removes the source.
        $matchingNodes = @()
        foreach ($game in @(Get-XmlGameNodes $xml)) {
            $pathNode = $game.SelectSingleNode("./*[local-name()='path']")
            if ($null -eq $pathNode) { continue }
            $resolved = Resolve-XmlPath ([string]$pathNode.InnerText)
            if ($resolved -and [string]::Equals([System.IO.Path]::GetFullPath($resolved),[System.IO.Path]::GetFullPath($file.FullName),[System.StringComparison]::OrdinalIgnoreCase)) {
                $matchingNodes += $pathNode
            }
        }
        if ($matchingNodes.Count -eq 0) {
            $line = "SKIP | $($file.FullName) | no exact gamelist.xml path match; source retained."
            Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++; continue
        }

        $xmlCommittedForFile = $false
        try {
            if (Test-Path -LiteralPath $tempZip) { Remove-Item -LiteralPath $tempZip -Force -ErrorAction Stop }
            Push-Location $file.DirectoryName
            try { & $sevenZip a -tzip -mx=9 -y -bd $tempZip $file.Name | Out-Null; $zipExit = $LASTEXITCODE }
            finally { Pop-Location }
            if ($zipExit -ne 0 -or -not (Test-Path -LiteralPath $tempZip -PathType Leaf)) { throw "7-Zip archive creation failed (exit $zipExit)." }
            & $sevenZip t -y -bd $tempZip | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "ZIP integrity test failed (exit $LASTEXITCODE)." }

            # Confirm the archive contains the exact ROM filename.
            $listing = @(& $sevenZip l -slt $tempZip 2>$null)
            if ($LASTEXITCODE -ne 0 -or -not ($listing | Where-Object { $_ -eq ('Path = ' + $file.Name) })) { throw 'ZIP content listing did not confirm the original ROM filename.' }

            $newZipBytes = (Get-Item -LiteralPath $tempZip).Length
            # Preserve path style while changing only the extension.
            foreach ($pathNode in $matchingNodes) {
                $oldPathText = ([string]$pathNode.InnerText).Trim()
                if ([System.IO.Path]::IsPathRooted($oldPathText)) {
                    $pathNode.InnerText = $targetZip
                } elseif ($oldPathText.StartsWith('./') -or $oldPathText.StartsWith('.\')) {
                    $pathNode.InnerText = './' + ([System.IO.Path]::GetFileNameWithoutExtension($oldPathText) + '.zip')
                } else {
                    $pathNode.InnerText = [System.IO.Path]::GetFileNameWithoutExtension($oldPathText) + '.zip'
                }
            }
            # Install the verified ZIP first, then save/validate the live XML,
            # and only then remove the source. If either step fails, the source
            # remains available and the game is not left without a usable file.
            if ($newZipBytes -ge $file.Length) {
                Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue
                foreach ($pathNode in $matchingNodes) {
                    $oldPathText = ([string]$pathNode.InnerText).Trim()
                    if ([System.IO.Path]::IsPathRooted($oldPathText)) { $pathNode.InnerText = $file.FullName }
                    elseif ($oldPathText.StartsWith('./') -or $oldPathText.StartsWith('.\')) { $pathNode.InnerText = './' + $file.Name }
                    else { $pathNode.InnerText = $file.Name }
                }
                $line = "SKIP | $($file.FullName) | ZIP was not smaller than source; original retained."
                Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue; $skipped++
                continue
            }
            Move-Item -LiteralPath $tempZip -Destination $targetZip -Force -ErrorAction Stop
            if (-not $xmlBackupCreated) { Copy-Item -LiteralPath $RealXmlPath -Destination $xmlBackupPath -ErrorAction Stop; $xmlBackupCreated = $true; Add-Content -LiteralPath $logPath -Value "XML BACKUP | $xmlBackupPath" -ErrorAction SilentlyContinue }
            Save-XmlSafe $xml $RealXmlPath
            $xmlCommittedForFile = $true
            $xmlUpdates += $matchingNodes.Count
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
            $completed++
            $savedBytes += ($file.Length - $newZipBytes)
            $line = "COMPRESSED | $($file.Name) -> $([System.IO.Path]::GetFileName($targetZip)) | source=$($file.Length) bytes | ZIP=$newZipBytes bytes | source removed after ZIP test and XML path update."
            Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue
        } catch {
            # Roll back in-memory XML paths for this ROM if saving/creation failed.
            if (-not $xmlCommittedForFile -and (Test-Path -LiteralPath $targetZip -PathType Leaf)) { Remove-Item -LiteralPath $targetZip -Force -ErrorAction SilentlyContinue }
            if (-not $xmlCommittedForFile) {
                foreach ($pathNode in $matchingNodes) {
                    $oldName = [System.IO.Path]::GetFileNameWithoutExtension([string]$file.Name) + [string]$file.Extension
                    if ([System.IO.Path]::IsPathRooted([string]$pathNode.InnerText)) { $pathNode.InnerText = $file.FullName }
                    elseif ([string]$pathNode.InnerText -match '^\./') { $pathNode.InnerText = './' + $oldName }
                    elseif ([string]$pathNode.InnerText -match '^\.\\') { $pathNode.InnerText = '.\' + $oldName }
                    else { $pathNode.InnerText = $oldName }
                }
            }
            if (Test-Path -LiteralPath $tempZip) { Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue }
            if (-not (Test-Path -LiteralPath $file.FullName -PathType Leaf) -and (Test-Path -LiteralPath $targetZip -PathType Leaf)) {
                # Extra guard: restore source from the tested archive if deletion
                # happened but a later command reported an error.
                try { & $sevenZip e -y -bd (('-o' + $file.DirectoryName)) $targetZip $file.Name | Out-Null } catch { }
            }
            $failed++
            $line = "FAILED | $($file.FullName) | $($_.Exception.Message)"
            Write-Host $line; Add-Content -LiteralPath $logPath -Value $line -ErrorAction SilentlyContinue
        }
        $done = $completed + $skipped + $failed
        $pct = [int][Math]::Min(99, [Math]::Round(($done / [double]$total) * 100))
        Update-Stage 3 $pct "$completed compressed, $skipped skipped, $failed failed."
    }

    $summary = "Stage 3 complete: compressed=$completed, skipped=$skipped, failed=$failed, directories=$directoryConverted, archive conversions=$archiveConverted, XML paths updated=$xmlUpdates, net bytes saved=$savedBytes."
    Write-Host $summary
    Add-Content -LiteralPath $logPath -Value $summary -ErrorAction SilentlyContinue
    Add-Content -LiteralPath $logPath -Value ("Finished: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')") -ErrorAction SilentlyContinue
    # Cache a bounded sample of matching result lines in the reusable sidecar.
    # The complete, unabridged log is still retained on disk. Materializing every
    # matching line here duplicated a potentially huge Stage 3 log in memory,
    # then ConvertTo-Json created another large string copy.
    Write-Host "Stage 3 post-processing: collecting a bounded sidecar result sample..."
    $logResults = New-Object System.Collections.ArrayList
    $stage3Reader = $null
    try {
        # Stream one line at a time. Avoid "(Get-Content ...)" here because
        # parenthesized output can materialize the entire log as an array.
        $stage3Reader = New-Object System.IO.StreamReader($logPath)
        while (($logLine = $stage3Reader.ReadLine()) -ne $null) {
            if ($logLine -match '^(ZIP SAMPLE|COMPRESSED|DIRECTORY CANDIDATE|DIRECTORY COMPRESSED|DIRECTORY COMPRESSION FAILED|ARCHIVE CONVERTED|ARCHIVE CONVERSION FAILED|REPACKED|ALREADY EFFICIENT|SKIP|FAILED|ZIP REPACK FAILED|XML BACKUP|Stage 3 complete:)') {
                if ($logResults.Count -lt 2000) { [void]$logResults.Add([string]$logLine) }
            }
        }
    } catch { Write-Host "Stage 3 sidecar sample warning: $($_.Exception.Message)" }
    finally { if ($null -ne $stage3Reader) { $stage3Reader.Dispose() } }
    Write-Host "Stage 3 post-processing: writing reusable sidecar ($($logResults.Count) cached result lines)..."
    Write-RccuStageSidecar 3 ([pscustomobject]@{Stage=3;Version=$script:RccuVersion;Root=$SystemRoot;Completed=($failed -eq 0 -and -not $script:StopRequested -and -not $script:ScanOnlyMode);ScanOnly=[bool]$script:ScanOnlyMode;InputFingerprint=$inputFingerprint;Summary=$summary;Compressed=$completed;DirectoriesConverted=$directoryConverted;ArchivesConverted=$archiveConverted;XmlPathsUpdated=$xmlUpdates;Skipped=$skipped;Failed=$failed;SavedBytes=$savedBytes;Results=@($logResults)})
    Write-Host "Stage 3 post-processing: sidecar write returned; updating stage status..."
    Update-Stage 3 100 $summary
    return (-not $script:StopRequested)
}

function Test-StageSelected {
    param([int]$Number)
    if (-not $script:Stages.ContainsKey($Number)) { return $false }
    return [bool]$script:Stages[$Number].Run.Checked
}


$script:OutputFileLinks = New-Object System.Collections.ArrayList
$script:OutputLogBuffer = New-Object System.Collections.ArrayList

function Get-OutputFileLinkCandidates {
    param([string]$Line)

    $result = New-Object System.Collections.ArrayList
    if ([string]::IsNullOrEmpty($Line)) {
        return @()
    }

    # Absolute Windows paths.  The pipe character is deliberately excluded
    # because the utility uses "|" as a readable field separator in output.
    $absolutePattern = '(?<path>[A-Za-z]:\\[^<>:"|?*\r\n]+)'
    foreach ($match in [System.Text.RegularExpressions.Regex]::Matches($Line,$absolutePattern)) {
        $candidate = $match.Groups["path"].Value.Trim()
        $candidate = $candidate.TrimEnd([char[]]@('.',',',';'))
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            [void]$result.Add(
                [PSCustomObject]@{
                    Start = $match.Groups["path"].Index
                    Length = $candidate.Length
                    Path = [System.IO.Path]::GetFullPath($candidate)
                }
            )
        }
    }

    # Relative RetroBat paths and recognized media paths.  Resolve them
    # against the selected RetroBat root before making them clickable.
    $relativePattern = '(?<path>(?:\./|\.\\|images[\\/]|media[\\/]|box2dback[\\/]|box2dfront[\\/]|box2dside[\\/]|box3d[\\/]|boxtexture[\\/]|fanart[\\/]|manual[\\/]|manuals[\\/]|videos[\\/]|marquee[\\/]|thumbnail[s]?[\\/]|thumb[\\/]|snap[s]?[\\/]|title[s]?[\\/]|cover[s]?[\\/]|back[\\/]|front[\\/]|clearlogo[\\/]|logo[s]?[\\/]|mix(?:image|images)?[\\/]|artwork[\\/]|maps?[\\/]|bezel[s]?[\\/]|overlay[s]?[\\/]|texture[s]?[\\/]|shader[s]?[\\/]|wheel(?:carbon|steel)?[\\/]|screenmarquee(?:small)?[\\/]|screenshot(?:lille)?[\\/]|skraper[\\/]|steamgrid[\\/]|support(?:texture)?[\\/])[^|<>?\r\n]+)'
    foreach ($match in [System.Text.RegularExpressions.Regex]::Matches($Line,$relativePattern,[System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
        $candidate = $match.Groups["path"].Value.Trim()
        $candidate = $candidate.TrimEnd([char[]]@('.',',',';'))
        $candidate = $candidate.Trim()

        $resolved = $null
        try {
            $resolved = Resolve-XmlPath $candidate
        }
        catch {
            $resolved = $null
        }

        if ($null -ne $resolved -and (Test-Path -LiteralPath $resolved -PathType Leaf)) {
            [void]$result.Add(
                [PSCustomObject]@{
                    Start = $match.Groups["path"].Index
                    Length = $candidate.Length
                    Path = [System.IO.Path]::GetFullPath($resolved)
                }
            )
        }
    }

    # De-duplicate overlapping candidates and prefer the longest valid path.
    return @(
        $result |
        Sort-Object Start,@{Expression={$_.Length};Descending=$true} |
        ForEach-Object {
            $candidate = $_
            $overlap = $false

            foreach ($existing in @($result | Where-Object { $_ -ne $candidate })) {
                if (
                    $candidate.Start -lt ($existing.Start + $existing.Length) -and
                    $existing.Start -lt ($candidate.Start + $candidate.Length)
                ) {
                    if ($existing.Length -ge $candidate.Length) {
                        $overlap = $true
                        break
                    }
                }
            }

            if (-not $overlap) {
                $candidate
            }
        } |
        Sort-Object Start
    )
}

function Open-OutputFilePath {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return
    }

    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            return
        }

        # Hand the file directly to the normal Windows shell association.
        # This is the same Windows-level behavior used when a full file path
        # is entered into Explorer's address bar and opened.
        Start-Process -FilePath $Path | Out-Null
    }
    catch {
        try {
            # Fallback only: ask Explorer to open the file.
            [System.Diagnostics.Process]::Start(
                "explorer.exe",
                ('"{0}"' -f $Path)
            ) | Out-Null
        }
        catch {
        }
    }
}

function Get-OutputLinkAtPosition {
    param([int]$CharacterIndex)

    foreach ($link in @($script:OutputFileLinks)) {
        if (
            $CharacterIndex -ge $link.Start -and
            $CharacterIndex -lt ($link.Start + $link.Length)
        ) {
            return $link
        }
    }

    return $null
}

function Trim-OutputPaneHistory {
    # Bound live UI history without stealing the viewport or selection. The
    # complete log is still written to disk; this only trims old displayed text.
    if ($null -eq $OutputBox -or $OutputBox.IsDisposed) { return }
    if ($OutputBox.TextLength -le 750000) { return }

    $targetLength = 600000
    $trimCount = $OutputBox.TextLength - $targetLength
    $currentText = $OutputBox.Text
    $newline = $currentText.IndexOf("`n", $trimCount)
    if ($newline -ge 0) { $trimCount = $newline + 1 }
    if ($trimCount -le 0) { return }

    $firstVisibleLine = 0
    $savedSelectionStart = $OutputBox.SelectionStart
    $savedSelectionLength = $OutputBox.SelectionLength
    try {
        $firstVisibleLine = [int][RCCURichEditApi]::SendMessage(
            $OutputBox.Handle,
            [RCCURichEditApi]::EM_GETFIRSTVISIBLELINE,
            [IntPtr]::Zero,
            [IntPtr]::Zero
        )
    } catch { }

    # Count removed visual lines without creating a large Split() array.
    $removedLines = 0
    for ($i = 0; $i -lt $trimCount; $i++) {
        if ($currentText[$i] -eq "`n") { $removedLines++ }
    }

    $OutputBox.Select(0, $trimCount)
    $OutputBox.SelectedText = ''

    # Update link positions to match the shortened text.
    for ($i = $script:OutputFileLinks.Count - 1; $i -ge 0; $i--) {
        $link = $script:OutputFileLinks[$i]
        if (($link.Start + $link.Length) -le $trimCount -or $link.Start -lt $trimCount) {
            $script:OutputFileLinks.RemoveAt($i)
        }
        else {
            $link.Start = [int]($link.Start - $trimCount)
        }
    }

    # Restore the selected text where possible, then restore the viewport last;
    # RichTextBox.Select() can otherwise scroll the caret back into view.
    $newSelectionStart = [int][math]::Max(0,$savedSelectionStart - $trimCount)
    $newSelectionStart = [int][math]::Min($newSelectionStart,$OutputBox.TextLength)
    $newSelectionLength = [int][math]::Min($savedSelectionLength,[math]::Max(0,$OutputBox.TextLength - $newSelectionStart))
    $OutputBox.Select($newSelectionStart,$newSelectionLength)
    $currentFirst = [int][RCCURichEditApi]::SendMessage(
        $OutputBox.Handle,
        [RCCURichEditApi]::EM_GETFIRSTVISIBLELINE,
        [IntPtr]::Zero,
        [IntPtr]::Zero
    )
    $targetFirst = [int][math]::Max(0,$firstVisibleLine - $removedLines)
    $delta = $targetFirst - $currentFirst
    if ($delta -ne 0) {
        [void][RCCURichEditApi]::SendMessage(
            $OutputBox.Handle,
            [RCCURichEditApi]::EM_LINESCROLL,
            [IntPtr]::Zero,
            [IntPtr]$delta
        )
    }
}

function Append-OutputPane {
    param([string]$Text)

    if ($null -eq $OutputBox -or $OutputBox.IsDisposed) { return }

    # Freeze painting while the text, path highlighting, caret and viewport
    # are updated. RichTextBox.Select() scrolls the caret into view, so the
    # viewport must be restored AFTER restoring the user's selection.
    $handle = $OutputBox.Handle
    $redrawDisabled = $false
    try {
        [void][RCCURichEditApi]::SendMessage($handle, 0x000B, [IntPtr]::Zero, [IntPtr]::Zero) # WM_SETREDRAW(FALSE)
        $redrawDisabled = $true

        Trim-OutputPaneHistory

        $savedFirstLine = 0
        $wasFollowingBottom = $true
        $savedSelectionStart = $OutputBox.SelectionStart
        $savedSelectionLength = $OutputBox.SelectionLength
        try {
            $savedFirstLine = [int][RCCURichEditApi]::SendMessage(
                $handle,
                [RCCURichEditApi]::EM_GETFIRSTVISIBLELINE,
                [IntPtr]::Zero,
                [IntPtr]::Zero
            )
            $bottomPoint = [System.Drawing.Point]::new(2,[int][math]::Max(2,$OutputBox.ClientSize.Height - 4))
            $bottomChar = $OutputBox.GetCharIndexFromPosition($bottomPoint)
            $bottomLine = $OutputBox.GetLineFromCharIndex($bottomChar)
            $lastLine = [math]::Max(0,$OutputBox.GetLineFromCharIndex([math]::Max(0,$OutputBox.TextLength - 1)))
            # Follow only when the viewport is genuinely at the end. A user
            # who has scrolled upward keeps that reading position as output arrives.
            $wasFollowingBottom = ($bottomLine -ge ($lastLine - 1))
        }
        catch { $wasFollowingBottom = $true }

        $line = [string]$Text
        $color = [System.Drawing.Color]::WhiteSmoke
        if ($line -match 'FATAL|FAILED|ERROR') { $color = [System.Drawing.Color]::LightCoral }
        elseif ($line -match 'DELETED|DELETE|REMOVING|REMOVED') { $color = [System.Drawing.Color]::Orange }
        elseif ($line -match 'ADDED|Added|COMPLETE|CLEAN|PROMOTION COMPLETE') { $color = [System.Drawing.Color]::LightGreen }
        elseif ($line -match 'STAGE|====') { $color = [System.Drawing.Color]::DeepSkyBlue }
        elseif ($line -match 'SKIP|SKIPPED|KEPT') { $color = [System.Drawing.Color]::Khaki }

        $hasPossiblePath = ($line -match '[A-Za-z]:\\')
        $lineStart = $OutputBox.TextLength
        $OutputBox.SelectionStart = $lineStart
        $OutputBox.SelectionLength = 0
        $OutputBox.SelectionColor = $color
        $OutputBox.SelectionFont = $script:RccuOutputFont
        $OutputBox.AppendText($line + [Environment]::NewLine)

        if ($hasPossiblePath) {
            $candidates = @(Get-OutputFileLinkCandidates $line)
            foreach ($candidate in $candidates) {
                $absoluteStart = $lineStart + [int]$candidate.Start
                $absoluteLength = [int]$candidate.Length
                if ($absoluteLength -le 0) { continue }

                [void]$script:OutputFileLinks.Add([PSCustomObject]@{
                    Start = $absoluteStart
                    Length = $absoluteLength
                    Path = $candidate.Path
                })
                $OutputBox.Select($absoluteStart,$absoluteLength)
                $OutputBox.SelectionColor = [System.Drawing.Color]::DeepSkyBlue
                $OutputBox.SelectionFont = $script:RccuOutputLinkFont
            }
        }

        if ($wasFollowingBottom) {
            $OutputBox.SelectionStart = $OutputBox.TextLength
            $OutputBox.SelectionLength = 0
            $OutputBox.ScrollToCaret()
        }
        else {
            # Restore selection first. Select() may itself scroll; restore the
            # viewport LAST so the user's chosen reading position wins.
            $selectionStart = [int][math]::Min($savedSelectionStart,$OutputBox.TextLength)
            $selectionLength = [int][math]::Min($savedSelectionLength,[math]::Max(0,$OutputBox.TextLength - $selectionStart))
            $OutputBox.Select($selectionStart,$selectionLength)
            $currentFirst = [int][RCCURichEditApi]::SendMessage(
                $handle,
                [RCCURichEditApi]::EM_GETFIRSTVISIBLELINE,
                [IntPtr]::Zero,
                [IntPtr]::Zero
            )
            $delta = $savedFirstLine - $currentFirst
            if ($delta -ne 0) {
                [void][RCCURichEditApi]::SendMessage(
                    $handle,
                    [RCCURichEditApi]::EM_LINESCROLL,
                    [IntPtr]::Zero,
                    [IntPtr]$delta
                )
            }
        }
    }
    catch {
        # Output must never interrupt the cleanup pipeline if a UI update fails.
        try { Microsoft.PowerShell.Utility\Write-Host "Output window update warning: $($_.Exception.Message)" } catch { }
    }
    finally {
        if ($redrawDisabled -and -not $OutputBox.IsDisposed) {
            [void][RCCURichEditApi]::SendMessage($handle, 0x000B, [IntPtr]::new(1), [IntPtr]::Zero) # WM_SETREDRAW(TRUE)
            $OutputBox.Invalidate()
            $OutputBox.Update()
        }
    }
}

function Write-Host {
    param([Parameter(ValueFromRemainingArguments=$true)][object[]]$Object)
    $text = ($Object | ForEach-Object { [string]$_ }) -join ' '
    Microsoft.PowerShell.Utility\Write-Host -Object $text
    Append-OutputPane $text
    [void]$script:OutputLogBuffer.Add($text)
    if ($script:OutputLogBuffer.Count -ge 20) {
        [System.IO.File]::AppendAllText($OutputLog, (($script:OutputLogBuffer -join [Environment]::NewLine) + [Environment]::NewLine))
        $script:OutputLogBuffer.Clear()
    }

    # Do not repaint the entire WinForms surface for every console line.
    # Eight lines is frequent enough for normal output while avoiding the
    # pathological slowdown caused by hundreds/thousands of synchronous paints.
    $script:RccuOutputUiCounter++
    if ($script:RccuOutputUiCounter -ge 8 -or $text -match 'STAGE|ERROR|STOPPED|FINISHED|PROCESSING ROOT') {
        $script:RccuOutputUiCounter = 0
        [System.Windows.Forms.Application]::DoEvents()
    }
}

function Write-Log {
    param(
        [string]$File,
        [string]$Text
    )

    Add-Content -LiteralPath $File -Value $Text
}

function Flush-RccuOutputLog {
    if ($null -eq $script:OutputLogBuffer -or $script:OutputLogBuffer.Count -eq 0) { return }
    if ([string]::IsNullOrWhiteSpace($OutputLog)) { return }
    [System.IO.File]::AppendAllText($OutputLog, (($script:OutputLogBuffer -join [Environment]::NewLine) + [Environment]::NewLine))
    $script:OutputLogBuffer.Clear()
}

function Get-RccuNameWithoutKnownExtension {
    param([AllowNull()][string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) { return "" }

    # Matching helpers receive both real filenames (e.g. "Game.chd") and
    # already-extensionless title stems (e.g. "J.League Virtual Stadium").
    # Path.GetFileNameWithoutExtension() is unsafe for the latter because it
    # treats the final period in a dotted title as an extension separator.
    # Strip only a recognized media/ROM extension and preserve all other dots.
    # Do not treat one-letter .o as an extension here: this helper also receives
    # extensionless title stems, and that would truncate dotted titles such as
    # H.E.R.O to H.E.R. Keep other supported extensions intact.
    $n = [string]$Name
    try { $n = [System.IO.Path]::GetFileName($n) } catch { }

    # Legacy RCCU classification prefixes are not part of the title. Accept
    # both the English ZZZ(notgame): form and the French pasdejeu variant,
    # including variants with/without separators, before generating match keys.
    $n = $n -replace '(?i)^\s*ZZZ\(notgame\)\s*:?\s*(?:pas[\s_-]*de[\s_-]*jeu\s*:?\s*)?',''

    $n = $n -replace '(?i)\.(?:chd|iso|cue|bin|zip|7z|rar|rom|nes|sfc|smc|gba|gbc|gb|n64|z64|v64|cdi|gdi|wbfs|rvz|wia|gcm|xiso|pbp|pkg|elf|dol|wad|cia|3ds|nds|nsp|xci|m3u|mds|mdf|cso|zso|jso|pce|sgx|sms|gg|gen|md|32x|a26|a52|a78|lnx|jag|3do|adf|d64|d71|d81|tap|tzx|cas|dsk|prg|crt|p|tap|png|jpe?g|webp|bmp|gif|tiff?|pdf|mp4|m4v|mkv|avi|mov|webm|mpg|mpeg|flv|ogv|wmv|ts|m2ts|3gp|exe|xml|txt|json)$',''
    return $n
}

function Get-NormalName {
    param(
        [string]$Name
    )

    $n = Get-RccuNameWithoutKnownExtension $Name

    do {
        $old = $n

        # Remove common region/revision/release tags for matching only.
        # If this collapses two different ROMs to one key, the audit reports
        # the result as multiple possible matches instead of guessing.
        $n = $n -replace '\s*\((?:USA|U|Europe|EUR|World|Japan|J|Korea|K|Australia|Asia|Canada|France|Germany|Spain|Italy|Brazil)\)\s*',' '
        $n = $n -replace '\s*\((?:Rev\s*[A-Z0-9]+|v?\d+(?:\.\d+)*|Beta|Demo|Sample|Proto(?:type)?|Unl)\)\s*',' '
        $n = $n -replace '\s*\[a\d*\]\s*',' '
        $n = $n -replace '\s*\[b\d*\]\s*',' '
        $n = $n -replace '\s*\[p\]\s*',' '
        $n = $n -replace '\s*\[proto(?:type)?\]\s*',' '

        # Trailing TOSEC-style release flags are metadata, not part of the
        # game title.  Examples include (AGA), (SW), (PD), (M), etc.
        # Only short all-caps flag groups at the END are removed, so real
        # title/developer groups such as (Burlock, Craig) remain untouched.
        $n = $n -replace '\s*\([A-Z]{1,5}\d{0,2}\)\s*$',' '

        # Trailing square-bracket release/dump tags are likewise metadata.
        # For matching purposes, any final [...] group is ignored.  This does
        # not alter the actual filename on disk.
        $n = $n -replace '\s*\[[^\]]*\]\s*$',' '

        $n = $n.Trim()

    } while ($n -ne $old)

    return $n.ToLowerInvariant()
}

function Get-NormalizedGameListName {
    param(
        [string]$Name
    )

    $n = [System.IO.Path]::GetFileNameWithoutExtension($Name)

    do {
        $old = $n

        # Remove common ROM region/release clutter while keeping the actual game title.
        $n = $n -replace '\s*\((?:USA|U|Europe|EUR|World|Japan|J|Korea|K|Australia|Asia|Canada|France|Germany|Spain|Italy|Brazil|En|EnFr|Fr|De|Es|It)\)\s*',' ' -replace '\s*\[(?:USA|U|Europe|EUR|World|Japan|J|Korea|K|Australia|Asia|Canada|France|Germany|Spain|Italy|Brazil|En|EnFr|Fr|De|Es|It)\]\s*',' '
        $n = $n -replace '\s*\((?:Rev\s*[A-Z0-9]+|v?\d+(?:\.\d+)*|Beta|Demo|Sample|Proto(?:type)?)\)\s*',' '
        $n = $n -replace '\s*\[(?:a\d*|b\d*|p|proto(?:type)?)\]\s*',' '
        $n = $n -replace '\s{2,}',' '
        $n = $n.Trim(' ','.','-','_')
    } while ($n -ne $old)

    return $n
}

function Get-RccuDisplayGameTitle {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) { return '(unknown)' }

    # Display-only title casing. The underlying ROM/XML names are never changed.
    # Rebuild every alphabetic word so completely lower-case scraped names are
    # displayed correctly, while common connector words remain lower-case.
    $smallWords = @('a','an','and','as','at','by','for','from','in','into','of','on','or','the','to','with')
    $text = [string]$Name
    $matches = [regex]::Matches($text, "[A-Za-zÀ-ÖØ-öø-ÿ0-9]+(?:['’][A-Za-zÀ-ÖØ-öø-ÿ0-9]+)*")
    if ($matches.Count -eq 0) { return $text }

    $sb = New-Object System.Text.StringBuilder
    $cursor = 0
    $wordIndex = 0
    foreach ($m in $matches) {
        [void]$sb.Append($text.Substring($cursor, $m.Index - $cursor))
        $word = $m.Value
        $lower = $word.ToLowerInvariant()
        $before = $text.Substring(0,$m.Index)
        $afterComma = $before -match ',\s*$'

        # Preserve genuinely all-caps/acronym tokens supplied by the source.
        $isExplicitCaps = $word -cmatch '^[A-Z0-9]{2,}(?:[+&./:_-][A-Z0-9]+)*$'
        if ($isExplicitCaps) {
            $displayWord = $word
        }
        elseif ($wordIndex -eq 0 -or $afterComma -or ($m.Index -gt 0 -and $text.Substring($m.Index-1,1) -match '[\(\[\{]')) {
            $displayWord = $word.Substring(0,1).ToUpperInvariant() + $word.Substring(1).ToLowerInvariant()
        }
        elseif ($smallWords -contains $lower) {
            $displayWord = $lower
        }
        else {
            $displayWord = $word.Substring(0,1).ToUpperInvariant() + $word.Substring(1).ToLowerInvariant()
        }
        [void]$sb.Append($displayWord)
        $cursor = $m.Index + $m.Length
        $wordIndex++
    }
    if ($cursor -lt $text.Length) { [void]$sb.Append($text.Substring($cursor)) }
    return $sb.ToString()
}
function Save-NormalizedGameList {
    param(
        [string]$OutputPath
    )

    $games = New-Object System.Collections.ArrayList
    foreach ($gameFile in @(Get-GameFiles)) {
        if ($null -eq $gameFile) { continue }
        $name = Get-NormalizedGameListName ([string]$gameFile.Name)
        if (-not [string]::IsNullOrWhiteSpace($name)) {
            $games.Add($name)
        }
    }

    $sorted = @($games | Sort-Object -Unique)
    $header = @("RCCU NORMALIZED GAME LIST","Date Scanned: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))","System: $Root","Games: $($sorted.Count)","","[GAME LIST]")
    Set-Content -LiteralPath $OutputPath -Value ($header + $sorted) -Encoding UTF8
    Write-Host "Normalized game list saved: $OutputPath"
    Write-Host "Normalized game titles: $($sorted.Count)"
}

function Get-RelativePath {
    param(
        [string]$Base,
        [string]$Full
    )

    $baseUri = New-Object System.Uri(($Base.TrimEnd('\') + '\'))
    $fullUri = New-Object System.Uri($Full)

    $relative = $baseUri.MakeRelativeUri($fullUri).ToString()

    return [System.Uri]::UnescapeDataString($relative).Replace('\','/')
}

function Load-XmlSafe {
    param(
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return $null
    }

    $XmlText = [System.IO.File]::ReadAllText(
        $Path,
        [System.Text.Encoding]::UTF8
    ).TrimStart([char]0xFEFF)

    return [xml]$XmlText
}

function Save-XmlSafe {
    param(
        [xml]$Xml,
        [string]$Path
    )

    if ($null -eq $Xml -or $null -eq $Xml.DocumentElement) {
        throw "Cannot save XML because the XML document has no document root."
    }

    $tempPath = "$Path.tmp"
    $writer = $null

    try {
        if (Test-Path -LiteralPath $tempPath) {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }

        $settings = New-Object System.Xml.XmlWriterSettings
        $settings.Encoding = New-Object System.Text.UTF8Encoding($false)
        $settings.Indent = $true
        $settings.OmitXmlDeclaration = $false

        $writer = [System.Xml.XmlWriter]::Create($tempPath, $settings)
        $Xml.Save($writer)
        $writer.Flush()
        $writer.Close()
        $writer.Dispose()
        $writer = $null

        if (-not (Test-Path -LiteralPath $tempPath -PathType Leaf)) {
            throw "Temporary XML file was not created."
        }

        $tempXml = Load-XmlSafe $tempPath
        if ($null -eq $tempXml -or $null -eq $tempXml.DocumentElement) {
            throw "Temporary XML validation failed."
        }

        $tempGameCount = @(Get-XmlGameNodes $tempXml).Count
        $sourceGameCount = @(Get-XmlGameNodes $Xml).Count

        if ($sourceGameCount -eq 0) {
            throw "XML save validation failed: refusing to save an XML document containing 0 game entries."
        }

        if ($tempGameCount -ne $sourceGameCount) {
            throw "XML save validation failed: source had $sourceGameCount game entries but temporary file has $tempGameCount."
        }

        Move-Item -LiteralPath $tempPath -Destination $Path -Force
    }
    finally {
        if ($writer) {
            try { $writer.Close() } catch { }
            try { $writer.Dispose() } catch { }
        }

        if (Test-Path -LiteralPath $tempPath) {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-XmlGameNodes {
    param(
        [xml]$Xml
    )

    if ($null -eq $Xml -or $null -eq $Xml.DocumentElement) {
        return @()
    }

    # RetroBat XML is normally <gameList><game>...</game></gameList>.
    # Use a case-insensitive local-name test so harmless XML naming/namespace
    # differences do not make real game entries disappear.
    $nodes = @(
        $Xml.DocumentElement.SelectNodes(
            "./*[translate(local-name(),'ABCDEFGHIJKLMNOPQRSTUVWXYZ','abcdefghijklmnopqrstuvwxyz')='game']"
        )
    )

    # If an XML uses an additional wrapper around the game entries, accept
    # descendant <game> nodes as a compatibility fallback.
    if ($nodes.Count -eq 0) {
        $nodes = @(
            $Xml.SelectNodes(
                "//*[translate(local-name(),'ABCDEFGHIJKLMNOPQRSTUVWXYZ','abcdefghijklmnopqrstuvwxyz')='game']"
            )
        )
    }

    return @($nodes)
}

function Resolve-XmlPath {
    param(
        [string]$XmlPath
    )

    if ([string]::IsNullOrWhiteSpace($XmlPath)) {
        return $null
    }

    $value = $XmlPath.Trim()

    # RetroBat normally stores paths as ./filename.ext.
    # Treat the XML path literally and resolve it relative to the folder
    # containing this script/gamelist.xml, not the PowerShell working directory.
    $value = $value -replace '/', '\'

    if ($value.StartsWith('./')) {
        $value = $value.Substring(2)
    }
    elseif ($value.StartsWith('.\')) {
        $value = $value.Substring(2)
    }

    if ([System.IO.Path]::IsPathRooted($value)) {
        return [System.IO.Path]::GetFullPath($value)
    }

    return [System.IO.Path]::GetFullPath((Join-Path $Root $value))
}

function Get-XmlNodeText {
    param(
        $Node,
        [string]$Name
    )

    if ($null -eq $Node) {
        return ""
    }

    $child = $Node.SelectSingleNode("./*[local-name()='$Name']")

    if ($null -eq $child) {
        return ""
    }

    return [string]$child.InnerText
}

function Get-LooseName {
    param(
        [string]$Name
    )

    $n = Get-NormalName $Name
    return ($n -replace '[^a-z0-9]+','')
}

# Stage 4 -> XML move tracking.  Stage 4 may physically relocate media before
# gamelist_rccu.xml exists, so moves are recorded first and applied to the
# working XML immediately after the real gamelist.xml is copied.
$script:Stage4MediaMoves = @{}
$script:Stage4MediaMoveRecords = New-Object System.Collections.ArrayList
$script:Stage4XmlMoveLogLines = New-Object System.Collections.ArrayList

function Reset-Stage4MediaMoveTracking {
    $script:Stage4MediaMoves = @{}
    $script:Stage4MediaMoveRecords = New-Object System.Collections.ArrayList
    $script:Stage4XmlMoveLogLines = New-Object System.Collections.ArrayList
}

function Register-Stage4MediaMove {
    param(
        [Parameter(Mandatory=$true)][string]$OldPath,
        [Parameter(Mandatory=$true)][string]$NewPath
    )

    try {
        $oldFull = [System.IO.Path]::GetFullPath($OldPath).TrimEnd('\')
        $newFull = [System.IO.Path]::GetFullPath($NewPath).TrimEnd('\')
        $key = $oldFull.ToLowerInvariant()
        $script:Stage4MediaMoves[$key] = $newFull
        [void]$script:Stage4MediaMoveRecords.Add([PSCustomObject]@{
            OldPath = $oldFull
            NewPath = $newFull
        })
    }
    catch {
        # A move is only registered after the physical move succeeds.  Failure
        # to register a successful move is therefore surfaced to the caller.
        throw
    }
}

function Get-Stage4MovedPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    try {
        $key = [System.IO.Path]::GetFullPath($Path).TrimEnd('\').ToLowerInvariant()
        if ($script:Stage4MediaMoves.ContainsKey($key)) {
            return $script:Stage4MediaMoves[$key]
        }
    }
    catch { }
    return $null
}

function Apply-Stage4MediaMovesToXml {
    param([xml]$Xml)

    if ($null -eq $Xml -or $null -eq $Xml.DocumentElement) {
        return 0
    }
    if ($script:Stage4MediaMoves.Count -eq 0) {
        return 0
    }

    $updated = 0
    foreach ($game in @(Get-XmlGameNodes $Xml)) {
        foreach ($child in @($game.ChildNodes)) {
            if ($child.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
            $value = ([string]$child.InnerText).Trim()
            if (-not $value.StartsWith('./')) { continue }

            try {
                $oldFull = Resolve-XmlPath $value
                $newFull = Get-Stage4MovedPath $oldFull
                if ($null -eq $newFull) { continue }
                if (-not (Test-Path -LiteralPath $newFull -PathType Leaf)) { continue }

                $newRelative = './' + (Get-RelativePath $Root $newFull).Replace('\','/')
                if ($child.InnerText -ne $newRelative) {
                    $oldValue = $child.InnerText
                    $child.InnerText = $newRelative
                    $updated++
                    [void]$script:Stage4XmlMoveLogLines.Add("$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | UPDATED MOVED MEDIA | GAME=$($game.name) | TAG=<$($child.Name)> | OLD=$oldValue | NEW=$newRelative | REASON=Stage 4 physical media move")
                }
            }
            catch {
                # Leave anything that cannot be resolved exactly as-is.  Stage 11
                # will apply the same move map before considering removal.
            }
        }
    }

    return $updated
}

function Test-IsRccuRecoveryPath {
    param([Parameter(Mandatory=$true)][string]$Path)
    return ($Path -match '(?i)(^|\\)RCCU_RecycleBin(\\|$)')
}

function Test-IsRccuXmlNamedFile {
    param([System.IO.FileInfo]$File)
    if ($null -eq $File) { return $false }
    # Any filename containing the three-character sequence "xml" is metadata,
    # backup XML, or XML-related material -- never treat it as a game or media file.
    return ($File.Name -match '(?i)xml')
}

function Test-RccuTemporaryMediaPath {
    param([AllowNull()][string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    # Match the marker anywhere in a path or bare XML value. This intentionally
    # does not require a ./ prefix: malformed/legacy XML paths must not allow a
    # temporary image to masquerade as final media.
    return ($Path -match '(?i)\.RCCU(?:PngTemp|CropTemp)(?:\.|$)')
}

function Test-IsRccuGeneratedArtifact {
    param([System.IO.FileInfo]$File)
    if ($null -eq $File) { return $false }
    # Any filename containing 'xml' is XML/metadata-related and must never
    # be discovered as a game or media asset, regardless of extension.
    if ($File.Name -match '(?i)xml') { return $true }
    # Text files are reports, notes, manifests, or other non-media documents;
    # exclude every .txt file, not just the report naming patterns RCCU uses.
    if ($File.Extension -ieq '.txt') { return $true }
    # Exclude RCCU-authored logs and outputs regardless of their normal media
    # discovery role. Structured .rccu sidecars are excluded below as well.
    if ($File.Name -match '(?i)^RCCU_') { return $true }
    if ($File.Name -like '000-*.log') { return $true }
    # Never treat interrupted-operation temp images as media or game sources.
    # Keep them out of discovery so a crash cannot make RCCU attach a temp file.
    if (Test-RccuTemporaryMediaPath $File.Name) { return $true }
    # RCCU result sidecars are not RetroBat game/source files, including legacy
    # JSON sidecars created by older builds.
    if ($File.Extension -ieq '.rccu') { return $true }
    if ($File.Name -match '(?i)^000-RCCU-Stage\d{2}-Results\.json$') { return $true }
    if ($File.Name -match '(?i)^000-Stage[_-]?\d+_Results\.(?:json|rccu)$') { return $true }
    return $false
}

function Get-GameFiles {
    # A BIN/CUE disc image is represented in gamelist.xml by the CUE sheet.
    # The BIN is a payload file, not a second game.  When a matching CUE exists,
    # hide the BIN from game-entry, duplicate, and final-verification scans.
    # This prevents the normal "CUE + BIN" pair from becoming a duplicate or
    # from producing a false "game exists without an XML entry" error.
    return @(
        Get-ChildItem -LiteralPath $Root -File -ErrorAction SilentlyContinue |
        Where-Object {
            if (Test-IsRccuGeneratedArtifact $_) { return $false }

            if ($_.Extension -ieq '.bin') {
                $cuePath = [System.IO.Path]::ChangeExtension($_.FullName,'.cue')
                if (Test-Path -LiteralPath $cuePath -PathType Leaf) {
                    return $false
                }
            }

            return $true
        }
    )
}

function Show-YesNo {
    param(
        [string]$TitleText,
        [string]$Message
    )

    if ($script:ScanOnlyMode) {
        Write-Host "[SCAN ONLY] NO PROMPT -> $TitleText"
        return $false
    }

    if ($script:AutomaticYesAll) {
        Write-Host "[DANGER] AUTOMATIC: YES -> $TitleText"
        return $true
    }

    $result = [System.Windows.Forms.MessageBox]::Show(
        $Form,
        $Message,
        $TitleText,
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question
    )

    return ($result -eq [System.Windows.Forms.DialogResult]::Yes)
}

# ============================================================
# DELETE REVIEW DIALOG
# ============================================================

function Open-PathInExplorerHighlight {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) { return }

    try {
        $full = [System.IO.Path]::GetFullPath($Path)
    }
    catch {
        return
    }

    try {
        if (Test-Path -LiteralPath $full -PathType Leaf) {
            # /select makes Explorer open the containing directory and highlight
            # the exact file instead of merely opening the file itself.
            Start-Process -FilePath 'explorer.exe' -ArgumentList "/select,`"$full`"" | Out-Null
            return
        }

        if (Test-Path -LiteralPath $full -PathType Container) {
            Start-Process -FilePath 'explorer.exe' -ArgumentList "`"$full`"" | Out-Null
            return
        }

        $parent = Split-Path -LiteralPath $full -Parent
        if (-not [string]::IsNullOrWhiteSpace($parent) -and (Test-Path -LiteralPath $parent -PathType Container)) {
            Start-Process -FilePath 'explorer.exe' -ArgumentList "`"$parent`"" | Out-Null
        }
    }
    catch {
        Write-Host "Could not open Explorer for: $full"
        Write-Host $_.Exception.Message
    }
}

# ============================================================
# DELETE REVIEW DIALOG
# ============================================================

function Show-DeletionReviewDialog {
    param([string]$TitleText,[string]$IntroText,[array]$Items)

    if ($script:ScanOnlyMode) {
        Write-Host "[SCAN ONLY] No deletion dialog -> $TitleText ($($Items.Count) candidate(s))"
        return [pscustomobject]@{ Action="KEEP ALL"; Items=@() }
    }

    if ($script:AutomaticYesAll) {
        Write-Host "[DANGER] AUTOMATIC: RECYCLE ALL -> $TitleText ($($Items.Count) items)"
        return [pscustomobject]@{ Action="RECYCLE"; Items=@($Items | ForEach-Object {
            if ($_ -is [string]) { [string]$_ }
            elseif ($null -ne $_.RelativePath -and $null -ne $_.Reason) { "$($_.RelativePath) | $($_.Reason)" }
            else { [string]$_ }
        }) }
    }

    $form = New-Object System.Windows.Forms.Form
    $form.Icon = $script:RazorIcon
    $form.Text = $TitleText
    $form.Size = [System.Drawing.Size]::new(1060,780)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedSingle
    $form.MinimumSize = [System.Drawing.Size]::new(980,650)
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None

    $StageName = ([string]$StageName) -replace '_',' ' -replace '\s{2,}',' '
    $StageName = $StageName.Trim()
    $title = New-Object System.Windows.Forms.Label
    $title.Text = "Select files to delete"
    $title.Font = [System.Drawing.Font]::new("Segoe UI",14,[System.Drawing.FontStyle]::Bold)
    $title.Location = [System.Drawing.Point]::new(18,15)
    $title.Size = [System.Drawing.Size]::new(700,34)
    $title.AutoSize = $false
    $title.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $form.Controls.Add($title)

    $intro = New-Object System.Windows.Forms.Label
    $intro.Text = $IntroText
    $intro.Location = [System.Drawing.Point]::new(18,53)
    $intro.Size = [System.Drawing.Size]::new(1000,42)
    $intro.AutoSize = $false
    $intro.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $intro.AutoEllipsis = $true
    $form.Controls.Add($intro)

    $list = New-Object System.Windows.Forms.CheckedListBox
    $list.Location = [System.Drawing.Point]::new(18,104)
    $list.Size = [System.Drawing.Size]::new(1000,520)
    $list.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $list.CheckOnClick = $true
    $list.HorizontalScrollbar = $true
    $list.IntegralHeight = $false
    $list.ScrollAlwaysVisible = $true
    $list.Font = [System.Drawing.Font]::new("Segoe UI",11,[System.Drawing.FontStyle]::Regular,[System.Drawing.GraphicsUnit]::Point)
    $list.ItemHeight = 22

    # Keep the actual object/path beside each display row.  The visible text
    # can then be clicked to jump straight to the real file in Explorer.
    $rowItems = New-Object System.Collections.ArrayList

    foreach ($item in $Items) {
        if ($item -is [string]) {
            $display = [string]$item
            $path = $null
        }
        elseif ($null -ne $item.RelativePath) {
            $reason = if ($null -ne $item.Reason -and -not [string]::IsNullOrWhiteSpace([string]$item.Reason)) { " | $($item.Reason)" } else { "" }
            $display = "$($item.RelativePath)$reason"
            $path = if ($null -ne $item.FullPath -and -not [string]::IsNullOrWhiteSpace([string]$item.FullPath)) { [string]$item.FullPath } else { $null }
        }
        elseif ($null -ne $item.File) {
            $reason = if ($null -ne $item.Reason -and -not [string]::IsNullOrWhiteSpace([string]$item.Reason)) { " | $($item.Reason)" } else { "" }
            $display = "$($item.File.FullName)$reason"
            $path = [string]$item.File.FullName
        }
        else {
            $display = [string]$item
            $path = $null
        }

        [void]$rowItems.Add([pscustomobject]@{ Display=$display; Path=$path; Source=$item })
        [void]$list.Items.Add($display,$true)
    }
    $form.Controls.Add($list)

    $hint = New-Object System.Windows.Forms.Label
    $hint.Text = "Click the file text to open its folder in Explorer and highlight the file. Click the checkbox to select/deselect it."
    $hint.Font = [System.Drawing.Font]::new("Segoe UI",9,[System.Drawing.FontStyle]::Italic)
    $hint.Location = [System.Drawing.Point]::new(18,628)
    $hint.Size = [System.Drawing.Size]::new(700,24)
    $hint.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Bottom
    $form.Controls.Add($hint)

    $list.Add_MouseUp({
        param($sender,$e)
        if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }

        $index = $sender.IndexFromPoint($e.Location)
        if ($index -lt 0 -or $index -ge $rowItems.Count) { return }

        # Leave the checkbox itself for selection.  Clicking the filename area
        # opens Explorer without changing the checked state.
        if ($e.X -lt 24) { return }

        $target = [string]$rowItems[$index].Path
        if (-not [string]::IsNullOrWhiteSpace($target)) {
            Open-PathInExplorerHighlight $target
        }
    })

    $selectAll = New-Object System.Windows.Forms.Button
    $selectAll.Text = "SELECT ALL"
    $selectAll.Font = [System.Drawing.Font]::new("Segoe UI",10,[System.Drawing.FontStyle]::Regular)
    $selectAll.Location = [System.Drawing.Point]::new(18,660)
    $selectAll.Size = [System.Drawing.Size]::new(170,46)
    $selectAll.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $selectAll.AutoEllipsis = $false
    $selectAll.UseCompatibleTextRendering = $false
    $selectAll.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Bottom
    $selectAll.Add_Click({ for ($i=0;$i -lt $list.Items.Count;$i++) { $list.SetItemChecked($i,$true) } })
    $form.Controls.Add($selectAll)

    $selectNone = New-Object System.Windows.Forms.Button
    $selectNone.Text = "SELECT NONE"
    $selectNone.Font = [System.Drawing.Font]::new("Segoe UI",10,[System.Drawing.FontStyle]::Regular)
    $selectNone.Location = [System.Drawing.Point]::new(198,660)
    $selectNone.Size = [System.Drawing.Size]::new(170,46)
    $selectNone.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $selectNone.AutoEllipsis = $false
    $selectNone.UseCompatibleTextRendering = $false
    $selectNone.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Bottom
    $selectNone.Add_Click({ for ($i=0;$i -lt $list.Items.Count;$i++) { $list.SetItemChecked($i,$false) } })
    $form.Controls.Add($selectNone)

    $delete = New-Object System.Windows.Forms.Button
    $delete.Text = "RECYCLE"
    $delete.Font = [System.Drawing.Font]::new("Segoe UI",10,[System.Drawing.FontStyle]::Regular)
    $delete.Location = [System.Drawing.Point]::new(650,660)
    $delete.Size = [System.Drawing.Size]::new(230,46)
    $delete.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $delete.AutoEllipsis = $false
    $delete.UseCompatibleTextRendering = $false
    $delete.Anchor = (([System.Windows.Forms.AnchorStyles]::Right -bor [System.Windows.Forms.AnchorStyles]::Bottom))
    $delete.Add_Click({ $form.Tag = [pscustomobject]@{ Action="RECYCLE"; Items=@($list.CheckedItems) }; $form.Close() })
    $form.Controls.Add($delete)

    $skip = New-Object System.Windows.Forms.Button
    $skip.Text = "SKIP"
    $skip.Font = [System.Drawing.Font]::new("Segoe UI",10,[System.Drawing.FontStyle]::Regular)
    $skip.Location = [System.Drawing.Point]::new(890,660)
    $skip.Size = [System.Drawing.Size]::new(130,46)
    $skip.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $skip.AutoEllipsis = $false
    $skip.UseCompatibleTextRendering = $false
    $skip.Anchor = (([System.Windows.Forms.AnchorStyles]::Right -bor [System.Windows.Forms.AnchorStyles]::Bottom))
    $skip.Add_Click({ $form.Tag = [pscustomobject]@{ Action="SKIP"; Items=@() }; $form.Close() })
    $form.Controls.Add($skip)

    foreach ($button in @($selectAll,$selectNone,$delete,$skip)) {
        $button.AutoSize = $false
        $button.UseCompatibleTextRendering = $false
        $button.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    }

    $form.Add_Resize({
        $list.Height = [int][math]::Max(180, $form.ClientSize.Height - $list.Top - 98)
        $intro.Width = [int][math]::Max(300, $form.ClientSize.Width - 36)
        $list.Width = [int][math]::Max(300, $form.ClientSize.Width - 36)
        $hint.Top = $form.ClientSize.Height - 78
        $hint.Width = [int][math]::Max(300, $form.ClientSize.Width - 36)
        $bottom = $form.ClientSize.Height - $skip.Height - 18
        $skip.Left = $form.ClientSize.Width - $skip.Width - 18
        $skip.Top = $bottom
        $delete.Left = $skip.Left - $delete.Width - 10
        $delete.Top = $bottom
        $selectAll.Left = 18
        $selectAll.Top = $bottom
        $selectNone.Left = $selectAll.Left + $selectAll.Width + 10
        $selectNone.Top = $bottom
    })
    $form.Add_Shown({
        $bottom = $form.ClientSize.Height - $skip.Height - 18
        $skip.Left = $form.ClientSize.Width - $skip.Width - 18
        $skip.Top = $bottom
        $delete.Left = $skip.Left - $delete.Width - 10
        $delete.Top = $bottom
        $selectAll.Left = 18
        $selectAll.Top = $bottom
        $selectNone.Left = $selectAll.Left + $selectAll.Width + 10
        $selectNone.Top = $bottom
        [System.Windows.Forms.Application]::DoEvents()
    })

    $form.Add_FormClosing({ if ($null -eq $form.Tag) { $form.Tag = [pscustomobject]@{ Action="SKIP"; Items=@() } } })

    Set-WindowsThemeForForm $form

    # IMPORTANT: this review is intentionally modeless.  ShowDialog() made the
    # main RCCU window inaccessible while a deletion review was open.  Show()
    # lets the user click the original window, while the small DoEvents loop
    # keeps this function synchronous for the maintenance stage.
    $form.Show()
    $form.Activate()
    $form.BringToFront()

    while ($form.Visible) {
        [System.Windows.Forms.Application]::DoEvents()
        [System.Threading.Thread]::Sleep(25)
    }

    $result = $form.Tag
    $form.Dispose()
    return $result
}

# ============================================================
# STAGE 2 - DUPLICATE DIALOG
# ============================================================

function Show-DuplicateDialog {
    param(
        [Parameter(Mandatory=$true)][System.IO.FileInfo[]]$Files
    )

    $files = @($Files | Sort-Object LastWriteTime -Descending)

    $form = New-Object System.Windows.Forms.Form
    $form.Icon = $script:RazorIcon
    $form.Text = "Duplicate ROM Review"
    $form.Size = [System.Drawing.Size]::new(920,650)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedSingle
    $form.MinimumSize = [System.Drawing.Size]::new(760,520)
    $form.KeyPreview = $true
    $form.MaximizeBox = $false
    $form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
    $form.Tag = [pscustomobject]@{ Action="SKIP"; Files=@() }

    $title = New-Object System.Windows.Forms.Label
    $title.Text = if ($files.Count -eq 2) { "Duplicate ROMs found — select files to DELETE" } else { "Multiple duplicate ROMs found — select files to DELETE" }
    $title.Font = [System.Drawing.Font]::new("Segoe UI",14,[System.Drawing.FontStyle]::Bold)
    $title.Location = [System.Drawing.Point]::new(18,15)
    $title.Size = [System.Drawing.Size]::new(850,32)
    $form.Controls.Add($title)

    $info = New-Object System.Windows.Forms.Label
    $info.Text = "Newest copy starts unchecked. Check any copy you want RCCU to recycle. Nothing is deleted until you click DELETE or YES TO ALL."
    $info.Location = [System.Drawing.Point]::new(18,48)
    $info.Size = [System.Drawing.Size]::new(850,32)
    $form.Controls.Add($info)

    $list = New-Object System.Windows.Forms.CheckedListBox
    $list.Location = [System.Drawing.Point]::new(18,86)
    $list.Size = [System.Drawing.Size]::new(866,445)
    $list.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $list.CheckOnClick = $true
    $list.HorizontalScrollbar = $true
    $fileMap = @()

    foreach ($file in $files) {
        # Show only the filename so the user decides what to keep/delete from the checkbox state.
        [void]$list.Items.Add($file.Name, $false)
        $fileMap += $file
    }
    $form.Controls.Add($list)

    $delete = New-Object System.Windows.Forms.Button
    $delete.Text = "DELETE"
    $delete.Size = [System.Drawing.Size]::new(150,44)
    $delete.Location = [System.Drawing.Point]::new(18,555)
    $delete.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Bottom
    $delete.Add_Click({
        $selected = @()
        foreach ($checkedIndex in @($list.CheckedIndices)) {
            $candidate = $fileMap[[int]$checkedIndex]
            if ($candidate -ne $files[0]) { $selected += $candidate }
        }
        $form.Tag = [pscustomobject]@{ Action="DELETE"; Files=$selected }
        $form.Close()
    })
    $form.Controls.Add($delete)

    $yesAll = New-Object System.Windows.Forms.Button
    $yesAll.Text = "YES TO ALL"
    $yesAll.Size = [System.Drawing.Size]::new(150,44)
    $yesAll.Location = [System.Drawing.Point]::new(178,555)
    $yesAll.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Bottom
    $yesAll.Add_Click({
        $selected = @()
        foreach ($checkedIndex in @($list.CheckedIndices)) {
            $candidate = $fileMap[[int]$checkedIndex]
            if ($candidate -ne $files[0]) { $selected += $candidate }
        }
        $form.Tag = [pscustomobject]@{ Action="YES TO ALL"; Files=$selected }
        $form.Close()
    })
    $form.Controls.Add($yesAll)

    $noAll = New-Object System.Windows.Forms.Button
    $noAll.Text = "NO TO ALL"
    $noAll.Size = [System.Drawing.Size]::new(150,44)
    $noAll.Location = [System.Drawing.Point]::new(338,555)
    $noAll.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Bottom
    $noAll.Add_Click({ $form.Tag = [pscustomobject]@{ Action="NO TO ALL"; Files=@() }; $form.Close() })
    $form.Controls.Add($noAll)

    $skip = New-Object System.Windows.Forms.Button
    $skip.Text = "SKIP"
    $skip.Size = [System.Drawing.Size]::new(150,44)
    $skip.Location = [System.Drawing.Point]::new(498,555)
    $skip.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Bottom
    $skip.Add_Click({ $form.Tag = [pscustomobject]@{ Action="SKIP"; Files=@() }; $form.Close() })
    $form.Controls.Add($skip)

    $form.Add_KeyDown({
        param($sender,$e)
        if ($e.KeyCode -eq [System.Windows.Forms.Keys]::Escape) {
            $form.Tag = [pscustomobject]@{ Action="SKIP"; Files=@() }
            $form.Close()
        }
    })

    Set-WindowsThemeForForm $form
    $form.Show()
    $form.Activate()
    $form.BringToFront()
    while ($form.Visible) {
        [System.Windows.Forms.Application]::DoEvents()
        [System.Threading.Thread]::Sleep(25)
    }
    $result = $form.Tag
    $form.Dispose()
    return $result
}

# ============================================================
# STAGE 2 - DUPLICATE ROM REVIEW
# ============================================================

function Invoke-DuplicateReviewImportedGroups {
    param([array]$Groups)
    $yesToAll=$false; $noToAll=$false; $index=0; $total=$Groups.Count
    foreach($group in $Groups){
        if($script:StageSkipRequested[2]){Set-StageSkipped 2 'Stage 2 skipped by user while importing previous duplicate groups.';return $true}
        $index++; Update-Stage 2 ([int](($index/[double]$total)*100)) "Reviewing imported duplicate group $index of $total"
        $sorted=@($group.Value|Sort-Object LastWriteTime -Descending)
        Add-Content -LiteralPath $DuplicateLog -Value "IMPORTED GROUP $index/$total | KEY=$($group.Key) | FILES=$($sorted.Count)"
        $decision=$null
        if($script:AutomaticYesAll -or $yesToAll){$decision=[pscustomobject]@{Action='YES TO ALL';Files=@($sorted|Select-Object -Skip 1)}} elseif($noToAll){$decision=[pscustomobject]@{Action='NO TO ALL';Files=@()}}
        if($null -eq $decision){$decision=Show-DuplicateDialog -Files $sorted}
        Add-Content -LiteralPath $DuplicateLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | IMPORTED REVIEW | ACTION=$($decision.Action) | GROUP=$($sorted[0].Name) | SELECTED=$(@($decision.Files).Name -join '; ')"
        switch([string]$decision.Action){
            'DELETE' {foreach($f in @($decision.Files)){try{Move-FileToRecycleBin -Path $f.FullName;Add-Content -LiteralPath $DuplicateLog -Value "  RECYCLED: $($f.FullName)"}catch{Add-Content -LiteralPath $DuplicateLog -Value "  RECYCLE FAILED: $($f.FullName) | $($_.Exception.Message)"}}}
            'YES TO ALL' {$yesToAll=$true;foreach($f in @($decision.Files)){try{Move-FileToRecycleBin -Path $f.FullName;Add-Content -LiteralPath $DuplicateLog -Value "  RECYCLED: $($f.FullName)"}catch{Add-Content -LiteralPath $DuplicateLog -Value "  RECYCLE FAILED: $($f.FullName) | $($_.Exception.Message)"}}}
            'NO TO ALL' {$noToAll=$true}
        }
    }
    Add-Content -LiteralPath $DuplicateLog -Value "RESULT: IMPORTED REVIEW COMPLETED | Groups reviewed=$total"
    Update-Stage 2 100 "Imported duplicate review complete. $total group(s) reviewed."
    return $true
}

function Invoke-DuplicateReview {

    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 2 - DUPLICATE ROM REVIEW"
    Write-Host "============================================================"

    $previousChoice = Invoke-RccuStagePreviousDecision 2
    Set-Content -LiteralPath $DuplicateLog -Value "RCCU Stage 2 - Duplicate ROM Review - $(Get-Date)"
    Add-Content -LiteralPath $DuplicateLog -Value "Date Scanned: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))"
    Add-Content -LiteralPath $DuplicateLog -Value "System: $Root"
    Add-Content -LiteralPath $DuplicateLog -Value ""
    if ($previousChoice -eq 'YES') {
        $snap = Read-RccuStageSidecar 2
        if ($snap -and $null -ne $snap.PSObject.Properties['Groups']) {
            $importedGroups = New-Object System.Collections.ArrayList
            foreach($g in @($snap.Groups)) {
                $items=New-Object System.Collections.ArrayList
                foreach($rp in @($g.Files)) {
                    try { $fp=Join-Path $Root ([string]$rp); if(Test-Path -LiteralPath $fp -PathType Leaf){[void]$items.Add((Get-Item -LiteralPath $fp -Force))} } catch {}
                }
                if($items.Count -gt 1){[void]$importedGroups.Add([pscustomobject]@{Key=$g.Key;Value=@($items)})}
            }
            if($importedGroups.Count -gt 0){
                Add-Content -LiteralPath $DuplicateLog -Value "DATA SOURCE: IMPORTED PREVIOUS RCCU RESULTS"
                Write-Host "Imported $($importedGroups.Count) previous duplicate ROM group(s); no duplicate enumeration was performed."
                return (Invoke-DuplicateReviewImportedGroups -Groups @($importedGroups))
            }
            if (@($snap.Groups).Count -eq 0) {
                Add-Content -LiteralPath $DuplicateLog -Value "DATA SOURCE: IMPORTED PREVIOUS RCCU RESULTS"
                Add-Content -LiteralPath $DuplicateLog -Value "IMPORTED PREVIOUS RESULTS: duplicate group count=0; fresh enumeration skipped by user choice."
                Update-Stage 2 100 "Imported previous Stage 2 result: no duplicate ROM groups."
                return $true
            }
        }
        Write-Host "Previous Stage 2 report found, but no reusable group data is available. Running a fresh duplicate scan."
    }

    $files = @(Get-GameFiles)

    if ($files.Count -eq 0) {
        Write-Host "No root-level ROM files found."
        Add-Content -LiteralPath $DuplicateLog -Value 'RESULT: COMPLETED | No root-level ROM files found.'
        Write-RccuStageSidecar 2 ([pscustomobject]@{Stage=2;Version=$script:RccuVersion;Root=$Root;Groups=@()})
        Update-Stage 2 100 "No root-level ROM files found."
        return $true
    }

    # M3U playlists are valid when they correspond to a real game/source file.
    # Only unmatched M3Us remain eligible for the normal duplicate grouping.
    # This prevents a legitimate playlist from being treated as a duplicate ROM
    # merely because its basename matches the actual game it belongs to.
    $sourceKeys = @{}
    foreach ($sourceFile in @($files | Where-Object { $_.Extension -ine '.m3u' })) {
        $sourceKey = Get-NormalName $sourceFile.Name
        if (-not $sourceKeys.ContainsKey($sourceKey)) {
            $sourceKeys[$sourceKey] = $true
        }
    }

    $groups = @{}

    foreach ($file in $files) {

        if ($file.Extension -ieq '.m3u') {
            $m3uKey = Get-NormalName $file.Name
            if ($sourceKeys.ContainsKey($m3uKey)) {
                Add-Content -LiteralPath $DuplicateLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | IGNORE MATCHED M3U | $($file.FullName) | MATCH=$m3uKey"
                continue
            }
        }

        # Multi-disc / multi-disk filenames are not duplicate candidates.
        # A title such as "Game (Disc 1)" or "Game (Disk 2)" must never be
        # collapsed into a duplicate group with another disc.
        if ($file.Name -match '(?i)\b(?:disk|disc)\b') {
            Add-Content -LiteralPath $DuplicateLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | IGNORE DISK/DISC FILE | $($file.FullName)"
            continue
        }

        $key = Get-NormalName $file.Name

        if (-not $groups.ContainsKey($key)) {
            $groups[$key] = New-Object System.Collections.ArrayList
        }

        [void]$groups[$key].Add($file)
    }

    $duplicates = @(
        $groups.GetEnumerator() |
        Where-Object {
            $_.Value.Count -gt 1
        }
    )

    $total = $duplicates.Count
    Write-RccuStageSidecar 2 ([pscustomobject]@{Stage=2;Version=$script:RccuVersion;Created=(Get-Date);Root=$Root;Groups=@($duplicates | ForEach-Object { [pscustomobject]@{Key=[string]$_.Name;Files=@($_.Value | ForEach-Object { Get-RelativePath $Root $_.FullName })} })})

    if ($total -eq 0) {
        Write-Host "No duplicate ROM groups found."
        Add-Content -LiteralPath $DuplicateLog -Value 'RESULT: COMPLETED | Duplicate ROM groups found=0'
        Update-Stage 2 100 "No duplicate ROM groups found."
        return $true
    }

    Write-Host "Duplicate groups found: $total"

    $index = 0
    $yesToAll = $false
    $noToAll = $false

    foreach ($group in $duplicates) {

        if ($script:StageSkipRequested[2]) {
            Write-Host "Stage 2 skipped by user."
            Set-StageSkipped 2 "Stage 2 skipped by user. Remaining duplicate groups were not reviewed."
            return $true
        }

        $index++

        $percent = [int](($index / $total) * 100)

        Update-Stage 2 $percent "Reviewing duplicate group $index of $total"

        $sorted = @(
            $group.Value |
            Sort-Object LastWriteTime -Descending
        )

        if ($script:AutomaticYesAll -or $yesToAll) {
            # YES TO ALL means keep the newest copy and recycle every older duplicate
            # for this and all remaining duplicate groups.
            $decision = [pscustomobject]@{ Action="YES TO ALL"; Files=@($sorted | Select-Object -Skip 1) }
            Write-Host "[DANGER] YES TO ALL: KEEP NEWEST / RECYCLE $([math]::Max(0,$sorted.Count-1)) OLDER DUPLICATE(S)"
        }
        elseif ($noToAll) {
            $decision = [pscustomobject]@{ Action="NO TO ALL"; Files=@() }
            Write-Host "NO TO ALL: keeping this and all remaining duplicate groups."
        }
        else {
            $decision = $null
        }

        Write-Host ""
        Write-Host "Duplicate group: $($sorted.Count) files"
        foreach ($item in $sorted) { Write-Host "  $($item.FullName)" }

        if ($null -eq $decision) {
            $decision = Show-DuplicateDialog -Files $sorted
        }
        $time = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        $action = [string]$decision.Action
        $selectedFiles = @($decision.Files)

        Add-Content -LiteralPath $DuplicateLog -Value "$time | $action | GROUP=$($sorted[0].Name) | SELECTED=$($selectedFiles.Name -join '; ')"

        switch ($action) {
            "DELETE" {
                foreach ($fileToDelete in $selectedFiles) {
                    try {
                        Move-FileToRecycleBin -Path $fileToDelete.FullName
                        Write-Host "Recycled: $($fileToDelete.FullName)"
                    }
                    catch {
                        Write-Host "FAILED TO DELETE: $($fileToDelete.FullName)"
                        Write-Host $_.Exception.Message
                    }
                }
            }
            "YES TO ALL" {
                $yesToAll = $true
                foreach ($fileToDelete in $selectedFiles) {
                    try {
                        Move-FileToRecycleBin -Path $fileToDelete.FullName
                        Write-Host "Recycled: $($fileToDelete.FullName)"
                    }
                    catch {
                        Write-Host "FAILED TO DELETE: $($fileToDelete.FullName)"
                        Write-Host $_.Exception.Message
                    }
                }
            }
            "NO TO ALL" {
                $noToAll = $true
                Write-Host "Keeping this and all remaining duplicate groups."
            }
            "SKIP" { Write-Host "Skipped duplicate group." }
        }
    }

    Update-Stage 2 100 "Duplicate review complete. $total duplicate groups reviewed."

    return $true
}

# ============================================================
# IMAGE ANALYSIS
# ============================================================

function Get-ImageColorStats {
    param(
        [string]$Path
    )

    $bitmap = $null
    $small = $null
    $graphics = $null

    try {

        $bitmap = [System.Drawing.Bitmap]::FromFile($Path)

        $maxDimension = 500

        $width = $bitmap.Width
        $height = $bitmap.Height

        if ($width -gt $maxDimension -or $height -gt $maxDimension) {

            $scale = [math]::Min(
                $maxDimension / [double]$width,
                $maxDimension / [double]$height
            )

            $newWidth = [math]::Max(
                1,
                [int]($width * $scale)
            )

            $newHeight = [math]::Max(
                1,
                [int]($height * $scale)
            )

            $small = New-Object System.Drawing.Bitmap(
                $newWidth,
                $newHeight
            )

            $graphics = [System.Drawing.Graphics]::FromImage($small)

            $graphics.DrawImage(
                $bitmap,
                0,
                0,
                $newWidth,
                $newHeight
            )

            $scan = $small
        }
        else {
            $scan = $bitmap
        }

        $total = 0
        $black = 0
        $white = 0
        $green = 0
        $transparent = 0

        for ($y = 0; $y -lt $scan.Height; $y++) {

            for ($x = 0; $x -lt $scan.Width; $x++) {

                $p = $scan.GetPixel($x,$y)

                $total++

                $a = $p.A
                $r = $p.R
                $g = $p.G
                $b = $p.B

                if ($a -eq 0) {
                    $transparent++
                    continue
                }

                if (
                    $r -le 12 -and
                    $g -le 12 -and
                    $b -le 12
                ) {
                    $black++
                }

                if (
                    $r -ge 243 -and
                    $g -ge 243 -and
                    $b -ge 243
                ) {
                    $white++
                }

                if (
                    [math]::Abs($r - 0) -le $script:GreenTolerance -and
                    [math]::Abs($g - 255) -le $script:GreenTolerance -and
                    [math]::Abs($b - 0) -le $script:GreenTolerance
                ) {
                    $green++
                }
            }
        }

        if ($total -eq 0) {
            return $null
        }

        $blackPct = [math]::Round(
            ($black / $total) * 100,
            1
        )

        $whitePct = [math]::Round(
            ($white / $total) * 100,
            1
        )

        $greenPct = [math]::Round(
            ($green / $total) * 100,
            1
        )

        $transparentPct = [math]::Round(
            ($transparent / $total) * 100,
            1
        )

        $targetPct = [math]::Round(
            (($black + $white + $green) / $total) * 100,
            1
        )

        $reason = ""

        if ($transparentPct -ge $script:UniformThreshold) {
            $reason = "TRANSPARENT $transparentPct%"
        }
        elseif ($blackPct -ge $script:UniformThreshold) {
            $reason = "BLACK $blackPct%"
        }
        elseif ($whitePct -ge $script:UniformThreshold) {
            $reason = "WHITE $whitePct%"
        }
        elseif ($greenPct -ge $script:UniformThreshold) {
            $reason = "GREEN #00FF00 $greenPct%"
        }

        return [PSCustomObject]@{
            Width = $width
            Height = $height
            BlackPct = $blackPct
            WhitePct = $whitePct
            GreenPct = $greenPct
            TransparentPct = $transparentPct
            TargetPct = $targetPct
            Reason = $reason
        }
    }
    catch {

        Write-Host "Image read failed: $Path"
        Write-Host $_.Exception.Message

        return $null
    }
    finally {

        if ($graphics) {
            $graphics.Dispose()
        }

        if ($small) {
            $small.Dispose()
        }

        if ($bitmap) {
            $bitmap.Dispose()
        }
    }
}

# ============================================================
function Start-DuplicateMediaRecycleWorker {
    param([Parameter(Mandatory=$true)][System.IO.FileInfo[]]$Files,[Parameter(Mandatory=$true)][string]$LogPath)
    $worker = New-Object System.ComponentModel.BackgroundWorker
    $state = [pscustomobject]@{ Files=@($Files); LogPath=$LogPath; Count=0; Completed=$false; Error=$null }
    $worker.add_DoWork({
        param($sender,$e)
        $count = 0
        foreach ($file in @($state.Files)) {
            try {
                Move-FileToRecycleBin -Path $file.FullName
                $count++
                Add-Content -LiteralPath $state.LogPath -Value "  RECYCLED: $($file.FullName)"
            }
            catch {
                Add-Content -LiteralPath $state.LogPath -Value "  RECYCLE FAILED: $($file.FullName) | $($_.Exception.Message)"
            }
        }
        $e.Result = $count
    }.GetNewClosure())
    # BackgroundWorker exposes the result through RunWorkerCompletedEventArgs,
    # not through a Worker.Result property. Capture it before returning the worker.
    $worker.add_RunWorkerCompleted({
        param($sender,$e)
        try {
            if ($e.Error) { $state.Error = $e.Error }
            elseif (-not $e.Cancelled) { $state.Count = [int]$e.Result }
        }
        catch { $state.Error = $_.Exception }
        finally { $state.Completed = $true }
    }.GetNewClosure())
    $worker.RunWorkerAsync()
    return [pscustomobject]@{ Worker=$worker; State=$state }
}

function Wait-DuplicateMediaRecycleWorker {
    param([object]$Worker)
    if ($null -eq $Worker) { return 0 }
    $backgroundWorker = $Worker.Worker
    $state = $Worker.State
    if ($null -eq $backgroundWorker -or $null -eq $state) { return 0 }
    while (-not $state.Completed) {
        [System.Windows.Forms.Application]::DoEvents()
        [System.Threading.Thread]::Sleep(5)
    }
    if ($state.Error) { Write-Host "WARNING: Duplicate-media recycle worker failed: $($state.Error.Message)" }
    $count = 0
    try { $count = [int]$state.Count } catch { $count = 0 }
    try { $backgroundWorker.Dispose() } catch { }
    return $count
}

# STAGE 5 - DUPLICATE MEDIA SCANNER
# ============================================================

function Get-DuplicateMediaKey {
    param([Parameter(Mandatory=$true)][System.IO.FileInfo]$File)

    $stem = [System.IO.Path]::GetFileNameWithoutExtension($File.Name)
    if ([string]::IsNullOrWhiteSpace($stem)) { return $null }
    $key = $stem.ToLowerInvariant().Trim()

    # Numbered copies are considered the same media item. This deliberately
    # handles screenshot, screenshot2, screenshot3, screenshot (2),
    # screenshot-2, screenshot_2, etc.
    $previous = ''
    while ($previous -ne $key) {
        $previous = $key
        $key = $key -replace '\s*\(\s*(?:copy\s*)?\d+\s*\)\s*$',''
        $key = $key -replace '\s*\[\s*(?:copy\s*)?\d+\s*\]\s*$',''
        $key = $key -replace '\s*[-_. ]\s*\d+\s*$',''
        $key = $key -replace '\s+copy\s*\d+\s*$',''
        $key = $key -replace '(?<=[a-z\)])\d{1,3}\s*$',''
        $key = $key.Trim(' ','-','_','.')
    }
    if ([string]::IsNullOrWhiteSpace($key)) { return $null }
    return $key
}

# Duplicate-media previews are deliberately cached between review windows.
# The old implementation decoded every image again every time a review dialog
# was opened, which made moving through many groups feel like RCCU had stalled.
$script:DuplicatePreviewCache = @{}
$script:DuplicatePreviewCacheOrder = New-Object System.Collections.ArrayList
$script:DuplicatePreviewCacheLimit = 128

function Load-DuplicateMediaPreview {
    param([Parameter(Mandatory=$true)][string]$Path)

    try {
        $item = Get-Item -LiteralPath $Path -ErrorAction Stop
        $key = '{0}|{1}|{2}' -f ([System.IO.Path]::GetFullPath($Path).ToLowerInvariant()),$item.Length,$item.LastWriteTimeUtc.Ticks

        if ($script:DuplicatePreviewCache.ContainsKey($key)) {
            return New-Object System.Drawing.Bitmap($script:DuplicatePreviewCache[$key])
        }

        $stream = $null
        $image = $null
        $thumb = $null
        try {
            $stream = New-Object System.IO.FileStream($Path,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,[System.IO.FileShare]::ReadWrite)
            $image = [System.Drawing.Image]::FromStream($stream)

            # Decode only a review-sized bitmap.  The PictureBox zooms it to fit,
            # so retaining a 5000px source image here wastes both time and memory.
            $thumb = New-Object System.Drawing.Bitmap(334,218)
            $thumb.SetResolution(96,96)
            $graphics = [System.Drawing.Graphics]::FromImage($thumb)
            try {
                $graphics.Clear([System.Drawing.Color]::FromArgb(35,35,35))
                $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
                $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                $scale = [math]::Min(334.0 / [double]$image.Width, 218.0 / [double]$image.Height)
                $w = [int][math]::Max(1,[math]::Round($image.Width * $scale))
                $h = [int][math]::Max(1,[math]::Round($image.Height * $scale))
                $x = [int]((334 - $w) / 2)
                $y = [int]((218 - $h) / 2)
                $graphics.DrawImage($image,$x,$y,$w,$h)
            }
            finally { $graphics.Dispose() }

            $script:DuplicatePreviewCache[$key] = $thumb
            [void]$script:DuplicatePreviewCacheOrder.Add($key)

            while ($script:DuplicatePreviewCacheOrder.Count -gt $script:DuplicatePreviewCacheLimit) {
                $oldKey = [string]$script:DuplicatePreviewCacheOrder[0]
                $script:DuplicatePreviewCacheOrder.RemoveAt(0)
                if ($script:DuplicatePreviewCache.ContainsKey($oldKey)) {
                    try { $script:DuplicatePreviewCache[$oldKey].Dispose() } catch { }
                    $script:DuplicatePreviewCache.Remove($oldKey)
                }
            }

            return New-Object System.Drawing.Bitmap($thumb)
        }
        finally {
            if ($image) { $image.Dispose() }
            if ($stream) { $stream.Dispose() }
            # The cache owns $thumb after insertion.  If insertion did not
            # happen because decoding failed, dispose the temporary bitmap.
            if ($thumb -and -not $script:DuplicatePreviewCache.ContainsKey($key)) { $thumb.Dispose() }
        }
    }
    catch { return $null }
}

function Get-RccuMediaContextKey {
    param([string]$FileName)

    if ([string]::IsNullOrWhiteSpace($FileName)) { return "" }

    try { $stem = [System.IO.Path]::GetFileNameWithoutExtension($FileName) }
    catch { $stem = [string]$FileName }
    if ([string]::IsNullOrWhiteSpace($stem)) { return "" }

    $stem = $stem.ToLowerInvariant().Trim()

    # Strip a recognized media suffix using the shared suffix resolver so
    # duplicate grouping also understands the supported no-hyphen video/manual
    # forms. All normal hyphenated roles are resolved longest-first centrally.
    $mediaSuffix = Get-RccuMediaFilenameSuffix $FileName
    if (-not [string]::IsNullOrWhiteSpace([string]$mediaSuffix)) {
        $stem = $stem.Substring(0, $stem.Length - $mediaSuffix.Length).Trim(' ','-','_','.')
    }

    # Strip the common numbered-copy forms used by the duplicate scanner.
    do {
        $old = $stem
        $stem = $stem -replace '\s*\(\s*(?:copy\s*)?\d+\s*\)\s*$',''
        $stem = $stem -replace '\s*\[\s*(?:copy\s*)?\d+\s*\]\s*$',''
        $stem = $stem -replace '\s*[-_. ]\s*\d+\s*$',''
        $stem = $stem -replace '\s+copy\s*\d+\s*$',''
        $stem = $stem -replace '(?<=[a-z\)])\d{1,3}\s*$',''
        $stem = $stem.Trim(' ','-','_','.')
    } while ($stem -ne $old)

    if ([string]::IsNullOrWhiteSpace($stem)) { return "" }
    return (Get-RccuMediaTitleKey $stem)
}

function Get-RccuCollisionSafePath {
    param(
        [Parameter(Mandatory=$true)][string]$Directory,
        [Parameter(Mandatory=$true)][string]$FileName
    )

    $candidate = Join-Path $Directory $FileName
    if (-not (Test-Path -LiteralPath $candidate)) { return $candidate }

    # Never alter the requested filename by appending 0/00/etc. A collision is
    # a review condition: callers should leave the source untouched and report
    # it rather than quietly creating a filename that no longer matches XML.
    return $null
}

function Write-DuplicateMediaTransitionTiming {
    param(
        [Parameter(Mandatory=$true)][string]$Label,
        [long]$StartTicks = 0
    )
    try {
        if ($StartTicks -gt 0) {
            $ms = [math]::Round(([System.Diagnostics.Stopwatch]::GetTimestamp() - $StartTicks) * 1000.0 / [System.Diagnostics.Stopwatch]::Frequency, 1)
            Write-Host ("[RCCU Stage 5 transition] {0}: {1} ms" -f $Label,$ms)
        } else {
            Write-Host ("[RCCU Stage 5 transition] {0}" -f $Label)
        }
    } catch { }
}

function Show-DuplicateMediaDialog {
    param(
        [Parameter(Mandatory=$true)][System.IO.FileInfo[]]$Files,
        [string]$CurrentMediaDirectory = '',
        [System.IO.FileInfo[]]$RelatedFiles = @(),
        [string]$MediaContextKey = '',
        [System.Windows.Forms.Form]$ExistingForm = $null,
        [hashtable]$PreloadedPreviews = $null,
        [System.ComponentModel.BackgroundWorker]$PreviewWorker = $null,
        [System.ComponentModel.BackgroundWorker]$RelatedWorker = $null,
        [scriptblock]$OnRecycleRequested = $null,
        [ValidateSet('DuplicateMedia','UniformImage')][string]$ReviewMode = 'DuplicateMedia',
        [int]$StageNumber = 4
    )

    $transitionStartTicks = [System.Diagnostics.Stopwatch]::GetTimestamp()
    $files = @($Files | Sort-Object @{Expression='LastWriteTime';Descending=$true}, Name)
    $related = @($RelatedFiles | Sort-Object DirectoryName, Name)

    # Every redraw gets its own generation token. Background preview work from an
    # older group is allowed to finish, but it can never paint into a newer group.
    if ($null -eq $script:DuplicateReviewGeneration) { $script:DuplicateReviewGeneration = 0 }
    $script:DuplicateReviewGeneration++
    $reviewGeneration = [int]$script:DuplicateReviewGeneration

    # A user can close the persistent review window with the X. WinForms marks
    # that Form disposed, but the scanner still holds the old object in
    # $reviewForm. Never attempt to Show/Activate/BringToFront a disposed Form;
    # simply create a fresh review window for the next duplicate group.
    if ($null -ne $ExistingForm) {
        try {
            if ($ExistingForm.IsDisposed -or $ExistingForm.Disposing) {
                $ExistingForm = $null
            }
        } catch {
            $ExistingForm = $null
        }
    }
    $isNewForm = ($null -eq $ExistingForm)
    if ($isNewForm) {
        $form = New-Object System.Windows.Forms.Form
        $form.Icon = $script:RazorIcon
        $form.Text = if ($ReviewMode -eq 'UniformImage') { "Uniform / Empty Image Review   |   v$($script:RccuVersion)" } else { "Duplicate Media Review   |   v$($script:RccuVersion)" }
        $form.Size = [System.Drawing.Size]::new(1220,900)
        $form.StartPosition = "CenterScreen"
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedSingle
        $form.MinimumSize = [System.Drawing.Size]::new(980,680)
        $form.MaximizeBox = $false
        $form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
        $form.KeyPreview = $true
        $form.Add_FormClosing({
            try {
                if ($script:DuplicateReviewFileToolTip) {
                    $script:DuplicateReviewFileToolTip.Hide($this)
                    $script:DuplicateReviewFileToolTip.Dispose()
                    $script:DuplicateReviewFileToolTip = $null
                }
            } catch { }
            try {
                $walk = @($this.Controls)
                foreach ($control in $walk) {
                    if ($control -is [System.Windows.Forms.PictureBox] -and $control.Image) {
                        try { $control.Image.Dispose() } catch { }
                        $control.Image = $null
                    }
                }
            } catch { }
        })
    }
    else {
        $form = $ExistingForm
        # Dispose the prior preview tooltip before its PictureBoxes are disposed.
        # WinForms ToolTip owns a timer and must not outlive controls from the
        # previous review group.
        try {
            if ($script:DuplicateReviewFileToolTip) {
                $script:DuplicateReviewFileToolTip.Hide($form)
                $script:DuplicateReviewFileToolTip.Dispose()
                $script:DuplicateReviewFileToolTip = $null
            }
        } catch { }
        # Reuse the exact same window. The window itself is never resized,
        # re-maximized, or re-themed during a transition. Only its old child
        # controls are replaced. Those window-manager operations were needless
        # work on every SKIP/RECYCLE transition.
        try {
            if ($script:DuplicateRelatedHoverTimer) { $script:DuplicateRelatedHoverTimer.Stop() }
        } catch { }
        try {
            if ($script:DuplicateRelatedHoverPreview -and $script:DuplicateRelatedHoverPreview.Image) {
                $oldHoverImage = $script:DuplicateRelatedHoverPreview.Image
                $script:DuplicateRelatedHoverPreview.Image = $null
                $oldHoverImage.Dispose()
            }
        } catch { }
    }
    try { $form.SuspendLayout() } catch { }
    if (-not $isNewForm) {
        foreach ($oldControl in @($form.Controls)) {
            try {
                if ($oldControl -is [System.Windows.Forms.PictureBox] -and $oldControl.Image) { $oldControl.Image.Dispose(); $oldControl.Image = $null }
                $oldControl.Dispose()
            } catch { }
        }
        $form.Controls.Clear()
    }
    # The duplicate-review window owns its entire client surface.  Do not allow
    # an old MenuStrip/ToolStrip/MainMenu fragment from a previous layout to
    # survive in the upper-left corner when the persistent form is reused.
    try { $form.MainMenuStrip = $null } catch { }
    $form.Icon = $script:RazorIcon
    $form.KeyPreview = $true
    $form.Tag = [pscustomobject]@{ Action='SKIP'; Files=@() }

    # Keep the top information clean and centered.  The normalized game title gets
    # its own row so it is immediately obvious which game is being reviewed.
    $title = New-Object System.Windows.Forms.Label
    $title.Text = if ($ReviewMode -eq 'UniformImage') { "Uniform / Empty Image Review" } else { "Media Review" }
    $title.Font = [System.Drawing.Font]::new('Segoe UI',14,[System.Drawing.FontStyle]::Bold)
    $title.Location = [System.Drawing.Point]::new(0,10)
    $title.Size = [System.Drawing.Size]::new([int]$form.ClientSize.Width,30)
    $title.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $title.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $form.Controls.Add($title)

    $currentLabel = New-Object System.Windows.Forms.Label
    $currentLabel.Text = if ($ReviewMode -eq 'UniformImage') { "Stage 6 candidate images" } else { $CurrentMediaDirectory }
    $currentLabel.Font = [System.Drawing.Font]::new('Segoe UI',10,[System.Drawing.FontStyle]::Bold)
    $currentLabel.Location = [System.Drawing.Point]::new(0,42)
    $currentLabel.Size = [System.Drawing.Size]::new([int]$form.ClientSize.Width,24)
    $currentLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $currentLabel.AutoEllipsis = $true
    $currentLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $form.Controls.Add($currentLabel)

    # Show the system name in the unused header space between the directory and
    # game title. Derive it from the selected media file's actual path:
    # <system>\\media\\<media-type>\\<file>. Keep the original game title row.
    $systemHeaderLabel = New-Object System.Windows.Forms.Label
    $systemHeaderName = ''
    try {
        if ($files.Count -gt 0) {
            $headerMediaDir = [System.IO.DirectoryInfo]$files[0].DirectoryName
            if ($null -ne $headerMediaDir.Parent -and $headerMediaDir.Parent.Name -ieq 'media' -and $null -ne $headerMediaDir.Parent.Parent) {
                $systemHeaderName = [string]$headerMediaDir.Parent.Parent.Name
            }
        }
    } catch { $systemHeaderName = '' }
    if ([string]::IsNullOrWhiteSpace($systemHeaderName)) {
        # Fallback to the selected media directory's parent name when the path
        # doesn't follow RetroBat's standard <system>\\media\\<type> structure.
        try { $systemHeaderName = [System.IO.DirectoryInfo]$CurrentMediaDirectory | ForEach-Object { $_.Parent.Name } } catch { $systemHeaderName = '' }
    }
    $systemHeaderLabel.Text = ([string]$systemHeaderName).ToUpperInvariant()
    $systemHeaderLabel.Location = [System.Drawing.Point]::new(0,76)
    $systemHeaderLabel.Size = [System.Drawing.Size]::new([int]$form.ClientSize.Width,36)
    $systemHeaderLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $systemHeaderLabel.AutoEllipsis = $true
    $systemHeaderLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $systemHeaderLabel.Font = [System.Drawing.Font]::new('Segoe UI',16,[System.Drawing.FontStyle]::Bold)
    $form.Controls.Add($systemHeaderLabel)

    # The normalized title is deliberately on its own row, centered above the
    # previews, with the same prominent bold/italic treatment that identifies the
    # game at a glance.
    $gameNameLabel = New-Object System.Windows.Forms.Label
    $gameNameLabel.Text = if ($ReviewMode -eq 'UniformImage') { "Uniform / Empty Image Candidates" } else { Get-RccuDisplayGameTitle $MediaContextKey }
    $gameNameLabel.Location = [System.Drawing.Point]::new(0,123)
    $gameNameLabel.Size = [System.Drawing.Size]::new([int]$form.ClientSize.Width,44)
    $gameNameLabel.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $gameNameLabel.AutoEllipsis = $true
    $gameNameLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $gameNameLabel.Font = [System.Drawing.Font]::new('Segoe UI',14,([System.Drawing.FontStyle]::Bold -bor [System.Drawing.FontStyle]::Italic))
    $form.Controls.Add($gameNameLabel)

    # Remove any stale direct child left behind by an older review-window layout
    # in the small upper-left area.  The three current header labels are explicitly
    # preserved; nothing else belongs there.
    foreach ($staleControl in @($form.Controls)) {
        try {
            $isHeader = [object]::ReferenceEquals($staleControl,$title) -or
                        [object]::ReferenceEquals($staleControl,$currentLabel) -or
                        [object]::ReferenceEquals($staleControl,$systemHeaderLabel) -or
                        [object]::ReferenceEquals($staleControl,$gameNameLabel)
            if (-not $isHeader -and $staleControl.Left -lt 160 -and $staleControl.Top -lt 130) {
                $form.Controls.Remove($staleControl)
                $staleControl.Dispose()
            }
        } catch { }
    }

    # The separate CURRENT DIRECTORY FILES header is redundant: the image cards
    # themselves already identify the media directory and filename.  Removing it
    # gives the preview surface a little more breathing room.

    # One tooltip belongs to this review generation. It is disposed before
    # the preview controls are replaced, avoiding the disposed-control timer
    # exception that previously motivated disabling image tooltips.
    $script:DuplicateReviewFileToolTip = New-Object System.Windows.Forms.ToolTip
    $script:DuplicateReviewFileToolTip.ShowAlways = $true
    $script:DuplicateReviewFileToolTip.InitialDelay = 450
    $script:DuplicateReviewFileToolTip.ReshowDelay = 100
    $script:DuplicateReviewFileToolTip.AutoPopDelay = 15000

    $scroll = New-Object System.Windows.Forms.Panel
    # The preview surface belongs to the entire client width.  Do not leave a
    # hard-coded 1220px right edge behind when the review window is maximized.
    # The cards keep their existing dimensions; only the surface they are
    # centered within expands.
    $scroll.Location = [System.Drawing.Point]::new(0,172)
    $scroll.Size = [System.Drawing.Size]::new([int]$form.ClientSize.Width,337)
    $scroll.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $scroll.AutoScroll = $true
    $form.Controls.Add($scroll)

    $cards = New-Object System.Collections.ArrayList
    $missingPreviewFiles = New-Object System.Collections.ArrayList
    $cardW = 350
    $cardH = 320
    $gap = 10
    # The form is maximized after creation, so the real preview width is not
    # known here.  Cards are reflowed against the final width below.
    $columns = 1

    for ($i=0; $i -lt $files.Count; $i++) {
        $file = $files[$i]
        $row = $i
        $col = 0

        $card = New-Object System.Windows.Forms.Panel
        $card.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
        $card.Size = [System.Drawing.Size]::new($cardW,$cardH)
        $card.Location = [System.Drawing.Point]::new(8 + ($col*($cardW+$gap)), 8 + ($row*($cardH+$gap)))

        $mediaDirLabel = New-Object System.Windows.Forms.Label
        $mediaDirLabel.Text = (Split-Path -Path $file.DirectoryName -Leaf)
        $mediaDirLabel.Location = [System.Drawing.Point]::new(8,3)
        $mediaDirLabel.Size = [System.Drawing.Size]::new(330,18)
        $mediaDirLabel.AutoEllipsis = $true
        $mediaDirLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
        $mediaDirLabel.Font = [System.Drawing.Font]::new('Segoe UI',10,[System.Drawing.FontStyle]::Bold)
        $card.Controls.Add($mediaDirLabel)

        $picture = New-Object System.Windows.Forms.PictureBox
        $picture.Location = [System.Drawing.Point]::new(8,24)
        $picture.Size = [System.Drawing.Size]::new(334,218)
        $picture.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
        # The cached preview is generated at the exact display-box dimensions.
        # This avoids a second aspect-fit pass that can make the image look
        # horizontally biased even though the PictureBox itself is centered.
        $picture.BackColor = if ($script:RccuWindowsDarkMode) { [System.Drawing.Color]::FromArgb(35,35,35) } else { [System.Drawing.SystemColors]::Window }
        $preview = $null
        if ($null -ne $PreloadedPreviews -and $PreloadedPreviews.ContainsKey($file.FullName)) {
            $preview = $PreloadedPreviews[$file.FullName]
            $PreloadedPreviews.Remove($file.FullName)
        }
        if ($preview) {
            if ($preview -is [byte[]]) {
                $previewBitmap = Convert-DuplicateMediaPreviewBytesToBitmap -Bytes $preview
                if ($previewBitmap) { $picture.Image = $previewBitmap }
                else { [void]$missingPreviewFiles.Add($file) }
            }
            else {
                $picture.Image = $preview
            }
        }
        else {
            # IMPORTANT: background preload is an optimization, never a requirement.
            # If the next-group worker has not finished by the time this card is
            # constructed, load the tiny review image directly so the card can NEVER
            # remain blank simply because the worker lost the race with the redraw.
            # This restores the reliable 4.88 display path while retaining preload
            # whenever it is already ready.
            try {
                $directPreview = Load-DuplicateMediaPreview -Path $file.FullName
                if ($directPreview) {
                    $picture.Image = $directPreview
                }
            } catch { }
        }
        $picture.Cursor = [System.Windows.Forms.Cursors]::Hand
        $picture.Tag = $file
        $card.Controls.Add($picture)

        # Hover shows the full filename, including its extension. The tooltip
        # is owned by this review generation and disposed before these controls
        # are replaced, so its timer cannot outlive a PictureBox.
        [void]$script:DuplicateReviewFileToolTip.SetToolTip($picture,[string]$file.Name)

        $picture.Add_MouseEnter({
            param($sender,$e)
            if ($null -ne $sender -and -not $sender.IsDisposed) {
                $sender.BorderStyle = [System.Windows.Forms.BorderStyle]::Fixed3D
            }
        })
        $picture.Add_MouseLeave({
            param($sender,$e)
            if ($null -ne $sender -and -not $sender.IsDisposed) {
                $sender.BorderStyle = [System.Windows.Forms.BorderStyle]::None
            }
        })

        # Image -> list synchronization uses the exact physical path, never a
        # shortened filename or a basename-only comparison.
        $picture.Add_MouseClick({
            param($sender,$e)
            if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
            $clickedFile = $sender.Tag
            if ($null -eq $clickedFile -or [string]::IsNullOrWhiteSpace([string]$clickedFile.FullName)) { return }
            $clickedPath = ''
            try { $clickedPath = [System.IO.Path]::GetFullPath([string]$clickedFile.FullName) } catch { return }

            $matchedItem = $null
            foreach ($rowItem in $relatedList.Items) {
                $rowFile = $rowItem.Tag
                if ($null -eq $rowFile -or [string]::IsNullOrWhiteSpace([string]$rowFile.FullName)) { continue }
                try {
                    $rowPath = [System.IO.Path]::GetFullPath([string]$rowFile.FullName)
                    if ([string]::Equals($rowPath,$clickedPath,[System.StringComparison]::OrdinalIgnoreCase)) {
                        $matchedItem = $rowItem
                        break
                    }
                } catch { }
            }

            if ($null -ne $matchedItem) {
                $relatedList.SelectedItems.Clear()
                $matchedItem.Selected = $true
                # ListViewItem.Focused is read-only; focus the ListView control
                # instead, then scroll the selected row into view.
                $relatedList.Focus()
                $matchedItem.EnsureVisible()
            }
        })

        # Right-click on a preview offers exactly one action: show this exact
        # file in Explorer. The path is captured per image to avoid loop-variable
        # capture bugs and is not reconstructed from the displayed filename.
        $previewContextMenu = New-Object System.Windows.Forms.ContextMenuStrip
        $showInFolderItem = New-Object System.Windows.Forms.ToolStripMenuItem
        $showInFolderItem.Text = 'Show in folder'
        $previewExactPath = [string]$file.FullName
        $showInFolderItem.Add_Click({
            try {
                $exactPath = [System.IO.Path]::GetFullPath($previewExactPath)
                if (-not (Test-Path -LiteralPath $exactPath -PathType Leaf)) {
                    [System.Windows.Forms.MessageBox]::Show(
                        "This file no longer exists:`r`n$exactPath",
                        "RCCU - Show in folder",
                        [System.Windows.Forms.MessageBoxButtons]::OK,
                        [System.Windows.Forms.MessageBoxIcon]::Warning
                    ) | Out-Null
                    return
                }
                Start-Process -FilePath "$env:WINDIR\explorer.exe" -ArgumentList ('/select,"{0}"' -f $exactPath)
            } catch {
                [System.Windows.Forms.MessageBox]::Show(
                    "Could not open Explorer for:`r`n$previewExactPath`r`n`r`n$($_.Exception.Message)",
                    "RCCU - Show in folder",
                    [System.Windows.Forms.MessageBoxButtons]::OK,
                    [System.Windows.Forms.MessageBoxIcon]::Error
                ) | Out-Null
            }
        }.GetNewClosure())
        [void]$previewContextMenu.Items.Add($showInFolderItem)
        $picture.ContextMenuStrip = $previewContextMenu

        $name = New-Object System.Windows.Forms.Label
        $name.Text = $file.Name
        $name.Location = [System.Drawing.Point]::new(8,245)
        $name.Size = [System.Drawing.Size]::new(334,20)
        $name.AutoEllipsis = $true
        $name.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
        $name.Font = [System.Drawing.Font]::new('Segoe UI',8,[System.Drawing.FontStyle]::Bold)
        $card.Controls.Add($name)

        $check = New-Object System.Windows.Forms.CheckBox
        $check.Text = if ($ReviewMode -eq 'UniformImage') { 'RECYCLE THIS IMAGE' } else { 'RECYCLE THIS COPY' }
        $check.Font = [System.Drawing.Font]::new('Segoe UI',9,[System.Drawing.FontStyle]::Bold)
        $check.AutoSize = $true
        $check.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
        $check.CheckAlign = [System.Drawing.ContentAlignment]::MiddleLeft
        $check.Checked = if ($ReviewMode -eq 'UniformImage') { $false } else { ($i -gt 0) }
        # Center the checkbox + wording as one unit, with the checkbox before the text.
        $check.Location = [System.Drawing.Point]::new([int][math]::Max(8,([int](334 - $check.PreferredSize.Width) / 2)),267)
        $check.Tag = $file
        $card.Controls.Add($check)

        # Report the original file's pixel dimensions, not the scaled preview
        # bitmap's dimensions. Open and immediately dispose the source image so
        # the media file is never left locked by System.Drawing.
        $imageDimensionsText = 'Dimensions unavailable'
        $sourceDimensionImage = $null
        try {
            $sourceDimensionImage = [System.Drawing.Image]::FromFile([string]$file.FullName)
            $imageDimensionsText = '{0} × {1}' -f $sourceDimensionImage.Width,$sourceDimensionImage.Height
        } catch {
            $imageDimensionsText = 'Dimensions unavailable'
        } finally {
            if ($null -ne $sourceDimensionImage) {
                try { $sourceDimensionImage.Dispose() } catch { }
            }
        }

        $dimensionsLabel = New-Object System.Windows.Forms.Label
        $dimensionsLabel.Text = $imageDimensionsText
        $dimensionsLabel.Location = [System.Drawing.Point]::new(8,294)
        $dimensionsLabel.Size = [System.Drawing.Size]::new(334,18)
        $dimensionsLabel.AutoEllipsis = $true
        $dimensionsLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
        $dimensionsLabel.Font = [System.Drawing.Font]::new('Segoe UI',9,[System.Drawing.FontStyle]::Bold)
        $card.Controls.Add($dimensionsLabel)

        [void]$cards.Add([pscustomobject]@{ File=$file; Check=$check; Picture=$picture; Card=$card })
        $scroll.Controls.Add($card)
    }

    # Use the full horizontal space available to the preview panel.  The left
    # edge never moves; extra width simply allows another complete card to fit
    # on the same row.  This is deliberately based on the existing card size.
    $updateDuplicateReviewCardsLayout = {
        try {
            # Keep the preview to a maximum of FOUR real columns.  Never let
            # AutoScroll or a stale client width create a phantom fifth column.
            # The whole preview surface is the form's client width, and every
            # populated row is centered within that full surface.
            $targetWidth = [int][math]::Max(1,$form.ClientSize.Width)
            if ($scroll.Width -ne $targetWidth) { $scroll.Width = $targetWidth }
            $availableWidth = [int][math]::Max(1,$scroll.ClientSize.Width)
            $newColumns = [int][math]::Min(5,[math]::Max(1,[math]::Floor(($availableWidth + $gap) / ($cardW + $gap))))
            for ($cardIndex = 0; $cardIndex -lt $cards.Count; $cardIndex++) {
                $row = [int][math]::Floor($cardIndex / $newColumns)
                $rowStart = $row * $newColumns
                $remaining = $cards.Count - $rowStart
                $cardsInRow = [int][math]::Min($newColumns,$remaining)
                $rowWidth = [int](($cardsInRow * $cardW) + ([math]::Max(0,$cardsInRow - 1) * $gap))
                $startX = [int][math]::Max(8,[math]::Floor(($scroll.ClientSize.Width - $rowWidth) / 2.0))
                $col = $cardIndex - $rowStart
                $x = $startX + ($col * ($cardW + $gap))
                $y = 8 + ($row * ($cardH + $gap))
                $cards[$cardIndex].Card.Location = [System.Drawing.Point]::new($x,$y)
            }
            $rows = if ($cards.Count -gt 0) { [int][math]::Ceiling($cards.Count / [double]$newColumns) } else { 0 }
            $contentHeight = if ($rows -gt 0) { [int](8 + ($rows*$cardH) + ([math]::Max(0,$rows - 1)*$gap)) } else { 0 }
            # There is no fifth/partial horizontal column and no horizontal
            # scrollbar.  The fifth real column, when present, sits naturally
            # inside the full-width centered surface.
            $scroll.HorizontalScroll.Visible = $false
            $scroll.HorizontalScroll.Enabled = $false
            $scroll.AutoScrollMinSize = [System.Drawing.Size]::new(0,$contentHeight)
        } catch { }
    }

    & $updateDuplicateReviewCardsLayout

    $otherHeader = New-Object System.Windows.Forms.Label
    $otherHeader.Text = "Related Media"
    $otherHeader.Font = [System.Drawing.Font]::new('Segoe UI',10,[System.Drawing.FontStyle]::Bold)
    $otherHeader.Location = [System.Drawing.Point]::new(0,514)
    $otherHeader.Size = [System.Drawing.Size]::new([int]$form.ClientSize.Width,25)
    $otherHeader.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right -bor [System.Windows.Forms.AnchorStyles]::Top
    $otherHeader.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $form.Controls.Add($otherHeader)

    # Visually mark the current-directory card associated with a related-media row.
    # A selected card gets a strong border so there is never any ambiguity about which
    # preview the reference row belongs to.
    $script:DuplicateReviewCards = $cards
    $script:DuplicateReviewHighlightColor = [System.Drawing.Color]::DodgerBlue

    $script:DuplicateReviewSetCardHighlight = {
        param([System.Collections.IEnumerable]$matchFiles)

        $matchPaths = @($matchFiles | ForEach-Object {
            try { ([System.IO.Path]::GetFullPath($_.FullName)).ToLowerInvariant() } catch { '' }
        } | Where-Object { $_ })

        foreach ($entry in $script:DuplicateReviewCards) {
            $isMatch = $false
            try {
                $cardPath = ([System.IO.Path]::GetFullPath($entry.File.FullName)).ToLowerInvariant()
                $isMatch = $matchPaths -contains $cardPath
            }
            catch { $isMatch = $false }

            if ($isMatch) {
                # Selection is deliberately a thin border only.  Do not paint the
                # entire card white/blue, so clearing a selection cannot leave a
                # stale white rectangle behind.
                $entry.Card.BorderStyle = [System.Windows.Forms.BorderStyle]::Fixed3D
            }
            else {
                $entry.Card.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
            }
        }
    }

    $relatedList = New-Object System.Windows.Forms.ListView
    $relatedList.Location = [System.Drawing.Point]::new(18,576)
    $relatedList.Size = [System.Drawing.Size]::new(1184,260)
    $relatedList.Anchor = [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right -bor [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Bottom
    $relatedList.View = [System.Windows.Forms.View]::Details
    $relatedList.Font = [System.Drawing.Font]::new('Segoe UI',9)
    $relatedList.FullRowSelect = $true
    # Keep selection visible when the user selects a row indirectly by clicking
    # its preview image. HideSelection otherwise makes that selection look
    # unselected/white when the ListView is not the active control.
    $relatedList.HideSelection = $false
    $relatedList.GridLines = $true
    $relatedList.CheckBoxes = $false
    $relatedList.MultiSelect = $false
    [void]$relatedList.Columns.Add('REVIEW ITEM',135)
    [void]$relatedList.Columns.Add('MEDIA DIRECTORY',165)
    [void]$relatedList.Columns.Add('FILE',390)
    [void]$relatedList.Columns.Add('FULL PATH',140)
    $form.Controls.Add($relatedList)
    $script:DuplicateRelatedHoverList = $relatedList
    $script:DuplicateRelatedHoverForm = $form

    # The review list is deliberately the user's inspection surface.  It contains
    # the files being reviewed as well as matching reference files from other media
    # directories.  Hovering any row for two full seconds displays that file's image.
    # A short delay prevents the disk/cache from being hammered while the mouse is
    # simply being moved through the list.
    $script:DuplicateRelatedHoverPreview = New-Object System.Windows.Forms.PictureBox
    $relatedHoverPreview = $script:DuplicateRelatedHoverPreview
    $relatedHoverPreview.Size = [System.Drawing.Size]::new(420,300)
    $relatedHoverPreview.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
    $relatedHoverPreview.BackColor = if ($script:RccuWindowsDarkMode) { [System.Drawing.Color]::FromArgb(35,35,35) } else { [System.Drawing.SystemColors]::Window }
    $relatedHoverPreview.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    # Keep the hover preview completely out of the client surface until the
    # two-second hover timer explicitly shows it. Never let a new PictureBox
    # paint its default 0,0 rectangle in the upper-left.
    $relatedHoverPreview.Location = [System.Drawing.Point]::new([int]$form.ClientSize.Width + 100,[int]$form.ClientSize.Height + 100)
    $script:DuplicateRelatedHoverPreview.Visible = $false
    $form.Controls.Add($script:DuplicateRelatedHoverPreview)

    $script:DuplicateRelatedHoverPath = $null
    $script:DuplicateRelatedHoverItem = $null
    $script:DuplicateRelatedHoverTimer = New-Object System.Windows.Forms.Timer
    $script:DuplicateRelatedHoverTimer.Interval = 2000

    $script:DuplicateRelatedHoverHide = {
        try {
            if ($script:DuplicateRelatedHoverTimer) { $script:DuplicateRelatedHoverTimer.Stop() }
        } catch { }
        try {
            if ($script:DuplicateRelatedHoverPreview.Image) {
                $oldImage = $script:DuplicateRelatedHoverPreview.Image
                $script:DuplicateRelatedHoverPreview.Image = $null
                $oldImage.Dispose()
            }
        } catch { }
        $script:DuplicateRelatedHoverPreview.Visible = $false
        $script:DuplicateRelatedHoverPath = $null
        $script:DuplicateRelatedHoverItem = $null
    }

    $script:DuplicateRelatedHoverShow = {
        param([System.Windows.Forms.ListViewItem]$Item)

        if ($null -eq $Item -or $null -eq $Item.Tag) {
            $script:DuplicateRelatedHoverHide.Invoke()
            return
        }

        $file = $Item.Tag
        $path = [string]$file.FullName
        if ([string]::IsNullOrWhiteSpace($path) -or -not (Test-Path -LiteralPath $path -PathType Leaf)) {
            $script:DuplicateRelatedHoverHide.Invoke()
            return
        }

        try {
            if ($script:DuplicateRelatedHoverTimer) { $script:DuplicateRelatedHoverTimer.Stop() }
            $script:DuplicateRelatedHoverItem = $Item
            $script:DuplicateRelatedHoverPath = $path
            $script:DuplicateRelatedHoverTimer.Start()
        }
        catch {
            $script:DuplicateRelatedHoverHide.Invoke()
        }
    }

    $script:DuplicateRelatedHoverTimer.Add_Tick({
        try {
            $script:DuplicateRelatedHoverTimer.Stop()
            $item = $script:DuplicateRelatedHoverItem
            $path = [string]$script:DuplicateRelatedHoverPath
            if ($null -eq $item -or [string]::IsNullOrWhiteSpace($path)) { return }
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
                $script:DuplicateRelatedHoverHide.Invoke()
                return
            }

            $pt = $script:DuplicateRelatedHoverList.PointToClient([System.Windows.Forms.Cursor]::Position)
            $hit = $script:DuplicateRelatedHoverList.HitTest($pt)
            if ($null -eq $hit.Item -or -not [object]::ReferenceEquals($hit.Item,$item)) {
                $script:DuplicateRelatedHoverHide.Invoke()
                return
            }

            $preview = Load-DuplicateMediaPreview -Path $path
            if ($null -eq $preview) {
                $script:DuplicateRelatedHoverHide.Invoke()
                return
            }

            if ($script:DuplicateRelatedHoverPreview.Image) {
                try { $oldImage = $script:DuplicateRelatedHoverPreview.Image; $script:DuplicateRelatedHoverPreview.Image = $null; $oldImage.Dispose() } catch { }
            }
            $script:DuplicateRelatedHoverPreview.Image = $preview

            # Place the image beside the mouse while keeping the complete preview
            # inside the review window whenever possible.
            $mouse = $script:DuplicateRelatedHoverForm.PointToClient([System.Windows.Forms.Cursor]::Position)
            $x = [int]($mouse.X + 16)
            $y = [int]($mouse.Y - $script:DuplicateRelatedHoverPreview.Height - 12)
            $maxX = [int]($script:DuplicateRelatedHoverForm.ClientSize.Width - $script:DuplicateRelatedHoverPreview.Width - 8)
            $maxY = [int]($script:DuplicateRelatedHoverForm.ClientSize.Height - $script:DuplicateRelatedHoverPreview.Height - 8)
            if ($x -gt $maxX) { $x = $maxX }
            if ($x -lt 8) { $x = 8 }
            if ($y -lt 8) { $y = [int]($mouse.Y + 18) }
            if ($y -gt $maxY) { $y = $maxY }
            if ($y -lt 8) { $y = 8 }

            $script:DuplicateRelatedHoverPreview.Location = [System.Drawing.Point]::new($x,$y)
            $script:DuplicateRelatedHoverPreview.Visible = $true
            $script:DuplicateRelatedHoverPreview.BringToFront()
        }
        catch {
            $script:DuplicateRelatedHoverHide.Invoke()
        }
    })

    $relatedList.Add_MouseMove({
        param($sender,$e)
        try {
            $hit = $sender.HitTest($e.Location)
            if ($null -ne $hit.Item -and $null -ne $hit.Item.Tag) {
                $sender.Cursor = [System.Windows.Forms.Cursors]::Hand
                if (-not [object]::ReferenceEquals($script:DuplicateRelatedHoverItem,$hit.Item)) {
                    $script:DuplicateRelatedHoverHide.Invoke()
                    $script:DuplicateRelatedHoverShow.Invoke($hit.Item)
                }
            }
            else {
                $sender.Cursor = [System.Windows.Forms.Cursors]::Default
                $script:DuplicateRelatedHoverHide.Invoke()
            }
        }
        catch { $script:DuplicateRelatedHoverHide.Invoke() }
    })

    $relatedList.Add_MouseLeave({
        param($sender,$e)
        $script:DuplicateRelatedHoverHide.Invoke()
    })

    $relatedList.Add_MouseDown({
        param($sender,$e)
        if ($e.Button -ne [System.Windows.Forms.MouseButtons]::Left) { return }
        $hit = $sender.HitTest($e.Location)
        if ($null -eq $hit.Item) {
            $sender.SelectedItems.Clear()
            & $script:DuplicateReviewSetCardHighlight -matchFiles @()
        }
    })

    # Populate the reference list through one reusable routine. The scanner can
    # hand us a BackgroundWorker here, allowing this expensive cross-directory
    # lookup to happen while the review window is already visible.
    $populateRelatedList = {
        param([System.Collections.IEnumerable]$items)
        try {
            foreach ($oldItem in @($relatedList.Items)) { try { $oldItem.Remove() } catch { } }
            $relatedList.Items.Clear()
            if ($ReviewMode -eq 'UniformImage') {
                foreach ($file in $files) {
                    $item = New-Object System.Windows.Forms.ListViewItem('CANDIDATE')
                    [void]$item.SubItems.Add((Split-Path -Path $file.DirectoryName -Leaf))
                    [void]$item.SubItems.Add($file.Name)
                    [void]$item.SubItems.Add($file.FullName)
                    $item.Tag = $file
                    [void]$relatedList.Items.Add($item)
                }
            }
            else {
                foreach ($file in $files) {
                    $item = New-Object System.Windows.Forms.ListViewItem('REVIEW')
                    [void]$item.SubItems.Add((Split-Path -Path $file.DirectoryName -Leaf))
                    [void]$item.SubItems.Add($file.Name)
                    [void]$item.SubItems.Add($file.FullName)
                    $item.Tag = $file
                    [void]$relatedList.Items.Add($item)
                }
                foreach ($file in @($items)) {
                    $canonical = Get-RccuCanonicalMediaDirectory (Split-Path -Path $file.DirectoryName -Leaf)
                    if ([string]::IsNullOrWhiteSpace($canonical)) { $canonical = Split-Path -Path $file.DirectoryName -Leaf }
                    $item = New-Object System.Windows.Forms.ListViewItem('REFERENCE')
                    [void]$item.SubItems.Add([string]$canonical)
                    [void]$item.SubItems.Add($file.Name)
                    [void]$item.SubItems.Add($file.FullName)
                    $item.Tag = $file
                    [void]$relatedList.Items.Add($item)
                }
            }
        } catch { }
    }

    & $populateRelatedList $related

    if ($null -ne $RelatedWorker) {
        # IMPORTANT: the scanner starts this worker before entering the dialog.
        # On a fast lookup it can finish before the dialog gets here.  The old
        # code only attached RunWorkerCompleted when IsBusy was true, so a
        # perfectly valid completed result could be lost and the list would
        # remain stuck showing only the two REVIEW rows.
        #
        # Attach the completion handler first so we cover the normal async case,
        # then explicitly harvest an already-completed worker.  The handled flag
        # prevents the result from being painted twice if completion is racing
        # this check.
        $relatedState = @{ Handled = $false }
        $relatedCompletedHandler = {
            param($sender,$e)
            try {
                if ($relatedState.Handled) { return }
                $relatedState.Handled = $true
                $result = $null
                try { $result = $e.Result } catch { $result = @() }
                if ($reviewGeneration -eq [int]$script:DuplicateReviewGeneration -and -not $form.IsDisposed) {
                    & $populateRelatedList @($result)
                }
            } catch { }
            try { $sender.Dispose() } catch { }
        }
        $RelatedWorker.add_RunWorkerCompleted($relatedCompletedHandler)

        # If the worker already completed before the handler was attached,
        # RunWorkerCompleted has already been raised and will not fire again.
        # Harvest its Result directly instead of losing the lookup.
        if (-not $RelatedWorker.IsBusy) {
            try {
                if (-not $relatedState.Handled) {
                    $relatedState.Handled = $true
                    # A completed BackgroundWorker does not retain a public Result
                    # property. Its result is available only from RunWorkerCompleted.
                    # This branch is a defensive diagnostic: callers must attach the
                    # completion handler before starting the worker.
                    Write-Host "WARNING: Related-media worker completed before its completion handler was attached; result was not available."
                }
            } catch { }
            try { $RelatedWorker.remove_RunWorkerCompleted($relatedCompletedHandler) } catch { }
            try { $RelatedWorker.Dispose() } catch { }
        }
    }

    if ($related.Count -eq 0) {
        # Keep the list useful even when no external references exist; the review
        # candidates above are still present and hoverable.
    }

    $relatedList.Add_SelectedIndexChanged({
        $selectedFiles = @($relatedList.SelectedItems | ForEach-Object {
            if ($null -ne $_.Tag) { $_.Tag }
        })

        if ($selectedFiles.Count -gt 0) {
            $matches = New-Object System.Collections.ArrayList
            foreach ($relatedFile in $selectedFiles) {
                # Only an exact physical path that is actually displayed in this
                # review panel may select a preview. External Related Media rows
                # therefore clear the preview selection instead of matching by name.
                $relatedPath = ''
                try { $relatedPath = ([System.IO.Path]::GetFullPath($relatedFile.FullName)).ToLowerInvariant() } catch { }
                if (-not [string]::IsNullOrWhiteSpace($relatedPath)) {
                    foreach ($entry in @($cards | Where-Object {
                        try { (([System.IO.Path]::GetFullPath($_.File.FullName)).ToLowerInvariant() -eq $relatedPath) } catch { $false }
                    })) {
                        [void]$matches.Add($entry.File)
                    }
                }
            }
            & $script:DuplicateReviewSetCardHighlight -matchFiles @($matches | Sort-Object FullName -Unique)
        }
        else {
            & $script:DuplicateReviewSetCardHighlight -matchFiles @()
        }
    })

    # ACTION BUTTONS — direct children of the review form.  Do not parent them
    # to a temporary panel; that was causing the controls to clip/disappear during
    # the maximized-form transition.

    $buttonFont = [System.Drawing.Font]::new('Segoe UI',9,[System.Drawing.FontStyle]::Bold)
    $buttonGap = 8
    $buttonHeight = 42

    $selectAll = New-Object System.Windows.Forms.Button
    $selectAll.Text = 'SELECT ALL'
    $selectAll.Size = [System.Drawing.Size]::new(190,$buttonHeight)
    $selectAll.Font = $buttonFont
    $selectAll.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $selectAll.Add_Click({ for ($i=0;$i -lt $cards.Count;$i++) { $cards[$i].Check.Checked = $true } })
    $form.Controls.Add($selectAll)

    $selectNone = New-Object System.Windows.Forms.Button
    $selectNone.Text = 'SELECT NONE'
    $selectNone.Size = [System.Drawing.Size]::new(190,$buttonHeight)
    $selectNone.Font = $buttonFont
    $selectNone.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $selectNone.Add_Click({ for ($i=0;$i -lt $cards.Count;$i++) { $cards[$i].Check.Checked = $false } })
    $form.Controls.Add($selectNone)

    $delete = New-Object System.Windows.Forms.Button
    $delete.Text = 'RECYCLE'
    $delete.Size = [System.Drawing.Size]::new(190,$buttonHeight)
    $delete.Font = $buttonFont
    $delete.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $delete.Add_Click({
        $checked = @($cards | Where-Object { $_.Check.Checked })
        $kept = @($cards | Where-Object { -not $_.Check.Checked })
        # If the review consists of exactly two images and both are selected,
        # confirm before starting any recycle operation. Choosing No leaves this
        # review window and its checkbox selections untouched for editing.
        $checkedFiles = @($checked | ForEach-Object { $_.File })
        if ($cards.Count -gt 1 -and $checkedFiles.Count -eq $cards.Count) {
            $confirmBoth = [System.Windows.Forms.MessageBox]::Show(
                $form,
                "Both images are selected for recycling.`r`n`r`nRecycle both images?",
                "RCCU - Confirm recycling both images",
                [System.Windows.Forms.MessageBoxButtons]::YesNo,
                [System.Windows.Forms.MessageBoxIcon]::Question,
                [System.Windows.Forms.MessageBoxDefaultButton]::Button2
            )
            if ($confirmBoth -ne [System.Windows.Forms.DialogResult]::Yes) {
                return
            }
        }
        $recycleStarted = $false
        if ($checkedFiles.Count -gt 0 -and $null -ne $OnRecycleRequested) {
            try { & $OnRecycleRequested $checkedFiles; $recycleStarted = $true } catch { $recycleStarted = $false }
        }
        $form.Tag = [pscustomobject]@{ Action='DELETE'; Files=$checkedFiles; RecycleStarted=$recycleStarted }
        $script:DuplicateReviewDecisionMade = $true
        # Uniform/empty-image review is a one-shot review, not the persistent
        # per-group duplicate-review window. Close it after RECYCLE so the caller
        # can finish handling the selected file(s) and continue the stage.
        if ($ReviewMode -eq 'UniformImage') {
            try { $form.Close() } catch { }
        }
    })
    $form.Controls.Add($delete)

    $skip = New-Object System.Windows.Forms.Button
    $skip.Text = 'SKIP'
    $skip.Size = [System.Drawing.Size]::new(190,$buttonHeight)
    $skip.Font = $buttonFont
    $skip.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $skip.Add_Click({ $form.Tag = [pscustomobject]@{ Action='SKIP'; Files=@() }; $script:DuplicateReviewDecisionMade = $true })
    $form.Controls.Add($skip)

    $stageSkip = New-Object System.Windows.Forms.Button
    $stageSkip.Text = 'SKIP STAGE'
    $stageSkip.Size = [System.Drawing.Size]::new(190,$buttonHeight)
    $stageSkip.Font = $buttonFont
    $stageSkip.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $stageSkip.Add_Click({
        $form.Tag = [pscustomobject]@{ Action='SKIP STAGE'; Files=@() }
        $script:StageSkipRequested[$StageNumber] = $true
        $script:DuplicateReviewDecisionMade = $true
    })
    $form.Controls.Add($stageSkip)

    # Review-window layout: keep the image/card area clear of the lower labels, and
    # give the file/reference list every available vertical pixel above the action row.
    $updateDuplicateReviewLayout = {
        try {
            $h = [int]$form.ClientSize.Height
            $w = [int]$form.ClientSize.Width
            # Explicitly size the preview surface to the actual client width on
            # every redraw/resize.  This avoids relying on a stale anchored width
            # and eliminates the unused block of space on the right side.
            $scroll.Width = [int][math]::Max(1,$w)
            $scroll.Left = 0
            $title.Left = 0
            $title.Width = [int][math]::Max(1,$w)
            $currentLabel.Left = 0
            $currentLabel.Width = [int][math]::Max(1,$w)
            $systemHeaderLabel.Left = 0
            $systemHeaderLabel.Width = [int][math]::Max(1,$w)
            $gameNameLabel.Left = 0
            $gameNameLabel.Width = [int][math]::Max(1,$w)
            $otherHeader.Left = 0
            $otherHeader.Width = [int][math]::Max(1,$w)
            $otherHeader.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
            $listTop = 548
            $buttonTop = [int][math]::Max($listTop + 100, $h - 54)
            # Keep exactly four columns.  The buttons sit at the far right, and
            # the list sits directly beside them.  The left margin is deliberately
            # the same width as the button stack, so the whole arrangement is balanced.
            # Any extra horizontal room goes ONLY into the existing FULL PATH column.
            $buttonColumnWidth = 190
            $buttonColumnGap = 14
            $sideMargin = $buttonColumnWidth

            # Buttons: flush to the far right edge of the window.
            # The button stack itself provides the right-side width.
            $buttonX = [int][math]::Max(0, $w - $buttonColumnWidth)

            # List: immediately beside the buttons, with the same left-side width as the button stack.
            $listLeft = $sideMargin
            $listWidth = [int][math]::Max(500, $buttonX - $buttonColumnGap - $listLeft)

            $relatedList.Location = [System.Drawing.Point]::new($listLeft,$listTop)
            $relatedList.Size = [System.Drawing.Size]::new($listWidth,[int][math]::Max(120,$buttonTop - $listTop - 12))
            $relatedList.Columns[0].Width = 135
            $relatedList.Columns[1].Width = 165
            $relatedList.Columns[2].Width = 390

            # Size the final column from the ListView's *client viewport*, not
            # its outer Width. The outer Width includes the border, so summing
            # columns to $listWidth leaves a few pixels of overflow and causes
            # Windows to draw a horizontal scrollbar even when all visible text
            # fits. The last column absorbs the remaining client width.
            #
            # A ListView's horizontal scrollbar is automatic: it appears when
            # the combined column widths exceed the client viewport. There is no
            # HorizontalScrollbar property to toggle. Recompute after assigning
            # the control size so this also stays correct during resize/DPI changes.
            $relatedViewportWidth = [int][math]::Max(1,$relatedList.ClientSize.Width)
            $fixedColumnWidth = [int]($relatedList.Columns[0].Width + $relatedList.Columns[1].Width + $relatedList.Columns[2].Width)
            $relatedList.Columns[3].Width = [int][math]::Max(1,$relatedViewportWidth - $fixedColumnWidth)

            # Put the five controls in a guaranteed visible vertical stack beside the list.
            # $buttonX was calculated above so the buttons stay at the far right.
            $buttonY = 0
            $selectAll.Location = [System.Drawing.Point]::new($buttonX,$listTop + $buttonY)
            $buttonY += $buttonHeight + $buttonGap
            $selectNone.Location = [System.Drawing.Point]::new($buttonX,$listTop + $buttonY)
            $buttonY += $buttonHeight + $buttonGap
            $delete.Location = [System.Drawing.Point]::new($buttonX,$listTop + $buttonY)
            $buttonY += $buttonHeight + $buttonGap
            $skip.Location = [System.Drawing.Point]::new($buttonX,$listTop + $buttonY)
            $buttonY += $buttonHeight + $buttonGap
            $stageSkip.Location = [System.Drawing.Point]::new($buttonX,$listTop + $buttonY)

            # The old bottom instruction box is no longer needed now that the
            # hover-preview behavior is established directly on the list.
        } catch { }
    }
    $form.Add_Resize({
        & $updateDuplicateReviewCardsLayout
        & $updateDuplicateReviewLayout
        try { $selectAll.BringToFront(); $selectNone.BringToFront(); $delete.BringToFront(); $skip.BringToFront(); $stageSkip.BringToFront() } catch { }
    })
    # The form becomes maximized only when it is shown. Force the final layout
    # again from Shown, after WinForms has established the real client size.
    $form.Add_Shown({
        try {
            & $updateDuplicateReviewCardsLayout
            & $updateDuplicateReviewLayout
            $selectAll.BringToFront()
            $selectNone.BringToFront()
            $delete.BringToFront()
            $skip.BringToFront()
            $stageSkip.BringToFront()
        } catch { }
    })
    & $updateDuplicateReviewCardsLayout
    & $updateDuplicateReviewLayout

    # No generic upper-left artifact scrub here.  The persistent review form is
    # fully cleared at the start of every redraw, and every intentional control
    # is explicitly created and positioned below.  A coordinate-based scrub can
    # mistake a control that is temporarily at (0,0) during layout for junk.
    # The hover preview is the only intentional floating control. Keep it
    # off-surface until the hover timer explicitly positions and shows it.
    try {
        $script:DuplicateRelatedHoverPreview.Visible = $false
        $script:DuplicateRelatedHoverPreview.Location = [System.Drawing.Point]::new([int]$form.ClientSize.Width + 100,[int]$form.ClientSize.Height + 100)
    } catch { }

    # If the next group's preload is already running, attach to that SAME worker.
    # We do not wait for it. The window is already visible and missing previews can
    # arrive individually as soon as the worker finishes. This removes the old
    # multi-second SKIP pause while still using the work already in progress.
    if ($null -ne $PreviewWorker -and $PreviewWorker.IsBusy) {
        $PreviewWorker.add_RunWorkerCompleted({
            param($sender,$e)
            $result = $null
            try {
                if ($e.Error) { throw $e.Error }
                if ($e.Cancelled) { throw 'Preview preload was cancelled.' }
                $result = $e.Result
            } catch { $result = $null; Write-Host "WARNING: Duplicate-media preview preload failed: $($_.Exception.Message)" }
            $previews = @{}
            try {
                if ($result -is [hashtable] -and $files.Count -gt 0) {
                    $firstKey = [string]$files[0].FullName
                    if ($result.ContainsKey($firstKey)) { $previews = $result[$firstKey] }
                    if ($script:DuplicateMediaPreloadResultStore) { [void]$script:DuplicateMediaPreloadResultStore.Remove($firstKey) }
                }
            } catch { }
            if ($null -eq $previews) { $previews = @{} }

            if ($reviewGeneration -ne [int]$script:DuplicateReviewGeneration -or $form.IsDisposed) {
                foreach ($img in @($previews.Values)) { if ($img -isnot [byte[]]) { try { $img.Dispose() } catch { } } }
                return
            }

            foreach ($entry in $cards) {
                $path = [string]$entry.File.FullName
                if ($previews.ContainsKey($path) -and $null -eq $entry.Picture.Image) {
                    try {
                        $previewValue = $previews[$path]
                        if ($previewValue -is [byte[]]) {
                            $previewBitmap = Convert-DuplicateMediaPreviewBytesToBitmap -Bytes $previewValue
                            if ($previewBitmap) { $entry.Picture.Image = $previewBitmap }
                        } else {
                            $entry.Picture.Image = $previewValue
                        }
                        $previews.Remove($path)
                    } catch { }
                }
            }
            foreach ($img in @($previews.Values)) { if ($img -isnot [byte[]]) { try { $img.Dispose() } catch { } } }
        })
    }
    elseif ($missingPreviewFiles.Count -gt 0) {
        # Fallback for a genuinely unprepared group. It is still asynchronous;
        # showing the window takes priority over decoding its artwork.
        $worker = New-Object System.ComponentModel.BackgroundWorker
        $worker.WorkerSupportsCancellation = $true
        $stateFiles = @($missingPreviewFiles)
        $worker.add_DoWork({
            param($sender,$e)
            try { $e.Result = Get-DuplicateMediaPreviewPreloadData -Groups (,@($stateFiles)) }
            catch { $e.Result = @{} }
        })
        $worker.add_RunWorkerCompleted({
            param($sender,$e)
            $result = $null
            try { $result = $e.Result } catch { $result = $null }
            $previews = @{}
            try {
                if ($result -is [hashtable] -and $stateFiles.Count -gt 0) {
                    $firstKey = [string]$stateFiles[0].FullName
                    if ($result.ContainsKey($firstKey)) { $previews = $result[$firstKey] }
                }
            } catch { }
            if ($null -eq $previews) { $previews = @{} }
            if ($reviewGeneration -ne [int]$script:DuplicateReviewGeneration -or $form.IsDisposed) {
                foreach ($img in @($previews.Values)) { if ($img -isnot [byte[]]) { try { $img.Dispose() } catch { } } }
                try { $sender.Dispose() } catch { }
                return
            }
            foreach ($entry in $cards) {
                $path = [string]$entry.File.FullName
                if ($previews.ContainsKey($path) -and $null -eq $entry.Picture.Image) {
                    try {
                        $previewValue = $previews[$path]
                        if ($previewValue -is [byte[]]) {
                            $previewBitmap = Convert-DuplicateMediaPreviewBytesToBitmap -Bytes $previewValue
                            if ($previewBitmap) { $entry.Picture.Image = $previewBitmap }
                        } else {
                            $entry.Picture.Image = $previewValue
                        }
                        $previews.Remove($path)
                    } catch { }
                }
            }
            foreach ($img in @($previews.Values)) { if ($img -isnot [byte[]]) { try { $img.Dispose() } catch { } } }
            try { $sender.Dispose() } catch { }
        })
        $worker.RunWorkerAsync()
    }

    # Safety pump: if a background preview worker finishes immediately after the
    # window is shown, RunWorkerCompleted normally paints the cards. This one-shot
    # timer is only a guard against a completion racing the redraw generation.
    $previewPump = New-Object System.Windows.Forms.Timer
    $previewPump.Interval = 100
    $previewPump.Add_Tick({
        try {
            if ($script:StopRequested -or $form.IsDisposed) { $previewPump.Stop(); $previewPump.Dispose(); return }
            $allVisible = $true
            foreach ($entry in $cards) { if ($null -eq $entry.Picture.Image) { $allVisible = $false; break } }
            if ($allVisible) { $previewPump.Stop(); $previewPump.Dispose() }
        } catch { }
    })
    $previewPump.Start()

    $selectAll.Add_Click({
        foreach ($item in $cards) { $item.Check.Checked = $true }
        if ($cards.Count -gt 0) { $cards[0].Check.Checked = $false }
    })
    $selectNone.Add_Click({ foreach ($item in $cards) { $item.Check.Checked = $false } })

    $form.Add_KeyDown({
        param($sender,$e)
        if ($e.KeyCode -eq [System.Windows.Forms.Keys]::Escape) {
            $form.Tag = [pscustomobject]@{ Action='SKIP'; Files=@() }
            $script:DuplicateReviewDecisionMade = $true
        }
    })

    # Theme the window only when it is first created. Windows theme does not
    # change between duplicate groups, so recursively walking every control on
    # every transition is unnecessary work.
    Set-WindowsThemeForForm $form
    try { $form.ResumeLayout($false) } catch { }
    try { $form.PerformLayout() } catch { }
    Write-DuplicateMediaTransitionTiming -Label ("controls/layout ready for '{0}'" -f (Get-RccuDisplayGameTitle $MediaContextKey)) -StartTicks $transitionStartTicks

    # Persistent modeless review window. The scanner resets the decision flag
    # for each group, redraws this same window, and leaves it open between
    # groups. This removes the close/create/display churn that caused the
    # long pause between duplicate-media instances.
    $script:DuplicateReviewDecisionMade = $false
    $form.Tag = [pscustomobject]@{ Action='SKIP'; Files=@() }
    # Final safety check: a Form may have been closed/disposed by the user while
    # a previous duplicate group was being processed. Rebuild instead of calling
    # Show() on that dead WinForms handle.
    if ($form.IsDisposed -or $form.Disposing) {
        # The form was closed during layout/event processing. Start this same
        # review group again with a clean form rather than ever calling Show()
        # on the disposed instance.
        return Show-DuplicateMediaDialog -Files $Files -CurrentMediaDirectory $CurrentMediaDirectory -RelatedFiles $RelatedFiles -MediaContextKey $MediaContextKey -ExistingForm $null -PreloadedPreviews $PreloadedPreviews -PreviewWorker $PreviewWorker -RelatedWorker $RelatedWorker -OnRecycleRequested $OnRecycleRequested -ReviewMode $ReviewMode -StageNumber $StageNumber
    }
    if (-not $form.Visible) { $form.Show() }
    if (-not $form.IsDisposed -and -not $form.Disposing) {
        $form.Activate()
        $form.BringToFront()
    }
    Write-DuplicateMediaTransitionTiming -Label ("window shown for '{0}'" -f (Get-RccuDisplayGameTitle $MediaContextKey)) -StartTicks $transitionStartTicks
    while (-not $script:DuplicateReviewDecisionMade -and $form.Visible) {
        [System.Windows.Forms.Application]::DoEvents()
        [System.Threading.Thread]::Sleep(10)
        if ($script:StopRequested) {
            $form.Tag = [pscustomobject]@{ Action='SKIP'; Files=@() }
            $script:DuplicateReviewDecisionMade = $true
            break
        }
    }
    return [pscustomobject]@{ Result=$form.Tag; Form=$form }
}

function Get-RccuPreviousDuplicateMediaGroups {
    param([string]$LogPath)
    $snapshot = Read-RccuStageSidecar 5
    if ($null -eq $snapshot -or $null -eq $snapshot.Groups) { return @() }
    $result = New-Object System.Collections.ArrayList
    foreach ($group in @($snapshot.Groups)) {
        $existing = New-Object System.Collections.ArrayList
        foreach ($relativePath in @($group.Files)) {
            try {
                $fullPath = [System.IO.Path]::GetFullPath((Join-Path $Root ([string]$relativePath)))
                $rootPrefix = [System.IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'
                if (-not $fullPath.StartsWith($rootPrefix,[System.StringComparison]::OrdinalIgnoreCase)) { continue }
                if (Test-Path -LiteralPath $fullPath -PathType Leaf) { [void]$existing.Add((Get-Item -LiteralPath $fullPath -ErrorAction Stop)) }
            } catch { }
        }
        if ($existing.Count -ge 2) {
            [void]$result.Add([pscustomobject]@{Key=[string]$group.Key;Directory=[string]$group.Directory;Files=@($existing | Sort-Object @{Expression='LastWriteTime';Descending=$true},Name)})
        }
    }
    return @($result)
}


function Get-DuplicateMediaReviewData {
    param(
        [Parameter(Mandatory=$true)][System.IO.FileInfo[]]$Files,
        [Parameter(Mandatory=$true)][string]$CurrentDirectory,
        [Parameter(Mandatory=$true)][string]$RootPath,
        [Parameter(Mandatory=$true)][string[]]$ImageExtensions,
        [object]$ReferenceIndex = $null
    )

    $sorted = @($Files | Sort-Object @{Expression='LastWriteTime';Descending=$true}, Name)
    $contextKeys = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($currentFile in $sorted) {
        $k = Get-RccuMediaContextKey $currentFile.Name
        if (-not [string]::IsNullOrWhiteSpace($k)) { [void]$contextKeys.Add($k) }
    }

    $relatedFiles = @()

    # Stage 5 builds the cross-directory reference index ONCE before review begins.
    # When that index is supplied, every duplicate group uses O(1)-style lookups
    # instead of recursively walking the entire media tree again. This keeps the
    # OTHER MEDIA DIRECTORIES list populated for every group without repeatedly
    # hammering the filesystem.
    if ($null -ne $ReferenceIndex) {
        try {
            $relatedMap = $ReferenceIndex.Context
            $relaxedMap = $ReferenceIndex.Relaxed
            $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

            foreach ($currentFile in $sorted) {
                $k = Get-RccuMediaContextKey $currentFile.Name
                if (-not [string]::IsNullOrWhiteSpace($k) -and $relatedMap.ContainsKey($k)) {
                    foreach ($candidate in @($relatedMap[$k])) {
                        if ($candidate.Directory.FullName.TrimEnd('\').ToLowerInvariant() -ne $CurrentDirectory.TrimEnd('\').ToLowerInvariant()) {
                            [void]$seen.Add($candidate.FullName)
                        }
                    }
                }
                try {
                    $stem = [System.IO.Path]::GetFileNameWithoutExtension($currentFile.Name)
                    foreach ($suffix in ($RccuMediaFilenameSuffixMap.Keys | Sort-Object Length -Descending)) {
                        if ($stem.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase)) {
                            $stem = $stem.Substring(0, $stem.Length - $suffix.Length).Trim(' ','-','_','.')
                            break
                        }
                    }
                    $rk = Get-RccuMediaTitleKey $stem
                    if (-not [string]::IsNullOrWhiteSpace($rk) -and $relaxedMap.ContainsKey($rk)) {
                        foreach ($candidate in @($relaxedMap[$rk])) {
                            if ($candidate.Directory.FullName.TrimEnd('\').ToLowerInvariant() -ne $CurrentDirectory.TrimEnd('\').ToLowerInvariant()) {
                                [void]$seen.Add($candidate.FullName)
                            }
                        }
                    }
                } catch { }
            }
            $relatedFiles = @($seen | ForEach-Object { Get-Item -LiteralPath $_ -ErrorAction SilentlyContinue } | Where-Object { $null -ne $_ })
        } catch { $relatedFiles = @() }
    }
    else {
        # Fallback for callers outside the Stage 5 scanner.
        $candidateFiles = @()
        try {
            $mediaRoot = Join-Path $RootPath 'media'
            if ($contextKeys.Count -gt 0 -and (Test-Path -LiteralPath $mediaRoot -PathType Container)) {
                $candidateFiles = @(Get-ChildItem -LiteralPath $mediaRoot -File -Recurse -ErrorAction SilentlyContinue | Where-Object {
                    -not (Test-IsRccuRecoveryPath $_.FullName) -and
                    -not (Test-IsRccuXmlNamedFile $_) -and
                    ($ImageExtensions -contains $_.Extension.ToLowerInvariant()) -and
                    ($_.Directory.FullName.TrimEnd('\').ToLowerInvariant() -ne $CurrentDirectory.TrimEnd('\').ToLowerInvariant()) -and
                    ($null -ne (Get-RccuCanonicalMediaDirectory (Split-Path -Path $_.DirectoryName -Leaf)))
                })
                $relatedFiles = @($candidateFiles | Where-Object {
                    $candidateKey = Get-RccuMediaContextKey $_.Name
                    -not [string]::IsNullOrWhiteSpace($candidateKey) -and $contextKeys.Contains($candidateKey)
                })
            }
        } catch { $relatedFiles = @() }

        if ($relatedFiles.Count -eq 0 -and $candidateFiles.Count -gt 0) {
            try {
                $relaxedKeys = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)
                foreach ($currentFile in $sorted) {
                    try {
                        $stem = [System.IO.Path]::GetFileNameWithoutExtension($currentFile.Name)
                        foreach ($suffix in ($RccuMediaFilenameSuffixMap.Keys | Sort-Object Length -Descending)) {
                            if ($stem.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase)) {
                                $stem = $stem.Substring(0, $stem.Length - $suffix.Length).Trim(' ','-','_','.')
                                break
                            }
                        }
                        $relaxed = Get-RccuMediaTitleKey $stem
                        if (-not [string]::IsNullOrWhiteSpace($relaxed)) { [void]$relaxedKeys.Add($relaxed) }
                    } catch { }
                }
                if ($relaxedKeys.Count -gt 0) {
                    $relatedFiles = @($candidateFiles | Where-Object {
                        try {
                            $stem = [System.IO.Path]::GetFileNameWithoutExtension($_.Name)
                            foreach ($suffix in ($RccuMediaFilenameSuffixMap.Keys | Sort-Object Length -Descending)) {
                                if ($stem.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase)) {
                                    $stem = $stem.Substring(0, $stem.Length - $suffix.Length).Trim(' ','-','_','.')
                                    break
                                }
                            }
                            $relaxed = Get-RccuMediaTitleKey $stem
                            -not [string]::IsNullOrWhiteSpace($relaxed) -and $relaxedKeys.Contains($relaxed)
                        } catch { $false }
                    })
                }
            } catch { $relatedFiles = @() }
        }
    }

    # Preload only the current group's preview images. The caller keeps exactly
    # one future group in flight; this prevents the old image-decode pause while
    # also preventing an unbounded memory queue.
    $previews = @{}
    foreach ($file in $sorted) {
        if ($script:StopRequested) { break }
        try {
            $stream = $null; $image = $null; $thumb = $null
            try {
                $stream = New-Object System.IO.FileStream($file.FullName,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,[System.IO.FileShare]::ReadWrite)
                $image = [System.Drawing.Image]::FromStream($stream)
                $thumb = New-Object System.Drawing.Bitmap(334,218)
                $thumb.SetResolution(96,96)
                $graphics = [System.Drawing.Graphics]::FromImage($thumb)
                try {
                    $graphics.Clear([System.Drawing.Color]::FromArgb(35,35,35))
                    $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
                    $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                    $scale = [math]::Min(334.0 / [double]$image.Width, 218.0 / [double]$image.Height)
                    $w = [int][math]::Max(1,[math]::Round($image.Width * $scale))
                    $h = [int][math]::Max(1,[math]::Round($image.Height * $scale))
                    $x = [int]((334 - $w) / 2); $y = [int]((218 - $h) / 2)
                    $graphics.DrawImage($image,$x,$y,$w,$h)
                } finally { $graphics.Dispose() }
                # Return a self-contained PNG byte array, not a GDI+ Bitmap.
                # Bitmaps created on a BackgroundWorker can fail to paint reliably
                # once they cross into the WinForms UI thread. The PNG is tiny and
                # the UI creates its own detached Bitmap from it.
                $pngStream = New-Object System.IO.MemoryStream
                try {
                    $thumb.Save($pngStream,[System.Drawing.Imaging.ImageFormat]::Png)
                    $previews[$file.FullName] = $pngStream.ToArray()
                } finally {
                    $pngStream.Dispose()
                }
                $thumb.Dispose()
                $thumb = $null
            } finally {
                if ($image) { $image.Dispose() }
                if ($stream) { $stream.Dispose() }
                if ($thumb) { $thumb.Dispose() }
            }
        } catch { }
    }

    return [pscustomobject]@{ Files=$sorted; RelatedFiles=@($relatedFiles); Previews=$previews; ContextKey=(Get-RccuMediaContextKey $sorted[0].Name) }
}

function Get-DuplicateMediaRelatedFiles {
    param(
        [Parameter(Mandatory=$true)][System.IO.FileInfo[]]$Files,
        [Parameter(Mandatory=$true)][string]$CurrentDirectory,
        [Parameter(Mandatory=$true)][object]$ReferenceIndex
    )

    $sorted = @($Files | Sort-Object @{Expression='LastWriteTime';Descending=$true}, Name)
    if ($sorted.Count -eq 0 -or $null -eq $ReferenceIndex) { return @() }

    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $currentDirKey = $CurrentDirectory.TrimEnd('\').ToLowerInvariant()

    foreach ($currentFile in $sorted) {
        # Match by the exact RCCU media-context key first.
        try {
            $contextKey = Get-RccuMediaContextKey $currentFile.Name
            if (-not [string]::IsNullOrWhiteSpace($contextKey) -and $ReferenceIndex.Context.ContainsKey($contextKey)) {
                foreach ($candidate in @($ReferenceIndex.Context[$contextKey])) {
                    if ($null -ne $candidate -and $candidate.Directory.FullName.TrimEnd('\').ToLowerInvariant() -ne $currentDirKey) {
                        [void]$seen.Add($candidate.FullName)
                    }
                }
            }
        } catch { }

        # Also match by the relaxed title key.  This catches media packs whose
        # filenames differ in region/tag/copy decoration but still refer to the
        # same game.  This lookup is independent of the preview worker.
        try {
            $stem = [System.IO.Path]::GetFileNameWithoutExtension($currentFile.Name)
            foreach ($suffix in ($RccuMediaFilenameSuffixMap.Keys | Sort-Object Length -Descending)) {
                if ($stem.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $stem = $stem.Substring(0, $stem.Length - $suffix.Length).Trim(' ','-','_','.')
                    break
                }
            }
            $relaxedKey = Get-RccuMediaTitleKey $stem
            if (-not [string]::IsNullOrWhiteSpace($relaxedKey) -and $ReferenceIndex.Relaxed.ContainsKey($relaxedKey)) {
                foreach ($candidate in @($ReferenceIndex.Relaxed[$relaxedKey])) {
                    if ($null -ne $candidate -and $candidate.Directory.FullName.TrimEnd('\').ToLowerInvariant() -ne $currentDirKey) {
                        [void]$seen.Add($candidate.FullName)
                    }
                }
            }
        } catch { }
    }

    return @($seen | ForEach-Object { Get-Item -LiteralPath $_ -ErrorAction SilentlyContinue } | Where-Object { $null -ne $_ } | Sort-Object DirectoryName,Name)
}

function Convert-DuplicateMediaPreviewBytesToBitmap {
    param([byte[]]$Bytes)
    if ($null -eq $Bytes -or $Bytes.Length -eq 0) { return $null }
    $stream = $null
    $image = $null
    $bitmap = $null
    try {
        $stream = New-Object System.IO.MemoryStream(,$Bytes)
        $image = [System.Drawing.Image]::FromStream($stream)
        $bitmap = New-Object System.Drawing.Bitmap($image)
        return $bitmap
    }
    catch { if ($bitmap) { try { $bitmap.Dispose() } catch {} }; return $null }
    finally {
        if ($image) { try { $image.Dispose() } catch {} }
        if ($stream) { try { $stream.Dispose() } catch {} }
    }
}

function Get-DuplicateMediaPreviewPreloadData {
    param([Parameter(Mandatory=$true)][System.Collections.IEnumerable]$Groups)
    $previewsByGroup = @{}
    foreach ($group in @($Groups)) {
        $groupFiles = @($group)
        $previews = @{}
        foreach ($file in $groupFiles) {
            if ($script:StopRequested) { break }
            try {
                $stream = $null; $image = $null; $thumb = $null; $graphics = $null
                try {
                    $stream = New-Object System.IO.FileStream($file.FullName,[System.IO.FileMode]::Open,[System.IO.FileAccess]::Read,[System.IO.FileShare]::ReadWrite)
                    $image = [System.Drawing.Image]::FromStream($stream)
                    $thumb = New-Object System.Drawing.Bitmap(334,218)
                    $thumb.SetResolution(96,96)
                    $graphics = [System.Drawing.Graphics]::FromImage($thumb)
                    $graphics.Clear([System.Drawing.Color]::FromArgb(35,35,35))
                    # Preview thumbnails do not need the most expensive interpolation modes.
                    $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::Bilinear
                    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::None
                    $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Default
                    $scale = [math]::Min(334.0 / [double]$image.Width, 218.0 / [double]$image.Height)
                    $w = [int][math]::Max(1,[math]::Round($image.Width * $scale))
                    $h = [int][math]::Max(1,[math]::Round($image.Height * $scale))
                    $x = [int]((334 - $w) / 2); $y = [int]((218 - $h) / 2)
                    $graphics.DrawImage($image,$x,$y,$w,$h)
                    $pngStream = New-Object System.IO.MemoryStream
                    try {
                        $thumb.Save($pngStream,[System.Drawing.Imaging.ImageFormat]::Png)
                        $previews[$file.FullName] = $pngStream.ToArray()
                    } finally {
                        $pngStream.Dispose()
                    }
                    $thumb.Dispose()
                    $thumb = $null
                } finally {
                    if ($graphics) { $graphics.Dispose() }
                    if ($image) { $image.Dispose() }
                    if ($stream) { $stream.Dispose() }
                    if ($thumb) { $thumb.Dispose() }
                }
            } catch { }
        }
        if ($groupFiles.Count -gt 0) { $previewsByGroup[[string]$groupFiles[0].FullName] = $previews }
    }
    return $previewsByGroup
}

function Start-DuplicateMediaPreload {
    param([Parameter(Mandatory=$true)][object[]]$Groups)
    $worker = New-Object System.ComponentModel.BackgroundWorker
    $worker.WorkerSupportsCancellation = $true
    $state = @($Groups)
    if ($null -eq $script:DuplicateMediaPreloadResultStore) {
        $script:DuplicateMediaPreloadResultStore = [hashtable]::Synchronized(@{})
    }
    $resultStore = $script:DuplicateMediaPreloadResultStore
    # Discard any orphaned result for this group from an interrupted prior review.
    # A failed new preload must never let the UI consume stale thumbnails.
    try {
        $firstGroup = @($state[0])
        if ($firstGroup.Count -gt 0 -and $null -ne $firstGroup[0].FullName) {
            [void]$resultStore.Remove([string]$firstGroup[0].FullName)
        }
    } catch { }
    $worker.add_DoWork({
        param($sender,$e)
        try {
            $computed = Get-DuplicateMediaPreviewPreloadData -Groups $state
            $e.Result = $computed
            if ($computed -is [hashtable]) {
                foreach ($resultKey in $computed.Keys) { $resultStore[[string]$resultKey] = $computed[$resultKey] }
            }
        }
        catch { $e.Result = @{} }
    }.GetNewClosure())
    $worker.RunWorkerAsync()
    return $worker
}

function Wait-DuplicateMediaPreload {
    param([System.ComponentModel.BackgroundWorker]$Worker)
    if ($null -eq $Worker) { return @{} }
    try {
        while ($Worker.IsBusy) {
            [System.Windows.Forms.Application]::DoEvents()
            [System.Threading.Thread]::Sleep(5)
        }
    }
    catch { Write-Host "WARNING: Error while waiting for duplicate-media preview preload: $($_.Exception.Message)" }
    finally { try { $Worker.Dispose() } catch { } }
    # The result is consumed by the review form's RunWorkerCompleted handler or
    # by the shared result store when the worker finished before the form opened.
    return @{}
}

function Build-DuplicateMediaReferenceIndex {
    param(
        [Parameter(Mandatory=$true)][string]$RootPath,
        [Parameter(Mandatory=$true)][string[]]$ImageExtensions
    )

    $context = @{}
    $relaxed = @{}
    $mediaRoot = Join-Path $RootPath 'media'
    if (-not (Test-Path -LiteralPath $mediaRoot -PathType Container)) {
        return [pscustomobject]@{ Context=$context; Relaxed=$relaxed }
    }

    try {
        $files = @(Get-ChildItem -LiteralPath $mediaRoot -File -Recurse -ErrorAction SilentlyContinue | Where-Object {
            -not (Test-IsRccuRecoveryPath $_.FullName) -and
            -not (Test-IsRccuXmlNamedFile $_) -and
            ($ImageExtensions -contains $_.Extension.ToLowerInvariant())
        })

        foreach ($file in $files) {
            try {
                $key = Get-RccuMediaContextKey $file.Name
                if (-not [string]::IsNullOrWhiteSpace($key)) {
                    if (-not $context.ContainsKey($key)) { $context[$key] = New-Object System.Collections.ArrayList }
                    [void]$context[$key].Add($file)
                }
            } catch { }

            try {
                $stem = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
                foreach ($suffix in ($RccuMediaFilenameSuffixMap.Keys | Sort-Object Length -Descending)) {
                    if ($stem.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $stem = $stem.Substring(0, $stem.Length - $suffix.Length).Trim(' ','-','_','.')
                        break
                    }
                }
                $key = Get-RccuMediaTitleKey $stem
                if (-not [string]::IsNullOrWhiteSpace($key)) {
                    if (-not $relaxed.ContainsKey($key)) { $relaxed[$key] = New-Object System.Collections.ArrayList }
                    [void]$relaxed[$key].Add($file)
                }
            } catch { }
        }
    } catch { }

    return [pscustomobject]@{ Context=$context; Relaxed=$relaxed }
}

function Invoke-DuplicateMediaScanner {
    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 5 - DUPLICATE MEDIA SCANNER"
    Write-Host "============================================================"

    # Stage 5 must make its own previous-results decision just like every other stage.
    # This prompt was accidentally omitted, which caused Stage 5 to silently proceed
    # without asking whether to import the existing duplicate-media results.
    $previousChoice = Invoke-RccuStagePreviousDecision 5
    Set-Content -LiteralPath $DuplicateMediaLog -Value "RCCU Stage 5 - Duplicate Media Scanner - $(Get-Date)"
    Add-Content -LiteralPath $DuplicateMediaLog -Value "Date Scanned: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))"
    Add-Content -LiteralPath $DuplicateMediaLog -Value "System: $Root"
    Add-Content -LiteralPath $DuplicateMediaLog -Value "Scope: exact individual media directory only"

    $previousGroups = @()
    $usingPreviousData = [bool]$script:PreviousImportSelections[5]
    if ($usingPreviousData) {
        $previousGroups = @(Get-RccuPreviousDuplicateMediaGroups -LogPath $DuplicateMediaLog)
        if ($previousGroups.Count -gt 0) {
            Write-Host "Previous Stage 5 data imported: $($previousGroups.Count) duplicate group(s)."
        } else {
            $stage5Snapshot = Read-RccuStageSidecar 5
            if ($stage5Snapshot -and @($stage5Snapshot.Groups).Count -eq 0) {
                Add-Content -LiteralPath $DuplicateMediaLog -Value "DATA SOURCE: IMPORTED PREVIOUS RCCU RESULTS"
                Add-Content -LiteralPath $DuplicateMediaLog -Value "IMPORTED PREVIOUS RESULTS: duplicate media group count=0; fresh enumeration skipped by user choice."
                Update-Stage 5 100 "Imported previous Stage 5 result: no duplicate media groups."
                return $true
            }
            Write-Host "Previous Stage 5 data was accepted, but no valid duplicate groups remain on disk. RCCU will perform a fresh Stage 5 scan."
            $usingPreviousData = $false
        }
    }

    if ($usingPreviousData) { Add-Content -LiteralPath $DuplicateMediaLog -Value "DATA SOURCE: IMPORTED PREVIOUS RCCU RESULTS" } else { Add-Content -LiteralPath $DuplicateMediaLog -Value "DATA SOURCE: FRESH SCAN" }
    Add-Content -LiteralPath $DuplicateMediaLog -Value ""

    $imageExtensions = @('.png','.jpg','.jpeg','.bmp','.gif','.tif','.tiff')
    $allImages = @()
    $duplicateGroups = @()
    if ($usingPreviousData) {
        $duplicateGroups = @($previousGroups | ForEach-Object { ,@($_.Files) })
        $allImages = @($previousGroups | ForEach-Object { $_.Files } | Sort-Object FullName -Unique)
    } else {
        try {
            $allImages = @(
                Get-ChildItem -LiteralPath $Root -File -Recurse -ErrorAction SilentlyContinue |
                Where-Object {
                    -not (Test-IsRccuRecoveryPath $_.FullName) -and
                    $imageExtensions -contains $_.Extension.ToLowerInvariant()
                }
            )
        } catch { $allImages = @() }
    }

    if ($allImages.Count -eq 0) {
        Add-Content -LiteralPath $DuplicateMediaLog -Value 'No recognized image files found.'
        Add-Content -LiteralPath $DuplicateMediaLog -Value 'RESULT: COMPLETED | Scanned=0 | Duplicate groups=0'
        Write-RccuStageSidecar 5 ([pscustomobject]@{Stage=5;Version=$script:RccuVersion;Root=$Root;Status='Completed';Groups=@();Scanned=0;Reviewed=0;Recycled=0;Skipped=0})
        Update-Stage 5 100 'No recognized image files found.'
        return $true
    }

    $referenceIndex = Build-DuplicateMediaReferenceIndex -RootPath $Root -ImageExtensions $imageExtensions
    Write-Host "Built duplicate-media reference index once for Stage 5."

    if (-not $usingPreviousData) {
        $groups = @{}
        foreach ($file in $allImages) {
            $key = Get-DuplicateMediaKey -File $file
            if ([string]::IsNullOrWhiteSpace($key)) { continue }
            $dirKey = $file.Directory.FullName.TrimEnd('\').ToLowerInvariant()
            $groupKey = "$dirKey|$key"
            if (-not $groups.ContainsKey($groupKey)) { $groups[$groupKey] = New-Object System.Collections.ArrayList }
            [void]$groups[$groupKey].Add($file)
        }
        $duplicateGroups = @($groups.Values | Where-Object { $_.Count -gt 1 })
    }

    $totalGroups = $duplicateGroups.Count
    $reviewed = 0
    $deleted = 0
    $skipped = 0

    Write-Host "Image files scanned: $($allImages.Count)"
    Write-Host "Duplicate groups found: $totalGroups"

    $reviewForm = $null
    $preloadWorkers = @{}
    $recycleWorkers = New-Object System.Collections.ArrayList

    for ($groupIndex = 0; $groupIndex -lt $duplicateGroups.Count; $groupIndex++) {
        $group = $duplicateGroups[$groupIndex]
        if ($script:StopRequested -or $script:StageSkipRequested[5]) { break }
        Wait-IfPaused
        if ($script:StopRequested) { break }

        $sorted = @($group | Sort-Object @{Expression='LastWriteTime';Descending=$true}, Name)
        $directory = $sorted[0].Directory.FullName
        $key = Get-DuplicateMediaKey -File $sorted[0]
        $previewKey = [string]$sorted[0].FullName
        Add-Content -LiteralPath $DuplicateMediaLog -Value ""
        Add-Content -LiteralPath $DuplicateMediaLog -Value "GROUP: $key"
        Add-Content -LiteralPath $DuplicateMediaLog -Value "DIRECTORY: $directory"
        foreach ($f in $sorted) { Add-Content -LiteralPath $DuplicateMediaLog -Value "  $($f.FullName)" }

        if ($script:AutomaticYesAll) {
            $toRecycle = @($sorted | Select-Object -Skip 1)
        }
        else {
            $currentDirectory = $sorted[0].Directory.FullName

            $preloadedPreviews = @{}
            $currentPreviewWorker = $null
            if ($preloadWorkers.ContainsKey($previewKey)) {
                $currentPreviewWorker = $preloadWorkers[$previewKey]
                # Critical: NEVER wait here. If the worker has completed, harvest its
                # result immediately. If it is still decoding, pass the worker to the
                # dialog and let the already-running work populate the cards later.
                if (-not $currentPreviewWorker.IsBusy) {
                    # The worker may have finished before a review-form completion
                    # handler could be attached. Read its captured result from the
                    # synchronized store; BackgroundWorker has no Result property.
                    try {
                        if ($script:DuplicateMediaPreloadResultStore -and $script:DuplicateMediaPreloadResultStore.ContainsKey($previewKey)) {
                            $preloadedPreviews = $script:DuplicateMediaPreloadResultStore[$previewKey]
                            [void]$script:DuplicateMediaPreloadResultStore.Remove($previewKey)
                        }
                    } catch { $preloadedPreviews = @{} }
                    $preloadWorkers.Remove($previewKey)
                    try { $currentPreviewWorker.Dispose() } catch { }
                    $currentPreviewWorker = $null
                }
            }

            # The reference index is already built once for the entire stage, so this
            # lookup is deliberately performed directly here.  It is an in-memory
            # indexed lookup, not a recursive filesystem scan.  Keeping the result
            # synchronous removes the BackgroundWorker/thread handoff entirely and
            # guarantees that Show-DuplicateMediaDialog receives the actual reference
            # files instead of racing a worker that can finish before/after the form
            # is rebuilt.
            $relatedFiles = @(Get-DuplicateMediaRelatedFiles -Files $sorted -CurrentDirectory $currentDirectory -ReferenceIndex $referenceIndex)
            $relatedWorker = $null

            # Keep exactly one preview worker available. The immediate next group gets
            # the preview worker. The scanner never waits for it; once the group is consumed
            # the next group becomes the sole preload target.
            for ($futureOffset=1; $futureOffset -le 1; $futureOffset++) {
                $futureIndex = $groupIndex + $futureOffset
                if ($futureIndex -ge $duplicateGroups.Count) { break }
                $futureSorted = @($duplicateGroups[$futureIndex] | Sort-Object @{Expression='LastWriteTime';Descending=$true}, Name)
                $futureKey = [string]$futureSorted[0].FullName
                if (-not $preloadWorkers.ContainsKey($futureKey)) {
                    $preloadWorkers[$futureKey] = Start-DuplicateMediaPreload -Groups (,@($futureSorted))
                }
            }

            # Track successful immediate recycle operations separately from the
            # BackgroundWorker queue so the Stage 5 summary counts both paths once.
            $callbackRecycleState = [pscustomobject]@{ Count = 0 }
            $startRecycleAsync = {
                param([System.IO.FileInfo[]]$FilesToRecycle)
                if (@($FilesToRecycle).Count -le 0) { return }
                try {
                    $driveRoot = [System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($FilesToRecycle[0].FullName))
                    if ($script:RecycleMode -eq 'Uninitialized' -or $script:RecycleDriveRoot -ne $driveRoot) {
                        Initialize-RecycleStrategy -RootPath $FilesToRecycle[0].FullName
                    }
                } catch { }
                # Recycle immediately. Do not leave a background worker running when
                # the user closes RCCU; otherwise a just-recycled file can survive the
                # UI session and be offered again on the next run.
                foreach ($fileToRecycle in @($FilesToRecycle)) {
                    try {
                        Move-FileToRecycleBin -Path $fileToRecycle.FullName
                        $callbackRecycleState.Count++
                        Add-Content -LiteralPath $DuplicateMediaLog -Value "  RECYCLED: $($fileToRecycle.FullName)"
                    } catch {
                        # Continue through the selection and keep the UI from starting
                        # a second recycle attempt for files already processed.
                        try { Add-Content -LiteralPath $DuplicateMediaLog -Value "  RECYCLE FAILED: $($fileToRecycle.FullName) | $($_.Exception.Message)" } catch { }
                        Write-Host "WARNING: Could not recycle '$($fileToRecycle.FullName)': $($_.Exception.Message)"
                    }
                }
            }.GetNewClosure()
            $transitionTicks = [System.Diagnostics.Stopwatch]::GetTimestamp()
            Write-DuplicateMediaTransitionTiming -Label ("begin group $($groupIndex + 1) '$key'") -StartTicks $transitionTicks
            $reviewResult = Show-DuplicateMediaDialog -Files $sorted -CurrentMediaDirectory $currentDirectory -RelatedFiles $relatedFiles -MediaContextKey $key -ExistingForm $reviewForm -PreloadedPreviews $preloadedPreviews -PreviewWorker $currentPreviewWorker -RelatedWorker $relatedWorker -OnRecycleRequested $startRecycleAsync
            $reviewForm = $reviewResult.Form
            $result = $reviewResult.Result
            Write-DuplicateMediaTransitionTiming -Label ("decision returned for '$key'") -StartTicks $transitionTicks
            if ($result.Action -eq 'SKIP STAGE') {
                $script:StageSkipRequested[5] = $true
                break
            }
            if ($result.Action -eq 'SKIP') { $skipped++; $reviewed++; continue }
            if ($result.Action -eq 'KEEP ALL') { $reviewed++; continue }
            if ($result.Action -eq 'DELETE ALL') {
                $toRecycle = @($result.Files)
                Write-Host "Recycling ALL copies in duplicate media group: $($toRecycle.Count) file(s)"
            }
            else {
                $toRecycle = @($result.Files)
            }
        }

        if (@($toRecycle).Count -gt 0) {
            # Interactive duplicate-review recycle requests are normally started by the
            # button click itself, before the dialog returns, so the next group
            # can be shown without waiting for the filesystem/recycle operation.
            $recycleAlreadyStarted = $false
            try { $recycleAlreadyStarted = [bool]$result.RecycleStarted } catch { $recycleAlreadyStarted = $false }
            if ($recycleAlreadyStarted) {
                # The review-button callback recycled these files synchronously.
                # Include its successful count and do not enqueue the same files again.
                $deleted += [int]$callbackRecycleState.Count
            }
            if (-not $recycleAlreadyStarted) {
                try {
                    $driveRoot = [System.IO.Path]::GetPathRoot([System.IO.Path]::GetFullPath($toRecycle[0].FullName))
                    if ($script:RecycleMode -eq 'Uninitialized' -or $script:RecycleDriveRoot -ne $driveRoot) {
                        Initialize-RecycleStrategy -RootPath $toRecycle[0].FullName
                    }
                } catch { }
                [void]$recycleWorkers.Add((Start-DuplicateMediaRecycleWorker -Files @($toRecycle) -LogPath $DuplicateMediaLog))
            }
            # Keep at most two storage operations in flight, but never wait for
            # the current one if doing so would block the next review group.
            while ($recycleWorkers.Count -gt 2) {
                $finished = Wait-DuplicateMediaRecycleWorker -Worker $recycleWorkers[0]
                $deleted += $finished
                $recycleWorkers.RemoveAt(0)
            }
        }

        $reviewed++
        $percent = [int](($reviewed / [math]::Max(1,$totalGroups)) * 100)
        Update-Stage 5 $percent "Reviewing duplicate media group $reviewed of $totalGroups"
    }

    foreach ($previewWorkerKey in @($preloadWorkers.Keys)) {
        try { $null = Wait-DuplicateMediaPreload -Worker $preloadWorkers[$previewWorkerKey] } catch { }
    }
    $preloadWorkers.Clear()
    foreach ($recycleWorker in @($recycleWorkers)) {
        $deleted += Wait-DuplicateMediaRecycleWorker -Worker $recycleWorker
    }
    $recycleWorkers.Clear()
    if ($reviewForm) {
        try { $reviewForm.Close(); $reviewForm.Dispose() } catch { }
        $reviewForm = $null
    }

    if ($script:StageSkipRequested[5]) {
        $summary = "Stage 5 skipped by user. Reviewed $reviewed of $totalGroups groups. Recycled $deleted."
        Set-StageSkipped 5 $summary
        return $true
    }

    $summary = "Complete. Scanned $($allImages.Count) images. Found $totalGroups duplicate group(s). Reviewed $reviewed. Recycled $deleted. Skipped $skipped."
    Write-Host $summary
    Add-Content -LiteralPath $DuplicateMediaLog -Value ""
    Add-Content -LiteralPath $DuplicateMediaLog -Value $summary
    $stage4Groups = New-Object System.Collections.ArrayList
    foreach ($duplicateGroup in $duplicateGroups) {
        $groupFiles = @($duplicateGroup | ForEach-Object { Get-RelativePath $Root $_.FullName })
        if ($groupFiles.Count -gt 1) {
            $groupKey = Get-DuplicateMediaKey -File $duplicateGroup[0]
            $groupDirectory = Get-RelativePath $Root $duplicateGroup[0].Directory.FullName
            [void]$stage4Groups.Add([pscustomobject]@{Key=$groupKey;Directory=$groupDirectory;Files=$groupFiles})
        }
    }
    Write-RccuStageSidecar 5 ([pscustomobject]@{Stage=5;Version=$script:RccuVersion;Root=$Root;Status='Completed';Groups=@($stage4Groups.ToArray());Scanned=$allImages.Count;Reviewed=$reviewed;Recycled=$deleted;Skipped=$skipped})
    Update-Stage 5 100 $summary
    return $true
}

# ============================================================
# STAGE 6 - EMPTY / UNIFORM IMAGE SCAN
# ============================================================

function Invoke-UniformImageReview {

    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 6 - EMPTY / UNIFORM IMAGE SCAN"
    Write-Host "============================================================"

    $previousChoice = Invoke-RccuStagePreviousDecision 6
    if($previousChoice -eq 'YES') {
        $snap=Read-RccuStageSidecar 6; $flaggedItems=New-Object System.Collections.ArrayList
        if($snap -and $null -ne $snap.Items){
            $savedItems=@($snap.Items)
            foreach($it in $savedItems){ try{$fp=Join-Path $Root ([string]$it.RelativePath); if(Test-Path -LiteralPath $fp -PathType Leaf){[void]$flaggedItems.Add([pscustomobject]@{File=Get-Item -LiteralPath $fp -Force;RelativePath=[string]$it.RelativePath;Reason=[string]$it.Reason})}}catch{}}
            Write-Host "Previous Stage 6 results are valid. Saved findings: $($savedItems.Count). Existing findings available for review: $($flaggedItems.Count). Image analysis skipped."
            if($flaggedItems.Count -gt 0){
                if($script:ScanOnlyMode){ Write-Host "[SCAN ONLY] Imported Stage 6 findings are not recycled." }
                elseif($script:AutomaticYesAll){ foreach($item in @($flaggedItems)){ try{ Move-FileToRecycleBin -Path $item.File.FullName }catch{} } }
                else {
                    $reviewResult=Show-DuplicateMediaDialog -Files @($flaggedItems | ForEach-Object { $_.File }) -CurrentMediaDirectory $Root -RelatedFiles @() -MediaContextKey 'Uniform / Empty Image Candidates' -ReviewMode UniformImage -StageNumber 5
                    $selected=@(); if($reviewResult -and $reviewResult.Result -and $reviewResult.Result.Action -eq 'DELETE'){ $selected=@($reviewResult.Result.Files) }
                    foreach($selectedFile in $selected){ $item=@($flaggedItems | Where-Object { $_.File.FullName -eq $selectedFile.FullName }) | Select-Object -First 1; if($null -ne $item){ try{Move-FileToRecycleBin -Path $item.File.FullName}catch{} } }
                }
            }
            Add-Content -LiteralPath $UniformLog -Value "IMPORTED PREVIOUS RESULTS | Saved findings=$($savedItems.Count) | Currently available=$($flaggedItems.Count) | Fresh image analysis skipped."
            Update-Stage 6 100 "Imported previous uniform-image results. $($savedItems.Count) saved finding(s); $($flaggedItems.Count) currently available."; return $true
        }
        Write-Host "Previous Stage 6 report found, but no reusable finding data is available. Running a fresh scan."
    }

    Set-Content -LiteralPath $UniformLog -Value "RCCU Stage 6 - Empty / Uniform Image Scan - $(Get-Date)"
    Add-Content -LiteralPath $UniformLog -Value "Date Scanned: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))"
    Add-Content -LiteralPath $UniformLog -Value "System: $Root"
    Add-Content -LiteralPath $UniformLog -Value "Threshold: $UniformThreshold%"
    Add-Content -LiteralPath $UniformLog -Value "Green: #00FF00"
    Add-Content -LiteralPath $UniformLog -Value "ACTION: User selects flagged images in checklist; only checked files are deleted"
    Add-Content -LiteralPath $UniformLog -Value ""

    $allImages = New-Object System.Collections.ArrayList

    $directories = @(
        Get-ChildItem -LiteralPath $Root -Directory -Recurse -ErrorAction SilentlyContinue |
        Where-Object {
            -not (Test-IsRccuRecoveryPath $_.FullName) -and
            $MediaTagMap.ContainsKey($_.Name.ToLowerInvariant())
        }
    )

    foreach ($dir in $directories) {

        if ($script:StageSkipRequested[6]) {
            Write-Host "Stage 6 skipped by user during directory scan."
            Set-StageSkipped 6 "Stage 6 skipped by user. Image scan was stopped."
            return $true
        }

        $files = @(
            Get-ChildItem -LiteralPath $dir.FullName -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object {
                -not (Test-IsRccuRecoveryPath $_.FullName) -and
                -not (Test-IsRccuXmlNamedFile $_) -and
                ($ImageExtensions -contains $_.Extension.ToLowerInvariant())
            }
        )

        foreach ($file in $files) {
            [void]$allImages.Add($file)
        }
    }

    $allImages = @(
        $allImages |
        Sort-Object FullName -Unique
    )

    $total = $allImages.Count

    if ($total -eq 0) {
        Write-Host "No images found."
        Add-Content -LiteralPath $UniformLog -Value "RESULT: CLEAN"
        Add-Content -LiteralPath $UniformLog -Value "Findings: 0"
        Add-Content -LiteralPath $UniformLog -Value "Images Scanned: 0"
        Update-Stage 6 100 "No recognized media images found. Clean result recorded."
        Write-RccuStageSidecar 6 ([pscustomobject]@{Stage=6;Version=$script:RccuVersion;Created=(Get-Date);Root=$Root;Items=@()})
        return $true
    }

    Write-Host "Images to inspect: $total"
    Write-Host "Image analysis workers: $Stage6Threads"

    $index = 0
    $flagged = 0
    $deleted = 0
    $failed = 0
    $flaggedItems = New-Object System.Collections.ArrayList

    # ============================================================
    # MULTITHREADED IMAGE ANALYSIS
    # ============================================================

    $workerScript = {
        param(
            [string]$ImagePath,
            [int]$UniformThreshold,
            [int]$GreenTolerance
        )

        $bitmap = $null
        $small = $null
        $graphics = $null

        try {

            $bitmap = [System.Drawing.Bitmap]::FromFile($ImagePath)

            $maxDimension = 500

            $width = $bitmap.Width
            $height = $bitmap.Height

            if ($width -gt $maxDimension -or $height -gt $maxDimension) {

                $scale = [math]::Min(
                    $maxDimension / [double]$width,
                    $maxDimension / [double]$height
                )

                $newWidth = [math]::Max(
                    1,
                    [int]($width * $scale)
                )

                $newHeight = [math]::Max(
                    1,
                    [int]($height * $scale)
                )

                $small = New-Object System.Drawing.Bitmap(
                    $newWidth,
                    $newHeight
                )

                $graphics = [System.Drawing.Graphics]::FromImage($small)

                $graphics.DrawImage(
                    $bitmap,
                    0,
                    0,
                    $newWidth,
                    $newHeight
                )

                $scan = $small
            }
            else {
                $scan = $bitmap
            }

            $totalPixels = 0
            $black = 0
            $white = 0
            $green = 0
            $transparent = 0

            for ($y = 0; $y -lt $scan.Height; $y++) {

                for ($x = 0; $x -lt $scan.Width; $x++) {

                    $p = $scan.GetPixel($x,$y)

                    $totalPixels++

                    $a = $p.A
                    $r = $p.R
                    $g = $p.G
                    $b = $p.B

                    if ($a -eq 0) {
                        $transparent++
                        continue
                    }

                    if (
                        $r -le 12 -and
                        $g -le 12 -and
                        $b -le 12
                    ) {
                        $black++
                    }

                    if (
                        $r -ge 243 -and
                        $g -ge 243 -and
                        $b -ge 243
                    ) {
                        $white++
                    }

                    if (
                        [math]::Abs($r - 0) -le $GreenTolerance -and
                        [math]::Abs($g - 255) -le $GreenTolerance -and
                        [math]::Abs($b - 0) -le $GreenTolerance
                    ) {
                        $green++
                    }
                }
            }

            if ($totalPixels -eq 0) {
                return [PSCustomObject]@{
                    Path = $ImagePath
                    Stats = $null
                    Error = $null
                }
            }

            $blackPct = [math]::Round(
                ($black / $totalPixels) * 100,
                1
            )

            $whitePct = [math]::Round(
                ($white / $totalPixels) * 100,
                1
            )

            $greenPct = [math]::Round(
                ($green / $totalPixels) * 100,
                1
            )

            $transparentPct = [math]::Round(
                ($transparent / $totalPixels) * 100,
                1
            )

            $targetPct = [math]::Round(
                (($black + $white + $green) / $totalPixels) * 100,
                1
            )

            $reason = ""

            if ($transparentPct -ge $UniformThreshold) {
                $reason = "TRANSPARENT $transparentPct%"
            }
            elseif ($blackPct -ge $UniformThreshold) {
                $reason = "BLACK $blackPct%"
            }
            elseif ($whitePct -ge $UniformThreshold) {
                $reason = "WHITE $whitePct%"
            }
            elseif ($greenPct -ge $UniformThreshold) {
                $reason = "GREEN #00FF00 $greenPct%"
            }

            return [PSCustomObject]@{
                Path = $ImagePath
                Stats = [PSCustomObject]@{
                    Width = $width
                    Height = $height
                    BlackPct = $blackPct
                    WhitePct = $whitePct
                    GreenPct = $greenPct
                    TransparentPct = $transparentPct
                    TargetPct = $targetPct
                    Reason = $reason
                }
                Error = $null
            }
        }
        catch {

            return [PSCustomObject]@{
                Path = $ImagePath
                Stats = $null
                Error = $_.Exception.Message
            }
        }
        finally {

            if ($graphics) {
                $graphics.Dispose()
            }

            if ($small) {
                $small.Dispose()
            }

            if ($bitmap) {
                $bitmap.Dispose()
            }
        }
    }

    $runspacePool = [runspacefactory]::CreateRunspacePool(
        1,
        $Stage6Threads
    )

    $runspacePool.Open()

    $jobs = New-Object System.Collections.ArrayList
    $nextImage = 0
    $completed = 0
    $stopSubmitting = $false

    try {

        while (
            ($nextImage -lt $total -and -not $stopSubmitting) -or
            $jobs.Count -gt 0
        ) {

            if ($script:StageSkipRequested[6]) {
                $stopSubmitting = $true
            }

            while (
                -not $stopSubmitting -and
                $nextImage -lt $total -and
                $jobs.Count -lt $Stage6Threads
            ) {

                $file = $allImages[$nextImage]

                $powershell = [powershell]::Create()
                $powershell.RunspacePool = $runspacePool

                [void]$powershell.AddScript($workerScript)
                [void]$powershell.AddArgument($file.FullName)
                [void]$powershell.AddArgument($UniformThreshold)
                [void]$powershell.AddArgument($GreenTolerance)

                $asyncResult = $powershell.BeginInvoke()

                [void]$jobs.Add(
                    [PSCustomObject]@{
                        PowerShell = $powershell
                        AsyncResult = $asyncResult
                        File = $file
                    }
                )

                $nextImage++
            }

            $finishedJob = $null

            foreach ($job in @($jobs)) {

                if ($job.AsyncResult.IsCompleted) {
                    $finishedJob = $job
                    break
                }
            }

            if ($null -eq $finishedJob) {

                [System.Windows.Forms.Application]::DoEvents()

                [System.Threading.Thread]::Sleep(10)

                continue
            }

            $result = $null

            try {
                $result = $finishedJob.PowerShell.EndInvoke(
                    $finishedJob.AsyncResult
                )
            }
            catch {
                Write-Host "Image worker failed: $($finishedJob.File.FullName)"
                Write-Host $_.Exception.Message
            }

            $finishedJob.PowerShell.Dispose()

            [void]$jobs.Remove($finishedJob)

            $completed++
            $index = $completed

            $percent = [int](($completed / $total) * 100)

            Update-Stage 6 $percent "Scanning image $completed of $total - $($finishedJob.File.Name)"

            if ($null -eq $result -or $result.Count -eq 0) {
                continue
            }

            $analysis = $result[0]

            if ($null -ne $analysis.Error) {

                Write-Host "Image read failed: $($analysis.Path)"
                Write-Host $analysis.Error

                continue
            }

            $stats = $analysis.Stats

            if ($null -eq $stats) {
                continue
            }

            if ([string]::IsNullOrWhiteSpace($stats.Reason)) {
                continue
            }

            $flagged++

            Write-Host ""
            Write-Host "SUSPICIOUS IMAGE:"
            Write-Host "  File   : $($finishedJob.File.FullName)"
            Write-Host "  Reason : $($stats.Reason)"
            Write-Host "  Action : QUEUED FOR RECYCLE REVIEW"

            [void]$flaggedItems.Add(
                [PSCustomObject]@{
                    File = $finishedJob.File
                    RelativePath = Get-RelativePath $Root $finishedJob.File.FullName
                    Reason = $stats.Reason
                }
            )
            Add-Content -LiteralPath $UniformLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | CANDIDATE | $($stats.Reason) | $($finishedJob.File.FullName)"
        }
    }
    finally {

        foreach ($job in @($jobs)) {

            try {
                $job.PowerShell.Stop()
            }
            catch {
            }

            try {
                $job.PowerShell.Dispose()
            }
            catch {
            }
        }

        $jobs.Clear()

        $runspacePool.Close()
        $runspacePool.Dispose()
    }

    Write-RccuStageSidecar 6 ([pscustomobject]@{Stage=6;Version=$script:RccuVersion;Created=(Get-Date);Root=$Root;Items=@($flaggedItems|ForEach-Object{[pscustomobject]@{RelativePath=$_.RelativePath;Reason=$_.Reason}})})

    if ($flaggedItems.Count -gt 0 -and -not $script:StageSkipRequested[6]) {

        $selectedFiles=@()
        if($script:ScanOnlyMode){ Write-Host "[SCAN ONLY] Stage 6 findings recorded; no recycle review is shown." }
        elseif($script:AutomaticYesAll){ $selectedFiles=@($flaggedItems | ForEach-Object { $_.File }) }
        else {
            $reviewResult=Show-DuplicateMediaDialog -Files @($flaggedItems | ForEach-Object { $_.File }) -CurrentMediaDirectory $Root -RelatedFiles @() -MediaContextKey 'Uniform / Empty Image Candidates' -ReviewMode UniformImage -StageNumber 5
            if($reviewResult -and $reviewResult.Result -and $reviewResult.Result.Action -eq 'DELETE'){ $selectedFiles=@($reviewResult.Result.Files) }
        }
        foreach($selectedFile in $selectedFiles){
            if ($script:StageSkipRequested[6]) { break }
            $item=@($flaggedItems | Where-Object { $_.File.FullName -eq $selectedFile.FullName }) | Select-Object -First 1
            if($null -eq $item){ continue }
            $time = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
            try { Move-FileToRecycleBin -Path $item.File.FullName; $deleted++; Write-Host "Recycled image: $($item.File.FullName)"; Add-Content -LiteralPath $UniformLog -Value "$time | RECYCLED | $($item.Reason) | $($item.File.FullName)" }
            catch { $failed++; Write-Host "FAILED TO DELETE: $($item.File.FullName)"; Write-Host $_.Exception.Message; Add-Content -LiteralPath $UniformLog -Value "$time | FAILED | $($item.Reason) | $($item.File.FullName) | $($_.Exception.Message)" }
        }
        if($selectedFiles.Count -eq 0 -and -not $script:ScanOnlyMode -and -not $script:AutomaticYesAll){ Write-Host "User kept all flagged uniform/empty images."; Add-Content -LiteralPath $UniformLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | SKIPPED FLAGGED IMAGE DELETION | Count=$($flaggedItems.Count)" }
    }

    if ($script:StageSkipRequested[6]) {

        $summary = "Stage 6 skipped by user. Scanned $completed of $total images. Flagged $flagged. Deleted $deleted. Failed $failed."

        Write-Host ""
        Write-Host $summary

        Set-StageSkipped 6 $summary

        return $true
    }

    $summary = "Complete. Scanned $total images. Flagged $flagged. Deleted $deleted. Failed $failed."

    if ($flagged -eq 0 -and $failed -eq 0) {
        Add-Content -LiteralPath $UniformLog -Value "RESULT: CLEAN"
        Add-Content -LiteralPath $UniformLog -Value "Findings: 0"
        Add-Content -LiteralPath $UniformLog -Value "Images Scanned: $total"
    }
    else {
        Add-Content -LiteralPath $UniformLog -Value "RESULT: FINDINGS"
        Add-Content -LiteralPath $UniformLog -Value "Findings: $flagged"
        Add-Content -LiteralPath $UniformLog -Value "Images Scanned: $total"
    }

    Write-Host ""
    Write-Host $summary

    Update-Stage 6 100 $summary

    return $true
}



# ============================================================
# STAGE 4 - MEDIA LOCATION & PLACEMENT NORMALIZATION
# ============================================================

# Physical media directory names are authoritative here.  XML tag names are
# deliberately not used to rename physical folders.  RetroBat/Batocera uses
# physical folders such as images/videos while XML may use image/video tags.
# Extended folders used by the collection are also retained when explicitly
# recognized; unknown folders are never guessed at or deleted.
$RccuCanonicalMediaDirectories = @(
    'images','videos','marquee','thumbnail','fanart','manual',
    'screenshot','bezel','magazine','boxback','wheel','mix',
    'box2d','box2dback','box2dfront','box2dside','box3d','boxtexture','boxspine',
    'cartridges','map','screenmarquee','screenmarqueesmall','screenshottitle','steamgrid',
    'support','supporttexture','skraper','snap','title','cover','back',
    'front','clearlogo','logo','miximage','artwork','art','overlay',
    'texture','shader','wheelcarbon','wheelsteel','screenshotlille'
) | Sort-Object -Unique

# Only these known alternate physical directory names are consolidated.
# Similar-looking names that are not listed remain untouched and are logged.
$RccuMediaDirectoryAliases = @{
    'image'             = 'images'
    'video'             = 'videos'
    'manuals'           = 'manual'
    'thumbnails'        = 'thumbnail'
    'thumb'             = 'thumbnail'
    'snaps'             = 'snap'
    'titles'            = 'title'
    'titleshot'         = 'title'
    'boxart'            = 'box2d'
    'screenshots'       = 'screenshot'
    'covers'            = 'cover'
    'logos'             = 'logo'
    'maps'              = 'map'
    'bezels'            = 'bezel'
    'overlays'          = 'overlay'
    'textures'          = 'texture'
    'shaders'           = 'shader'
    'fanarts'           = 'fanart'
    'screenmarquees'    = 'screenmarquee'
}

# Filename suffixes are a conservative second source of truth.  They can move
# a file out of a known-but-wrong directory, but they never make an unknown
# directory itself legal.
# Single source of truth for filename role suffixes.  The same map drives
# Stage 4 placement, duplicate/context normalization, Stage 11 matching, and
# Stage 12 XML tag discovery.  Keep longer suffixes alongside their shorter
# forms; every consumer sorts by descending length before matching.
$RccuMediaFilenameSuffixMap = @{
    '-screenmarqueesmall' = 'screenmarqueesmall'
    '-screenmarquee'      = 'screenmarquee'
    '-supporttexture'     = 'supporttexture'
    '-box2dback'          = 'box2dback'
    '-box2dfront'         = 'box2dfront'
    '-box2dside'          = 'box2dside'
    '-screenshottitle'    = 'screenshottitle'
    '-screenshotlille'    = 'screenshotlille'
    '-gametexture'        = 'texture'
    '-screen-gametexture' = 'texture'
    '-boxtexture'         = 'boxtexture'
    '-boxspine'           = 'boxspine'
    '-support'            = 'support'
    '-steamgrid'          = 'steamgrid'
    '-clearlogo'          = 'clearlogo'
    '-wheelcarbon'        = 'wheelcarbon'
    '-wheelsteel'         = 'wheelsteel'
    '-screenshot'         = 'screenshot'
    '-titleshot'          = 'title'
    '-thumbnail'          = 'thumbnail'
    '-marquee'            = 'marquee'
    '-marqee'             = 'marquee'
    '-fanart'             = 'fanart'
    '-boxback'            = 'boxback'
    '-boxart'             = 'box2d'
    '-box3d'              = 'box3d'
    '-box2d'              = 'box2d'
    '-magazine'           = 'magazine'
    '-cartridges'         = 'cartridges'
    '-cartridge'          = 'cartridges'
    '-manual'             = 'manual'
    '-bezel'              = 'bezel'
    '-overlay'            = 'overlay'
    '-texture'            = 'texture'
    '-shader'             = 'shader'
    '-skraper'            = 'skraper'
    '-artwork'            = 'artwork'
    '-miximage'           = 'miximage'
    '-wheel'              = 'wheel'
    '-thumb'              = 'thumbnail'
    '-image'              = 'images'
    '-video'              = 'videos'
    '-logo'               = 'logo'
    '-snap'               = 'snap'
    '-title'              = 'title'
    '-cover'              = 'cover'
    '-front'              = 'front'
    '-back'               = 'back'
    '-art'                = 'art'
    '-mix'                = 'mix'
    '-map'                = 'map'
}

function Get-RccuCanonicalMediaDirectory {
    param([string]$DirectoryName)
    if ([string]::IsNullOrWhiteSpace($DirectoryName)) { return $null }
    $key = $DirectoryName.Trim().ToLowerInvariant()
    if ($RccuCanonicalMediaDirectories -contains $key) { return $key }
    if ($RccuMediaDirectoryAliases.ContainsKey($key)) { return $RccuMediaDirectoryAliases[$key] }
    return $null
}

function Get-RccuMediaFilenameSuffix {
    param([string]$FileName)
    if ([string]::IsNullOrWhiteSpace($FileName)) { return $null }
    try { $stem = [System.IO.Path]::GetFileNameWithoutExtension($FileName) }
    catch { return $null }
    foreach ($suffix in ($RccuMediaFilenameSuffixMap.Keys | Sort-Object Length -Descending)) {
        if ($stem.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase)) {
            return [string]$suffix
        }
    }
    # Some existing collections omit the hyphen for these two roles.  Only
    # accept that form when the title ends in ')' to avoid stripping real title
    # words such as "Video" or "Manual".
    if ($stem -match '(?i)\)video$') { return 'video' }
    if ($stem -match '(?i)\)manual$') { return 'manual' }
    return $null
}

function Get-RccuMediaDestinationFromFilename {
    param([string]$FileName)
    $suffix = Get-RccuMediaFilenameSuffix $FileName
    if ([string]::IsNullOrWhiteSpace($suffix)) { return $null }
    if ($RccuMediaFilenameSuffixMap.ContainsKey($suffix)) { return $RccuMediaFilenameSuffixMap[$suffix] }
    if ($suffix -ieq 'video') { return 'videos' }
    if ($suffix -ieq 'manual') { return 'manual' }
    return $null
}

function Get-RccuStage4XmlMediaMap {
    <#
        Build an exact physical-file -> canonical-media-directory map from the
        selected system's REAL gamelist.xml.

        XML is authoritative for media that is attached to a ROM.  Filename
        suffixes are only a fallback for files that are not explicitly
        referenced by XML.  Unknown/unclassified files are deliberately not
        returned by this function; Stage 4 leaves those files alone.
    #>
    param(
        [Parameter(Mandatory=$true)][string]$XmlPath,
        [Parameter(Mandatory=$true)][string]$SystemRoot
    )

    $map = @{}
    $conflicts = New-Object System.Collections.ArrayList

    if (-not (Test-Path -LiteralPath $XmlPath -PathType Leaf)) {
        return [PSCustomObject]@{ Map=$map; Conflicts=@($conflicts) }
    }

    try {
        $xml = Load-XmlSafe $XmlPath
    }
    catch {
        return [PSCustomObject]@{ Map=$map; Conflicts=@("Could not load XML for Stage 4 media mapping: $XmlPath :: $($_.Exception.Message)") }
    }

    if ($null -eq $xml) {
        return [PSCustomObject]@{ Map=$map; Conflicts=@("Could not load XML for Stage 4 media mapping: $XmlPath") }
    }

    foreach ($game in @(Get-XmlGameNodes $xml)) {
        foreach ($child in @($game.ChildNodes)) {
            if ($child.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }

            $tag = ([string]$child.LocalName).Trim().ToLowerInvariant()
            if ($tag -eq 'path' -or $tag -eq 'name') { continue }

            $destinationName = Get-RccuCanonicalMediaDirectory $tag
            if ($null -eq $destinationName) { continue }
            if (-not ($RccuCanonicalMediaDirectories -contains $destinationName)) { continue }

            $xmlValue = ([string]$child.InnerText).Trim()
            if ([string]::IsNullOrWhiteSpace($xmlValue)) { continue }
            if (-not ($xmlValue.StartsWith('./') -or $xmlValue.StartsWith('.\') -or $xmlValue.Contains('/') -or $xmlValue.Contains('\'))) { continue }

            try {
                $value = $xmlValue -replace '/', '\'
                $value = $value -replace '^[.][\\]', ''
                if ([System.IO.Path]::IsPathRooted($value)) {
                    $full = [System.IO.Path]::GetFullPath($value)
                }
                else {
                    $full = [System.IO.Path]::GetFullPath((Join-Path $SystemRoot $value))
                }
                $key = $full.TrimEnd('\').ToLowerInvariant()
            }
            catch {
                continue
            }

            if (-not $map.ContainsKey($key)) {
                $map[$key] = $destinationName
            }
            elseif ($map[$key] -ne $destinationName) {
                [void]$conflicts.Add("XML MEDIA TYPE CONFLICT - LEFT IN PLACE: $full :: $($map[$key]) vs $destinationName")
                $map.Remove($key)
                $map["__CONFLICT__$key"] = $true
            }
        }
    }

    return [PSCustomObject]@{ Map=$map; Conflicts=@($conflicts) }
}

function Get-RccuAvailableMediaDestination {
    param(
        [Parameter(Mandatory=$true)][string]$DestinationDirectory,
        [Parameter(Mandatory=$true)][string]$FileName,
        [string]$SourcePath
    )

    $candidate = Join-Path $DestinationDirectory $FileName

    # If this file is already in the correct location, its own existing path is
    # not a collision.  Return the original path unchanged; never append a zero.
    if (-not [string]::IsNullOrWhiteSpace($SourcePath)) {
        try {
            if ([System.IO.Path]::GetFullPath($candidate).TrimEnd('\') -ieq [System.IO.Path]::GetFullPath($SourcePath).TrimEnd('\')) {
                return [PSCustomObject]@{ Path=$candidate; Renamed=$false; Collision=$false }
            }
        } catch { }
    }

    if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
        return [PSCustomObject]@{ Path=$candidate; Renamed=$false; Collision=$false }
    }

    # Preserve both files without overwriting. A conventional numbered suffix
    # keeps the original stem so Stage 5 can group the copies for human review.
    $stem = [System.IO.Path]::GetFileNameWithoutExtension($FileName)
    $ext  = [System.IO.Path]::GetExtension($FileName)
    $n = 2
    do {
        $renamedName = "$stem ($n)$ext"
        $candidate = Join-Path $DestinationDirectory $renamedName
        $n++
    } while (Test-Path -LiteralPath $candidate)
    return [PSCustomObject]@{ Path=$candidate; Renamed=$true; Collision=$false }
}

function Invoke-MediaLocationReview {
    $script:Stage3ScanOnlyProposedMoves = 0
    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 4 - MEDIA LOCATION & PLACEMENT NORMALIZATION"
    Write-Host "============================================================"

    $previousChoice = Invoke-RccuStagePreviousDecision 4
    if($previousChoice -eq 'YES') {
        $snap3 = Read-RccuStageSidecar 4
        if ($null -ne $snap3) {
            $replayed=0; $failed=0; $alreadyApplied=0
            foreach($move in @($snap3.Moves)) {
                $src=[string]$move.OldPath; $dst=[string]$move.NewPath
                if ([string]::IsNullOrWhiteSpace($src) -or [string]::IsNullOrWhiteSpace($dst)) { continue }
                try {
                    $src=[System.IO.Path]::GetFullPath($src); $dst=[System.IO.Path]::GetFullPath($dst)
                    if (-not $src.StartsWith(([System.IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'),[System.StringComparison]::OrdinalIgnoreCase) -or -not $dst.StartsWith(([System.IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'),[System.StringComparison]::OrdinalIgnoreCase)) { continue }
                    if(Test-Path -LiteralPath $dst -PathType Leaf) { $alreadyApplied++; continue }
                    if(Test-Path -LiteralPath $src -PathType Leaf) {
                        $dd=Split-Path -LiteralPath $dst -Parent; if($dd -and -not(Test-Path -LiteralPath $dd -PathType Container)){New-Item -ItemType Directory -Path $dd -Force|Out-Null}
                        Move-Item -LiteralPath $src -Destination $dst -ErrorAction Stop; Register-Stage4MediaMove -OldPath $src -NewPath $dst; $replayed++
                    }
                } catch {$failed++}
            }
            Add-Content -LiteralPath $MediaLocationLog -Value "`r`nIMPORT SUMMARY: replayed=$replayed; already present=$alreadyApplied; failed=$failed; source missing moves skipped."
            Write-Host "Imported Stage 4 move results: replayed=$replayed, already present=$alreadyApplied, failed=$failed. Fresh media placement enumeration skipped."
            Update-Stage 4 100 "Imported previous media placement results. Replayed $replayed move(s); $failed failed."
            return ($failed -eq 0)
        }
        Write-Host 'Stage 4 sidecar is not valid for this root/version schema; running a fresh placement scan.'
    }

    $mediaRoot = Join-Path $Root 'media'
    $lines = New-Object System.Collections.ArrayList
    $illegalLines = New-Object System.Collections.ArrayList

    $lines.Add("RCCU Stage 4 - Media Location & Placement Normalization - $(Get-Date)")
    $lines.Add("Date Scanned: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))")
    $lines.Add("System root: $Root")
    $lines.Add("Media root: $mediaRoot")
    $lines.Add("Scope: CURRENT SELECTED SYSTEM ONLY")
    $lines.Add("Unrecognized files: LEFT IN PLACE WITHOUT WARNING OR ERROR")
    $lines.Add("RCCU_RecycleBin: EXCLUDED")
    $lines.Add("Filesystem traversal: SINGLE .NET DIRECTORY INVENTORY")
    $lines.Add("")

    if (-not (Test-Path -LiteralPath $mediaRoot -PathType Container)) {
        if ($script:ScanOnlyMode) {
            $lines.Add("SCAN ONLY: media wrapper does not exist; no media directory was created.")
        } else {
            try {
                New-Item -ItemType Directory -Path $mediaRoot -Force -ErrorAction Stop | Out-Null
            }
            catch {
                $lines.Add("STATUS: ERROR")
                $lines.Add("Could not create media directory: $mediaRoot")
                $lines.Add("ERROR: $($_.Exception.Message)")
                [System.IO.File]::WriteAllLines($MediaLocationLog, [string[]]@($lines))
                [System.IO.File]::WriteAllLines($IllegalMediaDirectoryLog, [string[]]@(
                    "RCCU Stage 4 - Illegal Media Directory Structures - $(Get-Date)",
                    "System root: $Root",
                    "",
                    "ERROR: Could not create media directory: $mediaRoot",
                    "ERROR: $($_.Exception.Message)"
                ))
                Update-Stage 4 100 "Stage 4 failed because the media directory could not be created."
                return $false
            }
        }
    }

    # Build the canonical physical structure.  images/videos are intentionally
    # plural because those are the physical RetroBat/Batocera media folders;
    # XML's <image>/<video> tag names are not used as folder names.
    $createdDirs = New-Object System.Collections.ArrayList
    foreach ($canonical in $RccuCanonicalMediaDirectories) {
        if ($script:StopRequested -or $script:StageSkipRequested[4]) { break }
        $dir = Join-Path $mediaRoot $canonical
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) {
            if ($script:ScanOnlyMode) {
                continue
            }
            try {
                New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop | Out-Null
                [void]$createdDirs.Add($dir)
            }
            catch {
                $lines.Add("UNRESOLVED DIRECTORY CREATION: $dir :: $($_.Exception.Message)")
                $illegalLines.Add("UNRESOLVED DIRECTORY CREATION: $dir :: $($_.Exception.Message)")
            }
        }
    }

    # One filesystem walk.  The previous implementation used Get-ChildItem
    # recursively and then queried every discovered directory again.  Apart
    # from being very expensive on removable media, that pattern could hit a
    # PowerShell parameter-set failure.  This inventory uses .NET directly and
    # records every directory/file while it is already in memory.
    $directories = New-Object System.Collections.ArrayList
    $files = New-Object System.Collections.ArrayList
    $unreadableDirs = New-Object System.Collections.ArrayList
    $stack = New-Object System.Collections.ArrayList
    $inventoryRoots = New-Object System.Collections.ArrayList
    if (Test-Path -LiteralPath $mediaRoot -PathType Container) { [void]$inventoryRoots.Add((Get-Item -LiteralPath $mediaRoot -ErrorAction Stop)) }
    foreach ($canonical in $RccuCanonicalMediaDirectories) {
        $directMedia = Join-Path $Root $canonical
        if (Test-Path -LiteralPath $directMedia -PathType Container) { [void]$inventoryRoots.Add((Get-Item -LiteralPath $directMedia -ErrorAction Stop)) }
    }
    # Alias folders at the selected system root must be inventoried too; otherwise
    # they can be silently missed when the collection does not use a media wrapper.
    foreach ($aliasName in @($RccuMediaDirectoryAliases.Keys)) {
        $directAlias = Join-Path $Root $aliasName
        if (Test-Path -LiteralPath $directAlias -PathType Container) { [void]$inventoryRoots.Add((Get-Item -LiteralPath $directAlias -ErrorAction Stop)) }
    }
    foreach ($inventoryRoot in @($inventoryRoots | Sort-Object FullName -Unique)) { [void]$stack.Add($inventoryRoot) }
    $inventoryDirectories = 0
    $inventoryFiles = 0
    $lastUiPump = [Environment]::TickCount

    while ($stack.Count -gt 0) {
        if ($script:StopRequested -or $script:StageSkipRequested[4]) { break }

        $dir = $stack[$stack.Count - 1]
        $stack.RemoveAt($stack.Count - 1)
        if ($null -eq $dir) { continue }
        if (Test-IsRccuRecoveryPath $dir.FullName) { continue }

        [void]$directories.Add($dir)
        $inventoryDirectories++

        # Keep the WinForms window responsive without repainting on every item.
        if (([Environment]::TickCount - $lastUiPump) -ge 150) {
            [System.Windows.Forms.Application]::DoEvents()
            $lastUiPump = [Environment]::TickCount
        }

        try {
            foreach ($file in $dir.EnumerateFiles()) {
                if (Test-IsRccuRecoveryPath $file.FullName) { continue }
                if (Test-IsRccuXmlNamedFile $file) { continue }
                if ($file.Extension -ieq '.m3u') { continue }
                [void]$files.Add($file)
                $inventoryFiles++
                if (([Environment]::TickCount - $lastUiPump) -ge 150) {
                    [System.Windows.Forms.Application]::DoEvents()
                    $lastUiPump = [Environment]::TickCount
                }
            }
        }
        catch {
            [void]$unreadableDirs.Add($dir.FullName)
            $lines.Add("UNREADABLE DIRECTORY - LEFT IN PLACE: $($dir.FullName) :: $($_.Exception.Message)")
            $illegalLines.Add("UNREADABLE DIRECTORY: $($dir.FullName) :: $($_.Exception.Message)")
        }

        try {
            foreach ($child in $dir.EnumerateDirectories()) {
                if (Test-IsRccuRecoveryPath $child.FullName) { continue }
                # Do not recurse into junctions/reparse points.  RCCU must never
                # escape the selected system's media tree through a link.
                if (($child.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                    $lines.Add("REPARSE-POINT DIRECTORY - LEFT IN PLACE: $($child.FullName)")
                    $illegalLines.Add("REPARSE-POINT DIRECTORY: $($child.FullName)")
                    continue
                }
                [void]$stack.Add($child)
                if (([Environment]::TickCount - $lastUiPump) -ge 150) {
                    [System.Windows.Forms.Application]::DoEvents()
                    $lastUiPump = [Environment]::TickCount
                }
            }
        }
        catch {
            [void]$unreadableDirs.Add($dir.FullName)
            $lines.Add("UNREADABLE SUBDIRECTORY LIST - LEFT IN PLACE: $($dir.FullName) :: $($_.Exception.Message)")
            $illegalLines.Add("UNREADABLE SUBDIRECTORY LIST: $($dir.FullName) :: $($_.Exception.Message)")
        }
    }

    # Build the XML authority map from the REAL gamelist.xml before moving
    # anything.  Stage 4 runs before gamelist_rccu.xml is created, so the real
    # XML is read-only here and the exact physical moves are tracked for the
    # later TEST XML update.
    $stage4XmlMediaInfo = Get-RccuStage4XmlMediaMap -XmlPath (Join-Path $Root 'gamelist.xml') -SystemRoot $Root
    $stage4XmlMediaMap = $stage4XmlMediaInfo.Map
    $stage4XmlConflicts = @($stage4XmlMediaInfo.Conflicts)
    foreach ($conflict in $stage4XmlConflicts) {
        $lines.Add($conflict)
    }

    $moved = 0
    $collisionRenames = 0
    $moveFailures = 0
    $removedEmptyDirs = 0
    $unknownDirs = New-Object System.Collections.ArrayList
    $review = New-Object System.Collections.ArrayList

    # Snapshot the initial physical inventory.  Newly created canonical
    # directories are not re-scanned; they are already known to be empty.
    $moveProcessed = 0
    foreach ($file in @($files)) {
        if ($script:StopRequested -or $script:StageSkipRequested[4]) { break }
        $moveProcessed++
        if (($moveProcessed % 50) -eq 0 -or ([Environment]::TickCount - $lastUiPump) -ge 150) {
            [System.Windows.Forms.Application]::DoEvents()
            $lastUiPump = [Environment]::TickCount
            $pct = [int](($moveProcessed / [double][math]::Max(1,$files.Count)) * 100)
            Update-Stage 4 $pct "Normalizing media placement: $moveProcessed of $($files.Count) files"
        }

        $parentName = $file.Directory.Name
        $currentCanonical = Get-RccuCanonicalMediaDirectory $parentName
        $suffixDestination = Get-RccuMediaDestinationFromFilename $file.Name
        $destinationName = $null
        $destinationSubdirectory = $null
        $rootLevelMediaCanonical = $null
        $rootPrefix = $Root.TrimEnd('\') + '\'
        if ($file.FullName.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            $rootRelativePath = $file.FullName.Substring($rootPrefix.Length)
            $rootParts = $rootRelativePath -split '[\\/]'
            if ($rootParts.Count -ge 2 -and $rootParts[0] -ine 'media') {
                $rootLevelMediaCanonical = Get-RccuCanonicalMediaDirectory $rootParts[0]
                if ($null -ne $rootLevelMediaCanonical) {
                    # Root-level known media trees are consolidated beneath media;
                    # preserve their nested subdirectory structure where present.
                    if ($rootParts.Count -gt 2) {
                        $destinationSubdirectory = [string]::Join('\', @($rootParts | Select-Object -Skip 1 -First ($rootParts.Count - 2)))
                    }
                }
            }
        }
        $fileKey = $null

        try {
            $fileKey = $file.FullName.TrimEnd('\').ToLowerInvariant()
        }
        catch {
            $fileKey = $null
        }

        # XML is authoritative for media attached to a ROM.  This deliberately
        # happens before filename suffix detection so ordinary names such as
        # Game.png, Game.jpg, Game.mp4, etc. are correctly classified when XML
        # declares them as image/video/fanart/screenshot/etc.
        if ($null -ne $fileKey -and $stage4XmlMediaMap.ContainsKey($fileKey)) {
            $destinationName = $stage4XmlMediaMap[$fileKey]
        }
        elseif ($null -ne $fileKey -and $stage4XmlMediaMap.ContainsKey("__CONFLICT__$fileKey")) {
            # The same physical file is referenced by multiple XML media tags
            # that require different destinations.  Never guess.
            continue
        }
        elseif ($null -ne $suffixDestination -and ($RccuCanonicalMediaDirectories -contains $suffixDestination)) {
            # Filename suffixes remain a useful fallback for unreferenced media.
            $destinationName = $suffixDestination
        }
        elseif ($null -ne $rootLevelMediaCanonical -and ($RccuCanonicalMediaDirectories -contains $rootLevelMediaCanonical)) {
            # Anything inside a recognized media directory directly under the
            # system root belongs under <system>\media\<canonical>. Preserve
            # subfolders and let the collision handler keep every file.
            $destinationName = $rootLevelMediaCanonical
        }
        elseif ($null -ne $currentCanonical -and ($RccuCanonicalMediaDirectories -contains $currentCanonical)) {
            # If the physical directory is already recognized, leave the file
            # alone unless XML or a filename suffix identified a more specific
            # destination.  This is intentionally silent for ordinary files.
            if ($parentName.Trim().ToLowerInvariant() -eq $currentCanonical) {
                continue
            }
            $destinationName = $currentCanonical
        }
        else {
            # Unrecognized/unattached files are intentionally silent here.
            # Later media-audit logic decides whether truly orphaned media can
            # be recycled.  Stage 4 must not label ordinary unknown files as
            # errors or review items.
            continue
        }

        $destinationDir = Join-Path $mediaRoot $destinationName
        if (-not [string]::IsNullOrWhiteSpace($destinationSubdirectory) -and $null -ne $rootLevelMediaCanonical) {
            $destinationDir = Join-Path $destinationDir $destinationSubdirectory
        }
        if (-not (Test-Path -LiteralPath $destinationDir -PathType Container)) {
            try {
                New-Item -ItemType Directory -Path $destinationDir -Force -ErrorAction Stop | Out-Null
            }
            catch {
                $moveFailures++
                $entry = "MOVE FAILED - DESTINATION UNAVAILABLE: $($file.FullName) -> $destinationDir :: $($_.Exception.Message)"
                [void]$review.Add($entry)
                continue
            }
        }

        $destinationInfo = Get-RccuAvailableMediaDestination -DestinationDirectory $destinationDir -FileName $file.Name -SourcePath $file.FullName
        $destination = $destinationInfo.Path
        if ($destinationInfo.Renamed) {
            $collisionRenames++
            $lines.Add("DUPLICATE NAME PRESERVED FOR STAGE 5 REVIEW: $($file.FullName) -> $destination")
        }
        if ($destinationInfo.Collision -or [string]::IsNullOrWhiteSpace([string]$destination)) {
            $entry = "DESTINATION NAME COLLISION - ORIGINAL FILENAME PRESERVED; LEFT IN PLACE: $($file.FullName) -> $destinationDir\$($file.Name)"
            [void]$review.Add($entry)
            $lines.Add($entry)
            $moveFailures++
            continue
        }
        $samePath = $file.FullName.TrimEnd('\') -ieq $destination.TrimEnd('\')
        if ($samePath) { continue }

        try {
            if ($script:ScanOnlyMode) {
                $lines.Add("WOULD MOVE: $($file.FullName) -> $destination")
                $script:Stage3ScanOnlyProposedMoves++
                continue
            }
            # Give WinForms a chance to repaint immediately before and after each
            # filesystem operation. Move-Item itself can block on removable media,
            # so this also prevents the UI from looking frozen between progress ticks.
            [System.Windows.Forms.Application]::DoEvents()
            Move-Item -LiteralPath $file.FullName -Destination $destination -ErrorAction Stop
            Register-Stage4MediaMove -OldPath $file.FullName -NewPath $destination
            $moved++
            $lines.Add("MOVED: $($file.FullName) -> $destination")
            [System.Windows.Forms.Application]::DoEvents()
        }
        catch {
            $moveFailures++
            $entry = "MOVE FAILED - LEFT IN PLACE: $($file.FullName) -> $destination :: $($_.Exception.Message)"
            [void]$review.Add($entry)
            $illegalLines.Add($entry)
        }
    }

    # Reuse the directory inventory.  Do not call Get-ChildItem separately for
    # every directory.  Process deepest paths first so an alias directory can
    # be removed after its files have been moved.
    $directorySnapshot = @($directories | Sort-Object @{Expression={ $_.FullName.Length };Descending=$true})

    $directoryProcessed = 0
    foreach ($dir in $directorySnapshot) {
        if ($script:StopRequested -or $script:StageSkipRequested[4]) { break }
        $directoryProcessed++
        if (($directoryProcessed % 50) -eq 0 -or ([Environment]::TickCount - $lastUiPump) -ge 150) {
            [System.Windows.Forms.Application]::DoEvents()
            $lastUiPump = [Environment]::TickCount
        }
        if ($dir.FullName.TrimEnd('\') -ieq $mediaRoot.TrimEnd('\')) { continue }
        if (Test-IsRccuRecoveryPath $dir.FullName) { continue }

        $name = $dir.Name.ToLowerInvariant()
        $canonical = Get-RccuCanonicalMediaDirectory $name
        $isCanonical = ($RccuCanonicalMediaDirectories -contains $name)

        # Consolidate the known title/thumbnail aliases into their canonical
        # sibling folders. Never overwrite a same-named file: log the collision
        # and leave that source file where it is for manual review.
        if ($null -ne $canonical -and $canonical -ne $name) {
            $targetDir = Join-Path $dir.Parent.FullName $canonical
            if (-not (Test-Path -LiteralPath $targetDir -PathType Container)) {
                if ($script:ScanOnlyMode) {
                    $lines.Add("WOULD CREATE ALIAS DESTINATION: $targetDir")
                } else {
                    try { New-Item -ItemType Directory -Path $targetDir -Force -ErrorAction Stop | Out-Null }
                    catch {
                        $entry = "ALIAS DESTINATION COULD NOT BE CREATED - LEFT IN PLACE: $($dir.FullName) -> $targetDir :: $($_.Exception.Message)"
                        [void]$review.Add($entry); $illegalLines.Add($entry)
                        continue
                    }
                }
            }
            try {
                foreach ($aliasFile in @($dir.EnumerateFiles())) {
                    $targetFile = Join-Path $targetDir $aliasFile.Name
                    if (Test-Path -LiteralPath $targetFile -PathType Leaf) {
                        $stem = [System.IO.Path]::GetFileNameWithoutExtension($aliasFile.Name)
                        $ext = [System.IO.Path]::GetExtension($aliasFile.Name)
                        $n = 2
                        do {
                            $targetFile = Join-Path $targetDir ("$stem ($n)$ext")
                            $n++
                        } while (Test-Path -LiteralPath $targetFile)
                        $collisionRenames++
                        $lines.Add("ALIAS COLLISION RENAMED FOR STAGE 5 DUPLICATE REVIEW: $($aliasFile.FullName) -> $targetFile")
                    }
                    if ($script:ScanOnlyMode) {
                        $lines.Add("WOULD MOVE ALIAS FILE: $($aliasFile.FullName) -> $targetFile")
                    } else {
                        try {
                            Move-Item -LiteralPath $aliasFile.FullName -Destination $targetFile -ErrorAction Stop
                            Register-Stage4MediaMove -OldPath $aliasFile.FullName -NewPath $targetFile
                            $moved++
                            $lines.Add("MOVED ALIAS FILE: $($aliasFile.FullName) -> $targetFile")
                        } catch {
                            $entry = "ALIAS FILE MOVE FAILED - LEFT IN PLACE: $($aliasFile.FullName) -> $targetFile :: $($_.Exception.Message)"
                            [void]$review.Add($entry); $illegalLines.Add($entry)
                        }
                    }
                }
            } catch {
                $entry = "ALIAS DIRECTORY COULD NOT BE ENUMERATED - LEFT IN PLACE: $($dir.FullName) :: $($_.Exception.Message)"
                [void]$review.Add($entry); $illegalLines.Add($entry)
            }
        }

        # Canonical media directories are normally preserved when populated,
        # but an empty one is pure directory chaff.  It is safe to remove only
        # after the entire Stage 4 placement pass has completed.

        # Check current contents only once.  This is intentionally non-recursive:
        # child directories are handled separately by the deepest-first pass.
        $hasFiles = $false
        $hasDirs = $false
        try {
            foreach ($probeFile in $dir.EnumerateFiles()) {
                $hasFiles = $true
                break
            }
        }
        catch {
            $hasFiles = $true
        }
        try {
            foreach ($probeDir in $dir.EnumerateDirectories()) {
                $hasDirs = $true
                break
            }
        }
        catch {
            $hasDirs = $true
        }

        if (-not $hasFiles -and -not $hasDirs) {
            try {
                if ($script:ScanOnlyMode) {
                    $removedEmptyDirs++
                    $lines.Add("WOULD RECYCLE EMPTY DIRECTORY: $($dir.FullName)")
                }
                else {
                    Move-DirectoryToRecycleBin -Path $dir.FullName
                    $removedEmptyDirs++
                    $lines.Add("RECYCLED EMPTY DIRECTORY: $($dir.FullName)")
                }
            }
            catch {
                $entry = "EMPTY DIRECTORY COULD NOT BE REMOVED: $($dir.FullName) :: $($_.Exception.Message)"
                [void]$review.Add($entry)
                $illegalLines.Add($entry)
            }
            continue
        }

        if ($null -ne $canonical) {
            $entry = "NON-EMPTY ALIAS DIRECTORY REQUIRES REVIEW: $($dir.FullName) -> $canonical"
            [void]$review.Add($entry)
            $illegalLines.Add($entry)
        }
        else {
            [void]$unknownDirs.Add($dir.FullName)
            $entry = "UNKNOWN NON-EMPTY DIRECTORY - LEFT IN PLACE: $($dir.FullName)"
            [void]$review.Add($entry)
            $illegalLines.Add($entry)
        }
    }

    $lines.Add("")
    $lines.Add("============================================================")
    $lines.Add("MEDIA NORMALIZATION RESULTS")
    $lines.Add("============================================================")
    $lines.Add("Canonical directories created: $($createdDirs.Count)")
    $lines.Add("Directories inventoried: $($directories.Count)")
    $lines.Add("Files scanned: $($files.Count)")
    $lines.Add("Files moved: $moved")
    $lines.Add("XML-referenced media files recognized: $($stage4XmlMediaMap.Count)")
    $lines.Add("XML media move mappings recorded: $($script:Stage4MediaMoveRecords.Count)")
    $lines.Add("Duplicate filename collisions preserved with numbered names for Stage 5 review: $collisionRenames")
    $lines.Add("Move failures: $moveFailures")
    # Unrecognized files are intentionally silent and are not counted as errors.
    $lines.Add("Empty media directories removed/recycled: $removedEmptyDirs")
    $lines.Add("Unknown/non-empty directories requiring review: $($unknownDirs.Count)")
    $lines.Add("Unreadable directories: $($unreadableDirs.Count)")
    $lines.Add("")

    if ($createdDirs.Count -gt 0) {
        $lines.Add("CREATED CANONICAL DIRECTORIES")
        foreach ($dir in $createdDirs) { $lines.Add("  $dir") }
        $lines.Add("")
    }

    if ($review.Count -eq 0 -and $unreadableDirs.Count -eq 0) {
        $lines.Add("NO UNRESOLVED MEDIA DIRECTORY OR PLACEMENT ITEMS.")
    }
    else {
        $lines.Add("UNRESOLVED / REVIEW ITEMS - RCCU LEFT THESE IN PLACE")
        foreach ($entry in $review) { $lines.Add("  $entry") }
        foreach ($dir in $unreadableDirs) { $lines.Add("  UNREADABLE DIRECTORY: $dir") }
    }

    [System.IO.File]::WriteAllLines($MediaLocationLog, [string[]]@($lines))

    $illegalLines.Insert(0, "")
    $illegalLines.Insert(0, "System root: $Root")
    $illegalLines.Insert(0, "RCCU Stage 4 - Illegal Media Directory Structures - $(Get-Date)")
    if ($illegalLines.Count -eq 3) {
        $illegalLines.Add("NO UNRESOLVED ILLEGAL/NON-CANONICAL MEDIA DIRECTORIES.")
    }
    [System.IO.File]::WriteAllLines($IllegalMediaDirectoryLog, [string[]]@($illegalLines))

    if ($script:StageSkipRequested[4]) {
        Set-StageSkipped 4 "Stage 4 skipped by user. Partial normalization report saved to 000-Stage_4_Media_Location.txt."
        return $true
    }
    if ($script:StopRequested) {
        Set-StageSkipped 4 "Stage 4 stopped by user. Partial normalization report saved to 000-Stage_4_Media_Location.txt."
        return $true
    }

    Write-RccuStageSidecar 4 ([pscustomobject]@{Stage=4;Version=$script:RccuVersion;Root=$Root;Status='Completed';Moves=@($script:Stage4MediaMoveRecords.ToArray());FilesScanned=$files.Count;FilesMoved=$moved;ReviewItems=$review.Count;MoveFailures=$moveFailures})
    $summary = "Complete. Sorted $moved file(s), removed/recycled $removedEmptyDirs empty media director$(if($removedEmptyDirs -eq 1){'y'}else{'ies'}). Duplicate filename collisions preserved with numbered names for Stage 5 review: $collisionRenames. Unresolved directory/review items: $($review.Count)."
    Write-Host $summary
    Update-Stage 4 100 $summary
    return $true
}

# BLACK-BAR DETECTION / CROP REVIEW
# ============================================================

function Test-DarkBorderRow {
    param(
        [System.Drawing.Bitmap]$Bitmap,
        [int]$Y,
        [int]$DarkThreshold,
        [double]$RequiredPercent
    )

    $dark = 0
    for ($x = 0; $x -lt $Bitmap.Width; $x++) {
        $p = $Bitmap.GetPixel($x,$Y)
        if ($p.R -le $DarkThreshold -and $p.G -le $DarkThreshold -and $p.B -le $DarkThreshold) {
            $dark++
        }
    }
    return (($dark / [double]$Bitmap.Width) * 100.0 -ge $RequiredPercent)
}

function Test-DarkBorderColumn {
    param(
        [System.Drawing.Bitmap]$Bitmap,
        [int]$X,
        [int]$DarkThreshold,
        [double]$RequiredPercent
    )

    $dark = 0
    for ($y = 0; $y -lt $Bitmap.Height; $y++) {
        $p = $Bitmap.GetPixel($X,$y)
        if ($p.R -le $DarkThreshold -and $p.G -le $DarkThreshold -and $p.B -le $DarkThreshold) {
            $dark++
        }
    }
    return (($dark / [double]$Bitmap.Height) * 100.0 -ge $RequiredPercent)
}

function Get-BlackBarCrop {
    param(
        [Parameter(Mandatory=$true)][string]$Path
    )

    $result = [pscustomobject]@{
        IsCandidate = $false
        Left = 0
        Top = 0
        Right = 0
        Bottom = 0
        Width = 0
        Height = 0
        OriginalWidth = 0
        OriginalHeight = 0
        Reason = ""
    }

    $bitmap = $null
    try {
        $source = [System.Drawing.Image]::FromFile($Path)
        try {
            $bitmap = New-Object System.Drawing.Bitmap($source)
        }
        finally {
            $source.Dispose()
        }

        $result.OriginalWidth = $bitmap.Width
        $result.OriginalHeight = $bitmap.Height

        if ($bitmap.Width -lt 80 -or $bitmap.Height -lt 80) {
            return $result
        }

        # Very conservative: a border row/column must be at least 98% near-black.
        # This avoids treating ordinary dark artwork as a black bar.
        # A candidate also requires black bars on two opposing sides.
        $darkThreshold = 18
        $requiredPercent = 98.0
        $minimumBar = 40
        $maxScanX = [int][math]::Floor($bitmap.Width * 0.25)
        $maxScanY = [int][math]::Floor($bitmap.Height * 0.25)

        $left = 0
        while ($left -lt $maxScanX -and (Test-DarkBorderColumn $bitmap $left $darkThreshold $requiredPercent)) {
            $left++
        }

        $right = 0
        while ($right -lt $maxScanX -and (Test-DarkBorderColumn $bitmap ($bitmap.Width - 1 - $right) $darkThreshold $requiredPercent)) {
            $right++
        }

        $top = 0
        while ($top -lt $maxScanY -and (Test-DarkBorderRow $bitmap $top $darkThreshold $requiredPercent)) {
            $top++
        }

        $bottom = 0
        while ($bottom -lt $maxScanY -and (Test-DarkBorderRow $bitmap ($bitmap.Height - 1 - $bottom) $darkThreshold $requiredPercent)) {
            $bottom++
        }

        if ($left -lt $minimumBar) { $left = 0 }
        if ($right -lt $minimumBar) { $right = 0 }
        if ($top -lt $minimumBar) { $top = 0 }
        if ($bottom -lt $minimumBar) { $bottom = 0 }

        # A black bar must occur on TWO OPPOSING SIDES.
        # Horizontal letterboxing = top + bottom.
        # Vertical pillarboxing = left + right.
        # A single dark edge is not enough to make an image a candidate.
        $horizontalBars = ($top -gt 0 -and $bottom -gt 0)
        $verticalBars   = ($left -gt 0 -and $right -gt 0)

        if (-not $horizontalBars -and -not $verticalBars) {
            return $result
        }

        # Only crop the opposing pair(s) that actually form a bar pattern.
        if (-not $horizontalBars) {
            $top = 0
            $bottom = 0
        }
        if (-not $verticalBars) {
            $left = 0
            $right = 0
        }

        $newWidth = $bitmap.Width - $left - $right
        $newHeight = $bitmap.Height - $top - $bottom

        if ($newWidth -lt 40 -or $newHeight -lt 40) {
            return $result
        }

        if ($left -eq 0 -and $right -eq 0 -and $top -eq 0 -and $bottom -eq 0) {
            return $result
        }

        $result.IsCandidate = $true
        $result.Left = $left
        $result.Top = $top
        $result.Right = $right
        $result.Bottom = $bottom
        $result.Width = $newWidth
        $result.Height = $newHeight
        $result.Reason = "Black bars detected: left=$left, top=$top, right=$right, bottom=$bottom"
        return $result
    }
    catch {
        return $result
    }
    finally {
        if ($bitmap) { try { $bitmap.Dispose() } catch { } }
    }
}

function New-CroppedImageTemp {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)]$Crop
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Source image does not exist: $Path"
    }
    if ($null -eq $Crop) {
        throw "Black-bar crop data is null for: $Path"
    }
    if (-not $script:RccuImageMagick) {
        $script:RccuImageMagick = Find-RccuImageMagick
    }
    if (-not $script:RccuImageMagick) {
        throw "ImageMagick is required for black-bar cropping but was not found."
    }

    $width = [int]$Crop.Width
    $height = [int]$Crop.Height
    $left = [int]$Crop.Left
    $top = [int]$Crop.Top
    if ($width -le 0 -or $height -le 0) {
        throw "Invalid crop dimensions for '$Path': ${width}x${height}"
    }

    $directory = [System.IO.Path]::GetDirectoryName($Path)
    $ext = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
    if ($ext -notin @('.png','.jpg','.jpeg','.bmp','.gif','.tif','.tiff','.webp')) {
        throw "Image format cannot be safely rewritten by ImageMagick: $ext"
    }

    $tempName = "." + [System.IO.Path]::GetFileNameWithoutExtension($Path) + ".RCCUCropTemp" + $ext
    $tempPath = Join-Path $directory $tempName
    if (Test-Path -LiteralPath $tempPath) {
        Remove-Item -LiteralPath $tempPath -Force -ErrorAction Stop
    }

    # ImageMagick performs the actual crop.  The crop is dimension-preserving
    # except for the explicitly detected border pixels; no resize is involved.
    # For PNG/TIFF/BMP/GIF/WebP this remains lossless. JPEG is re-encoded by the
    # source format itself, so use a high-quality encode rather than silently
    # handing the image through System.Drawing.
    $args = @(
        $Path,
        '-crop', "${width}x${height}+${left}+${top}",
        '+repage'
    )
    if ($ext -eq '.jpg' -or $ext -eq '.jpeg') {
        $args += @('-quality','100')
    }
    $args += $tempPath

    $output = & $script:RccuImageMagick.Path @args 2>&1
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $tempPath -PathType Leaf)) {
        $message = (($output | ForEach-Object { [string]$_ }) -join ' ').Trim()
        if ([string]::IsNullOrWhiteSpace($message)) { $message = "ImageMagick crop failed." }
        if (Test-Path -LiteralPath $tempPath) { try { Remove-Item -LiteralPath $tempPath -Force } catch {} }
        throw $message
    }

    return [string]$tempPath
}

function Replace-WithCroppedImage {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)]$Crop
    )

    $tempPath = New-CroppedImageTemp -Path $Path -Crop $Crop
    try {
        [System.IO.File]::Copy($tempPath,$Path,$true)
    }
    catch {
        # File.Replace is safest on NTFS; fall back to a same-directory move if needed.
        Move-Item -LiteralPath $tempPath -Destination $Path -Force
    }
    finally {
        if (Test-Path -LiteralPath $tempPath) {
            try { Remove-Item -LiteralPath $tempPath -Force } catch { }
        }
    }
}

function Show-BlackBarCropDialog {
    param(
        [Parameter(Mandatory=$true)][System.IO.FileInfo]$File,
        [Parameter(Mandatory=$true)]$Crop,
        [Parameter(Mandatory=$true)][string]$PreviewPath
    )

    # Stage 7 deliberately keeps its own review window. The bottom action
    # area is a dedicated docked panel so the controls cannot disappear
    # behind the preview PictureBoxes when the form is maximized.
    $form = New-Object System.Windows.Forms.Form
    $form.Icon = $script:RazorIcon
    $form.Text = "Black Bar Crop Review"
    $form.Size = [System.Drawing.Size]::new(1180,760)
    $form.StartPosition = "CenterScreen"
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedSingle
    $form.MinimumSize = [System.Drawing.Size]::new(1000,650)
    $form.MaximizeBox = $false
    $form.MinimizeBox = $true
    $form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $form.Tag = "NO"

    $title = New-Object System.Windows.Forms.Label
    $title.Text = "Black bars detected"
    $title.Font = [System.Drawing.Font]::new("Segoe UI",14,[System.Drawing.FontStyle]::Bold)
    $title.Location = [System.Drawing.Point]::new(18,14)
    $title.Size = [System.Drawing.Size]::new(700,32)
    $form.Controls.Add($title)

    $name = New-Object System.Windows.Forms.Label
    $name.Text = $File.FullName
    $name.Location = [System.Drawing.Point]::new(18,48)
    $name.Size = [System.Drawing.Size]::new(1120,28)
    $name.AutoEllipsis = $true
    $form.Controls.Add($name)

    $beforeLabel = New-Object System.Windows.Forms.Label
    $beforeLabel.Text = "BEFORE"
    $beforeLabel.Font = [System.Drawing.Font]::new("Segoe UI",11,[System.Drawing.FontStyle]::Bold)
    $beforeLabel.Location = [System.Drawing.Point]::new(18,82)
    $beforeLabel.Size = [System.Drawing.Size]::new(540,26)
    $form.Controls.Add($beforeLabel)

    $afterLabel = New-Object System.Windows.Forms.Label
    $afterLabel.Text = "AFTER — PROPOSED CROP"
    $afterLabel.Font = [System.Drawing.Font]::new("Segoe UI",11,[System.Drawing.FontStyle]::Bold)
    $afterLabel.Location = [System.Drawing.Point]::new(585,82)
    $afterLabel.Size = [System.Drawing.Size]::new(540,26)
    $form.Controls.Add($afterLabel)

    # Dock the action bar first so the preview area can never consume it.
    $actionPanel = New-Object System.Windows.Forms.Panel
    $actionPanel.Dock = [System.Windows.Forms.DockStyle]::Bottom
    $actionPanel.Height = 92
    $actionPanel.Padding = [System.Windows.Forms.Padding]::new(18,10,18,12)
    $actionPanel.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $form.Controls.Add($actionPanel)

    $question = New-Object System.Windows.Forms.Label
    $question.Text = "Replace this image with the cropped version?"
    $question.Font = [System.Drawing.Font]::new("Segoe UI",10,[System.Drawing.FontStyle]::Bold)
    $question.Location = [System.Drawing.Point]::new(0,20)
    $question.Size = [System.Drawing.Size]::new(470,28)
    $question.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
    $actionPanel.Controls.Add($question)

    $buttonHeight = 46
    $buttonGap = 8
    $buttonDefs = @(
        @{Name='Yes';Text='YES — CROP';Width=120;Tag='YES'},
        @{Name='No';Text='NO';Width=112;Tag='NO'},
        @{Name='Delete';Text='DELETE';Width=112;Tag='DELETE'},
        @{Name='All';Text='YES TO ALL';Width=120;Tag='YESALL'},
        @{Name='NoAll';Text='NO TO ALL';Width=120;Tag='NOALL'}
    )
    $buttons = @{}
    $x = $actionPanel.ClientSize.Width - 18
    for($i=$buttonDefs.Count-1;$i -ge 0;$i--){
        $d=$buttonDefs[$i]
        $x -= $d.Width
        $btn=New-Object System.Windows.Forms.Button
        $btn.Text=$d.Text
        $btn.Size=[System.Drawing.Size]::new($d.Width,$buttonHeight)
        $btn.Location=[System.Drawing.Point]::new($x,18)
        $btn.Anchor=[System.Windows.Forms.AnchorStyles]::Right -bor [System.Windows.Forms.AnchorStyles]::Top
        $btn.Tag=$d.Tag
        $btn.Add_Click({ $form.Tag=[string]$this.Tag; $form.Close() })
        $actionPanel.Controls.Add($btn)
        $buttons[$d.Name]=$btn
        $x -= $buttonGap
    }

    $previewTop = 112
    $before = New-Object System.Windows.Forms.PictureBox
    $before.Location = [System.Drawing.Point]::new(18,$previewTop)
    $before.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $before.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
    $before.Image = [System.Drawing.Image]::FromFile($File.FullName)
    $form.Controls.Add($before)

    $after = New-Object System.Windows.Forms.PictureBox
    $after.Location = [System.Drawing.Point]::new(585,$previewTop)
    $after.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $after.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
    $after.Image = [System.Drawing.Image]::FromFile($PreviewPath)
    $form.Controls.Add($after)

    $form.Add_Shown({
        $availableBottom = $actionPanel.Top - $previewTop - 10
        $halfWidth = [int][math]::Floor(($form.ClientSize.Width - 51) / 2)
        $before.Width = [int][math]::Max(400,$halfWidth)
        $after.Width = $before.Width
        $before.Height = [int][math]::Max(260,$availableBottom)
        $after.Height = $before.Height
        $before.Left = 18
        $after.Left = $form.ClientSize.Width - $after.Width - 18
        $beforeLabel.Left = $before.Left
        $beforeLabel.Width = $before.Width
        $afterLabel.Left = $after.Left
        $afterLabel.Width = $after.Width
        $actionPanel.BringToFront()
        $question.BringToFront()
        foreach($b in $buttons.Values){$b.BringToFront()}
    })

    Set-WindowsThemeForForm $form
    # Do not pass the RCCU main form as owner here. Inside this function
    # $Form/$form resolves to this review form itself in PowerShell's
    # case-insensitive scope, which makes ShowDialog reject the owner and
    # the caller's review catch block can silently skip the window.
    $form.ShowDialog() | Out-Null

    try { $before.Image.Dispose() } catch { }
    try { $after.Image.Dispose() } catch { }
    $before.Image = $null
    $after.Image = $null
    $form.Dispose()
    return [string]$form.Tag
}

function Invoke-BlackBarCropReview {

    $BlackBarLog = Join-Path $Root "000-Stage_7_Black_Bar_Images.txt"

    # Stage 7 performs its actual image manipulation through ImageMagick.
    $script:RccuImageMagick = Find-RccuImageMagick
    if (-not $script:RccuImageMagick) {
        Write-Host "Stage 7 skipped: ImageMagick (magick.exe) was not found. No images were modified."
        Add-Content -LiteralPath $BlackBarLog -Value "DEPENDENCY MISSING | ImageMagick (magick.exe) was not found. No images were modified."
        Set-StageSkipped 7 "ImageMagick is required for black-bar cropping and was not found. No images were modified."
        return $true
    }
    Write-Host ""
    Write-Host "Stage 7 black-bar scan starting..."
    $previousChoice = Invoke-RccuStagePreviousDecision 7
    Add-Content -LiteralPath $BlackBarLog -Value "Engine: ImageMagick | $($script:RccuImageMagick.Version)"
    if($previousChoice -eq 'YES') {
        $snap=Read-RccuStageSidecar 7; $candidates=New-Object System.Collections.ArrayList
        if($snap -and $null -ne $snap.PSObject.Properties['Items']){ foreach($it in @($snap.Items)){ try{$fp=Join-Path $Root ([string]$it.RelativePath); if(Test-Path -LiteralPath $fp -PathType Leaf){$crop=Get-BlackBarCrop -Path $fp; if($crop -and $crop.IsCandidate){[void]$candidates.Add([pscustomobject]@{File=Get-Item -LiteralPath $fp -Force;Crop=$crop})}}}catch{}}
            Write-Host "Imported $($candidates.Count) previous black-bar finding(s); full image scan skipped."
            if($script:ScanOnlyMode){Update-Stage 7 100 "Imported previous black-bar results. $($candidates.Count) candidate(s).";return $true}
            # Continue through the existing review loop by jumping over discovery.
            $total=$candidates.Count; $checked=$total
            if($total -eq 0){Add-Content -LiteralPath $BlackBarLog -Value 'IMPORTED PREVIOUS RESULTS: no current black-bar candidates remain; image scan skipped.';Update-Stage 7 100 'Imported previous black-bar results: no current candidates remain.';return $true}
            $yesAll=$false;$noAll=$false;$croppedCount=0;$deletedCount=0;$skippedCount=0;$failedCount=0
            foreach($candidate in @($candidates)){ if($script:StopRequested -or $script:StageSkipRequested[7]){break}; $tempPreview=$null; try{$tempPreview=New-CroppedImageTemp -Path $candidate.File.FullName -Crop $candidate.Crop; if($script:AutomaticYesAll){Move-FileToRecycleBin -Path $candidate.File.FullName;[System.IO.File]::Copy($tempPreview,$candidate.File.FullName,$true);$croppedCount++;continue}; if(-not$yesAll -and -not$noAll){$decision=Show-BlackBarCropDialog -File $candidate.File -Crop $candidate.Crop -PreviewPath $tempPreview;if($decision -eq 'STOP'){break};if($decision -eq 'DELETE'){Move-FileToRecycleBin -Path $candidate.File.FullName;$deletedCount++;continue};if($decision -eq 'YESALL'){$yesAll=$true};if($decision -eq 'NOALL'){$noAll=$true};if($decision -eq 'NO' -or $decision -eq 'NOALL'){$skippedCount++;continue}};if(-not$noAll){[System.IO.File]::Copy($tempPreview,$candidate.File.FullName,$true);$croppedCount++}}catch{ $failedCount++; Write-Host "Stage 7 review error: $($_.Exception.Message)" }finally{if($tempPreview -and(Test-Path -LiteralPath $tempPreview)){try{Remove-Item -LiteralPath $tempPreview -Force}catch{}}};[System.Windows.Forms.Application]::DoEvents()}
            Update-Stage 7 100 "Imported previous black-bar results. Cropped=$croppedCount, Deleted=$deletedCount, Skipped=$skippedCount, Failed=$failedCount.";return $true
        }
        Write-Host "Previous Stage 7 report found, but no reusable candidate list is available. Running a fresh scan."
    }
    Add-Content -LiteralPath $BlackBarLog -Value ""
    Add-Content -LiteralPath $BlackBarLog -Value "RCCU Stage 7 - Black-Bar Image Review - $(Get-Date)"

    # Stage 7 is intentionally LIMITED to explicit in-game-image media folders.
    # Only these singular/plural directory names are eligible; everything else
    # is out of scope for black-bar analysis.
    $BlackBarEligibleFolderPattern = '(?i)(?:^|[\\/])(?:title|titles|image|images|screenshot|screenshots)(?:[\\/]|$)'

    $images = @(
        Get-ChildItem -LiteralPath $Root -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object {
            -not (Test-IsRccuRecoveryPath $_.FullName) -and
            -not (Test-IsRccuXmlNamedFile $_) -and
            ($ImageExtensions -contains $_.Extension.ToLowerInvariant()) -and
            ($_.FullName -match $BlackBarEligibleFolderPattern)
        }
    )

    $total = $images.Count
    $checked = 0
    $candidates = New-Object System.Collections.ArrayList

    Write-Host "Black-bar analysis workers: $Stage7Threads"

    # CPU-heavy black-bar detection runs in a runspace pool.  The UI/review
    # portion remains single-threaded so only the analysis is parallel.
    $darkRowFn = ${function:Test-DarkBorderRow}.ToString()
    $darkColFn = ${function:Test-DarkBorderColumn}.ToString()
    $cropFn = ${function:Get-BlackBarCrop}.ToString()
    $workerScript = {
        param([string]$ImagePath, [string]$DarkRowFunction, [string]$DarkColumnFunction, [string]$CropFunction)
        Set-Item -Path Function:Test-DarkBorderRow -Value ([scriptblock]::Create($DarkRowFunction))
        Set-Item -Path Function:Test-DarkBorderColumn -Value ([scriptblock]::Create($DarkColumnFunction))
        Set-Item -Path Function:Get-BlackBarCrop -Value ([scriptblock]::Create($CropFunction))
        $crop = Get-BlackBarCrop -Path $ImagePath
        [pscustomobject]@{ Path=$ImagePath; Crop=$crop }
    }

    $pool = [runspacefactory]::CreateRunspacePool(1,$Stage7Threads)
    $pool.Open()
    $jobs = New-Object System.Collections.ArrayList
    $next = 0
    try {
        while (($next -lt $total) -or $jobs.Count -gt 0) {
            if ($script:StopRequested -or $script:StageSkipRequested[7]) { break }
            while ($next -lt $total -and $jobs.Count -lt $Stage7Threads) {
                $file = $images[$next]
                $ps = [powershell]::Create()
                $ps.RunspacePool = $pool
                [void]$ps.AddScript($workerScript)
                [void]$ps.AddArgument($file.FullName)
                [void]$ps.AddArgument($darkRowFn)
                [void]$ps.AddArgument($darkColFn)
                [void]$ps.AddArgument($cropFn)
                [void]$jobs.Add([pscustomobject]@{PowerShell=$ps;AsyncResult=$ps.BeginInvoke();File=$file})
                $next++
            }
            $finished = @($jobs | Where-Object { $_.AsyncResult.IsCompleted })
            if ($finished.Count -eq 0) {
                [System.Windows.Forms.Application]::DoEvents()
                [System.Threading.Thread]::Sleep(10)
                continue
            }
            foreach ($job in $finished) {
                try {
                    $out = @($job.PowerShell.EndInvoke($job.AsyncResult))
                    foreach ($item in $out) {
                        if ($item.Crop -and $item.Crop.IsCandidate) {
                            [void]$candidates.Add([pscustomobject]@{File=$job.File;Crop=$item.Crop})
                        }
                            Add-Content -LiteralPath $BlackBarLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | CANDIDATE | $($job.File.FullName) | $($item.Crop.OriginalWidth)x$($item.Crop.OriginalHeight) -> $($item.Crop.Width)x$($item.Crop.Height)"
                    }
                } catch {
                    Write-Host "BLACK-BAR ANALYSIS FAILED: $($job.File.FullName) - $($_.Exception.Message)"
                } finally {
                    $job.PowerShell.Dispose()
                    [void]$jobs.Remove($job)
                    $checked++
                    $percent = if ($total -gt 0) { [int][math]::Round(($checked / [double]$total) * 100) } else { 100 }
                    Update-Stage 7 $percent "Checking black bars $checked of $total"
                }
            }
            [System.Windows.Forms.Application]::DoEvents()
        }
    }
    finally {
        foreach ($job in @($jobs)) { try { $job.PowerShell.Stop() } catch {}; try { $job.PowerShell.Dispose() } catch {} }
        try { $pool.Close(); $pool.Dispose() } catch {}
    }

    if ($script:StopRequested -or $script:StageSkipRequested[7]) {
        Write-Host "Black-bar crop review stopped by user."
        return $true
    }

    Write-Host "Black-bar scan complete. Candidates found: $($candidates.Count)"
    Write-RccuStageSidecar 7 ([pscustomobject]@{Stage=7;Version=$script:RccuVersion;Created=(Get-Date);Root=$Root;Items=@($candidates|ForEach-Object{[pscustomobject]@{RelativePath=(Get-RelativePath $Root $_.File.FullName);OriginalWidth=$_.Crop.OriginalWidth;OriginalHeight=$_.Crop.OriginalHeight;Width=$_.Crop.Width;Height=$_.Crop.Height}})})
    if ($script:ScanOnlyMode) {
        Add-Content -LiteralPath $BlackBarLog -Value "SCAN ONLY: black-bar candidates were analyzed; no images were cropped, replaced, or deleted."
        foreach ($candidate in $candidates) { Add-Content -LiteralPath $BlackBarLog -Value "WOULD CROP: $($candidate.File.FullName) | $($candidate.Crop.OriginalWidth)x$($candidate.Crop.OriginalHeight) -> $($candidate.Crop.Width)x$($candidate.Crop.Height)" }
        Update-Stage 7 100 "Scan Only: analyzed $total image(s); found $($candidates.Count) black-bar candidate(s). No images modified."
        return $true
    }
    $yesAll = $false
    $noAll = $false
    $croppedCount = 0
    $deletedCount = 0
    $skippedCount = 0
    $failedCount = 0

    foreach ($candidate in $candidates) {
        if ($script:StopRequested -or $script:StageSkipRequested[7]) { break }

        $tempPreview = $null
        try {
            $tempPreview = New-CroppedImageTemp -Path $candidate.File.FullName -Crop $candidate.Crop

            if ($script:AutomaticYesAll) {
                Write-Host "[DANGER] AUTOMATIC: CROP -> $($candidate.File.FullName)"
                # Preserve the original, uncropped image before replacing it.
                # If the recycle/recovery operation fails, the original remains untouched.
                Move-FileToRecycleBin -Path $candidate.File.FullName
                [System.IO.File]::Copy($tempPreview,$candidate.File.FullName,$true)
                Remove-Item -LiteralPath $tempPreview -Force
                $tempPreview = $null
                $croppedCount++
                Add-Content -LiteralPath $BlackBarLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | BLACK-BAR AUTO-CROPPED | ORIGINAL RECYCLED | $($candidate.File.FullName) | $($candidate.Crop.OriginalWidth)x$($candidate.Crop.OriginalHeight) -> $($candidate.Crop.Width)x$($candidate.Crop.Height)"
                continue
            }

            if (-not $yesAll -and -not $noAll) {
                $decision = Show-BlackBarCropDialog -File $candidate.File -Crop $candidate.Crop -PreviewPath $tempPreview

                if ($decision -eq "STOP") {
                    $script:StopRequested = $true
                    $script:StageSkipRequested[7] = $true
                    break
                }

                if ($decision -eq "DELETE") {
                    try {
                        Move-FileToRecycleBin -Path $candidate.File.FullName
                        $deletedCount++
                        Add-Content -LiteralPath $BlackBarLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | BLACK-BAR DELETED | $($candidate.File.FullName)"
                        continue
                    }
                    catch {
                        $failedCount++
                        Write-Host "FAILED BLACK-BAR DELETE: $($candidate.File.FullName)"
                        Write-Host $_.Exception.Message
                        Add-Content -LiteralPath $BlackBarLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | BLACK-BAR DELETE FAILED | $($candidate.File.FullName) | $($_.Exception.Message)"
                        continue
                    }
                }

                if ($decision -eq "YESALL") {
                    $yesAll = $true
                }

                if ($decision -eq "NOALL") {
                    $noAll = $true
                }
                 
                if ($decision -eq "NO" -or $decision -eq "NOALL") {
                    $skippedCount++
                    Add-Content -LiteralPath $BlackBarLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | BLACK-BAR SKIPPED | $($candidate.File.FullName)"
                    continue
                }
            }

            if ($noAll) {
                $skippedCount++
                Add-Content -LiteralPath $BlackBarLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | BLACK-BAR SKIPPED BY NO TO ALL | $($candidate.File.FullName)"
                continue
            }

            # YES and YES TO ALL both replace the original only after the preview exists.
            try {
                # Use an explicit overwrite copy to avoid the PowerShell 5.1
                # File.Replace overload error on some systems/filesystems.
                [System.IO.File]::Copy($tempPreview,$candidate.File.FullName,$true)
                Remove-Item -LiteralPath $tempPreview -Force
            }
            catch {
                throw
            }
            $tempPreview = $null
            $croppedCount++
            Write-Host "Cropped black bars and replaced image: $($candidate.File.FullName)"
            Add-Content -LiteralPath $BlackBarLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | BLACK-BAR CROPPED | $($candidate.File.FullName) | $($candidate.Crop.OriginalWidth)x$($candidate.Crop.OriginalHeight) -> $($candidate.Crop.Width)x$($candidate.Crop.Height)"
        }
        catch {
            $failedCount++
            Write-Host "FAILED BLACK-BAR CROP: $($candidate.File.FullName)"
            Write-Host $_.Exception.Message
            Add-Content -LiteralPath $BlackBarLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | BLACK-BAR FAILED | $($candidate.File.FullName) | $($_.Exception.Message)"
        }
        finally {
            if (-not [string]::IsNullOrWhiteSpace($tempPreview)) {
                if (Test-Path -LiteralPath $tempPreview) { try { Remove-Item -LiteralPath $tempPreview -Force } catch { } }
            }
            [System.Windows.Forms.Application]::DoEvents()
        }
    }

    Write-Host "Black-bar crop results: Cropped=$croppedCount, Deleted=$deletedCount, Skipped=$skippedCount, Failed=$failedCount"
    return $true
}

# ============================================================
# STAGE 10 - STALE XML AUDIT
# ============================================================

function Invoke-StaleXmlAudit {
    $StaleXmlLog = Join-Path $Root "000-Stage_10_Stale_XML_Audit.txt"

    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 10 - STALE XML AUDIT"
    Write-Host "============================================================"

    # Remove legacy English and French RCCU classification prefixes from the
    # actual XML <name> values. This is a display/sort cleanup, not a deletion
    # or a change to the source filename. Do this before Stage 10's reuse/
    # early-return paths so it also runs when previous Stage 10 results are reused.
    if (Test-Path -LiteralPath $TestXml -PathType Leaf) {
        $nameCleanupXml = Load-XmlSafe $TestXml
        if ($null -ne $nameCleanupXml) {
            $cleanedNotGameNames = 0
            foreach ($nameGame in @(Get-XmlGameNodes $nameCleanupXml)) {
                $nameNode = $nameGame.SelectSingleNode("./*[local-name()='name']")
                if ($null -eq $nameNode) { continue }
                $oldName = [string]$nameNode.InnerText
                $newName = [regex]::Replace($oldName, '(?i)^\s*ZZZ\(notgame\)\s*:?\s*(?:pas[\s_-]*de[\s_-]*jeu\s*:?\s*)?', '')
                if ($newName -cne $oldName) {
                    $nameNode.InnerText = $newName
                    $cleanedNotGameNames++
                }
            }
            if ($cleanedNotGameNames -gt 0) {
                Save-XmlSafe $nameCleanupXml $TestXml
                Write-Host "Removed legacy ZZZ(notgame)/pasdejeu prefix from $cleanedNotGameNames XML game name(s). Game entries and source files were preserved."
            }
        }
    }

    $previousChoice = Invoke-RccuStagePreviousDecision 10
    if($previousChoice -eq 'YES' -and (Test-Path -LiteralPath $TestXml -PathType Leaf)){
        $snap=Read-RccuStageSidecar 10
        if($snap -and $snap.Removed){
            $xml=Load-XmlSafe $TestXml; $removed=0; $skippedNowValid=0
            $actuallyRemoved = New-Object System.Collections.ArrayList
            foreach($it in @($snap.Removed)){
                foreach($g in @(Get-XmlGameNodes $xml)){
                    $gp=Get-XmlNodeText $g 'path'; $gn=Get-XmlNodeText $g 'name'
                    $entryMatches = $false
                    if (-not [string]::IsNullOrWhiteSpace([string]$it.Path)) { $entryMatches = ($gp -ieq [string]$it.Path) }
                    elseif (-not [string]::IsNullOrWhiteSpace([string]$it.Name)) { $entryMatches = ($gn -ieq [string]$it.Name) }
                    if($entryMatches){
                        $full=$null
                        try { if(-not [string]::IsNullOrWhiteSpace($gp)) { $full=Resolve-XmlPath $gp } } catch { $full=$null }
                        $isStale=($null -eq $full -or -not (Test-Path -LiteralPath $full -PathType Leaf))
                        if(-not $isStale -and (Test-Path -LiteralPath $full -PathType Leaf)) {
                            try { if(Test-IsRccuGeneratedArtifact (Get-Item -LiteralPath $full -ErrorAction Stop)) { $isStale=$true } } catch { }
                        }
                        if($isStale){
                            [void]$actuallyRemoved.Add([PSCustomObject]@{Name=$gn;Path=$gp})
                            [void]$g.ParentNode.RemoveChild($g)
                            $removed++
                        }else{$skippedNowValid++}
                        break
                    }
                }
            }
            Save-XmlSafe $xml $TestXml
            Set-Content -LiteralPath $StaleXmlLog -Value "RCCU Stage 10 - Stale XML Audit - $(Get-Date)`r`nDate Scanned: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))`r`nSystem root: $Root`r`nWorking XML: $TestXml`r`nImported prior candidates: removed=$removed; now-valid-kept=$skippedNowValid`r`n"
            Write-RccuStageSidecar 10 ([pscustomobject]@{Stage=10;Version=$script:RccuVersion;Created=(Get-Date);Root=$Root;Removed=@($actuallyRemoved.ToArray())})
            Update-Stage 10 100 "Imported prior stale results after revalidation. Removed $removed still-stale entry/entries; kept $skippedNowValid now-valid entry/entries."
            return $true
        }
        Write-Host 'Previous Stage 10 report found, but no reusable stale-entry data is available. Running a fresh audit.'
    }

    # Always refresh the report header/date so an unchanged run cannot leave a
    # misleading stale report from an earlier date.
    Set-Content -LiteralPath $StaleXmlLog -Value "RCCU Stage 10 - Stale XML Audit - $(Get-Date)`r`nDate Scanned: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))`r`nSystem root: $Root`r`nWorking XML: $TestXml`r`n"

    if (-not (Test-Path -LiteralPath $TestXml -PathType Leaf)) {
        Write-Host "No gamelist_rccu.xml found."
        Update-Stage 10 100 "No gamelist_rccu.xml found. Nothing to audit."
        return $true
    }

    $Xml = Load-XmlSafe $TestXml

    if ($null -eq $Xml) {
        Update-Stage 10 100 "Could not load gamelist_rccu.xml."
        return $false
    }

    # Automatically remove game entries whose source file has already been removed.
    # This keeps FINAL VERIFICATION from failing over stale <game> nodes.
    $preVerifyGames = @(Get-XmlGameNodes $Xml)
    $autoRemovedStale = 0
    $autoRemovedRecords = New-Object System.Collections.ArrayList
    foreach ($game in $preVerifyGames) {
        $pathNode = $game.SelectSingleNode("./*[local-name()='path']")
        $removeEntry = $false
        $stalePathText = ""

        if ($null -eq $pathNode) {
            $removeEntry = $true
            $stalePathText = "<missing <path> element>"
        }
        else {
            $stalePathText = ([string]$pathNode.InnerText).Trim()
            if ([string]::IsNullOrWhiteSpace($stalePathText)) {
                $removeEntry = $true
            }
            else {
                $staleFull = Resolve-XmlPath $stalePathText
                if ($null -eq $staleFull -or -not (Test-Path -LiteralPath $staleFull -PathType Leaf)) {
                    $removeEntry = $true
                }
            }
        }

        if ($removeEntry) {
            $staleName = Get-XmlNodeText $game "name"
            if ([string]::IsNullOrWhiteSpace($staleName)) { $staleName = "<unnamed>" }
            Add-Content -LiteralPath $StaleXmlLog -Value "AUTO-REMOVED STALE GAME ENTRY | GAME=$staleName | PATH=$stalePathText | REASON=Source file is not present on disk."
            [void]$autoRemovedRecords.Add([PSCustomObject]@{Name=$staleName;Path=$stalePathText})
            [void]$game.ParentNode.RemoveChild($game)
            $autoRemovedStale++
        }
    }

    if ($autoRemovedStale -gt 0) {
        Save-XmlSafe $Xml $TestXml
        Add-Content -LiteralPath $StaleXmlLog -Value "AUTO-REMOVED STALE GAME ENTRIES: $autoRemovedStale"
        Write-Host "Automatically removed $autoRemovedStale stale game entries from gamelist_rccu.xml."
        $Xml = Load-XmlSafe $TestXml
    }

    $games = @(Get-XmlGameNodes $Xml)
    $total = $games.Count

    if ($total -eq 0) {
        Update-Stage 10 100 "SAFETY STOP: gamelist_rccu.xml contains 0 game entries. The TEST XML was not allowed to replace the real gamelist."
        Write-Host "SAFETY STOP: gamelist_rccu.xml contains 0 game entries."
        Write-Host "The real gamelist.xml is left untouched."
        return $false
    }

    # Audit media references separately from game/source paths. Renaming files
    # outside RCCU (for example removing the legacy trailing 0 from *.0.png)
    # leaves dangling XML references even when every game/source path is valid.
    # Stage 10 reports these references; Stage 12 gets the opportunity to repair
    # them against the current physical media inventory rather than deleting them
    # here before replacement candidates can be matched.
    $knownStage9MediaTags = @($MediaTagMap.Values | ForEach-Object { ([string]$_).ToLowerInvariant() } | Select-Object -Unique)
    $staleMediaReferences = New-Object System.Collections.ArrayList
    foreach ($mediaGame in $games) {
        $mediaGameName = Get-XmlNodeText $mediaGame 'name'
        $mediaGamePath = Get-XmlNodeText $mediaGame 'path'
        foreach ($mediaNode in @($mediaGame.ChildNodes)) {
            if ($mediaNode.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
            $mediaTagName = ([string]$mediaNode.Name).ToLowerInvariant()
            if ($knownStage9MediaTags -notcontains $mediaTagName) { continue }
            $mediaReference = ([string]$mediaNode.InnerText).Trim()
            if ([string]::IsNullOrWhiteSpace($mediaReference)) { continue }

            $mediaFullPath = $null
            $invalidReason = $null
            if (Test-RccuTemporaryMediaPath $mediaReference) {
                $invalidReason = 'RCCU temporary/generated media path'
            }
            else {
                try { $mediaFullPath = Resolve-XmlPath $mediaReference } catch { $mediaFullPath = $null }
                if ($null -eq $mediaFullPath -or -not (Test-Path -LiteralPath $mediaFullPath -PathType Leaf)) {
                    $invalidReason = 'Referenced media file does not exist on disk'
                }
                elseif (Test-IsRccuGeneratedArtifact (Get-Item -LiteralPath $mediaFullPath -ErrorAction SilentlyContinue)) {
                    $invalidReason = 'Reference points to an RCCU-generated artifact'
                }
            }

            if ($invalidReason) {
                [void]$staleMediaReferences.Add([PSCustomObject]@{
                    Game = $mediaGameName
                    GamePath = $mediaGamePath
                    Tag = $mediaNode.Name
                    Reference = $mediaReference
                    FullPath = $mediaFullPath
                    Reason = $invalidReason
                })
            }
        }
    }

    Add-Content -LiteralPath $StaleXmlLog -Value "`r`nSTALE MEDIA REFERENCES (reported for Stage 12 repair; not removed in Stage 10): $($staleMediaReferences.Count)"
    if ($staleMediaReferences.Count -gt 0) {
        $staleMediaLogLines = foreach ($staleMedia in $staleMediaReferences) {
            "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | STALE MEDIA REFERENCE | GAME=$($staleMedia.Game) | GAMEPATH=$($staleMedia.GamePath) | TAG=<$($staleMedia.Tag)> | REF=$($staleMedia.Reference) | REASON=$($staleMedia.Reason)"
        }
        Add-Content -LiteralPath $StaleXmlLog -Value @($staleMediaLogLines)
        Write-Host "Stale media references found: $($staleMediaReferences.Count) (logged for Stage 12 repair)."
    }
    else {
        Write-Host 'Stale media references found: 0.'
    }

    $stale = New-Object System.Collections.ArrayList

    $index = 0

    foreach ($game in $games) {

        if ($script:StageSkipRequested[10]) {
            Write-Host "STAGE 10 skipped by user."
            Set-StageSkipped 10 "STAGE 10 skipped by user. Stale XML audit was stopped."
            return $true
        }

        $index++

        $percent = [int](($index / $total) * 100)

        Update-Stage 10 $percent "Checking XML game path $index of $total"

        $pathNode = $game.SelectSingleNode("./*[local-name()='path']")

        if ($null -eq $pathNode) {
            [void]$stale.Add($game)
            continue
        }

        $xmlPath = [string]$pathNode.InnerText
        $full = Resolve-XmlPath $xmlPath

        $isGeneratedArtifact = $false
        if ($full -and (Test-Path -LiteralPath $full -PathType Leaf)) {
            try { $isGeneratedArtifact = Test-IsRccuGeneratedArtifact (Get-Item -LiteralPath $full -ErrorAction Stop) } catch { $isGeneratedArtifact = $false }
        }
        if ($null -eq $full -or -not (Test-Path -LiteralPath $full -PathType Leaf) -or $isGeneratedArtifact) {
            [void]$stale.Add($game)
        }
    }

    Write-Host "Stale XML entries found: $($stale.Count)"

    # Record both entries already auto-removed before the interactive review
    # and still-stale candidates. The sidecar now agrees with the audit log while
    # retaining safe revalidation behavior if the user imports it next run.
    $sidecarRemoved = @($autoRemovedRecords.ToArray()) + @($stale | ForEach-Object { [pscustomobject]@{Name=(Get-XmlNodeText $_ 'name');Path=(Get-XmlNodeText $_ 'path')} })
    Write-RccuStageSidecar 10 ([pscustomobject]@{Stage=10;Version=$script:RccuVersion;Created=(Get-Date);Root=$Root;Removed=@($sidecarRemoved)})

    if ($stale.Count -eq 0) {
        Update-Stage 10 100 "No stale XML game entries found."
        return $true
    }

    $message = "Found $($stale.Count) XML entries whose game/source files no longer exist.`r`n`r`nCheck the stale entries you want removed. Nothing is removed until RECYCLE is pressed."

    $staleReviewItems = foreach ($game in $stale) {
        $stalePath = Get-XmlNodeText $game "path"
        $staleName = Get-XmlNodeText $game "name"
        [pscustomobject]@{
            RelativePath = if ([string]::IsNullOrWhiteSpace($stalePath)) { $staleName } else { $stalePath }
            Reason = if ([string]::IsNullOrWhiteSpace($staleName)) { "Stale/missing game source" } else { "$staleName | Stale/missing game source" }
            Game = $game
        }
    }

    $deleteReview = Show-DeletionReviewDialog "Stale XML Entries" $message @($staleReviewItems)

    if ($deleteReview.Action -ne "RECYCLE") {
        Write-Host "User skipped removal of stale entries."
        Add-Content -LiteralPath $StaleXmlLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | SKIPPED | STALE XML ENTRIES | Count=$($stale.Count)"
        Update-Stage 10 100 "Found $($stale.Count) stale entries. None removed."
        return $true
    }

    $selectedDisplays = @($deleteReview.Items)
    $removedCount = 0
    $stage10RemovalLog = New-Object System.Collections.ArrayList
    foreach ($item in $staleReviewItems) {
        $display = "$($item.RelativePath) | $($item.Reason)"
        if ($selectedDisplays -notcontains $display) { continue }
        $stalePath = Get-XmlNodeText $item.Game "path"
        $staleName = Get-XmlNodeText $item.Game "name"
        [void]$stage10RemovalLog.Add("$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | REMOVED | GAME=$staleName | TAG=<game> | PATH=$stalePath | REASON=Stale/missing game source")
        [void]$item.Game.ParentNode.RemoveChild($item.Game)
        $removedCount++
    }

    # Write the Stage 10 removal log once instead of opening/writing the log
    # file for every stale entry. This reduces filesystem I/O on removable media.
    if ($stage10RemovalLog.Count -gt 0) {
        # ArrayList does not bind consistently to File.AppendAllLines across
        # PowerShell/.NET combinations. Add-Content accepts the collected
        # strings directly and avoids the overload-resolution failure.
        Add-Content -LiteralPath $StaleXmlLog -Value @($stage10RemovalLog | ForEach-Object { [string]$_ })
    }

    Save-XmlSafe $Xml $TestXml

    Write-Host "Stale entries removed from TEST XML: $removedCount."

    Update-Stage 10 100 "Removed $removedCount stale XML entries from gamelist_rccu.xml."

    return $true
}

# ============================================================
# MEDIA DISCOVERY
# ============================================================

function Get-RccuMediaCategoryFromExtension {
    param([string]$Extension)
    if ([string]::IsNullOrWhiteSpace($Extension)) { return $null }
    switch ($Extension.ToLowerInvariant()) {
        '.png' { return 'images' }; '.jpg' { return 'images' }; '.jpeg' { return 'images' }; '.webp' { return 'images' }; '.gif' { return 'images' }; '.bmp' { return 'images' }
        '.mp4' { return 'videos' }; '.mkv' { return 'videos' }; '.avi' { return 'videos' }; '.mov' { return 'videos' }; '.m4v' { return 'videos' }; '.wmv' { return 'videos' }; '.webm' { return 'videos' }; '.mpg' { return 'videos' }; '.mpeg' { return 'videos' }; '.ts' { return 'videos' }; '.m2ts' { return 'videos' }
        '.pdf' { return 'manual' }
        default { return $null }
    }
}

function Get-MediaFiles {
    # Media may be wrapped in <system>\media or placed directly under the system
    # directory. Once inside a media tree, nested directory names are irrelevant:
    # +homebrew, junk, or any other arbitrary folder is still searched recursively.
    $result = New-Object System.Collections.ArrayList
    $discoveryErrors = New-Object System.Collections.ArrayList
    $searchRoots = New-Object System.Collections.ArrayList
    $mediaRoot = Join-Path $Root 'media'
    if (Test-Path -LiteralPath $mediaRoot -PathType Container) { [void]$searchRoots.Add([System.IO.DirectoryInfo]::new($mediaRoot)) }
    foreach ($canonical in $RccuCanonicalMediaDirectories) {
        $direct = Join-Path $Root $canonical
        if (Test-Path -LiteralPath $direct -PathType Container) { [void]$searchRoots.Add([System.IO.DirectoryInfo]::new($direct)) }
    }
    # Include recognized alternate physical directory names as search roots too.
    # Previously Get-MediaFiles only seeded canonical roots, so folders such as
    # 'screenshots' could be valid to RCCU but were never traversed by Stage 10.
    foreach ($aliasName in @($RccuMediaDirectoryAliases.Keys)) {
        $aliasPath = Join-Path $Root $aliasName
        if (Test-Path -LiteralPath $aliasPath -PathType Container) { [void]$searchRoots.Add([System.IO.DirectoryInfo]::new($aliasPath)) }
    }

    # v4.31 also found recognized media folders nested outside <system>\media
    # and the system-root level. Recover that useful coverage without scanning
    # arbitrary files: this pass enumerates directories only, prunes a subtree
    # as soon as a known media root is found, and never follows reparse points
    # or enters RCCU's recovery area. The normal media traversal below handles
    # files and nested category folders within each discovered root.
    $knownSearchRoots = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($searchRoot in @($searchRoots)) {
        try { [void]$knownSearchRoots.Add([System.IO.Path]::GetFullPath($searchRoot.FullName).TrimEnd('\')) } catch { }
    }
    $directoryDiscoveryStack = New-Object 'System.Collections.Generic.Stack[System.IO.DirectoryInfo]'
    try { $directoryDiscoveryStack.Push([System.IO.DirectoryInfo]::new($Root)) } catch { }
    while ($directoryDiscoveryStack.Count -gt 0) {
        $discoveryDir = $directoryDiscoveryStack.Pop()
        if ($null -eq $discoveryDir -or (Test-IsRccuRecoveryPath $discoveryDir.FullName)) { continue }
        if (($discoveryDir.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
        try {
            foreach ($childDir in $discoveryDir.EnumerateDirectories()) {
                if (Test-IsRccuRecoveryPath $childDir.FullName) { continue }
                if (($childDir.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
                $childPath = [System.IO.Path]::GetFullPath($childDir.FullName).TrimEnd('\')
                if ($knownSearchRoots.Contains($childPath)) { continue }
                $recognizedCategory = Get-RccuCanonicalMediaDirectory $childDir.Name
                if ($null -ne $recognizedCategory) {
                    if ($knownSearchRoots.Add($childPath)) { [void]$searchRoots.Add($childDir) }
                    # This whole subtree will be traversed by the media pass.
                    continue
                }
                [void]$directoryDiscoveryStack.Push($childDir)
            }
        }
        catch {
            $message = "Media-directory discovery could not enumerate '$($discoveryDir.FullName)': $($_.Exception.Message)"
            [void]$discoveryErrors.Add($message)
            Write-Host "WARNING: $message"
        }
    }
    if ($discoveryErrors.Count -gt 0) { throw "Media discovery is incomplete; refusing to classify media or repair XML. $($discoveryErrors.Count) directory-enumeration error(s) occurred." }
    if ($searchRoots.Count -eq 0) { return @() }

    $stack = New-Object System.Collections.Generic.Stack[System.IO.DirectoryInfo]
    foreach ($sr in @($searchRoots)) { [void]$stack.Push($sr) }
    while ($stack.Count -gt 0) {
        $dir = $stack.Pop()
        if ($null -eq $dir -or (Test-IsRccuRecoveryPath $dir.FullName)) { continue }
        $category = $null
        $cursor = $dir
        while ($null -ne $cursor) {
            $canonical = Get-RccuCanonicalMediaDirectory $cursor.Name
            if ($null -ne $canonical) { $category = $canonical; break }
            if ($cursor.FullName.TrimEnd('\') -ieq $Root.TrimEnd('\')) { break }
            if ($cursor.FullName.TrimEnd('\') -ieq $mediaRoot.TrimEnd('\')) { break }
            $cursor = $cursor.Parent
        }
        try {
            foreach ($file in $dir.EnumerateFiles()) {
                if ((Test-IsRccuRecoveryPath $file.FullName) -or (Test-IsRccuGeneratedArtifact $file) -or ($file.Extension -ieq '.m3u')) { continue }
                $suffixCategory = Get-RccuMediaDestinationFromFilename $file.Name
                $fileCategory = $category
                # media/images is RetroBat's catch-all directory, so an explicit
                # filename role such as -marquee, -video, or -thumb is stronger
                # evidence than the generic folder.  A specialized canonical
                # directory remains authoritative because Stage 4 first applies
                # explicit gamelist.xml references before suffix fallback.
                if ($null -ne $suffixCategory -and ($null -eq $fileCategory -or $fileCategory -eq 'images')) {
                    $fileCategory = $suffixCategory
                }
                if ($null -eq $fileCategory) { $fileCategory = Get-RccuMediaCategoryFromExtension $file.Extension }
                if ($null -eq $fileCategory) { continue }
                [void]$result.Add([PSCustomObject]@{ File=$file; Category=$fileCategory; Tag=$MediaTagMap[$fileCategory]; RelativePath=(Get-RelativePath $Root $file.FullName) })
            }
        }
        catch {
            $message = "Media-file discovery could not enumerate '$($dir.FullName)': $($_.Exception.Message)"
            [void]$discoveryErrors.Add($message)
            Write-Host "WARNING: $message"
        }
        try {
            foreach ($child in $dir.EnumerateDirectories()) {
                if (Test-IsRccuRecoveryPath $child.FullName) { continue }
                if (($child.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
                [void]$stack.Push($child)
            }
        }
        catch {
            $message = "Media subdirectory discovery could not enumerate '$($dir.FullName)': $($_.Exception.Message)"
            [void]$discoveryErrors.Add($message)
            Write-Host "WARNING: $message"
        }
    }
    if ($discoveryErrors.Count -gt 0) { throw "Media discovery is incomplete; refusing to classify media or repair XML. $($discoveryErrors.Count) file/directory enumeration error(s) occurred." }
    return @($result | Sort-Object RelativePath -Unique)
}

function Test-RccuAuthoritativeSourceDirectoryName {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) { return $false }

    foreach ($pattern in $RccuAuthoritativeSourceDirectoryPatterns) {
        if ($Name -match $pattern) {
            return $true
        }
    }

    return $false
}

function Get-RccuSourceDirectoryIdentities {
    # Return directory identities as lightweight game/source objects.  The
    # directory name is intentionally authoritative; we do not invent a
    # different title from an arbitrary file contained inside it.
    $result = New-Object System.Collections.ArrayList

    $directories = @(
        Get-ChildItem -LiteralPath $Root -Directory -Recurse -ErrorAction SilentlyContinue |
        Where-Object {
            -not (Test-IsRccuRecoveryPath $_.FullName) -and
            -not ($MediaTagMap.ContainsKey($_.Name.ToLowerInvariant())) -and
            (Test-RccuAuthoritativeSourceDirectoryName $_.Name)
        }
    )

    foreach ($dir in $directories) {
        [void]$result.Add(
            [PSCustomObject]@{
                Name = $dir.Name
                BaseName = $dir.Name
                FullName = $dir.FullName
                IsDirectoryIdentity = $true
                SourceDirectory = $dir
            }
        )
    }

    return @($result | Sort-Object FullName -Unique)
}

function Get-RccuIdentityStrictKey {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) { return "" }

    # Directory identities are names, not paths.  Do not send them through
    # Path.GetFileNameWithoutExtension because collection names can contain
    # characters that .NET treats as path syntax.
    return (($Name -replace '\s{2,}',' ').Trim().ToLowerInvariant())
}

function Get-MediaBaseName {
    param(
        [System.IO.FileInfo]$File
    )

    $name = $File.BaseName

    foreach ($suffix in $IgnoredSuffixes) {
        if ($name.ToLowerInvariant().EndsWith($suffix)) {
            $name = $name.Substring(0,$name.Length - $suffix.Length)
            break
        }
    }

    # Media files normally use a hyphen before the media role.  Keep that
    # convention strict so titles such as "Back" or "Cover" are not damaged.
    # The two known exceptions below are supported because some collections
    # contain videos/manuals named "Game Namevideo.mp4" / "Game Namemanual.pdf".
    # Use the shared role suffix map so Stage 5 duplicate grouping and Stages
    # 3/10/11 agree on where a media filename's role suffix begins.
    foreach ($suffix in ($RccuMediaFilenameSuffixMap.Keys | Sort-Object Length -Descending)) {
        if ($name.EndsWith($suffix, [System.StringComparison]::OrdinalIgnoreCase)) {
            $name = $name.Substring(0,$name.Length - $suffix.Length)
            break
        }
    }

    # Explicitly support the known no-hyphen forms where the game title is
    # immediately followed by the media role, e.g. "Game (USA)video.mp4".
    # Requiring the title to end in ')' prevents legitimate titles ending in
    # words such as "Manual" or "Video" from being stripped accidentally.
    foreach ($suffix in @('video','manual')) {
        if ($name -match "\)$suffix$") {
            $name = $name.Substring(0,$name.Length - $suffix.Length).TrimEnd(' ','-','_')
            break
        }
    }

    # Numbered media pages/shots are part of the game title, not a different
    # game.  Collections commonly contain forms such as:
    #   "Mario 3-01.jpg"
    #   "Mario 3-011.jpg"
    #   "Mario 3-02.jpg"
    # Also tolerate whitespace before the sequence marker and repeated markers.
    # Strip only a trailing hyphen + 2 or more digits so normal title numbers
    # such as "Mario 3" remain untouched.
    do {
        $oldNumberedName = $name
        $name = $name -replace '\s*-\s*\d{2,}$',''
    } while ($name -ne $oldNumberedName)

    # Strip trailing release/dump metadata from the media matching key.
    # This is deliberately broader than a fixed list because TOSEC-style
    # collections use many flags: [m ...], [f ...], [cr ...], [beta], [v1.01],
    # etc.  A trailing square-bracket group is metadata for this collection.
    # This changes the matching key only; the physical filename is untouched.
    do {
        $oldMetaName = $name

        # First remove trailing square-bracket metadata, including stacked tags.
        $name = $name -replace '\s*\[[^\]]*\]\s*$',''

        # Then remove trailing parenthesized release/format flags.  Preserve
        # ANY parenthesized group containing DISC or DISK because those identify
        # a disc/disk and can be significant to the actual game identity.
        # Remove common flag-like groups such as (AGA), (SW), (SW-R), (PD),
        # (FW), (M4), (PL), and (preview), but do not remove descriptive groups
        # such as (Burlock, Craig) or (1995).
        # Do not treat a known region suffix such as (USA) as a TOSEC flag.
        # The generic short-uppercase rule used to turn "H.E.R.O. (USA)" into
        # "H.E.R.O.", so exact media filenames could never match their ROMs.
        $isRegionQualifier = $name -match '(?i)\s*\((?:USA|U|Europe|EUR|World|Japan|J|Korea|K|Australia|Asia|Canada|France|Germany|Spain|Italy|Brazil)\)\s*$'
        if ($name -notmatch '\s*\([^)]*\b(?:disc|disk)\b[^)]*\)\s*$') {
            if (-not $isRegionQualifier) {
                $name = $name -creplace '\s*\([A-Z][A-Z0-9-]{0,7}\)\s*$',''
            }
            $name = $name -replace '\s*\((?:preview|demo|sample|beta|proto(?:type)?)\)\s*$',''
        }

        # Manuals and some other supplied media use a filename-only region
        # suffix such as "_(eu)" or "_(us)".  It is not part of the game key.
        $name = $name -replace '[ _-]+\((?:eu|us|uk|sp|de|fr|it|es|pt|nl|se|no|dk|fi|cus)\)\s*$',''

        $name = $name.Trim(' ','.','-','_')
    } while ($name -ne $oldMetaName)

    # Strict media key: preserve region/revision information.  This lets
    # "Game (USA)-image.png" prefer "Game (USA).xip" over every regional copy.
    return ($name -replace '\s{2,}',' ').Trim().ToLowerInvariant()
}

function Get-XmlReferencedFileKeys {
    param(
        [xml]$Xml
    )

    $referenced = @{}

    if ($null -eq $Xml -or $null -eq $Xml.DocumentElement) {
        return $referenced
    }

    foreach ($game in @(Get-XmlGameNodes $Xml)) {
        foreach ($child in @($game.ChildNodes)) {
            if ($child.NodeType -ne [System.Xml.XmlNodeType]::Element) {
                continue
            }

            $value = ([string]$child.InnerText).Trim()
            if ([string]::IsNullOrWhiteSpace($value)) {
                continue
            }

            try {
                $resolved = Resolve-XmlPath $value
                if ($null -ne $resolved -and (Test-Path -LiteralPath $resolved -PathType Leaf)) {
                    $key = [System.IO.Path]::GetFullPath($resolved).TrimEnd('\').ToLowerInvariant()
                    $referenced[$key] = $true
                }
            }
            catch {
                # An invalid/non-file XML value is not a physical reference.
            }
        }
    }

    return $referenced
}

function Get-RccuMediaTitleKey {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) { return "" }

    # Accept both complete filenames and already-extensionless title stems.
    # Only recognized extensions are stripped; dots inside game titles such
    # as "J.League" and "Vol. 1" must remain part of the identity.
    $n = Get-RccuNameWithoutKnownExtension ([string]$Name)

    do {
        $old = $n
        $n = $n -replace '\s*-\s*\d{2,}$',''
        $n = $n -replace '\s*\[[^\]]*\]\s*$',''
        $n = $n -replace '[ _-]+\((?:eu|us|uk|sp|de|fr|it|es|pt|nl|se|no|dk|fi|cus)\)\s*$',''
        $n = $n -replace '\s*\([^)]*\)\s*$',''
        $n = $n.Trim(' ','.','-','_')
    } while ($n -ne $old)

    $n = $n.ToLowerInvariant()
    $n = $n -replace '[^\p{L}\p{N}]+',' '
    $n = $n -replace '\s+',' '
    return $n.Trim()
}


function Get-RccuStrictMediaMatchKey {
    param([AllowNull()][string]$Name)
    if ([string]::IsNullOrWhiteSpace($Name)) { return '' }

    # Strict key keeps meaningful region/revision qualifiers (USA, Japan,
    # version digits, etc.) so an exact variant wins before broad normalization.
    # Strip an extension only when it is a known game/media file extension;
    # this avoids truncating dotted titles such as "Game 1.0.1".
    $n = [string]$Name
    try { $n = [System.IO.Path]::GetFileName($n) } catch { }
    $n = $n -replace '(?i)\.(?:chd|iso|cue|bin|zip|7z|rar|rom|nes|sfc|smc|gba|gbc|gb|n64|z64|v64|cdi|gdi|wbfs|rvz|wia|gcm|iso|xiso|pbp|pkg|elf|dol|wad|cia|3ds|nds|nsp|xci|a52|a78|png|jpe?g|webp|bmp|gif|tiff?|pdf|mp4|m4v|mkv|avi|mov|webm|mpg|mpeg|flv|ogv)$',''
    do {
        $old = $n
        # Media page sequences have already been stripped by Get-MediaBaseName.
        # Do not strip -01 from the source title here: it may be a real title.
        # Square-bracket release metadata is removed, while parenthesized
        # regional qualifiers remain part of the strict identity.
        $n = $n -replace '\s*\[[^\]]*\]\s*$',''
        $n = $n.Trim(' ','.','-','_')
    } while ($n -ne $old)

    return (($n -replace '\s{2,}',' ').Trim().ToLowerInvariant())
}

function Get-RccuSourceIdentityKey {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) { return "" }

    # This helper is also called with extensionless media stems, so use the
    # recognized-extension stripper rather than treating title periods as
    # extension separators.
    $n = Get-RccuNameWithoutKnownExtension ([string]$Name)

    # This key is deliberately more aggressive than the normal media key.
    # It is used only as a late fallback for MSU/MD+ collections where the
    # directory name identifies the game but media filenames contain the
    # release/source provider instead of the game title.
    do {
        $old = $n

        # Remove common MSU / MD+ source descriptors.
        $n = $n -replace '(?i)\bmsu(?:[- _]?md)?\b',' '
        $n = $n -replace '(?i)(?<![\p{L}\p{N}])md\+(?![\p{L}\p{N}])',' '
        $n = $n -replace '(?i)\bcd\b',' '
        $n = $n -replace '(?i)\b(?:mametiny|mameTiny|emulator)\b',' '
        $n = $n -replace '(?i)\barcadetv\b',' '
        $n = $n -replace '(?i)\bfullgamezone\b',' '
        $n = $n -replace '(?i)\bwcheat\b',' '
        $n = $n -replace '(?i)\bv\d+(?:\.\d+)*\b',' '
        $n = $n -replace '(?i)\b(?:version|ver)\s*\d+(?:\.\d+)*\b',' '

        # Common descriptive media/release tags that are not part of the
        # underlying game identity. Disk/Disc groups remain protected.
        if ($n -notmatch '(?i)\([^)]*\b(?:disc|disk)\b[^)]*\)\s*$') {
            $n = $n -replace '(?i)\s*\((?:arcade|arranged|symphony\s+ost|ps2\s+arranged|remake\s+ost|ost)\)\s*$',''
        }
        $n = $n -replace '(?i)\b(?:arcade|arranged|symphony\s+ost|ps2\s+arranged|remake\s+ost)\b',' '
        $n = $n -replace '\[[^\]]*\]',' '
        $n = $n -replace '[^\p{L}\p{N}]+',' '
        $n = $n -replace '\s+',' '
        $n = $n.Trim()
    } while ($n -ne $old)

    return $n.ToLowerInvariant()
}

function Get-RccuInitialismKey {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) { return "" }

    # Keep the original spelling long enough to recognize compact aliases such
    # as aofcd / rr2cd / tje2cd.  Get-RccuSourceIdentityKey intentionally removes
    # standalone CD tokens, so that information cannot be recovered afterward.
    $original = [string]$Name
    try {
        $original = [System.IO.Path]::GetFileNameWithoutExtension($original)
    }
    catch {
        $lastDot = $original.LastIndexOf('.')
        if ($lastDot -gt 0) { $original = $original.Substring(0,$lastDot) }
    }

    $sourceKey = Get-RccuSourceIdentityKey $original
    if ([string]::IsNullOrWhiteSpace($sourceKey)) { return "" }

    # Direct compact-alias form: aofcd, rr2cd, tje2cd.
    # This is deliberately only a late fallback and still has to resolve to
    # exactly one game/source file before it is accepted.
    $compact = ($sourceKey -replace '[^\p{L}\p{N}]','').ToLowerInvariant()
    if ($compact -match '^(?<body>[a-z][a-z0-9]*?)(?:cd)$' -and $compact.Length -gt 2) {
        return $compact
    }

    # Compact initialism catches normal curated names such as
    # Art of Fighting CD -> aofcd and Road Rash 2 CD -> rr2cd.
    $tokens = @($sourceKey -split '\s+' | Where-Object { $_ -ne '' })
    # A one-token title has no meaningful initialism. Keep the explicit compact
    # CD alias case above (aofcd/rr2cd/tje2cd), but do not collapse arbitrary
    # single words to their first letter (e.g. Sex -> S -> spaceii).
    if ($tokens.Count -lt 2) { return "" }

    $letters = New-Object System.Collections.ArrayList
    foreach ($token in $tokens) {
        if ($token -match '^\d+$') {
            [void]$letters.Add($token)
        }
        elseif ($token -ieq 'cd') {
            [void]$letters.Add('cd')
        }
        else {
            [void]$letters.Add($token.Substring(0,1))
        }
    }
    return (($letters -join '') -replace '[^\p{L}\p{N}]','').ToLowerInvariant()
}

function Get-RccuPunctuationInsensitiveKey {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) { return "" }

    # Start from RCCU's existing conservative normalization so release/region
    # metadata is handled exactly as before.  Then remove punctuation ONLY.
    # Letters and numbers are deliberately retained, so 2.1 != 21 and
    # Game 3 != Game.
    $n = Get-NormalName $Name
    if ([string]::IsNullOrWhiteSpace($n)) { return "" }

    $n = $n -replace "[^\p{L}\p{N}]+", " "
    $n = $n -replace '\s+', ' '
    return $n.Trim().ToLowerInvariant()
}

# ============================================================
# STAGE 11 - MEDIA AUDIT
# ============================================================

function Get-RccuMediaAuditFingerprint {
    param(
        [System.IO.FileInfo[]]$GameFiles,
        $MediaFiles,
        [xml]$AuditXml
    )

    # Fingerprint only data that can affect Stage 11 matching: physical game
    # files, physical media and their directory-derived tags, plus XML game
    # names/paths and the source files those paths resolve to. Do NOT hash the
    # entire XML document: Stage 12 is expected to add/repair media tags after
    # Stage 11, and those downstream edits must not invalidate the audit cache.
    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($gameFile in @($GameFiles | Sort-Object FullName)) {
        if ($null -eq $gameFile) { continue }
        [void]$parts.Add(('G|{0}|{1}|{2}' -f (Get-RelativePath $Root $gameFile.FullName).ToLowerInvariant(), $gameFile.Length, $gameFile.LastWriteTimeUtc.Ticks))
    }
    foreach ($mediaItem in @($MediaFiles | Sort-Object { $_.File.FullName })) {
        if ($null -eq $mediaItem -or $null -eq $mediaItem.File) { continue }
        $f = $mediaItem.File
        [void]$parts.Add(('M|{0}|{1}|{2}|{3}' -f (Get-RelativePath $Root $f.FullName).ToLowerInvariant(), $f.Length, $f.LastWriteTimeUtc.Ticks, [string]$mediaItem.Tag))
    }
    if ($null -ne $AuditXml -and $null -ne $AuditXml.DocumentElement) {
        foreach ($xmlGame in @(Get-XmlGameNodes $AuditXml)) {
            $xmlPathText = ([string](Get-XmlNodeText $xmlGame 'path')).Trim()
            $xmlNameText = ([string](Get-XmlNodeText $xmlGame 'name')).Trim()
            [void]$parts.Add(('XN|{0}|{1}' -f $xmlPathText.Replace('\','/').ToLowerInvariant(), $xmlNameText.ToLowerInvariant()))
            if ([string]::IsNullOrWhiteSpace($xmlPathText)) { continue }
            try {
                $xmlFull = Resolve-XmlPath $xmlPathText
                if ($xmlFull -and (Test-Path -LiteralPath $xmlFull -PathType Leaf)) {
                    $xmlFile = Get-Item -LiteralPath $xmlFull -ErrorAction Stop
                    [void]$parts.Add(('GX|{0}|{1}|{2}' -f (Get-RelativePath $Root $xmlFile.FullName).ToLowerInvariant(), $xmlFile.Length, $xmlFile.LastWriteTimeUtc.Ticks))
                }
            } catch { }
        }
    }
    $payload = [string]::Join("`n", @($parts | Sort-Object))
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
        return ([System.BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
    }
    finally { $sha.Dispose() }
}

function Test-RccuLegacyStage10SnapshotAfterXmlRepair {
    param($Snapshot, $GameFiles, $MediaFiles, [xml]$AuditXml)

    # Backward compatibility for schema-11 Stage 11 snapshots created before
    # Stage 12 repaired the XML. Reuse only when every classified media path and
    # game path still exists, the full physical inventories match those saved
    # classifications, the XML still lists the same source paths, and the XML
    # timestamp is closely tied to the completed Stage 12 sidecar. This avoids
    # treating unrelated/manual XML edits as an expected downstream repair.
    try {
        $stage12SidecarPath = Join-Path $Root '000-Stage_12_Results.rccu'
        if (-not (Test-Path -LiteralPath $stage12SidecarPath -PathType Leaf)) { return $false }
        $xmlInfo = Get-Item -LiteralPath $TestXml -ErrorAction Stop
        $stage12SidecarInfo = Get-Item -LiteralPath $stage12SidecarPath -ErrorAction Stop
        if ([Math]::Abs(($xmlInfo.LastWriteTimeUtc - $stage12SidecarInfo.LastWriteTimeUtc).TotalSeconds) -gt 180) { return $false }

        $savedMedia = @{}
        $savedGames = @{}
        foreach ($item in @($Snapshot.Recognized)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$item.Media)) { $savedMedia[([string]$item.Media).Replace('\','/').TrimStart('./').ToLowerInvariant()] = $true }
            if (-not [string]::IsNullOrWhiteSpace([string]$item.Game)) { $savedGames[([string]$item.Game).Replace('\','/').TrimStart('./').ToLowerInvariant()] = $true }
        }
        foreach ($item in @($Snapshot.Unmatched)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$item)) { $savedMedia[([string]$item).Replace('\','/').TrimStart('./').ToLowerInvariant()] = $true }
        }
        foreach ($item in @($Snapshot.Ambiguous)) {
            if (-not [string]::IsNullOrWhiteSpace([string]$item.Media)) { $savedMedia[([string]$item.Media).Replace('\','/').TrimStart('./').ToLowerInvariant()] = $true }
            foreach ($game in @($item.Games)) { if (-not [string]::IsNullOrWhiteSpace([string]$game)) { $savedGames[([string]$game).Replace('\','/').TrimStart('./').ToLowerInvariant()] = $true } }
        }

        $currentMedia = @{}
        foreach ($item in @($MediaFiles)) {
            if ($null -eq $item -or $null -eq $item.File) { continue }
            $key = (Get-RelativePath $Root $item.File.FullName).Replace('\','/').TrimStart('./').ToLowerInvariant()
            $currentMedia[$key] = $true
        }
        if ($savedMedia.Count -ne $currentMedia.Count) { return $false }
        foreach ($key in $currentMedia.Keys) { if (-not $savedMedia.ContainsKey($key)) { return $false } }

        $currentGames = @{}
        foreach ($game in @($GameFiles)) {
            if ($null -eq $game) { continue }
            $key = (Get-RelativePath $Root $game.FullName).Replace('\','/').TrimStart('./').ToLowerInvariant()
            $currentGames[$key] = $true
        }
        if ($savedGames.Count -ne $currentGames.Count) { return $false }
        foreach ($key in $currentGames.Keys) { if (-not $savedGames.ContainsKey($key)) { return $false } }

        $xmlGames = @{}
        foreach ($xmlGame in @(Get-XmlGameNodes $AuditXml)) {
            $pathText = Get-XmlNodeText $xmlGame 'path'
            if ([string]::IsNullOrWhiteSpace($pathText)) { continue }
            try {
                $full = Resolve-XmlPath $pathText
                if ($full -and (Test-Path -LiteralPath $full -PathType Leaf)) {
                    $key = (Get-RelativePath $Root $full).Replace('\','/').TrimStart('./').ToLowerInvariant()
                    $xmlGames[$key] = $true
                }
            } catch { }
        }
        if ($xmlGames.Count -ne $savedGames.Count) { return $false }
        foreach ($key in $xmlGames.Keys) { if (-not $savedGames.ContainsKey($key)) { return $false } }
        return $true
    } catch { return $false }
}

function Test-RccuWeakSingleWordInitialismAssociation {
    param([string]$GameName,[string]$MediaName)
    if ([string]::IsNullOrWhiteSpace($GameName) -or [string]::IsNullOrWhiteSpace($MediaName)) { return $false }
    $gameKey = Get-RccuMediaTitleKey $GameName
    $mediaKey = Get-RccuMediaTitleKey $MediaName
    if ([string]::IsNullOrWhiteSpace($gameKey) -or [string]::IsNullOrWhiteSpace($mediaKey)) { return $false }
    if ($gameKey -ieq $mediaKey) { return $false }
    $gameTokens = @($gameKey -split '\s+' | Where-Object { $_ -ne '' })
    $mediaTokens = @($mediaKey -split '\s+' | Where-Object { $_ -ne '' })
    if ($gameTokens.Count -ne 1 -or $mediaTokens.Count -ne 1) { return $false }
    return ($gameTokens[0].Substring(0,1) -ieq $mediaTokens[0].Substring(0,1))
}

function Remove-RccuWeakInitialismXmlReferences {
    param([xml]$Xml,[string]$LogPath,$LegacySnapshot,[System.Collections.IList]$LogLines)
    if ($null -eq $Xml) { return 0 }
    # Only migrate an existing XML reference when the previous audit explicitly
    # recorded that exact media/game pair as INITIALISM. This avoids removing
    # legitimate hand-curated artwork merely because its filename differs.
    $legacyInitialismPairs = @{}
    foreach ($record in @($LegacySnapshot.Recognized)) {
        if ([string]$record.MatchType -ine 'INITIALISM') { continue }
        $mediaKey = ([string]$record.Media -replace '\\','/').TrimStart('./').ToLowerInvariant()
        $gameKey = ([string]$record.Game -replace '\\','/').TrimStart('./').ToLowerInvariant()
        if (-not [string]::IsNullOrWhiteSpace($mediaKey) -and -not [string]::IsNullOrWhiteSpace($gameKey)) {
            $legacyInitialismPairs[($gameKey + '|' + $mediaKey)] = $true
        }
    }
    if ($legacyInitialismPairs.Count -eq 0) { return 0 }
    $removed = 0
    foreach ($gameNode in @(Get-XmlGameNodes $Xml)) {
        $gameName = Get-XmlNodeText $gameNode 'name'
        if ([string]::IsNullOrWhiteSpace($gameName)) {
            $gamePath = Get-XmlNodeText $gameNode 'path'
            if (-not [string]::IsNullOrWhiteSpace($gamePath)) {
                $gameName = [System.IO.Path]::GetFileNameWithoutExtension(($gamePath -replace '/', '\'))
            }
        }
        foreach ($child in @($gameNode.ChildNodes)) {
            if ($child.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
            if ($child.LocalName -in @('path','name','desc','rating','releasedate','developer','publisher','genre','players','playcount','lastplayed','favorite','kidgame')) { continue }
            $value = ([string]$child.InnerText).Trim()
            if ([string]::IsNullOrWhiteSpace($value)) { continue }
            try {
                $full = Resolve-XmlPath $value
                if ([string]::IsNullOrWhiteSpace($full) -or -not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }
                $mediaName = [System.IO.Path]::GetFileNameWithoutExtension($full)
                if (-not (Test-RccuWeakSingleWordInitialismAssociation -GameName $gameName -MediaName $mediaName)) { continue }
                $gamePathValue = Get-XmlNodeText $gameNode 'path'
                $gameFullPath = $null
                try { if (-not [string]::IsNullOrWhiteSpace($gamePathValue)) { $gameFullPath = Resolve-XmlPath $gamePathValue } } catch { $gameFullPath = $null }
                if ([string]::IsNullOrWhiteSpace($gameFullPath)) { continue }
                $gameRelative = (Get-RelativePath $Root $gameFullPath).Replace('\','/').TrimStart('./').ToLowerInvariant()
                $mediaRelative = (Get-RelativePath $Root $full).Replace('\','/').TrimStart('./').ToLowerInvariant()
                $legacyPairKey = $gameRelative + '|' + $mediaRelative
                if (-not $legacyInitialismPairs.ContainsKey($legacyPairKey)) { continue }
                [void]$gameNode.RemoveChild($child)
                $removed++
                $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | REMOVED WEAK LEGACY MEDIA ASSOCIATION | GAME=$gameName | TAG=<$($child.LocalName)> | PATH=$value | REASON=Legacy single-word initialism was not a valid match; physical media left in place for unmatched review"
                if (-not [string]::IsNullOrWhiteSpace($LogPath)) { Add-Content -LiteralPath $LogPath -Value $line }
                elseif ($null -ne $LogLines) { [void]$LogLines.Add($line) }
                Write-Host "Removed weak legacy XML media association: $gameName <$($child.LocalName)> -> $value (file preserved for review)."
            } catch {
                # Fail closed: if a path cannot be safely resolved, leave it alone.
            }
        }
    }
    return $removed
}

function Invoke-MediaAudit {

    param(
        [xml]$RepairXml
    )

    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 11 - MEDIA AUDIT"
    Write-Host "============================================================"

    # Do not create/overwrite the Stage 11 report until the old report and
    # sidecar have been checked. Otherwise this run can make its own report
    # appear to be evidence of previous results.
    $legacyCleanupLogLines = New-Object System.Collections.ArrayList

    # Clean legacy false matches in the working TEST XML before the snapshot
    # fingerprint or protected-media inventory is computed. Never touch the
    # real gamelist.xml here; the physical image remains available for review.
    $legacySnapshotForCleanup = Read-RccuStageSidecar 11
    $legacyWeakRefsRemoved = Remove-RccuWeakInitialismXmlReferences -Xml $RepairXml -LegacySnapshot $legacySnapshotForCleanup -LogLines $legacyCleanupLogLines
    if ($legacyWeakRefsRemoved -gt 0) {
        Save-XmlSafe $RepairXml $TestXml
        Write-Host "Removed $legacyWeakRefsRemoved legacy weak-initialism XML reference(s); source media was not deleted."
    }

    # Compute the same inventory/fingerprint used for import validation before
    # showing any prompt. Stale snapshots should fall straight through to a scan.
    $cachedGameFiles = @(Get-GameFiles)
    $cachedMediaFiles = @(Get-MediaFiles)
    $currentFingerprint = Get-RccuMediaAuditFingerprint $cachedGameFiles $cachedMediaFiles $RepairXml
    $stage11PreviousValidator = {
        param($data)
        $rootMatches = ([string]$data.Root -ieq [string]$Root)
        $fingerprintMatches = (-not [string]::IsNullOrWhiteSpace([string]$data.Fingerprint)) -and ([string]$data.Fingerprint -eq $currentFingerprint)
        $current = $rootMatches -and ([int]$data.MatchSchema -eq 13) -and $fingerprintMatches
        if (-not $current -and $rootMatches -and ([int]$data.MatchSchema -eq 11)) {
            $current = Test-RccuLegacyStage10SnapshotAfterXmlRepair -Snapshot $data -GameFiles $cachedGameFiles -MediaFiles $cachedMediaFiles -AuditXml $RepairXml
        }
        return [bool]$current
    }.GetNewClosure()
    $previousChoice = Invoke-RccuStagePreviousDecision 11 -Validator $stage11PreviousValidator

    # Only now replace the report. The previous report has already been used
    # for the import decision, and cleanup notes are preserved in the new log.
    Set-Content -LiteralPath $MediaLog -Value "RCCU Stage 11 - Media Audit - $(Get-Date)"
    Add-Content -LiteralPath $MediaLog -Value "System root: $Root"
    Add-Content -LiteralPath $MediaLog -Value "Working XML: $TestXml"
    Add-Content -LiteralPath $MediaLog -Value "Matching schema: 13"
    Add-Content -LiteralPath $MediaLog -Value ""
    foreach ($cleanupLine in @($legacyCleanupLogLines)) { Add-Content -LiteralPath $MediaLog -Value ([string]$cleanupLine) }

    if ($previousChoice -eq 'YES') {
        $snap = Read-RccuStageSidecar 11
        if ($snap) {
            # The sidecar was fingerprint-validated before the import prompt.
            # Recheck on read to guard against changes between the prompt and use.
            $rootMatches = ([string]$snap.Root -ieq [string]$Root)
            $fingerprintMatches = (-not [string]::IsNullOrWhiteSpace([string]$snap.Fingerprint)) -and ([string]$snap.Fingerprint -eq $currentFingerprint)
            $snapshotIsCurrent = $rootMatches -and ([int]$snap.MatchSchema -eq 13) -and $fingerprintMatches
            if (-not $snapshotIsCurrent -and $rootMatches -and ([int]$snap.MatchSchema -eq 11)) {
                $snapshotIsCurrent = Test-RccuLegacyStage10SnapshotAfterXmlRepair -Snapshot $snap -GameFiles $cachedGameFiles -MediaFiles $cachedMediaFiles -AuditXml $RepairXml
                if ($snapshotIsCurrent) {
                    Write-Host 'Reusing legacy Stage 11 results: physical game/media inventories match, and the XML timestamp corresponds to Stage 12 repair.'
                }
            }

            if ($snapshotIsCurrent) {
                $gameMap = @{}
                foreach ($g in $cachedGameFiles) { $gameMap[(Get-RelativePath $Root $g.FullName).ToLowerInvariant()] = $g }
                $mediaMap = @{}
                foreach ($m in $cachedMediaFiles) { $mediaMap[(Get-RelativePath $Root $m.File.FullName).ToLowerInvariant()] = $m }
                $recognized = New-Object System.Collections.ArrayList
                $unmatched = New-Object System.Collections.ArrayList
                $ambiguous = New-Object System.Collections.ArrayList
                foreach ($it in @($snap.Recognized)) {
                    $mk = [string]$it.Media; $gk = [string]$it.Game
                    if ($mediaMap.ContainsKey($mk.ToLowerInvariant())) {
                        $cachedGame = $null
                        if ($gameMap.ContainsKey($gk.ToLowerInvariant())) {
                            $cachedGame = $gameMap[$gk.ToLowerInvariant()]
                        }
                        else {
                            # XML can reference a valid game/source file below a
                            # subdirectory. Restore it by its exact relative path.
                            $cachedGamePath = Join-Path $Root $gk
                            if (Test-Path -LiteralPath $cachedGamePath -PathType Leaf) {
                                try { $cachedGame = Get-Item -LiteralPath $cachedGamePath -ErrorAction Stop } catch { $cachedGame = $null }
                            }
                        }
                        if ($null -ne $cachedGame) {
                            [void]$recognized.Add([pscustomobject]@{Media=$mediaMap[$mk.ToLowerInvariant()];Game=$cachedGame;MatchType=[string]$it.MatchType})
                        }
                    }
                }
                foreach ($it in @($snap.Unmatched)) {
                    $mk = [string]$it
                    if ($mediaMap.ContainsKey($mk.ToLowerInvariant())) { [void]$unmatched.Add($mediaMap[$mk.ToLowerInvariant()]) }
                }
                foreach ($it in @($snap.Ambiguous)) {
                    $mk = [string]$it.Media
                    if ($mediaMap.ContainsKey($mk.ToLowerInvariant())) {
                        $games = @()
                        foreach ($gk in @($it.Games)) { if ($gameMap.ContainsKey(([string]$gk).ToLowerInvariant())) { $games += $gameMap[([string]$gk).ToLowerInvariant()] } }
                        if ($games.Count -gt 1) { [void]$ambiguous.Add([pscustomobject]@{Media=$mediaMap[$mk.ToLowerInvariant()];Games=$games}) }
                    }
                }
                Write-Host "Imported verified Stage 11 audit: Recognized=$($recognized.Count), Unmatched=$($unmatched.Count), Needs Review=$($ambiguous.Count). Disk inventory and XML fingerprint match."
                Add-Content -LiteralPath $MediaLog -Value "DATA SOURCE: VERIFIED PREVIOUS STAGE 11 RESULTS"
                Add-Content -LiteralPath $MediaLog -Value "Recognized: $($recognized.Count)"
                Add-Content -LiteralPath $MediaLog -Value "Unmatched: $($unmatched.Count)"
                Add-Content -LiteralPath $MediaLog -Value "Needs Review: $($ambiguous.Count)"
                Add-Content -LiteralPath $MediaLog -Value ""
                Add-Content -LiteralPath $MediaLog -Value "RECOGNIZED MEDIA:"
                foreach ($item in @($recognized)) { Add-Content -LiteralPath $MediaLog -Value ("  MATCH | GAME={0} | MEDIA={1} | TYPE={2}" -f (Get-RelativePath $Root $item.Game.FullName),(Get-RelativePath $Root $item.Media.File.FullName),$item.MatchType) }
                Add-Content -LiteralPath $MediaLog -Value ""
                Add-Content -LiteralPath $MediaLog -Value "UNMATCHED MEDIA:"
                foreach ($item in @($unmatched)) { Add-Content -LiteralPath $MediaLog -Value ("  UNMATCHED | MEDIA={0}" -f (Get-RelativePath $Root $item.File.FullName)) }
                Add-Content -LiteralPath $MediaLog -Value ""
                Add-Content -LiteralPath $MediaLog -Value "NEEDS REVIEW:"
                foreach ($item in @($ambiguous)) { Add-Content -LiteralPath $MediaLog -Value ("  NEEDS REVIEW | MEDIA={0} | CANDIDATE GAMES={1}" -f (Get-RelativePath $Root $item.Media.File.FullName),(@($item.Games | ForEach-Object { Get-RelativePath $Root $_.FullName }) -join '; ')) }
                Update-Stage 11 100 "Imported verified media audit. Recognized $($recognized.Count), unmatched $($unmatched.Count), needs review $($ambiguous.Count)."
                return [PSCustomObject]@{Deleted=@();Unmatched=@($unmatched);Ambiguous=@($ambiguous);Recognized=@($recognized)}
            }
            Write-Host 'Previous Stage 11 results are stale or use an older matching schema. Re-running media matching against current files and XML.'
        }
        else {
            Write-Host 'Previous Stage 11 report found, but no reusable media classification snapshot is available. Running a fresh audit.'
        }
    }

    $gameFiles = @(Get-GameFiles)
    $mediaFiles = @(Get-MediaFiles)

    # --------------------------------------------------------
    # PROTECT EVERY PHYSICAL FILE REFERENCED BY THE WORKING XML
    # --------------------------------------------------------
    # The XML tag name is deliberately irrelevant here.  Manuals, PDFs,
    # custom media tags, maps, screenshots, videos, and future RetroBat tags
    # are all protected when their XML value resolves to an existing file.
    # --------------------------------------------------------
    $xmlReferencedMedia = Get-XmlReferencedFileKeys $RepairXml

    Write-Host "XML-referenced media protected from abandonment: $($xmlReferencedMedia.Count)"

    Write-Host "Actual game/source files: $($gameFiles.Count)"
    Write-Host "Recognized media files: $($mediaFiles.Count)"
    if ($mediaFiles.Count -gt 0) {
        Write-Host "Media categories derived from directory names (directory tag takes precedence over filename suffix):"
        foreach ($categoryGroup in @($mediaFiles | Group-Object { [string]$_.Tag } | Sort-Object Name)) {
            Write-Host ("  <{0}> : {1}" -f $categoryGroup.Name, $categoryGroup.Count)
        }
    }

    if ($mediaFiles.Count -eq 0) {

        Update-Stage 11 100 "No recognized media files found."

        return [PSCustomObject]@{
            Deleted = @()
            Unmatched = @()
            Ambiguous = @()
            Recognized = @()
        }
    }

    # Build strict, conservative, and XML-title-aware indexes.  XML title
    # aliases are important because TOSEC media filenames often contain dates,
    # publishers, dump flags and region suffixes that are absent from the game.
    $gameMap = @{}
    $normalizedGameMap = @{}
    $xmlTitleGameMap = @{}
    $punctuationInsensitiveGameMap = @{}
    $sourceIdentityGameMap = @{}
    $initialismGameMap = @{}
    $sourceDirectoryMap = @{}

    # Direct physical-file indexes avoid repeatedly scanning $gameFiles while
    # resolving XML <path> aliases. This is especially helpful on large
    # collections where thousands of XML entries would otherwise each walk
    # the complete game-file array.
    $gameFullPathMap = @{}
    $gameNameMap = @{}

    foreach ($game in $gameFiles) {
        try {
            $gameFullPathMap[$game.FullName.ToLowerInvariant()] = $game
        } catch { }
        try {
            $gameNameKey = $game.Name.ToLowerInvariant()
            if (-not $gameNameMap.ContainsKey($gameNameKey)) {
                $gameNameMap[$gameNameKey] = New-Object System.Collections.ArrayList
            }
            [void]$gameNameMap[$gameNameKey].Add($game)
        } catch { }

        $strictKey = ($game.BaseName -replace '\s{2,}',' ').Trim().ToLowerInvariant()
        $normalizedKey = Get-NormalName $game.Name
        $titleKey = Get-RccuMediaTitleKey $game.Name

        foreach ($entry in @(
            [pscustomobject]@{ Map=$gameMap; Key=$strictKey }
            [pscustomobject]@{ Map=$normalizedGameMap; Key=$normalizedKey }
            [pscustomobject]@{ Map=$xmlTitleGameMap; Key=$titleKey }
            [pscustomobject]@{ Map=$punctuationInsensitiveGameMap; Key=(Get-RccuPunctuationInsensitiveKey $game.Name) }
            [pscustomobject]@{ Map=$sourceIdentityGameMap; Key=(Get-RccuSourceIdentityKey $game.Name) }
            [pscustomobject]@{ Map=$initialismGameMap; Key=(Get-RccuInitialismKey $game.Name) }
        )) {
            if ([string]::IsNullOrWhiteSpace($entry.Key)) { continue }
            if (-not $entry.Map.ContainsKey($entry.Key)) {
                $entry.Map[$entry.Key] = New-Object System.Collections.ArrayList
            }
            [void]$entry.Map[$entry.Key].Add($game)
        }
    }

    # --------------------------------------------------------
    # AUTHORITATIVE GAME/SOURCE DIRECTORY IDENTITIES
    # --------------------------------------------------------
    # Some RetroBat collections use source directories such as:
    #   AfterBurner 2 CD - MSU
    #   Game CD MSU
    #   Game CD - MD+ - Mametiny Emulator
    #   Game CD - MSU - Mametiny Emulator
    #   Game CD - MSU Arcade
    #   Game CD - MSU FullGameZone
    #
    # For these layouts the directory itself is the game/source identity.
    # Build a separate map and give it priority over ordinary filename
    # matching.  This prevents the media audit from stripping or misreading
    # the intentional suffix and then treating valid media as abandoned.
    foreach ($sourceDir in @(Get-RccuSourceDirectoryIdentities)) {
        $dirKey = Get-RccuIdentityStrictKey $sourceDir.Name
        if ([string]::IsNullOrWhiteSpace($dirKey)) { continue }

        if (-not $sourceDirectoryMap.ContainsKey($dirKey)) {
            $sourceDirectoryMap[$dirKey] = New-Object System.Collections.ArrayList
        }
        $alreadyStrict = @($sourceDirectoryMap[$dirKey] | Where-Object { $_.FullName -ieq $sourceDir.FullName })
        if ($alreadyStrict.Count -eq 0) { [void]$sourceDirectoryMap[$dirKey].Add($sourceDir) }

        # The directory name is also a legitimate source-identity alias.
        # This is the missing bridge for cases such as:
        #   directory: Comix Zone CD - MSU
        #   media:     MD+ Comix Zone (Arranged).png
        # Both reduce to the same source identity, but the old v4.34 code only
        # indexed the directory under its strict full name.
        foreach ($alias in @(
            [pscustomobject]@{ Map=$sourceIdentityGameMap; Key=(Get-RccuSourceIdentityKey $sourceDir.Name) }
            [pscustomobject]@{ Map=$initialismGameMap; Key=(Get-RccuInitialismKey $sourceDir.Name) }
        )) {
            if ([string]::IsNullOrWhiteSpace($alias.Key)) { continue }
            if (-not $alias.Map.ContainsKey($alias.Key)) {
                $alias.Map[$alias.Key] = New-Object System.Collections.ArrayList
            }
            $alreadyAlias = @($alias.Map[$alias.Key] | Where-Object { $_.FullName -ieq $sourceDir.FullName })
            if ($alreadyAlias.Count -eq 0) { [void]$alias.Map[$alias.Key].Add($sourceDir) }
        }

        # The same directory identity is also a valid normalized/punctuation
        # alias, but never replace the strict directory key with a shortened
        # or metadata-stripped title.
        $dirNormalizedKey = Get-NormalName $sourceDir.Name
        if (-not [string]::IsNullOrWhiteSpace($dirNormalizedKey)) {
            if (-not $normalizedGameMap.ContainsKey($dirNormalizedKey)) {
                $normalizedGameMap[$dirNormalizedKey] = New-Object System.Collections.ArrayList
            }
            [void]$normalizedGameMap[$dirNormalizedKey].Add($sourceDir)
        }

        $dirPunctuationKey = Get-RccuPunctuationInsensitiveKey $sourceDir.Name
        if (-not [string]::IsNullOrWhiteSpace($dirPunctuationKey)) {
            if (-not $punctuationInsensitiveGameMap.ContainsKey($dirPunctuationKey)) {
                $punctuationInsensitiveGameMap[$dirPunctuationKey] = New-Object System.Collections.ArrayList
            }
            [void]$punctuationInsensitiveGameMap[$dirPunctuationKey].Add($sourceDir)
        }

        $dirTitleKey = Get-RccuMediaTitleKey $sourceDir.Name
        if (-not [string]::IsNullOrWhiteSpace($dirTitleKey)) {
            if (-not $xmlTitleGameMap.ContainsKey($dirTitleKey)) {
                $xmlTitleGameMap[$dirTitleKey] = New-Object System.Collections.ArrayList
            }
            [void]$xmlTitleGameMap[$dirTitleKey].Add($sourceDir)
        }
    }

    # A number of MSU/MD+ collections use the parent directory as the real
    # game identity while the BIN/CUE/MSU filenames are abbreviated or use a
    # release/source name. Index that directory name as an alias for every
    # physical game/source file it contains.
    foreach ($game in $gameFiles) {
        try {
            $parentDir = Split-Path -Path $game.FullName -Parent
            $dirName = Split-Path -Path $parentDir -Leaf
            if (-not [string]::IsNullOrWhiteSpace($dirName)) {
                foreach ($entry in @(
                    [pscustomobject]@{ Map=$sourceIdentityGameMap; Key=(Get-RccuSourceIdentityKey $dirName) }
                    [pscustomobject]@{ Map=$initialismGameMap; Key=(Get-RccuInitialismKey $dirName) }
                )) {
                    if ([string]::IsNullOrWhiteSpace($entry.Key)) { continue }
                    if (-not $entry.Map.ContainsKey($entry.Key)) {
                        $entry.Map[$entry.Key] = New-Object System.Collections.ArrayList
                    }
                    $already = @($entry.Map[$entry.Key] | Where-Object { $_.FullName -ieq $game.FullName })
                    if ($already.Count -eq 0) { [void]$entry.Map[$entry.Key].Add($game) }
                }
            }
        } catch { }
    }

    # Add clean XML <name> values as aliases for the physical source file.
    foreach ($xmlGame in @(Get-XmlGameNodes $RepairXml)) {
        $pathText = Get-XmlNodeText $xmlGame 'path'
        $nameText = Get-XmlNodeText $xmlGame 'name'
        if ([string]::IsNullOrWhiteSpace($nameText)) { continue }

        $candidateGame = $null
        if (-not [string]::IsNullOrWhiteSpace($pathText)) {
            try {
                $sourceFull = Resolve-XmlPath $pathText
                $sourceFullKey = ([string]$sourceFull).TrimEnd('\').ToLowerInvariant()

                if ($gameFullPathMap.ContainsKey($sourceFullKey)) {
                    $candidateGame = $gameFullPathMap[$sourceFullKey]
                }
                elseif (Test-Path -LiteralPath $sourceFull -PathType Container) {
                    $sourceDirName = [System.IO.DirectoryInfo]$sourceFull
                    $dirKey = Get-RccuIdentityStrictKey $sourceDirName.Name
                    if ($sourceDirectoryMap.ContainsKey($dirKey)) {
                        $candidateGame = @($sourceDirectoryMap[$dirKey]) | Select-Object -First 1
                    }
                }
            } catch { }
        }
        if ($null -eq $candidateGame) {
            try {
                $sourceName = [System.IO.Path]::GetFileName($pathText)
            } catch {
                $sourceName = [string]$pathText
            }
            if (-not [string]::IsNullOrWhiteSpace($sourceName)) {
                $sourceNameKey = $sourceName.ToLowerInvariant()
                if ($gameNameMap.ContainsKey($sourceNameKey)) {
                    $candidateGame = @($gameNameMap[$sourceNameKey]) | Select-Object -First 1
                }
                elseif ($sourceDirectoryMap.ContainsKey($sourceNameKey)) {
                    $candidateGame = @($sourceDirectoryMap[$sourceNameKey]) | Select-Object -First 1
                }
            }
        }

        if ($null -ne $candidateGame) {
            $xmlTitleKey = Get-RccuMediaTitleKey $nameText
            if (-not [string]::IsNullOrWhiteSpace($xmlTitleKey)) {
                if (-not $xmlTitleGameMap.ContainsKey($xmlTitleKey)) {
                    $xmlTitleGameMap[$xmlTitleKey] = New-Object System.Collections.ArrayList
                }
                $already = @($xmlTitleGameMap[$xmlTitleKey] | Where-Object { $_.FullName -ieq $candidateGame.FullName })
                if ($already.Count -eq 0) { [void]$xmlTitleGameMap[$xmlTitleKey].Add($candidateGame) }
            }
        }
    }

    # DIRECT XML-NAME FALLBACK
    # Build this independently of the ordinary game-file index. Some RetroBat
    # entries point to files inside subdirectories (multi-disc/source layouts),
    # and some XML display names differ from the physical ROM filename. The
    # previous matcher only indexed an XML <name> when its <path> could first be
    # resolved through Get-GameFiles, which only enumerates files at the system
    # root. That silently excluded otherwise valid XML names from media matching.
    $directXmlTitleMap = @{}
    foreach ($xmlGame in @(Get-XmlGameNodes $RepairXml)) {
        $xmlName = (Get-XmlNodeText $xmlGame 'name').Trim()
        if ([string]::IsNullOrWhiteSpace($xmlName)) { continue }
        $xmlTitleKey = Get-RccuMediaTitleKey $xmlName
        if ([string]::IsNullOrWhiteSpace($xmlTitleKey)) { continue }

        $xmlPathText = Get-XmlNodeText $xmlGame 'path'
        $xmlFullPath = $null
        $xmlTarget = $null
        if (-not [string]::IsNullOrWhiteSpace($xmlPathText)) {
            try {
                $xmlFullPath = Resolve-XmlPath $xmlPathText
                if ($xmlFullPath -and (Test-Path -LiteralPath $xmlFullPath -PathType Leaf)) {
                    $xmlTarget = Get-Item -LiteralPath $xmlFullPath -ErrorAction Stop
                }
            } catch { $xmlTarget = $null }
        }

        if ($null -eq $xmlTarget) {
            # Last safe physical-file fallback: match the XML path's leaf name
            # to a known source file. Do not guess based on partial title text.
            try { $xmlLeaf = [System.IO.Path]::GetFileName($xmlPathText) } catch { $xmlLeaf = '' }
            if (-not [string]::IsNullOrWhiteSpace($xmlLeaf) -and $gameNameMap.ContainsKey($xmlLeaf.ToLowerInvariant())) {
                $xmlCandidates = @($gameNameMap[$xmlLeaf.ToLowerInvariant()])
                if ($xmlCandidates.Count -eq 1) { $xmlTarget = $xmlCandidates[0] }
            }
        }
        if ($null -eq $xmlTarget) { continue }

        # Store the physical source object, not the XML display name. XML repair
        # locates entries by their <path>; using the display name here would make
        # the later XML-node lookup miss when <name> differs from the ROM filename.
        if (-not $directXmlTitleMap.ContainsKey($xmlTitleKey)) {
            $directXmlTitleMap[$xmlTitleKey] = New-Object System.Collections.ArrayList
        }
        $sameTarget = @($directXmlTitleMap[$xmlTitleKey] | Where-Object { $_.FullName -ieq $xmlTarget.FullName })
        if ($sameTarget.Count -eq 0) { [void]$directXmlTitleMap[$xmlTitleKey].Add($xmlTarget) }
    }

    $unmatched = New-Object System.Collections.ArrayList
    $ambiguous = New-Object System.Collections.ArrayList
    $recognized = New-Object System.Collections.ArrayList

    $index = 0
    $total = $mediaFiles.Count

    foreach ($media in $mediaFiles) {

        if ($script:StageSkipRequested[11]) {
            Write-Host "STAGE 11 skipped by user."
            Set-StageSkipped 11 "STAGE 11 skipped by user. Media audit was stopped."

            return [PSCustomObject]@{
                Deleted = @()
                Unmatched = @()
                Ambiguous = @()
                Recognized = @()
            }
        }

        $index++

        $percent = [int](($index / $total) * 100)

        Update-Stage 11 $percent "Matching media $index of $total - $($media.File.Name)"

        $key = Get-MediaBaseName $media.File
        $candidateMatches = @()
        $matchType = ""

        # Tier 0: authoritative source-directory identity.
        # These directory names intentionally include CD/MSU/MD+ variants and
        # must be treated as the actual game identity before any filename
        # normalization can alter the key.
        $authoritativeKey = Get-RccuIdentityStrictKey $key
        if ($sourceDirectoryMap.ContainsKey($authoritativeKey)) {
            $candidateMatches = @($sourceDirectoryMap[$authoritativeKey])
            $matchType = "SOURCE DIRECTORY"
        }
        # Tier 1: strict filename match.
        elseif ($gameMap.ContainsKey($key)) {
            $candidateMatches = @($gameMap[$key])
            $matchType = "STRICT"
        }
        else {
            # Tier 2: existing conservative normalization.
            $normalizedKey = Get-NormalName $key
            if ($normalizedGameMap.ContainsKey($normalizedKey)) {
                $candidateMatches = @($normalizedGameMap[$normalizedKey])
                $matchType = "NORMALIZED"
            }
            else {
                # Tier 3: punctuation-insensitive matching.  This is a fallback
                # only; punctuation is ignored, but every letter and number is
                # preserved.  This catches apostrophe/dash/period differences
                # without collapsing distinct numbered titles.
                $punctuationKey = Get-RccuPunctuationInsensitiveKey $key
                if ($punctuationInsensitiveGameMap.ContainsKey($punctuationKey)) {
                    $candidateMatches = @($punctuationInsensitiveGameMap[$punctuationKey])
                    $matchType = "PUNCTUATION"
                }
                else {
                    # Tier 4: XML-title-aware matching for TOSEC-style media names.
                    # Multiple games with the same title key remain multiple possible matches.
                    $titleKey = Get-RccuMediaTitleKey $key
                    if ($xmlTitleGameMap.ContainsKey($titleKey)) {
                        $candidateMatches = @($xmlTitleGameMap[$titleKey])
                        $matchType = "XML TITLE"
                    }
                    elseif ($directXmlTitleMap.ContainsKey($titleKey)) {
                        $candidateMatches = @($directXmlTitleMap[$titleKey])
                        $matchType = "XML NAME DIRECT"
                    }
                    else {
                        # Tier 5: source/directory identity. This is particularly
                        # important for MSU-MD and MD+ where the folder name is
                        # the canonical game name but media files may say only
                        # "MSU-MD", "ArcadeTV", "Mametiny Emulator", etc.
                        $sourceIdentityKey = Get-RccuSourceIdentityKey $key
                        if ($sourceIdentityGameMap.ContainsKey($sourceIdentityKey)) {
                            $candidateMatches = @($sourceIdentityGameMap[$sourceIdentityKey])
                            $matchType = "SOURCE IDENTITY"
                        }
                        else {
                            # Tier 6: conservative initialism matching for
                            # curated abbreviations such as aofcd / rr2cd.
                            $initialismKey = Get-RccuInitialismKey $key
                            if ($initialismGameMap.ContainsKey($initialismKey)) {
                                $candidateMatches = @($initialismGameMap[$initialismKey])
                                $matchType = "INITIALISM"
                            }
                        }
                    }
                }
            }
        }

        if ($candidateMatches.Count -eq 1 -and ($matchType -eq "SOURCE DIRECTORY" -or $matchType -eq "NORMALIZED" -or $matchType -eq "PUNCTUATION")) {
            Write-Host "Normalized media match:"
            Write-Host "  Media: $($media.File.FullName)"
            Write-Host "  Game : $($candidateMatches[0].FullName)"
        }

        if ($candidateMatches.Count -eq 0) {
            # Never recycle a media file that is already referenced by the XML,
            # even if its filename does not match an actual game/source file.
            $mediaKey = $null
            try {
                $mediaKey = [System.IO.Path]::GetFullPath($media.File.FullName).TrimEnd('\').ToLowerInvariant()
            } catch { }

            if ($null -ne $mediaKey -and $xmlReferencedMedia.ContainsKey($mediaKey)) {
                Write-Host "Protected XML-referenced media: $($media.File.FullName)"
                continue
            }

            # Auxiliary media such as -bezel is not permanently exempt.
            # If it is not XML-referenced and no game/source match exists,
            # send it to the normal review list for the user to decide.
            [void]$unmatched.Add($media)
            continue
        }

        if ($candidateMatches.Count -gt 1) {

            [void]$ambiguous.Add(
                [PSCustomObject]@{
                    Media = $media
                    Games = $candidateMatches
                }
            )

            continue
        }

        [void]$recognized.Add(
            [PSCustomObject]@{
                Media = $media
                Game = $candidateMatches[0]
                MatchType = $matchType
            }
        )
    }

    Write-Host "Recognized: $($recognized.Count)"
    Write-Host "Unmatched: $($unmatched.Count)"
    Write-Host "Needs Review: $($ambiguous.Count)"

    Add-Content -LiteralPath $MediaLog -Value "DATA SOURCE: FRESH SCAN"
    Add-Content -LiteralPath $MediaLog -Value "Physical game/source files discovered: $($gameFiles.Count)"
    Add-Content -LiteralPath $MediaLog -Value "Physical media files discovered: $($mediaFiles.Count)"
    Add-Content -LiteralPath $MediaLog -Value "Recognized: $($recognized.Count)"
    Add-Content -LiteralPath $MediaLog -Value "Unmatched: $($unmatched.Count)"
    Add-Content -LiteralPath $MediaLog -Value "Needs Review: $($ambiguous.Count)"
    Add-Content -LiteralPath $MediaLog -Value ""
    Add-Content -LiteralPath $MediaLog -Value "RECOGNIZED MEDIA:"
    foreach ($item in @($recognized)) { Add-Content -LiteralPath $MediaLog -Value ("  MATCH | GAME={0} | MEDIA={1} | TYPE={2}" -f (Get-RelativePath $Root $item.Game.FullName),(Get-RelativePath $Root $item.Media.File.FullName),$item.MatchType) }
    Add-Content -LiteralPath $MediaLog -Value ""
    Add-Content -LiteralPath $MediaLog -Value "UNMATCHED MEDIA:"
    foreach ($item in @($unmatched)) { Add-Content -LiteralPath $MediaLog -Value ("  UNMATCHED | MEDIA={0}" -f (Get-RelativePath $Root $item.File.FullName)) }
    Add-Content -LiteralPath $MediaLog -Value ""
    Add-Content -LiteralPath $MediaLog -Value "NEEDS REVIEW:"
    foreach ($item in @($ambiguous)) { Add-Content -LiteralPath $MediaLog -Value ("  NEEDS REVIEW | MEDIA={0} | CANDIDATE GAMES={1}" -f (Get-RelativePath $Root $item.Media.File.FullName),(@($item.Games | ForEach-Object { Get-RelativePath $Root $_.FullName }) -join '; ')) }
    Add-Content -LiteralPath $MediaLog -Value ""

    if ($unmatched.Count -gt 0) {
        Write-Host ""
        Write-Host "POTENTIAL ABANDONED MEDIA (no exact or normalized game/source match yet):"
        foreach ($item in $unmatched) {
            Write-Host "  $($item.File.FullName)"
        }
    }

    foreach ($item in $ambiguous) {

        Write-Host ""
        Write-Host "NEEDS REVIEW: $($item.Media.File.FullName)"

        foreach ($game in $item.Games) {
            Write-Host "  Possible game: $($game.FullName)"
        }
    }

    # Deletion/recycle is intentionally deferred until AFTER STAGE 11 XML repair.
    # STAGE 11 only classifies media and reports candidates.
    $deleted = New-Object System.Collections.ArrayList


    if ($script:StageSkipRequested[11]) {
        Set-StageSkipped 11 "STAGE 11 skipped by user. Recognized $($recognized.Count), unmatched $($unmatched.Count), needs review $($ambiguous.Count), deleted $($deleted.Count)."

        return [PSCustomObject]@{
            Deleted = @($deleted)
            Unmatched = @($unmatched)
            Ambiguous = @($ambiguous)
            Recognized = @($recognized)
        }
    }

    $summary = "Complete. Recognized $($recognized.Count), unmatched $($unmatched.Count), needs review $($ambiguous.Count). Recycle review deferred until after XML repair."

    Update-Stage 11 100 $summary

    Write-RccuStageSidecar 11 ([pscustomobject]@{Stage=11;Version=$script:RccuVersion;MatchSchema=13;Fingerprint=(Get-RccuMediaAuditFingerprint $gameFiles $mediaFiles $RepairXml);Created=(Get-Date);Root=$Root;Recognized=@($recognized|ForEach-Object{[pscustomobject]@{Media=(Get-RelativePath $Root $_.Media.File.FullName);Game=(Get-RelativePath $Root $_.Game.FullName);MatchType=$_.MatchType}});Unmatched=@($unmatched|ForEach-Object{Get-RelativePath $Root $_.File.FullName});Ambiguous=@($ambiguous|ForEach-Object{[pscustomobject]@{Media=(Get-RelativePath $Root $_.Media.File.FullName);Games=@($_.Games|ForEach-Object{Get-RelativePath $Root $_.FullName})}})})

    return [PSCustomObject]@{
        Deleted = @($deleted)
        Unmatched = @($unmatched)
        Ambiguous = @($ambiguous)
        Recognized = @($recognized)
    }
}

# ============================================================
# XML HELPERS
# ============================================================

function Get-GameNodeKey {
    param(
        $GameNode
    )

    if ($null -eq $GameNode) {
        return ""
    }

    $pathNode = $GameNode.SelectSingleNode(
        "./*[translate(local-name(),'ABCDEFGHIJKLMNOPQRSTUVWXYZ','abcdefghijklmnopqrstuvwxyz')='path']"
    )

    if ($null -eq $pathNode) {
        return ""
    }

    $p = ([string]$pathNode.InnerText).Trim()

    if ([string]::IsNullOrWhiteSpace($p)) {
        return ""
    }

    $full = Resolve-XmlPath $p

    # Resolve-XmlPath can only return $null for an empty/invalid XML path.
    # Never pass a null value to Test-Path.
    if ($null -ne $full -and (Test-Path -LiteralPath $full -PathType Leaf)) {
        return Get-NormalName (
            [System.IO.Path]::GetFileName($full)
        )
    }

    return Get-NormalName (
        [System.IO.Path]::GetFileName($p)
    )
}

function Get-ExistingMediaRefs {
    param(
        $GameNode
    )

    $refs = New-Object System.Collections.ArrayList

    foreach ($child in @($GameNode.ChildNodes)) {

        if ($child.NodeType -ne [System.Xml.XmlNodeType]::Element) {
            continue
        }

        if (
            $child.Name -eq "path" -or
            $child.Name -eq "name"
        ) {
            continue
        }

        $value = [string]$child.InnerText

        if (
            $value.StartsWith("./") -or
            $value.Contains("/")
        ) {

            [void]$refs.Add(
                [PSCustomObject]@{
                    Tag = $child.Name.ToLowerInvariant()
                    Path = $value
                    Node = $child
                }
            )
        }
    }

    return @($refs)
}


# ============================================================
# STAGE 8 - PNG IMAGE CONVERSION
# ============================================================

function Find-RccuImageMagick {
    # ImageMagick is an intentional RCCU dependency.  Winget installs may use
    # the WindowsApps App Execution Alias, and RCCU may have been launched from
    # a PowerShell process whose PATH predates the installation.  Refresh the
    # environment PATH from Windows first, then check the alias, PATH entries,
    # winget package locations, normal install roots, and registry records.
    $candidates = New-Object System.Collections.Generic.List[string]

    $addCandidate = {
        param([string]$Path)
        if ([string]::IsNullOrWhiteSpace($Path)) { return }
        try {
            $full = [System.IO.Path]::GetFullPath($Path)
            if (Test-Path -LiteralPath $full -PathType Leaf) {
                if (-not $candidates.Contains($full)) { [void]$candidates.Add($full) }
            }
        } catch { }
    }

    # Refresh PATH from the Windows user/machine environment.  This fixes the
    # common case where ImageMagick was installed by winget after this RCCU
    # PowerShell process was started.
    try {
        $machinePath = [Environment]::GetEnvironmentVariable('Path','Machine')
        $userPath = [Environment]::GetEnvironmentVariable('Path','User')
        $freshPath = @($machinePath,$userPath) -join ';'
        if (-not [string]::IsNullOrWhiteSpace($freshPath)) {
            $env:Path = $freshPath
        }
    } catch { }

    # 1. Standard PowerShell/Windows executable discovery, including the
    # WindowsApps ImageMagick App Execution Alias used by winget installs.
    try {
        $cmd = Get-Command magick.exe -CommandType Application -ErrorAction SilentlyContinue
        if ($cmd) {
            & $addCandidate ([string]$cmd.Source)
            & $addCandidate ([string]$cmd.Path)
        }
    } catch { }

    # Explicit WindowsApps check.  On the user's installation this resolves to
    # %LOCALAPPDATA%\Microsoft\WindowsApps\magick.exe.
    try {
        $windowsApps = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\magick.exe'
        & $addCandidate $windowsApps
    } catch { }

    # 2. where.exe after PATH refresh.
    try {
        $whereResults = @(where.exe magick.exe 2>$null)
        foreach ($item in $whereResults) { & $addCandidate ([string]$item).Trim() }
    } catch { }

    # 3. Explicitly walk every directory in the refreshed PATH.
    try {
        foreach ($dir in @(([string]$env:Path).Split(';') | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })) {
            try { & $addCandidate (Join-Path $dir.Trim().Trim('"') 'magick.exe') } catch { }
        }
    } catch { }

    # 4. Winget package/link locations.  The exact package version directory
    # varies, so search only the relevant ImageMagick/winget roots.
    $wingetRoots = @(
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps')
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique

    foreach ($base in $wingetRoots) {
        try {
            if (-not (Test-Path -LiteralPath $base -PathType Container)) { continue }
            foreach ($item in @(Get-ChildItem -LiteralPath $base -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)ImageMagick|imagemagick' })) {
                foreach ($candidate in @(Get-ChildItem -LiteralPath $item.FullName -Filter 'magick.exe' -File -Recurse -ErrorAction SilentlyContinue)) {
                    & $addCandidate $candidate.FullName
                }
            }
        } catch { }
    }

    # 5. Standard ImageMagick installation roots.
    $roots = @(
        $env:ProgramFiles,
        ${env:ProgramFiles(x86)},
        $env:LOCALAPPDATA,
        $env:ProgramData
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique

    foreach ($base in $roots) {
        try {
            foreach ($path in @(Get-ChildItem -LiteralPath $base -Directory -Filter 'ImageMagick*' -ErrorAction SilentlyContinue)) {
                & $addCandidate (Join-Path $path.FullName 'magick.exe')
            }
        } catch { }
    }

    # 6. Registry install records.
    $registryRoots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    foreach ($regRoot in $registryRoots) {
        try {
            foreach ($key in @(Get-ChildItem -LiteralPath $regRoot -ErrorAction SilentlyContinue)) {
                try {
                    $props = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction SilentlyContinue
                    $display = [string]$props.DisplayName
                    if ($display -notmatch '^ImageMagick') { continue }
                    foreach ($valueName in @('InstallLocation','InstallPath')) {
                        $install = [string]$props.$valueName
                        if (-not [string]::IsNullOrWhiteSpace($install)) {
                            & $addCandidate (Join-Path $install 'magick.exe')
                        }
                    }
                } catch { }
            }
        } catch { }
    }

    # 7. Validate candidates. This confirms the WindowsApps shim actually
    # launches ImageMagick rather than merely existing as a file.
    foreach ($candidate in @($candidates)) {
        try {
            $versionOutput = @(& $candidate -version 2>&1)
            $versionText = ($versionOutput | Select-Object -First 1)
            if ($LASTEXITCODE -eq 0 -and ($versionOutput -join "`n") -match '(?i)ImageMagick') {
                return [pscustomobject]@{
                    Path = [System.IO.Path]::GetFullPath($candidate)
                    Version = [string]$versionText
                }
            }
        } catch { }
    }

    return $null
}

function Invoke-RccuImageMagick {
    param(
        [Parameter(Mandatory=$true)][string]$InputPath,
        [Parameter(Mandatory=$true)][string]$OutputPath
    )

    if (-not $script:RccuImageMagick -or [string]::IsNullOrWhiteSpace($script:RccuImageMagick.Path)) {
        throw 'ImageMagick is not available.'
    }

    $args = @(
        $InputPath,
        '-define', 'png:compression-level=9',
        '-define', 'png:compression-filter=5',
        '-define', 'png:compression-strategy=1',
        $OutputPath
    )

    $output = & $script:RccuImageMagick.Path @args 2>&1
    if ($LASTEXITCODE -ne 0) {
        $message = (($output | ForEach-Object { [string]$_ }) -join ' ').Trim()
        if ([string]::IsNullOrWhiteSpace($message)) { $message = "ImageMagick exited with code $LASTEXITCODE." }
        throw $message
    }
}

function Get-RccuImageMagickInfo {
    param([Parameter(Mandatory=$true)][string]$Path)

    if (-not $script:RccuImageMagick) { throw 'ImageMagick is not available.' }

    $raw = & $script:RccuImageMagick.Path 'identify' '-format' '%w|%h|%n' $Path 2>&1
    if ($LASTEXITCODE -ne 0 -or $raw.Count -eq 0) {
        $message = (($raw | ForEach-Object { [string]$_ }) -join ' ').Trim()
        if ([string]::IsNullOrWhiteSpace($message)) { $message = "ImageMagick could not identify '$Path'." }
        throw $message
    }

    $parts = ($joined = (($raw | ForEach-Object { [string]$_ }) -join "`n")).Trim()
    $match = [regex]::Match($joined, '(?m)(?<!\d)(\d+)\|(\d+)\|(\d+)(?!\d)')
    if (-not $match.Success) { throw "Unexpected ImageMagick identify output for '$Path': $joined" }

    return [pscustomobject]@{
        Width = [int]$match.Groups[1].Value
        Height = [int]$match.Groups[2].Value
        Frames = [int]$match.Groups[3].Value
    }
}

function Get-RccuImageInventoryFingerprint {
    param([System.IO.FileInfo[]]$Images)
    $rows = New-Object System.Collections.ArrayList
    foreach ($file in @($Images | Sort-Object FullName)) {
        if ($null -eq $file) { continue }
        [void]$rows.Add(('{0}|{1}|{2}' -f (Get-RelativePath $Root $file.FullName).Replace('\','/').ToLowerInvariant(),$file.Length,$file.LastWriteTimeUtc.Ticks))
    }
    $payload = [string]::Join("`n", @($rows))
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([System.BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($payload)))).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Get-RccuStage8ImageFiles {
    $extensions = @('.png','.jpg','.jpeg','.bmp','.gif','.tif','.tiff','.webp')
    return @(
        Get-ChildItem -LiteralPath $Root -File -Recurse -ErrorAction Stop |
        Where-Object {
            -not (Test-IsRccuRecoveryPath $_.FullName) -and
            -not (Test-IsRccuXmlNamedFile $_) -and
            -not (Test-IsRccuGeneratedArtifact $_) -and
            ($extensions -contains $_.Extension.ToLowerInvariant())
        } | Sort-Object FullName
    )
}

function Invoke-PngImageConversion {
    param(
        [xml]$WorkingXml = $null
    )

    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 8 - PNG IMAGE CONVERSION / OPTIMIZATION"
    Write-Host "============================================================"

    $PngLog = Join-Path $Root "000-Stage_8_PNG_Image_Conversion.txt"

    # Stage 8 owns the ImageMagick dependency check. Fail closed: no image is
    # modified or recycled if ImageMagick is unavailable.
    $script:RccuImageMagick = Find-RccuImageMagick
    if (-not $script:RccuImageMagick) {
        Add-Content -LiteralPath $PngLog -Value "DEPENDENCY MISSING | ImageMagick (magick.exe) was not found."
        Add-Content -LiteralPath $PngLog -Value "No images were modified. Install ImageMagick and run Stage 8 again."
        Write-Host "Stage 8 skipped: ImageMagick (magick.exe) was not found. No images were modified."
        Set-StageSkipped 8 "ImageMagick is required for Stage 8 and was not found. No images were modified."
        return [PSCustomObject]@{ Xml=$WorkingXml; Converted=@(); ReencodedPng=@(); Failed=@([pscustomobject]@{Path='';Reason='ImageMagick dependency missing.'}); XmlUpdated=0 }
    }

    $images = @(Get-RccuStage8ImageFiles)
    $currentInventoryFingerprint = Get-RccuImageInventoryFingerprint $images
    $stage8PreviousValidator = {
        param($data)
        return [bool](($data.Completed -eq $true) -and ($data.ScanOnly -ne $true) -and
            (@($data.Failed | Where-Object { $null -ne $_ }).Count -eq 0) -and
            ([string]$data.Root -ieq [string]$Root) -and
            (-not [string]::IsNullOrWhiteSpace([string]$data.PostInventoryFingerprint)) -and
            ([string]$data.PostInventoryFingerprint -eq $currentInventoryFingerprint))
    }.GetNewClosure()
    $previousChoice = Invoke-RccuStagePreviousDecision 8 -Validator $stage8PreviousValidator

    # Only initialize the stage report after previous results have been checked.
    Set-Content -LiteralPath $PngLog -Value "RCCU Stage 8 - PNG Image Conversion / Optimization - $(Get-Date)"
    Add-Content -LiteralPath $PngLog -Value "System: $Root"
    Add-Content -LiteralPath $PngLog -Value "Engine: ImageMagick"
    Add-Content -LiteralPath $PngLog -Value "Format: PNG"
    Add-Content -LiteralPath $PngLog -Value "Resize: NONE"
    Add-Content -LiteralPath $PngLog -Value "Compression: lossless, maximum PNG compression settings"
    Add-Content -LiteralPath $PngLog -Value "Metadata: preserved unless the source format does not support it"
    Add-Content -LiteralPath $PngLog -Value "Workers: $Stage8Threads (processor-count based)"
    Add-Content -LiteralPath $PngLog -Value "ImageMagick: $($script:RccuImageMagick.Version)"
    Add-Content -LiteralPath $PngLog -Value "ImageMagick path: $($script:RccuImageMagick.Path)"
    Add-Content -LiteralPath $PngLog -Value ""

    if ($previousChoice -eq 'YES') {
        $snap = Read-RccuStageSidecar 8
        $snapshotReusable = $snap -and
            ($snap.Completed -eq $true) -and
            ($snap.ScanOnly -ne $true) -and
            (@($snap.Failed | Where-Object { $null -ne $_ }).Count -eq 0) -and
            ([string]$snap.Root -ieq [string]$Root) -and
            (-not [string]::IsNullOrWhiteSpace([string]$snap.PostInventoryFingerprint)) -and
            ([string]$snap.PostInventoryFingerprint -eq $currentInventoryFingerprint)
        if ($snapshotReusable) {
            $xmlUpdatedOnReuse = 0
            if ($null -ne $WorkingXml) {
                $pathMap = @{}
                foreach ($item in @($snap.Converted)) {
                    if (-not $item.Old -or -not $item.New -or -not (Test-Path -LiteralPath ([string]$item.New) -PathType Leaf)) { continue }
                    try { $oldKey = [System.IO.Path]::GetFullPath([string]$item.Old).TrimEnd('\').ToLowerInvariant(); $newRel = './' + (Get-RelativePath $Root ([string]$item.New)).Replace('\','/'); $pathMap[$oldKey] = $newRel } catch { }
                }
                foreach ($node in @(Get-XmlGameNodes $WorkingXml)) {
                    foreach ($child in @($node.ChildNodes)) {
                        if ($child.NodeType -ne [System.Xml.XmlNodeType]::Element -or $child.LocalName -in @('path','name')) { continue }
                        $value = ([string]$child.InnerText).Trim()
                        if (-not $value.StartsWith('./')) { continue }
                        try { $resolved = Resolve-XmlPath $value; if ($resolved) { $key = [System.IO.Path]::GetFullPath($resolved).TrimEnd('\').ToLowerInvariant(); if ($pathMap.ContainsKey($key)) { $child.InnerText = $pathMap[$key]; $xmlUpdatedOnReuse++ } } } catch { }
                    }
                }
                if ($xmlUpdatedOnReuse -gt 0) { Save-XmlSafe $WorkingXml $TestXml }
            }
            Write-Host "Previous Stage 8 results validated against the current image inventory. Reusing completed work; XML paths updated=$xmlUpdatedOnReuse."
            Update-Stage 8 100 "Imported verified PNG results. No image processing repeated; XML paths updated $xmlUpdatedOnReuse."
            return [PSCustomObject]@{ Xml=$WorkingXml; Converted=@($snap.Converted); ReencodedPng=@($snap.OptimizedPng); Failed=@($snap.Failed); XmlUpdated=$xmlUpdatedOnReuse; ReusedPrevious=$true }
        }
        Write-Host 'Previous Stage 8 results are not reusable: the post-conversion image inventory does not match or the snapshot is from an older build. Running a fresh scan.'
    }

    $converted = New-Object System.Collections.ArrayList
    $reencodedPng = New-Object System.Collections.ArrayList
    $failed = New-Object System.Collections.ArrayList
    $xmlMoveMap = @{}
    $total = $images.Count

    if ($total -eq 0) {
        Add-Content -LiteralPath $PngLog -Value "No recognized image files found."
        Write-RccuStageSidecar 8 ([pscustomobject]@{Stage=8;Version=$script:RccuVersion;Created=(Get-Date);Root=$Root;PostInventoryFingerprint=(Get-RccuImageInventoryFingerprint @(Get-RccuStage8ImageFiles));ScanOnly=[bool]$script:ScanOnlyMode;Completed=(-not $script:ScanOnlyMode);Processed=@();Converted=@();OptimizedPng=@();Failed=@()})
        Update-Stage 8 100 "No recognized image files found."
        return [PSCustomObject]@{ Xml=$WorkingXml; Converted=@(); ReencodedPng=@(); Failed=@(); XmlUpdated=0 }
    }

    # ImageMagick work is CPU-heavy, so use processor-count-based runspaces.
    # Each worker only reads/identifies/encodes to a unique temp file. All
    # recycle/move/XML mutations remain on the UI thread for safety.
    $workerScript = {
        param($ImagePath,$ImageMagickPath,$MakeOutput)
        $temp = $null
        try {
            # Invoke ImageMagick through ProcessStartInfo so the executable path
            # can never be misinterpreted by ImageMagick as an image operand.
            $quote = { param([string]$v) '"' + [string]$v + '"' }
            $runMagick = {
                param([string[]]$Arguments)
                $psi = New-Object System.Diagnostics.ProcessStartInfo
                $psi.FileName = $ImageMagickPath
                $psi.UseShellExecute = $false
                $psi.CreateNoWindow = $true
                $psi.RedirectStandardOutput = $true
                $psi.RedirectStandardError = $true
                $psi.Arguments = (($Arguments | ForEach-Object { & $quote ([string]$_) }) -join ' ')
                $proc = New-Object System.Diagnostics.Process
                $proc.StartInfo = $psi
                [void]$proc.Start()
                # Drain both redirected streams concurrently. Reading stdout to
                # completion before stderr can deadlock if the child fills the
                # stderr pipe while the parent is waiting on stdout.
                $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
                $stderrTask = $proc.StandardError.ReadToEndAsync()
                $proc.WaitForExit()
                $stdout = $stdoutTask.Result
                $stderr = $stderrTask.Result
                [pscustomobject]@{ ExitCode=$proc.ExitCode; Output=(($stdout,$stderr | Where-Object { $_ -ne $null -and $_ -ne '' }) -join "`n") }
            }
            $identify = & $runMagick @('identify','-format','%w|%h|%n',$ImagePath)
            $raw = @($identify.Output)
            if ($identify.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($identify.Output)) { throw ((($raw | ForEach-Object {[string]$_}) -join ' ').Trim()) }
            $joined=(($raw | ForEach-Object {[string]$_}) -join "`n").Trim()
            $match=[regex]::Match($joined,'(?m)(?<!\d)(\d+)\|(\d+)\|(\d+)(?!\d)')
            if (-not $match.Success) { throw "Unexpected ImageMagick identify output: $joined" }
            $width=[int]$match.Groups[1].Value; $height=[int]$match.Groups[2].Value; $frames=[int]$match.Groups[3].Value
            $newPath=[System.IO.Path]::ChangeExtension($ImagePath,'.png')
            if ($frames -gt 1) {
                return [pscustomobject]@{Success=$true;Path=$ImagePath;NewPath=$newPath;Temp=$null;Width=$width;Height=$height;Frames=$frames;Skipped=$true;Reason="$frames frames/pages; single PNG conversion would discard data."}
            }
            if ($MakeOutput) {
                $dir=[System.IO.Path]::GetDirectoryName($ImagePath)
                $base=[System.IO.Path]::GetFileNameWithoutExtension($ImagePath)
                $temp=Join-Path $dir ('.'+$base+'.RCCUPngTemp.'+[guid]::NewGuid().ToString('N')+'.png')
                $args=@($ImagePath,'-limit','thread','1','-define','png:compression-level=9','-define','png:compression-filter=5','-define','png:compression-strategy=1',$temp)
                $encode = & $runMagick $args
                if ($encode.ExitCode -ne 0) { throw "ImageMagick PNG conversion failed with exit code $($encode.ExitCode): $($encode.Output)" }
                if (-not (Test-Path -LiteralPath $temp -PathType Leaf)) { throw 'ImageMagick did not produce an output file.' }
                $verify = & $runMagick @('identify','-format','%w|%h|%n',$temp)
                if ($verify.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($verify.Output)) { throw "ImageMagick could not verify the PNG output: $($verify.Output)" }
                $outRaw=@($verify.Output)
                $outJoined=(($outRaw | ForEach-Object {[string]$_}) -join "`n").Trim()
                $outMatch=[regex]::Match($outJoined,'(?m)(?<!\d)(\d+)\|(\d+)\|(\d+)(?!\d)')
                if (-not $outMatch.Success) { throw "Unexpected ImageMagick output verification data: $outJoined" }
                $ow=[int]$outMatch.Groups[1].Value; $oh=[int]$outMatch.Groups[2].Value; $of=[int]$outMatch.Groups[3].Value
                if ($ow -ne $width -or $oh -ne $height -or $of -ne 1) { throw "Safety check failed: output ${ow}x${oh}, frames=$of; source ${width}x${height}, frames=$frames." }
            }
            return [pscustomobject]@{Success=$true;Path=$ImagePath;NewPath=$newPath;Temp=$temp;Width=$width;Height=$height;Frames=$frames;Skipped=$false;Reason=$null}
        }
        catch {
            return [pscustomobject]@{Success=$false;Path=$ImagePath;NewPath=$null;Temp=$temp;Width=0;Height=0;Frames=0;Skipped=$false;Reason=$_.Exception.Message}
        }
    }

    $pool=[runspacefactory]::CreateRunspacePool(1,$Stage8Threads)
    $pool.Open()
    $jobs=New-Object System.Collections.ArrayList
    $next=0; $completed=0
    try {
        while (($next -lt $total) -or $jobs.Count -gt 0) {
            if ($script:StopRequested -or $script:StageSkipRequested[8]) { break }
            while ($next -lt $total -and $jobs.Count -lt $Stage8Threads) {
                $file=$images[$next]
                $ps=[powershell]::Create(); $ps.RunspacePool=$pool
                [void]$ps.AddScript($workerScript)
                [void]$ps.AddArgument($file.FullName)
                [void]$ps.AddArgument($script:RccuImageMagick.Path)
                [void]$ps.AddArgument((-not $script:ScanOnlyMode))
                [void]$jobs.Add([pscustomobject]@{PowerShell=$ps;AsyncResult=$ps.BeginInvoke();File=$file})
                $next++
            }
            $finished=@($jobs | Where-Object {$_.AsyncResult.IsCompleted})
            if ($finished.Count -eq 0) { [System.Windows.Forms.Application]::DoEvents(); [System.Threading.Thread]::Sleep(25); continue }
            foreach ($job in $finished) {
                $result=$null
                try { $result=@($job.PowerShell.EndInvoke($job.AsyncResult)) | Select-Object -Last 1 } catch { $result=[pscustomobject]@{Success=$false;Path=$job.File.FullName;NewPath=$null;Temp=$null;Width=0;Height=0;Frames=0;Skipped=$false;Reason=$_.Exception.Message} }
                $completed++
                $percent=[int][math]::Floor(($completed/[double]$total)*100)
                try {
                    if ($result.Success -and $result.Skipped) {
                        Add-Content -LiteralPath $PngLog -Value "SKIPPED | $($job.File.FullName) | $($result.Reason)"
                    }
                    elseif ($result.Success -and $script:ScanOnlyMode) {
                        if ($job.File.Extension.ToLowerInvariant() -eq '.png') { Add-Content -LiteralPath $PngLog -Value "WOULD OPTIMIZE | $($job.File.FullName) | $($result.Width)x$($result.Height)" }
                        else { Add-Content -LiteralPath $PngLog -Value "WOULD CONVERT | $($job.File.FullName) -> $($result.NewPath) | $($result.Width)x$($result.Height)" }
                    }
                    elseif ($result.Success -and $result.Temp -and (Test-Path -LiteralPath $result.Temp -PathType Leaf)) {
                        $source=$job.File.FullName; $newPath=$result.NewPath
                        # Completion is serialized here, so target replacement/recycle is never concurrent.
                        if ($newPath -ieq $source) {
                            Move-FileToRecycleBin -Path $source
                            Move-Item -LiteralPath $result.Temp -Destination $newPath -Force
                            [void]$reencodedPng.Add($source)
                            Add-Content -LiteralPath $PngLog -Value "OPTIMIZED | $source | $($result.Width)x$($result.Height)"
                        } else {
                            if (Test-Path -LiteralPath $newPath -PathType Leaf) {
                                throw "PNG destination collision: '$newPath' already exists. The original '$source' and existing PNG were both preserved; resolve the collision manually and rerun Stage 8."
                            }
                            Move-FileToRecycleBin -Path $source
                            Move-Item -LiteralPath $result.Temp -Destination $newPath -ErrorAction Stop
                            [void]$converted.Add([pscustomobject]@{Old=$source;New=$newPath})
                            Add-Content -LiteralPath $PngLog -Value "CONVERTED | $source -> $newPath | $($result.Width)x$($result.Height)"
                        }
                        $oldRelative=(Get-RelativePath $Root $source).Replace('\','/')
                        $newRelative='./' + (Get-RelativePath $Root $newPath).Replace('\','/')
                        $xmlMoveMap[$oldRelative.ToLowerInvariant()]=$newRelative
                    }
                    else {
                        [void]$failed.Add([pscustomobject]@{Path=$job.File.FullName;Reason=$result.Reason})
                        Add-Content -LiteralPath $PngLog -Value "FAILED | $($job.File.FullName) | $($result.Reason)"
                    }
                }
                catch {
                    [void]$failed.Add([pscustomobject]@{Path=$job.File.FullName;Reason=$_.Exception.Message})
                    Add-Content -LiteralPath $PngLog -Value "FAILED REPLACEMENT | $($job.File.FullName) | $($_.Exception.Message)"
                }
                finally {
                    if ($result.Temp -and (Test-Path -LiteralPath $result.Temp -PathType Leaf)) { Remove-Item -LiteralPath $result.Temp -Force -ErrorAction SilentlyContinue }
                    $job.PowerShell.Dispose(); [void]$jobs.Remove($job)
                    Update-Stage 8 $percent "Processed image $completed of $total - $($job.File.Name)"
                }
            }
            [System.Windows.Forms.Application]::DoEvents()
        }
    }
    finally {
        foreach($job in @($jobs)){try{$job.PowerShell.Stop()}catch{};try{$job.PowerShell.Dispose()}catch{}}
        try{$pool.Close();$pool.Dispose()}catch{}
    }

    if ($script:StageSkipRequested[8]) {
        Set-StageSkipped 8 "STAGE 8 skipped by user. Converted $($converted.Count); optimized PNG $($reencodedPng.Count); skipped/failed $($failed.Count)."
        return $false
    }
    if ($script:StopRequested) {
        Update-Stage 8 100 "Stopped. Converted $($converted.Count); optimized PNG $($reencodedPng.Count); skipped/failed $($failed.Count)."
        return $false
    }

    $xmlUpdated=0
    if ($null -ne $WorkingXml -and $xmlMoveMap.Count -gt 0) {
        foreach($node in @(Get-XmlGameNodes $WorkingXml)){
            foreach($child in @($node.ChildNodes)){
                if($child.NodeType -ne [System.Xml.XmlNodeType]::Element){continue}
                $value=([string]$child.InnerText).Trim(); if([string]::IsNullOrWhiteSpace($value)){continue}
                try{$resolved=Resolve-XmlPath $value;if($null -eq $resolved){continue};$relative=(Get-RelativePath $Root $resolved).Replace('\','/');$key=$relative.ToLowerInvariant();if($xmlMoveMap.ContainsKey($key)){$child.InnerText=$xmlMoveMap[$key];$xmlUpdated++}}catch{}
            }
        }
    }

    $processed=@($images | ForEach-Object { Get-RelativePath $Root $_.FullName })
    Add-Content -LiteralPath $PngLog -Value ""
    Add-Content -LiteralPath $PngLog -Value "Converted: $($converted.Count)"
    Add-Content -LiteralPath $PngLog -Value "Optimized existing PNG: $($reencodedPng.Count)"
    Add-Content -LiteralPath $PngLog -Value "Skipped/failed: $($failed.Count)"
    Add-Content -LiteralPath $PngLog -Value "XML references updated: $xmlUpdated"
    Add-Content -LiteralPath $PngLog -Value "Workers used: $Stage8Threads"
    $postInventory = @(Get-RccuStage8ImageFiles)
    $postInventoryFingerprint = Get-RccuImageInventoryFingerprint $postInventory
    $sidecar=[pscustomobject]@{Stage=8;Version=$script:RccuVersion;Created=(Get-Date);Root=$Root;PostInventoryFingerprint=$postInventoryFingerprint;ScanOnly=[bool]$script:ScanOnlyMode;Completed=((-not $script:ScanOnlyMode) -and ($failed.Count -eq 0));Processed=@($processed);Converted=@($converted);OptimizedPng=@($reencodedPng);Failed=@($failed)}
    Write-RccuStageSidecar 8 $sidecar
    Write-Host "PNG/ImageMagick complete: converted=$($converted.Count), optimized PNG=$($reencodedPng.Count), skipped/failed=$($failed.Count), XML references updated=$xmlUpdated, workers=$Stage8Threads"
    Update-Stage 8 100 "ImageMagick optimization complete. Converted $($converted.Count); optimized PNG $($reencodedPng.Count); skipped/failed $($failed.Count)."
    return [PSCustomObject]@{Xml=$WorkingXml;Converted=@($converted);ReencodedPng=@($reencodedPng);Failed=@($failed);XmlUpdated=$xmlUpdated}
}

# ============================================================
# STAGE 12 - XML REPAIR
# ============================================================

function Invoke-XmlRepair {
    param(
        [xml]$SourceXml,
        $MediaAudit
    )

    $XmlRepairLog = Join-Path $Root "000-Stage_12_XML_Repair.txt"

    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 12 - XML REPAIR"
    Write-Host "============================================================"

    $previousChoice = Invoke-RccuStagePreviousDecision 12
    if($previousChoice -eq 'YES'){Write-Host 'Stage 12 previous XML-change report accepted for reuse context. RCCU will safely recompute/apply XML changes against the current TEST XML; old XML mutations are never blindly replayed.'}

    Set-Content -LiteralPath $XmlRepairLog -Value "RCCU Stage 12 - XML Repair - $(Get-Date)"
    Add-Content -LiteralPath $XmlRepairLog -Value "System root: $Root"
    Add-Content -LiteralPath $XmlRepairLog -Value "Working XML: $TestXml"
    Add-Content -LiteralPath $XmlRepairLog -Value ""
    if ($script:Stage4XmlMoveLogLines.Count -gt 0) {
        Add-Content -LiteralPath $XmlRepairLog -Value "Stage 4 XML path updates:"
        foreach ($stage4LogLine in @($script:Stage4XmlMoveLogLines)) {
            Add-Content -LiteralPath $XmlRepairLog -Value $stage4LogLine
        }
        Add-Content -LiteralPath $XmlRepairLog -Value ""
    }

    if ($null -eq $SourceXml) {
        Update-Stage 12 100 "XML repair stopped because the working TEST XML was not available."
        return $null
    }

    # Also run the legacy false-initialism cleanup when Stage 11 was not selected.
    $legacySnapshotForCleanup = Read-RccuStageSidecar 11
    $legacyWeakRefsRemoved = Remove-RccuWeakInitialismXmlReferences -Xml $SourceXml -LogPath $XmlRepairLog -LegacySnapshot $legacySnapshotForCleanup
    if ($legacyWeakRefsRemoved -gt 0) { Save-XmlSafe $SourceXml $TestXml }

    # Remove inherited RCCU output files mistakenly recorded as games by older
    # builds. They are generated artifacts, not ROM/source entries, even when
    # the sidecar file still exists on disk.
    $removedGeneratedGameEntries = 0
    foreach ($gameNode in @(Get-XmlGameNodes $SourceXml)) {
        $gamePathText = Get-XmlNodeText $gameNode 'path'
        $gamePathFull = $null
        try { if (-not [string]::IsNullOrWhiteSpace($gamePathText)) { $gamePathFull = Resolve-XmlPath $gamePathText } } catch { $gamePathFull = $null }
        $gamePathLeaf = ''
        try { $gamePathLeaf = [System.IO.Path]::GetFileName(($gamePathText -replace '/', '\')) } catch { }
        # Any .rccu file is RCCU-owned metadata, never a playable game/source,
        # even if it is missing on disk or has an unfamiliar filename.
        $knownGeneratedPath = ($gamePathLeaf -match '(?i)\.rccu$' -or $gamePathLeaf -match '(?i)^000-RCCU-Stage\d{2}-Results\.json$' -or $gamePathLeaf -match '(?i)^000-Stage[_-]?\d+_Results\.(?:json|rccu)$')
        $isGeneratedGameSource = $knownGeneratedPath
        if (-not $isGeneratedGameSource -and $gamePathFull -and (Test-Path -LiteralPath $gamePathFull -PathType Leaf)) {
            try { $isGeneratedGameSource = Test-IsRccuGeneratedArtifact (Get-Item -LiteralPath $gamePathFull -ErrorAction Stop) } catch { $isGeneratedGameSource = $false }
        }
        if ($isGeneratedGameSource) {
            $artifactName = Get-XmlNodeText $gameNode 'name'
            [void]$gameNode.ParentNode.RemoveChild($gameNode)
            $removedGeneratedGameEntries++
            Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | REMOVED GENERATED ARTIFACT GAME ENTRY | GAME=$artifactName | PATH=$gamePathText | REASON=RCCU-generated report/result files are not games"
        }
    }
    if ($removedGeneratedGameEntries -gt 0) { Write-Host "Removed $removedGeneratedGameEntries inherited RCCU-generated artifact game entr(y/ies)." }

    $sourceGameCount = @(Get-XmlGameNodes $SourceXml).Count

    if ($sourceGameCount -eq 0) {
        throw "STAGE 12 safety stop: gamelist_rccu.xml contains 0 game entries. No empty XML may replace the working library."
    }

    Save-XmlSafe $SourceXml $TestXml

    $Xml = Load-XmlSafe $TestXml

    if ($null -eq $Xml -or $null -eq $Xml.DocumentElement) {
        throw "STAGE 12 could not reload gamelist_rccu.xml after saving it."
    }

    $loadedGameCount = @(Get-XmlGameNodes $Xml).Count

    if ($loadedGameCount -ne $sourceGameCount) {
        throw "STAGE 12 XML validation failed after save: expected $sourceGameCount game entries but reloaded $loadedGameCount."
    }

    # RetroBat's media tag is <cartridge> (singular). Older RCCU runs emitted
    # <cartridges>, sometimes alongside an identical <cartridge> element.
    # Migrate the legacy spelling without discarding a valid path.
    $cartridgeTagMigrations = 0
    foreach ($cartridgeGame in @(Get-XmlGameNodes $Xml)) {
        $legacyCartridgeNodes = @($cartridgeGame.ChildNodes | Where-Object {
            $_.NodeType -eq [System.Xml.XmlNodeType]::Element -and $_.Name -ieq 'cartridges'
        })
        foreach ($legacyCartridge in $legacyCartridgeNodes) {
            $legacyValue = ([string]$legacyCartridge.InnerText).Trim()
            $currentCartridgeNodes = @($cartridgeGame.ChildNodes | Where-Object {
                $_.NodeType -eq [System.Xml.XmlNodeType]::Element -and $_.Name -ieq 'cartridge'
            })
            if ($currentCartridgeNodes.Count -eq 0) {
                $newCartridge = $Xml.CreateElement('cartridge')
                $newCartridge.InnerText = $legacyValue
                [void]$cartridgeGame.InsertBefore($newCartridge, $legacyCartridge)
                [void]$cartridgeGame.RemoveChild($legacyCartridge)
                $cartridgeTagMigrations++
                Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | MIGRATED LEGACY TAG | GAME=$(Get-XmlNodeText $cartridgeGame 'name') | OLD_TAG=<cartridges> | NEW_TAG=<cartridge> | PATH=$legacyValue"
                continue
            }

            # Prefer an existing valid singular tag. If it is stale but the
            # legacy plural path exists, carry that path forward before removal.
            $currentValid = $false
            foreach ($currentCartridge in $currentCartridgeNodes) {
                $currentValue = ([string]$currentCartridge.InnerText).Trim()
                if (Test-RccuTemporaryMediaPath $currentValue) { continue }
                try { $currentFull = Resolve-XmlPath $currentValue } catch { $currentFull = $null }
                if ($currentFull -and (Test-Path -LiteralPath $currentFull -PathType Leaf)) { $currentValid = $true; break }
            }
            $legacyValid = $false
            if (-not [string]::IsNullOrWhiteSpace($legacyValue) -and -not (Test-RccuTemporaryMediaPath $legacyValue)) {
                try { $legacyFull = Resolve-XmlPath $legacyValue } catch { $legacyFull = $null }
                if ($legacyFull -and (Test-Path -LiteralPath $legacyFull -PathType Leaf)) { $legacyValid = $true }
            }
            if (-not $currentValid -and $legacyValid) {
                $currentCartridgeNodes[0].InnerText = $legacyValue
            }
            [void]$cartridgeGame.RemoveChild($legacyCartridge)
            $cartridgeTagMigrations++
            Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | REMOVED LEGACY TAG | GAME=$(Get-XmlNodeText $cartridgeGame 'name') | OLD_TAG=<cartridges> | NEW_TAG=<cartridge> | PATH=$legacyValue | REASON=Standard singular tag retained; legacy plural tag removed"
        }
    }
    if ($cartridgeTagMigrations -gt 0) {
        Add-Content -LiteralPath $XmlRepairLog -Value "LEGACY CARTRIDGE TAG MIGRATIONS=$cartridgeTagMigrations"
    }

    # --------------------------------------------------------
    # REMOVE XML MEDIA REFERENCES TO FILES THAT NO LONGER EXIST
    # --------------------------------------------------------

    Write-Host ""
    Write-Host "Checking XML for references to deleted/missing media..."

    $removedBrokenRefs = 0
    $gameNodesForCleanup = @(Get-XmlGameNodes $Xml)

    foreach ($node in $gameNodesForCleanup) {

        if ($script:StageSkipRequested[12]) {
            Write-Host "STAGE 12 skipped by user during XML cleanup."
            Save-XmlSafe $Xml $TestXml
            Set-StageSkipped 12 "STAGE 12 skipped by user during XML repair. Changes made before the skip were saved."
            return $Xml
        }

        foreach ($child in @($node.ChildNodes)) {

            if ($child.NodeType -ne [System.Xml.XmlNodeType]::Element) {
                continue
            }

            if (
                $child.Name -eq "path" -or
                $child.Name -eq "name" -or
                $child.Name -eq "desc" -or
                $child.Name -eq "rating" -or
                $child.Name -eq "releasedate" -or
                $child.Name -eq "developer" -or
                $child.Name -eq "publisher" -or
                $child.Name -eq "genre" -or
                $child.Name -eq "players" -or
                $child.Name -eq "playcount" -or
                $child.Name -eq "lastplayed" -or
                $child.Name -eq "favorite" -or
                $child.Name -eq "kidgame"
            ) {
                continue
            }

            $value = ([string]$child.InnerText).Trim()

            # Check temp markers before path-shape validation so malformed or
            # legacy values without ./ cannot retain an RCCU intermediate image.
            if (Test-RccuTemporaryMediaPath $value) {
                Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | REMOVED RCCU TEMP REFERENCE | GAME=$($node.name) | TAG=<$($child.Name)> | PATH=$value | REASON=Generated temporary image is not valid final media"
                [void]$node.RemoveChild($child)
                $removedBrokenRefs++
                continue
            }

            # .rccu is RCCU's private sidecar format, not RetroBat media. Reject
            # it before path-shape checks so even bare values such as foo.rccu
            # cannot survive XML repair.
            if ($value -match '(?i)\.rccu$') {
                Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | REMOVED RCCU SIDECAR REFERENCE | GAME=$($node.name) | TAG=<$($child.Name)> | PATH=$value | REASON=.rccu sidecar files are not valid game/media XML targets"
                [void]$node.RemoveChild($child)
                $removedBrokenRefs++
                continue
            }

            if (-not ($value.StartsWith('./') -or $value.StartsWith('.\') -or $value -match '^[^:]+[\\/]')) {
                continue
            }

            $mediaFull = Resolve-XmlPath $value

            # Stage 4 may have moved this exact physical file.  Never delete an
            # XML reference merely because its old path is gone; first consult
            # the authoritative Stage 4 move map and rewrite it to the verified
            # new path.
            if (-not (Test-Path -LiteralPath $mediaFull -PathType Leaf)) {
                $stage4NewPath = Get-Stage4MovedPath $mediaFull
                if ($null -ne $stage4NewPath -and (Test-Path -LiteralPath $stage4NewPath -PathType Leaf)) {
                    $newRelative = './' + (Get-RelativePath $Root $stage4NewPath).Replace('\','/')
                    $oldValue = $child.InnerText
                    $child.InnerText = $newRelative
                    Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | UPDATED MOVED MEDIA | GAME=$($node.name) | TAG=<$($child.Name)> | OLD=$oldValue | NEW=$newRelative | REASON=Stage 4 move-map safety repair"
                    continue
                }

                # Defer deletion until physical media matching has had a chance
                # to restore this tag. A stale path may be recoverable from a
                # renamed/reorganized media file elsewhere in the system tree.
                # Removing it here would also make the later repair logic treat
                # the tag as absent without retaining any trace of the old ref.
                Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | DEFERRED | GAME=$($node.name) | TAG=<$($child.Name)> | PATH=$value | REASON=Missing path retained until matched-media repair completes"
            }
        }
    }

    # Persist the removal of temp references before moving their physical files
    # to the recovery bin. If RCCU is interrupted during cleanup, the XML on disk
    # will not retain pointers to the temp files that were just recycled.
    Save-XmlSafe $Xml $TestXml
    Write-Host "Broken XML media references removed: $removedBrokenRefs"

    # Once stale temp pointers have been removed from the working XML, recycle
    # abandoned RCCU intermediate images. Never permanently delete these files;
    # locked or inaccessible temps are logged and remain excluded from scans.
    $tempArtifacts = @(
        Get-ChildItem -LiteralPath $Root -File -Recurse -ErrorAction SilentlyContinue |
        Where-Object {
            -not (Test-IsRccuRecoveryPath $_.FullName) -and
            $_.Name -match '(?i)\.RCCU(?:PngTemp|CropTemp)(?:\.|$)'
        }
    )
    $recycledTempArtifacts = 0
    foreach ($tempArtifact in $tempArtifacts) {
        try {
            Move-FileToRecycleBin -Path $tempArtifact.FullName
            $recycledTempArtifacts++
            Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | RECYCLED RCCU TEMP ARTIFACT | PATH=$($tempArtifact.FullName) | REASON=Orphaned intermediate image after XML temp-reference cleanup"
        } catch {
            Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | TEMP ARTIFACT RECYCLE FAILED | PATH=$($tempArtifact.FullName) | ERROR=$($_.Exception.Message) | NOTE=File remains excluded from media discovery"
        }
    }
    if ($recycledTempArtifacts -gt 0) { Write-Host "Recycled $recycledTempArtifacts orphaned RCCU temporary image(s)." }

    $gameNodes = @(Get-XmlGameNodes $Xml)

    $nodeMap = @{}

    foreach ($node in $gameNodes) {

        $key = Get-GameNodeKey $node

        if ($key -ne "") {
            $nodeMap[$key] = $node
        }
    }

    # --------------------------------------------------------
    # ADD GAME ENTRIES THAT EXIST ON DISK BUT ARE MISSING FROM XML
    # --------------------------------------------------------
    #
    # Stage 10 removes stale XML entries whose source files are gone.
    # STAGE 12 now performs the complementary repair: every real game/source
    # file currently in the selected root that is absent from the TEST XML
    # receives a minimal, valid <game> entry.
    #
    # The new entry deliberately contains only information we can know safely:
    #   <path>./actual-file.ext</path>
    #   <name>actual-file-without-extension</name>
    #
    # Recognized media is added immediately afterward by the existing media
    # repair logic, so a newly-created game entry can receive its image/video
    # tags in the same run.
    # --------------------------------------------------------

    $actualGameFiles = @(Get-GameFiles)
    $newGameEntries = 0

    foreach ($gameFile in $actualGameFiles) {

        if ($script:StageSkipRequested[12]) {
            Save-XmlSafe $Xml $TestXml

            Write-Host "STAGE 12 skipped by user while adding missing game entries."

            Set-StageSkipped 12 "STAGE 12 skipped by user. Removed $removedBrokenRefs broken XML media refs and added $newGameEntries missing game entries before the skip."

            return $Xml
        }

        $key = Get-NormalName $gameFile.Name

        if ($nodeMap.ContainsKey($key)) {
            continue
        }

        $relativeGamePath = "./" + (Get-RelativePath $Root $gameFile.FullName)
        $gameName = [System.IO.Path]::GetFileNameWithoutExtension($gameFile.Name)

        # Use the same parent that contains existing <game> nodes whenever
        # possible.  This preserves the XML's existing structure.
        $parentNode = $null
        if ($gameNodes.Count -gt 0) {
            $parentNode = $gameNodes[0].ParentNode
        }
        if ($null -eq $parentNode) {
            $parentNode = $Xml.DocumentElement
        }

        $newGame = $Xml.CreateElement("game")

        $pathElement = $Xml.CreateElement("path")
        $pathElement.InnerText = $relativeGamePath
        [void]$newGame.AppendChild($pathElement)

        $nameElement = $Xml.CreateElement("name")
        $nameElement.InnerText = $gameName
        [void]$newGame.AppendChild($nameElement)

        [void]$parentNode.AppendChild($newGame)

        $nodeMap[$key] = $newGame
        $newGameEntries++

        Write-Host "Added missing game entry:"
        Write-Host "  Game: $gameName"
        Write-Host "  Path: $relativeGamePath"

        Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | ADDED GAME | GAME=$gameName | TAG=<game> | PATH=$relativeGamePath | REASON=Game/source file exists on disk but was missing from XML"
    }

    if ($newGameEntries -gt 0) {
        Write-Host "Missing game entries added to TEST XML: $newGameEntries"
    }
    else {
        Write-Host "No missing game entries were found."
    }

    # Rebuild the node map from the XML after adding entries so recognized
    # media can be attached to newly-created game nodes as well.
    $gameNodes = @(Get-XmlGameNodes $Xml)
    $nodeMap = @{}

    foreach ($node in $gameNodes) {
        $key = Get-GameNodeKey $node
        if ($key -ne "") {
            $nodeMap[$key] = $node
        }
    }

    # XML-REPAIR FALLBACK: independently associate physical media with the
    # existing gamelist entries. This is deliberately separate from Stage 11's
    # Recognized list because this repair used to fill missing XML tags even
    # when the general media audit failed to classify a file. Directory-derived
    # media tags come from Get-MediaFiles; a unique exact/normalized title match
    # is required before anything is added. Existing XML refs are never replaced.
    $recognizedList = New-Object System.Collections.ArrayList
    $recognizedMediaPaths = @{}
    foreach ($knownMatch in @($MediaAudit.Recognized)) {
        if ($null -eq $knownMatch -or $null -eq $knownMatch.Media -or $null -eq $knownMatch.Media.File) { continue }
        # Stage 12 only trusts current, real physical media. This rejects stale
        # sidecar objects and any temp path even if an older audit recognized it.
        if (Test-RccuTemporaryMediaPath $knownMatch.Media.File.FullName) { continue }
        if (-not (Test-Path -LiteralPath $knownMatch.Media.File.FullName -PathType Leaf)) { continue }
        if (Test-IsRccuGeneratedArtifact $knownMatch.Media.File) { continue }
        $knownIndex = $recognizedList.Add($knownMatch)
        try { $recognizedMediaPaths[[System.IO.Path]::GetFullPath($knownMatch.Media.File.FullName).ToLowerInvariant()] = [int]$knownIndex } catch { }
    }

    $xmlMediaGameIndex = @{}
    $xmlMediaGameStrictIndex = @{}
    $xmlMediaNodeByPath = @{}
    foreach ($xmlGameNode in $gameNodes) {
        $xmlPathValue = Get-XmlNodeText $xmlGameNode 'path'
        $xmlNameValue = Get-XmlNodeText $xmlGameNode 'name'
        if ([string]::IsNullOrWhiteSpace($xmlPathValue) -and [string]::IsNullOrWhiteSpace($xmlNameValue)) { continue }

        # XML repair must consider every game entry, not only entries whose
        # source ROM path currently resolves to a physical file. A valid media
        # file can still be matched to an existing gamelist entry when the ROM
        # was moved, is represented by a folder, or the XML path is stale. The
        # XML node itself is the authoritative destination for the new tag.
        $xmlGameFullPath = $null
        if (-not [string]::IsNullOrWhiteSpace($xmlPathValue)) {
            try { $xmlGameFullPath = Resolve-XmlPath $xmlPathValue } catch { $xmlGameFullPath = $null }
        }
        $xmlGameFile = $null
        if ($xmlGameFullPath -and (Test-Path -LiteralPath $xmlGameFullPath -PathType Leaf)) {
            try { $xmlGameFile = Get-Item -LiteralPath $xmlGameFullPath -ErrorAction Stop } catch { $xmlGameFile = $null }
        }
        if ($null -eq $xmlGameFile) {
            $pathLeaf = if (-not [string]::IsNullOrWhiteSpace($xmlPathValue)) { [System.IO.Path]::GetFileName(($xmlPathValue -replace '/', '\')) } else { '' }
            if ([string]::IsNullOrWhiteSpace($xmlGameFullPath)) {
                try { $xmlGameFullPath = if (-not [string]::IsNullOrWhiteSpace($xmlPathValue)) { [System.IO.Path]::GetFullPath((Join-Path $Root ($xmlPathValue -replace '/', '\').TrimStart('.','\'))) } else { 'xml-node:' + [guid]::NewGuid().ToString('N') } } catch { $xmlGameFullPath = 'xml-node:' + [guid]::NewGuid().ToString('N') }
            }
            $xmlGameFile = [pscustomobject]@{
                Name = if (-not [string]::IsNullOrWhiteSpace($pathLeaf)) { $pathLeaf } else { [string]$xmlNameValue }
                FullName = [string]$xmlGameFullPath
            }
        }
        # Preserve the exact XML node for this source identity even when its
        # source path is stale. The media match will attach directly to this node.
        $xmlMediaNodeByPath[$xmlGameFile.FullName.ToLowerInvariant()] = $xmlGameNode

        # Use the full XML source path (including its known extension) rather
        # than a pre-stripped path alias. That preserves dotted title endings.
        $aliasNames = @($xmlNameValue, $xmlPathValue)
        $aliasKeys = New-Object System.Collections.Generic.HashSet[string] ([System.StringComparer]::OrdinalIgnoreCase)
        $strictAliasKeys = New-Object System.Collections.Generic.HashSet[string] ([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($aliasName in $aliasNames) {
            if ([string]::IsNullOrWhiteSpace([string]$aliasName)) { continue }
            $normalAlias = Get-NormalName ([string]$aliasName)
            $titleAlias = Get-RccuMediaTitleKey ([string]$aliasName)
            $strictAlias = Get-RccuStrictMediaMatchKey ([string]$aliasName)
            if (-not [string]::IsNullOrWhiteSpace($normalAlias)) { [void]$aliasKeys.Add($normalAlias) }
            if (-not [string]::IsNullOrWhiteSpace($titleAlias)) { [void]$aliasKeys.Add($titleAlias) }
            if (-not [string]::IsNullOrWhiteSpace($strictAlias)) { [void]$strictAliasKeys.Add($strictAlias) }
        }
        foreach ($aliasKey in $aliasKeys) {
            if (-not $xmlMediaGameIndex.ContainsKey($aliasKey)) {
                $xmlMediaGameIndex[$aliasKey] = New-Object System.Collections.ArrayList
            }
            $sameFile = @($xmlMediaGameIndex[$aliasKey] | Where-Object { $_.FullName -ieq $xmlGameFile.FullName })
            if ($sameFile.Count -eq 0) { [void]$xmlMediaGameIndex[$aliasKey].Add($xmlGameFile) }
        }
        foreach ($strictAlias in $strictAliasKeys) {
            if (-not $xmlMediaGameStrictIndex.ContainsKey($strictAlias)) {
                $xmlMediaGameStrictIndex[$strictAlias] = New-Object System.Collections.ArrayList
            }
            $sameStrictFile = @($xmlMediaGameStrictIndex[$strictAlias] | Where-Object { $_.FullName -ieq $xmlGameFile.FullName })
            if ($sameStrictFile.Count -eq 0) { [void]$xmlMediaGameStrictIndex[$strictAlias].Add($xmlGameFile) }
        }

    }

    $xmlRepairFallbackCount = 0
    foreach ($mediaCandidate in @(Get-MediaFiles)) {
        if ($null -eq $mediaCandidate -or $null -eq $mediaCandidate.File) { continue }
        $physicalMediaKey = $null
        try { $physicalMediaKey = [System.IO.Path]::GetFullPath($mediaCandidate.File.FullName).ToLowerInvariant() } catch { }
        if ($null -eq $physicalMediaKey) { continue }

        # Do not skip a media file merely because Stage 11 recognized it: Stage
        # 10 can associate a title alias with the wrong physical game file, and
        # that association can then fail to locate the corresponding XML node.
        # The exact XML <path> plus a unique title match is a stronger anchor.
        $wasRecognized = $recognizedMediaPaths.ContainsKey($physicalMediaKey)
        $mediaStem = Get-MediaBaseName $mediaCandidate.File
        $mediaKeys = New-Object System.Collections.Generic.HashSet[string] ([System.StringComparer]::OrdinalIgnoreCase)
        $normalMediaKey = Get-NormalName $mediaStem
        $titleMediaKey = Get-RccuMediaTitleKey $mediaStem
        if (-not [string]::IsNullOrWhiteSpace($normalMediaKey)) { [void]$mediaKeys.Add($normalMediaKey) }
        if (-not [string]::IsNullOrWhiteSpace($titleMediaKey)) { [void]$mediaKeys.Add($titleMediaKey) }

        $possibleGames = New-Object System.Collections.ArrayList
        $possiblePaths = @{}
        $strictMediaKey = Get-RccuStrictMediaMatchKey $mediaStem
        if (-not [string]::IsNullOrWhiteSpace($strictMediaKey) -and $xmlMediaGameStrictIndex.ContainsKey($strictMediaKey)) {
            foreach ($possibleGame in @($xmlMediaGameStrictIndex[$strictMediaKey])) {
                $possibleGameKey = $possibleGame.FullName.ToLowerInvariant()
                if (-not $possiblePaths.ContainsKey($possibleGameKey)) {
                    $possiblePaths[$possibleGameKey] = $true
                    [void]$possibleGames.Add($possibleGame)
                }
            }
        }
        # Only broaden to region/release-normalized keys when no strict identity
        # candidate exists. A unique exact regional/revision match must not be
        # turned into multiple possible matches by weaker aliases belonging to sibling variants.
        if ($possibleGames.Count -eq 0) {
            foreach ($mediaKey in $mediaKeys) {
                if (-not $xmlMediaGameIndex.ContainsKey($mediaKey)) { continue }
                foreach ($possibleGame in @($xmlMediaGameIndex[$mediaKey])) {
                    $possibleGameKey = $possibleGame.FullName.ToLowerInvariant()
                    if (-not $possiblePaths.ContainsKey($possibleGameKey)) {
                        $possiblePaths[$possibleGameKey] = $true
                        [void]$possibleGames.Add($possibleGame)
                    }
                }
            }
        }

        if ($possibleGames.Count -eq 1) {
            $fallbackGame = $possibleGames[0]
            $needsFallback = $true
            if ($wasRecognized) {
                $existingMatchIndex = [int]$recognizedMediaPaths[$physicalMediaKey]
                $existingMatch = $recognizedList[$existingMatchIndex]
                if ($null -ne $existingMatch.Game -and $existingMatch.Game.FullName -ieq $fallbackGame.FullName) {
                    $needsFallback = $false
                }
                else {
                    # Replace only the in-memory game association, not any XML
                    # reference. XML repair will still preserve a valid existing
                    # tag and report it as already matched rather than overwrite it.
                    $fallbackNode = $null
                    if ($xmlMediaNodeByPath.ContainsKey($fallbackGame.FullName.ToLowerInvariant())) {
                        $fallbackNode = $xmlMediaNodeByPath[$fallbackGame.FullName.ToLowerInvariant()]
                    }
                    $recognizedList[$existingMatchIndex] = [pscustomobject]@{
                        Media = $mediaCandidate
                        Game = $fallbackGame
                        XmlNode = $fallbackNode
                        MatchType = 'XML REPAIR DIRECT FILENAME (corrected Stage 11 association)'
                    }
                    $xmlRepairFallbackCount++
                    Write-Host "XML repair corrected Stage 11 association: <$($mediaCandidate.Tag)> $($mediaCandidate.File.Name) -> $($fallbackGame.Name)"
                    Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | XML REPAIR MATCH CORRECTED | GAME=$($fallbackGame.Name) | TAG=<$($mediaCandidate.Tag)> | MEDIA=$($mediaCandidate.RelativePath) | REASON=Unique exact/normalized media filename match against existing XML name/path corrected Stage 11 association"
                }
            }
            if ($needsFallback) {
                $fallbackNode = $null
                if ($xmlMediaNodeByPath.ContainsKey($fallbackGame.FullName.ToLowerInvariant())) {
                    $fallbackNode = $xmlMediaNodeByPath[$fallbackGame.FullName.ToLowerInvariant()]
                }
                [void]$recognizedList.Add([pscustomobject]@{
                    Media = $mediaCandidate
                    Game = $fallbackGame
                    XmlNode = $fallbackNode
                    MatchType = 'XML REPAIR DIRECT FILENAME'
                })
                $recognizedMediaPaths[$physicalMediaKey] = [int]($recognizedList.Count - 1)
                $xmlRepairFallbackCount++
                Write-Host "XML repair fallback matched media by directory tag and unique XML game name: <$($mediaCandidate.Tag)> $($mediaCandidate.File.Name) -> $($fallbackGame.Name)"
                Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | XML REPAIR FALLBACK MATCH | GAME=$($fallbackGame.Name) | TAG=<$($mediaCandidate.Tag)> | MEDIA=$($mediaCandidate.RelativePath) | REASON=Unique exact/normalized media filename match against existing XML name/path"
            }
        }
    }
    if ($xmlRepairFallbackCount -gt 0) {
        Write-Host "XML repair direct matching recovered $xmlRepairFallbackCount media file(s) that Stage 11 did not recognize."
    }

    $recognized = @($recognizedList.ToArray())
    $discoveredMedia = @(Get-MediaFiles)
    $physicalMediaByPath = @{}
    foreach ($physicalMedia in $discoveredMedia) {
        if ($null -eq $physicalMedia -or $null -eq $physicalMedia.File) { continue }
        try { $physicalMediaByPath[[System.IO.Path]::GetFullPath($physicalMedia.File.FullName).ToLowerInvariant()] = $physicalMedia } catch { }
    }
    $recognizedPathSet = @{}
    foreach ($match in $recognized) {
        try { $recognizedPathSet[[System.IO.Path]::GetFullPath($match.Media.File.FullName).ToLowerInvariant()] = $true } catch { }
    }
    $fallbackUnmatched = 0
    $fallbackAmbiguous = 0
    foreach ($candidate in $discoveredMedia) {
        if ($null -eq $candidate -or $null -eq $candidate.File) { continue }
        $candidatePath = $candidate.File.FullName.ToLowerInvariant()
        if ($recognizedPathSet.ContainsKey($candidatePath)) { continue }
        $stem = Get-MediaBaseName $candidate.File
        $strictCandidateKey = Get-RccuStrictMediaMatchKey $stem
        $candidateGames = @{}
        if (-not [string]::IsNullOrWhiteSpace($strictCandidateKey) -and $xmlMediaGameStrictIndex.ContainsKey($strictCandidateKey)) {
            foreach ($candidateGame in @($xmlMediaGameStrictIndex[$strictCandidateKey])) { $candidateGames[$candidateGame.FullName.ToLowerInvariant()] = $candidateGame }
        }
        if ($candidateGames.Count -eq 0) {
            $candidateKeys = @((Get-NormalName $stem),(Get-RccuMediaTitleKey $stem)) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | Select-Object -Unique
            foreach ($candidateKey in $candidateKeys) {
                if ($xmlMediaGameIndex.ContainsKey($candidateKey)) {
                    foreach ($candidateGame in @($xmlMediaGameIndex[$candidateKey])) { $candidateGames[$candidateGame.FullName.ToLowerInvariant()] = $candidateGame }
                }
            }
        }
        if ($candidateGames.Count -gt 1) {
            $fallbackAmbiguous++
            Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | NEEDS REVIEW | TAG=<$($candidate.Tag)> | MEDIA=$($candidate.RelativePath) | CANDIDATES=$($candidateGames.Count) | REASON=Filename maps to more than one XML game; not guessed"
        } else {
            $fallbackUnmatched++
            Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | UNMATCHED MEDIA | TAG=<$($candidate.Tag)> | MEDIA=$($candidate.RelativePath) | REASON=No unique title match against existing XML game name or source path"
        }
    }
    Add-Content -LiteralPath $XmlRepairLog -Value "MEDIA DISCOVERY SUMMARY | PhysicalFilesDiscovered=$($discoveredMedia.Count) | UniqueFilesMatchedToGame=$($recognizedPathSet.Count) | Needs Review=$fallbackAmbiguous | Unmatched=$fallbackUnmatched"

    $total = $recognized.Count
    $added = 0
    $alreadyMatched = 0
    $index = 0

    foreach ($item in $recognized) {

        if ($script:StageSkipRequested[12]) {
            Save-XmlSafe $Xml $TestXml

            Write-Host "STAGE 12 skipped by user."

            Set-StageSkipped 12 "STAGE 12 skipped by user. Removed $removedBrokenRefs broken XML media refs and added $added media references before the skip."

            return $Xml
        }

        $index++

        if ($total -gt 0) {
            $percent = [int](($index / $total) * 100)
        }
        else {
            $percent = 100
        }

        Update-Stage 12 $percent "Checking XML media $index of $total"

        $media = $item.Media
        $game = $item.Game

        $key = Get-NormalName $game.Name
        $node = $null
        if ($null -ne $item.PSObject.Properties['XmlNode'] -and $null -ne $item.XmlNode) {
            $node = $item.XmlNode
        }

        if ($null -eq $node -and -not $nodeMap.ContainsKey($key)) {

            $candidate = @(
                $gameNodes |
                Where-Object {
                    (Get-GameNodeKey $_) -eq $key
                }
            )

            if ($candidate.Count -eq 1) {
                $node = $candidate[0]
            }
            else {
                continue
            }
        }
        elseif ($null -eq $node) {
            $node = $nodeMap[$key]
        }

        if ($null -eq $node) {
            Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | UNMATCHED XML NODE | MEDIA=$($media.RelativePath) | TAG=<$($media.Tag)> | GAME=$($game.Name) | REASON=Media was matched to a physical source but no corresponding XML node could be resolved"
            continue
        }

        $tag = ([string]$media.Tag).Trim().ToLowerInvariant()
        if ([string]::IsNullOrWhiteSpace($tag)) {
            Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | UNMATCHED TAG | MEDIA=$($media.RelativePath) | REASON=Directory/filename category did not map to an XML tag"
            continue
        }

        $existing = @(
            Get-ExistingMediaRefs $node |
            Where-Object {
                $_.Tag -eq $tag
            }
        )

        $relative = "./" + ([string]$media.RelativePath).Replace("\","/")

        $alreadyExists = $false

        foreach ($ref in $existing) {
            $sameReference = ($ref.Path.Replace('\','/').ToLowerInvariant() -eq $relative.ToLowerInvariant())
            if (-not $sameReference) {
                # Equivalent spellings such as ././media/file.png and
                # ./media/file.png resolve to the same physical asset. Treat
                # them as the same reference and normalize the XML in place.
                try {
                    $existingResolved = Resolve-XmlPath $ref.Path
                    $candidateResolved = [System.IO.Path]::GetFullPath($media.File.FullName)
                    $sameReference = ([System.IO.Path]::GetFullPath($existingResolved) -ieq $candidateResolved)
                } catch { $sameReference = $false }
            }
            if ($sameReference) {
                $alreadyExists = $true
                if ($null -ne $ref.Node -and $ref.Path.Replace('\','/') -cne $relative) {
                    $oldEquivalentPath = [string]$ref.Node.InnerText
                    $ref.Node.InnerText = $relative
                    Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | CANONICALIZED XML REF | GAME=$($game.Name) | TAG=<$tag> | OLD=$oldEquivalentPath | NEW=$relative | REASON=Existing tag already referenced the same physical media file"
                }
                break
            }
        }

        if ($alreadyExists) {
            continue
        }

        if ($existing.Count -gt 0) {
            # If the existing tag points to a missing file, prefer the verified
            # physical media match over preserving a stale reference. Only do
            # this when the candidate itself exists on disk (Get-MediaFiles
            # returns physical files); valid existing references remain intact.
            $replaceableList = New-Object System.Collections.ArrayList
            foreach ($existingRef in $existing) {
                if (Test-RccuTemporaryMediaPath $existingRef.Path) {
                    [void]$replaceableList.Add($existingRef)
                    continue
                }
                # A reference may only be preserved if its target currently
                # exists as a physical file. Resolve failures and missing files
                # are stale references and must remain eligible for replacement.
                $existingFull = $null
                try {
                    $existingFull = Resolve-XmlPath $existingRef.Path
                } catch {
                    $existingFull = $null
                }
                if ([string]::IsNullOrWhiteSpace([string]$existingFull)) {
                    [void]$replaceableList.Add($existingRef)
                    Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | STALE XML REF | GAME=$($game.Name) | TAG=<$tag> | PATH=$($existingRef.Path) | REASON=Existing media reference could not be resolved to a physical path; eligible for replacement"
                    continue
                }
                if (-not (Test-Path -LiteralPath $existingFull -PathType Leaf)) {
                    [void]$replaceableList.Add($existingRef)
                    Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | STALE XML REF | GAME=$($game.Name) | TAG=<$tag> | PATH=$($existingRef.Path) | RESOLVED=$existingFull | REASON=Existing media reference does not point to an existing file; eligible for replacement"
                    continue
                }
                # Existing, physically valid XML media references are preserved
                # even when their directory does not match RCCU's preferred
                # directory-derived tag. RetroBat commonly stores all media in
                # media/images; RCCU's optional subdirectory organization is not
                # grounds for replacing a valid reference. Only stale paths or
                # strong evidence that the filename belongs to another title can
                # make a reference replaceable.

                $gameStrictKey = Get-RccuStrictMediaMatchKey $game.Name
                $candidateStrictKey = Get-RccuStrictMediaMatchKey (Get-MediaBaseName $media.File)
                if (-not [string]::IsNullOrWhiteSpace($gameStrictKey) -and
                    $candidateStrictKey -ieq $gameStrictKey) {
                    try {
                        $existingFile = Get-Item -LiteralPath $existingFull -ErrorAction Stop
                        $existingStrictKey = Get-RccuStrictMediaMatchKey (Get-MediaBaseName $existingFile)
                        if (-not [string]::IsNullOrWhiteSpace($existingStrictKey) -and
                            $existingStrictKey -ine $gameStrictKey) {
                            [void]$replaceableList.Add($existingRef)
                        }
                    } catch { }
                }
            }
            $replaceable = @($replaceableList.ToArray())
            if ($replaceable.Count -gt 0) {
                $replaceRef = $replaceable[0]
                $replaceNode = $replaceRef.Node
                if ($null -eq $replaceNode) {
                    $replaceNode = @($node.ChildNodes | Where-Object {
                        $_.NodeType -eq [System.Xml.XmlNodeType]::Element -and
                        $_.Name -eq $tag -and $_.InnerText -eq $replaceRef.Path
                    } | Select-Object -First 1)[0]
                }
                if ($null -ne $replaceNode) {
                    $oldBrokenPath = [string]$replaceNode.InnerText
                    $replaceNode.InnerText = $relative
                    $added++
                    Write-Host "Repaired broken <$tag> reference for $($game.Name): $oldBrokenPath -> $relative"
                    Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | REPLACED XML REF | GAME=$($game.Name) | TAG=<$tag> | OLD=$oldBrokenPath | NEW=$relative | REASON=Matched physical media file found; replaced missing or strong wrong-title reference"
                    continue
                }
            }

            # Defensive final gate: never label a conflict as preservable unless
            # at least one existing reference for this tag still points to a file.
            # Missing/unresolvable references should already be in replaceableList;
            # this recheck protects against path-resolution edge cases.
            $validExistingRefs = @($existing | Where-Object {
                $resolvedExisting = $null
                try { $resolvedExisting = Resolve-XmlPath $_.Path } catch { }
                -not [string]::IsNullOrWhiteSpace([string]$resolvedExisting) -and
                    (Test-Path -LiteralPath $resolvedExisting -PathType Leaf)
            })
            if ($validExistingRefs.Count -eq 0) {
                Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | ERROR | GAME=$($game.Name) | TAG=<$tag> | REASON=No existing XML reference points to a physical file; preservation blocked"
                $invalidNode = @($existing | Where-Object { $null -ne $_.Node } | Select-Object -First 1)[0].Node
                if ($null -eq $invalidNode) {
                    $invalidNode = @($node.ChildNodes | Where-Object {
                        $_.NodeType -eq [System.Xml.XmlNodeType]::Element -and $_.Name -eq $tag
                    } | Select-Object -First 1)[0]
                }
                if ($null -ne $invalidNode) {
                    $oldInvalidPath = [string]$invalidNode.InnerText
                    $invalidNode.InnerText = $relative
                    $added++
                    Write-Host "Repaired invalid <$tag> reference for $($game.Name): $oldInvalidPath -> $relative"
                    Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | REPLACED XML REF | GAME=$($game.Name) | TAG=<$tag> | OLD=$oldInvalidPath | NEW=$relative | REASON=No valid existing physical reference remained; replaced with discovered media"
                }
                continue
            }

            $alreadyMatched++

            Write-Host ""
            Write-Host "ALREADY MATCHED - EXISTING REFERENCE PRESERVED:"
            Write-Host "  Game: $($game.Name)"
            Write-Host "  Tag : <$tag>"
            Write-Host "  Existing: $($validExistingRefs[0].Path)"
            Write-Host "  Discovered: $relative"
            Write-Host "  Note    : The existing XML reference points to a file on disk; the standard gamelist schema has one <$tag> field per game."
            Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | ALREADY MATCHED | GAME=$($game.Name) | TAG=<$tag> | EXISTING=$($validExistingRefs[0].Path) | DISCOVERED=$relative | STATUS=EXISTING_REFERENCE_PRESERVED | REASON=Existing XML media tag already points to a physical file; standard gamelist schema has one field per tag"

            continue
        }

        $newNode = $Xml.CreateElement($tag)

        $newNode.InnerText = $relative

        [void]$node.AppendChild($newNode)

        $added++

        Write-Host "Added <$tag> to $($game.Name): $relative"
        Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | ADDED | GAME=$($game.Name) | TAG=<$tag> | PATH=$relative"
    }

    # Final XML media integrity pass. Canonicalize valid physical references to
    # ./<actual-root-relative-path>, remove any temp pointer regardless of path
    # syntax, and remove only unresolved media refs after all matching attempts.
    $xmlMediaTagNames = @($MediaTagMap.Values | ForEach-Object { ([string]$_).ToLowerInvariant() } | Select-Object -Unique)
    foreach ($node in @(Get-XmlGameNodes $Xml)) {
        foreach ($child in @($node.ChildNodes)) {
            if ($child.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
            $tagName = $child.Name.ToLowerInvariant()
            if ($xmlMediaTagNames -notcontains $tagName) { continue }
            $value = ([string]$child.InnerText).Trim()
            if ([string]::IsNullOrWhiteSpace($value)) { continue }

            if (Test-RccuTemporaryMediaPath $value) {
                Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | REMOVED RCCU TEMP REFERENCE | GAME=$($node.name) | TAG=<$tagName> | PATH=$value | REASON=Temporary artifact cannot be a final XML media target"
                [void]$node.RemoveChild($child)
                $removedBrokenRefs++
                continue
            }

            # Repeat the sidecar guard in the final integrity pass so no .rccu
            # reference can survive even if introduced by an earlier repair step.
            if ($value -match '(?i)\.rccu$') {
                Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | REMOVED RCCU SIDECAR REFERENCE | GAME=$($node.name) | TAG=<$tagName> | PATH=$value | REASON=.rccu sidecar files are not valid final media targets"
                [void]$node.RemoveChild($child)
                $removedBrokenRefs++
                continue
            }

            # Leave non-path metadata alone; path-shaped values are normalized.
            $looksLikePath = ($value.StartsWith('./') -or $value.StartsWith('.\') -or $value -match '^[^:]+[\\/]')
            if (-not $looksLikePath) { continue }
            $resolved = $null
            try { $resolved = Resolve-XmlPath $value } catch { }
            if ($resolved -and (Test-Path -LiteralPath $resolved -PathType Leaf)) {
                # Do not remove an existing reference because its physical
                # directory maps to a different RCCU tag. The file may still be
                # a valid RetroBat reference under media/images; physical
                # existence takes precedence over RCCU's preferred organization.
                # Directory-derived tags are used when adding new references,
                # not as a reason to discard a valid existing one.
                try {
                    $relativePhysical = (Get-RelativePath $Root $resolved).Replace('\','/')
                    if (-not $relativePhysical.StartsWith('../') -and $relativePhysical -notmatch '^[A-Za-z]:/') {
                        $canonicalValue = './' + $relativePhysical.TrimStart('/')
                        if ($value.Replace('\','/') -cne $canonicalValue) {
                            $oldValue = $value
                            $child.InnerText = $canonicalValue
                            Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | CANONICALIZED XML REF | GAME=$($node.name) | TAG=<$tagName> | OLD=$oldValue | NEW=$canonicalValue"
                        }
                    }
                } catch { }
                continue
            }

            if ($looksLikePath) {
                Write-Host "Removing unresolved broken XML media reference after repair: $($node.name) <$tagName> $value"
                Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | REMOVED | GAME=$($node.name) | TAG=<$tagName> | PATH=$value | REASON=Still missing after matched-media repair completed"
                [void]$node.RemoveChild($child)
                $removedBrokenRefs++
            }
        }
    }

    # Multi-disc metadata inheritance: fill missing shared-media references
    # from a sibling disc of the same title. Disc-specific marquee and cartridge
    # art are intentionally excluded. Manuals are included because this collection
    # may have the same manual available to every disc; an existing target manual
    # is always preserved. Every copied reference must resolve to an existing file.
    # Disc groups are built from the actual XML <path> filename and parent
    # directory, and require distinct disc numbers to avoid broad title guesses.
    $discSiblingGroups = @{}
    $discMarkerPattern = '(?i)\b(?:disc|disk|cd)\s*[-_. ]*(\d+)(?:\s*(?:of|/)\s*\d+)?'
    foreach ($discNode in @(Get-XmlGameNodes $Xml)) {
        $discXmlPath = Get-XmlNodeText $discNode 'path'
        if ([string]::IsNullOrWhiteSpace($discXmlPath)) { continue }
        $discLeaf = ''
        $discParent = ''
        $discStem = ''
        try {
            $discPathNormalized = $discXmlPath.Trim() -replace '/', '\'
            if ($discPathNormalized.StartsWith('.\')) { $discPathNormalized = $discPathNormalized.Substring(2) }
            $discLeaf = [System.IO.Path]::GetFileName($discPathNormalized)
            $discParent = [System.IO.Path]::GetDirectoryName($discPathNormalized)
            $discStem = [System.IO.Path]::GetFileNameWithoutExtension($discLeaf)
        } catch { continue }
        $discMatch = [regex]::Match($discStem, $discMarkerPattern)
        if (-not $discMatch.Success) { continue }
        $discNumber = [string]$discMatch.Groups[1].Value
        $baseStem = [regex]::Replace($discStem, '(?i)[\s._-]*\(?\s*\b(?:disc|disk|cd)\b\s*[-_. ]*\d+(?:\s*(?:of|/)\s*\d+)?\s*\)?', ' ')
        $baseKey = Get-LooseName $baseStem
        if ([string]::IsNullOrWhiteSpace($baseKey)) { continue }
        $parentKey = ([string]$discParent).Replace('/', '\').ToLowerInvariant()
        $groupKey = $parentKey + '|' + $baseKey
        if (-not $discSiblingGroups.ContainsKey($groupKey)) {
            $discSiblingGroups[$groupKey] = New-Object System.Collections.ArrayList
        }
        [void]$discSiblingGroups[$groupKey].Add([pscustomobject]@{Node=$discNode;Path=$discXmlPath;DiscNumber=$discNumber;BaseKey=$baseKey})
    }

    $inheritedDiscMedia = 0
    foreach ($discGroupKey in @($discSiblingGroups.Keys)) {
        $discGroup = @($discSiblingGroups[$discGroupKey].ToArray())
        $distinctDiscNumbers = @($discGroup | ForEach-Object { [string]$_.DiscNumber } | Select-Object -Unique)
        if ($discGroup.Count -lt 2 -or $distinctDiscNumbers.Count -lt 2) { continue }

        foreach ($targetDisc in $discGroup) {
            foreach ($inheritTag in @('screenshot','image','video','manual','box2d','boxback','fanart','thumbnail','title')) {
                # Only a missing or blank tag is eligible. Existing values are
                # never replaced by inheritance, including disc-specific media.
                $targetTagNode = $null
                foreach ($targetChild in @($targetDisc.Node.ChildNodes)) {
                    if ($targetChild.NodeType -eq [System.Xml.XmlNodeType]::Element -and $targetChild.LocalName -ieq $inheritTag) {
                        $targetTagNode = $targetChild
                        if (-not [string]::IsNullOrWhiteSpace([string]$targetChild.InnerText)) { break }
                    }
                }
                if ($null -ne $targetTagNode -and -not [string]::IsNullOrWhiteSpace([string]$targetTagNode.InnerText)) { continue }

                $donor = $null
                $donorPath = ''
                foreach ($candidateDisc in $discGroup) {
                    if ($candidateDisc.Path -eq $targetDisc.Path) { continue }
                    $candidateTagNode = $null
                    foreach ($candidateChild in @($candidateDisc.Node.ChildNodes)) {
                        if ($candidateChild.NodeType -eq [System.Xml.XmlNodeType]::Element -and $candidateChild.LocalName -ieq $inheritTag -and -not [string]::IsNullOrWhiteSpace([string]$candidateChild.InnerText)) {
                            $candidateTagNode = $candidateChild
                            break
                        }
                    }
                    if ($null -eq $candidateTagNode) { continue }
                    $candidateRef = ([string]$candidateTagNode.InnerText).Trim()
                    $candidateResolved = $null
                    try { $candidateResolved = Resolve-XmlPath $candidateRef } catch { }
                    if ([string]::IsNullOrWhiteSpace([string]$candidateResolved) -or -not (Test-Path -LiteralPath $candidateResolved -PathType Leaf)) { continue }
                    $donor = $candidateDisc
                    $donorPath = $candidateRef
                    break
                }
                if ($null -eq $donor) { continue }

                if ($null -eq $targetTagNode) {
                    $targetTagNode = $Xml.CreateElement($inheritTag)
                    [void]$targetDisc.Node.AppendChild($targetTagNode)
                }
                $targetTagNode.InnerText = $donorPath
                $inheritedDiscMedia++
                Add-Content -LiteralPath $XmlRepairLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | INHERITED MULTI-DISC MEDIA | GAME=$(Get-XmlNodeText $targetDisc.Node 'name') | TARGET=$($targetDisc.Path) | TAG=<$inheritTag> | SOURCE_GAME=$(Get-XmlNodeText $donor.Node 'name') | SOURCE=$($donor.Path) | REF=$donorPath | REASON=Target disc lacked <$inheritTag>; copied only a sibling-disc reference verified to exist on disk"
            }
        }
    }
    if ($inheritedDiscMedia -gt 0) {
        Write-Host "Inherited $inheritedDiscMedia missing shared-media reference(s) across multi-disc games."
    }
    Add-Content -LiteralPath $XmlRepairLog -Value "MULTI-DISC MEDIA INHERITANCE | InheritedReferences=$inheritedDiscMedia | Tags=screenshot,image,video,manual,box2d,boxback,fanart,thumbnail,title | ExcludedTags=marquee,cartridge | ExistingValuesOverwritten=0"

    Add-Content -LiteralPath $XmlRepairLog -Value "XML TAG REPAIR SUMMARY | PhysicalMediaDiscovered=$($discoveredMedia.Count) | MatchedMediaFiles=$($recognizedPathSet.Count) | TagsAddedOrReplaced=$added | AlreadyMatchedExistingRefsPreserved=$alreadyMatched | InheritedDiscMedia=$inheritedDiscMedia | RemovedUnresolvedBroken=$removedBrokenRefs | NewGameEntries=$newGameEntries"
    Save-XmlSafe $Xml $TestXml

    $summary = "Complete. Removed $removedBrokenRefs unresolved broken XML media refs after repair. Added/replaced $added media references. Already matched: preserved $alreadyMatched valid existing XML media references. Inherited $inheritedDiscMedia multi-disc shared-media references. Added $newGameEntries game entries."

    Write-Host $summary

    Write-RccuStageSidecar 12 ([pscustomobject]@{Stage=12;Version=$script:RccuVersion;Root=$Root;Completed=$true;Summary=$summary;RemovedBrokenRefs=$removedBrokenRefs;AddedOrReplaced=$added;AlreadyMatched=$alreadyMatched;Conflicts=0;InheritedDiscMedia=$inheritedDiscMedia;NewGameEntries=$newGameEntries;WorkingXml='gamelist_rccu.xml'})
    Update-Stage 12 100 $summary

    return $Xml
}

# ============================================================
# POST-STAGE 12 - FINAL MEDIA ABANDONMENT REVIEW
# ============================================================

function Invoke-PostXmlMediaCleanup {
    param(
        $MediaAudit,
        [xml]$RepairedXml
    )

    Write-Host ""
    Write-Host "============================================================"
    Write-Host "POST-STAGE 12 - FINAL MEDIA ABANDONMENT REVIEW"
    Write-Host "============================================================"

    $deleted = New-Object System.Collections.ArrayList

    if ($null -eq $MediaAudit) {
        Write-Host "No Stage 11 media audit is available. Recycle review skipped."
        return [PSCustomObject]@{ Deleted=@(); Remaining=@() }
    }

    # Stage 11 ambiguity is not a successful match. Preserve these files for
    # final abandonment review rather than letting plausible-but-unrelated
    # candidate titles exclude them from cleanup consideration.
    $unmatchedList = New-Object System.Collections.ArrayList
    foreach ($item in @($MediaAudit.Unmatched)) {
        if ($null -ne $item -and $null -ne $item.File) { [void]$unmatchedList.Add($item) }
    }

    $knownUnmatchedPaths = @{}
    foreach ($item in @($unmatchedList)) {
        try { $knownUnmatchedPaths[[System.IO.Path]::GetFullPath($item.File.FullName).ToLowerInvariant()] = $true } catch { }
    }

    $ambiguousReviewCount = 0
    foreach ($ambiguousItem in @($MediaAudit.Ambiguous)) {
        if ($null -eq $ambiguousItem -or $null -eq $ambiguousItem.Media -or $null -eq $ambiguousItem.Media.File) { continue }
        $ambiguousPath = $null
        try { $ambiguousPath = [System.IO.Path]::GetFullPath($ambiguousItem.Media.File.FullName).ToLowerInvariant() } catch { }
        if ([string]::IsNullOrWhiteSpace($ambiguousPath) -or $knownUnmatchedPaths.ContainsKey($ambiguousPath)) { continue }

        $candidateNames = @($ambiguousItem.Games | ForEach-Object { $_.Name }) -join '; '
        [void]$unmatchedList.Add([PSCustomObject]@{
            File = $ambiguousItem.Media.File
            RelativePath = [string]$ambiguousItem.Media.RelativePath
            Reason = "Needs review: multiple possible Stage 11 matches (not assigned): $candidateNames"
            IsAmbiguous = $true
            CandidateGames = @($ambiguousItem.Games)
        })
        $knownUnmatchedPaths[$ambiguousPath] = $true
        $ambiguousReviewCount++
    }
    $unmatched = @($unmatchedList.ToArray())

    Write-Host "Unmatched files: $(@($MediaAudit.Unmatched).Count); files needing review added to review: $ambiguousReviewCount"

    if ($unmatched.Count -eq 0) {
        Write-Host "No unmatched media or files needing review remain eligible for review."
        return [PSCustomObject]@{ Deleted=@(); Remaining=@() }
    }

    if ($null -eq $RepairedXml) {
        Write-Host "Repaired XML is unavailable. SAFETY STOP: no media will be recycled."
        return [PSCustomObject]@{ Deleted=@(); Remaining=@($unmatched) }
    }

    # Re-read the repaired TEST XML immediately before deletion.  This is the
    # final protection check, and the XML tag name is intentionally irrelevant.
    $xmlReferencedMedia = Get-XmlReferencedFileKeys $RepairedXml

    Write-Host "Repaired XML physical file references protected: $($xmlReferencedMedia.Count)"

    $stillUnmatched = New-Object System.Collections.ArrayList

    foreach ($item in $unmatched) {
        $mediaKey = $null

        try {
            $mediaKey = [System.IO.Path]::GetFullPath($item.File.FullName).TrimEnd('\').ToLowerInvariant()
        }
        catch {
        }

        if ($null -ne $mediaKey -and $xmlReferencedMedia.ContainsKey($mediaKey)) {
            Write-Host "Protected by repaired XML: $($item.File.FullName)"
            Add-Content -LiteralPath $MediaLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | PROTECTED BY XML | $($item.RelativePath)"
            continue
        }

        [void]$stillUnmatched.Add($item)
    }

    Write-Host "Still unmatched and unreferenced: $($stillUnmatched.Count)"

    # Always write a plain-text report of the final files that survived both
    # checks.  This makes it easy to inspect/report problematic names without
    # having to reproduce the GUI review list.
    $UnreferencedLog = Join-Path $Root "000-Post_Stage_12_Final_Media_Abandonment_Review.txt"
    try {
        $reportLines = New-Object System.Collections.ArrayList
        [void]$reportLines.Add("RCCU Post-Stage 12 - Final Media Abandonment Review")
        [void]$reportLines.Add("Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
        [void]$reportLines.Add("Root: $Root")
        [void]$reportLines.Add("Count: $($stillUnmatched.Count)")
        [void]$reportLines.Add("")

        foreach ($item in $stillUnmatched) {
            $baseName = Get-MediaBaseName $item.File
            $normalizedName = Get-NormalName $baseName
            [void]$reportLines.Add("FILE: $($item.RelativePath)")
            [void]$reportLines.Add("MEDIA KEY: $baseName")
            [void]$reportLines.Add("NORMALIZED KEY: $normalizedName")
            if ($item.PSObject.Properties['Reason'] -and -not [string]::IsNullOrWhiteSpace([string]$item.Reason)) {
                [void]$reportLines.Add("REVIEW REASON: $($item.Reason)")
            }
            if ($item.PSObject.Properties['CandidateGames'] -and @($item.CandidateGames).Count -gt 0) {
                [void]$reportLines.Add("UNTRUSTED CANDIDATES (not assigned): $(@($item.CandidateGames | ForEach-Object { $_.Name }) -join '; ')")
            }
            [void]$reportLines.Add("")
        }

        [System.IO.File]::WriteAllLines($UnreferencedLog, $reportLines)
        Write-Host "Unreferenced media report: $UnreferencedLog"
    }
    catch {
        Write-Host "WARNING: Could not write unreferenced media report: $($_.Exception.Message)"
    }

    if ($stillUnmatched.Count -eq 0) {
        Write-Host "Nothing remains eligible for recycle."
        return [PSCustomObject]@{ Deleted=@(); Remaining=@() }
    }

    $reviewItems = foreach ($item in $stillUnmatched) {
        [PSCustomObject]@{
            RelativePath = [string]$item.RelativePath
            Reason = if ($item.PSObject.Properties['Reason'] -and -not [string]::IsNullOrWhiteSpace([string]$item.Reason)) { [string]$item.Reason } else { "Still unmatched after XML repair" }
            File = $item.File
        }
    }

    $message = "Stage 12 XML repair is complete. The files below are STILL unmatched to a game/source file AND are STILL not referenced anywhere in the repaired XML.`r`n`r`nOnly files that survive both checks are shown. Review the list before recycling anything."

    $deleteReview = Show-DeletionReviewDialog "Final Abandoned Media Review" $message @($reviewItems)

    if ($deleteReview.Action -ne "RECYCLE") {
        Write-Host "User skipped final deletion of unmatched media."
        Add-Content -LiteralPath $MediaLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | SKIPPED FINAL MEDIA DELETION | Count=$($stillUnmatched.Count)"
        return [PSCustomObject]@{
            Deleted = @()
            Remaining = @($stillUnmatched)
        }
    }

    $selectedDisplays = @($deleteReview.Items)

    # Refresh the TEST XML once after the review dialog closes, then build the
    # protection index once for the entire recycle batch. The previous code
    # reparsed the full XML and rebuilt every reference key for EACH selected
    # file, which made RCCU's otherwise-fast same-volume recovery-bin moves
    # appear to take several seconds apiece.
    $latestRefs = $null
    try {
        $latestXml = Load-XmlSafe $TestXml
        if ($null -eq $latestXml -or $null -eq $latestXml.DocumentElement) {
            throw "Repaired TEST XML is missing or invalid."
        }
        $latestRefs = Get-XmlReferencedFileKeys $latestXml
        Write-Host "Final recycle protection index built once: $($latestRefs.Count) referenced files."
    }
    catch {
        Write-Host "SAFETY STOP: Could not load/index repaired TEST XML after review. No media will be recycled. $($_.Exception.Message)"
        Add-Content -LiteralPath $MediaLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | SAFETY STOP | Could not load/index TEST XML after final review | $($_.Exception.Message)"
        return [PSCustomObject]@{ Deleted=@(); Remaining=@($stillUnmatched) }
    }

    $script:RecycleTiming = [ordered]@{ MoveMs = 0.0; ManifestMs = 0.0; FileCount = 0; MaxMoveMs = 0.0; MaxManifestMs = 0.0; MediaLogMs = 0.0; MaxMediaLogMs = 0.0; TotalPerFileMs = 0.0; MaxPerFileMs = 0.0 }

    foreach ($item in $stillUnmatched) {
        $reviewReason = if ($item.PSObject.Properties['Reason'] -and -not [string]::IsNullOrWhiteSpace([string]$item.Reason)) { [string]$item.Reason } else { "Still unmatched after XML repair" }
        $display = "$($item.RelativePath) | $reviewReason"
        if ($selectedDisplays -notcontains $display) {
            continue
        }

        if ($script:StopRequested -or $script:StageSkipRequested[11] -or $script:StageSkipRequested[12]) {
            Write-Host "Final media deletion stopped by user."
            break
        }

        # Use the one-time post-dialog protection index. RCCU itself does not
        # modify XML during this recycle loop, so reparsing it per file adds
        # substantial overhead without improving protection for this batch.
        $mediaKey = $null
        try {
            $mediaKey = [System.IO.Path]::GetFullPath($item.File.FullName).TrimEnd('\').ToLowerInvariant()
        }
        catch {
        }

        if ($null -ne $mediaKey -and $latestRefs.ContainsKey($mediaKey)) {
            Write-Host "Protected at final recycle check: $($item.File.FullName)"
            Add-Content -LiteralPath $MediaLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | FINAL PROTECTION | $($item.RelativePath)"
            continue
        }

        try {
            $fileRecycleTimer = [System.Diagnostics.Stopwatch]::StartNew()
            Move-FileToRecycleBin -Path $item.File.FullName
            [void]$deleted.Add($item.File.FullName)
            # Avoid synchronously formatting a path hyperlink in the WinForms
            # output pane for every successful move. On large batches, that UI
            # work can dominate the fast same-volume file move itself.
            $mediaLogTimer = [System.Diagnostics.Stopwatch]::StartNew()
            Add-Content -LiteralPath $MediaLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | RECYCLED | $($item.RelativePath) | FINAL POST-XML REVIEW"
            $mediaLogTimer.Stop()
            $script:RecycleTiming.MediaLogMs += $mediaLogTimer.Elapsed.TotalMilliseconds
            if ($mediaLogTimer.Elapsed.TotalMilliseconds -gt $script:RecycleTiming.MaxMediaLogMs) { $script:RecycleTiming.MaxMediaLogMs = $mediaLogTimer.Elapsed.TotalMilliseconds }
            $fileRecycleTimer.Stop()
            $fileMs = $fileRecycleTimer.Elapsed.TotalMilliseconds
            $script:RecycleTiming.TotalPerFileMs += $fileMs
            if ($fileMs -gt $script:RecycleTiming.MaxPerFileMs) { $script:RecycleTiming.MaxPerFileMs = $fileMs }
        }
        catch {
            Write-Host "FAILED TO DELETE MEDIA: $($item.File.FullName)"
            Write-Host $_.Exception.Message
            Add-Content -LiteralPath $MediaLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | FAILED DELETE | $($item.RelativePath) | $($_.Exception.Message)"
        }
    }

    Write-Host "Final media recycle batch complete: $($deleted.Count) file(s) recycled; $(@($stillUnmatched).Count - $deleted.Count) file(s) remaining or skipped."
    if ($script:RecycleTiming.FileCount -gt 0) {
        $mediaLogTotal = 0.0; $mediaLogMax = 0.0
        if ($script:RecycleTiming.Contains('MediaLogMs')) { $mediaLogTotal = $script:RecycleTiming.MediaLogMs; $mediaLogMax = $script:RecycleTiming.MaxMediaLogMs }
        $averagePerFileMs = $script:RecycleTiming.TotalPerFileMs / [Math]::Max(1, $script:RecycleTiming.FileCount)
        Write-Host ("RECYCLE TIMING DIAGNOSTIC: Moves={0}; per-file total={1:N0} ms average (max {2:N0} ms); actual moves={3:N0} ms total (max {4:N0} ms); manifest writes={5:N0} ms total (max {6:N0} ms); media-log writes={7:N0} ms total (max {8:N0} ms)." -f $script:RecycleTiming.FileCount, $averagePerFileMs, $script:RecycleTiming.MaxPerFileMs, $script:RecycleTiming.MoveMs, $script:RecycleTiming.MaxMoveMs, $script:RecycleTiming.ManifestMs, $script:RecycleTiming.MaxManifestMs, $mediaLogTotal, $mediaLogMax)
    }

    $remaining = @(
        $stillUnmatched |
        Where-Object { $deleted -notcontains $_.File.FullName }
    )

    return [PSCustomObject]@{
        Deleted = @($deleted)
        Remaining = $remaining
    }
}

# ============================================================
# STAGE 9 - VIDEO NORMALIZATION
# ============================================================

function Find-VideoTool {
    param([Parameter(Mandatory=$true)][string]$Name)

    $cmd = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd -and $cmd.Source) {
        return $cmd.Source
    }

    $candidates = @(
        (Join-Path $PSScriptRoot $Name),
        (Join-Path $PSScriptRoot ("tools\\" + $Name)),
        "C:\\ffmpeg\\bin\\$Name",
        "C:\\Program Files\\ffmpeg\\bin\\$Name",
        "C:\\Program Files (x86)\\ffmpeg\\bin\\$Name"
    )

    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return $candidate
        }
    }

    return $null
}

function Invoke-ExternalCapture {
    param(
        [Parameter(Mandatory=$true)][string]$FilePath,
        [Parameter(Mandatory=$true)][string[]]$Arguments
    )

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    # Windows PowerShell 5.1 does not expose ProcessStartInfo.ArgumentList,
    # so build one correctly quoted command line instead of requiring PowerShell 7.
    $quotedArguments = foreach ($arg in $Arguments) {
        if ($null -eq $arg) { '""' }
        else { '"' + ([string]$arg).Replace('"','\"') + '"' }
    }
    $psi.Arguments = ($quotedArguments -join ' ')

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $psi
    [void]$process.Start()
    $stdout = $process.StandardOutput.ReadToEnd()
    $stderr = $process.StandardError.ReadToEnd()
    $process.WaitForExit()

    return [PSCustomObject]@{
        ExitCode = $process.ExitCode
        StdOut = $stdout
        StdErr = $stderr
    }
}

function Get-VideoProbe {
    param(
        [Parameter(Mandatory=$true)][string]$Ffprobe,
        [Parameter(Mandatory=$true)][string]$VideoPath
    )

    $result = Invoke-ExternalCapture -FilePath $Ffprobe -Arguments @(
        '-v','error',
        '-print_format','json',
        '-show_streams',
        '-show_format',
        $VideoPath
    )

    if ($result.ExitCode -ne 0) {
        throw "ffprobe failed for '$VideoPath': $($result.StdErr.Trim())"
    }

    try {
        return ($result.StdOut | ConvertFrom-Json)
    }
    catch {
        throw "Could not parse ffprobe output for '$VideoPath': $($_.Exception.Message)"
    }
}

function Get-RationalNumber {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value) -or $Value -eq '0/0') { return $null }
    if ($Value -match '^(-?\d+(?:\.\d+)?)/(-?\d+(?:\.\d+)?)$') {
        $den = [double]$Matches[2]
        if ($den -eq 0) { return $null }
        return ([double]$Matches[1] / $den)
    }
    try { return [double]$Value } catch { return $null }
}

function Get-BestCropFromDetect {
    param(
        [Parameter(Mandatory=$true)][string]$Ffmpeg,
        [Parameter(Mandatory=$true)][string]$VideoPath,
        [int]$FfmpegThreads = 1
    )

    $result = Invoke-ExternalCapture -FilePath $Ffmpeg -Arguments @(
        '-hide_banner','-nostats','-threads',[string]$FfmpegThreads,'-i',$VideoPath,
        '-vf','cropdetect=limit=20:round=2:reset=0:skip=2',
        '-an','-f','null','NUL'
    )

    $all = ($result.StdErr + "`r`n" + $result.StdOut)
    $matches = [regex]::Matches($all,'crop=(\d+):(\d+):(\d+):(\d+)')
    if ($matches.Count -eq 0) {
        return $null
    }

    # Use the largest detected picture area.  This avoids a later logo or
    # dark scene shrinking the crop after the stable letterbox has been found.
    $best = $null
    $bestArea = 0L
    foreach ($m in $matches) {
        $w = [int]$m.Groups[1].Value
        $h = [int]$m.Groups[2].Value
        $x = [int]$m.Groups[3].Value
        $y = [int]$m.Groups[4].Value
        $area = [int64]$w * [int64]$h
        if ($area -gt $bestArea) {
            $bestArea = $area
            $best = [PSCustomObject]@{ Width=$w; Height=$h; X=$x; Y=$y }
        }
    }
    return $best
}

function Get-BlackTrim {
    param(
        [Parameter(Mandatory=$true)][string]$Ffmpeg,
        [Parameter(Mandatory=$true)][string]$VideoPath,
        [Parameter(Mandatory=$true)][double]$Duration,
        [int]$FfmpegThreads = 1
    )

    if ($Duration -le 0) { return [PSCustomObject]@{ Start=0.0; End=$Duration } }

    $result = Invoke-ExternalCapture -FilePath $Ffmpeg -Arguments @(
        '-hide_banner','-nostats','-threads',[string]$FfmpegThreads,'-i',$VideoPath,
        '-vf','blackdetect=d=0.35:pix_th=0.10',
        '-an','-f','null','NUL'
    )

    $all = ($result.StdErr + "`r`n" + $result.StdOut)
    $matches = [regex]::Matches($all,'black_start:\s*([0-9\.]+)\s+black_end:\s*([0-9\.]+)')
    if ($matches.Count -eq 0) {
        return [PSCustomObject]@{ Start=0.0; End=$Duration }
    }

    $startTrim = 0.0
    $endTrim = $Duration

    # Remove only leading/trailing black intervals.  Internal black scenes are
    # left intact so RCCU does not destroy intentional cuts/fades.
    foreach ($m in $matches) {
        $bs = [double]$m.Groups[1].Value
        $be = [double]$m.Groups[2].Value
        if ($bs -le 0.15 -and $be -gt $startTrim) {
            $startTrim = $be
        }
    }

    for ($i = $matches.Count - 1; $i -ge 0; $i--) {
        $m = $matches[$i]
        $bs = [double]$m.Groups[1].Value
        $be = [double]$m.Groups[2].Value
        if ($be -ge ($Duration - 0.15) -and $bs -lt $endTrim) {
            $endTrim = $bs
        }
    }

    if ($endTrim -le $startTrim + 0.05) {
        return [PSCustomObject]@{ Start=0.0; End=$Duration }
    }

    return [PSCustomObject]@{ Start=$startTrim; End=$endTrim }
}

function Get-VideoEncoderSettings {
    param(
        [Parameter(Mandatory=$true)]$Probe,
        [Parameter(Mandatory=$true)][string]$Extension
    )

    $v = @($Probe.streams | Where-Object { $_.codec_type -eq 'video' }) | Select-Object -First 1
    $a = @($Probe.streams | Where-Object { $_.codec_type -eq 'audio' }) | Select-Object -First 1
    if ($null -eq $v) { throw 'No video stream found.' }

    $codec = [string]$v.codec_name
    $args = New-Object System.Collections.ArrayList

    switch ($codec.ToLowerInvariant()) {
        'h264' { [void]$args.Add('libx264'); break }
        'hevc' { [void]$args.Add('libx265'); break }
        'mpeg4' { [void]$args.Add('mpeg4'); break }
        'mpeg2video' { [void]$args.Add('mpeg2video'); break }
        'vp8' { [void]$args.Add('libvpx'); break }
        'vp9' { [void]$args.Add('libvpx-vp9'); break }
        'av1' { [void]$args.Add('libaom-av1'); break }
        'wmv3' { [void]$args.Add('wmv3'); break }
        'wmv2' { [void]$args.Add('wmv2'); break }
        default { [void]$args.Add('libx264') }
    }

    $encoder = $args[0]
    $bitrate = Get-RationalNumber ([string]$v.bit_rate)
    if ($bitrate -and $bitrate -gt 0) {
        [void]$args.Add('-b:v'); [void]$args.Add(('{0}k' -f [math]::Max(1,[math]::Round($bitrate / 1000))))
    }
    else {
        # CRF is used only when the source does not expose a bitrate.  This
        # keeps the source's codec family instead of imposing a resolution cap.
        if ($encoder -eq 'libx264' -or $encoder -eq 'libx265') {
            [void]$args.Add('-crf'); [void]$args.Add('18')
        }
    }

    $fps = Get-RationalNumber ([string]$v.avg_frame_rate)
    if ($fps -and $fps -gt 0) {
        [void]$args.Add('-r'); [void]$args.Add(('{0:0.######}' -f $fps))
    }

    [void]$args.Add('-pix_fmt')
    [void]$args.Add('yuv420p')

    return [PSCustomObject]@{
        VideoEncoder=$encoder
        VideoArgs=@($args)
        AudioStream=$a
        SourceCodec=$codec
    }
}

function Invoke-FinalVideoNormalization {

    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 9 - VIDEO NORMALIZATION"
    Write-Host "============================================================"

    $previousChoice = Invoke-RccuStagePreviousDecision 9
    $previousSuccessfulVideos=@{}
    if($previousChoice -eq 'YES') {
        $snap=Read-RccuStageSidecar 9
        if($snap -and $snap.Successful){foreach($rp in @($snap.Successful)){ $previousSuccessfulVideos[[string]$rp]=$true };Write-Host "Imported $($previousSuccessfulVideos.Count) previously successful video normalization result(s)."}
    }

    if ($script:ScanOnlyMode) {
        Set-Content -LiteralPath $VideoNormalizationLog -Value "RCCU Stage 9 - Video Normalization Scan - $(Get-Date)"
        Add-Content -LiteralPath $VideoNormalizationLog -Value "Date Scanned: $((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))"
        Add-Content -LiteralPath $VideoNormalizationLog -Value "System: $Root"
        Add-Content -LiteralPath $VideoNormalizationLog -Value "SCAN ONLY: FFmpeg discovery and encoding were skipped. Video files will be inventoried only."
        $scanVideoExtensions = @('.mp4','.mkv','.avi','.mov','.m4v','.wmv','.webm','.mpg','.mpeg','.ts','.m2ts','.3gp')
        # Stage 9 is deliberately confined to the two approved video roots.
        # Never inspect video files sitting directly in $Root or videos folders
        # elsewhere in the tree. Search recursively only beneath these roots.
        $scanVideoRoots = @((Join-Path $Root 'media\videos'), (Join-Path $Root 'videos')) |
            Where-Object { Test-Path -LiteralPath $_ -PathType Container }
        $scanVideoFiles = @(
            foreach ($scanRoot in $scanVideoRoots) {
                Get-ChildItem -LiteralPath $scanRoot -File -Recurse -ErrorAction SilentlyContinue |
                    Where-Object { $scanVideoExtensions -contains $_.Extension.ToLowerInvariant() -and -not (Test-IsRccuRecoveryPath $_.FullName) -and -not (Test-IsRccuXmlNamedFile $_) }
            }
        )
        $scanVideoFiles = @($scanVideoFiles | Sort-Object FullName -Unique)
        foreach ($video in $scanVideoFiles) { Add-Content -LiteralPath $VideoNormalizationLog -Value "WOULD NORMALIZE: $($video.FullName)" }
        Update-Stage 9 100 "Scan Only: inventoried $($scanVideoFiles.Count) video file(s); no videos modified."
        return $true
    }

    $ffmpeg = Find-VideoTool 'ffmpeg.exe'
    $ffprobe = Find-VideoTool 'ffprobe.exe'
    if (-not $ffmpeg -or -not $ffprobe) {
        $message = "STAGE 9 cannot run because FFmpeg and/or FFprobe was not found. Install FFmpeg and put ffmpeg.exe/ffprobe.exe in PATH, or place them beside RCCU."
        Set-Content -LiteralPath $VideoNormalizationLog -Value $message
        Update-Stage 9 100 $message
        Write-Host $message
        return $false
    }

    Set-Content -LiteralPath $VideoNormalizationLog -Value "RCCU Stage 9 - Video Normalization - $(Get-Date)"
    Add-Content -LiteralPath $VideoNormalizationLog -Value "System: $Root"
    Add-Content -LiteralPath $VideoNormalizationLog -Value "FFmpeg: $ffmpeg"
    Add-Content -LiteralPath $VideoNormalizationLog -Value "FFprobe: $ffprobe"
    Add-Content -LiteralPath $VideoNormalizationLog -Value "Parallel FFmpeg jobs: $Stage9Threads"
    Add-Content -LiteralPath $VideoNormalizationLog -Value "FFmpeg threads per job: $Stage9FfmpegThreadsPerJob"
    Add-Content -LiteralPath $VideoNormalizationLog -Value "Normalization: H.264 + AAC, yuv420p, constant 30 FPS (CFR), source resolution preserved."
    Add-Content -LiteralPath $VideoNormalizationLog -Value "Black-bar and black-frame scanning: DISABLED."
    Add-Content -LiteralPath $VideoNormalizationLog -Value ""

    $videoExtensions = @('.mp4','.mkv','.avi','.mov','.m4v','.wmv','.webm','.mpg','.mpeg','.ts','.m2ts','.3gp')
    # Only these two approved roots are eligible for normalization. Root-level
    # video files and any video folders elsewhere in the tree are untouched.
    $videoRoots = @((Join-Path $Root 'media\videos'), (Join-Path $Root 'videos')) |
        Where-Object { Test-Path -LiteralPath $_ -PathType Container }
    $videoFiles = @(
        foreach ($videoRoot in $videoRoots) {
            Get-ChildItem -LiteralPath $videoRoot -File -Recurse -ErrorAction SilentlyContinue |
                Where-Object {
                    $videoExtensions -contains $_.Extension.ToLowerInvariant() -and
                    -not (Test-IsRccuRecoveryPath $_.FullName) -and
                    -not (Test-IsRccuXmlNamedFile $_)
                }
        }
    )
    $videoFiles = @($videoFiles | Sort-Object FullName -Unique)
    if($previousSuccessfulVideos.Count -gt 0){$before=$videoFiles.Count;$videoFiles=@($videoFiles|Where-Object{ $rp=Get-RelativePath $Root $_.FullName; -not $previousSuccessfulVideos.ContainsKey($rp) });Write-Host "Previous successful results excluded $($before-$videoFiles.Count) video(s) from re-encoding."}
    if ($videoFiles.Count -eq 0) {
        Add-Content -LiteralPath $VideoNormalizationLog -Value "No video files found under media\videos or root-level videos."
        Update-Stage 9 100 "No video files found under media\videos or root-level videos."
        return $true
    }

    if ($script:ScanOnlyMode) {
        Add-Content -LiteralPath $VideoNormalizationLog -Value "SCAN ONLY: video files were inventoried; no FFmpeg encoding or replacement was performed."
        foreach ($video in $videoFiles) { Add-Content -LiteralPath $VideoNormalizationLog -Value "WOULD NORMALIZE: $($video.FullName)" }
        Update-Stage 9 100 "Scan Only: inventoried $($videoFiles.Count) video file(s); no videos were modified."
        return $true
    }

    Write-Host "Video normalization workers: $Stage9Threads ($Stage9FfmpegThreadsPerJob FFmpeg thread(s) per job)"
    Write-Host "Normalization target: H.264 / AAC / yuv420p / constant 30 FPS"
    $total = $videoFiles.Count
    $success = 0
    $failed = 0
    $completed = 0
    $percent = 0

    # This stage intentionally does NOT inspect black bars or black frames.
    # Its sole job is to make every video use a predictable playback format:
    # H.264 video, AAC audio, yuv420p pixel format, and constant 30 FPS.
    $workerScript = {
        param([string]$VideoPath,[string]$Ffmpeg,[string]$Ffprobe,[int]$FfmpegThreads)

        $temp = $null
        try {
            $probeArgs = @('-v','error','-print_format','json','-show_streams','-show_format',$VideoPath)
            $probeResult = & $Ffprobe @probeArgs 2>&1
            if ($LASTEXITCODE -ne 0) { throw "FFprobe failed: $($probeResult -join ' ')" }
            $probe = ($probeResult -join "`n") | ConvertFrom-Json
            $v = @($probe.streams | Where-Object { $_.codec_type -eq 'video' }) | Select-Object -First 1
            if ($null -eq $v) { throw 'No video stream found.' }

            $dir = [System.IO.Path]::GetDirectoryName($VideoPath)
            $ext = [System.IO.Path]::GetExtension($VideoPath)
            $temp = Join-Path $dir ('.RCCU_Normalize_' + [guid]::NewGuid().ToString('N') + $ext)

            $args = @(
                '-hide_banner','-y',
                '-threads',[string]$FfmpegThreads,
                '-i',$VideoPath,
                '-map','0:v:0',
                '-map','0:a:0?',
                '-sn',
                '-c:v','libx264',
                '-preset','medium',
                '-crf','20',
                '-pix_fmt','yuv420p',
                '-r','30',
                '-fps_mode','cfr',
                '-c:a','aac',
                '-b:a','160k',
                '-ar','48000',
                '-map_metadata','0',
                $temp
            )

            $stderrFile = Join-Path $env:TEMP ('RCCU_FFmpeg_' + [guid]::NewGuid().ToString('N') + '.log')
            try {
                # PowerShell 5.1's Start-Process -ArgumentList does not reliably
                # preserve spaces in individual arguments when given an array.
                # Quote every argument explicitly so video paths such as
                # "Super Mario World (USA).mp4" are passed to FFmpeg intact.
                $quotedArgs = ($args | ForEach-Object {
                    '"' + ([string]$_).Replace('"','\"') + '"'
                }) -join ' '
                $proc = Start-Process -FilePath $Ffmpeg -ArgumentList $quotedArgs -NoNewWindow -Wait -PassThru -RedirectStandardError $stderrFile
                $exitCode = $proc.ExitCode
                $stderr = if (Test-Path -LiteralPath $stderrFile) { Get-Content -LiteralPath $stderrFile -Raw -ErrorAction SilentlyContinue } else { '' }
            }
            finally {
                if (Test-Path -LiteralPath $stderrFile -PathType Leaf) { Remove-Item -LiteralPath $stderrFile -Force -ErrorAction SilentlyContinue }
            }

            if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $temp -PathType Leaf)) {
                throw "FFmpeg normalization failed (exit $exitCode): $($stderr.Trim())"
            }

            $verifyArgs = @('-v','error','-print_format','json','-show_streams','-show_format',$temp)
            $verifyResult = & $Ffprobe @verifyArgs 2>&1
            if ($LASTEXITCODE -ne 0) { throw "FFprobe verification failed: $($verifyResult -join ' ')" }
            $verify = ($verifyResult -join "`n") | ConvertFrom-Json
            $verifyVideo = @($verify.streams | Where-Object { $_.codec_type -eq 'video' }) | Select-Object -First 1
            if ($null -eq $verifyVideo -or ([int]$verifyVideo.width -le 0) -or ([int]$verifyVideo.height -le 0)) {
                throw 'FFmpeg produced an invalid video stream.'
            }

            [pscustomobject]@{
                Success=$true
                Path=$VideoPath
                Temp=$temp
                Width=[int]$verifyVideo.width
                Height=[int]$verifyVideo.height
                Error=$null
            }
            $temp = $null
        }
        catch {
            [pscustomobject]@{Success=$false;Path=$VideoPath;Temp=$temp;Width=0;Height=0;Error=$_.Exception.Message}
        }
        finally {
            if ($temp -and (Test-Path -LiteralPath $temp -PathType Leaf)) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
        }
    }

    $pool = [runspacefactory]::CreateRunspacePool(1,$Stage9Threads)
    $pool.Open()
    $jobs = New-Object System.Collections.ArrayList
    $next = 0
    try {
        while (($next -lt $total) -or $jobs.Count -gt 0) {
            if ($script:StopRequested -or $script:StageSkipRequested[9]) { break }

            while ($next -lt $total -and $jobs.Count -lt $Stage9Threads) {
                $video = $videoFiles[$next]
                $ps = [powershell]::Create(); $ps.RunspacePool = $pool
                [void]$ps.AddScript($workerScript)
                [void]$ps.AddArgument($video.FullName)
                [void]$ps.AddArgument($ffmpeg)
                [void]$ps.AddArgument($ffprobe)
                [void]$ps.AddArgument($Stage9FfmpegThreadsPerJob)
                $fileNumber = $next + 1
                Write-Host "Queued video $fileNumber of ${total}: $($video.FullName)"
                [void]$jobs.Add([pscustomobject]@{PowerShell=$ps;AsyncResult=$ps.BeginInvoke();File=$video})
                $next++
                Update-Stage 9 0 "Normalizing video $fileNumber of $total - $($video.Name)"
            }

            $finished = @($jobs | Where-Object { $_.AsyncResult.IsCompleted })
            if ($finished.Count -eq 0) {
                [System.Windows.Forms.Application]::DoEvents()
                [System.Threading.Thread]::Sleep(25)
                continue
            }

            foreach ($job in $finished) {
                $result = $null
                try {
                    $result = @($job.PowerShell.EndInvoke($job.AsyncResult)) | Select-Object -Last 1
                } catch {
                    $result = [pscustomobject]@{Success=$false;Path=$job.File.FullName;Temp=$null;Error=$_.Exception.Message}
                }

                $completed++
                $percent = [int][math]::Floor(($completed / [double]$total) * 100)

                try {
                    if ($result.Success -and $result.Temp -and (Test-Path -LiteralPath $result.Temp -PathType Leaf)) {
                        $rootDrive = [System.IO.Path]::GetPathRoot($job.File.FullName)
                        $driveInfo = [System.IO.DriveInfo]::new($rootDrive)
                        $isRemovable = ($driveInfo.DriveType -eq [System.IO.DriveType]::Removable)

                        if ($isRemovable) {
                            Remove-Item -LiteralPath $job.File.FullName -Force -ErrorAction Stop
                            Move-Item -LiteralPath $result.Temp -Destination $job.File.FullName -Force -ErrorAction Stop
                            $disposition = 'ORIGINAL OVERWRITTEN (REMOVABLE MEDIA - NO RECYCLE COPY)'
                        } else {
                            [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($job.File.FullName,[Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs,[Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin)
                            Move-Item -LiteralPath $result.Temp -Destination $job.File.FullName -Force -ErrorAction Stop
                            $disposition = 'ORIGINAL SENT TO WINDOWS RECYCLE BIN'
                        }

                        Add-Content -LiteralPath $VideoNormalizationLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | OK | $($job.File.FullName) | H264 | AAC | yuv420p | CFR=30 | ${result.Width}x${result.Height} | $disposition"
                        $success++
                        Write-Host "NORMALIZED: $($job.File.Name) -> H.264/AAC 30 FPS (${result.Width}x${result.Height})"
                    } else {
                        $failed++
                        Add-Content -LiteralPath $VideoNormalizationLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | FAILED | $($job.File.FullName) | $($result.Error)"
                        Write-Host "FAILED VIDEO NORMALIZATION: $($job.File.FullName)"
                        Write-Host $result.Error
                    }
                }
                catch {
                    $failed++
                    Add-Content -LiteralPath $VideoNormalizationLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') | FAILED REPLACEMENT | $($job.File.FullName) | $($_.Exception.Message)"
                    Write-Host "FAILED REPLACEMENT: $($job.File.FullName)"
                    Write-Host $_.Exception.Message
                    if ($result.Temp -and (Test-Path -LiteralPath $result.Temp -PathType Leaf)) { Remove-Item -LiteralPath $result.Temp -Force -ErrorAction SilentlyContinue }
                }
                finally {
                    if ($result.Temp -and (Test-Path -LiteralPath $result.Temp -PathType Leaf)) { Remove-Item -LiteralPath $result.Temp -Force -ErrorAction SilentlyContinue }
                    $job.PowerShell.Dispose()
                    [void]$jobs.Remove($job)
                    Write-Host "Completed video $completed of ${total}: $($job.File.FullName)"
                    Update-Stage 9 $percent "Completed video $completed of $total - $($job.File.Name)"
                }
            }
            [System.Windows.Forms.Application]::DoEvents()
        }
    }
    finally {
        foreach ($job in @($jobs)) { try { $job.PowerShell.Stop() } catch {}; try { $job.PowerShell.Dispose() } catch {} }
        try { $pool.Close(); $pool.Dispose() } catch {}
    }

    if ($script:StageSkipRequested[9]) {
        Set-StageSkipped 9 "STAGE 9 skipped by user. Normalized $success of $total video(s); $failed failed."
        return $false
    }
    if ($script:StopRequested) {
        Update-Stage 9 $percent "Stopped. Normalized $success of $total video(s); $failed failed."
        return $false
    }
    $summary = "Video normalization complete. $success succeeded, $failed failed. All processed videos were re-encoded to H.264/AAC, yuv420p, constant 30 FPS, with source resolution preserved."
    Add-Content -LiteralPath $VideoNormalizationLog -Value ""
    Add-Content -LiteralPath $VideoNormalizationLog -Value $summary
    $successful=@()
    foreach($line in @(Get-Content -LiteralPath $VideoNormalizationLog -ErrorAction SilentlyContinue)){if($line -match '\| OK \|\s*(.+?)\s*\| H264'){ $successful += (Get-RelativePath $Root $Matches[1].Trim()) }}
    Write-RccuStageSidecar 9 ([pscustomobject]@{Stage=9;Version=$script:RccuVersion;Created=(Get-Date);Root=$Root;Successful=@($successful|Sort-Object -Unique)})
    Update-Stage 9 100 $summary
    return ($failed -eq 0)
}
function Invoke-FinalVerification {

    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 13 - FINAL VERIFICATION"
    Write-Host "============================================================"

    $previousChoice = Invoke-RccuStagePreviousDecision 13
    if($previousChoice -eq 'YES'){Write-Host 'Previous verification report accepted for reference. Final verification is still performed against the current TEST XML for safety.'}

    Set-Content -LiteralPath $VerificationLog -Value "RCCU Stage 13 - Final Verification - $(Get-Date)"
    Add-Content -LiteralPath $VerificationLog -Value "System: $Root"
    Add-Content -LiteralPath $VerificationLog -Value "TEST XML: $TestXml"
    Add-Content -LiteralPath $VerificationLog -Value ""

    if (-not (Test-Path -LiteralPath $TestXml -PathType Leaf)) {
        $message = "VERIFICATION FAILED`r`n`r`ngamelist_rccu.xml does not exist.`r`n`r`nWHERE: $TestXml`r`nHOW: STAGE 13 could not load the working XML, so promotion is blocked."
        Write-Host $message
        Add-Content -LiteralPath $VerificationLog -Value $message
        Update-Stage 13 100 "VERIFICATION FAILED. gamelist_rccu.xml does not exist. See 000-Stage_13_Final_Verification.txt."
        return $false
    }

    try {
        $Xml = Load-XmlSafe $TestXml
    }
    catch {
        $message = "VERIFICATION FAILED`r`n`r`nCould not parse gamelist_rccu.xml.`r`n`r`nWHERE: $TestXml`r`nHOW: XML parsing failed: $($_.Exception.Message)"
        Write-Host $message
        Add-Content -LiteralPath $VerificationLog -Value $message
        Update-Stage 13 100 "VERIFICATION FAILED. XML could not be parsed. See 000-Stage_13_Final_Verification.txt."
        return $false
    }

    if ($null -eq $Xml -or $null -eq $Xml.DocumentElement) {
        $message = "VERIFICATION FAILED`r`n`r`nThe working XML loaded but has no document root.`r`n`r`nWHERE: $TestXml`r`nHOW: The file is not a usable XML document."
        Write-Host $message
        Add-Content -LiteralPath $VerificationLog -Value $message
        Update-Stage 13 100 "VERIFICATION FAILED. Working XML has no document root. See 000-Stage_13_Final_Verification.txt."
        return $false
    }

    $games = @(Get-XmlGameNodes $Xml)
    $total = $games.Count

    # The working TEST XML must never lose the entire game list between stages.
    # Compare it with the real baseline before doing any final verification.
    $realBaseline = Load-XmlSafe $RealXml
    $realGameCount = @(Get-XmlGameNodes $realBaseline).Count

    Add-Content -LiteralPath $VerificationLog -Value "XML root element     : $($Xml.DocumentElement.Name)"
    Add-Content -LiteralPath $VerificationLog -Value "Real baseline games  : $realGameCount"
    Add-Content -LiteralPath $VerificationLog -Value "XML game nodes found : $total"
    Add-Content -LiteralPath $VerificationLog -Value ""

    $missingGames = New-Object System.Collections.ArrayList
    $duplicatePaths = New-Object System.Collections.ArrayList
    $brokenMedia = New-Object System.Collections.ArrayList

    $seenPaths = @{}
    $pathOwners = @{}

    if ($total -eq 0) {
        $message = "VERIFICATION FAILED`r`n`r`nNo <game> elements were found in the working XML.`r`n`r`nWHERE: $TestXml`r`nHOW: The TEST XML is valid XML, but its game list disappeared before final verification. The real gamelist.xml was not touched and the TEST XML was not promoted."
        Write-Host $message
        Add-Content -LiteralPath $VerificationLog -Value $message
        Update-Stage 13 100 "VERIFICATION FAILED. No <game> entries found in the working XML. See 000-Stage_13_Final_Verification.txt."
        return $false
    }

    # Additional game entries are now an intentional repair result.
    # STAGE 13 therefore does NOT reject TEST XML simply because it contains
    # more entries than the old baseline.  Instead, it verifies that every
    # actual game/source file currently on disk has an XML entry.
    Add-Content -LiteralPath $VerificationLog -Value "Additional game entries beyond baseline: $([math]::Max(0,$total - $realGameCount))"
    Add-Content -LiteralPath $VerificationLog -Value "Additional game entries are allowed when their source files exist."
    Add-Content -LiteralPath $VerificationLog -Value ""

    $index = 0

    foreach ($game in $games) {

        if ($script:StageSkipRequested[13]) {
            Write-Host "STAGE 13 skipped by user."
            Set-StageSkipped 13 "STAGE 13 skipped by user. Promotion is blocked because final verification was not completed."
            return $false
        }

        $index++
        $percent = [int](($index / $total) * 100)
        Update-Stage 13 $percent "Verifying XML game $index of $total"

        $gameName = Get-XmlNodeText $game "name"
        if ([string]::IsNullOrWhiteSpace($gameName)) {
            $gameName = "<unnamed game entry #$index>"
        }

        $pathNode = $game.SelectSingleNode("./*[local-name()='path']")

        if ($null -eq $pathNode) {
            [void]$missingGames.Add(
                [PSCustomObject]@{
                    Game = $gameName
                    XmlPath = "<missing <path> element>"
                    FullPath = "<cannot determine>"
                    How = "The XML game entry has no <path> element."
                }
            )
            continue
        }

        $relative = ([string]$pathNode.InnerText).Trim()

        if ([string]::IsNullOrWhiteSpace($relative)) {
            [void]$missingGames.Add(
                [PSCustomObject]@{
                    Game = $gameName
                    XmlPath = "<empty <path> element>"
                    FullPath = "<cannot determine>"
                    How = "The XML game entry has a <path> element, but it is empty."
                }
            )
            continue
        }

        if ($relative.StartsWith("./")) {
            $relative = $relative.Substring(2)
        }

        $normalizedPath = $relative.Replace('\','/').ToLowerInvariant()

        if ($seenPaths.ContainsKey($normalizedPath)) {
            $firstOwner = $pathOwners[$normalizedPath]
            [void]$duplicatePaths.Add(
                [PSCustomObject]@{
                    Path = $relative
                    Game = $gameName
                    FirstGame = $firstOwner.Game
                    FirstXmlPath = $firstOwner.XmlPath
                }
            )
        }
        else {
            $seenPaths[$normalizedPath] = $true
            $pathOwners[$normalizedPath] = [PSCustomObject]@{
                Game = $gameName
                XmlPath = $relative
            }
        }

        $fullGame = Resolve-XmlPath $relative

        if (-not (Test-Path -LiteralPath $fullGame -PathType Leaf)) {
            [void]$missingGames.Add(
                [PSCustomObject]@{
                    Game = $gameName
                    XmlPath = $relative
                    FullPath = $fullGame
                    How = "The XML <path> points to a game/source file that does not exist."
                }
            )
        }
        elseif (Test-IsRccuGeneratedArtifact (Get-Item -LiteralPath $fullGame -ErrorAction SilentlyContinue)) {
            [void]$missingGames.Add(
                [PSCustomObject]@{
                    Game = $gameName
                    XmlPath = $relative
                    FullPath = $fullGame
                    How = "The XML game entry points to an RCCU-generated report/result/temp artifact, not a game/source file. Remove this inherited artifact entry before promotion."
                }
            )
        }

        foreach ($child in @($game.ChildNodes)) {

            if ($child.NodeType -ne [System.Xml.XmlNodeType]::Element) {
                continue
            }

            $childName = $child.Name.ToLowerInvariant()

            if (
                $childName -eq "path" -or
                $childName -eq "name" -or
                $childName -eq "desc" -or
                $childName -eq "rating" -or
                $childName -eq "releasedate" -or
                $childName -eq "developer" -or
                $childName -eq "publisher" -or
                $childName -eq "genre" -or
                $childName -eq "players" -or
                $childName -eq "playcount" -or
                $childName -eq "lastplayed" -or
                $childName -eq "favorite" -or
                $childName -eq "kidgame"
            ) {
                continue
            }

            $value = ([string]$child.InnerText).Trim()
            $knownMediaTags = @($MediaTagMap.Values | ForEach-Object { ([string]$_).ToLowerInvariant() } | Select-Object -Unique)
            if ($knownMediaTags -notcontains $childName -or [string]::IsNullOrWhiteSpace($value)) { continue }

            if (Test-RccuTemporaryMediaPath $value) {
                $mediaFull = $null
                try { $mediaFull = Resolve-XmlPath $value } catch { }
                [void]$brokenMedia.Add([PSCustomObject]@{
                    Game=$gameName; GameXmlPath=$relative; Tag=$child.Name; XmlReference=$value; FullPath=$mediaFull
                    How="The XML points to an RCCU-generated temporary image. Temporary files are not valid final media."
                })
                continue
            }

            if ($value -match '(?i)\.rccu$') {
                $mediaFull = $null
                try { $mediaFull = Resolve-XmlPath $value } catch { }
                [void]$brokenMedia.Add([PSCustomObject]@{
                    Game=$gameName; GameXmlPath=$relative; Tag=$child.Name; XmlReference=$value; FullPath=$mediaFull
                    How="The XML points to an RCCU .rccu sidecar file. Sidecars are not valid RetroBat media targets."
                })
                continue
            }

            if (-not ($value.StartsWith('./') -or $value.StartsWith('.\'))) {
                [void]$brokenMedia.Add([PSCustomObject]@{
                    Game=$gameName; GameXmlPath=$relative; Tag=$child.Name; XmlReference=$value; FullPath=$value
                    How="Media references must use a canonical relative path beginning with ./; Stage 12 should normalize this before promotion."
                })
                continue
            }

            $mediaFull = Resolve-XmlPath $value
            $canonicalRelative = $null
            try { $canonicalRelative = './' + (Get-RelativePath $Root $mediaFull).Replace('\','/') } catch { }
            if ($canonicalRelative -and $value.Replace('\','/') -cne $canonicalRelative) {
                [void]$brokenMedia.Add([PSCustomObject]@{
                    Game=$gameName; GameXmlPath=$relative; Tag=$child.Name; XmlReference=$value; FullPath=$mediaFull
                    How="Media reference is not canonical (for example ././media/...); Stage 12 should normalize it before promotion."
                })
                continue
            }

            if (-not (Test-Path -LiteralPath $mediaFull -PathType Leaf)) {
                [void]$brokenMedia.Add(
                    [PSCustomObject]@{
                        Game = $gameName
                        GameXmlPath = $relative
                        Tag = $child.Name
                        XmlReference = $value
                        FullPath = $mediaFull
                        How = "The XML contains a media reference, but the referenced file does not exist."
                    }
                )
            }
        }
    }

    # --------------------------------------------------------
    # VERIFY THAT EVERY ACTUAL GAME/SOURCE FILE HAS AN XML ENTRY
    # --------------------------------------------------------
    $missingXmlEntries = New-Object System.Collections.ArrayList

    foreach ($actualGame in @(Get-GameFiles)) {

        $actualRelative = Get-RelativePath $Root $actualGame.FullName
        $actualKey = $actualRelative.Replace('\','/').ToLowerInvariant()

        if (-not $seenPaths.ContainsKey($actualKey)) {
            [void]$missingXmlEntries.Add(
                [PSCustomObject]@{
                    Game = $actualGame.BaseName
                    XmlPath = "./$actualRelative"
                    FullPath = $actualGame.FullName
                    How = "A real game/source file exists on disk, but the TEST XML contains no <game> entry for it."
                }
            )
        }
    }

    Write-Host ""
    Write-Host "XML root element     : $($Xml.DocumentElement.Name)"
    Write-Host "XML game entries     : $($games.Count)"
    Write-Host "Missing game paths   : $($missingGames.Count)"
    Write-Host "Missing XML entries  : $($missingXmlEntries.Count)"
    Write-Host "Duplicate XML paths  : $($duplicatePaths.Count)"
    Write-Host "Broken media refs    : $($brokenMedia.Count)"

    Add-Content -LiteralPath $VerificationLog -Value "XML root element     : $($Xml.DocumentElement.Name)"
    Add-Content -LiteralPath $VerificationLog -Value "XML game entries     : $($games.Count)"
    Add-Content -LiteralPath $VerificationLog -Value "Missing game paths   : $($missingGames.Count)"
    Add-Content -LiteralPath $VerificationLog -Value "Missing XML entries  : $($missingXmlEntries.Count)"
    Add-Content -LiteralPath $VerificationLog -Value "Duplicate XML paths  : $($duplicatePaths.Count)"
    Add-Content -LiteralPath $VerificationLog -Value "Broken media refs    : $($brokenMedia.Count)"
    Add-Content -LiteralPath $VerificationLog -Value ""

    if ($missingGames.Count -gt 0) {
        Write-Host ""
        Write-Host "MISSING GAME PATHS:"
        Add-Content -LiteralPath $VerificationLog -Value "MISSING GAME PATHS:"

        foreach ($item in $missingGames) {
            Write-Host ""
            Write-Host "  WHAT: Missing/invalid game source"
            Write-Host "  GAME: $($item.Game)"
            Write-Host "  XML : $($item.XmlPath)"
            Write-Host "  FULL: $($item.FullPath)"
            Write-Host "  HOW : $($item.How)"

            Add-Content -LiteralPath $VerificationLog -Value ""
            Add-Content -LiteralPath $VerificationLog -Value "  WHAT: Missing/invalid game source"
            Add-Content -LiteralPath $VerificationLog -Value "  GAME: $($item.Game)"
            Add-Content -LiteralPath $VerificationLog -Value "  XML : $($item.XmlPath)"
            Add-Content -LiteralPath $VerificationLog -Value "  FULL: $($item.FullPath)"
            Add-Content -LiteralPath $VerificationLog -Value "  HOW : $($item.How)"
        }

        Add-Content -LiteralPath $VerificationLog -Value ""
    }

    if ($missingXmlEntries.Count -gt 0) {
        Write-Host ""
        Write-Host "MISSING XML GAME ENTRIES:"
        Add-Content -LiteralPath $VerificationLog -Value "MISSING XML GAME ENTRIES:"

        foreach ($item in $missingXmlEntries) {
            Write-Host ""
            Write-Host "  WHAT: Game/source exists on disk but has no XML entry"
            Write-Host "  GAME: $($item.Game)"
            Write-Host "  XML : $($item.XmlPath)"
            Write-Host "  FULL: $($item.FullPath)"
            Write-Host "  HOW : $($item.How)"

            Add-Content -LiteralPath $VerificationLog -Value ""
            Add-Content -LiteralPath $VerificationLog -Value "  WHAT: Game/source exists on disk but has no XML entry"
            Add-Content -LiteralPath $VerificationLog -Value "  GAME: $($item.Game)"
            Add-Content -LiteralPath $VerificationLog -Value "  XML : $($item.XmlPath)"
            Add-Content -LiteralPath $VerificationLog -Value "  FULL: $($item.FullPath)"
            Add-Content -LiteralPath $VerificationLog -Value "  HOW : $($item.How)"
        }

        Add-Content -LiteralPath $VerificationLog -Value ""
    }

    if ($duplicatePaths.Count -gt 0) {
        Write-Host ""
        Write-Host "DUPLICATE XML PATHS:"
        Add-Content -LiteralPath $VerificationLog -Value "DUPLICATE XML PATHS:"

        foreach ($item in $duplicatePaths) {
            Write-Host ""
            Write-Host "  WHAT       : Duplicate XML game path"
            Write-Host "  PATH       : $($item.Path)"
            Write-Host "  GAME       : $($item.Game)"
            Write-Host "  FIRST GAME : $($item.FirstGame)"
            Write-Host "  FIRST PATH : $($item.FirstXmlPath)"
            Write-Host "  HOW        : More than one XML game entry points to the same normalized ROM/source path."

            Add-Content -LiteralPath $VerificationLog -Value ""
            Add-Content -LiteralPath $VerificationLog -Value "  WHAT       : Duplicate XML game path"
            Add-Content -LiteralPath $VerificationLog -Value "  PATH       : $($item.Path)"
            Add-Content -LiteralPath $VerificationLog -Value "  GAME       : $($item.Game)"
            Add-Content -LiteralPath $VerificationLog -Value "  FIRST GAME : $($item.FirstGame)"
            Add-Content -LiteralPath $VerificationLog -Value "  FIRST PATH : $($item.FirstXmlPath)"
            Add-Content -LiteralPath $VerificationLog -Value "  HOW        : More than one XML game entry points to the same normalized ROM/source path."
        }

        Add-Content -LiteralPath $VerificationLog -Value ""
    }

    if ($brokenMedia.Count -gt 0) {
        Write-Host ""
        Write-Host "BROKEN MEDIA REFERENCES:"
        Add-Content -LiteralPath $VerificationLog -Value "BROKEN MEDIA REFERENCES:"

        foreach ($item in $brokenMedia) {
            Write-Host ""
            Write-Host "  WHAT : Broken media reference"
            Write-Host "  GAME : $($item.Game)"
            Write-Host "  GAME XML PATH: $($item.GameXmlPath)"
            Write-Host "  TAG  : <$($item.Tag)>"
            Write-Host "  XML  : $($item.XmlReference)"
            Write-Host "  FULL : $($item.FullPath)"
            Write-Host "  HOW  : $($item.How)"

            Add-Content -LiteralPath $VerificationLog -Value ""
            Add-Content -LiteralPath $VerificationLog -Value "  WHAT : Broken media reference"
            Add-Content -LiteralPath $VerificationLog -Value "  GAME : $($item.Game)"
            Add-Content -LiteralPath $VerificationLog -Value "  GAME XML PATH: $($item.GameXmlPath)"
            Add-Content -LiteralPath $VerificationLog -Value "  TAG  : <$($item.Tag)>"
            Add-Content -LiteralPath $VerificationLog -Value "  XML  : $($item.XmlReference)"
            Add-Content -LiteralPath $VerificationLog -Value "  FULL : $($item.FullPath)"
            Add-Content -LiteralPath $VerificationLog -Value "  HOW  : $($item.How)"
        }

        Add-Content -LiteralPath $VerificationLog -Value ""
    }

    Add-Content -LiteralPath $VerificationLog -Value "NOTE: Unreferenced media files are intentionally not treated as verification failures."
    Add-Content -LiteralPath $VerificationLog -Value "NOTE: Abandoned media means Stage 11 Media Audit found no exact or name-normalized actual game/source match."
    Add-Content -LiteralPath $VerificationLog -Value "NOTE: Recognized media that matches a game is handled by Stage 12 XML Repair."
    Add-Content -LiteralPath $VerificationLog -Value "Only broken XML references, generated-artifact game entries, missing game/source files, missing XML game entries, and duplicate XML paths block promotion."

    $clean = (
        $missingGames.Count -eq 0 -and
        $missingXmlEntries.Count -eq 0 -and
        $duplicatePaths.Count -eq 0 -and
        $brokenMedia.Count -eq 0
    )

    if ($clean) {
        $summary = "VERIFICATION CLEAN. $($games.Count) games. 0 missing sources. 0 missing XML entries. 0 duplicate paths. 0 broken media references."
        Write-Host $summary
        Add-Content -LiteralPath $VerificationLog -Value ""
        Add-Content -LiteralPath $VerificationLog -Value $summary
        Write-RccuStageSidecar 13 ([pscustomobject]@{Stage=13;Version=$script:RccuVersion;Root=$Root;Verified=$true;Summary=$summary;GameCount=$games.Count;MissingSources=0;MissingXmlEntries=0;DuplicatePaths=0;BrokenMedia=0})
        Update-Stage 13 100 "$summary See 000-Stage_13_Final_Verification.txt."
        return $true
    }

    $summary = "VERIFICATION FAILED. Missing sources: $($missingGames.Count). Missing XML entries: $($missingXmlEntries.Count). Duplicate paths: $($duplicatePaths.Count). Broken media: $($brokenMedia.Count). See 000-Stage_13_Final_Verification.txt for WHAT, WHERE, and HOW."
    Write-Host ""
    Write-Host $summary
    Add-Content -LiteralPath $VerificationLog -Value ""
    Add-Content -LiteralPath $VerificationLog -Value $summary
    Write-RccuStageSidecar 13 ([pscustomobject]@{Stage=13;Version=$script:RccuVersion;Root=$Root;Verified=$false;Summary=$summary;GameCount=$games.Count;MissingSources=$missingGames.Count;MissingXmlEntries=$missingXmlEntries.Count;DuplicatePaths=$duplicatePaths.Count;BrokenMedia=$brokenMedia.Count})
    Update-Stage 13 100 $summary

    return $false
}

# ============================================================
# BACKUP NAME
# ============================================================

function Get-NextBackupName {

    $candidate = Join-Path $Root "gamelist.backup.xml"

    if (-not (Test-Path -LiteralPath $candidate)) {
        return $candidate
    }

    $n = 1

    while ($true) {

        $candidate = Join-Path $Root "gamelist$n.backup.xml"

        if (-not (Test-Path -LiteralPath $candidate)) {
            return $candidate
        }

        $n++
    }
}

# ============================================================
# STAGE 13 - FINAL VERIFICATION & PROMOTION
# ============================================================

function Invoke-FinalPromotion {

    param(
        [bool]$VerificationClean
    )

    Write-Host ""
    Write-Host "============================================================"
    Write-Host "STAGE 13 - FINAL VERIFICATION & PROMOTION"
    Write-Host "============================================================"

    if ($script:ScanOnlyMode) {
        Update-Stage 13 100 "Scan Only: final verification/promotion was not performed; real gamelist.xml was left untouched."
        return $true
    }

    if ($script:StageSkipRequested[13]) {

        Write-Host "STAGE 13 skipped by user."

        Set-StageSkipped 13 "STAGE 13 skipped by user. Real gamelist.xml was left untouched."

        return $true
    }

    if (-not $VerificationClean) {

        Update-Stage 13 100 "Promotion skipped because verification was not clean."

        return $false
    }

    if (-not (Test-Path -LiteralPath $TestXml)) {

        Update-Stage 13 100 "Promotion skipped because gamelist_rccu.xml does not exist."

        return $false
    }

    $message = "Verification is clean.`r`n`r`nPromote gamelist_rccu.xml to gamelist.xml?"

    if (-not (Show-YesNo "Promote XML" $message)) {

        Write-Host "User chose not to promote TEST XML."

        Update-Stage 13 100 "Promotion declined. Real gamelist.xml was left untouched."

        return $true
    }

    Update-Stage 13 20 "Preparing backup..."

    $backup = Get-NextBackupName

    Write-Host "Backup target: $backup"

    try {

        if (Test-Path -LiteralPath $RealXml) {

            Move-Item `
                -LiteralPath $RealXml `
                -Destination $backup `
                -Force:$false

            Write-Host "Original gamelist.xml backed up to:"
            Write-Host $backup
        }

        if ($script:StageSkipRequested[13]) {
            Write-Host "STAGE 13 skipped by user before promotion."
            Set-StageSkipped 13 "STAGE 13 skipped by user. Real gamelist.xml was left untouched."
            return $true
        }

        Update-Stage 13 60 "Original XML backed up. Promoting TEST XML..."

        Move-Item `
            -LiteralPath $TestXml `
            -Destination $RealXml `
            -Force:$false

        Update-Stage 13 100 "Promotion complete. gamelist_rccu.xml is now gamelist.xml."

        Write-Host "PROMOTION COMPLETE."

        return $true
    }
    catch {

        Write-Host ""
        Write-Host "PROMOTION FAILED:"
        Write-Host $_.Exception.Message

        Update-Stage 13 70 "Promotion failed. Attempting restoration..."

        try {

            if (
                (Test-Path -LiteralPath $backup) -and
                (-not (Test-Path -LiteralPath $RealXml))
            ) {

                Move-Item `
                    -LiteralPath $backup `
                    -Destination $RealXml `
                    -Force:$false

                Write-Host "Original gamelist.xml restored."

                Update-Stage 13 100 "Promotion failed. Original gamelist.xml restored."
            }
            else {

                Update-Stage 13 100 "Promotion failed. Manual review required."
            }
        }
        catch {

            Write-Host "RESTORE FAILED:"
            Write-Host $_.Exception.Message

            Update-Stage 13 100 "Promotion and automatic restoration failed."
        }

        return $false
    }
}

# ============================================================
# WINDOWS THEME
# ============================================================
# Apply the Windows light/dark preference once at startup. There is no RCCU
# theme switch; the OS setting is authoritative.
Apply-WindowsThemeToControl $Form

# ============================================================
# WINDOW LAYOUT / MAXIMIZE BEHAVIOR
# ============================================================

$script:LayoutUpdating = $false

function Update-MainLayout {

    if ($script:LayoutUpdating) {
        return
    }

    $script:LayoutUpdating = $true

    try {
        $leftWidth = $MainSplit.Panel1.ClientSize.Width
        $leftHeight = $MainSplit.Panel1.ClientSize.Height
        $rightWidth = $MainSplit.Panel2.ClientSize.Width
        $rightHeight = $MainSplit.Panel2.ClientSize.Height

        # Keep the cleanup UI responsive inside the left pane.  The stage
        # controls are resized as a group so labels, progress bars and SKIP
        # buttons never sit outside the visible pane.  The stage scroller gets
        # a small amount of additional vertical room without changing scale.
         # The inner viewport is lowered 2 px while its height is increased 2 px,
         # keeping the bottom edge fixed; stage content is compensated separately.
        $ScopeGroup.Location = [System.Drawing.Point]::new(15,84)
        $OperationGroup.Location = [System.Drawing.Point]::new(335,84)
        $ModeHint.Location = [System.Drawing.Point]::new([int][math]::Min(665,[math]::Max(655,$leftWidth - 255)),91)
        $ModeHint.Width = [int][math]::Max(180,$leftWidth - $ModeHint.Left - 15)
        $ModeHint.Visible = $false
        $SetDefaultButton.Location = [System.Drawing.Point]::new(790,53)
        $SetDefaultButton.Size = [System.Drawing.Size]::new(77,30)
        $StartButton.Location = [System.Drawing.Point]::new(675,107)
        $PauseButton.Location = [System.Drawing.Point]::new(741,107)
        $StopButton.Location = [System.Drawing.Point]::new(807,107)
        $StagePanel.Location = [System.Drawing.Point]::new(11,158)
        $StagePanel.Width = [int][math]::Max(430, $leftWidth - 30)
        $StagePanel.Height = [int][math]::Max(250, $leftHeight - 235)
        $StageScrollPanel.Location = [System.Drawing.Point]::new(0,11)
        $StageScrollPanel.Size = [System.Drawing.Size]::new($StagePanel.ClientSize.Width,[int][math]::Max(1,$StagePanel.ClientSize.Height - 3))

        $stageWidth = [int][math]::Max(410, $StageScrollPanel.ClientSize.Width - 12)
        foreach ($stageNumber in $script:Stages.Keys) {
            $stage = $script:Stages[$stageNumber]
            $stage.Panel.Width = $stageWidth
            $stage.Panel.Height = 100

            $skipWidth = 115
            $percentWidth = 60
            $rightMargin = 10

            $stage.Percent.Width = $percentWidth
            $stage.Percent.Height = 30
            $stage.Percent.AutoSize = $false
            $stage.Percent.Left = [int][math]::Max(250, $stageWidth - $percentWidth - $rightMargin)
            $stage.Run.Left = 8
            $stage.Run.Top = 6
            $stage.Run.Width = 22
            $stage.Run.Height = 28
            $stage.Label.Left = 38
            $stage.Label.Width = [int][math]::Max(180, $stage.Percent.Left - 80)
            $stage.Label.Height = 30
            $stage.Label.AutoEllipsis = $false

            $stage.Skip.Width = $skipWidth
            $stage.Skip.Height = 32
            $stage.Skip.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
            $stage.Skip.Left = [int][math]::Max(250, $stageWidth - $skipWidth - $rightMargin)

            $stage.Bar.Left = 10
            $stage.Bar.Width = [int][math]::Max(220, $stage.Skip.Left - 20)
            $stage.Bar.Top = 40
            $stage.Bar.Height = 20

            $stage.Info.Left = 10
            $stage.Info.Top = 73
            $stage.Info.Width = [int][math]::Max(250, $stageWidth - 20)
            $stage.Info.AutoEllipsis = $true
            $stage.Info.Height = 22
            $stage.Info.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
        }

        # Status text remains plain/unboxed and sits just below the stage area.
        # The transport controls live under Browse, freeing the old bottom strip.
        $OutputLabel.Location = [System.Drawing.Point]::new(14,[int][math]::Max(0,$leftHeight - 67))
        $OutputLabel.Size = [System.Drawing.Size]::new(155,20)
        $StatusLabel.Location = [System.Drawing.Point]::new(167,[int][math]::Max(0,$leftHeight - 67))
        $StatusLabel.Width = [int][math]::Max(300,$leftWidth - 225)
        $StatusLabel.Height = 24
        # Keep the output pane readable at any window size.
        $OutputBox.Location = [System.Drawing.Point]::new(10,44)
        $OutputBox.Size = [System.Drawing.Size]::new(
            [int][math]::Max(200, $rightWidth - 20),
            [int][math]::Max(100, $rightHeight - 74)
        )
        $OutputHint.Location = [System.Drawing.Point]::new(12,[int][math]::Max(0,$rightHeight - 28))
        $OutputHint.Size = [System.Drawing.Size]::new([int][math]::Max(200,$rightWidth - 24),25)

        $StagePanel.PerformLayout()
        $MainSplit.PerformLayout()
        [System.Windows.Forms.Application]::DoEvents()
    }
    finally {
        $script:LayoutUpdating = $false
    }
}

# Use the entire working area for the single utility window.
# There is intentionally no separate output-window resize/position logic.
$Form.Add_Resize({
    # Do not touch the layout while Windows is minimizing the window.
    # Changing child control sizes during this transition can interfere with
    # the shell's normal taskbar restore state.
    if ($Form.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) {
        return
    }
    if ($script:LayoutUpdating) {
        return
    }
    Update-MainLayout
    $Form.Refresh()
})

# Keep normal WinForms minimize/restore behavior untouched.
# Windows owns the taskbar restore operation; do not override WindowState
# from Activated/ResizeEnd handlers because doing so can fight the shell
# and prevent a normal taskbar click from restoring the window.

# Recovery guard for the main taskbar window.  On some Windows/WinForms
# transitions the taskbar button can activate the form while its state remains
# minimized or its bounds are outside the current working area.  Defer the
# recovery until the activation message has completed so we do not fight the
# shell's own restore processing.
$Form.Add_Activated({
    try {
        if (-not $Form.IsDisposed) {
            $needsRestore = ($Form.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized)
            $screen = [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position)
            $work = $screen.WorkingArea
            $bounds = $Form.Bounds
            $offScreen = -not ($work.IntersectsWith($bounds))
            if ($needsRestore -or $offScreen -or -not $Form.Visible) {
                $restoreAction = [System.Action]{
                    try {
                        if ($Form.IsDisposed) { return }
                        if (-not $Form.Visible) { $Form.Show() }
                        if ($Form.WindowState -eq [System.Windows.Forms.FormWindowState]::Minimized) {
                            $Form.WindowState = [System.Windows.Forms.FormWindowState]::Normal
                        }
                        $currentScreen = [System.Windows.Forms.Screen]::FromPoint([System.Windows.Forms.Cursor]::Position)
                        if (-not $currentScreen.WorkingArea.IntersectsWith($Form.Bounds)) {
                            $Form.StartPosition = 'Manual'
                            $Form.Location = [System.Drawing.Point]::new(
                                [int]($currentScreen.WorkingArea.Left + 20),
                                [int]($currentScreen.WorkingArea.Top + 20)
                            )
                        }
                        $Form.ShowInTaskbar = $true
                        $Form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
                        $Form.BringToFront()
                        $Form.Activate()
                    } catch { }
                }
                [void]$Form.BeginInvoke($restoreAction)
            }
        }
    } catch { }
})

$Form.Add_Shown({
    Update-MainLayout
})


# ============================================================
# OUTPUT LOG INITIALIZATION
# ============================================================

Set-Content -LiteralPath $OutputLog -Value "RCCU — RetroBat Collection Cleanup Utility - Full Output - $(Get-Date)"
Add-Content -LiteralPath $OutputLog -Value "System root: $Root"
Add-Content -LiteralPath $OutputLog -Value "Root directory selected by user: $Root"
Add-Content -LiteralPath $OutputLog -Value ""

# ============================================================
# PREVIOUS STAGE RESULTS / REUSE ENGINE
# ============================================================
# Each stage gets its own decision at the moment that stage starts.
# YES/NO are per-stage; YES TO ALL / NO TO ALL affect only the remaining
# stages in the current run.  Reuse data is stored in machine-readable JSON
# sidecars so a human-readable report is never mistaken for executable data.

function Get-RccuStagePreviousDefinition {
    param([int]$Stage)
    $names = @{
        1='000-Stage_1_Permissions.txt'; 2='000-Stage_2_Duplicates.txt'
        3='000-Stage_3_ROM_Compression.txt'; 4='000-Stage_4_Media_Location.txt'
        5='000-Stage_5_Duplicate_Media.txt'; 6='000-Stage_6_Uniform_Images.txt'
        7='000-Stage_7_Black_Bar_Images.txt'; 8='000-Stage_8_PNG_Image_Conversion.txt'
        9='000-Stage_9_Video_Normalization.txt'; 10='000-Stage_10_Stale_XML_Audit.txt'
        11='000-Stage_11_Media_Audit.txt'; 12='000-Stage_12_XML_Repair.txt'
        13='000-Stage_13_Final_Verification.txt'
    }
    $label = @{
        1='File & Folder Permissions'; 2='Duplicate ROM Review'; 3='ROM Compression'
        4='Media Location & Placement Review'; 5='Duplicate Media Scanner'; 6='Empty / Uniform Image Scan'
        7='Black-Bar Image Review'; 8='PNG Image Conversion / Optimization'; 9='Video Normalization'
        10='Stale XML Audit'; 11='Media Audit'; 12='XML Repair'; 13='Final Verification & Promotion'
    }
    if (-not $names.ContainsKey($Stage)) { return $null }
    [pscustomobject]@{
        Number=$Stage; Stage=$label[$Stage]; Report=(Join-Path $Root $names[$Stage]);
        Sidecar=(Join-Path $Root ('000-Stage_{0:00}_Results.rccu' -f $Stage))
    }
}

function Show-RccuPreviousImportChoice {
    param([string]$StageName,[string]$Report,[string]$Sidecar,[int]$StageNumber)
    # Normalize stage names at display time so accidental repeated whitespace
    # can never appear in the Previous Results popup.
    $StageName = (($StageName -replace '\s+', ' ').Trim())
    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'RCCU - Previous Results Found'
    $form.StartPosition = 'CenterScreen'
    $form.Size = [System.Drawing.Size]::new(900,390)
    $form.MinimizeBox = $false; $form.MaximizeBox = $false; $form.FormBorderStyle='FixedDialog'
    $form.TopMost = $true
    $font = New-Object System.Drawing.Font('Segoe UI',11)
    $title = New-Object System.Windows.Forms.Label
    $title.Text = "Previous results found for Stage $StageNumber - $StageName"
    $title.Font = New-Object System.Drawing.Font('Segoe UI',14,[System.Drawing.FontStyle]::Bold)
    $title.AutoSize = $false; $title.Location=[System.Drawing.Point]::new(18,15); $title.Size=[System.Drawing.Size]::new(864,40)
    $title.TextAlign = [System.Drawing.ContentAlignment]::MiddleCenter
    $body = New-Object System.Windows.Forms.Label
    $body.Text = "Report:`r`n$Report`r`n`r`nReusable stage data:`r`n$Sidecar`r`n`r`nYES imports the previous results for this stage.`r`nNO runs a fresh scan.`r`nYES TO ALL / NO TO ALL applies to remaining stages in this run only."
    $body.AutoSize=$false; $body.Font=$font; $body.Location=[System.Drawing.Point]::new(18,62); $body.Size=[System.Drawing.Size]::new(864,175)
    $buttons = @()
    foreach($spec in @(@('YES','Import Previous Results',35),@('NO','Run Fresh Scan',245),@('YES TO ALL','Import All Remaining',455),@('NO TO ALL','Fresh Scan All Remaining',665))) {
        $b=New-Object System.Windows.Forms.Button; $b.Text=$spec[1]; $b.Location=[System.Drawing.Point]::new([int]$spec[2],255); $b.Size=[System.Drawing.Size]::new(185,48); $b.Font=$font; $b.Tag=$spec[0]; [void]$form.Controls.Add($b); [void]$($buttons += $b)
        $b.Add_Click({ param($sender,$e); $form.Tag=$sender.Tag; $form.DialogResult=[System.Windows.Forms.DialogResult]::OK; $form.Close() })
    }
    [void]$form.Controls.Add($title); [void]$form.Controls.Add($body)
    Set-WindowsThemeForForm $form
    $form.AcceptButton=$buttons[0]
    $form.CancelButton=$buttons[1]
    $form.Show()
    $form.Activate()
    $form.BringToFront()
    while ($form.Visible) {
        [System.Windows.Forms.Application]::DoEvents()
        [System.Threading.Thread]::Sleep(25)
    }
    $result=[string]$form.Tag
    try{$form.Dispose()}catch{}
    if ([string]::IsNullOrWhiteSpace($result)) { return 'NO' }
    return $result
}

function Invoke-RccuStagePreviousDecision {
    param([int]$Stage,[scriptblock]$Validator)
    $def=Get-RccuStagePreviousDefinition $Stage
    if ($null -eq $def) { return 'NO' }
    if ($script:PreviousImportNoAll) {
        $script:PreviousImportDecisions[$Stage]='NO'; $script:PreviousImportSelections[$Stage]=$false
        try { $oldSidecar = Get-RccuStageSidecar $Stage; if ($oldSidecar -and (Test-Path -LiteralPath $oldSidecar -PathType Leaf)) { Remove-Item -LiteralPath $oldSidecar -Force -ErrorAction SilentlyContinue } } catch { }
        return 'NO'
    }
    $hasSidecarFile=Test-Path -LiteralPath $def.Sidecar -PathType Leaf
    $hasReport=Test-Path -LiteralPath $def.Report -PathType Leaf
    $reportHeaderValid = $false
    if ($hasReport) {
        try {
            $reportHead = @(Get-Content -LiteralPath $def.Report -TotalCount 20 -ErrorAction Stop)
            $headerPattern = '^\s*RCCU\s+Stage\s+' + [regex]::Escape([string]$Stage) + '\b'
            $reportHeaderValid = (@($reportHead | Where-Object { [string]$_ -match $headerPattern }).Count -gt 0)
        } catch { $reportHeaderValid = $false }
    }
    $sidecarData = if ($hasSidecarFile) { try { Get-Content -LiteralPath $def.Sidecar -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop } catch { $null } } else { $null }
    $hasSidecar = ($hasReport -and $reportHeaderValid -and (Test-RccuStageSidecarData -Stage $Stage -Data $sidecarData))
    if ($hasSidecar -and $null -ne $Validator) {
        try { $hasSidecar = [bool](& $Validator $sidecarData) }
        catch { $hasSidecar = $false }
    }

    # A human-readable report alone is never importable. The matching .rccu
    # must parse, identify this exact stage and root, and contain its required
    # payload. Invalid/legacy sidecars quietly fall back to a fresh scan.
    Write-Host ("STAGE {0} PREVIOUS RESULTS CHECK: Root={1} | Interactive={2} | Report={3} | ReportHeader={4} | SidecarFile={5} | Importable={6}" -f $Stage,$Root,(-not $script:ScanOnlyMode),$hasReport,$reportHeaderValid,$hasSidecarFile,$hasSidecar)

    if (-not $hasSidecar) {
        $script:PreviousImportDecisions[$Stage]='NONE'
        $script:PreviousImportSelections[$Stage]=$false
        if ($hasSidecarFile) { try { Remove-Item -LiteralPath $def.Sidecar -Force -ErrorAction SilentlyContinue } catch { } }
        return 'NONE'
    }
    if ($script:ScanOnlyMode) { $script:PreviousImportDecisions[$Stage]='NO'; $script:PreviousImportSelections[$Stage]=$false; Write-Host "STAGE $Stage PREVIOUS RESULTS DECISION: SCAN ONLY - fresh scan"; return 'NO' }
    if ($script:PreviousImportYesAll) { $script:PreviousImportDecisions[$Stage]='YES'; $script:PreviousImportSelections[$Stage]=$true; Write-Host "STAGE $Stage PREVIOUS RESULTS DECISION: YES TO ALL (validated stage/root sidecar)"; return 'YES' }
    $choice=Show-RccuPreviousImportChoice -StageName $def.Stage -Report $def.Report -Sidecar $def.Sidecar -StageNumber $Stage
    Write-Host "STAGE $Stage PREVIOUS RESULTS DECISION: $choice"
    switch($choice) {
        'YES' { $script:PreviousImportDecisions[$Stage]='YES'; $script:PreviousImportSelections[$Stage]=$true; return 'YES' }
        'YES TO ALL' { $script:PreviousImportYesAll=$true; $script:PreviousImportDecisions[$Stage]='YES'; $script:PreviousImportSelections[$Stage]=$true; return 'YES' }
        'NO TO ALL' { $script:PreviousImportNoAll=$true; $script:PreviousImportDecisions[$Stage]='NO'; $script:PreviousImportSelections[$Stage]=$false; return 'NO' }
        default { $script:PreviousImportDecisions[$Stage]='NO'; $script:PreviousImportSelections[$Stage]=$false; return 'NO' }
    }
}

function Test-RccuStageImportSelected { param([int]$Stage) return [bool]$script:PreviousImportSelections[$Stage] }
function Get-RccuStageSidecar { param([int]$Stage) $d=Get-RccuStagePreviousDefinition $Stage; if($d){return $d.Sidecar}; return $null }
function Test-RccuStageSidecarData {
    param([int]$Stage,$Data)
    if ($null -eq $Data) { return $false }
    if ([int]$Data.Stage -ne $Stage) { return $false }
    if ($null -ne $Data.PSObject.Properties['SchemaVersion'] -and [int]$Data.SchemaVersion -ne 1) { return $false }
    if ([string]::IsNullOrWhiteSpace([string]$Data.Root)) { return $false }
    try {
        $savedRoot = [System.IO.Path]::GetFullPath([string]$Data.Root).TrimEnd('\')
        $currentRoot = [System.IO.Path]::GetFullPath([string]$Root).TrimEnd('\')
        if ($savedRoot -ine $currentRoot) { return $false }
    } catch { return $false }
    # Required payloads prevent a text report or a sidecar for a different
    # stage from being mistaken for importable data. Empty collections are
    # valid only when they are explicitly present in the sidecar.
    $required = @{
        1=@('Status','Items','Checked')
        2=@('Groups')
        3=@('Completed','Summary','Results','Compressed','Skipped','Failed','SavedBytes')
        4=@('Moves','Status')
        5=@('Groups','Status')
        6=@('Items')
        7=@('Items')
        8=@('Processed','Converted','OptimizedPng','Failed','Completed')
        9=@('Successful')
        10=@('Removed')
        11=@('Recognized','Unmatched','Ambiguous')
        12=@('Completed','Summary')
        13=@('Verified','Summary')
    }
    if (-not $required.ContainsKey($Stage)) { return $false }
    foreach ($propertyName in $required[$Stage]) {
        if ($null -eq $Data.PSObject.Properties[$propertyName]) { return $false }
    }
    if ($Stage -in @(1,4,5) -and [string]$Data.Status -match '^(?i:failed|error|stopped|incomplete)$') { return $false }
    if ($Stage -eq 8 -and -not [bool]$Data.Completed) { return $false }
    if ($Stage -eq 12 -and -not [bool]$Data.Completed) { return $false }
    if ($Stage -eq 13 -and -not [bool]$Data.Verified) { return $false }
    if ($Stage -eq 1 -and [string]$Data.Status -notin @('Completed','Clean','Repaired')) { return $false }
    if ($Stage -eq 3 -and -not [bool]$Data.Completed) { return $false }
    if ($Stage -eq 4 -and [string]$Data.Status -ne 'Completed') { return $false }
    if ($Stage -eq 5 -and [string]$Data.Status -ne 'Completed') { return $false }
    return $true
}
function Read-RccuStageSidecar { param([int]$Stage)
    $p=Get-RccuStageSidecar $Stage
    if(-not $p -or -not(Test-Path -LiteralPath $p -PathType Leaf)){return $null}
    try {
        $data = Get-Content -LiteralPath $p -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if (-not (Test-RccuStageSidecarData -Stage $Stage -Data $data)) { return $null }
        return $data
    } catch { return $null }
}
function Write-RccuStageSidecar { param([int]$Stage,$Data)
    $tempPath = $null
    try {
        $p=Get-RccuStageSidecar $Stage
        if (-not $p -or $null -eq $Data) { return }
        if ($null -eq $Data.PSObject.Properties['Stage']) { $Data | Add-Member -NotePropertyName 'Stage' -NotePropertyValue $Stage }
        if ($null -eq $Data.PSObject.Properties['Version']) { $Data | Add-Member -NotePropertyName 'Version' -NotePropertyValue $script:RccuVersion }
        if ($null -eq $Data.PSObject.Properties['SchemaVersion']) { $Data | Add-Member -NotePropertyName 'SchemaVersion' -NotePropertyValue 1 }
        if ($null -eq $Data.PSObject.Properties['Root']) { $Data | Add-Member -NotePropertyName 'Root' -NotePropertyValue $Root }
        if ($null -eq $Data.PSObject.Properties['Created']) { $Data | Add-Member -NotePropertyName 'Created' -NotePropertyValue (Get-Date) }
        $tempPath = $p + '.tmp'
        $Data | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $tempPath -Encoding UTF8 -ErrorAction Stop
        Move-Item -LiteralPath $tempPath -Destination $p -Force -ErrorAction Stop
    } catch {
        try { if ($tempPath -and (Test-Path -LiteralPath $tempPath -PathType Leaf)) { Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue } } catch { }
        Write-Host "WARNING: Could not write reusable Stage $Stage results: $($_.Exception.Message)"
    }
}

# ============================================================
# MAIN
# ============================================================

$script:MaintenanceFinished = $false
$script:ForceClose = $false
$script:StartRequested = $false
$script:StopRequested = $false
$script:MaintenanceRunning = $false
$script:Paused = $false

$Form.Add_FormClosing({
    param($sender,$e)
    # Before START is pressed, or after cleanup has finished, the X closes the utility normally.
    # Only protect the window while an active maintenance operation is running.
    if ($script:MaintenanceRunning -and -not $script:ForceClose) {
        $e.Cancel = $true
        $script:StopRequested = $true
        foreach ($n in 1..13) { $script:StageSkipRequested[$n] = $true }
        $StatusLabel.Text = "Stopping..."
    }
})

$Form.Add_FormClosed({
    if ($script:DuplicatePreviewCache) {
        foreach ($cachedPreview in @($script:DuplicatePreviewCache.Values)) {
            try { $cachedPreview.Dispose() } catch { }
        }
        $script:DuplicatePreviewCache.Clear()
        $script:DuplicatePreviewCacheOrder.Clear()
    }
    if ($script:RazorIcon) { try { $script:RazorIcon.Dispose() } catch { } }
    if ($razorBitmap) { try { $razorBitmap.Dispose() } catch { } }
})

try {

    Write-Host ""
    $separator = "=" * 60
    Write-Host $separator
    $profileUrl = "https://github.com/Cutter81"
    $osc8Open = [char]27 + "]8;;" + $profileUrl + [char]27 + "\"
    $osc8Close = [char]27 + "]8;;" + [char]27 + "\"
    Write-Host ("Retrobat Cleanup Utility - By " + $osc8Open + "Cutter81" + $osc8Close)
    Write-Host $separator
    Write-Host "System root:"
    Write-Host $Root
    Write-Host ""

    # Give Windows a real restored size before maximizing.  v35 set the
    # normal Size to the entire working area and then maximized it, which can
    # make the taskbar restore state look like another maximized window.
    # Windows now owns the maximize/minimize/restore transition normally.
    $Form.StartPosition = "CenterScreen"
    $Form.Size = [System.Drawing.Size]::new(1400,900)
    $Form.ShowInTaskbar = $true

    $Form.Show()
    $Form.WindowState = [System.Windows.Forms.FormWindowState]::Maximized
    $Form.PerformLayout()
    $MainSplit.PerformLayout()
    $splitWidth = [int]$MainSplit.ClientSize.Width
    if ($splitWidth -gt 0) {
        # Seed the splitter from the actual fullscreen client width first.
        # WinForms requires SplitterDistance to remain between the two pane
        # minimums, so the minimums are intentionally applied immediately
        # after this valid distance has been established.
        $safeDistance = [int][math]::Round($splitWidth * $script:ProvenBaselineLeftFraction)
        $availableForLeft = [int][math]::Max(1,$splitWidth - $script:MinimumOutputPaneWidth)
        $safeDistance = [int][math]::Min($availableForLeft,$safeDistance)
        $safeDistance = [int][math]::Max(1,$safeDistance)
        if ($safeDistance -gt 0 -and $safeDistance -lt $splitWidth) {
            $MainSplit.SplitterDistance = $safeDistance
        }

        # Now that the splitter has a real, valid distance, lock in the
        # proven 1920x1080 left-pane minimum and the usable output minimum.
        # On the normal 1920x1080+ path these remain 922 px and 450 px.
        $MainSplit.Panel1MinSize = [int][math]::Min($script:MinimumLeftPaneWidth, [math]::Max(0,$MainSplit.SplitterDistance))
        $remainingRight = [int][math]::Max(0,$splitWidth - $MainSplit.SplitterDistance)
        $MainSplit.Panel2MinSize = [int][math]::Min($script:MinimumOutputPaneWidth, $remainingRight)

        # Re-clamp the distance after the minimums are installed.
        $safeDistance = [int][math]::Max(
            $MainSplit.Panel1MinSize,
            [math]::Min($splitWidth - $MainSplit.Panel2MinSize, $MainSplit.SplitterDistance)
        )
        if ($safeDistance -gt 0 -and $safeDistance -lt $splitWidth) {
            $MainSplit.SplitterDistance = $safeDistance
        }

        # Give the live output field much more screen real estate while
        # keeping it in the same right-side position.  The left RCCU controls
        # remain fully usable, while the output pane is now roughly twice as
        # wide as the previous layout.
        # The left RCCU panel must remain wide enough to contain the full
        # Operation box and the complete stage-list width before the live
        # output panel begins.  32% was too narrow on maximized displays,
        # causing the Output pane to cover the right side of Operation.
        # Keep roughly half the window for the controls and half for output.
        # Keep the same proportional layout used at 1920x1080, but never let
        # the left pane become smaller than that proven baseline.  The right
        # output pane receives whatever width remains.
    }
    Update-MainLayout
    $Form.PerformLayout()
    $Form.Refresh()
    [System.Windows.Forms.Application]::DoEvents()
    [System.Threading.Thread]::Sleep(150)
    [System.Windows.Forms.Application]::DoEvents()
    $Form.Activate()
    $Form.BringToFront()
    [RetroBatWindowApi]::SetForegroundWindow($Form.Handle) | Out-Null
    [System.Windows.Forms.Application]::DoEvents()

    function Write-RccuCombinedGameList {
        param([string]$RomsRoot,[datetime]$ScanDate)
        $parent = Split-Path -LiteralPath $RomsRoot -Parent
        if ([string]::IsNullOrWhiteSpace($parent)) { $parent = $RomsRoot }
        $output = Join-Path $parent 'RCCU-CombinedGameList.txt'
        $sections = New-Object System.Collections.ArrayList
        foreach ($systemRoot in @(Get-RccuSystemRootsFromRomsRoot -RomsRoot $RomsRoot)) {
            $listPath = Join-Path $systemRoot '000-GameList.txt'
            if (-not (Test-Path -LiteralPath $listPath -PathType Leaf)) { continue }
            try {
                $raw = @(Get-Content -LiteralPath $listPath -ErrorAction Stop)
                $marker = [array]::IndexOf($raw,'[GAME LIST]')
                if ($marker -ge 0 -and $marker -lt ($raw.Count - 1)) { $raw = @($raw[($marker + 1)..($raw.Count - 1)]) }
                $games = @($raw | ForEach-Object { ([string]$_).Trim() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            } catch { continue }
            if ($games.Count -eq 0) { continue }
            [void]$sections.Add([pscustomobject]@{System=(Split-Path -LiteralPath $systemRoot -Leaf);Games=$games;Count=$games.Count})
        }
        $total=0; foreach($sec in $sections){$total += $sec.Count}
        $lines = New-Object System.Collections.ArrayList
        [void]$lines.Add('RCCU COMBINED GAME LIST'); [void]$lines.Add('======================='); [void]$lines.Add('')
        [void]$lines.Add("Date Scanned: $($ScanDate.ToString('yyyy-MM-dd HH:mm:ss'))")
        [void]$lines.Add("Platforms: $($sections.Count)"); [void]$lines.Add("Games Total: $total"); [void]$lines.Add('')
        foreach($sec in @($sections | Sort-Object System)) {
            [void]$lines.Add("System: $($sec.System)"); [void]$lines.Add("Games: $($sec.Count)"); [void]$lines.Add('')
            foreach($game in $sec.Games){[void]$lines.Add($game)}
            [void]$lines.Add('')
        }
        [System.IO.File]::WriteAllLines($output,[string[]]$lines,[System.Text.UTF8Encoding]::new($false))
        Write-Host "Combined root game list saved: $output"
        return $output
    }

    function Get-RccuSystemRootsFromRomsRoot {
        param([Parameter(Mandatory=$true)][string]$RomsRoot)
        $result = New-Object System.Collections.ArrayList
        try {
            foreach ($dir in ([System.IO.DirectoryInfo]::new($RomsRoot)).EnumerateDirectories()) {
                if (Test-IsRccuRecoveryPath $dir.FullName) { continue }
                if (($dir.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
                # A ROMs root is conventionally a collection of immediate system directories.
                # Do not inspect gamelist.xml here; XML discovery is stage-controlled.
                [void]$result.Add([System.IO.Path]::GetFullPath($dir.FullName))
            }
        } catch { }
        return @($result | Sort-Object)
    }

    function Get-RccuProcessingRootsFast {
    param([Parameter(Mandatory=$true)][string]$StartRoot)

    $result = New-Object System.Collections.ArrayList
    $stack = New-Object System.Collections.ArrayList
    $rootInfo = Get-Item -LiteralPath $StartRoot -ErrorAction Stop
    [void]$stack.Add($rootInfo)
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $count = 0
    $lastPump = [Environment]::TickCount

    while ($stack.Count -gt 0) {
        $dir = $stack[$stack.Count - 1]
        $stack.RemoveAt($stack.Count - 1)
        if ($null -eq $dir) { continue }
        $full = [string]$dir.FullName
        if (-not $seen.Add($full)) { continue }
        if (Test-IsRccuRecoveryPath $full) { continue }

        $count++
        if (([Environment]::TickCount - $lastPump) -ge 100) {
            [System.Windows.Forms.Application]::DoEvents()
            $lastPump = [Environment]::TickCount
            $StatusLabel.Text = "Finding library roots... scanned $count directories"
        }

        if (Test-Path -LiteralPath (Join-Path $full 'gamelist.xml') -PathType Leaf) {
            [void]$result.Add([System.IO.Path]::GetFullPath($full))
        }

        try {
            foreach ($child in $dir.EnumerateDirectories()) {
                if (Test-IsRccuRecoveryPath $child.FullName) { continue }
                if (($child.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
                [void]$stack.Add($child)
            }
        }
        catch { }
    }

    return @($result | Sort-Object)
}

$StartButton.Add_Click({
        if ($script:MaintenanceRunning) { return }

        # Persist the chosen stage/scope/mode defaults once, when Play is pressed.
        # Do not perform disk I/O for each checkbox toggle.
        Save-RccuUiSettings

        # Commit the editable selector before any scan/root discovery begins.
        # This replaces the old startup directory dialog while keeping the
        # selected directory visible and changeable on the main window.
        $selectedRootText = $RootSelector.Text.Trim()
        if ([string]::IsNullOrWhiteSpace($selectedRootText)) {
            [System.Windows.Forms.MessageBox]::Show($Form,
                "Please select or enter a valid directory before starting RCCU.",
                "RCCU - Directory Required",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning) | Out-Null
            $RootSelector.Focus()
            return
        }
        try {
            $selectedRootFull = [System.IO.Path]::GetFullPath($selectedRootText)
            if (-not (Test-Path -LiteralPath $selectedRootFull -PathType Container)) {
                throw "Directory does not exist."
            }
            $script:Root = $selectedRootFull
            $Root = $selectedRootFull
            $RootSelector.Text = $selectedRootFull
            if ($RootSelector.Items.IndexOf($selectedRootFull) -lt 0) {
                [void]$RootSelector.Items.Add($selectedRootFull)
            }
            Add-RccuRecentPath -Path $selectedRootFull
            $script:RecycleMode = 'Uninitialized'
            $script:RecycleDriveRoot = $null
        }
        catch {
            [System.Windows.Forms.MessageBox]::Show($Form,
                "The selected directory is not valid:`r`n`r`n$selectedRootText",
                "RCCU - Invalid Directory",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
            $RootSelector.Focus()
            return
        }
        $script:StartRequested = $true
        $script:PreviousImportYesAll = $false
        $script:PreviousImportNoAll = $false
        $script:PreviousImportSelections.Clear()
        $script:PreviousImportDecisions.Clear()
        $script:MaintenanceRunning = $true
        $script:MaintenanceFinished = $false
        $script:StopRequested = $false
        $script:Paused = $false
        # Lock run configuration while RCCU is actively processing.  The
        # controls are restored in the processing finally block so this same
        # window can be reused for another directory without restarting RCCU.
        $StartButton.Enabled = $false
        $BrowseRootButton.Enabled = $false
        $RootSelector.Enabled = $false
        $StopButton.Enabled = $true
        $PauseButton.Enabled = $true
        $PauseButton.Text = "Ⅱ"
        # Keep the checkboxes enabled so their checked state stays blue and legible.
        # AutoCheck locks user changes while the run is active without the faded
        # disabled-control rendering used by Windows Forms.
        foreach ($n in 1..13) { $script:Stages[$n].Run.AutoCheck = $false }
        $StatusLabel.Text = "Starting..."
        [System.Windows.Forms.Application]::DoEvents()

        foreach ($n in 1..13) {
            $script:StageSkipRequested[$n] = -not (Test-StageSelected $n)
        }

        try {
            $rootsToProcess = New-Object System.Collections.ArrayList
            $script:ScanScope = if ($RootScopeCheck.Checked) { 'Root' } else { 'System' }
            $script:ScanOnlyMode = [bool]$ScanOnlyCheck.Checked
            $script:RootScanOriginalStartedAt = Get-Date
            if ($script:ScanScope -eq 'Root') {
                foreach ($foundRoot in @(Get-RccuSystemRootsFromRomsRoot -RomsRoot $Root)) { [void]$rootsToProcess.Add($foundRoot) }
                $rootsToProcess = @($rootsToProcess | Sort-Object -Unique)
                if ($rootsToProcess.Count -eq 0) { throw "No system directories were found directly under the selected ROMs Root." }
                Write-Host "ROMs Root scope: $($rootsToProcess.Count) system director$(if($rootsToProcess.Count -eq 1){'y'}else{'ies'}) queued."
            } else { [void]$rootsToProcess.Add([System.IO.Path]::GetFullPath($Root)) }
            if ($script:ScanOnlyMode) { Write-Host "SCAN ONLY: no questions, deletions, XML promotion, media moves, or video replacement will be performed." }


            foreach ($processingRoot in @($rootsToProcess)) {
                if ($script:StopRequested) { break }
                $Root = [System.IO.Path]::GetFullPath($processingRoot)
                $RealXml = Join-Path $Root "gamelist.xml"
                $TestXml = Join-Path $Root "gamelist_rccu.xml"
                $DuplicateLog = Join-Path $Root "000-Stage_2_Duplicates.txt"
                $UniformLog = Join-Path $Root "000-Stage_6_Uniform_Images.txt"
$MediaLocationLog = Join-Path $Root "000-Stage_4_Media_Location.txt"
$IllegalMediaDirectoryLog = Join-Path $Root "000-Stage_4_Illegal_Media_Directory_Structures.txt"
                $MediaLog = Join-Path $Root "000-Stage_11_Media_Audit.txt"
                $VerificationLog = Join-Path $Root "000-Stage_13_Final_Verification.txt"
                $OutputLog = Join-Path $Root "000-Output.txt"
                $StaleXmlLog = Join-Path $Root "000-Stage_10_Stale_XML_Audit.txt"
$XmlRepairLog = Join-Path $Root "000-Stage_12_XML_Repair.txt"
                $NormalizedGameListLog = Join-Path $Root "000-GameList.txt"
                $VideoNormalizationLog = Join-Path $Root "000-Stage_9_Video_Normalization.txt"
                Initialize-RecycleStrategy -RootPath $Root
                Reset-Stage4MediaMoveTracking
                $RootSelector.Text = $Root
                Write-Host "PROCESSING ROOT: $Root"
                Write-Host "============================================================"
                $script:RootScanStartedAt = Get-Date
                if ($null -eq $script:RootScanOriginalStartedAt) { $script:RootScanOriginalStartedAt = $script:RootScanStartedAt }
                Set-Content -LiteralPath $OutputLog -Value "RCCU — RetroBat Collection Cleanup Utility - Full Output - $($script:RootScanStartedAt)"
                Add-Content -LiteralPath $OutputLog -Value "System root: $Root"
                Add-Content -LiteralPath $OutputLog -Value "Scan scope: $($script:ScanScope)"
                Add-Content -LiteralPath $OutputLog -Value "Operation: $(if($script:ScanOnlyMode){'Scan Only'}else{'Interactive'})"
                Add-Content -LiteralPath $OutputLog -Value "Date Scanned: $($script:RootScanStartedAt.ToString('yyyy-MM-dd HH:mm:ss'))"
                Add-Content -LiteralPath $OutputLog -Value ""
                Add-Content -LiteralPath $OutputLog -Value ""
                $script:OutputLogBuffer.Clear()
                foreach ($n in 1..13) { $script:StageSkipRequested[$n] = -not (Test-StageSelected $n) }

            if (Test-StageSelected 1) {
                if (-not (Invoke-FileFolderPermissions)) { throw "Cleanup stopped after Stage 1." }
                if ($script:StopRequested) { throw "Cleanup stopped by user." }
            } else {
                # Stage 1 is an explicit opt-in prerequisite.  When it is not
                # selected, do not enumerate or inspect the collection for
                # permissions at all.  This keeps startup immediate on large
                # removable/network collections.
                Set-StageSkipped 1 "Stage 1 not selected. Permission checks not run."
            }

            if (Test-StageSelected 2) {
                if (-not (Invoke-DuplicateReview)) { throw "Cleanup stopped after Stage 2." }
                if ($script:StopRequested) { throw "Cleanup stopped by user." }
            } else { Set-StageSkipped 2 "Stage 2 not selected." }

            if (Test-StageSelected 3) {
                if (-not (Invoke-RomZipCompression -SystemRoot $Root -RealXmlPath $RealXml)) { throw "Cleanup stopped after Stage 3." }
                if ($script:StopRequested) { throw "Cleanup stopped by user." }
            } else { Set-StageSkipped 3 "Stage 3 not selected." }

            if (Test-StageSelected 4) {
                if (-not (Invoke-MediaLocationReview)) { throw "Cleanup stopped after Stage 4." }
                if ($script:StopRequested) { throw "Cleanup stopped by user." }
            } else { Set-StageSkipped 4 "Stage 4 not selected." }

            if (Test-StageSelected 5) {
                if (-not (Invoke-DuplicateMediaScanner)) { throw "Cleanup stopped after Stage 5." }
                if ($script:StopRequested) { throw "Cleanup stopped by user." }
            } else { Set-StageSkipped 5 "Stage 5 not selected." }

            if (Test-StageSelected 6) {
                if (-not (Invoke-UniformImageReview)) { throw "Cleanup stopped after Stage 6." }
                if ($script:StopRequested) { throw "Cleanup stopped by user." }
            } else { Set-StageSkipped 6 "Stage 6 not selected." }

            $xmlWorkflowSelected = (Test-StageSelected 8) -or (Test-StageSelected 10) -or (Test-StageSelected 11) -or (Test-StageSelected 12) -or (Test-StageSelected 13) -or (Test-StageSelected 3)
            if ($xmlWorkflowSelected -and -not (Test-Path -LiteralPath $RealXml -PathType Leaf)) { throw "No gamelist.xml exists for the selected XML-related stages." }
            if ($xmlWorkflowSelected) {
                Copy-Item -LiteralPath $RealXml -Destination $TestXml -Force
                Write-Host "Copied real gamelist.xml to gamelist_rccu.xml."
                Write-Host "XML path base: $Root"
                $realBaselineXml = Load-XmlSafe $RealXml
                $testBaselineXml = Load-XmlSafe $TestXml
                if ($null -eq $realBaselineXml -or $null -eq $testBaselineXml) { throw "Could not load the real gamelist.xml and/or the freshly copied gamelist_rccu.xml." }
                $realBaselineGames = @(Get-XmlGameNodes $realBaselineXml)
                $testBaselineGames = @(Get-XmlGameNodes $testBaselineXml)
                if ($realBaselineGames.Count -eq 0) { throw "The real gamelist.xml contains 0 game entries. Refusing to process an empty library." }
                if ($testBaselineGames.Count -ne $realBaselineGames.Count) { throw "TEST XML baseline validation failed: real gamelist.xml has $($realBaselineGames.Count) game entries but the freshly copied gamelist_rccu.xml has $($testBaselineGames.Count). No processing will continue." }
                Write-Host "TEST XML baseline verified: $($testBaselineGames.Count) game entries copied from the real gamelist.xml."

                $stage4XmlMoveCount = Apply-Stage4MediaMovesToXml $testBaselineXml
                if ($stage4XmlMoveCount -gt 0) {
                    Save-XmlSafe $testBaselineXml $TestXml
                    Write-Host "Updated $stage4XmlMoveCount XML media reference(s) to follow Stage 4 moves."
                }
                elseif ($script:Stage4MediaMoveRecords.Count -gt 0) {
                    Write-Host "Stage 4 recorded $($script:Stage4MediaMoveRecords.Count) media move(s); no XML references required updating."
                }
            }

            if (Test-StageSelected 7) {
                if (-not (Invoke-BlackBarCropReview)) { throw "Cleanup stopped after Stage 7." }
                if ($script:StopRequested) { throw "Cleanup stopped by user." }
            } else { Set-StageSkipped 7 "Stage 7 not selected." }

            if (Test-StageSelected 8) {
                $pngXml = if ($xmlWorkflowSelected) { $testBaselineXml } else { $null }
                $pngResult = Invoke-PngImageConversion $pngXml
                if ($null -eq $pngResult) { throw "Cleanup stopped because PNG image conversion failed." }
                if ($xmlWorkflowSelected) {
                    $testBaselineXml = $pngResult.Xml
                    if ($script:StopRequested) { throw "Cleanup stopped by user." }
                    Save-XmlSafe $testBaselineXml $TestXml
                }
                if ($script:StopRequested) { throw "Cleanup stopped by user." }
            } else { Set-StageSkipped 8 "Stage 8 not selected." }

            if (Test-StageSelected 9) {
                if (-not (Invoke-FinalVideoNormalization)) { throw "Cleanup stopped after Stage 9." }
                if ($script:StopRequested) { throw "Cleanup stopped by user." }
            } else { Set-StageSkipped 9 "Stage 9 not selected." }

            if ($xmlWorkflowSelected) {
                if (Test-StageSelected 10) {
                    if (-not (Invoke-StaleXmlAudit)) { throw "Cleanup stopped after Stage 10." }
                    if ($script:StopRequested) { throw "Cleanup stopped by user." }
                } else { Set-StageSkipped 10 "Stage 10 not selected." }

                $RepairXml = Load-XmlSafe $TestXml
                if ($null -eq $RepairXml) { throw "Could not load gamelist_rccu.xml." }
                if (Test-StageSelected 11) {
                    $mediaAudit = Invoke-MediaAudit $RepairXml
                    if ($script:StopRequested) { throw "Cleanup stopped by user." }
                } else {
                    Set-StageSkipped 11 "Stage 11 not selected."
                    $mediaAudit = @{ Recognized=@(); Unmatched=@(); Ambiguous=@(); Deleted=@() }
                }
                if (Test-StageSelected 12) {
                    $RepairXml = Invoke-XmlRepair $RepairXml $mediaAudit
                    if ($null -eq $RepairXml) { throw "Cleanup stopped because XML repair failed." }
                    if ($script:StopRequested) { throw "Cleanup stopped by user." }
                } else { Set-StageSkipped 12 "Stage 12 not selected." }
                # Final abandoned-media review belongs to the Stage 11/11 XML workflow.
                # Stage 13 is only verification/promotion; skipping it must not suppress
                # the user's opportunity to review unreferenced media for recycling.
                if ((Test-StageSelected 12) -and -not $script:ScanOnlyMode -and (Test-StageSelected 11) -and -not $script:StageSkipRequested[11] -and -not $script:StageSkipRequested[12] -and -not $script:StopRequested) {
                    $postXmlCleanup = Invoke-PostXmlMediaCleanup $mediaAudit $RepairXml
                    $mediaAudit.Deleted = @($postXmlCleanup.Deleted)
                    if ($script:StopRequested) { throw "Cleanup stopped by user." }
                }
                if (Test-StageSelected 13) {
                    if ($script:ScanOnlyMode) { Set-StageSkipped 13 "Scan Only: final verification/promotion was not performed."; $verificationClean = $false }
                    else {
                        $verificationClean = Invoke-FinalVerification
                        if ($script:StopRequested) { throw "Cleanup stopped by user." }
                        [void](Invoke-FinalPromotion $verificationClean)
                        if ($script:StopRequested) { throw "Cleanup stopped by user." }
                    }
                } else { Set-StageSkipped 13 "Stage 13 not selected. Final verification and promotion were skipped."; $verificationClean = $false }
            } else {
                Set-StageSkipped 10 "No XML-related stage selected."
                Set-StageSkipped 11 "No XML-related stage selected."
                Set-StageSkipped 12 "No XML-related stage selected."
                Set-StageSkipped 13 "No XML-related stage selected."
                $verificationClean = $false
            }

            # Always create the normalized game-title list after Stage 13 has completed or been skipped.
            try {
                Save-NormalizedGameList $NormalizedGameListLog
            }
            catch {
                Write-Host "WARNING: Could not save normalized game list: $($_.Exception.Message)"
            }

            Write-Host ""
            Write-Host "============================================================"
            Write-Host "RCCU — RETROBAT COLLECTION CLEANUP UTILITY FINISHED"
            Write-Host "============================================================"
            if ($verificationClean) { Write-Host "Final verification: CLEAN" } else { Write-Host "Final verification: NOT RUN or FAILED" }
            Write-Host ""
            Write-Host "TEST XML:"
            Write-Host $TestXml
            Write-Host ""
                $StatusLabel.Text = "Finished: $Root"
            } # foreach processingRoot

            if ($script:ScanScope -eq 'Root') {
                try {
                    $combinedDate = if ($script:RootScanOriginalStartedAt) { $script:RootScanOriginalStartedAt } else { Get-Date }
                    [void](Write-RccuCombinedGameList -RomsRoot $Root -ScanDate $combinedDate)
                } catch { Write-Host "WARNING: Could not create combined root game list: $($_.Exception.Message)" }
            }
        }
        catch {
            Write-Host ""
            Write-Host "============================================================"
            Write-Host "RCCU — RETROBAT COLLECTION CLEANUP UTILITY STOPPED / ERROR"
            Write-Host "============================================================"
            Write-Host $_.Exception.Message
            if ($script:StopRequested) { $StatusLabel.Text = "Stopped." } else { $StatusLabel.Text = "ERROR: $($_.Exception.Message)" }
        }
        finally {
            $script:MaintenanceRunning = $false
            $script:Paused = $false
            $script:MaintenanceFinished = $true

            # A run is complete (or was stopped).  Keep this RCCU instance
            # alive and make the main controls available for the next run.
            # The directory selector can now be changed and START can be
            # pressed again without launching another PowerShell instance.
            $StartButton.Enabled = $true
            $BrowseRootButton.Enabled = $true
            $RootSelector.Enabled = $true
            $StopButton.Enabled = $false
            $PauseButton.Enabled = $false
            $PauseButton.Text = "Ⅱ"
            foreach ($n in 1..13) { $script:Stages[$n].Run.AutoCheck = $true }
            [System.Windows.Forms.Application]::DoEvents()
        }
    })

    $PauseButton.Add_Click({
        if (-not $script:MaintenanceRunning) { return }

        if (-not $script:Paused) {
            $script:Paused = $true
            $PauseButton.Text = "▶"
            $StatusLabel.Text = "Paused."
            Write-Host "PAUSE requested by user."
        }
        else {
            $script:Paused = $false
            $PauseButton.Text = "Ⅱ"
            $StatusLabel.Text = "Resuming..."
            Write-Host "RESUME requested by user."
        }

        [System.Windows.Forms.Application]::DoEvents()
    })

    $StopButton.Add_Click({
        if (-not $script:MaintenanceRunning) { return }
        $script:StopRequested = $true
        foreach ($n in 1..13) { $script:StageSkipRequested[$n] = $true }
        $StatusLabel.Text = "Stopping..."
        [System.Windows.Forms.Application]::DoEvents()
    })

    while ($Form.Visible -and -not $script:StartRequested) {
        [System.Windows.Forms.Application]::DoEvents()
        [System.Threading.Thread]::Sleep(50)
    }

    while ($Form.Visible) {
        [System.Windows.Forms.Application]::DoEvents()
        [System.Threading.Thread]::Sleep(50)
    }
}
catch {
    Write-Host ""
    Write-Host "============================================================"
    Write-Host "FATAL ERROR"
    Write-Host "============================================================"
    Write-Host $_.Exception.Message
    Write-Host $_.ScriptStackTrace
    if ($StatusLabel) { $StatusLabel.Text = "ERROR: $($_.Exception.Message)" }
    $script:MaintenanceFinished = $true
    [System.Windows.Forms.MessageBox]::Show($Form,"The RCCU — RetroBat Collection Cleanup Utility encountered an error:`r`n`r`n$($_.Exception.Message)","RCCU - RetroBat Collection Cleanup Utility",[System.Windows.Forms.MessageBoxButtons]::OK,[System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
    while ($Form.Visible) { [System.Windows.Forms.Application]::DoEvents(); [System.Threading.Thread]::Sleep(50) }
}
