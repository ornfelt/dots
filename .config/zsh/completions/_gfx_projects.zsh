# What runs the small projects of {code_root_dir}/dev/x/gfx from source, for the completion files of
# those projects (gfx_viewers.zsh, wc_testing.zsh, wow_exports.zsh):
#
#   _gfx_projects_launch <project>...     hands the line to the runner (_runners.zsh) of the project
#                                         it is in; a project is
#                                         '<command>|<a file at its root>|<the end of its path>|<app function>'
#                                         with the commands dotnet, go, cargo, npm and build.sh (java);
#                                         it works for the projects of the other repos too
#   _gfx_java_build <root> <app function>   a java project's build.sh: the options its source tests,
#                                         the app's args after -- (an option it does not know goes to
#                                         the app without -- too)
#   _gfx_java_download_jars               a java project's download_jars.sh
#   _gfx_comma_devices / _gfx_comma_windows   comma separated lists of the test and capture scripts
#   _gfx_comma_names <description> <NAME>     the same of a list at the top of the python script
#                                         words[1]: _gfx_comma_names language LANGS
#
#   _foo_launch() { _gfx_projects_launch 'go|go.mod|/foo/go|_foo_app' }
#   custom_completion_launcher _foo_launch go

typeset -g _gfx_projects_dir=dev/x/gfx

_gfx_projects_launch() {
    local cmd=${words[1]:t} project root= marker= REPLY
    local -a fields
    for project in "$@"; do
        fields=("${(@s:|:)project}")
        [[ $fields[1] == $cmd ]] || continue
        if [[ $fields[2] != $marker ]]; then
            marker=$fields[2] root=
            custom_completion_root -m $_gfx_projects_dir $marker && root=$REPLY
        fi
        [[ -n $root && ${root:A} == *$fields[3] ]] || continue
        case $cmd in
            dotnet) _runner_dotnet $root $fields[4] ;;
            go) _runner_go $root $fields[4] ;;
            cargo) _runner_cargo $root $fields[4] ;;
            npm) _runner_npm $root $fields[4] ;;
            build.sh) _gfx_java_build $root $fields[4] ;;
        esac
        return
    done
    return 1
}

# reply = the main class of the script, then the options it tests: the projects' scripts differ in
# a few of them
_gfx_java_script_read() {
    local line
    reply=('')
    for line in "${(@f)$(<$1)}"; do
        if [[ $line == main_class=* ]]; then
            reply[1]=${${line#*\"}%\"*}
        elif [[ $line =~ '^[[:space:]]+(--[a-z-]+|silent)\)' ]]; then
            reply+=($match[1])
        fi
    done
}

# _gfx_java_specs <script> <option=spec>...: reply = the specs of the options the script has
_gfx_java_specs() {
    local script=$1 entry
    local -a specs=()
    shift
    [[ -r $script ]] || return 1
    custom_completion_cached "gfx java script $script" $script -- _gfx_java_script_read $script
    local -a options=("${(@)reply}")
    for entry in "$@"; do
        (( ${options[(Ie)${entry%%=*}]} )) && specs+=("${${entry#*=}//MAIN_CLASS/$options[1]}")
    done
    reply=($specs)
}

_gfx_java_build() {
    local -a reply
    _gfx_java_specs $1/build.sh \
        'silent=*:keyword:((silent\:"reduce logging"))' \
        '--jar-dir=*--jar-dir[an extra dir to scan for jars (repeatable)]:dir:_files -/' \
        '--source-dir=--source-dir[the Java source root (default src/main/java)]:dir:_files -/' \
        '--output-dir=--output-dir[the compiled classes dir (default bin)]:dir:_files -/' \
        '--libwow-java-dir=--libwow-java-dir[the libwow_java project, a second source root]:dir:_files -/' \
        '--main-class=--main-class[the main class]:class:(MAIN_CLASS)' \
        '--java-home=--java-home[the JDK (default JAVA_HOME or PATH)]:dir:_files -/' \
        '--gfx-dll-dir=--gfx-dll-dir[the dir holding libgfx.so]:dir:_files -/' \
        '--libwow-dll-dir=--libwow-dll-dir[the dir holding libwow_interop.so]:dir:_files -/' \
        '--no-clean=--no-clean[keep the compiled .class files]' \
        '--no-run=--no-run[compile only]' \
        '--dpi-aware=--dpi-aware[keep the per-monitor DPI awareness of the JVM]' \
        '--debug=--debug[print the javac / java commands instead of running them]' \
        '--help=--help[print the help]' || return 1
    _runner_script $1 $2 $reply
}

_gfx_java_download_jars() {
    local -a reply
    _gfx_java_specs $words[1] \
        '--dest=(1)--dest[the dir the jars go to]:dir:_files -/' \
        '--version=--version[the JNA version]:version:' \
        '--repo=--repo[the maven repository]:url:(https\://repo1.maven.org/maven2)' \
        '--no-platform=--no-platform[without jna-platform]' \
        '--with-mysql=--with-mysql[the MySQL connector too]' \
        '--force=--force[download again what is there]' \
        '--debug=--debug[print the commands instead of running them]' \
        '--help=--help[print the help]' || return 1
    _arguments $reply '(--dest)1:jars dir:_files -/'
}

# --- the comma separated lists of the scripts ----------------------------------------------------

_gfx_comma_devices() {
    _runner_comma_list devices 'gfx device' 'gl4:OpenGL 4' 'gl3:OpenGL 3' 'gles3:OpenGL ES 3' 'vk:Vulkan'
}

# wayland too: the scripts list it, and skip the pairs the build has not got
_gfx_comma_windows() {
    _runner_comma_list windows 'gfx window' 'x11:Native X.org' 'glfw:GLFW' 'sdl:SDL' 'wayland:Native wayland'
}

_gfx_comma_names() {
    local -a reply
    [[ -r $words[1] ]] || return 1
    custom_completion_cached "gfx names $2 $words[1]" $words[1] -- _py_words_read $2 $words[1]
    _runner_comma_list names $1 ${^reply}:
}
