# List available recipes
[default]
default:
    @{{quote(just_executable())}} --justfile {{quote(justfile())}} --list --list-submodules
