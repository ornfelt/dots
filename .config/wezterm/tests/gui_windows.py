"""gui.sh for Windows: this config in a real window, with the probes of gui.lua, which also press keys. The
windows are on a window station of their own, which has its own desktops and its own clipboard, so nothing
shows up on the screen, takes the focus or touches what the user copied. (Nothing is drawn there either, so
there are no screenshots.) Scratch home; everything a test starts is in a job, which ends with it. Takes
less than a minute.

Usage examples:
  python gui_windows.py                          every build present, both parts
  python gui_windows.py -b wecterm -o C:/tmp/x   one build, keep the results and logs in this dir
  python gui_windows.py -p sessions              one part: keys or sessions
  python gui_windows.py -c C:/x/wezterm          the config in another dir (its own tests)
  python gui_windows.py -n                       print the commands instead of running them
"""
import argparse
import concurrent.futures
import ctypes
import ctypes.wintypes as wt
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

RESET, RED, GREEN, YELLOW = "\033[0m", "\033[31m", "\033[32m", "\033[33m"
HERE = Path(__file__).resolve().parent
PARTS = ("keys", "sessions")
BUILD_NAMES = ("installed", "fork", "wecterm")
WAIT_SECONDS = 60
WINDOW_SECONDS = 15  # until the window is there
KEY_SECONDS = 5  # until the window has taken a key
MIN_WINDOW_SIZE = 200  # pixels: smaller ones are helpers, not the terminal
USER = "tester"  # in the prompt of the test's shell
INSIDE = "--inside"  # how the script starts itself on the private window station
WINDOW = "window_is_there"
REQUEST, DONE = "keys.txt", "keys_done.txt"  # gui.lua asks for a key: "<number> ctrl+a", and waits for the number
# Expected in the log: no notifications there, and another wezterm that starts beside this one tries the
# layout's dead keys, which Windows keeps for all programs (see forget_dead_key)
NOT_HERE = re.compile(r"toast|notification|unexpected dead key expansion", re.I)

# A stand-in for the background worker: one answer, dated ahead so it counts for the whole test
WORKER = """import json, os, time
state = {
    'updated': time.time() + 15,
    'nvim': {'enabled': True, 'servers': 5, 'stale_servers': 2, 'out_of_date': True},
    'keyboard': {'enabled': True, 'keychron': True, 'ahk': 0},
    'claude_usage': {'enabled': True, 'five_hour': {'percent': 6}, 'seven_day': {'percent': 92}, 'attention': 1},
}
with open(os.path.expanduser('~/.wezterm/bg-status.json'), 'w') as handle:
    json.dump(state, handle)
"""


def paint(color, text):
    print(f"{color}{text}{RESET}", flush=True)


def builds():
    code_root = Path(os.environ.get("code_root_dir") or Path.home())
    wecterm = code_root / "dev/c/WecTerm/build-rel/bin"
    release = wecterm / "Release/wecterm-gui.exe"
    return {
        "installed": Path(os.environ["ProgramFiles"]) / "WezTerm/wezterm-gui.exe",
        "fork": code_root / "dev/rs/wezterm/target/release/wezterm-gui.exe",
        "wecterm": release if release.exists() else wecterm / "wecterm-gui.exe",
    }


# ---- Windows ----

