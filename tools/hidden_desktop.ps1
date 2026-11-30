# hidden_desktop.ps1: runs the command line in $env:HIDDEN_RUN_CMD (the exe first, Windows
# quoting) on a Windows desktop of its own that is never
# switched to, so no window it opens (Godot's game window, its console, a crash dialog) can show
# on the user's screen, take the focus or hold the mouse. tools/hidden_run.sh calls it for every
# check that opens a window. Rendering still runs (the GPU draws off screen; Movie Maker frames
# come out whole). The exe's output comes back on this script's stdout / stderr and its exit
# code is this script's. The command line comes in an environment variable because PowerShell
# would take Godot's own `--` and `--path` as its parameters.
if (-not $env:HIDDEN_RUN_CMD) { [Console]::Error.WriteLine("hidden_desktop: HIDDEN_RUN_CMD is empty"); exit 3 }

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class HiddenDesktop {
	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
	struct STARTUPINFO {
		public int cb; public string lpReserved; public string lpDesktop; public string lpTitle;
		public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
		public short wShowWindow, cbReserved2; public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
	}
	[StructLayout(LayoutKind.Sequential)]
	struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }

	[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
	static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode, int flags, uint access, IntPtr sa);
	[DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desk);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
	static extern bool CreateProcess(string app, StringBuilder cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags,
		IntPtr env, string dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
	[DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int which);
	[DllImport("kernel32.dll")] static extern bool SetHandleInformation(IntPtr h, uint mask, uint flags);
	[DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint ms);
	[DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out uint code);
	[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);

	const string NAME = "HarvestSonChecks";
	const uint GENERIC_ALL = 0x10000000;
	const uint CREATE_NO_WINDOW = 0x08000000;
	const int STARTF_USESTDHANDLES = 0x100, STARTF_USESHOWWINDOW = 0x1;
	const short SW_HIDE = 0;

	public static int Run(string cmdLine, string dir) {
		IntPtr desk = CreateDesktop(NAME, IntPtr.Zero, IntPtr.Zero, 0, GENERIC_ALL, IntPtr.Zero);
		if (desk == IntPtr.Zero) { Console.Error.WriteLine("hidden_desktop: CreateDesktop failed " + Marshal.GetLastWin32Error()); return 3; }
		var si = new STARTUPINFO();
		si.cb = Marshal.SizeOf(typeof(STARTUPINFO));
		si.lpDesktop = "WinSta0\\" + NAME;
		si.dwFlags = STARTF_USESTDHANDLES | STARTF_USESHOWWINDOW;
		si.wShowWindow = SW_HIDE;
		si.hStdInput = GetStdHandle(-10); si.hStdOutput = GetStdHandle(-11); si.hStdError = GetStdHandle(-12);
		foreach (var h in new[] { si.hStdInput, si.hStdOutput, si.hStdError })
			if (h != IntPtr.Zero && h != new IntPtr(-1)) SetHandleInformation(h, 1, 1);
		PROCESS_INFORMATION pi;
		if (!CreateProcess(null, new StringBuilder(cmdLine), IntPtr.Zero, IntPtr.Zero, true, CREATE_NO_WINDOW,
				IntPtr.Zero, dir, ref si, out pi)) {
			Console.Error.WriteLine("hidden_desktop: CreateProcess failed " + Marshal.GetLastWin32Error());
			CloseDesktop(desk);
			return 3;
		}
		WaitForSingleObject(pi.hProcess, 0xFFFFFFFF);
		uint code; GetExitCodeProcess(pi.hProcess, out code);
		CloseHandle(pi.hThread); CloseHandle(pi.hProcess);
		CloseDesktop(desk);
		return (int)code;
	}
}
'@

exit [HiddenDesktop]::Run($env:HIDDEN_RUN_CMD, (Get-Location).Path)
