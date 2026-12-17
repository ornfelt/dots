# 1brc ({code_root_dir}/dev/x/1brc, the One Billion Row Challenge solutions): the scripts of the
# challenge's own dir (1brc/, and the copies of it in the solution dirs) that are run by hand. Their
# names are common (test.sh, evaluate.sh, cleanup.sh, ...), so only a script in a dir with the
# challenge's layout (calculate_average_*.sh and src/main/java/dev/morling/onebrc) next to it. The
# forks are the calculate_average_<fork>.sh files of that dir.
#
#   ./evaluate.sh <Tab>                 the forks, any number (evaluate_10K.sh, test_ci.sh too)
#   ./test.sh <fork> <Tab>              the samples of src/test/resources/samples
#   ./create_measurements.sh <Tab>      the row counts (create_measurements{2,3,_fast}.sh too)
#   ./create_fork.sh -s <Tab>           the fork to copy

typeset -g _onebrc_java_dir='src/main/java/dev/morling/onebrc'

# the forks of the dir; with -o, only those with a <fork>.out of a run
_onebrc_forks() {
    local dir=$_onebrc_dir
    local -a forks=($dir/calculate_average_*.sh(N:t:r))
    forks=(${forks#calculate_average_})
    if [[ $1 == -o ]]; then
        local -a outs=($dir/*.out(N:t:r))
        forks=(${forks:*outs})
    fi
    local -a used=(${words[2,CURRENT-1]})
    forks=(${forks:|used})
    _wanted forks expl 'fork' compadd -a forks
}

_onebrc_samples() {
    local -a samples=($_onebrc_dir/src/test/resources/samples/*.txt(N))
    samples=(${samples#$_onebrc_dir/})
    _alternative 'samples:sample:compadd -a samples' 'patterns:pattern:((src/test/resources/samples/\*.txt\:"every sample (the default)"))'
}

_onebrc_launch() {
    local exe=${words[1]/#(\~|\$HOME)/$HOME}
    [[ $exe == */* ]] || return 1
    local _onebrc_dir=${exe:a:h}
    [[ -d $_onebrc_dir/$_onebrc_java_dir && -n $_onebrc_dir/calculate_average_*.sh(#qN[1]) ]] || return 1
    case ${exe:t} in
        evaluate.sh|evaluate_10K.sh|test_ci.sh) _onebrc_forks ;;
        test.sh)
            _arguments '1:fork:_onebrc_forks' '2:input file pattern:_onebrc_samples' ;;
        test_all.sh)
            _arguments '1:input file pattern:_onebrc_samples' ;;
        process.sh)
            (( CURRENT == 2 )) && _onebrc_forks -o ;;
        cleanup.sh)
            (( CURRENT == 2 )) && _onebrc_forks ;;
        checkout.sh)
            (( CURRENT == 2 )) && _message -e forks '<GitHub user>:<branch>' ;;
        create_fork.sh)
            _arguments '-s[the fork to copy (default baseline)]:fork:_onebrc_forks' '1:the new fork, a GitHub user name:' ;;
        create_measurements*.sh)
            _arguments '1:rows:((1000000000\:"the challenge" 100000000\:"a tenth" 10000000 1000000))' ;;
        *) return 1 ;;
    esac
    return 0
}
custom_completion_launcher _onebrc_launch evaluate.sh evaluate_10K.sh test_ci.sh test.sh test_all.sh process.sh \
    cleanup.sh checkout.sh create_fork.sh create_measurements.sh create_measurements2.sh create_measurements3.sh \
    create_measurements_fast.sh
