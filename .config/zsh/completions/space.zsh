# space ({code_root_dir}/dev/cpp/space): the black hole and the solar system in several languages. The
# gfx versions in C# and some build scripts take args, the others none.
#
#   dotnet run -- -x <Tab>               in cs/BlackholeGfx and cs/SolarSystemGfx
#   ./build.sh <Tab>                     cs/SolarSystem and the java ones
#
# The shaders' generate_shaders.sh are in gfx_scripts.zsh.

# path under code_root_dir -> the markers of its root
typeset -gA _space_projects=(
    dev/cpp/space/cs/BlackholeGfx 'BlackholeRenderer.csproj compile_vk_shaders.sh'
    dev/cpp/space/cs/SolarSystemGfx 'SolarSystemGfx.csproj'
)

_space_gfx_devices() { _gfx_devices jkg }

typeset -ga _space_gfx_specs=(
    '-w[the gfx window backend]:window:_gfx_windows'
    '-x[the gfx device backend]:device:_space_gfx_devices'
    '(- *)'{-h,--help}'[print the usage]'
)

_space_blackhole_gfx() {
    _arguments $_space_gfx_specs '(-d --debug-shaders)'{-d,--debug-shaders}'[the debug shaders]'
}

_space_solarsystem_gfx() {
    _arguments $_space_gfx_specs '-r[the window size (default 1280x720)]:size:_gfx_resolutions' '-f[fullscreen]'
}
custom_completion_project_exes _space_projects BlackholeRenderer=_space_blackhole_gfx SolarSystemGfx=_space_solarsystem_gfx

_space_launch() {
    local REPLY
    custom_completion_project _space_projects || return 1
    case $custom_completion_found in
        */BlackholeGfx) _runner_dotnet $REPLY _space_blackhole_gfx ;;
        */SolarSystemGfx) _runner_dotnet $REPLY _space_solarsystem_gfx ;;
    esac
}
custom_completion_launcher _space_launch dotnet

# [release] [<anything>]: anything but release logs to test.txt
_space_build_cs() {
    local log='log\:"the output to test.txt"'
    if [[ ${words[2]:l} == (r|release) ]]; then
        _arguments '1:build:' "2:log:(($log))"
    else
        _arguments "1:build or log:((release\\:\"a release build (default debug)\" $log))"
    fi
}
_space_build_java() { _arguments '1:output:((silent\:"do not print the commands"))' }
_space_convert_tga() { _arguments '1:dir with the .tga files (default the cwd):_files -/' }

custom_completion_script _space_build_cs SolarSystem/SolarSystem/build.sh
custom_completion_script _space_build_java com/blackhole/build.sh java/solarsystem/build.sh
custom_completion_script _space_convert_tga solarsystem-webgl/convert_tga_to_png.sh
