# The gfx_c programs ({code_root_dir}/dev/x/gfx/gfx_c, exes in build/bin): fractals, fiber_optics,
# planet_descent, dobsonian, lonely_runner with its lrc_prover / lrc_verify, the older viewers
# (solar_system, blackhole, m2_obj_viewer, wmo_obj_viewer, view_collision), and the *_tests exes. The
# scripts in their tools dirs are in gfx_c_tools.zsh.
#
#   fractals --palette <Tab>                  fiber_optics --chapter <Tab>
#   planet_descent saturn --site <Tab>        dobsonian --set object=<Tab>
#   lonely_runner --preset <Tab>              lrc_prover jgate --<Tab>
#
# Chapters, parameters, presets, palettes, sites, stages and test groups are read from the C tables
# (_ctables.zsh). The parsers compare an option with the whole word, so a value is always the next word
# (no --x=value). Their device tables have no jkg, and gfx has no wayland window.

typeset -g _gfx_c_project=dev/x/gfx/gfx_c

# REPLY = the gfx_c dir that holds <marker>
_gfx_c_root() {
    custom_completion_root $_gfx_c_project $1
}

typeset -ga _gfx_c_base_specs=(
    '(-x --device)'{-x,--device}'[the gfx device backend (default gl4)]:device: _gfx_devices jkg'
    '(-w --window)'{-w,--window}'[the gfx window backend (default x11)]:window:_gfx_windows'
    '(-W --width)'{-W,--width}'[the window width]:pixels:(1280 1600 1920 2560)'
    '(-H --height)'{-H,--height}'[the window height]:pixels:(720 800 900 1080 1440)'
    '--exit-after[quit after this long]:seconds:(2 5 10 30)'
    '--show-cmd[print the full command line, do not run]'
    '--debug[shader loader dumps and debug log lines]'
    '(- *)'{-h,--help}'[print the help]'
)
typeset -ga _gfx_c_scene_specs=(
    '--paused[start paused]'
    '--no-ui[no ImGui panel (console text only)]'
    '--flip[start with the image flipped vertically]'
)
typeset -g _gfx_c_themes='gruvbox\:"gruvbox dark (the default)" light\:"gruvbox light" contrast\:"high contrast"'

