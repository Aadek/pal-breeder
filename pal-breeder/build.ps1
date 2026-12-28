# powershell -File build.ps1  -> makes Pal-Breeder.zip: the mod and its calculator helper with its own .NET, laid out like the game folder. It downloads nothing: UE4SS is a requirement
$ErrorActionPreference = 'Stop'; $here = $PSScriptRoot; $helper = "$here\..\palcalc-helper"; $stage = Join-Path $env:TEMP "palbox-build-$PID\Pal-Breeder"
$mod = "$stage\Pal\Binaries\Win64\ue4ss\Mods\PalBreeder"; New-Item -ItemType Directory -Force "$mod\data" | Out-Null; Copy-Item "$here\package\files\PalBreeder\*" $mod -Recurse; $to = "$mod\breeding"
$dotnet = "$here\..\tools\dotnet9\dotnet.exe"; if (-not (Test-Path $dotnet)) { $dotnet = "dotnet" }   # a .NET 9 SDK
& $dotnet publish "$helper\BreedingHelper.csproj" -c Release -r win-x64 --self-contained true -p:DebugType=none -p:SatelliteResourceLanguages=en -o $to | Out-Null; if ($LASTEXITCODE) { throw 'The helper did not build.' }
Copy-Item "$helper\starter.dll", "$helper\PalCalc-LICENSE.txt" $to
Remove-Item "$to\createdump.exe"   # only for crash reports of .NET
Copy-Item "$here\..\LICENSE" "$mod\licenses\Pal-Breeder-LICENSE.txt"; Copy-Item "$here\package\README.txt" $mod; New-Item "$mod\enabled.txt" -ItemType File | Out-Null; 'Pal Breeder keeps your recorded Pals and saved paths in this folder.' | Set-Content "$mod\data\about-this-folder.txt"
Compress-Archive "$stage\Pal" "$here\Pal-Breeder.zip" -Force; Remove-Item (Split-Path $stage) -Recurse; Write-Host ('{0:n0} MB' -f ((Get-Item "$here\Pal-Breeder.zip").Length / 1MB))
