#!/usr/bin/env bats
# Pins and snapshots for a SHA-256 repo, whose commit IDs are 64 characters.

load helpers/common

setup() {
  antidote_common_setup
  antidote_test_home
  SNAP_DIR="$TESTHOME/.antidote-snapshots"
  ZSTYLES="zstyle ':antidote:snapshot' dir $SNAP_DIR
zstyle ':antidote:test:version' show-sha off
zstyle ':antidote:test:git' autostash off"
  SHADIR="$AHOME/fakegitsite.com/sha256/pinme"
  # The tagged older commit, read from the fixture remote.
  V100=$(tgit ls-remote https://fakegitsite.com/sha256/pinme refs/tags/v1.0.0 | cut -f1)
}

@test "the fixture's commit IDs are 64 characters" {
  [ "${#V100}" -eq 64 ]
}

@test "a 64-character pin checks out that commit" {
  run antidote bundle "sha256/pinme pin:$V100"
  assert_success
  run git -C "$SHADIR" rev-parse HEAD
  assert_output "$V100"
}

@test "update skips a bundle pinned to a 64-character SHA" {
  antidote bundle "sha256/pinme pin:$V100" >/dev/null
  run antidote update
  assert_success
  assert_output --partial "skipping update for pinned bundle: sha256/pinme"
}

@test "a snapshot of a SHA-256 bundle restores" {
  antidote bundle 'sha256/pinme' >/dev/null
  local expected_sha
  expected_sha=$(git -C "$SHADIR" rev-parse HEAD)
  antidote snapshot save >/dev/null
  run antidote snapshot restore "$SNAP_DIR"/snapshot-*.txt
  assert_success
  run git -C "$SHADIR" rev-parse HEAD
  assert_output "$expected_sha"
}

@test "a pin that is neither length is rejected" {
  run antidote __private__ zsh_script __bundle__ sha256/pinme pin "${V100:0:50}"
  assert_failure
  assert_output --partial "pin requires a full commit SHA (40 or 64 hex characters)"
}