user32 = ctypes.WinDLL("user32", use_last_error=True)
kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
HANDLE = ctypes.c_void_p
for function, result, arguments in (
    (user32.CreateWindowStationW, HANDLE, [wt.LPCWSTR, wt.DWORD, wt.DWORD, HANDLE]),
    (user32.CreateDesktopW, HANDLE, [wt.LPCWSTR, HANDLE, HANDLE, wt.DWORD, wt.DWORD, HANDLE]),
    (user32.GetProcessWindowStation, HANDLE, []),
    (user32.SetProcessWindowStation, wt.BOOL, [HANDLE]),
    (user32.GetUserObjectInformationW, wt.BOOL, [HANDLE, ctypes.c_int, HANDLE, wt.DWORD, HANDLE]),
    (user32.SendMessageTimeoutW, HANDLE, [HANDLE, wt.UINT, HANDLE, HANDLE, wt.UINT, wt.UINT, HANDLE]),
    (user32.GetWindowThreadProcessId, wt.DWORD, [HANDLE, HANDLE]),
    (user32.GetWindowRect, wt.BOOL, [HANDLE, HANDLE]),
    (user32.IsZoomed, wt.BOOL, [HANDLE]),
    (kernel32.CreateJobObjectW, HANDLE, [HANDLE, wt.LPCWSTR]),
    (kernel32.SetInformationJobObject, wt.BOOL, [HANDLE, ctypes.c_int, HANDLE, wt.DWORD]),
    (kernel32.AssignProcessToJobObject, wt.BOOL, [HANDLE, HANDLE]),
    (kernel32.GetCurrentProcess, HANDLE, []),
    (kernel32.CreateMutexW, HANDLE, [HANDLE, wt.BOOL, wt.LPCWSTR]),
    (kernel32.ReleaseMutex, wt.BOOL, [HANDLE]),
    (kernel32.WaitForSingleObject, wt.DWORD, [HANDLE, wt.DWORD]),
    (kernel32.GetExitCodeProcess, wt.BOOL, [HANDLE, HANDLE]),
    (kernel32.CloseHandle, wt.BOOL, [HANDLE]),
):
    function.restype, function.argtypes = result, arguments
ALL_ACCESS_STATION, ALL_ACCESS_DESKTOP, UOI_NAME = 0x37F, 0x1FF, 2


class StartupInfo(ctypes.Structure):
    _fields_ = (
        [("cb", wt.DWORD), ("reserved", wt.LPWSTR), ("desktop", wt.LPWSTR), ("title", wt.LPWSTR)]
        + [(name, wt.DWORD) for name in ("x", "y", "w", "h", "cols", "rows", "fill", "flags")]
        + [("show", wt.WORD), ("size2", wt.WORD), ("reserved2", HANDLE)]
        + [(name, HANDLE) for name in ("stdin", "stdout", "stderr")]
    )


class ProcessInfo(ctypes.Structure):
    _fields_ = [("process", HANDLE), ("thread", HANDLE), ("pid", wt.DWORD), ("tid", wt.DWORD)]


station_lock = threading.Lock()  # the window station is the whole process's, not a thread's


def make_desktop(name):
    """Makes a desktop on the private window station; returns what a process is started on it with."""
    with station_lock:
        old = user32.GetProcessWindowStation()
        station = user32.CreateWindowStationW(None, 0, ALL_ACCESS_STATION, None)
        if not station:
            raise ctypes.WinError(ctypes.get_last_error())
        station_name = ctypes.create_unicode_buffer(256)
        user32.GetUserObjectInformationW(station, UOI_NAME, station_name, 512, None)
        user32.SetProcessWindowStation(station)
        desktop = user32.CreateDesktopW(name, None, None, 0, ALL_ACCESS_DESKTOP, None)
        error = ctypes.get_last_error()
        user32.SetProcessWindowStation(old)
        if not desktop:
            raise ctypes.WinError(error)
        return f"{station_name.value}\\{name}"


def run_on_station(arguments, desktop_name, seconds):
    """Runs a program on a desktop of the private window station, waits for it, returns its exit code."""
    startup, process = StartupInfo(), ProcessInfo()
    startup.cb, startup.desktop = ctypes.sizeof(startup), make_desktop(desktop_name)
    command = ctypes.create_unicode_buffer(subprocess.list2cmdline([str(a) for a in arguments]))
    no_window = 0x08000000
    if not kernel32.CreateProcessW(None, command, None, None, False, no_window, None, None,
                                   ctypes.byref(startup), ctypes.byref(process)):
        raise ctypes.WinError(ctypes.get_last_error())
    kernel32.WaitForSingleObject(process.process, int(seconds * 1000))
    code = wt.DWORD()
    kernel32.GetExitCodeProcess(process.process, ctypes.byref(code))
    kernel32.CloseHandle(process.process)
    kernel32.CloseHandle(process.thread)
    return code.value


