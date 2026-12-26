# Puts Klangrausch into SteamVR's library, so that it can be started inside the headset.
# -Remove takes it out again. Plain ASCII: Windows PowerShell reads files without a mark as ANSI.
param([switch]$Remove)
$ErrorActionPreference = 'Stop'
$manifest = Join-Path $PSScriptRoot 'klangrausch.vrmanifest'
$list = Join-Path $env:LOCALAPPDATA 'openvr\openvrpaths.vrpath'
if (-not (Test-Path $list)) { 'SteamVR: not installed yet'; exit 0 }
$paths = [IO.File]::ReadAllText($list) | ConvertFrom-Json

if (-not $Remove) {
  $name = @{ name = 'Klangrausch'; description = 'Musik-Visuals in VR' }
  $app = [ordered]@{
    app_key = 'klangrausch.visualizer'; launch_type = 'binary'
    binary_path_windows = Join-Path $PSScriptRoot 'klangrausch.exe'
    working_directory = $PSScriptRoot; arguments = '--xr-mode on'
    image_path = Join-Path $PSScriptRoot 'icon.png'
    is_dashboard_overlay = $false; strings = @{ en_us = $name; de_de = $name }
  }
  $all = [ordered]@{ source = 'builtin'; applications = @($app) } | ConvertTo-Json -Depth 6
  [IO.File]::WriteAllText($manifest, $all)
}

# A running SteamVR has to be told, it would overwrite its list. As a utility this never starts it.
$dll = Join-Path $paths.runtime[0] 'bin\win64\openvr_api.dll'
if ((Get-Process vrserver -ErrorAction SilentlyContinue) -and (Test-Path $dll)) {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class Vr {
  [DllImport("kernel32", CharSet = CharSet.Unicode)] static extern IntPtr LoadLibrary(string path);
  [DllImport("openvr_api", CallingConvention = CallingConvention.Cdecl)] static extern IntPtr VR_InitInternal2(out int error, int type, IntPtr info);
  [DllImport("openvr_api", CallingConvention = CallingConvention.Cdecl)] static extern IntPtr VR_GetGenericInterface(byte[] name, out int error);
  [DllImport("openvr_api", CallingConvention = CallingConvention.Cdecl)] static extern void VR_ShutdownInternal();
  delegate int AddManifest(byte[] path, [MarshalAs(UnmanagedType.I1)] bool temporary);
  delegate int RemoveManifest(byte[] path);
  static byte[] Text(string s) { return Encoding.UTF8.GetBytes(s + "\0"); }
  public static int Tell(string dll, string manifest, bool remove) {
    int error;
    if (LoadLibrary(dll) == IntPtr.Zero) return -1;
    VR_InitInternal2(out error, 4, IntPtr.Zero);
    if (error != 0) return error;
    try {
      IntPtr table = VR_GetGenericInterface(Text("FnTable:IVRApplications_007"), out error);
      if (table == IntPtr.Zero) return -2;
      IntPtr call = Marshal.ReadIntPtr(table, remove ? IntPtr.Size : 0);
      if (remove) return ((RemoveManifest)Marshal.GetDelegateForFunctionPointer(call, typeof(RemoveManifest)))(Text(manifest));
      return ((AddManifest)Marshal.GetDelegateForFunctionPointer(call, typeof(AddManifest)))(Text(manifest), false);
    } finally { VR_ShutdownInternal(); }
  }
}
'@
  "SteamVR: told, code $([Vr]::Tell($dll, $manifest, [bool]$Remove))"
  exit 0
}

$file = Join-Path $paths.config[0] 'appconfig.json'
if (-not (Test-Path $file)) { 'SteamVR: never started yet'; exit 0 }
$config = [IO.File]::ReadAllText($file) | ConvertFrom-Json
if (-not $config.PSObject.Properties['manifest_paths']) { 'SteamVR: list not understood, nothing changed'; exit 0 }
$kept = @($config.manifest_paths | Where-Object { $_ -ne $manifest })
if (-not $Remove) { $kept += $manifest }
$config.manifest_paths = $kept
[IO.File]::WriteAllText($file, ($config | ConvertTo-Json -Depth 6))
'SteamVR: list written, works at its next start'
