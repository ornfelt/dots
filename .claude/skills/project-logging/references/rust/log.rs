// Mirrors wc_clean_new_cs/Log.cs
//
// C# preprocessor symbols become cargo features:
//   LOG_COLOR_LEVEL_ONLY    -> feature "log_color_level_only"
//     colorize only the level name (WARN) instead of the whole line
//   LOG_ENABLE_WINDOWS_ANSI -> feature "log_enable_windows_ansi"
//     enable ANSI on legacy windows consoles (conpty / .NET usually do it already)
//
// Usage:
// Optionally enable file logging at startup
// log::open_file("wow.log", true);
// log_debug!("test");
// log_info!("wow started");
// log_info!(color: LogColor::Magenta, "wow started"); // optional per-call color
// log_warn!("Disk usage high");
// log_error!("Connection failed");
// // Shut down cleanly
// log::close_file();

use std::fs::{File, OpenOptions};
use std::io::Write;
use std::sync::Mutex;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
#[repr(i32)]
pub enum LogLevel {
    Debug = 0,
    Info = 1,
    Warn = 2,
    Error = 3,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(i32)]
pub enum LogColor {
    Default = 0,
    Red,
    Green,
    Yellow,
    Blue,
    Magenta,
    Cyan,
    Orange,
    Dim,
}

// C# exposes these as mutable statics on the static class Log; Rust needs
// interior mutability, so they live behind the same module-level mutex that
// guards the console/file writes.
pub static COLORED: Mutex<bool> = Mutex::new(true);
pub static LEVEL_MIN: Mutex<LogLevel> = Mutex::new(LogLevel::Debug);
pub static DEBUG_FILE_ONLY: Mutex<bool> = Mutex::new(true);

/// Mirrors `Log.FileWriter`. Set through `open_file` / `close_file`.
pub static FILE_WRITER: Mutex<Option<File>> = Mutex::new(None);

/// Mirrors `Log._mutex`.
static MUTEX: Mutex<()> = Mutex::new(());

const ESC: &str = "\u{1b}";

const COLORS: [&str; 4] = [
    "\u{1b}[34m",       // Debug
    "\u{1b}[36m",       // Info
    "\u{1b}[38;5;208m", // Warn
    "\u{1b}[31m",       // Error
];

const COLOR_OVERRIDES: [&str; 9] = [
    "",                 // Default: keep the color of the log level
    "\u{1b}[31m",       // Red
    "\u{1b}[32m",       // Green
    "\u{1b}[33m",       // Yellow
    "\u{1b}[34m",       // Blue
    "\u{1b}[35m",       // Magenta
    "\u{1b}[36m",       // Cyan
    "\u{1b}[38;5;208m", // Orange
    "\u{1b}[2m",        // Dim
];

const LEVELS: [&str; 4] = ["DEBUG", "INFO ", "WARN ", "ERROR"];

pub fn open_file(path: &str, append: bool) {
    close_file();
    // C# `new StreamWriter(path, append, Encoding.UTF8) { AutoFlush = true }`.
    // Rust `File` is unbuffered, so it already behaves like AutoFlush = true,
    // and `write!` on it emits UTF-8.
    let result = OpenOptions::new()
        .write(true)
        .create(true)
        .append(append)
        .truncate(!append)
        .open(path);
    match result {
        Ok(file) => *FILE_WRITER.lock().unwrap() = Some(file),
        // C# lets the StreamWriter constructor throw and no caller catches it,
        // so the process dies either way.
        Err(e) => panic!("Log.OpenFile: failed to open '{path}': {e}"),
    }
}

pub fn close_file() {
    // C# `FileWriter?.Dispose(); FileWriter = null;` - dropping the `File`
    // closes the handle.
    *FILE_WRITER.lock().unwrap() = None;
}

