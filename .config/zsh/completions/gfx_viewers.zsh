# The small viewers and demos of gfx ({code_root_dir}/dev/x/gfx), every port of each:
#
#   render_exported_m2, render_exported_wmo      OpenTK: -f / --file
#   render_exported_{m2,wmo}_gfx{,_go,_java,_py,_rs}   -w, -x, -f (wmo: --obj-dir too)
#   render_exported_m2_gfx_mp                    the same and -c / -s / --server / --speed
#   view_collision (view_collision.py, gfx/view_collision_gfx.py, gfx_cs, gfx_go, gfx_java, gfx_rs)
#   double_slit, gfx_dll/{cs,go,java,py,rs/gfx_demo}
#
# with the exe or what runs it from source (_runners.zsh):
#
#   dotnet run -- -x <Tab>         go run . -w <Tab>        cargo run -- -f <Tab>
#   python main.py -x <Tab>        ./build.sh --no-clean -- -x <Tab>
#
# and the java projects' build.sh / download_jars.sh (wc_testing_java, wc_compiler_java and
# libwow_dll's too; wc_clean_new_java's build.sh is in wc_clean_new.zsh). The C twins of
# view_collision and the obj viewers are in gfx_c.zsh.
#
# The launchers complete only inside a project of the table below (_gfx_projects.zsh).

typeset -ga _gfx_viewer_help=('(- *)'{-h,--help}'[print the help]')

# --- the apps ------------------------------------------------------------------------------------

# the OpenTK viewers take -f in any case, the next word as its value
_render_exported_m2_app() {
    _arguments '(-f --file)'{-f,--file}'[the model to show (default a built-in one)]:obj file:_files -g "*.obj"' $_gfx_viewer_help
}

_render_exported_wmo_app() {
    _arguments '(-f --file)'{-f,--file}'[the dir of the exported WMO]:obj dir:_files -/' $_gfx_viewer_help
}

typeset -ga _gfx_viewer_backends=(
    '-w[the window backend]:window:_gfx_windows'
    '-x[the device backend]:device: _gfx_devices jkg'
)

_render_exported_m2_gfx_app() {
    _arguments $_gfx_viewer_backends '-f[the model to show]:obj file:_files -g "*.obj"' $_gfx_viewer_help
}

_render_exported_wmo_gfx_app() {
    _arguments $_gfx_viewer_backends '(-f --obj-dir)'{-f,--obj-dir}'[the dir of the exported WMO]:obj dir:_files -/' \
        $_gfx_viewer_help
}