def end_with_children():
    """Puts this process in a job that ends whatever it started, and their children, when it ends."""
    job = kernel32.CreateJobObjectW(None, None)
    limits = (ctypes.c_byte * 144)()  # JOBOBJECT_EXTENDED_LIMIT_INFORMATION
    ctypes.c_uint32.from_buffer(limits, 16).value = 0x2000  # KILL_ON_JOB_CLOSE
    extended_limits = 9
    kernel32.SetInformationJobObject(job, extended_limits, limits, len(limits))
    if not kernel32.AssignProcessToJobObject(job, kernel32.GetCurrentProcess()):
        raise ctypes.WinError(ctypes.get_last_error())


def window_of(pid):
    """The window of a process that has a size, None before it is there. None is visible on this station."""
    found = []

    @ctypes.WINFUNCTYPE(wt.BOOL, HANDLE, HANDLE)
    def look(window, _):
        owner = wt.DWORD()
        user32.GetWindowThreadProcessId(window, ctypes.byref(owner))
        rect = wt.RECT()
        user32.GetWindowRect(window, ctypes.byref(rect))
        if owner.value == pid and rect.right - rect.left >= MIN_WINDOW_SIZE and rect.bottom - rect.top >= MIN_WINDOW_SIZE:
            found.append(window)
        return True

    user32.EnumWindows(look, None)
    return found[0] if found else None


VK_SHIFT, VK_CONTROL, VK_MENU, VK_SPACE = 0x10, 0x11, 0x12, 0x20
MODIFIERS = {"shift": (VK_SHIFT, 0xA0), "ctrl": (VK_CONTROL, 0xA2), "alt": (VK_MENU, 0xA4)}  # and the left one
NAMED_KEYS = {"Return": 0x0D, "Tab": 0x09, "Escape": 0x1B, "period": 0xBE}
WM_KEYDOWN, WM_KEYUP, WM_SYSKEYDOWN, WM_SYSKEYUP = 0x100, 0x101, 0x104, 0x105


KEY_MUTEX = "wezconf_test_key"  # held while a key is pressed: the runs are processes of their own


def forget_dead_key():
    """A wezterm tries the layout's dead keys at its first key, and Windows keeps a pending one for all
    programs: the next CTRL+a, the leader, would be CTRL+ã. A space uses it up."""
    state, text = (ctypes.c_ubyte * 256)(), ctypes.create_unicode_buffer(8)
    for _ in range(3):
        if user32.ToUnicode(VK_SPACE, 0x39, state, text, 8, 0) == 1 and text.value[0] == " ":
            return


def press(window, key):
    """Presses "ctrl+shift+v" in a window: it reads the modifiers from its thread's key state, which this
    thread shares while attached. Input events would need the desktop on the screen."""
    *names, last = key.split("+")
    code = NAMED_KEYS.get(last) or ord(last.upper())
    state = (ctypes.c_ubyte * 256)()
    for name in names:
        for virtual_key in MODIFIERS[name]:
            state[virtual_key] = 0x80
    alt = "alt" in names
    system = alt and "ctrl" not in names
    scan = user32.MapVirtualKeyW(code, 0)
    down = 1 | scan << 16 | (1 << 29 if alt else 0)
    target = user32.GetWindowThreadProcessId(window, None)
    own = kernel32.GetCurrentThreadId()
    mutex = kernel32.CreateMutexW(None, False, KEY_MUTEX)
    kernel32.WaitForSingleObject(mutex, KEY_SECONDS * 1000)
    user32.AttachThreadInput(own, target, True)
    try:
        forget_dead_key()
        messages = ((WM_SYSKEYDOWN if system else WM_KEYDOWN, down),
                    (WM_SYSKEYUP if system else WM_KEYUP, down | 0xC0000000))
        for message, bits in messages:
            user32.SetKeyboardState(state)
            abort_if_hung = 2
            user32.SendMessageTimeoutW(window, message, code, bits, abort_if_hung, KEY_SECONDS * 1000, None)
        user32.SetKeyboardState((ctypes.c_ubyte * 256)())
    finally:
        user32.AttachThreadInput(own, target, False)
        kernel32.ReleaseMutex(mutex)
        kernel32.CloseHandle(mutex)


