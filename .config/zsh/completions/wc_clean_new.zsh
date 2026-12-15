# The wc_clean_new ports ({code_root_dir}/dev/x/gfx/wc_clean_new_cs, _go, _java, _py, _rs): one
# client, the same args in every port (WowApp's arg loop: -h, -m, -p, -x, -w, -l, -s, -shaders,
# -debug-shaders), each with its exe (if it has one) and the launcher that runs it from source
# (_runners.zsh):
#
#   wc_clean_new_cs   ./bin/Debug/net9.0/wc_clean_new_cs -x <Tab>
#                     dotnet run -c Release -p:UseLibWowCs<Tab> -- -m <Tab>
#   wc_clean_new_go   ./wc_clean_new_go -w <Tab>       go run -tags <Tab> . -x <Tab>
#   wc_clean_new_rs   ./target/debug/wc_clean_new_rs -m <Tab>
#                     cargo run --release --features <Tab> -- -x <Tab>
#   wc_clean_new_py   python main.py -x <Tab>
#   wc_clean_new_java ./build.sh --no-clean -- -x <Tab>
#
# The launchers complete only inside the port's dir (or with a path into it on the line); dotnet,
# cargo, go, python and build.sh keep their own completion everywhere else.

typeset -g _wc_clean_new_projects=dev/x/gfx

_wc_clean_new_app() {
    local -a reply
    # the ports' device tables (WowApp's GfxDevices) have no jkg
    gfx_completion_specs -s -X jkg device window
    _arguments $reply \
        '(- *)'{-h,--help}'[show the help]' \
        '-m[the map id to spawn in]:map id:_wow_map_ids' \
        '-p[the game path]:game dir:_files -/' \
        '-l[the locale (4 letters)]:locale:_wow_locales' \
        '-s[the boot screen]:screen:((FrameXML\:"the game (the default)" GlueXML\:"the login screen"))' \
        '-shaders[the base path of the compiled .gfx shader files]:shaders dir:_files -/' \
        '-debug-shaders[shader loading debug output]'
}

custom_completion_register _wc_clean_new_app wc_clean_new_cs wc_clean_new_go wc_clean_new_rs

_wc_clean_new_cs_launch() {
    local REPLY
    custom_completion_root -m $_wc_clean_new_projects/wc_clean_new_cs wc_clean_new_cs.csproj || return 1
    _runner_dotnet $REPLY _wc_clean_new_app
}

_wc_clean_new_go_launch() {
    local REPLY
    custom_completion_root -m $_wc_clean_new_projects/wc_clean_new_go go.mod wow_app.go || return 1
    _runner_go $REPLY _wc_clean_new_app
}

_wc_clean_new_rs_launch() {
    local REPLY
    custom_completion_root -m $_wc_clean_new_projects/wc_clean_new_rs Cargo.toml src/wow_app.rs || return 1
    _runner_cargo $REPLY _wc_clean_new_app
}

_wc_clean_new_py_launch() {
    local REPLY
    custom_completion_root -m $_wc_clean_new_projects/wc_clean_new_py main.py wow_app.py build_flags.py || return 1
    _runner_python $REPLY _wc_clean_new_app main.py
}

# build.sh's own options (wc_clean_new_java); silent is a bare word, not an option: _arguments
# takes it only as a value of the rest args
_wc_clean_new_java_launch() {
    local REPLY
    custom_completion_root -m $_wc_clean_new_projects/wc_clean_new_java pom.xml src/main/java/wow_data_reader/WowApp.java || return 1
    _runner_script $REPLY _wc_clean_new_app \
        '*:keyword:((silent\:"reduce logging"))' \
        '*--jar-dir[an extra dir to scan for jars (repeatable)]:dir:_files -/' \
        '--source-dir[the Java source root (default src/main/java)]:dir:_files -/' \
        '--output-dir[the compiled classes dir (default bin)]:dir:_files -/' \
        '--libwow-java-dir[the libwow_java project, a second source root]:dir:_files -/' \
        '--main-class[the main class]:class:(wow_data_reader.Program)' \
        '--java-home[the JDK (default JAVA_HOME or PATH)]:dir:_files -/' \
        '--gfx-dll-dir[the dir holding libgfx.so]:dir:_files -/' \
        '--libwow-dll-dir[the dir holding libwow_interop.so]:dir:_files -/' \
        '--nav-dll-dir[the dir holding libNavigation.so]:dir:_files -/' \
        '--no-clean[keep the compiled .class files]' \
        '--no-run[compile only]' \
        '--dpi-aware[keep the JVM per-monitor DPI awareness]' \
        '--debug[print the javac / java commands instead of running them]' \
        '--help[the build script help]'
}

custom_completion_launcher _wc_clean_new_cs_launch dotnet
custom_completion_launcher _wc_clean_new_go_launch go
custom_completion_launcher _wc_clean_new_rs_launch cargo
custom_completion_launcher _wc_clean_new_py_launch python python3
custom_completion_launcher _wc_clean_new_java_launch build.sh
