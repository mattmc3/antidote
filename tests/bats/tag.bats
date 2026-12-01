#!/usr/bin/env bats
# antidote tag: annotation tests.
#
# The vertest/tagged fixture is tagged, oldest commit first: v1.0, v1.10.0,
# v1.2.0, v2.0.0-rc1, nightly (HEAD). The highest stable version, v1.10.0, is
# neither the newest tag nor HEAD.

load helpers/common

setup() {
  antidote_common_setup
  antidote_test_home
  ZSTYLES="zstyle ':antidote:test:version' show-sha off
zstyle ':antidote:test:git' autostash off"
  VERDIR="$AHOME/fakegitsite.com/vertest/tagged"
}

check_critical() {
  printf '%s\n' "$@" | antidote __private__ bundle_check_critical 2>&1
}

tag_at_head() {
  git -C "$VERDIR" describe --tags --exact-match HEAD
}

@test "tag:* clones the highest stable version, not the newest tag" {
  run antidote bundle 'vertest/tagged tag:*'
  assert_success
  run tag_at_head
  assert_output "v1.10.0"
}

@test "tag: records the range in git config" {
  antidote bundle 'vertest/tagged tag:^1' >/dev/null
  run git -C "$VERDIR" config --get antidote.tag
  assert_output "^1"
}

@test "tag:^1.2 compares numerically, so v1.10.0 beats v1.2.0" {
  antidote bundle 'vertest/tagged tag:^1.2' >/dev/null
  run tag_at_head
  assert_output "v1.10.0"
}

@test "a range with only a pre-release match fails and cleans up" {
  run antidote __private__ zsh_script __bundle__ vertest/tagged tag '^2'
  assert_failure
  assert_output --partial "no version tag matching '^2' for vertest/tagged"
  [ ! -d "$VERDIR" ]
}

@test "a repo without version tags fails with a pointer to pin and min-age" {
  run antidote __private__ zsh_script __bundle__ foo/bar tag '*'
  assert_failure
  assert_output --partial "foo/bar has no version tags"
  assert_output --partial "pin:"
  assert_output --partial "min-age"
  [ ! -d "$AHOME/fakegitsite.com/foo/bar" ]
}

@test "an unsupported range is rejected without cloning" {
  run antidote __private__ zsh_script __bundle__ vertest/tagged tag '^1.2.3.4'
  assert_failure
  assert_output --partial "unsupported tag range '^1.2.3.4'"
  assert_output --partial "*, ^N, ^N.M, or ^N.M.P"
  [ ! -d "$VERDIR" ]
}

@test "a value that is neither a tag name nor a range is rejected" {
  run antidote __private__ zsh_script __bundle__ vertest/tagged tag '~1.2'
  assert_failure
  assert_output --partial "'~1.2' is not a tag name or range"
  [ ! -d "$VERDIR" ]
}

@test "tag: with pin: on one entry is a critical error" {
  run check_critical "vertest/tagged tag:* pin:$PIN_V100"
  assert_failure
  assert_output --partial "tag: cannot be combined with pin:"
}

@test "tag: with branch: on one entry is a critical error" {
  run check_critical 'vertest/tagged tag:* branch:main'
  assert_failure
  assert_output --partial "tag: cannot be combined with branch:"
}

@test "conflicting tags for one repo are a critical error" {
  run check_critical 'vertest/tagged tag:^1' 'vertest/tagged tag:* path:x'
  assert_failure
  assert_output "# antidote: critical error on line 2: conflicting tag for 'vertest/tagged': tag:* vs tag:^1"
}

@test "an unchanged range does not move an existing clone" {
  antidote bundle 'vertest/tagged tag:*' >/dev/null
  tgit -C "$VERDIR" fetch --quiet --depth 1 origin tag v1.0
  tgit -C "$VERDIR" checkout --quiet v1.0
  antidote bundle 'vertest/tagged tag:*' >/dev/null
  run tag_at_head
  assert_output "v1.0"
}

@test "a changed range resolves again" {
  antidote bundle 'vertest/tagged tag:^1' >/dev/null
  tgit -C "$VERDIR" fetch --quiet --depth 1 origin tag v1.0
  tgit -C "$VERDIR" checkout --quiet v1.0
  antidote bundle 'vertest/tagged tag:*' >/dev/null
  run tag_at_head
  assert_output "v1.10.0"
  run git -C "$VERDIR" config --get antidote.tag
  assert_output "*"
}

