# srclist.py ({my_notes_path}/scripts/files/srclist), .srclist: the source files of a dir with their
# line counts.
#
#   srclist.sh -l <Tab>             the languages

_srclist() {
    _arguments \
        '(-l --lang)'{-l+,--lang=}'[the language (default\: found from the files)]:language:((rust\:rs c\:C cpp\:"c++, cxx, cc" cs\:"c#, csharp" js\:"javascript, ts, node" go\:golang java\:Java py\:python ruby\:rb swift\:Swift kotlin\:kt php\:PHP dart\:flutter elixir\:ex scala\:Scala zig\:Zig lua\:Lua haskell\:hs))' \
        '(-a --absolute)'{-a,--absolute}'[absolute paths]' \
        '(- *)--list-langs[print the languages]' \
        '(-t --top)'{-t+,--top=}'[the largest files listed at the end (0 = none)]:count:(0 10 25 50)' \
        '--warn-lines=[orange from this many lines]:lines:(500 700)' \
        '--high-lines=[red above this many lines]:lines:(1000 1200)' \
        '--no-color[no ANSI colors]' \
        '(-d --debug)'{-d,--debug}'[print an equivalent shell command, no scan]' \
        '--shell=[the shell for --debug]:shell:((auto\:"this OS (the default)" bash\:bash powershell\:PowerShell))' \
        '--no-clipboard[do not copy the --debug command]' \
        '(- *)'{-h,--help}'[print the help]' \
        '1:dir:_files -/'
}

custom_completion_script _srclist my_scripts/2025/srclist.sh srclist/srclist.py
