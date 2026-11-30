using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Enumeration;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

// Usage:
// dotnet run -c Release --f net9.0 

class Program
{
    // ANSI colors (\x1b = ESC; C# doesn't support octal \033)
    const string C_OK    = "\x1b[32m";   // green
    const string C_ERR   = "\x1b[31m";   // red
    const string C_WARN  = "\x1b[33m";   // darkyellow-ish
    const string C_INFO  = "\x1b[36m";   // cyan
    const string C_RESET = "\x1b[0m";

    // Hard-coded dirs to compare
    //static readonly string dir1 = "/media2/my_files/my_docs";
    //static readonly string dir2 = "/media/my_files/my_docs";

    //static readonly string dir1 = "/home/jonas/Downloads/yt/test/dir1";
    //static readonly string dir2 = "/home/jonas/Downloads/yt/test/dir2";

    //static readonly string dir1 = "/media2/Movies";
    //static readonly string dir2 = "/media/Movies";

    //static readonly string dir1 = "/media2/2025/mpq";
    //static readonly string dir2 = "/media/2025/mpq";

    //static readonly string dir1 = "/media2/my_files";
    //static readonly string dir2 = "/media/my_files";

    //static readonly string dir1 = "/media2/2024";
    //static readonly string dir2 = "/media/2024";

    //static readonly string dir1 = "/media2/2025";
    //static readonly string dir2 = "/media/2025";

    static readonly string dir1 = "/media2";
    static readonly string dir2 = "/media";

    // Log file
    static readonly string targetLog = "diff_check_cs.log";

    // Toggle for ignoring paths
    static readonly bool IGNORE_PATH_FILTERS = true; // set to false to disable all ignoring

    // Paths that cause "starts with" skip
    static readonly string[] IGNORE_PREFIXES = new[]
    {
        "$RECYCLE.BIN/",
        "2024/wow/",
        ".Trash-1000/",
        "System Volume Information/",
        "2tb/",
        "4tb/",
    };

    // Paths that cause "contains" skip
    static readonly string[] IGNORE_CONTAINS = new[]
    {
        "node_modules/",
        "llama2.c/.git",
        "llama3.2.c/.git",
        "torchless/.git",
        "llama2.c/build",
        "llama3.2.c/build",
        "torchless/build",
        "__pycache__/",
        ".git/",
        "build/",
    };

    // Paths that cause "equals" skip
    static readonly string[] IGNORE_EQUALS = new[]
    {
        //"Movies",
        //"recordings",
        "Magician Launcher.app",
        "Magician Launcher.exe",
        "RootCA.crt",
        "Program.puml",
        "SamsungPortableSSD_Setup_Mac_1.0.pkg",
        "SamsungPortableSSD_Setup_Win_1.0.exe",
        "Samsung Portable SSD SW for Android.txt",
    };

    // Whitelisted paths: these are expected differences and will be printed in a
    // non-bad color (cyan) instead of red.  Matches exact path or anything under it.
    static readonly string[] WHITELIST_PATHS = new[]
    {
        "Install Western Digital Software for Mac.dmg",
        "Install Western Digital Software for Windows.exe",
        "Movies/Series/Anime/Boku No Hero Academia - My Hero Academia",
        "Movies/Series/Anime/Kimetsu no Yaiba - Demon Slayer",
        "Movies/Series/Anime/made_in_abyss",
        "Movies/Series/Anime/Naruto",
        "Movies/Series/Anime/Re Zero - kara Hajimeru Isekai Seikatsu - Starting Life in Another World",
        "Movies/Series/Anime/Shingeki no Kyojin - Attack on Titan",
        "Movies/Series/Anime/Vinland Saga",
        "my_files/my_docs/ai/models/llama3.2.c/data",
        "my_files/my_docs/ai/models/llama3.2.c/out/cs",
        "my_files/my_docs/ai/models/llama3.2.c/pcre.h",
        "my_files/my_docs/ai/models/llama3.2.c/run.exe",
        "my_files/my_docs/ai/models/llama3.2.c/run.obj",
        "my_files/my_docs/ai/models/llama3.2.c/win.obj",
        "my_files/my_docs/ai/models/llama3.2.c/out/Llama3.2-3B.bin",
        "my_files/my_docs/ai/models/llama3.2.c/out/Llama3.2-3B-Instruct.bin",
        "my_files/my_docs/ai/models/torchless",
        "p",
        "p2",
    };