#[cfg(feature = "log_enable_windows_ansi")]
mod windows_ansi {
    // Windows needs virtual terminal processing to be turned on for ANSI codes
    // to work in cmd / powershell. If a stream isn't a console (redirected to a
    // file or a pipe), colors are disabled instead of emitting escape codes.
    pub const STD_OUTPUT_HANDLE: i32 = -11;
    pub const STD_ERROR_HANDLE: i32 = -12;
    pub const ENABLE_VIRTUAL_TERMINAL_PROCESSING: u32 = 0x0004;

    // C# `[DllImport("kernel32.dll", SetLastError = true)]`. The declarations
    // are further gated on Windows so the non-Windows build does not try to
    // link kernel32; C# guards the same calls with the runtime
    // `RuntimeInformation.IsOSPlatform(OSPlatform.Windows)` check instead.
    #[cfg(target_os = "windows")]
    #[link(name = "kernel32")]
    unsafe extern "system" {
        pub fn GetStdHandle(nStdHandle: i32) -> *mut std::ffi::c_void;
        /// Windows `BOOL` is a 32-bit int; zero means failure.
        pub fn GetConsoleMode(hConsoleHandle: *mut std::ffi::c_void, lpMode: *mut u32) -> i32;
        pub fn SetConsoleMode(hConsoleHandle: *mut std::ffi::c_void, dwMode: u32) -> i32;
    }
}

/// Mirrors the C# static constructor `static Log() => EnableWindowsAnsi();`.
/// Rust has no static initializer, so `print` runs it once on first use.
#[cfg(feature = "log_enable_windows_ansi")]
static ANSI_INIT: std::sync::Once = std::sync::Once::new();

/// Mirrors `Log.EnableWindowsAnsi`.
#[cfg(feature = "log_enable_windows_ansi")]
pub fn enable_windows_ansi() -> bool {
    // C: if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) return true;
    #[cfg(not(target_os = "windows"))]
    let result = true;
    #[cfg(target_os = "windows")]
    let result = {
        use windows_ansi::*;

        // C# wraps the loop in `try { } catch { Colored = false; return false; }`;
        // the raw kernel32 calls below cannot throw, so there is no catch arm.
        for std_handle in [STD_OUTPUT_HANDLE, STD_ERROR_HANDLE] {
            let handle = unsafe { GetStdHandle(std_handle) };
            let mut mode: u32 = 0;
            if handle.is_null()
                || handle == (-1isize) as *mut std::ffi::c_void
                || unsafe { GetConsoleMode(handle, &mut mode) } == 0
                || ((mode & ENABLE_VIRTUAL_TERMINAL_PROCESSING) == 0
                    && unsafe {
                        SetConsoleMode(handle, mode | ENABLE_VIRTUAL_TERMINAL_PROCESSING)
                    } == 0)
            {
                *COLORED.lock().unwrap() = false;
                return false;
            }
        }
        true
    };
    result
}

