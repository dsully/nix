# Shadows the vendor completion to drop justfile variable overrides (`NAME=`).
complete -k --exclusive just -a '(JUST_COMPLETE=fish just -- (commandline --current-process --tokenize --cut-at-cursor) (commandline --current-token) | string match -rv "^[A-Za-z_][\w-]*=\$")'