    static void Main()
    {
        var scriptStart = Stopwatch.StartNew();

        using var logWriter = new StreamWriter(targetLog, append: false, encoding: Encoding.UTF8);

        void Log(string msg = "", string color = "")
        {
            if (!string.IsNullOrEmpty(color))
            {
                Console.WriteLine($"{color}{msg}{C_RESET}");
                logWriter.WriteLine($"{color}{msg}{C_RESET}");
            }
            else
            {
                Console.WriteLine(msg);
                logWriter.WriteLine(msg);
            }
            logWriter.Flush();
        }

        Log($"Comparison started at {DateTime.Now:yyyy-MM-dd HH:mm:ss}", C_INFO);
        Log($"Comparing {dir1} <-> {dir2}", C_INFO);

        foreach (var d in new[] { dir1, dir2 })
        {
            if (!Directory.Exists(d))
            {
                Log($"Directory not found: {d}", C_ERR);
                Environment.Exit(1);
            }
        }

        // Listing / "find" phase - both dirs at once (they are usually on
        // different drives)
        var findSw = Stopwatch.StartNew();
        var task1 = Task.Run(() => CollectPaths(dir1));
        var task2 = Task.Run(() => CollectPaths(dir2));
        var (set1, unreadable1) = task1.Result;
        var (set2, unreadable2) = task2.Result;
        findSw.Stop();

        foreach (var (d, unreadable) in new[] { (dir1, unreadable1), (dir2, unreadable2) })
        {
            if (unreadable > 0)
                Log($"Some entries under {d} could not be read (unreadable dirs are listed without their contents)", C_WARN);
        }

        int findElapsedMs = (int)findSw.Elapsed.TotalMilliseconds;
        Log();
        Log($"Listing phase (walk) took {FormatMs(findElapsedMs)}", C_INFO);
        Log();

        // Compute diffs (ordinal order, like the py/bash versions)
        var missingIn2 = set1.Where(p => !set2.Contains(p)).OrderBy(p => p, StringComparer.Ordinal).ToList();
        var missingIn1 = set2.Where(p => !set1.Contains(p)).OrderBy(p => p, StringComparer.Ordinal).ToList();

        // Counters for summary
        int countUnexpected = 0;
        int countWhitelisted = 0;

        if (missingIn2.Count == 0 && missingIn1.Count == 0)
        {
            Log("[ok] Both directories contain the same files and directories.", C_OK);
        }
        else
        {
            if (missingIn2.Count > 0)
            {
                Log($"Entries in {dir1} missing in {dir2}:", C_WARN);
                foreach (var p in CompressPaths(missingIn2))
                {
                    if (IsWhitelisted(p))
                    {
                        Log($"  {p}  (whitelisted)", C_INFO);
                        countWhitelisted++;
                    }
                    else
                    {
                        Log($"  {p}", C_ERR);
                        countUnexpected++;
                    }
                }
            }

            if (missingIn1.Count > 0)
            {
                Log($"Entries in {dir2} missing in {dir1}:", C_WARN);
                foreach (var p in CompressPaths(missingIn1))
                {
                    if (IsWhitelisted(p))
                    {
                        Log($"  {p}  (whitelisted)", C_INFO);
                        countWhitelisted++;
                    }
                    else
                    {
                        Log($"  {p}", C_ERR);
                        countUnexpected++;
                    }
                }
            }
        }

        // Print difference summary
        Log();
        if (countUnexpected == 0 && countWhitelisted == 0)
        {
            Log("[ok] No differences found.", C_OK);
        }
        else if (countUnexpected == 0)
        {
            Log($"[ok] All differences are whitelisted ({countWhitelisted} whitelisted).", C_OK);
        }
        else
        {
            Log($"[!!] {countUnexpected} unexpected difference(s) found ({countWhitelisted} whitelisted).", C_ERR);
        }

        // Total runtime
        scriptStart.Stop();
        int totalElapsedMs = (int)scriptStart.Elapsed.TotalMilliseconds;
        Log();
        Log($"Total runtime: {FormatMs(totalElapsedMs)}", C_INFO);
    }