/// Mirrors `Log.Print`. The C# `[CallerMemberName]` / `[CallerFilePath]` /
/// `[CallerLineNumber]` arguments are filled in by the log_* macros below.
pub fn print(level: LogLevel, message: &str, color: LogColor, fn_name: &str, file: &str, line: u32) {
    // C# runs `static Log()` before the first member access; the Once below is
    // the closest Rust equivalent.
    #[cfg(feature = "log_enable_windows_ansi")]
    ANSI_INIT.call_once(|| {
        enable_windows_ansi();
    });

    if level < *LEVEL_MIN.lock().unwrap() {
        return;
    }

    // C# reads the `Colored` / `DebugFileOnly` statics directly; here each one
    // is behind its own mutex, so the values are copied out up front.
    let colored = *COLORED.lock().unwrap();
    let debug_file_only = *DEBUG_FILE_ONLY.lock().unwrap();

    let colorStr: &str = if colored {
        if color != LogColor::Default {
            COLOR_OVERRIDES[color as usize]
        } else {
            COLORS[level as usize]
        }
    } else {
        ""
    };
    // `"\u{1b}[0m"` is `$"{Esc}[0m"`, spelled out like COLORS / COLOR_OVERRIDES above.
    let colorReset: &str = if colored { "\u{1b}[0m" } else { "" };

    // #if LOG_COLOR_LEVEL_ONLY
    // only the level name is colored, the brackets and the rest of the line stay plain
    #[cfg(feature = "log_color_level_only")]
    let (lineColor, lineReset, labelBold, labelColor, labelReset) = (
        "",
        "",
        if colored { "\u{1b}[1m" } else { "" },
        colorStr,
        colorReset,
    );
    // #else
    // the whole line is colored once, no bold so that every part of it
    // (date, level, message, file location) has the exact same shade
    #[cfg(not(feature = "log_color_level_only"))]
    let (lineColor, lineReset, labelBold, labelColor, labelReset) =
        (colorStr, colorReset, "", "", "");
    // #endif

    // C# also carries a `#if false` branch formatting the date as
    // "ddd MMM  d HH:mm:ss yyyy"; it has no preprocessor symbol behind it and is
    // dead in every C# build, so only the live branch is translated.
    let dateStr = now_local_string();
    let levelStr = LEVELS[level as usize];

    // Colored version for console, plain version for file
    let consoleMsg = format!(
        "{lineColor}[{dateStr}] [{labelBold}{labelColor}{levelStr}{labelReset}] {message} ({fn_name}@{file}:{line}){lineReset}"
    );
    let fileMsg = format!("[{dateStr}] [{levelStr}] {message} ({fn_name}@{file}:{line})");

    // C# `var console = level >= LogLevel.Warn ? Console.Error : Console.Out;`
    let mut console: Box<dyn Write> = if level >= LogLevel::Warn {
        Box::new(std::io::stderr())
    } else {
        Box::new(std::io::stdout())
    };

    let _guard = MUTEX.lock().unwrap();

    if !(level == LogLevel::Debug && debug_file_only) {
        let _ = writeln!(console, "{consoleMsg}");
        let _ = console.flush();
    }

    if let Some(file_writer) = FILE_WRITER.lock().unwrap().as_mut() {
        let _ = writeln!(file_writer, "{fileMsg}");
        // AutoFlush handles flushing in C#; `File` is unbuffered here.
    }
}

/// C# `DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")`.
///
/// `std` has no calendar or local-time support, so the local wall clock is read
/// through the platform's own call - `GetLocalTime` on Windows, `localtime_r`
/// elsewhere - rather than pulling in a date crate.
fn now_local_string() -> String {
    #[cfg(target_os = "windows")]
    let result = {
        // C `SYSTEMTIME`, only declared here because Log.cs is the only user.
        #[repr(C)]
        #[derive(Default)]
        struct SYSTEMTIME {
            wYear: u16,
            wMonth: u16,
            wDayOfWeek: u16,
            wDay: u16,
            wHour: u16,
            wMinute: u16,
            wSecond: u16,
            wMilliseconds: u16,
        }

        #[link(name = "kernel32")]
        unsafe extern "system" {
            fn GetLocalTime(lpSystemTime: *mut SYSTEMTIME);
        }

        let mut st = SYSTEMTIME::default();
        unsafe { GetLocalTime(&mut st) };
        format!(
            "{:04}-{:02}-{:02} {:02}:{:02}:{:02}",
            st.wYear, st.wMonth, st.wDay, st.wHour, st.wMinute, st.wSecond
        )
    };
    #[cfg(not(target_os = "windows"))]
    let result = {
        use std::os::raw::{c_char, c_int, c_long};
        use std::time::{SystemTime, UNIX_EPOCH};

        // glibc / BSD `struct tm`, including the two trailing members those
        // libcs add - localtime_r writes the whole struct, so the layout has to
        // match. `time_t` is 64-bit on the platforms this port targets.
        #[repr(C)]
        struct tm {
            tm_sec: c_int,
            tm_min: c_int,
            tm_hour: c_int,
            tm_mday: c_int,
            tm_mon: c_int,
            tm_year: c_int,
            tm_wday: c_int,
            tm_yday: c_int,
            tm_isdst: c_int,
            tm_gmtoff: c_long,
            tm_zone: *const c_char,
        }

        impl Default for tm {
            fn default() -> Self {
                unsafe { std::mem::zeroed() }
            }
        }

        unsafe extern "C" {
            fn localtime_r(timep: *const i64, result: *mut tm) -> *mut tm;
        }

        let secs = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map(|d| d.as_secs() as i64)
            .unwrap_or(0);
        let mut out = tm::default();
        if unsafe { localtime_r(&secs, &mut out) }.is_null() {
            return String::new();
        }
        format!(
            "{:04}-{:02}-{:02} {:02}:{:02}:{:02}",
            out.tm_year + 1900,
            out.tm_mon + 1,
            out.tm_mday,
            out.tm_hour,
            out.tm_min,
            out.tm_sec
        )
    };
    result
}

