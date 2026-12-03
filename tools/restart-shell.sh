#!/bin/sh
# Dev helper (run on the VM after `bash provision.sh 30`): restart the shell
# lock-safely using the installed script.
exec sh /usr/local/share/myshell/scripts/restart-shell.sh