    static bool ShouldSkipPath(string path)
    {
        if (!IGNORE_PATH_FILTERS)
            return false;

        // starts with prefixes
        // If prefix ends with "/", also skip the directory name itself (without "/")
        foreach (var p in IGNORE_PREFIXES)
        {
            if (p.EndsWith('/'))
            {
                // path == p without its trailing "/" (no allocation, this runs per entry)
                if (path.Length == p.Length - 1 &&
                    p.StartsWith(path, StringComparison.Ordinal))
                    return true;
                if (path.StartsWith(p, StringComparison.Ordinal))
                    return true;
            }
            else
            {
                if (path.StartsWith(p, StringComparison.Ordinal))
                    return true;
            }
        }

        // contains substrings
        foreach (var p in IGNORE_CONTAINS)
        {
            if (path.IndexOf(p, StringComparison.Ordinal) >= 0)
                return true;
        }

        // equals specific names (and anything under them)
        foreach (var p in IGNORE_EQUALS)
        {
            if (IsSameOrUnder(path, p))
                return true;
        }

        return false;
    }

    // path == p, or path starts with p + "/" (without building p + "/")
    static bool IsSameOrUnder(string path, string p)
    {
        if (!path.StartsWith(p, StringComparison.Ordinal))
            return false;
        return path.Length == p.Length || path[p.Length] == '/';
    }

    static bool IsWhitelisted(string path)
    {
        foreach (var w in WHITELIST_PATHS)
        {
            if (string.Equals(path, w, StringComparison.Ordinal) ||
                path.StartsWith(w + "/", StringComparison.Ordinal))
                return true;
        }
        return false;
    }

    // One pass per dir: every entry (hidden ones too) with whether it is a
    // real dir to descend into. Symlinked dirs are listed but not followed,
    // like find and os.walk, and unreadable dirs are listed without contents.
    static readonly EnumerationOptions ListOptions = new()
    {
        RecurseSubdirectories = false,
        IgnoreInaccessible = false, // counted as unreadable in CollectPaths
        AttributesToSkip = 0,
        ReturnSpecialDirectories = false,
    };

    // Returns the paths and the number of dirs that could not be read
    static (HashSet<string> Paths, int Unreadable) CollectPaths(string baseDir)
    {
        var paths = new HashSet<string>(StringComparer.Ordinal);
        int unreadable = 0;

        // (full dir path, its relative path + "/", or "" for baseDir)
        var dirsToProcess = new Stack<(string Full, string RelPrefix)>();
        dirsToProcess.Push((baseDir, string.Empty));

        while (dirsToProcess.Count > 0)
        {
            var (current, relPrefix) = dirsToProcess.Pop();

            List<(string Name, bool Descend)> entries;
            try
            {
                entries = new FileSystemEnumerable<(string, bool)>(
                    current,
                    (ref FileSystemEntry e) => (e.FileName.ToString(),
                        e.IsDirectory && (e.Attributes & FileAttributes.ReparsePoint) == 0),
                    ListOptions).ToList();
            }
            catch
            {
                unreadable++;
                continue;
            }

            foreach (var (name, descend) in entries)
            {
                string relPath = relPrefix + name;

                if (ShouldSkipPath(relPath))
                {
                    // don't push into stack -> pruning
                    continue;
                }

                paths.Add(relPath);
                if (descend)
                {
                    dirsToProcess.Push((Path.Join(current, name), relPath + "/"));
                }
            }
        }

        return (paths, unreadable);
    }

    static List<string> CompressPaths(List<string> paths)
    {
        // Mimic the awk/top-level only logic: skip a path when one of its
        // parent dirs was already added (looked up in a set, so linear)
        var result = new List<string>();
        var kept = new HashSet<string>(StringComparer.Ordinal);

        foreach (var p in paths.OrderBy(p => p, StringComparer.Ordinal))
        {
            bool skip = false;
            for (int idx = p.IndexOf('/'); idx != -1; idx = p.IndexOf('/', idx + 1))
            {
                if (kept.Contains(p[..idx]))
                {
                    skip = true;
                    break;
                }
            }
            if (!skip)
            {
                result.Add(p);
                kept.Add(p);
            }
        }

        return result;
    }

    static string FormatMs(int ms)
    {
        int sec = ms / 1000;
        int rem = ms % 1000;
        return $"{sec}.{rem:000} seconds ({ms} ms)";
    }
}
