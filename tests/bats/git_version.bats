#!/usr/bin/env bats
# antidote 2.4 needs git 2.29 or newer. A fake git reports the version under
# test and passes every other command to the real git.

load helpers/common

setup() {
  antidote_common_setup
  antidote_test_home
  FOOBAR="$AHOME/fakegitsite.com/foo/bar"
}

# usage: use_git_reporting "<git --version output>"
use_git_reporting() {
  local fake="$BATS_TEST_TMPDIR/fakegit"
  cat > "$fake" <<EOF
#!/bin/sh
[ "\$1" = --version ] && { echo '$1'; exit 0; }
exec git "\$@"
EOF
  chmod +x "$fake"
  ZSTYLES="zstyle ':antidote:git' cmd $fake"
}

@test "git older than 2.29 stops with upgrade advice" {
  use_git_reporting "git version 2.28.0"
  run antidote bundle foo/bar
  assert_failure
  assert_output --partial "antidote: error: this antidote needs git 2.29 or newer, found 2.28.0"
  assert_output --partial "checkout v2.3.0"
  [ ! -d "$FOOBAR" ]
}

@test "git 2.29 is enough" {
  use_git_reporting "git version 2.29.0"
  run antidote bundle foo/bar
  assert_success
  [ -d "$FOOBAR" ]
}

@test "a vendor suffix on the version still parses" {
  use_git_reporting "git version 2.54.0 (Apple Git-157)"
  run antidote bundle foo/bar
  assert_success
}

@test "the advice is printed once, not per git call" {
  use_git_reporting "git version 2.17.0"
  run antidote bundle 'foo/bar
foo/baz'
  assert_failure
  [ "$(grep -c 'needs git 2.29 or newer' <<<"$output")" -eq 1 ]
}

@test "bundling an existing clone does not run the version check" {
  antidote bundle foo/bar >/dev/null 2>&1
  use_git_reporting "git version 2.17.0"
  run antidote bundle foo/bar
  assert_success
  refute_output --partial "needs git 2.29"
}

@test "applying a new pin to an existing clone still checks" {
  antidote bundle pintest/pinme >/dev/null 2>&1
  use_git_reporting "git version 2.17.0"
  run antidote bundle "pintest/pinme pin:$PIN_V100"
  assert_failure
  assert_output --partial "needs git 2.29 or newer"
}