# ---- the part that runs on the private window station ----

def inside(spec):
    """Starts wezterm, presses the keys gui.lua asks for until its probes are through."""
    end_with_children()
    home, results = Path(spec["home"]), Path(spec["results"])
    request, done = home / REQUEST, home / DONE
    with open(home / "log", "wb") as log:
        gui = subprocess.Popen(spec["command"], env=spec["env"], cwd=home, stdout=log, stderr=log)
    window, answered, started = None, "", time.time()
    while time.time() < started + (WAIT_SECONDS if window else WINDOW_SECONDS) and gui.poll() is None:
        if results.exists() and results.read_text("utf-8").rstrip().endswith("done"):
            break
        if not window:
            window = window_of(gui.pid)
            if window:
                (home / WINDOW).touch()
        time.sleep(0.01)
        text = request.read_text("utf-8").strip() if request.exists() else ""
        if window and text and text != answered and " " in text:
            number, key = text.split(" ", 1)
            press(window, key)
            done.write_text(number)
            answered = text
    if not window:
        (home / "log").open("a").write("gui_windows.py: found no window\n")
    else:
        (home / "maximized").write_text(str(int(bool(user32.IsZoomed(window)))))
    os._exit(0)  # the job takes wezterm and all it started with it


# ---- the part the user starts ----

def make_run(program, config, name, part, work):
    """The home dir, the command and the environment of one run."""
    home = work / name
    for folder in (".wezterm/claude-status", "notes/scripts/bg", "roaming", "local"):
        (home / folder).mkdir(parents=True)
    subprocess.run(["git", "init", "-q", "-b", "main", str(home)], check=True)  # the panes' dir: a branch with changes
    (home / "notes/scripts/bg/wez_bg_tasks.py").write_text(WORKER)
    results = home / "results"
    # What gui.lua answers itself: wezterm puts the user's variables of the registry over its environment
    answers = {"HOME": home, "USERPROFILE": home, "my_notes_path": home / "notes", "USERNAME": USER,
               "WEZ_NVIM_SERVERS": 1, "WEZ_BG_TASKS": 1, "NVIM_USE_FORK": 0}
    env = {key: value for key, value in os.environ.items()
           if not re.match(r"WEZ|NVIM|XDG_|CLAUDE|TMUX|SSH_AUTH_SOCK", key, re.I)}
    env.update({key: str(value) for key, value in answers.items()})
    env.update(APPDATA=str(home / "roaming"), LOCALAPPDATA=str(home / "local"),
               PATH=str(Path(sys.executable).parent) + os.pathsep + os.environ["PATH"],  # the worker's pythonw
               WEZCONF_TEST_OUT=str(results), WEZCONF_TEST_PART=part,
               WEZCONF_TEST_ENV="\n".join(f"{key}={value}".replace("\\", "/") for key, value in answers.items()))
    command = [str(program), "--config-file", (config / "tests/gui.lua").as_posix(), "start", "--always-new-process"]
    return {"name": name, "home": str(home), "results": str(results), "command": command, "env": env}


