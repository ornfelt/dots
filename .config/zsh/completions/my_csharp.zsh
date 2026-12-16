# The command line programs of {code_root_dir}/dev/cs/my_csharp (CmakeHelper, DbHelper and
# ScriptHelper have csharp_helpers.zsh): their exes and dotnet run, the options read from each one's
# own parser (_csargs.zsh), so this file only has what the parser does not say.
#
#   2026/sv: AddressServiceTester, ProviderLogStats, InternalServiceAuthTester, MerchantServiceTester,
#            PaymentTypeTermsTester, CoreNsbEventDump, PersonServiceTester
#   NugetTesting: PostOfficeDbTests, PostOfficeNoteStats, PopulateBrokenUgCsvWithOrders
#   CreditedRowsBench, SqlMiniLsp, MerchantEnrichment, Testing/api_test/<server>
#   the python scripts next to them
#
#   MerchantServiceTester --test <Tab>       the test names, off the Tests dir
#   InternalServiceAuthTester -c <Tab>       the controllers of its endpoint catalog
#   PopulateBrokenUgCsvWithOrders <Tab>      the presets in Program.cs

typeset -g _my_csharp_dir=dev/cs/my_csharp

# <dir in the repo> <its csproj> <the parser's source> [<what _cs_argparse takes>...]
_my_csharp_args() {
    local REPLY root
    custom_completion_root $_my_csharp_dir/$1 $2 || return 1
    root=$REPLY
    [[ -r $root/$3 ]] || return 1
    _cs_argparse -f $root/$3 "${(@)@[4,-1]}"
}

# --- 2026/sv -------------------------------------------------------------------------------------

