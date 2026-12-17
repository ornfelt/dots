# openjkdf2 ({code_root_dir}/dev/cpp/OpenJKDF2, the fork): Jedi Knight: Dark Forces II reimplemented.
# Its options (src/Main/Main.c's Main_ParseCmdLine) also take a / in place of the - and any case;
# the ones after -dedicatedServer are the fork's QOL_IMPROVEMENTS build's. .openjkdf2 starts it
# without args.
#
#   openjkdf2 -<Tab>
#   openjkdf2 -debug <Tab>          con, log, none

_openjkdf2() {
    _arguments \
        '-path[the mod dir to load]:dir:_files -/' \
        '-devMode[the dev mode and the display config]' \
        '-dispStats[show the stats]' \
        '-frameRate[show the frame rate]' \
        '-windowGUI[the windowed GUI]' \
        '-displayConfig[the display config dialog]' \
        '-?[print the help]' \
        '-debug[where the log goes]:log:((con\:"the console" log\:"a log file" none\:"nowhere"))' \
        '-verbose[log level]:level:(0 1 2)' \
        '-noHUD[no HUD]' \
        '-fail[MoTS: (does nothing here)]' \
        '-record[MoTS: (does nothing here)]' \
        '-fixed[MoTS: (does nothing here)]' \
        '-coglog[MoTS: (does nothing here)]' \
        '-dedicatedServer[a dedicated server]' \
        '-autostart[start a game at once]' \
        '(-mp -multiplayer)'{-sp,-singleplayer}'[-autostart: single player]' \
        '(-sp -singleplayer)'{-mp,-multiplayer}'[-autostart: multiplayer]' \
        '-episode[-autostart: the episode]:episode:' \
        '-map[-autostart: the map (.jkl)]:map:' \
        '-headless[no window]' \
        '-verboseNetworking[log the network]' \
        '-motsCompat[Mysteries of the Sith data]' \
        '-enhancedCogVerbs[the extra COG verbs]' \
        '(-dwCompat -droidworksCompat)'{-dwCompat,-droidworksCompat}'[Droidworks data]'
}
custom_completion_register _openjkdf2 openjkdf2 openjkdf2-64