def run(spec, out):
    """Runs one build and part; returns its lines, (color, text) each, and whether all went well."""
    home, name = Path(spec["home"]), spec["name"]
    spec_file = home / "spec.json"
    spec_file.write_text(json.dumps(spec))
    code = run_on_station([sys.executable, "-I", __file__, INSIDE, spec_file], f"wezconf_{os.getpid()}_{name}", WAIT_SECONDS + 15)
    log = (home / "log").read_text("utf-8", "replace") if (home / "log").exists() else ""
    if out:
        out.mkdir(parents=True, exist_ok=True)
        for source, target in (("log", f"{name}.log"), ("results", f"{name}.txt")):
            if (home / source).exists():
                shutil.copy(home / source, out / target)
    results = Path(spec["results"]).read_text("utf-8").splitlines() if Path(spec["results"]).exists() else []
    if "done" not in results or not (home / "maximized").exists():
        why = "\n".join(log.splitlines()[-20:]) or f"wezterm was not started (exit code {code:#x})"
        return [(RED, f"{name}: the probes didn't finish"), (RESET, why)], False
    lines = [(RED, f"{name}: {line}") for line in results if line.startswith("FAIL")]
    if (home / "maximized").read_text() != "1":
        lines.append((RED, f"{name}: FAIL the first window is not maximized"))
    errors = [line for line in log.splitlines() if "ERROR" in line and not NOT_HERE.search(line)]
    if errors:
        lines.append((RED, f"{name}: errors in the log\n" + "\n".join(errors[:10])))
    passed = sum(line.startswith("ok ") for line in results)
    return lines + [(GREEN, f"{name}: {passed} probes passed")], not lines


def main():
    if sys.argv[1:2] == [INSIDE]:
        inside(json.loads(Path(sys.argv[2]).read_text()))
    if sys.platform != "win32":
        sys.exit("For Windows; Linux has gui.sh")
    os.system("")  # ANSI colors in the Windows console
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("config", nargs="?", type=Path, help="the config's dir")
    parser.add_argument("-c", "--config-dir", type=Path, help="the same, named")
    parser.add_argument("-b", "--build", type=str.lower, choices=BUILD_NAMES)
    parser.add_argument("-p", "--part", type=str.lower, choices=PARTS)
    parser.add_argument("-o", "--out", type=Path, help="keep the results and logs here")
    parser.add_argument("-n", "--show-cmd", action="store_true", help="print the commands, run nothing")
    args = parser.parse_args()
    config = (args.config_dir or args.config or HERE.parent).resolve()
    work = Path(tempfile.mkdtemp(prefix="wezconf_gui_")).resolve()
    ok = True
    try:
        runs = {part: [] for part in PARTS}
        for build, program in builds().items():
            if args.build in (None, build):
                if not program.exists():
                    paint(YELLOW, f"{build}: not built ({program})")
                    continue
                for part in PARTS:
                    if args.part in (None, part):
                        runs[part].append(make_run(program, config, f"{build}-{part}", part, work))
        if args.show_cmd:
            for spec in runs["keys"] + runs["sessions"]:
                print(f"$env:WEZCONF_TEST_PART='{spec['env']['WEZCONF_TEST_PART']}'; "
                      f"$env:WEZCONF_TEST_OUT='{spec['results']}'; & {subprocess.list2cmdline(spec['command'])}")
            return 0
        # The station has one clipboard, which only the keys part uses: those run one after the other,
        # beside the others, once the windows of those are there
        with concurrent.futures.ThreadPoolExecutor() as pool:
            others = [pool.submit(run, spec, args.out) for spec in runs["sessions"]]
            deadline = time.time() + WINDOW_SECONDS
            while time.time() < deadline and not all(Path(s["home"], WINDOW).exists() for s in runs["sessions"]):
                time.sleep(0.05)
            keys = pool.submit(lambda: [run(spec, args.out) for spec in runs["keys"]])
            for lines, good in keys.result() + [other.result() for other in others]:
                ok = ok and good
                for color, text in lines:
                    paint(color, text)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    paint(GREEN if ok else RED, "all passed" if ok else "something failed")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
