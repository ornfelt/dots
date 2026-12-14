// Mirrors wc_clean_new_cs/Log.cs
// The C# type sits in the global namespace; Log.cs is a root file, so it lands in
// package wow_data_reader here.
package wow_data_reader;

import com.sun.jna.Library;
import com.sun.jna.Native;
import com.sun.jna.Pointer;
import com.sun.jna.ptr.IntByReference;

import java.io.BufferedWriter;
import java.io.IOException;
import java.io.PrintWriter;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.Locale;

// C#: //#define LOG_COLOR_LEVEL_ONLY // uncomment to colorize only the level name (WARN) instead of the whole line
// C#: //#define LOG_ENABLE_WINDOWS_ANSI // uncomment to enable ANSI on legacy windows consoles (conpty / .NET usually do it already)
// Both are commented out in the C#, so BuildFlags.LOG_COLOR_LEVEL_ONLY and
// BuildFlags.LOG_ENABLE_WINDOWS_ANSI are false.

// Usage:
// Optionally enable file logging at startup
// Log.openFile("wow.log");
// Log.DEBUG("test");
// Log.INFO("wow started");
// Log.INFO("wow started", LogColor.Magenta); // optional per-call color
// Log.WARN("Disk usage high");
// Log.ERROR("Connection failed");
// // Shut down cleanly
// Log.closeFile();
public final class Log
{
    private Log() { }

    public static boolean  colored  = true;
    public static LogLevel levelMin = LogLevel.Debug;
    public static boolean  debugFileOnly = true;

    // Set this to enable file logging, e.g.:
    //   Log.fileWriter = new PrintWriter(Files.newBufferedWriter(Path.of("app.log")), true);
    // Or use openFile() below.
    public static PrintWriter fileWriter = null;

    public static void openFile(String path)
    {
        openFile(path, true);
    }

    public static void openFile(String path, boolean append)
    {
        closeFile();
        try
        {
            // C#: new StreamWriter(path, append, Encoding.UTF8) { AutoFlush = true }
            BufferedWriter w = Files.newBufferedWriter(
                Path.of(path),
                StandardCharsets.UTF_8,
                StandardOpenOption.CREATE,
                StandardOpenOption.WRITE,
                append ? StandardOpenOption.APPEND : StandardOpenOption.TRUNCATE_EXISTING);
            fileWriter = new PrintWriter(w, true);
        }
        catch (IOException e)
        {
            throw new UncheckedIOException(e);
        }
    }

    public static void closeFile()
    {
        if (fileWriter != null)
        {
            fileWriter.close();
            fileWriter = null;
        }
    }

    // -------------------------------------------------------------------------

    // C#: #if NET9_0_OR_GREATER the mutex is a System.Threading.Lock and Esc is "\e",
    // otherwise a plain object and the same escape spelled out. Java has neither Lock nor
    // a \e escape, and both C# branches produce the same character, so one declaration covers both.
    private static final Object MUTEX = new Object();
    private static final String ESC = Character.toString(0x1B);

    private static final String[] COLORS =
    {
        ESC + "[34m",       // Debug
        ESC + "[36m",       // Info
        ESC + "[38;5;208m", // Warn
        ESC + "[31m",       // Error
    };

    private static final String[] COLOR_OVERRIDES =
    {
        "",                 // Default: keep the color of the log level
        ESC + "[31m",       // Red
        ESC + "[32m",       // Green
        ESC + "[33m",       // Yellow
        ESC + "[34m",       // Blue
        ESC + "[35m",       // Magenta
        ESC + "[36m",       // Cyan
        ESC + "[38;5;208m", // Orange
        ESC + "[2m",        // Dim
    };

    private static final String[] LEVELS =
    {
        "DEBUG",
        "INFO ",
        "WARN ",
        "ERROR",
    };

    // C#: #if LOG_ENABLE_WINDOWS_ANSI - see BuildFlags.LOG_ENABLE_WINDOWS_ANSI.
    // Windows needs virtual terminal processing to be turned on for ANSI codes
    // to work in cmd / powershell. If a stream isn't a console (redirected to a
    // file or a pipe), colors are disabled instead of emitting escape codes.
    private static final int  STD_OUTPUT_HANDLE = -11;
    private static final int  STD_ERROR_HANDLE  = -12;
    private static final int  ENABLE_VIRTUAL_TERMINAL_PROCESSING = 0x0004;

    /**
     * The three kernel32 entry points the C# declares with {@code [DllImport("kernel32.dll")]}.
     * Loaded lazily so a non-Windows build never touches it.
     */
    private interface Kernel32Library extends Library
    {
        Pointer GetStdHandle(int nStdHandle);
        boolean GetConsoleMode(Pointer hConsoleHandle, IntByReference lpMode);
        boolean SetConsoleMode(Pointer hConsoleHandle, int dwMode);
    }

    static
    {
        // C#: static Log() => EnableWindowsAnsi();  (inside #if LOG_ENABLE_WINDOWS_ANSI)
        if (BuildFlags.LOG_ENABLE_WINDOWS_ANSI) enableWindowsAnsi();
    }

