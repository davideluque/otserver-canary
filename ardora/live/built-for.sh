#!/bin/bash
# The processor type a program was built for, as `uname -m` calls it, from the program's own header: built-for.sh <program>
case $(od -An -tu2 -j18 -N2 "$1" | tr -d ' ') in 183) echo aarch64 ;; 62) echo x86_64 ;; *) echo "unknown" ;; esac
