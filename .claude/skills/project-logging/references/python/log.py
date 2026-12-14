"""Logging utility — translated from Log.cs.

Note: C# uses [CallerMemberName], [CallerFilePath], and [CallerLineNumber]
attributes which are auto-filled by the compiler at the call site.  Python
has no direct equivalent; use ``inspect.currentframe()`` inside the
implementation of ``print`` to obtain the same information at runtime.
"""

from __future__ import annotations

import enum
import inspect
import os
import sys
import threading
from datetime import datetime
from typing import TextIO, Optional

# C# `#if false` / `#else` around the timestamp format.
USE_LONG_DATE_FORMAT = False

# Stand-ins for the C# preprocessor directives; unlike #define these are read at
# call time, so they can also be flipped at runtime (log.COLOR_LEVEL_ONLY = True).
# Colorize only the level name (WARN) instead of the whole line.
COLOR_LEVEL_ONLY = False
# Enable ANSI on legacy windows consoles (conpty terminals do it already).
# Only read at import time, see the call at the bottom of this module.
ENABLE_WINDOWS_ANSI = False

_STD_OUTPUT_HANDLE = -11
_STD_ERROR_HANDLE = -12
_ENABLE_VIRTUAL_TERMINAL_PROCESSING = 0x0004


class LogLevel(enum.IntEnum):
    """Log severity levels."""
    DEBUG = 0
    INFO = 1
    WARN = 2
    ERROR = 3


class LogColor(enum.IntEnum):
    """Optional per-call color override."""
    DEFAULT = 0
    RED = 1
    GREEN = 2
    YELLOW = 3
    BLUE = 4
    MAGENTA = 5
    CYAN = 6
    ORANGE = 7
    DIM = 8


