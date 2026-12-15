# pkg_helper.py ({my_notes_path}/scripts), .pkg: print the package update / install commands of the
# project in the cwd. Its args pick the sections (a project can have several).
#
#   pkg.sh <Tab>                    npm, cargo, dotnet, ...

_pkg_helper() {
    _arguments '*:section:((npm\:"package.json (node, yarn, pnpm, js, ts)" cargo\:"Cargo.toml (rust)" dotnet\:".csproj (csharp, cs, nuget)" pip\:"requirements.txt (python, py)" pyproject\:"pyproject.toml (poetry, uv, hatch, pdm)" maven\:"pom.xml (java, mvn)" gradle\:"build.gradle (java, kotlin)" go\:"go.mod (golang)" lua\:".rockspec (luarocks)"))'
}

custom_completion_script _pkg_helper my_scripts/2025/pkg.sh scripts/pkg_helper.py
