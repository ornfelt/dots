#include "log.h"
#include <pthread.h>
#include <stdarg.h>
/* XXX: wayyyy faster stdio */
#undef __USE_MINGW_ANSI_STDIO
#define __USE_MINGW_ANSI_STDIO 0
#include <stdio.h>
#include <time.h>
#if defined(_WIN32) && defined(LOG_ENABLE_WINDOWS_ANSI)
# include <windows.h>
# ifndef ENABLE_VIRTUAL_TERMINAL_PROCESSING
#  define ENABLE_VIRTUAL_TERMINAL_PROCESSING 0x0004
# endif
#endif

/* ANSI colors */
#define LOG_ANSI_RED     "\033[31m"
#define LOG_ANSI_GREEN   "\033[32m"
#define LOG_ANSI_YELLOW  "\033[33m"
#define LOG_ANSI_BLUE    "\033[34m"
#define LOG_ANSI_MAGENTA "\033[35m"
#define LOG_ANSI_CYAN    "\033[36m"
#define LOG_ANSI_ORANGE  "\033[38;5;208m"
#define LOG_ANSI_DIM     "\033[2m"
#define LOG_ANSI_BOLD    "\033[1m"
#define LOG_ANSI_RESET   "\033[0m"

bool g_log_colored = true;
bool g_log_debug_file_only = true;

#if defined(_WIN32) && defined(LOG_ENABLE_WINDOWS_ANSI)
/* turn on virtual terminal processing so ANSI codes work in cmd / powershell
 * if a stream isn't a console (redirected to a file or a pipe), disable colors
 */
static void log_enable_windows_ansi(void)
{
	static const DWORD std_handles[] =
	{
		STD_OUTPUT_HANDLE,
		STD_ERROR_HANDLE,
	};
	for (size_t i = 0; i < sizeof(std_handles) / sizeof(*std_handles); ++i)
	{
		HANDLE handle = GetStdHandle(std_handles[i]);
		DWORD mode;
		if (handle == NULL
		 || handle == INVALID_HANDLE_VALUE
		 || !GetConsoleMode(handle, &mode)
		 || !SetConsoleMode(handle, mode | ENABLE_VIRTUAL_TERMINAL_PROCESSING))
		{
			g_log_colored = false;
			return;
		}
	}
}
static pthread_once_t g_log_ansi_once = PTHREAD_ONCE_INIT;
#endif

#ifndef DEBUG_NO_FILE
void log_print(const char *file, int line, const char *fn, enum log_level level, const char *fmt, ...)
#else
void log_print(enum log_level level, const char *fmt, ...)
#endif
{
	va_list ap;
	va_start(ap, fmt);
#ifndef DEBUG_NO_FILE
	log_printv(file, line, fn, level, fmt, ap);
#else
	log_printv(level, fmt, ap);
#endif
	va_end(ap);
}
#ifndef DEBUG_NO_FILE
void log_print_color(const char *file, int line, const char *fn, enum log_level level, enum log_color color, const char *fmt, ...)
#else
void log_print_color(enum log_level level, enum log_color color, const char *fmt, ...)
#endif
{
	va_list ap;
	va_start(ap, fmt);
#ifndef DEBUG_NO_FILE
	log_printv_color(file, line, fn, level, color, fmt, ap);
#else
	log_printv_color(level, color, fmt, ap);
#endif
	va_end(ap);
}
#ifndef DEBUG_NO_FILE
void log_printv(const char *file, int line, const char *fn, enum log_level level, const char *fmt, va_list ap)
#else
void log_printv(enum log_level level, const char *fmt, va_list ap)
#endif
{
#ifndef DEBUG_NO_FILE
	log_printv_color(file, line, fn, level, LOG_COLOR_DEFAULT, fmt, ap);
#else
	log_printv_color(level, LOG_COLOR_DEFAULT, fmt, ap);
#endif
}
#ifndef DEBUG_NO_FILE
void log_printv_color(const char *file, int line, const char *fn, enum log_level level, enum log_color color, const char *fmt, va_list ap)
#else
void log_printv_color(enum log_level level, enum log_color color, const char *fmt, va_list ap)
#endif
{
	static pthread_mutex_t mutex = PTHREAD_MUTEX_INITIALIZER;
	char buffer[4096];
#if defined(_WIN32) && defined(LOG_ENABLE_WINDOWS_ANSI)
	pthread_once(&g_log_ansi_once, log_enable_windows_ansi);
#endif
	vsnprintf(buffer, sizeof(buffer), fmt, ap);
	static const char *colors[] =
	{
		LOG_ANSI_BLUE,
		LOG_ANSI_CYAN,
		LOG_ANSI_ORANGE,
		LOG_ANSI_RED,
	};
	static const char *color_overrides[] =
	{
		"", /* LOG_COLOR_DEFAULT */
		LOG_ANSI_RED,
		LOG_ANSI_GREEN,
		LOG_ANSI_YELLOW,
		LOG_ANSI_BLUE,
		LOG_ANSI_MAGENTA,
		LOG_ANSI_CYAN,
		LOG_ANSI_ORANGE,
		LOG_ANSI_DIM,
	};
	static const char *levels[] =
	{
		"DEBUG",
		"INFO ",
		"WARN ",
		"ERROR",
	};
	FILE *files[] =
	{
		stdout,
		stdout,
		stderr,
		stderr,
	};
	const char *level_color = colors[level];
	if (color != LOG_COLOR_DEFAULT && (size_t)color < sizeof(color_overrides) / sizeof(*color_overrides))
		level_color = color_overrides[color];
	const char *color_str = g_log_colored ? level_color : "";
	const char *color_reset = g_log_colored ? LOG_ANSI_RESET : "";
#ifdef LOG_COLOR_LEVEL_ONLY
	/* only the level name is colored, the brackets and the rest of the line stay plain */
	const char *line_color = "";
	const char *line_reset = "";
	const char *label_bold = g_log_colored ? LOG_ANSI_BOLD : "";
	const char *label_color = color_str;
	const char *label_reset = color_reset;
#else
	/* the whole line is colored once, no bold / dim anywhere so that every
	 * part of it (date, level, message, file location) has the same shade
	 */
	const char *line_color = color_str;
	const char *line_reset = color_reset;
	const char *label_bold = "";
	const char *label_color = "";
	const char *label_reset = "";
#endif
	char date_buf[256];
	struct tm tm;
	time_t t = time(NULL);
#ifdef _WIN32
	localtime_s(&tm, &t);
#else
	localtime_r(&t, &tm);
#endif
	strftime(date_buf, sizeof(date_buf), "%c", &tm);
	pthread_mutex_lock(&mutex);
	if (!(level == LOG_LEVEL_DEBUG && g_log_debug_file_only)) {
#ifndef DEBUG_NO_FILE
		fprintf(files[level], "%s[%s] [%s%s%s%s] %s (%s@%s:%d)%s\n", line_color, date_buf, label_bold, label_color, levels[level], label_reset, buffer, fn, file, line, line_reset);
#else
		fprintf(files[level], "%s[%s] [%s%s%s%s] %s%s\n", line_color, date_buf, label_bold, label_color, levels[level], label_reset, buffer, line_reset);
#endif
		fflush(files[level]);
	}
	pthread_mutex_unlock(&mutex);
}