class Log:
    """Static logging utility."""

    colored: bool = True
    level_min: LogLevel = LogLevel.DEBUG
    debug_file_only: bool = True
    file_writer: Optional[TextIO] = None

    _mutex = threading.Lock()

    _COLORS = [
        "\033[34m",        # Debug - blue
        "\033[36m",        # Info  - cyan
        "\033[38;5;208m",  # Warn  - orange
        "\033[31m",        # Error - red
    ]

    _COLOR_OVERRIDES = [
        "",                # Default - keep the color of the log level
        "\033[31m",        # Red
        "\033[32m",        # Green
        "\033[33m",        # Yellow
        "\033[34m",        # Blue
        "\033[35m",        # Magenta
        "\033[36m",        # Cyan
        "\033[38;5;208m",  # Orange
        "\033[2m",         # Dim
    ]

    _LEVELS = [
        "DEBUG",
        "INFO ",
        "WARN ",
        "ERROR",
    ]

    @staticmethod
    def open_file(path: str, append: bool = True) -> None:
        """Open a log file for writing."""
        Log.close_file()
        # buffering=1 (line buffered) is the equivalent of AutoFlush = true.
        Log.file_writer = open(
            path, "a" if append else "w", buffering=1, encoding="utf-8"
        )

    @staticmethod
    def close_file() -> None:
        """Close the current log file."""
        if Log.file_writer is not None:
            try:
                Log.file_writer.close()
            finally:
                Log.file_writer = None

    # -------------------------------------------------------------------------

    @staticmethod
    def enable_windows_ansi() -> bool:
        """Turn on virtual terminal processing so ANSI codes work in cmd/PowerShell.

        If a stream isn't a console (redirected to a file or a pipe), colors are
        disabled instead of emitting escape codes.
        """
        if os.name != "nt":
            return True
        try:
            import ctypes

            kernel32 = ctypes.windll.kernel32
            kernel32.GetStdHandle.restype = ctypes.c_void_p
            kernel32.GetConsoleMode.argtypes = [
                ctypes.c_void_p,
                ctypes.POINTER(ctypes.c_uint32),
            ]
            kernel32.SetConsoleMode.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
            invalid_handle = ctypes.c_void_p(-1).value

            for std_handle in (_STD_OUTPUT_HANDLE, _STD_ERROR_HANDLE):
                handle = kernel32.GetStdHandle(std_handle)
                mode = ctypes.c_uint32()
                if (
                    not handle
                    or handle == invalid_handle
                    or not kernel32.GetConsoleMode(handle, ctypes.byref(mode))
                ):
                    Log.colored = False
                    return False
                if mode.value & _ENABLE_VIRTUAL_TERMINAL_PROCESSING:
                    continue
                if not kernel32.SetConsoleMode(
                    handle, mode.value | _ENABLE_VIRTUAL_TERMINAL_PROCESSING
                ):
                    Log.colored = False
                    return False
        except Exception:
            Log.colored = False
            return False
        return True

    # Cached for _caller_info(): this module's normalised path, plus the raw
    # co_filename spellings already proven to point at it.
    _THIS_FILE: str = os.path.normcase(os.path.abspath(__file__))
    _THIS_FILE_ALIASES: set = set()

    @staticmethod
    def _caller_info() -> tuple[str, str, int]:
        """Stand-in for [CallerMemberName]/[CallerFilePath]/[CallerLineNumber].

        Walks up the stack until it leaves this module, so it works whether
        ``print`` was called directly or via debug/info/warn/error.
        """
        # The normcase/abspath pair used to run for every stack frame of every
        # log line; both are cached now because __file__ never changes and the
        # only filename this has to recognise is this module's own.
        this_file = Log._THIS_FILE
        seen = Log._THIS_FILE_ALIASES
        frame = inspect.currentframe()
        try:
            while frame is not None:
                filename = frame.f_code.co_filename
                if filename not in seen:
                    if os.path.normcase(os.path.abspath(filename)) == this_file:
                        seen.add(filename)
                    else:
                        return frame.f_code.co_name, filename, frame.f_lineno
                frame = frame.f_back
            return "", "", 0
        finally:
            del frame

    @staticmethod
    def print(
        level: LogLevel,
        message: str,
        color: LogColor = LogColor.DEFAULT,
        fn: str = "",
        file: str = "",
        line: int = 0,
    ) -> None:
        """Print a log message at the given level."""
        if level < Log.level_min:
            return

        # Fill in whatever the caller did not supply explicitly.
        if not fn or not file or not line:
            auto_fn, auto_file, auto_line = Log._caller_info()
            fn = fn or auto_fn
            file = file or auto_file
            line = line or auto_line

        color_str = ""
        color_reset = ""
        if Log.colored:
            color_str = (
                Log._COLOR_OVERRIDES[int(color)]
                if color != LogColor.DEFAULT
                else Log._COLORS[int(level)]
            )
            color_reset = "\033[0m"

        if COLOR_LEVEL_ONLY:
            # only the level name is colored, the brackets and the rest of the
            # line stay plain
            line_color = ""
            line_reset = ""
            label_bold = "\033[1m" if Log.colored else ""
            label_color = color_str
            label_reset = color_reset
        else:
            # the whole line is colored once, no bold so that every part of it
            # (date, level, message, file location) has the exact same shade
            line_color = color_str
            line_reset = color_reset
            label_bold = ""
            label_color = ""
            label_reset = ""

        now = datetime.now()
        if USE_LONG_DATE_FORMAT:
            date_str = f"{now:%a %b} {now.day:2d} {now:%H:%M:%S %Y}"
        else:
            date_str = f"{now:%Y-%m-%d %H:%M:%S}"

        level_str = Log._LEVELS[int(level)]

        # Colored version for console, plain version for file
        console_msg = (
            f"{line_color}[{date_str}] "
            f"[{label_bold}{label_color}{level_str}{label_reset}] "
            f"{message} ({fn}@{file}:{line}){line_reset}"
        )
        file_msg = f"[{date_str}] [{level_str}] {message} ({fn}@{file}:{line})"

        console = sys.stderr if level >= LogLevel.WARN else sys.stdout

        with Log._mutex:
            if not (level == LogLevel.DEBUG and Log.debug_file_only):
                console.write(console_msg + "\n")
                console.flush()

            if Log.file_writer is not None:
                Log.file_writer.write(file_msg + "\n")
                # Line buffering handles flushing, but if not set:
                # Log.file_writer.flush()

    @staticmethod
    def debug(
        msg: str,
        color: LogColor = LogColor.DEFAULT,
        fn: str = "",
        file: str = "",
        line: int = 0,
    ) -> None:
        Log.print(LogLevel.DEBUG, msg, color, fn, file, line)

    @staticmethod
    def info(
        msg: str,
        color: LogColor = LogColor.DEFAULT,
        fn: str = "",
        file: str = "",
        line: int = 0,
    ) -> None:
        Log.print(LogLevel.INFO, msg, color, fn, file, line)

    @staticmethod
    def warn(
        msg: str,
        color: LogColor = LogColor.DEFAULT,
        fn: str = "",
        file: str = "",
        line: int = 0,
    ) -> None:
        Log.print(LogLevel.WARN, msg, color, fn, file, line)

    @staticmethod
    def error(
        msg: str,
        color: LogColor = LogColor.DEFAULT,
        fn: str = "",
        file: str = "",
        line: int = 0,
    ) -> None:
        Log.print(LogLevel.ERROR, msg, color, fn, file, line)


if ENABLE_WINDOWS_ANSI:
    Log.enable_windows_ansi()
