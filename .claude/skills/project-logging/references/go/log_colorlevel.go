//go:build !loguseold && logcolorlevelonly

package main

// logColorParts colors only the level name; the brackets and the rest of the
// line stay plain.
func logColorParts(colored bool, color, reset string) (lineColor, lineReset, labelBold, labelColor, labelReset string) {
	if !colored {
		return "", "", "", "", ""
	}
	return "", "", ansiBold, color, reset
}
