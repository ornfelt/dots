# The WoW navigation libraries: AcoreNav, TbcNav and VmangosNav (C++, in
# {code_root_dir}/dev/cpp/my_cplusplus/Navigation) and their C# ports AcoreNavCs, TbcNavCs and
# VmangosNavCs (in dev/cs/my_cs/wow/Navigation).
#
#   ./build.sh --<Tab>              the options of that library's own script (the C++ ones run cmake,
#                                   the C# ones dotnet)
#   sync_*.py                       read from the script
#   NavigationApi, NavTests         the server and the tests; dotnet run in the C# Api / Tests dirs
#   build_detour_native.sh          the C++ Detour of the C# ports
#   MapBuilder                      namigator's, next to the C++ libraries

_wow_nav_build_common=(
    '(-b --build-dir)'{-b,--build-dir}'[the build dir]:dir:_files -/'
    '(-d --data-dir)'{-d,--data-dir}'[the extracted data dir built in as the default]:dir:_files -/'
    '--preload-whole-map[load a whole map on its first use]'
    '--verbose-logs[the verbose console prints]'
    '--no-api[without NavigationApi]'
    '(-t --run-tests)'{-t,--run-tests}'[run the tests after the build]'
    '--clean[wipe the build dir first]'
    '--show-cmd[print the commands instead of running them]'
    '(- *)'{-h,--help}'[print the help]'
)

_wow_nav_build_cpp() {
    _arguments $_wow_nav_build_common \
        '(-c --config)'{-c,--config}'[the build configuration (default Release)]:config:(Release Debug RelWithDebInfo MinSizeRel)' \
        '(-G --generator)'{-G,--generator}'[the cmake generator (default Ninja when installed)]:generator:(Ninja Unix\ Makefiles)' \
        '(-j --jobs)'{-j,--jobs}'[parallel build jobs]:jobs:' \
        '--use-drogon[NavigationApi with Drogon instead of cpp-httplib]'
}

_wow_nav_build_cs() {
    local -a specs=(
        '(-c --config)'{-c,--config}'[the build configuration (default Release)]:config:(Release Debug)'
        '(-r --runtime)'{-r,--runtime}'[the runtime identifier of the native library]:runtime:(linux-x64 linux-arm64)'
        '--no-publish[without the NativeAOT library]'
        '--build-detour[build libDetourNative.so first]'
    )
    # not every port has these
    [[ $words[1] == */TbcNavCs/* ]] || specs+=('--dotrecast[the managed DotRecast.Detour backend]')
    [[ $words[1] == */AcoreNavCs/* ]] && specs+=('--no-tests[without NavTests]')
    _arguments $_wow_nav_build_common $specs
}

_wow_nav_detour() {
    _arguments \
        '(-c --cpp-tree 1)'{-c,--cpp-tree}'[the C++ server tree with the Detour sources]:dir:_files -/' \
        '(-n --show-cmd)'{-n,--show-cmd}'[print the commands instead of running them]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-c --cpp-tree)1:C++ server tree:_files -/'
}

_wow_nav_sync() {
    _py_argparse acore_pos='_files -/' tbc_pos='_files -/' vmangos_pos='_files -/' src_pos='_files -/' \
        --acore='_files -/' --tbc='_files -/' --vmangos='_files -/' --src='_files -/' \
        --dest='_files -/' --zlib='_files -/'
}

_wow_nav_api() {
    _arguments \
        '--host[the bind address]:address:(127.0.0.1 0.0.0.0)' \
        '--port[the port]:port:' \
        '--data[the extracted data dir]:dir:_files -/' \
        '*--preload[load every grid of the map before serving (repeatable)]:map id:_wow_map_ids' \
        '--log-level[the log level of the library]:level:((0\:debug 1\:info 2\:warn 3\:error))' \
        '(- *)'{-h,--help}'[print the help]'
}

_wow_nav_tests() {
    _arguments \
        '(-l --lib 1)'{-l,--lib}'[the Navigation library to test]:library:_files -g "*.(so|dll)"' \
        '(-d --data)'{-d,--data}'[the extracted data dir]:dir:_files -/' \
        '(-v --verbose)'{-v,--verbose}'[print more]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-l --lib)1:library:_files -g "*.(so|dll)"'
}

_wow_nav_map_builder() {
    _arguments \
        '(-d --data)'{-d,--data}'[the WoW data dir]:dir:_files -/' \
        '(-m --map -b --bvh)'{-m,--map}'[the map to build]:map:(Azeroth Kalimdor Expansion01 Northrend development)' \
        '(-b --bvh -m --map)'{-b,--bvh}'[build the line of sight data of all models]' \
        '(-g --gocsv)'{-g,--gocsv}'[a csv file of the game objects to include]:csv file:_files -g "*.csv"' \
        '(-o --output)'{-o,--output}'[the output dir (required)]:dir:_files -/' \
        '(-t --threads)'{-t,--threads}'[worker threads (default 1)]:threads:' \
        '(-l --logLevel)'{-l,--logLevel}'[the log level]:level:((0\:none 1\:progress 2\:warning 3\:error))' \
        '(- *)'{-h,--help}'[print the help]'
}

_wow_nav_launch() {
    _gfx_projects_launch \
        "dotnet|Api.csproj|/"{Acore,Tbc,Vmangos}"NavCs/Api|_wow_nav_api" \
        "dotnet|Tests.csproj|/"{Acore,Tbc,Vmangos}"NavCs/Tests|_wow_nav_tests"
}
custom_completion_launcher _wow_nav_launch dotnet

custom_completion_register _wow_nav_api NavigationApi
custom_completion_register _wow_nav_tests NavTests
custom_completion_register _wow_nav_map_builder MapBuilder
custom_completion_script _wow_nav_build_cpp {Acore,Tbc,Vmangos}Nav/build.sh
custom_completion_script _wow_nav_build_cs {Acore,Tbc,Vmangos}NavCs/build.sh
custom_completion_script _wow_nav_detour deps/Detour/Native/build_detour_native.sh
custom_completion_script _wow_nav_sync AcoreNav/sync_acore.py TbcNav/sync_tbc.py \
    VmangosNav/sync_vmangos.py AcoreNavCs/sync_acore_cs.py TbcNavCs/sync_tbc_cs.py \
    VmangosNavCs/sync_vmangos_cs.py
