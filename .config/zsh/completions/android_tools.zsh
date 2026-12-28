# The scripts of the Android apps in {code_root_dir}/dev/java/my_java/2026: the python ones (sync the
# sources, push or host the assets) are read from their source, the shell ones are here.
#
#   ClaudeHooks, DeviceInfo, PcRemote     scripts/build_install.sh
#   ClaudeHooks                           push_config.py
#   PcRemote                              push_config.py, pull_config.py
#   geo-quiz-android                      scripts/build_install.sh, sync_data.py, push_config.py
#   skyalign-android                      desktop/build.sh, bake_assets.py, compile_shaders.py,
#                                         fetch_object_info.py, sync_sources.py, tools/fetch_*_golden.py
#   blackhole, collision, gfx, m2-obj, solar-system, wc, wmo-obj (-android)
#                                         sync_sources.py / sync_gfx.py, push_*.py, host_*.py,
#                                         verify_shaders.py
#   the 2026 dir itself                   build_android_apps.py (builds, installs and briefly tests
#                                         the gfx apps; --apps: all or its APPS table's app dirs),
#                                         build_install_apps.py (builds every app and installs it;
#                                         --apps: the app dirs), phone_ui.py (reads and taps the
#                                         app in front on the phone; start: the app packages)

# --- build_install.sh ----------------------------------------------------------------------------

