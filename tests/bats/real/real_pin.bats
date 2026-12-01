#!/usr/bin/env bats
# Real pin tests (network, run via `just test-real`).
#
# Unit tests (tests/bats/pin.bats) cover abbreviated pins against local
# fixtures. This verifies a real host resolves one through a commits-only fetch.

load ../helpers/common

AUTOSUGGEST_2024=11d17e7fea9fba8067f992b3d95e884c20a4069c

setup() {
  antidote_common_setup
  SESSION_SETUP=t_setup_real
}

@test "a short pin resolves against a real GitHub repo" {
  run_session <<'EOS'
antidote bundle 'zsh-users/zsh-autosuggestions pin:11d17e7' &>/dev/null
dir=$ANTIDOTE_HOME/zsh-users/zsh-autosuggestions
echo "head: $(git -C $dir rev-parse HEAD)"
echo "pin: $(git -C $dir config --get antidote.pin)"
echo "filter: $(git -C $dir config --get remote.origin.partialclonefilter)"
EOS
  assert_line "head: $AUTOSUGGEST_2024"
  assert_line "pin: 11d17e7"
  assert_line "filter: tree:0"
}