@test "removing tag: clears git config and returns to a branch" {
  antidote bundle 'vertest/tagged tag:*' >/dev/null
  antidote bundle 'vertest/tagged' >/dev/null
  run git -C "$VERDIR" config --get antidote.tag
  assert_failure 1
  run git -C "$VERDIR" rev-parse --abbrev-ref HEAD
  assert_output "main"
}

# Put the clone back on v1.0, as if it were bundled before v1.10.0 existed.
roll_back_to_v1_0() {
  tgit -C "$VERDIR" fetch --quiet --depth 1 origin tag v1.0
  tgit -C "$VERDIR" checkout --quiet v1.0
}

@test "update moves a tag: range bundle to the highest matching tag" {
  antidote bundle 'vertest/tagged tag:*' >/dev/null
  roll_back_to_v1_0
  run antidote update
  assert_success
  assert_output --partial "updated: vertest/tagged v1.0 -> v1.10.0"
  run tag_at_head
  assert_output "v1.10.0"
}

@test "dry run reports a newer tag without moving" {
  antidote bundle 'vertest/tagged tag:*' >/dev/null
  roll_back_to_v1_0
  run antidote update -n
  assert_success
  assert_output --partial "update available: vertest/tagged v1.0 -> v1.10.0"
  run tag_at_head
  assert_output "v1.0"
}

@test "update leaves a tag: range bundle on its highest tag alone" {
  antidote bundle 'vertest/tagged tag:*' >/dev/null
  run antidote update
  assert_success
  refute_output --partial "updated: vertest/tagged"
  run tag_at_head
  assert_output "v1.10.0"
}

@test "update notes, rather than fails, when no tag matches anymore" {
  antidote bundle 'vertest/tagged tag:*' >/dev/null
  tgit -C "$VERDIR" config antidote.tag '^2'
  run antidote update
  assert_success
  assert_output --partial "no version tag matching '^2' for vertest/tagged"
  refute_output --partial "update failed"
  run tag_at_head
  assert_output "v1.10.0"
}

@test "list --long shows the range and the tag checked out" {
  antidote bundle 'vertest/tagged tag:^1' &>/dev/null
  run antidote list --long
  assert_output --partial "Tag:    ^1 (v1.10.0)"
}

@test "list --jsonl includes the tag and tag_ref fields" {
  antidote bundle 'vertest/tagged tag:^1' &>/dev/null
  run antidote list --jsonl
  assert_output --partial '"tag":"^1","tag_ref":"v1.10.0"'
}

@test "a preset tag: reaches later entries for the repo" {
  run antidote bundle 'preset:vertest/tagged tag:*
vertest/tagged'
  assert_success
  run tag_at_head
  assert_output "v1.10.0"
}

@test "an exact tag: clones that tag and records it" {
  antidote bundle 'vertest/tagged tag:v1.2.0' >/dev/null
  run tag_at_head
  assert_output "v1.2.0"
  run git -C "$VERDIR" config --get antidote.tag
  assert_output "v1.2.0"
}

@test "update skips a bundle held at an exact tag" {
  antidote bundle 'vertest/tagged tag:v1.2.0' >/dev/null
  run antidote update
  assert_success
  assert_output --partial "skipping update for tagged bundle: vertest/tagged (at v1.2.0)"
  run tag_at_head
  assert_output "v1.2.0"
}

@test "list --long shows an exact tag without a resolved tag" {
  antidote bundle 'vertest/tagged tag:v1.2.0' &>/dev/null
  run antidote list --long
  assert_output --partial "Tag:    v1.2.0"
  refute_output --partial "Tag:    v1.2.0 ("
}

@test "a missing exact tag fails and cleans up the clone" {
  run antidote __private__ zsh_script __bundle__ vertest/tagged tag v9.9.9
  assert_failure
  [ ! -d "$VERDIR" ]
}

@test "a tag: bundle among several is cloned at its tag, not the branch" {
  run antidote bundle 'vertest/tagged tag:*
foo/bar'
  assert_success
  run tag_at_head
  assert_output "v1.10.0"
  # A clone that started on the default branch would still have it.
  run git -C "$VERDIR" branch --list main
  assert_output ""
}

@test "update recompiles a tag: bundle that did not move" {
  ZSTYLES+="
zstyle ':antidote:bundle:vertest/tagged' zcompile yes"
  # A lone new bundle clones after the zcompile pass, so bundle it twice.
  antidote bundle 'vertest/tagged tag:*' >/dev/null
  antidote bundle 'vertest/tagged tag:*' >/dev/null
  [ -n "$(ls "$VERDIR"/*.zwc 2>/dev/null)" ]
  run antidote update
  assert_success
  [ -n "$(ls "$VERDIR"/*.zwc 2>/dev/null)" ]
}
