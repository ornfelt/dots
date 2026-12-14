//#define LOG_COLOR_LEVEL_ONLY // uncomment to colorize only the level name (WARN) instead of the whole line
//#define LOG_ENABLE_WINDOWS_ANSI // uncomment to enable ANSI on legacy windows consoles (conpty / .NET usually do it already)

using System;
using System.IO;
using System.Runtime.CompilerServices;
#if LOG_ENABLE_WINDOWS_ANSI
using System.Runtime.InteropServices;
#endif
using System.Threading;

// Usage:
// Optionally enable file logging at startup
// Log.OpenFile("wow.log");
// Log.DEBUG("test");
// Log.INFO("wow started");
// Log.INFO("wow started", LogColor.Magenta); // optional per-call color
// Log.WARN("Disk usage high");
// Log.ERROR("Connection failed");
// // Shut down cleanly
// Log.CloseFile();

public enum LogLevel { Debug = 0, Info = 1, Warn = 2, Error = 3 }

public enum LogColor { Default = 0, Red, Green, Yellow, Blue, Magenta, Cyan, Orange, Dim }

public static class Log
{
    public static bool     Colored  = true;
    public static LogLevel LevelMin = LogLevel.Debug;
    public static bool     DebugFileOnly = true;

    // Set this to enable file logging, e.g.:
    //   Log.FileWriter = new StreamWriter("app.log", append: true) { AutoFlush = true };
    // Or use OpenFile() below.
    public static TextWriter? FileWriter = null;

    public static void OpenFile(string path, bool append = true)
    {
        CloseFile();
        FileWriter = new StreamWriter(path, append, System.Text.Encoding.UTF8) { AutoFlush = true };
    }

    public static void CloseFile()
    {
        FileWriter?.Dispose();
        FileWriter = null;
    }

    // -------------------------------------------------------------------------

#if NET9_0_OR_GREATER
    private static readonly Lock _mutex = new();
    private const string Esc = "\e";
#else
    private const string Esc = "\u001b";
    private static readonly object _mutex = new();
#endif

    private static readonly string[] Colors =
    [
        $"{Esc}[34m",       // Debug
        $"{Esc}[36m",       // Info
        $"{Esc}[38;5;208m", // Warn
        $"{Esc}[31m",       // Error
    ];

    private static readonly string[] ColorOverrides =
    [
        "",                 // Default: keep the color of the log level
        $"{Esc}[31m",       // Red
        $"{Esc}[32m",       // Green
        $"{Esc}[33m",       // Yellow
        $"{Esc}[34m",       // Blue
        $"{Esc}[35m",       // Magenta
        $"{Esc}[36m",       // Cyan
        $"{Esc}[38;5;208m", // Orange
        $"{Esc}[2m",        // Dim
    ];

    private static readonly string[] Levels =
    [
        "DEBUG",
        "INFO ",
        "WARN ",
        "ERROR",
    ];

#if LOG_ENABLE_WINDOWS_ANSI
    // Windows needs virtual terminal processing to be turned on for ANSI codes
    // to work in cmd / powershell. If a stream isn't a console (redirected to a
    // file or a pipe), colors are disabled instead of emitting escape codes.
    private const int  StdOutputHandle = -11;
    private const int  StdErrorHandle  = -12;
    private const uint EnableVirtualTerminalProcessing = 0x0004;

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr GetStdHandle(int nStdHandle);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);

    static Log() => EnableWindowsAnsi();

    public static bool EnableWindowsAnsi()
    {
        if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) return true;
        try
        {
            foreach (int std in new[] { StdOutputHandle, StdErrorHandle })
            {
                IntPtr handle = GetStdHandle(std);
                if (handle == IntPtr.Zero
                 || handle == new IntPtr(-1)
                 || !GetConsoleMode(handle, out uint mode)
                 || ((mode & EnableVirtualTerminalProcessing) == 0
                  && !SetConsoleMode(handle, mode | EnableVirtualTerminalProcessing)))
                {
                    Colored = false;
                    return false;
                }
            }
        }
        catch
        {
            Colored = false;
            return false;
        }
        return true;
    }
#endif

    public static void Print(
        LogLevel level,
        string   message,
        LogColor color = LogColor.Default,
        [CallerMemberName] string fn   = "",
        [CallerFilePath]   string file = "",
        [CallerLineNumber] int    line = 0)
    {
        if (level < LevelMin) return;

        string colorStr = Colored ? (color != LogColor.Default ? ColorOverrides[(int)color] : Colors[(int)level]) : "";
        string colorReset = Colored ? $"{Esc}[0m" : "";
#if LOG_COLOR_LEVEL_ONLY
        // only the level name is colored, the brackets and the rest of the line stay plain
        string lineColor  = "";
        string lineReset  = "";
        string labelBold  = Colored ? $"{Esc}[1m" : "";
        string labelColor = colorStr;
        string labelReset = colorReset;
#else
        // the whole line is colored once, no bold so that every part of it
        // (date, level, message, file location) has the exact same shade
        string lineColor  = colorStr;
        string lineReset  = colorReset;
        string labelBold  = "";
        string labelColor = "";
        string labelReset = "";
#endif
#if false
        string dateStr    = DateTime.Now.ToString("ddd MMM  d HH:mm:ss yyyy");
#else
        string dateStr = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss");
#endif
        string levelStr   = Levels[(int)level];

        // Colored version for console, plain version for file
        string consoleMsg = $"{lineColor}[{dateStr}] [{labelBold}{labelColor}{levelStr}{labelReset}] {message} ({fn}@{file}:{line}){lineReset}";
        string fileMsg    = $"[{dateStr}] [{levelStr}] {message} ({fn}@{file}:{line})";

        var console = level >= LogLevel.Warn ? Console.Error : Console.Out;

        lock (_mutex)
        {
            if (!(level == LogLevel.Debug && DebugFileOnly))
            {
                console.WriteLine(consoleMsg);
                console.Flush();
            }

            FileWriter?.WriteLine(fileMsg);
            // AutoFlush handles flushing, but if not set:
            //FileWriter?.Flush();
        }
    }

    public static void DEBUG(string msg,
        LogColor color = LogColor.Default,
        [CallerMemberName] string fn   = "",
        [CallerFilePath]   string file = "",
        [CallerLineNumber] int    line = 0)
        => Print(LogLevel.Debug, msg, color, fn, file, line);

    public static void INFO(string msg,
        LogColor color = LogColor.Default,
        [CallerMemberName] string fn   = "",
        [CallerFilePath]   string file = "",
        [CallerLineNumber] int    line = 0)
        => Print(LogLevel.Info, msg, color, fn, file, line);

    public static void WARN(string msg,
        LogColor color = LogColor.Default,
        [CallerMemberName] string fn   = "",
        [CallerFilePath]   string file = "",
        [CallerLineNumber] int    line = 0)
        => Print(LogLevel.Warn, msg, color, fn, file, line);

    public static void ERROR(string msg,
        LogColor color = LogColor.Default,
        [CallerMemberName] string fn   = "",
        [CallerFilePath]   string file = "",
        [CallerLineNumber] int    line = 0)
        => Print(LogLevel.Error, msg, color, fn, file, line);
}
