# The WoW viewer forks under {code_root_dir}/dev/wow: BLPConverter (main.cpp, SimpleOpt), wowmapview
# (both dev/wow/wowmapview and dev/wow/wowmapviewer build one, from wowmapview.cpp's argv loop: the
# first also takes -tbc and -fps) and AWebWoWViewerCpp, WebWowViewerCpp's exe (only -vulkan, as the
# first arg).
#
#   BLPConverter -f <Tab>               png tga
#   BLPConverter <Tab>                  the .blp files
#   wowmapview -<Tab>                   the flags and the resolutions (-1280x1024, ...)
#   wowmapview -gamepath <Tab>          the dirs (the WoW install; Data/ or data/ is appended)

_blpconverter() {
    _arguments -S \
        '(- *)'{-h,--help}'[print the help]' \
        '(-i --infos)'{-i,--infos}'[print the infos of the BLP files, no conversion]' \
        '(-o --dest)'{-o+,--dest=}'[the dir the images go to (default ./)]:dir:_files -/' \
        '(-f --format)'{-f+,--format=}'[the image format (default png)]:format:(png tga)' \
        '(-m --miplevel)'{-m+,--miplevel=}'[the mip level to convert (default 0, the biggest)]:level:(0 1 2 3 4 5 6 7 8)' \
        '*:blp file:_files -g "*.(#i)blp(-.)"'
}
custom_completion_register _blpconverter BLPConverter

# wowmapview.cpp's argv loop; -tbc and -fps only in dev/wow/wowmapview
_wowmapview() {
    local exe=${words[1]/#(\~|\$HOME)/$HOME}
    [[ $exe == */* ]] || exe=${commands[$exe]:-$exe}
    local -a resolutions=(-1024x768 -1280x1024 -1280x960 -1400x1050 -1280x800 -1600x1200 -1920x1200 -2048x1536)
    local -a specs=(
        '-gamepath[the WoW install, Data/ is appended]:dir:_files -/'
        '(-w)-f[fullscreen]'
        '(-f)-w[windowed]'
        '(-np)-p[load the patch MPQs]'
        '(-p)-np[no patch MPQs (default)]'
        "($resolutions -1024 -1280 -1400 -1600 -1920 -2048)"{$^resolutions,-1024,-1280,-1400,-1600,-1920,-2048}'[the resolution]'
    )
    if [[ ${exe:A} != */wowmapviewer/* ]]; then
        specs+=('-tbc[the TBC data (data/ instead of Data/)]' '-fps[the most frames per second (default 60)]:fps:(30 60 120 144)')
    fi
    _arguments $specs
}
custom_completion_register _wowmapview wowmapview

_awebwowviewercpp() {
    (( CURRENT == 2 )) && _arguments '1:renderer:((-vulkan\:"the vulkan renderer instead of OpenGL 3"))'
}
custom_completion_register _awebwowviewercpp AWebWoWViewerCpp
