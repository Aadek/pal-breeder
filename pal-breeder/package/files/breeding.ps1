# Hands the Pals seen in your Palbox to PalCalc and opens it. -NoOpen only updates the list. -Folder is for testing.
param([string]$Folder = "$env:LOCALAPPDATA\PalBreeder", [switch]$NoOpen)
# PalCalc's words for where a Pal is, put plainly. Same length, so the file's layout does not move; the original is kept as PalCalc.UI.dll.original.
function Set-Words($dll) {
  $latin = [Text.Encoding]::GetEncoding(28591); $old = $latin.GetString([IO.File]::ReadAllBytes($dll)); $new = $old
  foreach ($w in @('{Label} (custom)', '{Label}'), @('(Custom)', 'Palbox'), @('Captured', 'Wild')) { $head = [string][char]1 + [char]$w[0].Length; $new = $new.Replace($head + $w[0], $head + $w[1].PadRight($w[0].Length)) }
  if ($new -cne $old) { if (-not (Test-Path "$dll.original")) { Copy-Item $dll "$dll.original" }; [IO.File]::WriteAllBytes($dll, $latin.GetBytes($new)) }
}
$ErrorActionPreference = 'Stop'; $utf8 = New-Object Text.UTF8Encoding $false
try {
  $data = Join-Path ([IO.File]::ReadAllText("$Folder\mod-path.txt")).Trim() 'data'; $calc = "$Folder\PalCalc"
  $tsv = Get-ChildItem $data -Filter *.tsv -ErrorAction SilentlyContinue | Where-Object Name -ne 'saved-paths.tsv' | Sort-Object LastWriteTime -Descending | Select-Object -First 1   # the world played last
  if (-not $tsv) { throw "No Pals recorded yet. Start Palworld, open your Palbox and look at each page for about 3 seconds, then try again." }
  if (Get-Process 'PalCalc.UI' -ErrorAction SilentlyContinue) { throw "PalCalc is already open. Close it first, then try again so it picks up the new list." }
  $known = @{}; [IO.File]::ReadAllLines("$Folder\pal-names.txt") | ForEach-Object { $known[$_.ToLower()] = $_ }
  $skipped = @(); $pals = 0; $pages = [ordered]@{}; $base = @{}; $list = { param($s) , [string[]]@($s -split ',' | Where-Object { $_ }) }
  foreach ($l in [IO.File]::ReadAllLines($tsv.FullName, $utf8)) {
    if (-not $l) { continue }
    $c = $l.Split("`t"); $kind = $known[($c[3] -replace '^boss_', '').ToLower()]
    if (-not $kind -or $c[4] -notin '1', '2') { $skipped += $c[3]; continue }
    $pg = [int]$c[1]; if ($pg -eq 1000) { $label = 'Party' } elseif ($pg -ge 2000) { if (-not $base.Contains($pg)) { $base[$pg] = "Base $($base.Count + 1)" }; $label = $base[$pg] } else { $label = "Palbox, page $($pg + 1)" }; if (-not $pages.Contains($label)) { $pages[$label] = @() }; $pals++
    $pages[$label] += [ordered]@{
      InternalName = $kind; Location = [ordered]@{ ContainerId = $label; Type = 'Custom'; Index = [int]$c[2] }; Gender = @{ '1' = 'MALE'; '2' = 'FEMALE' }[$c[4]]
      PassiveSkills = & $list $c[11]; ActiveSkills = & $list $c[13]; EquippedActiveSkills = & $list $c[12]; Level = [int]$c[5]
      IV_HP = [int]$c[7]; IV_Melee = [int]$c[8]; IV_Shot = [int]$c[9]; IV_Defense = [int]$c[10]; IsOnExpedition = $false; Rank = [Math]::Max(1, [int]$c[6]); OwnerPlayerId = $null; NickName = $c[14]
    }
  }
  Set-Words "$calc\PalCalc.UI.dll"
  $save = "$calc\data\Fake User-My Palbox"; New-Item -ItemType Directory -Force $save | Out-Null
  if (-not (Test-Path "$calc\data\settings.json")) { Copy-Item "$Folder\palcalc-settings.json" "$calc\data\settings.json"; [IO.File]::WriteAllText("$calc\data\storage-format.json", '{"version":10}', $utf8) }
  # keep any lists made by hand in PalCalc; replace only ours
  $file = "$save\custom-containers.json"; $others = @()
  if (Test-Path $file) { $others = @(([IO.File]::ReadAllText($file, $utf8) | ConvertFrom-Json).CustomContainers | Where-Object { $_.Label -notmatch '^(?:(In your )?Palbox(, page \d+)?|Party|Base \d+)$' }); Copy-Item $file "$file.bak" -Force }
  $all = @($pages.Keys | Sort-Object { if ($_ -eq 'Party') { 1e6 } elseif ($_ -match '^Base ') { 1e6 + [int]($_ -replace '\D') } else { [int]($_ -replace '\D') } } | ForEach-Object { [ordered]@{ Label = $_; Contents = @($pages[$_]) } }) + $others
  [IO.File]::WriteAllText($file, (ConvertTo-Json ([ordered]@{ CustomContainers = $all }) -Depth 10 -Compress), $utf8)
  Write-Host "$pals Pals sent to PalCalc (last seen in game: $($tsv.LastWriteTime.ToString('g')))." -ForegroundColor Green
  if ($skipped) { Write-Host "Left out $($skipped.Count) that PalCalc does not know: $(($skipped | Sort-Object -Unique) -join ', ')" -ForegroundColor Yellow }
  if (-not $NoOpen) { Start-Process "$calc\PalCalc.UI.exe" -WorkingDirectory $calc; Start-Sleep 3 }
} catch { Write-Host $_.Exception.Message -ForegroundColor Yellow; if (-not $NoOpen) { Read-Host 'Press Enter to close' }; exit 1 }
