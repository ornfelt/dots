//go:build !loguseold && (!windows || !logwinansi)

package main

// enableWindowsANSI is a no-op: either this isn't windows, or the logwinansi
// build tag wasn't set (conpty terminals like wezterm / windows terminal have
// ANSI enabled already).
func enableWindowsANSI() bool { return true }