/// Expands to the enclosing function name, standing in for C# `[CallerMemberName]`.
#[macro_export]
macro_rules! __log_fn_name {
    () => {{
        fn f() {}
        fn type_name_of<T>(_: T) -> &'static str {
            ::std::any::type_name::<T>()
        }
        let name = type_name_of(f);
        let name = &name[..name.len() - 3]; // strip the trailing "::f"
        match name.rfind("::") {
            Some(i) => &name[i + 2..],
            None => name,
        }
    }};
}

/// Mirrors `Log.DEBUG`.
#[macro_export]
macro_rules! log_debug {
    (color: $color:expr, $($arg:tt)*) => {
        $crate::log::print($crate::log::LogLevel::Debug, &format!($($arg)*), $color,
                           $crate::__log_fn_name!(), file!(), line!())
    };
    ($($arg:tt)*) => {
        $crate::log::print($crate::log::LogLevel::Debug, &format!($($arg)*),
                           $crate::log::LogColor::Default,
                           $crate::__log_fn_name!(), file!(), line!())
    };
}

/// Mirrors `Log.INFO`.
#[macro_export]
macro_rules! log_info {
    (color: $color:expr, $($arg:tt)*) => {
        $crate::log::print($crate::log::LogLevel::Info, &format!($($arg)*), $color,
                           $crate::__log_fn_name!(), file!(), line!())
    };
    ($($arg:tt)*) => {
        $crate::log::print($crate::log::LogLevel::Info, &format!($($arg)*),
                           $crate::log::LogColor::Default,
                           $crate::__log_fn_name!(), file!(), line!())
    };
}

/// Mirrors `Log.WARN`.
#[macro_export]
macro_rules! log_warn {
    (color: $color:expr, $($arg:tt)*) => {
        $crate::log::print($crate::log::LogLevel::Warn, &format!($($arg)*), $color,
                           $crate::__log_fn_name!(), file!(), line!())
    };
    ($($arg:tt)*) => {
        $crate::log::print($crate::log::LogLevel::Warn, &format!($($arg)*),
                           $crate::log::LogColor::Default,
                           $crate::__log_fn_name!(), file!(), line!())
    };
}

/// Mirrors `Log.ERROR`.
#[macro_export]
macro_rules! log_error {
    (color: $color:expr, $($arg:tt)*) => {
        $crate::log::print($crate::log::LogLevel::Error, &format!($($arg)*), $color,
                           $crate::__log_fn_name!(), file!(), line!())
    };
    ($($arg:tt)*) => {
        $crate::log::print($crate::log::LogLevel::Error, &format!($($arg)*),
                           $crate::log::LogColor::Default,
                           $crate::__log_fn_name!(), file!(), line!())
    };
}