# -s / --serial: the devices of an adb server that runs already (never started for a Tab), else the
# first emulator's serial
_android_serials() {
    local line serial about match mbegin mend
    local -a serials=()
    if pgrep -x adb >/dev/null 2>&1; then
        for line in ${(f)"$(adb devices -l 2>/dev/null)"}; do
            [[ $line =~ '^([^[:space:]]+)[[:space:]]+(device|offline|unauthorized)(.*)$' ]] || continue
            serial=$match[1] about=$match[2]
            [[ $match[3] =~ 'model:([^[:space:]]+)' ]] && about="$match[1] ($about)"
            serials+=("${serial//:/\\:}:$about")
        done
    fi
    (( $#serials )) || serials=('emulator-5554:the first emulator')
    _describe -V -t serials 'serial' serials
}

_android_build_install() {
    local -a specs=()
    case $words[1] in
        */ClaudeHooks/*) specs=(
            '--no-ntfy[build without the ntfy transport]'
            '--no-lan[build without the LAN transport and discovery]'
        ) ;;
        */PcRemote/*) specs=(
            '--no-ntfy[build without the ntfy transport and the reply listener]'
            '--no-tailscale[build without the tailscale transport]'
            '--no-replies[build without the reply listener]'
        ) ;;
        */DeviceInfo/*) specs=('--no-vulkan-native[build without the native Vulkan part]') ;;
        */geo-quiz-android/*) specs=(
            '(-g --gradle)'{-g,--gradle}'[the gradle to run (default\: gradlew, PATH, the wrapper'\''s download)]:gradle:_files'
            '--no-pc-sync[build without the sync screens and their network code]'
        ) ;;
    esac
    _arguments $specs \
        '(-p --project 1)'{-p,--project}'[the project dir (default the script'\''s own)]:dir:_files -/' \
        '(-v --variant)'{-v,--variant}'[the build variant]:variant:(debug release)' \
        '(-s --serial)'{-s,--serial}'[the adb serial of the device]:serial:_android_serials' \
        '(-n --no-install)'{-n,--no-install}'[build only]' \
        '(-d --debug)'{-d,--debug}'[print the commands instead of running them]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-p --project)1:project dir:_files -/'
}
custom_completion_script _android_build_install \
    {ClaudeHooks,DeviceInfo,PcRemote,geo-quiz-android}/scripts/build_install.sh

# --- the python scripts --------------------------------------------------------------------------

# the dirs and files are optional values with no hint of it in the parser
_android_py() {
    _py_argparse directory='_files -/' --dir='_files -/' --project='_files -/' --shaders='_files -/' \
        --shaders-vk='_files -/' --assets='_files -/' --resources='_files -/' --stb='_files -/' \
        --client-root='_files -/' --gfx-dir='_files -/' --jks-dir='_files -/' --overlay='_files -/' \
        target='_files -/' --source='_files -/' --wc='_files -/' --pc='_files -/' --pull='_files -/' \
        --nav-root='_files -/' --notes='_files -/' '--dll=_files -g "*.(dll|so)"' \
        'dll_path=_files -g "*.(dll|so)"' --from=_files --output=_files \
        '--host=(0.0.0.0 127.0.0.1)' "$@"
}

_android_verify_shaders() {
    # --dir has choices of its own there
    _android_py --dir= '--ext=(.glsl .vert .frag .gfxs .spv)'
}

# geo-quiz-android: the site's checkout, PcRemote's dir (its PC_PRESETS), the phone, pc_remote's port; no
# helper offers a host address (--host= drops _android_py's), a PC name or the token
_android_geo_quiz() {
    _android_py site_pos='_files -/' --site='_files -/' pcremote_pos='_files -/' --pcremote='_files -/' \
        --serial=_android_serials '--port=(8799)' --host=
}

# ClaudeHooks: the phone; no helper offers the token or the topic (--token= / --topic= drop them)
_android_claude_hooks() {
    _android_py --serial=_android_serials --token= --topic=
}

_android_host_gameplay() {
    _android_py '--maps=_android_map_ids'
}

_android_map_ids() {
    compset -P '*,'
    _wow_map_ids
}

custom_completion_script _android_py \
    {blackhole,collision,m2-obj,solar-system,wc,wmo-obj}-android/sync_sources.py \
    {blackhole,solar-system}-android/push_assets.py gfx-android/sync_gfx.py \
    collision-android/host_wctris.py m2-obj-android/host_obj.py wmo-obj-android/host_wmo.py \
    wc-android/{host_wow,push_wow}.py PcRemote/{push,pull}_config.py
custom_completion_script _android_host_gameplay wc-android/host_gameplay.py
custom_completion_script _android_geo_quiz geo-quiz-android/{sync_data,push_config}.py
custom_completion_script _android_claude_hooks ClaudeHooks/push_config.py
custom_completion_script _android_verify_shaders wc-android/verify_shaders.py

# --- build_android_apps.py -----------------------------------------------------------------------

# --apps: all or the keys of the script's APPS table (its first text, what the app renders, as the
# help), a comma separated list
_android_gfx_apps() {
    local -a reply
    _py_table APPS $words[1]
    _runner_comma_list apps 'gfx app' 'all:every gfx app' $reply
}

# no helper offers a host address (--host-ip= drops the guess by name), nor a button text (--tap=);
# --gradle-prop: wc-android's vk profile / tracing; --keys: a few key codes
_android_build_apps() {
    _py_argparse '--apps=_android_gfx_apps' --serial=_android_serials --log-dir='_files -/' \
        --java-home='_files -/' --adb=_files --gradle=_files --host-ip= \
        '--gradle-prop=(vkProfile=true vkDebug=true)' \
        '--keys=(KEYCODE_B KEYCODE_SPACE KEYCODE_F KEYCODE_P)' --tap=
}

custom_completion_script _android_build_apps 2026/build_android_apps.py

# --- build_install_apps.py -----------------------------------------------------------------------

# --apps: the dirs next to the script with an app/ (or a gfx app's android/app/) gradle module, a
# comma separated list
_android_all_apps() {
    local app
    local -a found=()
    for app in ${words[1]:h}/*(N/); do
        if [[ -f $app/app/build.gradle.kts ]]; then
            found+=("${app:t}:an app")
        elif [[ -f $app/android/app/build.gradle.kts ]]; then
            found+=("${app:t}:a gfx app")
        fi
    done
    _runner_comma_list apps 'app' $found
}

_android_build_install_apps() {
    _py_argparse '--apps=_android_all_apps' --serial=_android_serials --java-home='_files -/' \
        --dir='_files -/'
}

# The applicationIds of the apps in {code_root_dir}/dev/java/my_java/2026 (their gradle files), the
# app dir as the help, and a debug build's id when it has a suffix (the journal apps install as
# <id>.debug): phone_ui.py start, and apps_remote.py --package (pc_remote.zsh)
_android_app_packages() {
    local base=$code_root_dir/dev/java/my_java/2026 file id suffix app
    local -a described=() lines
    for file in $base/*/{,android/}app/build.gradle.kts(N); do
        lines=(${(f)"$(<$file)"})
        id=${${(M)lines:#*applicationId *\"*\"*}[1]#*\"}
        id=${id%%\"*}
        [[ -n $id ]] || continue
        app=${${file#$base/}%%/*}
        suffix=${${(M)lines:#*applicationIdSuffix*\"*\"*}[1]#*\"}
        suffix=${suffix%%\"*}
        [[ -n $suffix ]] && described+=("$id$suffix:$app (its debug build)")
        described+=("$id:$app")
    done
    (( $#described )) && _describe -V -t packages 'package' described
}

# --- phone_ui.py ---------------------------------------------------------------------------------

# the step first (start: the package, shot: the png), then the step's options
_android_phone_ui_words() {
    local -a steps=(
        'nodes:the focused app'"'"'s text nodes' 'tap:tap the first node with this text'
        'scroll-to:swipe up until a node with this exact text shows' 'start:launch an app'
        'back:press Back' 'shot:a screenshot into a png'
    )
    local word step
    for word in $words[2,CURRENT-1]; do
        (( ${steps[(I)$word:*]} )) && { step=$word; break; }
    done
    case $step in
        '') _describe -t steps 'step' steps ;;
        start) _android_app_packages ;;
        shot) _files ;;
    esac
}

_android_phone_ui() {
    _arguments \
        '(-s --serial)'{-s+,--serial=}'[the adb device]:serial:_android_serials' \
        '(-d --debug --show-cmd)'{-d,--debug,--show-cmd}'[print the adb commands, run nothing]' \
        '--any-app[also read / tap an app in front that is not one of mine]' \
        '*'{-f+,--filter=}'[nodes\: only nodes containing this (repeatable)]:text:' \
        '--desc[tap / scroll-to\: match the content description]' \
        '--exact[tap\: the whole text, case-sensitive]' \
        '--tap[scroll-to\: then tap it]' \
        '--tries=[scroll-to\: swipes at most]:count:(8 40)' \
        '--crop=[shot\: y0\:y1, only those rows]:rows:' \
        $_py_help_spec \
        '*:step:_android_phone_ui_words'
}

custom_completion_script _android_phone_ui 2026/phone_ui.py

custom_completion_script _android_build_install_apps 2026/build_install_apps.py

# --- skyalign-android ----------------------------------------------------------------------------

_skyalign_build() {
    _arguments \
        '(1)--build-dir[the build dir (default build/desktop)]:dir:_files -/' \
        '--config[the build configuration (default Release)]:config:(Release Debug RelWithDebInfo)' \
        '--render[the render backend (default gfx)]:backend:(gfx stel)' \
        '--window[the window backend (default glfw)]:backend:(glfw sdl)' \
        '--device[the gfx device (default gl3)]:device:(gl3 gl4 vk)' \
        '--no-camera[build without the camera]' \
        '--de440[build with the DE440 ephemeris]' \
        '--online[build with the online features]' \
        '--no-vk[build without the vk shaders]' \
        '--sync[sync the Stellarium sources first]' \
        '--test[run the tests after the build]' \
        '--run[start the app after the build]' \
        '--clean[wipe the build dir first]' \
        '--show-cmd[print the commands instead of running them]' \
        '(-n --dry-run)'{-n,--dry-run}'[print what would run]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(--build-dir)1:build dir:_files -/'
}

_skyalign_py() {
    _py_argparse stellarium_pos='_files -/' --stellarium='_files -/' --wow-client='_files -/' \
        out_pos='_files -/' --out='_files -/' --out-dir='_files -/' --cache='_files -/' \
        dir_pos='_files -/' --dir='_files -/' --list=_files --tool=_files --solver-tool=_files "$@"
}

# reply = the keys of the dict NAME, a constant as the string it holds
_skyalign_keys_read() {
    local line key
    local -a lines match mbegin mend keys=()
    _py_block $1 $2
    lines=("${(@)reply[2,-1]}")
    for line in "${(@)lines}"; do
        if [[ $line =~ '^    "([^"]+)": ' ]]; then
            keys+=($match[1])
        elif [[ $line =~ '^    ([A-Z_]+): ' ]]; then
            key=${(M)${(f)"$(<$2)"}:#$match[1] = \"*\"}
            keys+=(${${key#*\"}%\"*})
        fi
    done
    reply=($keys)
}

_skyalign_comma_keys() {
    local -a reply
    [[ -r $words[1] ]] || return 1
    custom_completion_cached "skyalign keys $2 $words[1]" $words[1] -- _skyalign_keys_read $2 $words[1]
    _runner_comma_list keys $1 ${^reply}:
}

_skyalign_bake() { _skyalign_py '--only=_skyalign_comma_keys stage STAGES' }
_skyalign_objects() { _skyalign_py '--groups=_gfx_comma_names group GROUPS' }
_skyalign_horizons() { _skyalign_py '--bodies=_skyalign_comma_keys body BODIES' }
_skyalign_shaders() { _skyalign_py '--only=_files -g "*.gfxs"' }

custom_completion_script _skyalign_build skyalign-android/desktop/build.sh
custom_completion_script _skyalign_bake skyalign-android/bake_assets.py
custom_completion_script _skyalign_objects skyalign-android/fetch_object_info.py
custom_completion_script _skyalign_horizons skyalign-android/tools/fetch_horizons_golden.py
custom_completion_script _skyalign_shaders skyalign-android/compile_shaders.py
custom_completion_script _skyalign_py skyalign-android/sync_sources.py \
    skyalign-android/tools/fetch_star_golden.py