_my_csharp_tests() { _cs_comma_strings Name test $root/Tests/*.cs(N) }
_my_csharp_categories() { _cs_comma_strings Category category $root/Tests/*.cs(N) }
_my_csharp_envs() { _cs_strings KnownEnvironments environment $root/Infrastructure/EnvSettings.cs(N) }

_my_csharp_as() {
    _my_csharp_args 2026/sv/as AddressServiceTester.csproj Cli/ArgParser.cs \
        --test=_my_csharp_tests --skip=_my_csharp_tests --category=_my_csharp_categories
}

_my_csharp_ecl() {
    _my_csharp_args 2026/sv/ecl ProviderLogStats.csproj Cli/ArgParser.cs \
        -a '1:environment:(local dev test stage prod)' \
        --provider=_my_csharp_ecl_providers '--country=(any SE)' '--company=(yes no any)' \
        '--xml-key=(none term=id group=id)'
}

_my_csharp_ecl_providers_read() {
    local line
    reply=()
    for line in ${(f)"$(<$1)"}; do
        [[ $line == *const\ string*\"* ]] && reply+=(${${line#*\"}%%\"*})
    done
}

_my_csharp_ecl_providers() {
    local -a reply
    local file=$root/Data/Providers.cs
    [[ -r $file ]] || return 1
    custom_completion_cached "my_csharp providers $file" $file -- _my_csharp_ecl_providers_read $file
    _cs_comma_values $reply
}

# reply = the controllers (1) or the actions (2) of the calls that build the catalog:
# Get("Controller", "Action", ...)
_my_csharp_endpoints_read() {
    local line
    local -a match mbegin mend
    reply=()
    for line in ${(f)"$(<$2)"}; do
        [[ $line =~ '(Get|Body|Write)\("([A-Za-z0-9]+)", "([A-Za-z0-9]+)"' ]] && reply+=($match[$1+1])
    done
    reply=(${(u)reply})
}

_my_csharp_endpoints() {
    local -a reply
    local file=$root/Endpoints/EndpointCatalog.cs
    [[ -r $file ]] || return 1
    custom_completion_cached "my_csharp endpoints $1 $file" $file -- _my_csharp_endpoints_read $1 $file
    _cs_comma_values $reply
}

typeset -g _my_csharp_is_envs='(local dev test uat stage prod demo)'

_my_csharp_is() {
    _my_csharp_args 2026/sv/is InternalServiceAuthTester.csproj Cli/ArgParser.cs \
        -a "(-e --env --environment)1:environment or url:$_my_csharp_is_envs" \
        --env=$_my_csharp_is_envs '--controller=_my_csharp_endpoints 1' '--endpoint=_my_csharp_endpoints 2'
}

_my_csharp_ms_get() {
    (( ${words[(I)get]} )) || return 1
    case $words[CURRENT-1] in
        get) _wanted targets expl 'what to get' compadd -- merchant store channel swagger ;;
        merchant) _message 'organisation number' ;;
        store|channel|saleschannel) _message 'checkout merchant id' ;;
    esac
}

_my_csharp_ms_first() {
    _alternative 'environments:environment:_my_csharp_envs' 'commands:command:(get)'
}

_my_csharp_ms_second() {
    if [[ ${words[(r)get]} == get ]]; then
        _my_csharp_ms_get
    else
        _wanted commands expl 'command' compadd -- get
    fi
}

_my_csharp_ms() {
    _my_csharp_args 2026/sv/ms MerchantServiceTester.csproj Cli/ArgParser.cs \
        -a '1:environment or url:_my_csharp_ms_first' -a '2:command:_my_csharp_ms_second' \
        -a '*:what to get:_my_csharp_ms_get' \
        --env=_my_csharp_envs --db-env=_my_csharp_envs --test=_my_csharp_tests --skip=_my_csharp_tests
}

_my_csharp_pt() {
    _my_csharp_args 2026/sv/pt PaymentTypeTermsTester.csproj Cli/ArgParser.cs \
        -a '(-e --env --environment)1:environment or url:_my_csharp_envs' \
        '--wcf-path=(InternalService.svc/backward)' --test=_my_csharp_tests --skip=_my_csharp_tests
}

_my_csharp_nsb() {
    _my_csharp_args 2026/sv/nsb CoreNsbEventDump.csproj Options.cs \
        -a '(-e --env)1:environment:(local dev test uat stage prod)'
}

_my_csharp_ps() {
    _my_csharp_args 2026/sv/ps/AddressService.SparIntegrationTests PersonServiceTester.csproj TestConfig.cs \
        '--env=(local dev test uat stage)'
}

# --- NugetTesting and the others -----------------------------------------------------------------

_my_csharp_post_office_db() {
    _my_csharp_args NugetTesting/PostOfficeDbTests PostOfficeDbTests.csproj Program.cs \
        -a '1:<client>-<invoice>: '
}

_my_csharp_sections() { _cs_comma_strings AllSections section $root/Options.cs }

_my_csharp_post_office_stats() {
    _my_csharp_args NugetTesting/PostOfficeNoteStats PostOfficeNoteStats.csproj Options.cs \
        '--lookback=(1y 2y 6m 8w 90d)' '--country=(SE all)' --sections=_my_csharp_sections
}

_my_csharp_broken_ug() {
    local REPLY root
    custom_completion_root $_my_csharp_dir/NugetTesting/PopulateBrokenUgCsvWithOrders \
        PopulateBrokenUgCsvWithOrders.csproj || return 1
    root=$REPLY
    _arguments '1:preset: _cs_strings Key preset $root/Program.cs'
}

_my_csharp_credited_rows() {
    _my_csharp_args CreditedRowsBench CreditedRowsBench.csproj Program.cs
}

_my_csharp_sql_lsp() {
    _my_csharp_args SqlMiniLsp SqlMiniLsp.csproj Program.cs \
        '--db=(mssql mysql sqlite)'
}

_my_csharp_enrichment() {
    _my_csharp_args MerchantEnrichment/MerchantEnrichment MerchantEnrichment.csproj Program.cs
}

# one per server, the same options in each
_my_csharp_api_test() {
    _my_csharp_args Testing/api_test/acore api_test.csproj Program.cs \
        -a '(-u --url)1:server url:' '--data=_files -/'
}

_my_csharp_launch() {
    _gfx_projects_launch \
        'dotnet|AddressServiceTester.csproj|/2026/sv/as|_my_csharp_as' \
        'dotnet|ProviderLogStats.csproj|/2026/sv/ecl|_my_csharp_ecl' \
        'dotnet|InternalServiceAuthTester.csproj|/2026/sv/is|_my_csharp_is' \
        'dotnet|MerchantServiceTester.csproj|/2026/sv/ms|_my_csharp_ms' \
        'dotnet|PaymentTypeTermsTester.csproj|/2026/sv/pt|_my_csharp_pt' \
        'dotnet|CoreNsbEventDump.csproj|/2026/sv/nsb|_my_csharp_nsb' \
        'dotnet|PersonServiceTester.csproj|/AddressService.SparIntegrationTests|_my_csharp_ps' \
        'dotnet|PostOfficeDbTests.csproj|/PostOfficeDbTests|_my_csharp_post_office_db' \
        'dotnet|PostOfficeNoteStats.csproj|/PostOfficeNoteStats|_my_csharp_post_office_stats' \
        'dotnet|PopulateBrokenUgCsvWithOrders.csproj|/PopulateBrokenUgCsvWithOrders|_my_csharp_broken_ug' \
        'dotnet|CreditedRowsBench.csproj|/CreditedRowsBench|_my_csharp_credited_rows' \
        'dotnet|SqlMiniLsp.csproj|/SqlMiniLsp|_my_csharp_sql_lsp' \
        'dotnet|MerchantEnrichment.csproj|/MerchantEnrichment|_my_csharp_enrichment' \
        "dotnet|api_test.csproj|/api_test/"{acore,acore-cs,mangos-tbc,mangos-tbc-cs,vmangos,vmangos-cs}"|_my_csharp_api_test"
}
custom_completion_launcher _my_csharp_launch dotnet

custom_completion_register _my_csharp_as AddressServiceTester
custom_completion_register _my_csharp_ecl ProviderLogStats
custom_completion_register _my_csharp_is InternalServiceAuthTester
custom_completion_register _my_csharp_ms MerchantServiceTester
custom_completion_register _my_csharp_pt PaymentTypeTermsTester
custom_completion_register _my_csharp_nsb CoreNsbEventDump
custom_completion_register _my_csharp_ps PersonServiceTester
custom_completion_register _my_csharp_post_office_db PostOfficeDbTests
custom_completion_register _my_csharp_post_office_stats PostOfficeNoteStats
custom_completion_register _my_csharp_broken_ug PopulateBrokenUgCsvWithOrders
custom_completion_register _my_csharp_credited_rows CreditedRowsBench
custom_completion_register _my_csharp_sql_lsp SqlMiniLsp
custom_completion_register _my_csharp_enrichment MerchantEnrichment
custom_completion_register _my_csharp_api_test api_test

# --- the python scripts --------------------------------------------------------------------------

_my_csharp_filter_xml() { _py_argparse '--path=_files -g "*.xml"' --out-dir='_files -/' }
_my_csharp_kyc() { _py_argparse --json='_files -g "*.json"' --csv='_files -g "*.csv"' --missing-out=_files }
_my_csharp_inactive() { _py_argparse --csv='_files -g "*.csv"' }

custom_completion_script _my_csharp_filter_xml StorageGridVerify/filter_transmonit_xml.py
custom_completion_script _my_csharp_kyc TestingEF/scripts/check_kyc_ids.py TestingEF/scripts/kyc_export_stats.py
custom_completion_script _my_csharp_inactive NugetTesting/verify_inactive_merchants_list.py
custom_completion_script _py_argparse Solace/check_solace.py ScriptHelper/restore_no_real_changes.py
