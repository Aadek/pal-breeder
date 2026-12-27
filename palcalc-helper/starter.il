// A tiny DLL the mod loads with package.loadlib: starts BreedingHelper.exe from its own folder with no window (os.execute would flash a console).
// Build: C:\Windows\Microsoft.NET\Framework64\v4.0.30319\ilasm.exe /dll /x64 /output=starter.dll starter.il
.assembly extern mscorlib { .publickeytoken = (B7 7A 5C 56 19 34 E0 89) .ver 4:0:0:0 }
.assembly extern System { .publickeytoken = (B7 7A 5C 56 19 34 E0 89) .ver 4:0:0:0 }
.assembly starter {}
.module starter.dll
.corflags 0x00000000
.vtfixup [1] int64 fromunmanaged at VT_01
.data VT_01 = int64(0)
.class public Starter extends [mscorlib]System.Object {
  .method public static int32 modopt([mscorlib]System.Runtime.CompilerServices.CallConvCdecl) start(native int lua) cil managed {
    .vtentry 1 : 1
    .export [1] as start
    .maxstack 4
    .locals init (class [System]System.Diagnostics.ProcessStartInfo info)
    .try {
      newobj instance void [System]System.Diagnostics.ProcessStartInfo::.ctor()
      stloc.0
      ldloc.0
      call class [mscorlib]System.Reflection.Assembly [mscorlib]System.Reflection.Assembly::GetExecutingAssembly()
      callvirt instance string [mscorlib]System.Reflection.Assembly::get_Location()
      call string [mscorlib]System.IO.Path::GetDirectoryName(string)
      ldstr "BreedingHelper.exe"
      call string [mscorlib]System.IO.Path::Combine(string, string)
      callvirt instance void [System]System.Diagnostics.ProcessStartInfo::set_FileName(string)
      ldloc.0
      ldc.i4.0
      callvirt instance void [System]System.Diagnostics.ProcessStartInfo::set_UseShellExecute(bool)
      ldloc.0
      ldc.i4.1
      callvirt instance void [System]System.Diagnostics.ProcessStartInfo::set_CreateNoWindow(bool)
      ldloc.0
      call class [System]System.Diagnostics.Process [System]System.Diagnostics.Process::Start(class [System]System.Diagnostics.ProcessStartInfo)
      pop
      leave.s done
    } catch [mscorlib]System.Object { pop leave.s done }   // the mod notices that no answer comes
    done: ldc.i4.0
    ret
  }
}
