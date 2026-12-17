import "default.just"

[working-directory: justfile_directory()]
patch:
    @cargo release version patch --execute

[working-directory: justfile_directory()]
minor:
    @cargo release version minor --execute

[working-directory: justfile_directory()]
major:
    @cargo release version major --execute