# --chapter: the plan[] table of chapters/chapters.c, by name with its number
_gfx_c_chapters() {
    local -a reply chapters
    local -i i
    _c_table plan $1
    for (( i = 1; i <= $#reply; i++ )); do
        # fiber_optics: "the fiber", "fiber"; dobsonian has the short name only
        if [[ $reply[i] == *:* ]]; then
            chapters+=("${reply[i]#*:}:$(( i - 1 )), ${reply[i]%%:*}")
        else
            chapters+=("${reply[i]}:chapter $(( i - 1 ))")
        fi
    done
    _describe -V -t chapters 'chapter' chapters
}

# --set name=value: the defs[] table of params.c, then the choices of that parameter
_gfx_c_params() {
    local -a reply entries
    if [[ $PREFIX == *=* ]]; then
        local name=${PREFIX%%=*} choices
        compset -P 1 '*='
        _c_table_prefixed defs $1 'CHOICES\(([a-z_]+)\)'
        choices=${${(M)reply:#$name=*}#*=}
        if [[ -n $choices ]]; then
            _c_values "$name" $choices $1
        else
            _message -e values "$name"
        fi
        return
    fi
    _c_table defs $1
    entries=($reply)
    _describe -V -t parameters 'parameter' entries -qS=
}

_gfx_c_test_group() {
    local REPLY name=${${words[1]:t}%_tests}
    _gfx_c_root $name/tests/tests_main.c || return
    _arguments "1:group: _c_values group groups $REPLY/$name/tests/tests_main.c"
}

# --- fractals ------------------------------------------------------------------------------------

_fractals_modes() {
    local -a modes=('mandelbrot:z^2 + c (the default)' 'julia:z^2 + a fixed c' 'multibrot:z^d + c' "newton:the roots of z^d - 1")
    _describe -V -t modes 'mode' modes
}

_fractals() {
    local REPLY
    _gfx_c_root fractals/palette.c || return
    _arguments $_gfx_c_base_specs \
        '--mode[the fractal]:mode:_fractals_modes' \
        '--re[the view centre, real part (any number of digits)]:decimal:' \
        '--im[the view centre, imaginary part]:decimal:' \
        '--zoom[the visible height in complex units (default 3)]:height:(3 1e-3 1e-10 1e-50)' \
        '(--auto-iter)--iter[fixed max iterations]:iterations:(256 500 1000 5000)' \
        '--power[the Multibrot exponent or Newton degree]:power:({2..16})' \
        '--julia[the Julia constant]:re,im:(-0.8,0.156)' \
        "--palette[the colours]:palette: _c_values palette palettes $REPLY/fractals/palette.c" \
        '(--iter)--auto-iter[iterations grow with the depth (default on)]:state:(on off)' \
        '--infinite[perturbation at any zoom (default off)]:state:(on off)' \
        '--deltas[the perturbation deltas]:deltas:((auto\:"by depth (the default)" fp32\:"plain floats" ext\:"extended range"))' \
        '--bla[skip iterations with a BLA table]:when:((auto\:"with extended deltas (the default)" on\:always off\:never))' \
        '--tile-rows[a fixed tile height]:rows:(16 32 64)' \
        '--flip[start with the image flipped vertically (default off)]:state:(on off)' \
        '--bench[a fixed list of views with and without BLA, timed]' \
        '--bench-only[only the bench views with this in their name]:text:' \
        '--cpu-render[the view drawn on the CPU, no window]:png file:_files -g "*.png"' \
        '--cpu-algo[how the CPU draws it]:algorithm:((exact\:"the ground truth (the default)" mirror\:"the shader'"'"'s maths in C"))' \
        '--cpu-arith[the exact arithmetic]:arithmetic:(auto double bigfloat)'
}

# --- fiber_optics --------------------------------------------------------------------------------

_fiber_optics() {
    local REPLY
    _gfx_c_root fiber_optics/params.c || return
    _arguments $_gfx_c_base_specs $_gfx_c_scene_specs \
        "--chapter[the chapter, by name or number]:chapter: _gfx_c_chapters $REPLY/fiber_optics/chapters/chapters.c" \
        '--step[the step of the chapter, from 1]:step:({1..8})' \
        "*--set[a parameter in display units]:name=value: _gfx_c_params $REPLY/fiber_optics/params.c" \
        '--view[the view it starts in]:view:((ray\:"the rays (the default)" wave\:"the light wave" 3d\:"the fiber in 3D"))' \
        '--orbit[the 3D camera]:yaw,pitch,distance[,x,y,z]:' \
        '--message[the text chapter 5 sends (16 bytes max)]:text:' \
        '--fiber[the fiber]:fiber:((teaching\:"a big index step (the default)" real\:"a real one"))' \
        "--theme[the colours]:theme:(($_gfx_c_themes))" \
        '--time-scale[simulated seconds per second]:factor:' \
        '--bench[every step of every chapter, ms per frame]'
}

# --- planet_descent ------------------------------------------------------------------------------

typeset -ga _planet_descent_planets=(jupiter saturn)

# the planet on the line (a word of its own, or --planet's), jupiter by default; a prefix counts
_planet_descent_planet() {
    local word planet
    REPLY=jupiter
    for word in ${words[2,CURRENT-1]}; do
        for planet in $_planet_descent_planets; do
            [[ -n $word && $planet == ${(L)word}* ]] && REPLY=$planet
        done
    done
}

# the stages or sites of that planet
_planet_descent_table() {
    local REPLY
    _planet_descent_planet
    _c_values $1 ${REPLY}_$2 $3/$REPLY.c
}

_planet_descent() {
    local REPLY bodies
    _gfx_c_root planet_descent/bodies/jupiter.c || return
    bodies=$REPLY/planet_descent/bodies
    _arguments $_gfx_c_base_specs $_gfx_c_scene_specs \
        '(--planet)1:planet:(jupiter saturn)' \
        '(1)--planet[the planet (default jupiter)]:planet:(jupiter saturn)' \
        "--site[the entry site, a preset or lat,lon]:site: _planet_descent_table site sites $bodies" \
        "--stage[start at this stage, by name or number]:stage: _planet_descent_table stage stages $bodies" \
        '--depth-km[start this far below the 1 bar level (negative\: above it)]:km:(-300 0 100 1000)' \
        '--duration[the length of the descent at 1x]:seconds:(120 240 480)' \
        '--speed[the speed multiplier]:factor:(0.5 1 2 5)' \
        '--near-speed[the factor near the planet (default 5, 1 turns it off)]:factor:(1 2 5)' \
        '--fov[the vertical field of view]:degrees:(40 60 75 90)' \
        '(--look)--camera[where the camera looks]:preset:(down horizon up free)' \
        '(--camera)--look[heading from north, and elevation]:heading,elevation in degrees:' \
        '--exposure[the exposure]:mode:((realistic\:"what an eye would see (the default)" enhanced\:"brighter"))' \
        '--ev[the exposure offset]:stops:(-2 -1 0 1 2)' \
        '--local-time[the time of the day there]:time:(day dusk night)' \
        '--date[the Sun and the rings on this date (default today)]:yyyy-mm-dd:' \
        '--quality[the render quality]:quality:(low medium high ultra)' \
        "--theme[the colours]:theme:(($_gfx_c_themes))" \
        '--assets[the textures dir]:dir:_files -/' \
        '--flash-t[the lightning clock]:seconds:' \
        '--calm-weather[calm, frozen clouds]' \
        '--plain-decks[no material tints and extra contrast in the cloud decks]' \
        '--no-temporal[trace every pixel every frame]' \
        '--realistic-weather[the default, kept for older command lines]' \
        '--cinematic[the camera moves by itself]' \
        '--time-lapse[the time lapse of the weather (1 - 10000)]:factor:(1 10 100 1000)' \
        '--weather-t[the weather clock]:seconds:' \
        '--cross-section[start with the full-screen cross-section]' \
        '--bench[every stage of every planet and site, ms per frame]' \
        '--bench-frames[the frames per bench case (default 24)]:frames:(24 60)' \
        '--bench-csv[the bench cases as a csv file]:csv file:_files -g "*.csv"'
}

# --- dobsonian -----------------------------------------------------------------------------------

# the eyepieces or barlows of optics/kit.c, and the custom one
_dobsonian_kit() {
    local -a reply entries
    _c_table $2 $3
    entries=(${reply%%:*} 'custom:set its focal length with --set')
    _describe -V -t values $1 entries
}

_dobsonian() {
    local REPLY dir
    _gfx_c_root dobsonian/params.c || return
    dir=$REPLY/dobsonian
    _arguments $_gfx_c_base_specs $_gfx_c_scene_specs \
        "--chapter[the chapter, by name or number]:chapter: _gfx_c_chapters $dir/chapters/chapters.c" \
        '--step[the step of the chapter, from 1]:step:({1..8})' \
        '--lang[the language]:language:((en\:English sv\:Swedish))' \
        "*--set[a parameter in display units]:name=value: _gfx_c_params $dir/params.c" \
        "--eyepiece[the eyepiece]:eyepiece: _dobsonian_kit eyepiece eyepieces $dir/optics/kit.c" \
        "--barlow[the barlow]:barlow: _dobsonian_kit barlow barlows $dir/optics/kit.c" \
        "--object[what it looks at]:object: _c_values object object_names $dir/params.c" \
        '--camera[the ASI662MC instead of an eyepiece]' \
        '--seeing[the seeing, a name or arcseconds]:seeing:((excellent\:0.5 very\ good\:1.0 good\:1.5 typical\:2.0 poor\:3.0))' \
        '--date[the sky on this date (default today)]:yyyy-mm-dd:' \
        "--theme[the colours]:theme:(($_gfx_c_themes night\\:\"red, for the dark\"))" \
        '--view[the view it starts in]:view:((2d\:"the ray diagrams" 3d\:"the telescope"))' \
        '--orbit[the 3D camera]:yaw,pitch,distance[,x,y,z]:' \
        '--bench[every step of every chapter, ms per frame]'
}

# --- lonely_runner -------------------------------------------------------------------------------

_lonely_runner() {
    local REPLY dir
    _gfx_c_root lonely_runner/params.c || return
    dir=$REPLY/lonely_runner
    _arguments $_gfx_c_base_specs $_gfx_c_scene_specs \
        '(--speeds --preset)1:speeds, e.g. 1,3,4,7:' \
        '(1 --preset)--speeds[the exact speeds, distinct]:speeds, e.g. 2, 7/3, -1.25:' \
        "(1 --speeds)--preset[a set of speeds]:preset: _c_values preset defs $dir/core/presets.c" \
        '--runners[the runners of the preset; alone\: a random set]:count:({2..12})' \
        '--seed[the seed of the random preset]:seed:' \
        '--time[start at this time, exact]:time, e.g. 3/10:' \
        '--select[select this runner, from 1]:runner:({1..9})' \
        '--time-scale[laps per second of a speed-1 runner]:laps:(1/16 1/8 1/4 1/2 1)' \
        '--pause-on-lonely[pause when a runner becomes lonely]:rule:((every\:"at every lonely start (the default)" first\:"at the first of each runner" off\:never))' \
        "*--set[a drawing parameter]:name=value: _gfx_c_params $dir/params.c" \
        "--theme[the colours]:theme:(($_gfx_c_themes))" \
        '--proof-view[open the proof view]' \
        '--bench[time the speed sets of the bench]' \
        '--explain[print the explanation]'
}

typeset -ga _lrc_prover_commands=(
    'check:the exact lonely set and max gap of every runner'
    'cert:a certificate per runner'
    'tight:a bounded search for tight sets'
    'scan:every primitive set, the spectrum below 1/(n-1)'
    'corpus:certificates for the cross-check'
    'check-cert:the verdict of lrc_core on certificates'
    "gate:Rosenfeld's prime gates G(n - 1, p)"
    'modcover:covers of Z_p^*'
    'jgate:the gates J(n - 1, p)'
    'kind2:fixed sets as bad tuples of G(n - 1, p)'
    'mgate:multiplicity gates at level p'
)

typeset -ga _lrc_jgate_specs=(
    '--levels[binary levels 2 .. 2^s (default 5, 0\: none)]:levels:({0..6})'
    '--final[lift the survivors to these levels]:levels, e.g. 3,6,5:'
    '--level1-only[count the level-one orbits only]'
    '--orbit[one level-one vector through the cascade]:classes:'
    '--reps[level-one vectors from a --list --all file]:file:_files'
    '--count[only the first n vectors of --reps]:count:'
    '--gen[the level-one generator]:generator:((direct\:"the default" quota\:"the two-branch search"))'
    '--near-gcd-comp[Lemma NC, also for a composite shift modulus]'
    '--settle-only[only whether some improper lift is not near-gcd]'
    '--no-level2[build F_2 by the lift alone]'
    '--lazy-l2[skip listing a non-empty F_2]'
    '--level2-ref[the reference form of the test of Lemma T]'
    '--level2-i49[the form of idea I49 of that test]'
    '--no-box[lift by branch and bound, not by the box cover]'
    '--class-ngcd[settle a refinement try without listing its lifts]'
    '--box-short[first the boxes of a short list (up to 64)]:length:(8 16 32 64)'
    '--box-pick[first its own largest boxes (up to 64)]:length:(8 16 32 64)'
    '--box-pick-cap[the pick gives up past this many nodes (default 24)]:nodes:'
    '--box-up[first unit propagation over the packed boxes]'
    '--box-ngcd[Lemma NC at every node of a settle-only search]'
    '--refine[refine what the near-gcd lemma leaves by these]:factors, e.g. 2,3:'
    '--refine-dfs[the refinement class by class, depth first]'
    '--refine-alt[other multipliers for a class left open]:factors, e.g. 3:'
    '--refine-pick[the multiplier with the fewest open lifts first]'
    '--refine-sticky[the multiplier that last settled a class first]'
    '--refine-prof[what each step tried (with --orbit)]'
    '--prof-clock[the clock of --refine-prof]:clock:(tsc thread)'
    '--refine-sym[one lift per orbit of the units]'
    '--refine-stab[--refine-sym with the stabiliser of each class too]'
    '--refine-est[estimate the refinement tree (with --orbit)]:probes:(1000 10000)'
    '--estimate[estimate both branches, with a timed run]:probes:(1000 10000)'
    '--seed[the seed of the probes (default 1)]:seed:'
    '--node-limit[nodes per job (a timing run)]:nodes:'
    '--tau-only[only whether a cover on <= k - 2 classes exists]'
    '--threads[worker threads (0\: every CPU, default 1)]:threads:(0 1 4 8 16)'
    '--list[the summaries and persistent orbits, and the checkpoint]:file:_files'
    '--resume[keep the finished jobs of an interrupted --list]'
    '--all[every level-one orbit in the list]'
)
# with --gen quota
typeset -ga _lrc_jgate_quota_specs=(
    '--branch[one branch only]:branch:(a b)'
    '--sample[only the first parts of the 128 per branch]:parts:(8 16 32)'
    '--parts[these parts of the 128 per branch]:a..b or a..b/step:(0..16 16..32 0..128/16)'
    '--no-tau[no check for covers on <= k - 2 classes]'
    '--basic-cuts[the cuts of idea I9 only]'
    '--i11-cuts[the cuts of idea I11, no lookahead]'
    '--finish[the last r classes enumerated directly (default 2)]:classes:(0 1 2 3)'
    '--sym-stats[the nodes of branch A against their unit orbits]'
    '--eager-look[the gains sorted in full at every node]'
    '--look-list[the classes a node lists for its children]:classes:(0 8)'
    '--demand-min-r[the demand bound only with more classes left]:classes:'
    '--filter-min-r[the requirement filter only with more classes left (default 6)]:classes:'
    '--wcut-min-r[the weighted top-r cut from this many classes on]:classes:'
    '--wcut-rounds[its rounds of reweighting (default 1)]:rounds:({1..8})'
    '--profile[per-depth node ends, ticks and dead subtrees]'
    '--probe-demand[evaluate the full bound of Lemma D (with --profile)]:classes:'
    '(--no-qfilter)--qfilter[the quick child test at these nodes]:a..b classes left:'
    '(--qfilter)--no-qfilter[no quick child test]'
    '--qfilter-rounds[passes of the quick filter per node]:passes:(1 2 3)'
    "--lp-r[Lemma W with the dual of the covering LP]:a..b classes left:"
    '--lp-child[the LP once, its dual tests each child]:a..b classes left:'
    '--dual-r[Lemma W with carried integer weights]:a..b classes left:'
    '--dual-seed-lp[those weights seeded by the LP]'
    "--dual-plain[the ascent in the order of the bits]"
    '--dual-steps[exact subgradient steps after the ascent]:steps:'
    '--dual-study[it and the LP cut both run and tabulated]'
    '--dual-full[every gain recounted at every node]'
    '--dual-child[the weights also test each child]'
    '--cap-r[the capacity oracle of branch A]:a..b classes left:'
    '--cap-budget[its nodes per call (default 4096)]:nodes:'
    '--cap-algo[its search]:search:((plain\:"the first one" fast\:"row ANDs for the last two" dom\:"dominated classes dropped too (the default)"))'
    "--cap-no-repair[no parent's cover repaired by one class]"
    '--dead-study[dead roots searched again without one constraint]:a..b/m depths:'
    '--dead-limit[its nodes per search]:nodes:'
    '--memo-study[the repeats of dead keys counted]:a..b depths:'
    '--memo-skip[skip the repeats]:key:(exact sem cap)'
    '--memo-log2[2^n slots per table]:n:({4..28})'
    "--memo-keep[the tables kept across the parts of a thread]"
)

_lrc_prover() {
    local -a common=(
        '--show-cmd[print the equivalent command and quit]'
        '--debug[more output]'
        '(- *)'{-h,--help}'[print the help]'
    )
    # the subcommand is the first bare word; options may come before it, but here it goes first
    if (( CURRENT == 2 )); then
        _arguments $common '1:subcommand:->commands' && return
        _describe -V -t commands 'subcommand' _lrc_prover_commands
        return
    fi
    local command=${(L)words[2]}
    local -a specs=()
    local n='--n[the runners, one of them at speed 0]:runners:({4..20})'
    local p='--p[the primes]:primes, e.g. 101,103 or 29..83:'
    local threads='--threads[worker threads (0\: every CPU, default 1)]:threads:(0 1 4 8 16)'
    local list='--list[the list to write, and the checkpoint]:file:_files'
    local resume='--resume[keep the finished jobs of an interrupted --list]'
    local speeds='(1)--speeds[the speeds, named]:speeds, e.g. 1,3,4,7:'
    case $command in
        check) specs=('(--speeds)1:speeds, e.g. 1,3,4,7:' $speeds '--all[every component]') ;;
        cert) specs=('(--speeds)1:speeds, e.g. 1,3,4,7:' $speeds
            '--runner[only this runner, from 1]:runner:({1..12})' '--gap[the gap 1/k (default n)]:k:'
            '(-o --out)'{-o,--out}'[the certificate file (default\: printed)]:file:_files') ;;
        tight) specs=($n $threads '--max[the largest speed tried]:speed:'
            '(--mult --gcd-sum)--one-entry[0..n-1 with one speed replaced]'
            '(--one-entry)--mult[only sets holding a multiple of n]'
            '(--one-entry)--gcd-sum[every set with at most this gcd sum]:bound:((strict\:"the bound of Theorem S" msss\:"C(n,2)^(n-2)"))') ;;
        scan) specs=($n $threads $list $resume '--max[the largest speed]:speed:'
            '--shard[only the jobs j with j mod k = i]:i/k:(0/2 1/2)' '--all[every spectrum value]') ;;
        corpus) specs=('(-o --out)'{-o,--out}'[the dir for the certificates]:dir:_files -/'
            '--seed[the seed of the random sets (default 1)]:seed:'
            '--count[the random sets (default 200)]:count:(50 200 1000)') ;;
        check-cert) specs=('*--cert[a certificate]:certificate:_files' '*:certificate:_files') ;;
        gate) specs=($n $p $threads $list $resume
            "--chain[check Rosenfeld's bound when every modulus passed]"
            '--depth[cut the search tree into jobs here (default 2)]:depth:({1..6})'
            '--strict[the strict gate G_T]' "--plain[the paper's pruning only]"
            '--start[the root of the search]:root:((one\:"C = {1}" multiple\:"C = {k + 1}" none\:"C = {}"))'
            '--regime2[only tuples whose multiples of k + 1 miss a fiber]'
            '--enumerate[every bad covering set, counted]'
            '--show[print this many regime (ii) sets (default 8)]:count:(8 20 100)'
            '--estimate[estimate the tree and the time instead]:probes:(1000 10000)'
            '--seed[the seed of the probes (default 1)]:seed:'
            '--ps-per-unit[wall picoseconds per work unit (default 100)]:ps:') ;;
        modcover) specs=($n $p $threads $list '--max[the largest cover size (default n - 3)]:size:'
            '--min[the least cover size]' '--node-limit[nodes before a prime is undecided]:nodes:') ;;
        jgate) specs=($n $p $_lrc_jgate_specs $_lrc_jgate_quota_specs) ;;
        kind2) specs=($n $p $threads $speeds '--max[the largest height]:height:' '--all[print every set]'
            '(-o --out)'{-o,--out}'[the list to write]:file:_files') ;;
        mgate) specs=($n $p $threads $list
            '--mode[the search]:mode:((cover\:"the cover search (the default)" tuple\:"sorted tuples, counts the improper classes"))'
            '--mult[lift the improper classes (--mode tuple)]:factors, e.g. 2,3:'
            "--fiber-cut[the per-fiber cut of Lemma F]"
            '--estimate[estimate the cover tree]:probes:(1000 10000)'
            '--seed[the seed of the probes (default 1)]:seed:' '--node-limit[nodes per search]:nodes:') ;;
    esac
    words=("$words[1]" "${(@)words[3,-1]}")
    (( CURRENT-- ))
    _arguments $common $specs
}

