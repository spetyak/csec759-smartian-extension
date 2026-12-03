#!/usr/bin/env bash
set -u

OUTFILE="environment_system_metadata.txt"

{
    echo "=== Date Captured ==="
    date -u +"%Y-%m-%dT%H:%M:%S%z"

    echo -e "\n=== OS ==="
    uname -a
    cat /etc/os-release 2>/dev/null

    echo -e "\n=== CPU ==="
    lscpu 2>/dev/null || cat /proc/cpuinfo

    echo -e "\n=== Memory ==="
    free -h

    echo -e "\n=== Kernel ==="
    uname -r

    echo -e "\n=== Compilers/Interpreters ==="
    echo "--- gcc ---";     gcc --version 2>/dev/null
    echo "--- clang ---";   clang --version 2>/dev/null
    echo "--- ocaml ---";   ocaml --version 2>/dev/null
    echo "--- opam ---";    opam --version 2>/dev/null
    echo "--- python3 ---"; python3 --version 2>/dev/null
    echo "--- rustc ---";   rustc --version 2>/dev/null
    echo "--- llvm ---";    llvm-config --version 2>/dev/null

    echo -e "\n=== Disk/Filesystem ==="
    df -h .

    echo "\n=== Docker Version ==="
    docker version

    echo "\n=== Smartian Artifact Base Commit ==="
    git -C ~/Smartian-Artifact log -1

    echo "\n=== Smartian Tool Base Commit ==="
    git -C ~/Smartian log -1

    echo "\n=== Smartian Tool Files Changed ==="
    git -C ~/Smartian status --short

} > "$OUTFILE"

echo "System metadata written to $OUTFILE"