    public static boolean enableWindowsAnsi()
    {
        if (BuildFlags.LINUX) return true;
        try
        {
            Kernel32Library kernel32 = Native.load("kernel32", Kernel32Library.class);
            for (int std : new int[] { STD_OUTPUT_HANDLE, STD_ERROR_HANDLE })
            {
                Pointer handle = kernel32.GetStdHandle(std);
                IntByReference mode = new IntByReference();
                if (handle == null
                 || Pointer.nativeValue(handle) == 0
                 || Pointer.nativeValue(handle) == -1L
                 || !kernel32.GetConsoleMode(handle, mode)
                 || ((mode.getValue() & ENABLE_VIRTUAL_TERMINAL_PROCESSING) == 0
                  && !kernel32.SetConsoleMode(handle, mode.getValue() | ENABLE_VIRTUAL_TERMINAL_PROCESSING)))
                {
                    colored = false;
                    return false;
                }
            }
        }
        catch (Throwable t)
        {
            colored = false;
            return false;
        }
        return true;
    }

    private static final DateTimeFormatter CTIME_FORMAT =
        DateTimeFormatter.ofPattern("EEE MMM  d HH:mm:ss yyyy", Locale.ROOT);
    private static final DateTimeFormatter ISO_FORMAT =
        DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss", Locale.ROOT);

    public static void print(
        LogLevel level,
        String   message,
        LogColor color,
        String   fn,
        String   file,
        int      line)
    {
        if (level.value() < levelMin.value()) return;

        String colorStr = colored ? (color != LogColor.Default ? COLOR_OVERRIDES[color.value()] : COLORS[level.value()]) : "";
        String colorReset = colored ? ESC + "[0m" : "";

        String lineColor;
        String lineReset;
        String labelBold;
        String labelColor;
        String labelReset;
        if (BuildFlags.LOG_COLOR_LEVEL_ONLY)
        {
            // only the level name is colored, the brackets and the rest of the line stay plain
            lineColor  = "";
            lineReset  = "";
            labelBold  = colored ? ESC + "[1m" : "";
            labelColor = colorStr;
            labelReset = colorReset;
        }
        else
        {
            // the whole line is colored once, no bold so that every part of it
            // (date, level, message, file location) has the exact same shade
            lineColor  = colorStr;
            lineReset  = colorReset;
            labelBold  = "";
            labelColor = "";
            labelReset = "";
        }

        String dateStr;
        if (BuildFlags.LOG_CTIME_DATE_FORMAT)
            dateStr = LocalDateTime.now().format(CTIME_FORMAT);
        else
            dateStr = LocalDateTime.now().format(ISO_FORMAT);

        String levelStr = LEVELS[level.value()];

        // Colored version for console, plain version for file
        String consoleMsg = lineColor + "[" + dateStr + "] [" + labelBold + labelColor + levelStr + labelReset
                          + "] " + message + " (" + fn + "@" + file + ":" + line + ")" + lineReset;
        String fileMsg    = "[" + dateStr + "] [" + levelStr + "] " + message
                          + " (" + fn + "@" + file + ":" + line + ")";

        java.io.PrintStream console = level.value() >= LogLevel.Warn.value() ? System.err : System.out;

        synchronized (MUTEX)
        {
            if (!(level == LogLevel.Debug && debugFileOnly))
            {
                console.println(consoleMsg);
                console.flush();
            }

            if (fileWriter != null) fileWriter.println(fileMsg);
            // The PrintWriter is built with autoFlush, but if it were not:
            //if (fileWriter != null) fileWriter.flush();
        }
    }

    /**
     * C# fills fn/file/line from {@code [CallerMemberName]} / {@code [CallerFilePath]} /
     * {@code [CallerLineNumber]}, which the compiler bakes into every call site. Java has no
     * equivalent, so the caller frame is walked at runtime instead. The one visible difference
     * is {@code file}: C# records the full source path, Java only the source file name.
     */
    private static void printFromCaller(LogLevel level, String msg, LogColor color)
    {
        StackWalker.StackFrame frame = StackWalker.getInstance().walk(
            s -> s.filter(f -> !f.getClassName().equals(Log.class.getName())).findFirst().orElse(null));

        String fn   = frame != null ? frame.getMethodName() : "";
        String file = frame != null && frame.getFileName() != null ? frame.getFileName() : "";
        int    line = frame != null ? frame.getLineNumber() : 0;

        print(level, msg, color, fn, file, line);
    }

    public static void DEBUG(String msg) { printFromCaller(LogLevel.Debug, msg, LogColor.Default); }

    public static void DEBUG(String msg, LogColor color) { printFromCaller(LogLevel.Debug, msg, color); }

    public static void INFO(String msg) { printFromCaller(LogLevel.Info, msg, LogColor.Default); }

    public static void INFO(String msg, LogColor color) { printFromCaller(LogLevel.Info, msg, color); }

    public static void WARN(String msg) { printFromCaller(LogLevel.Warn, msg, LogColor.Default); }

    public static void WARN(String msg, LogColor color) { printFromCaller(LogLevel.Warn, msg, color); }

    public static void ERROR(String msg) { printFromCaller(LogLevel.Error, msg, LogColor.Default); }

    public static void ERROR(String msg, LogColor color) { printFromCaller(LogLevel.Error, msg, color); }
}
