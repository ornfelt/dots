# client_arg_tests.py ({my_notes_path}/scripts/files/arg_tests), .arg_tests: run the wc_clean_new
# client with a matrix of args. diff_shader_git.py ({code_root_dir}/dev/x/gfx/wc_compiler_test),
# .diff_shader_git: diff .gfx shaders per backend.
#
#   arg_tests.sh -c <Tab>           the test categories

_client_arg_tests() {
    _arguments \
        '(-d --dir 1)'{-d+,--dir=}'[the project dir, as the positional]:project dir:_files -/' \
        '--lang=[the port (default\: from the dir name)]:language:(auto c cs py rs go java)' \
        '--exe=[the client or its entry script]:exe:_files' \
        '(-p --game-path)'{-p+,--game-path=}'[the game dir (default $wow_tbc_dir)]:game dir:_files -/' \
        '(-t --run-time)'{-t+,--run-time=}'[seconds a working run lives]:seconds:(10 20 40)' \
        '--slow-run-time=[the same on the slow maps]:seconds:(50 90)' \
        '--fail-timeout=[seconds to wait for a run that must fail]:seconds:(30 60)' \
        '--exit-grace=[seconds to wait for the app to close]:seconds:(8 15)' \
        '--stop-mode=[how a working run is stopped]:mode:((keybind\:"its 9 key (the default)" kill\:"killed"))' \
        '--full[every device x window x screen]' \
        '*'{-c+,--category=}'[only this category, comma separated for several]:category:(help base device window negative combo)' \
        '*'{-k+,--filter=}'[only tests that match this glob]:glob:' \
        '(- *)--list[print the test plan]' \
        '(-m --map)'{-m+,--map=}'[always this map id]:map id:_wow_map_ids' \
        '(-s --screen)'{-s+,--screen=}'[always this boot screen]:screen:(GlueXML FrameXML none random)' \
        '--seed=[the random seed, for the same plan again]:seed:(1 42)' \
        '--log-dir=[the dir of the logs]:dir:_files -/' \
        '--tail=[output lines shown of a failed test]:lines:(15 50)' \
        '--stop-on-fail[stop at the first failure]' \
        '--build-first[build once before the tests]' \
        '--no-backend-check[do not check the backends in the log]' \
        '(-v --verbose)'{-v,--verbose}'[more progress]' \
        '(--debug --dry-run)'{--debug,--dry-run}'[print the commands only]' \
        '--no-color[no ANSI colors]' \
        '(- *)'{-h,--help}'[print the help]' \
        '(-d --dir)1:project dir (default the cwd):_files -/'
}

_diff_shader_git() {
    _arguments \
        '(-v --verbose)'{-v,--verbose}'[print the git commands and paths]' \
        '(- *)'{-h,--help}'[print the help]' \
        '*:shader:_files -g "*.gfx"'
}

custom_completion_script _client_arg_tests my_scripts/2025/arg_tests.sh arg_tests/client_arg_tests.py
custom_completion_script _diff_shader_git wc_compiler_test/diff_shader_git.py
