//go:build !loguseold && !logcolorlevelonly

package main

// logColorParts colors the whole line with a single color, no bold anywhere, so
// that every part of it (date, level, message, file location) has the same shade.
// Build with -tags logcolorlevelonly to color only the level name instead.
func logColorParts(colored bool, color, reset string) (lineColor, lineReset, labelBold, labelColor, labelReset string) {
	if !colored {
		return "", "", "", "", ""
	}
	return color, reset, "", "", ""
}
