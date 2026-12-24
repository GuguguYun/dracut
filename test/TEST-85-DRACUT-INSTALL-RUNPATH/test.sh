#!/usr/bin/env bash
# This file is part of dracut.
# SPDX-License-Identifier: GPL-2.0-or-later
set -eu

# shellcheck disable=SC2034
TEST_DESCRIPTION="dracut-install R(UN)PATH expansion"

test_check() {
    require_binaries_for_test cc dracut-install
}

test_setup() {
    mkdir -p "$TESTDIR/app/lib" "$TESTDIR/app/lib64"
    echo 'int foo(void) { return 0; }' > "$TESTDIR/foo.c"
    echo 'int foo(void); int main(void) { return foo(); }' > "$TESTDIR/main.c"
    cc -shared -fPIC -Wl,-soname,libfoo.so.1 -o "$TESTDIR/libfoo.so.1" "$TESTDIR/foo.c"
    # $LIB is lib or lib64, depending on the ELF class
    cp "$TESTDIR/libfoo.so.1" "$TESTDIR/app/lib/"
    cp "$TESTDIR/libfoo.so.1" "$TESTDIR/app/lib64/"
}

n=0
failed=0

# Link a program in $TESTDIR/app against libfoo.so.1 with the given R(UN)PATH,
# install it with dracut-install and check whether the library was found
# (expect = found) or not (expect = missing). libfoo.so.1 is only in
# $TESTDIR/app/lib and $TESTDIR/app/lib64.
check_runpath() {
    local expect="$1" runpath="$2" prog dest ret=0 got

    n=$((n + 1))
    prog="$TESTDIR/app/prog$n"
    dest="$TESTDIR/dest$n"
    cc -o "$prog" "$TESTDIR/main.c" "$TESTDIR/libfoo.so.1" -Wl,-rpath,"$runpath"
    mkdir -p "$dest"

    dracut-install -D "$dest" -l "$prog" || ret=$?
    if [[ $ret == 0 ]] && [[ -n "$(find "$dest" -name libfoo.so.1)" ]]; then
        got=found
    elif [[ $ret != 0 ]] && [[ -z "$(find "$dest" -name libfoo.so.1)" ]]; then
        got=missing
    else
        got="exit code $ret, installed: $(find "$dest" -name libfoo.so.1)"
    fi

    if [[ $got == "$expect" ]]; then
        echo "OK: $runpath: libfoo.so.1 $got"
    else
        echo "FAILED: $runpath: expected libfoo.so.1 $expect, got $got"
        failed=$((failed + 1))
    fi
}

test_run() {
    # The variables are for the dynamic linker, not for the shell.
    # shellcheck disable=SC2016
    {
        check_runpath found '$ORIGIN/lib'
        check_runpath found '${ORIGIN}/lib'
        check_runpath found '$ORIGIN/${LIB}'
        check_runpath found '${ORIGIN}/none:${ORIGIN}/lib'
        # ld.so only expands whole variable names
        check_runpath missing '$ORI/lib'
    }
    return "$failed"
}

# shellcheck disable=SC1090
. "$testdir"/test-functions
