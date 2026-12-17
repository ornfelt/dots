# OpenDiablo2 ({code_root_dir}/dev/go/OpenDiablo2, the fork): the flags of d2app/app.go (go's flag
# package: -name value, -name=value), for the exe and for go run . in the checkout. opend2.sh
# (.opend2) takes no args; d2x, its C port, has d2x.zsh.
#
#   OpenDiablo2 -<Tab>              the flags
#   OpenDiablo2 -l <Tab>            the log levels
#   go run . -profile <Tab>         the profilers

_opendiablo2() {
    _arguments \
        '(- *)-h[print the help]' \
        '(- *)-v[print the version]' \
        '-profile=[profile the program]:profiler:(cpu mem block goroutine trace thread mutex)' \
        '-dedicated[start a dedicated server]' \
        '-players=[the most players of the dedicated server]:players:(2 4 8)' \
        '-l=[the log level, the levels below it included (default 4)]:level:((0\:"no log messages" 1\:fatal 2\:error 3\:warning 4\:info 5\:debug))'
}
custom_completion_register _opendiablo2 OpenDiablo2

_opendiablo2_launch() {
    local REPLY
    custom_completion_root -m dev/go/OpenDiablo2 main.go d2app/app.go || return 1
    _runner_go $REPLY _opendiablo2
}
custom_completion_launcher _opendiablo2_launch go