_lrc_verify() {
    # --gate and --tight take two values; the shard, --mult and --strict go with them
    _arguments \
        '(--tight --mult --cert *)--gate[check gates]:runners:({4..20}):moduli, e.g. 101,103:' \
        '(--gate --strict --cert *)--tight[check the tight sets]:runners:({4..16}):gcd sum bound:' \
        '(--gate)--mult[--tight\: only sets holding a multiple of n]' \
        '(--tight)--strict[--gate\: the strict gate]' \
        '--shard[only this part]:i/m:(0/2 1/2)' \
        '*--cert[a certificate]:certificate:_files' \
        '--show-cmd[print the equivalent command and quit]' \
        '--debug[more output]' \
        '(- *)'{-h,--help}'[print the help]' \
        '*:certificate:_files'
}

# --- the older viewers ---------------------------------------------------------------------------

_gfx_c_viewer() {
    local -a reply specs
    case ${${words[1]:t}%.exe} in
        blackhole) specs=('(-d --debug-shaders)'{-d,--debug-shaders}'[shader debug output]') ;;
        solar_system) specs=('-r[the window size]:resolution:_gfx_resolutions' '-f[fullscreen (parsed, not done yet)]') ;;
        m2_obj_viewer) specs=('-f[the .obj file]:obj file:_files -g "*.obj"') ;;
        wmo_obj_viewer) specs=('(-f --obj-dir)'{-f,--obj-dir}'[the dir of the .obj files]:dir:_files -/') ;;
    esac
    _arguments \
        '-x[the gfx device backend]:device: _gfx_devices jkg' \
        '-w[the gfx window backend]:window:_gfx_windows' \
        '(- *)'{-h,--help}'[print the help]' $specs
}

# getopt; also the name of other projects' viewers, so only a gfx_c build
_gfx_c_view_collision() {
    local REPLY
    custom_completion_root -m $_gfx_c_project view_collision/main.c fractals/main.c || { _default "$@"; return }
    _arguments -s \
        '-x+[the gfx device backend]:device: _gfx_devices jkg' \
        '-w+[the gfx window backend]:window:_gfx_windows' \
        '-W+[the window width]:pixels:(1280 1920)' \
        '-H+[the window height]:pixels:(800 1080)' \
        '(- *)-h[print the help]' \
        '*:collision file or dir:_files'
}

custom_completion_register _fractals fractals
custom_completion_register _fiber_optics fiber_optics
custom_completion_register _planet_descent planet_descent
custom_completion_register _dobsonian dobsonian
custom_completion_register _lonely_runner lonely_runner
custom_completion_register _lrc_prover lrc_prover
custom_completion_register _lrc_verify lrc_verify
custom_completion_register _gfx_c_test_group fractals_tests fiber_optics_tests planet_descent_tests \
    dobsonian_tests lonely_runner_tests
custom_completion_register _gfx_c_viewer blackhole solar_system m2_obj_viewer wmo_obj_viewer
custom_completion_register _gfx_c_view_collision view_collision
