#ifndef LOG_H
#define LOG_H

#include <stdbool.h>
#include <stdarg.h>

// MSVC doesn't support __attribute__
// Fix with compatibility macro
#ifdef _MSC_VER
#define __attribute__(x)
#endif

// Uncomment to colorize only the level label ([INFO ]) instead of the whole line
//#define LOG_COLOR_LEVEL_ONLY

// Uncomment to enable ANSI escape sequences on windows consoles (legacy conhost / cmd)
// Not needed under conpty (windows terminal, wezterm, ...) which enables them already
// Also disables colors when a stream isn't a console (redirected to a file or a pipe)
//#define LOG_ENABLE_WINDOWS_ANSI

#ifndef LOG_NO_FILE
# define LOG_PRINT(level, ...) log_print(__FILE__, __LINE__, __func__, level, __VA_ARGS__)
# define LOG_PRINTV(level, ...) log_printv(__FILE__, __LINE__, __func__, level, __VA_ARGS__)
# define LOG_PRINTC(level, color, ...) log_print_color(__FILE__, __LINE__, __func__, level, color, __VA_ARGS__)
# define LOG_PRINTCV(level, color, ...) log_printv_color(__FILE__, __LINE__, __func__, level, color, __VA_ARGS__)
#else
# define LOG_PRINT(level, ...) log_print(level, __VA_ARGS__)
# define LOG_PRINTV(level, ...) log_printv(level, __VA_ARGS__)
# define LOG_PRINTC(level, color, ...) log_print_color(level, color, __VA_ARGS__)
# define LOG_PRINTCV(level, color, ...) log_printv_color(level, color, __VA_ARGS__)
#endif
#ifndef LOG_LEVEL_MIN
# define LOG_LEVEL_MIN 4
#endif
#if !defined(NDEBUG) && LOG_LEVEL_MIN >= 1
# define LOG_DEBUG(...) LOG_PRINT(LOG_LEVEL_DEBUG, __VA_ARGS__)
# define LOG_DEBUGV(...) LOG_PRINTV(LOG_LEVEL_DEBUG, __VA_ARGS__)
# define LOG_DEBUGC(color, ...) LOG_PRINTC(LOG_LEVEL_DEBUG, color, __VA_ARGS__)
# define LOG_DEBUGCV(color, ...) LOG_PRINTCV(LOG_LEVEL_DEBUG, color, __VA_ARGS__)
#else
# define LOG_DEBUG(...) do {} while (0)
# define LOG_DEBUGV(...) do {} while (0)
# define LOG_DEBUGC(color, ...) do {} while (0)
# define LOG_DEBUGCV(color, ...) do {} while (0)
#endif
#if LOG_LEVEL_MIN >= 2
# define LOG_INFO(...) LOG_PRINT(LOG_LEVEL_INFO, __VA_ARGS__)
# define LOG_INFOV(...) LOG_PRINTV(LOG_LEVEL_INFO, __VA_ARGS__)
# define LOG_INFOC(color, ...) LOG_PRINTC(LOG_LEVEL_INFO, color, __VA_ARGS__)
# define LOG_INFOCV(color, ...) LOG_PRINTCV(LOG_LEVEL_INFO, color, __VA_ARGS__)
#else
# define LOG_INFO(...) do {} while (0)
# define LOG_INFOV(...) do {} while (0)
# define LOG_INFOC(color, ...) do {} while (0)
# define LOG_INFOCV(color, ...) do {} while (0)
#endif
#if LOG_LEVEL_MIN >= 3
# define LOG_WARN(...) LOG_PRINT(LOG_LEVEL_WARN, __VA_ARGS__)
# define LOG_WARNV(...) LOG_PRINTV(LOG_LEVEL_WARN, __VA_ARGS__)
# define LOG_WARNC(color, ...) LOG_PRINTC(LOG_LEVEL_WARN, color, __VA_ARGS__)
# define LOG_WARNCV(color, ...) LOG_PRINTCV(LOG_LEVEL_WARN, color, __VA_ARGS__)
#else
# define LOG_WARN(...) do {} while (0)
# define LOG_WARNV(...) do {} while (0)
# define LOG_WARNC(color, ...) do {} while (0)
# define LOG_WARNCV(color, ...) do {} while (0)
#endif
#if LOG_LEVEL_MIN >= 4
# define LOG_ERROR(...) LOG_PRINT(LOG_LEVEL_ERROR, __VA_ARGS__)
# define LOG_ERRORV(...) LOG_PRINTV(LOG_LEVEL_ERROR, __VA_ARGS__)
# define LOG_ERRORC(color, ...) LOG_PRINTC(LOG_LEVEL_ERROR, color, __VA_ARGS__)
# define LOG_ERRORCV(color, ...) LOG_PRINTCV(LOG_LEVEL_ERROR, color, __VA_ARGS__)
#else
# define LOG_ERROR(...) do {} while (0)
# define LOG_ERRORV(...) do {} while (0)
# define LOG_ERRORC(color, ...) do {} while (0)
# define LOG_ERRORCV(color, ...) do {} while (0)
#endif
enum log_level
{
	LOG_LEVEL_DEBUG,
	LOG_LEVEL_INFO,
	LOG_LEVEL_WARN,
	LOG_LEVEL_ERROR,
};
enum log_color
{
	LOG_COLOR_DEFAULT, /* keep the default color of the log level */
	LOG_COLOR_RED,
	LOG_COLOR_GREEN,
	LOG_COLOR_YELLOW,
	LOG_COLOR_BLUE,
	LOG_COLOR_MAGENTA,
	LOG_COLOR_CYAN,
	LOG_COLOR_ORANGE,
	LOG_COLOR_DIM,
};
#ifndef LOG_NO_FILE
void log_print(const char *file, int line, const char *fn, enum log_level level, const char *fmt, ...) __attribute__((format(printf, 5, 6)));
void log_printv(const char *file, int line, const char *fn, enum log_level level, const char *fmt, va_list ap);
void log_print_color(const char *file, int line, const char *fn, enum log_level level, enum log_color color, const char *fmt, ...) __attribute__((format(printf, 6, 7)));
void log_printv_color(const char *file, int line, const char *fn, enum log_level level, enum log_color color, const char *fmt, va_list ap);
#else
void log_print(enum log_level level, const char *fmt, ...) __attribute__((format(printf, 2, 3)));
void log_printv(enum log_level level, const char *fmt, va_list ap);
void log_print_color(enum log_level level, enum log_color color, const char *fmt, ...) __attribute__((format(printf, 3, 4)));
void log_printv_color(enum log_level level, enum log_color color, const char *fmt, va_list ap);
#endif
extern bool g_log_colored;
extern bool g_log_debug_file_only;
#endif
