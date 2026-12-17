# Bullet ({code_root_dir}/code/cpp/bullet3): the example apps that the CMake build makes, whose args
# b3CommandLineArgs reads as --key=value or --flag (never a separate value word). The keys are read
# from each exe's sources (GetCmdLineArgument / CheckCmdLineFlag), the demo names from
# ExampleBrowser/ExampleEntries.cpp. App_BasicExample, App_HelloWorld, App_TwoJoint and the
# RobotSimulator apps read no args. The names are Bullet's own: they complete anywhere, the source
# found by its markers (from the exe in a build dir) or as the clone. pybullet's python examples get
# the _repos fallback.
#
#   App_ExampleBrowser --<Tab>                       its keys and flags
#   App_ExampleBrowser --start_demo_name=<Tab>       the examples
#   App_PhysicsServer_SharedMemory_GUI --<Tab>       the physics server's keys and the GUI's

typeset -g _bullet3_markers='src/Bullet3Common/b3CommandLineArgs.h examples/ExampleBrowser/ExampleEntries.cpp'
typeset -gA _bullet3_sources=(
    App_ExampleBrowser 'ExampleBrowser/main.cpp ExampleBrowser/OpenGLExampleBrowser.cpp SharedMemory/PhysicsServerExample.cpp'
    App_PhysicsServer_SharedMemory_GUI 'ExampleBrowser/OpenGLExampleBrowser.cpp SharedMemory/PhysicsServerExample.cpp'
    App_PhysicsServer_SharedMemory 'SharedMemory/main.cpp'
)
typeset -gA _bullet3_help=(
    start_demo_name 'the example to open' nogui 'no GUI' tracing 'profile with tracing'
    fixed_timestep 'a fixed time step (seconds)' png_skip_frames 'frames between png dumps'
    enable_experimental_opencl 'the experimental OpenCL demos' disable_retina 'no retina scaling'
    width 'the window width' height 'the window height' opengl2 'the OpenGL 2 renderer'
    render_device 'the render device index (-1: the default)' window_backend 'the window backend (0: the default)'
    max_num_object_capacity 'the most objects' max_shape_capacity_in_bytes 'the most shape memory'
    mp4 'record an mp4 to this file' mp4fps 'the mp4 frame rate' mouse_move_multiplier 'mouse move speed'
    mouse_wheel_multiplier 'mouse wheel speed' shared_memory_key 'the shared memory key'
    sharedMemoryKey 'the shared memory key' background_color_red 'the background red (0-1)'
    background_color_green 'the background green (0-1)' background_color_blue 'the background blue (0-1)'
    minUpdateTimeMicroSecs 'the least microseconds between updates' camPosX 'the VR camera x'
    camPosY 'the VR camera y' camPosZ 'the VR camera z' camRotZ 'the VR camera rotation'
    realtimesimulation 'real time simulation' disableDefaultKeyboardShortcuts 'no default keyboard shortcuts'
    enableDefaultKeyboardShortcuts 'the default keyboard shortcuts' disableDefaultMousePicking 'no mouse picking'
    enableDefaultMousePicking 'mouse picking'
)

# reply = key:value or key:flag for every GetCmdLineArgument / CheckCmdLineFlag of the files
_bullet3_args_read() {
    local file line match mbegin mend MATCH MBEGIN MEND
    local -A kinds
    for file in "$@"; do
        for line in "${(@f)$(<$file)}"; do
            [[ $line == *CmdLine* ]] || continue
            while [[ $line =~ '(GetCmdLineArgument|CheckCmdLineFlag)\("([A-Za-z_0-9]+)"' ]]; do
                [[ $match[1] == Get* ]] && kinds[$match[2]]=value || : ${kinds[$match[2]]:=flag}
                line=${line[MEND+1,-1]}
            done
        done
    done
    reply=()
    local key
    for key in ${(ok)kinds}; do
        reply+=("$key:$kinds[$key]")
    done
}

_bullet3_demos_read() {
    local line match mbegin mend
    reply=()
    for line in "${(@f)$(<$1)}"; do
        [[ $line =~ 'ExampleEntry\([[:space:]]*1,[[:space:]]*"([^"]+)"' ]] && reply+=($match[1])
    done
}

_bullet3_demos() {
    local file=$_bullet3_root/examples/ExampleBrowser/ExampleEntries.cpp
    local -a reply
    custom_completion_cached "bullet3 demos $file" $file -- _bullet3_demos_read $file
    _wanted demos expl 'example' compadd -a reply
}

_bullet3_app() {
    local REPLY _bullet3_root exe=${words[1]:t}
    exe=${exe%%-[0-9.]##}
    custom_completion_root code/cpp/bullet3 ${=_bullet3_markers} \
        || { _message 'the bullet3 source (for the args) not found'; return 1 }
    _bullet3_root=$REPLY
    local -a files=($_bullet3_root/examples/${^=_bullet3_sources[$exe]}) reply specs=()
    custom_completion_cached "bullet3 args $exe $_bullet3_root" $files -- _bullet3_args_read $files
    local entry key help
    for entry in $reply; do
        key=${entry%%:*}
        help=${_bullet3_help[$key]:-$key}
        case $entry in
            start_demo_name:*) specs+=("--${key}=-[$help]:example:_bullet3_demos") ;;
            mp4:*) specs+=("--${key}=-[$help]:file:_files -g '*.mp4(-.)'") ;;
            width:*) specs+=("--${key}=-[$help]:width:(1024 1280 1920)") ;;
            height:*) specs+=("--${key}=-[$help]:height:(768 720 1080)") ;;
            render_device:*) specs+=("--${key}=-[$help]:device:(-1 0 1)") ;;
            *:value) specs+=("--${key}=-[$help]:value: ") ;;
            *) specs+=("--${key}[$help]") ;;
        esac
    done
    _arguments $specs
}
custom_completion_register _bullet3_app App_ExampleBrowser App_PhysicsServer_SharedMemory_GUI App_PhysicsServer_SharedMemory
