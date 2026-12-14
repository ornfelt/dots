//go:build !loguseold

package main

import (
	"fmt"
	"io"
	"os"
	"runtime"
	"strings"
	"sync"
	"time"
)

// Build tags:
//   go build -tags logcolorlevelonly  colorize only the level name (WARN) instead of the whole line
//   go build -tags logwinansi         enable ANSI on legacy windows consoles (conpty usually does it already)

// LogLevel represents the severity of a log message.
type LogLevel int

const (
	Debug LogLevel = iota
	Info
	Warn
	Error
)

// LogColor optionally overrides the color of a single log message.
type LogColor int

const (
	ColorDefault LogColor = iota // keep the color of the log level
	ColorRed
	ColorGreen
	ColorYellow
	ColorBlue
	ColorMagenta
	ColorCyan
	ColorOrange
	ColorDim
)

const (
	ansiBold  = "\x1b[1m"
	ansiReset = "\x1b[0m"
)

var (
	Colored       = true
	LevelMin      = Debug
	DebugFileOnly = true
)

var (
	mu         sync.Mutex
	fileWriter io.WriteCloser
)

var colors = []string{
	"\x1b[34m",       // Debug: blue
	"\x1b[36m",       // Info:  cyan
	"\x1b[38;5;208m", // Warn:  orange
	"\x1b[31m",       // Error: red
}

var colorOverrides = []string{
	"",               // ColorDefault
	"\x1b[31m",       // ColorRed
	"\x1b[32m",       // ColorGreen
	"\x1b[33m",       // ColorYellow
	"\x1b[34m",       // ColorBlue
	"\x1b[35m",       // ColorMagenta
	"\x1b[36m",       // ColorCyan
	"\x1b[38;5;208m", // ColorOrange
	"\x1b[2m",        // ColorDim
}

var levelLabels = []string{
	"DEBUG",
	"INFO ",
	"WARN ",
	"ERROR",
}

func init() {
	// no-op unless built on windows with -tags logwinansi
	if !enableWindowsANSI() {
		Colored = false
	}
}

// OpenFile enables file logging to the given path.
// If append is true, the file is opened in append mode.
func OpenFile(path string, append bool) error {
	CloseFile()
	flags := os.O_CREATE | os.O_WRONLY
	if append {
		flags |= os.O_APPEND
	} else {
		flags |= os.O_TRUNC
	}
	f, err := os.OpenFile(path, flags, 0o644)
	if err != nil {
		return err
	}
	mu.Lock()
	fileWriter = f
	mu.Unlock()
	return nil
}

// CloseFile closes the file writer if one is open.
func CloseFile() {
	mu.Lock()
	defer mu.Unlock()
	if fileWriter != nil {
		fileWriter.Close()
		fileWriter = nil
	}
}

// firstColor returns the optional color override of the exported helpers.
func firstColor(color []LogColor) LogColor {
	if len(color) > 0 {
		return color[0]
	}
	return ColorDefault
}

// print is the internal implementation; skip controls how many stack frames
// to ascend to reach the actual call site (caller of DEBUG/INFO/etc).
func print(level LogLevel, msg string, color LogColor, skip int) {
	if level < LevelMin {
		return
	}

	pc, file, line, ok := runtime.Caller(skip)
	fn := "?"
	if ok {
		full := runtime.FuncForPC(pc).Name()
		// Strip package path, keep only the function/method name.
		if idx := strings.LastIndex(full, "."); idx >= 0 {
			fn = full[idx+1:]
		} else {
			fn = full
		}
	}

	colorStr, colorReset := "", ""
	if Colored {
		colorStr = colors[int(level)]
		if color != ColorDefault && int(color) < len(colorOverrides) {
			colorStr = colorOverrides[int(color)]
		}
		colorReset = ansiReset
	}
	lineColor, lineReset, labelBold, labelColor, labelReset := logColorParts(Colored, colorStr, colorReset)

	dateStr := time.Now().Format("2006-01-02 15:04:05")
	levelStr := levelLabels[int(level)]

	consoleMsg := fmt.Sprintf("%s[%s] [%s%s%s%s] %s (%s@%s:%d)%s",
		lineColor, dateStr, labelBold, labelColor, levelStr, labelReset, msg, fn, file, line, lineReset)
	fileMsg := fmt.Sprintf("[%s] [%s] %s (%s@%s:%d)",
		dateStr, levelStr, msg, fn, file, line)

	out := os.Stdout
	if level >= Warn {
		out = os.Stderr
	}

	mu.Lock()
	defer mu.Unlock()

	if !(level == Debug && DebugFileOnly) {
		fmt.Fprintln(out, consoleMsg)
	}
	if fileWriter != nil {
		fmt.Fprintln(fileWriter, fileMsg)
	}
}

// Print logs a message at the given level, optionally with a color override.
func Print(level LogLevel, msg string, color ...LogColor) { print(level, msg, firstColor(color), 2) }

// DEBUG logs a message at Debug level.
func DEBUG(msg string, color ...LogColor) { print(Debug, msg, firstColor(color), 2) }

// INFO logs a message at Info level.
func INFO(msg string, color ...LogColor) { print(Info, msg, firstColor(color), 2) }

// WARN logs a message at Warn level.
func WARN(msg string, color ...LogColor) { print(Warn, msg, firstColor(color), 2) }

// ERROR logs a message at Error level.
func ERROR(msg string, color ...LogColor) { print(Error, msg, firstColor(color), 2) }
