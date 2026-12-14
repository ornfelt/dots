//go:build !loguseold && logwinansi

// The _windows suffix in the file name already constrains this file to
// GOOS=windows, so the build tag only has to carry the opt-in.
package main

import (
	"syscall"
	"unsafe"
)

// Windows needs virtual terminal processing to be turned on for ANSI codes to
// work in cmd / powershell. If a stream isn't a console (redirected to a file
// or a pipe), colors are disabled instead of emitting escape codes.
const (
	stdOutputHandle = -11
	stdErrorHandle  = -12

	enableVirtualTerminalProcessing = 0x0004
)

var (
	kernel32           = syscall.NewLazyDLL("kernel32.dll")
	procGetStdHandle   = kernel32.NewProc("GetStdHandle")
	procGetConsoleMode = kernel32.NewProc("GetConsoleMode")
	procSetConsoleMode = kernel32.NewProc("SetConsoleMode")
)

func enableWindowsANSI() bool {
	for _, std := range []int{stdOutputHandle, stdErrorHandle} {
		handle, _, _ := procGetStdHandle.Call(uintptr(std))
		if handle == 0 || handle == ^uintptr(0) {
			return false
		}
		var mode uint32
		if ret, _, _ := procGetConsoleMode.Call(handle, uintptr(unsafe.Pointer(&mode))); ret == 0 {
			return false
		}
		if mode&enableVirtualTerminalProcessing != 0 {
			continue
		}
		if ret, _, _ := procSetConsoleMode.Call(handle, uintptr(mode|enableVirtualTerminalProcessing)); ret == 0 {
			return false
		}
	}
	return true
}