# both C# projects build an exe of this name: the dir tells them apart
_render_exported_gfx_exe() {
    if [[ ${${words[1]/#\~/$HOME}:a} == */render_exported_m2_gfx/* ]]; then
        _render_exported_m2_gfx_app
    else
        _render_exported_wmo_gfx_app
    fi
}

_render_exported_mp_app() {
    _arguments $_gfx_viewer_backends '-f[the model to show]:obj file:_files -g "*.obj"' \
        '(-s --server)-c[join a server]:host\:port:(127.0.0.1\:9000)' \
        '(-c --server)-s[only the server, on this port]:port:(9000)' \
        '(-c -s)--server[only the server]::port (default 9000):(9000)' \
        '(-speed --speed)'{-speed,--speed}'[the walk speed, times the normal one]:factor:(0.5 1 2 4)' \
        $_gfx_viewer_help
}

_double_slit_app() {
    _arguments $_gfx_viewer_backends \
        '--max-marks[the most detection marks kept]:marks:(1000 5000 20000)' \
        '--mark-lifetime[how long a mark stays]:seconds:(5 15 60)' \
        '--shader-path[the base path of the compiled shaders]:shaders dir:_files -/' \
        '--log-events[print the window events]' \
        '--no-log-keys[no key presses in the log]' \
        '--debug-shaders[shader loading debug output]' \
        $_gfx_viewer_help
}

_gfx_demo_app() { _arguments $_gfx_viewer_backends $_gfx_viewer_help }

# files and dirs: _files -g offers the dirs too
_view_collision_gfx_app() {
    _arguments \
        '(-W --width)'{-W,--width}'[the window width (default 1280)]:pixels:(1280 1920 2560)' \
        '(-H --height)'{-H,--height}'[the window height (default 800)]:pixels:(800 1080 1440)' \
        '(-w --window-backend)'{-w,--window-backend}'[the window backend]:window:_gfx_windows' \
        '(-x --device-backend)'{-x,--device-backend}'[the device backend]:device: _gfx_devices jkg' \
        $_gfx_viewer_help \
        '*:a .wctris file or a dir of them:_files -g "*.wctris"'
}

_view_collision_py() { _arguments '*:a .wctris file or a dir of them:_files -g "*.wctris"' }

# --- what runs them ------------------------------------------------------------------------------

# command|a file at the project's root|the end of its path|the app function
typeset -ga _gfx_viewer_projects=(
    'dotnet|RenderExportedM2.csproj|/render_exported_m2|_render_exported_m2_app'
    'dotnet|RenderExportedWmo.csproj|/render_exported_wmo|_render_exported_wmo_app'
    'dotnet|RenderExportedWmoGfx.csproj|/render_exported_m2_gfx|_render_exported_m2_gfx_app'
    'dotnet|RenderExportedWmoGfx.csproj|/render_exported_wmo_gfx|_render_exported_wmo_gfx_app'
    'dotnet|ObjViewerApp.csproj|/render_exported_m2_gfx_mp|_render_exported_mp_app'
    'dotnet|ViewCollisionGfx.csproj|/view_collision/gfx_cs|_view_collision_gfx_app'
    'dotnet|DoubleSlit.csproj|/double_slit|_double_slit_app'
    'dotnet|GfxDemo.csproj|/gfx_dll/cs|_gfx_demo_app'
    'go|go.mod|/render_exported_m2_gfx_go|_render_exported_m2_gfx_app'
    'go|go.mod|/render_exported_wmo_gfx_go|_render_exported_wmo_gfx_app'
    'go|go.mod|/view_collision/gfx_go|_view_collision_gfx_app'
    'go|go.mod|/gfx_dll/go|_gfx_demo_app'
    'cargo|Cargo.toml|/render_exported_m2_gfx_rs|_render_exported_m2_gfx_app'
    'cargo|Cargo.toml|/render_exported_wmo_gfx_rs|_render_exported_wmo_gfx_app'
    'cargo|Cargo.toml|/view_collision/gfx_rs|_view_collision_gfx_app'
    'cargo|Cargo.toml|/gfx_dll/rs/gfx_demo|_gfx_demo_app'
    'build.sh|src/main/java|/render_exported_m2_gfx_java|_render_exported_m2_gfx_app'
    'build.sh|src/main/java|/render_exported_wmo_gfx_java|_render_exported_wmo_gfx_app'
    'build.sh|src/main/java|/view_collision/gfx_java|_view_collision_gfx_app'
    'build.sh|src/main/java|/gfx_dll/java|_gfx_demo_app'
)

_gfx_viewer_launch() { _gfx_projects_launch $_gfx_viewer_projects }

# -------------------------------------------------------------------------------------------------

custom_completion_register _render_exported_m2_app RenderExportedM2
custom_completion_register _render_exported_wmo_app RenderExportedWmo
custom_completion_register _render_exported_gfx_exe RenderExportedWmoGfx
custom_completion_register _render_exported_m2_gfx_app render_exported_m2_gfx_go render_exported_m2_gfx_rs
custom_completion_register _render_exported_wmo_gfx_app render_exported_wmo_gfx_go render_exported_wmo_gfx_rs
custom_completion_register _render_exported_mp_app ObjViewerApp
custom_completion_register _double_slit_app DoubleSlit
custom_completion_register _gfx_demo_app GfxDemo gfx_demo
custom_completion_register _view_collision_gfx_app ViewCollisionGfx view_collision_gfx

custom_completion_launcher _gfx_viewer_launch dotnet go cargo build.sh

custom_completion_script _render_exported_m2_gfx_app render_exported_m2_gfx_py/main.py
custom_completion_script _render_exported_wmo_gfx_app render_exported_wmo_gfx_py/main.py
custom_completion_script _gfx_demo_app gfx_dll/py/main.py
custom_completion_script _view_collision_gfx_app view_collision/gfx/view_collision_gfx.py
custom_completion_script _view_collision_py view_collision/view_collision.py
custom_completion_script _gfx_java_download_jars \
    {render_exported_m2_gfx_java,render_exported_wmo_gfx_java,view_collision/gfx_java}/download_jars.sh \
    {gfx_dll/java,libwow_dll/java,wc_testing_java,wc_compiler_java,wc_clean_new_java}/download_jars.sh
