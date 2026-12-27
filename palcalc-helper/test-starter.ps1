# Loads starter.dll the way the game would and watches for any new visible window. Usage: powershell -File test-starter.ps1
Add-Type @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class T {
  [DllImport("kernel32", SetLastError=true, CharSet=CharSet.Unicode)] public static extern IntPtr LoadLibrary(string p);
  [DllImport("kernel32", CharSet=CharSet.Ansi)] public static extern IntPtr GetProcAddress(IntPtr h, string n);
  [UnmanagedFunctionPointer(CallingConvention.Cdecl)] public delegate int F(IntPtr l);
  delegate bool E(IntPtr h, IntPtr p); [DllImport("user32")] static extern bool EnumWindows(E e, IntPtr p); [DllImport("user32")] static extern bool IsWindowVisible(IntPtr h); [DllImport("user32", CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  public static HashSet<string> Seen() { var r = new HashSet<string>(); EnumWindows((h, p) => { if (IsWindowVisible(h)) { var s = new StringBuilder(200); GetClassName(h, s, 200); r.Add(h + " " + s); } return true; }, IntPtr.Zero); return r; }
}
'@
$o = "$PSScriptRoot\bin\Release\net9.0"; $h = [T]::LoadLibrary("$o\starter.dll"); $p = [T]::GetProcAddress($h, 'start'); "loaded: $($h -ne 0), start found: $($p -ne 0)"
if ($p -eq 0) { exit 1 }
$before = [T]::Seen(); $new = @{}; $f = [Runtime.InteropServices.Marshal]::GetDelegateForFunctionPointer($p, [T+F]); $w = [Diagnostics.Stopwatch]::StartNew(); $back = $f.Invoke([IntPtr]::Zero); "returned $back after $($w.ElapsedMilliseconds) ms"
while ($w.Elapsed.TotalSeconds -lt 15 -and -not (Test-Path "$PSScriptRoot\out.tsv")) { foreach ($x in [T]::Seen()) { if (-not $before.Contains($x)) { $new[$x] = 1 } }; Start-Sleep -Milliseconds 5 }
"answer: $(Test-Path "$PSScriptRoot\out.tsv") after $($w.ElapsedMilliseconds) ms; new windows: $($new.Count) $($new.Keys -join '; ')"
