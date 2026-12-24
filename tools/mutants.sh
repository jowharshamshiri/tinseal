#!/bin/bash
# Copyright 2026 The tinseal contributors
# SPDX-License-Identifier: Apache-2.0

# Shows that tinseal's tests find defects: breaks one thing in each of many copies of the can, and checks that the test
# named for it fails. The copies are packages of one build, which runs JOBS actions at a time (default 4).
#
#   tools/mutants.sh WORK [NAME...]
#
# WORK, which must not exist, gets the copies and the logs. NAMEs run only those mutants. The tests run with proofs off,
# since few contracts speak of a result and the proofs would accept most of these defects.

set -euo pipefail
root=$(dirname "$(dirname "$(realpath "$0")")")
[ $# -ge 1 ] || { echo "usage: $0 WORK [NAME...]" >&2; exit 2; }
[ ! -e "$1" ] || { echo "error: $1 exists" >&2; exit 1; }
mkdir -p "$1"
work=$(realpath "$1")
shift
only=" $* "
names=()
tests=()

# copy NAME: a package with the can's code, whose proofs are off.
copy() {
  mkdir "$work/$1"
  cp -r "$root/src" "$root/specs" "$root/proofs" "$work/$1/"
  sed -E 's/^(rattle_library|rattle_test)\($/&\n    proved = False,/' "$root/BUILD.bazel" > "$work/$1/BUILD.bazel"
}

# mutant NAME TEST FILE OLD NEW: OLD must be in FILE exactly once.
mutant() {
  local name=$1 test=$2 file=$3 old=$4 new=$5 source rest
  source=$(cat "$root/src/$file"; echo .)
  source=${source%.}
  rest=${source#*"$old"}
  [ "$rest" != "$source" ] || { echo "error: $name: $file has no such text" >&2; exit 1; }
  [ "${rest#*"$old"}" = "$rest" ] || { echo "error: $name: $file has that text more than once" >&2; exit 1; }
  grep -F "fn $test()" "$root/src/tests.rt" > /dev/null || { echo "error: $name: there is no test $test" >&2; exit 1; }
  [ "$only" = "  " ] || [[ $only == *" $name "* ]] || return 0
  names+=("$name")
  tests+=("$test")
  copy "$name"
  printf '%s' "${source/"$old"/"$new"}" > "$work/$name/src/$file"
}

cp "$root/MODULE.bazel" "$work/"
copy unbroken

# Which hashes count.
mutant weakest section_3_3_4_the_strongest_algorithm_alone_counts read.rt 'hash.algorithm().digest_len() > algorithm.digest_len()' 'hash.algorithm().digest_len() < algorithm.digest_len()'
mutant first-algorithm section_3_3_4_the_strongest_algorithm_alone_counts read.rt 'hash.algorithm().digest_len() > algorithm.digest_len()' 'false'
mutant several-pass section_3_3_5_any_hash_of_the_strongest_algorithm_may_match check.rt 'let (algorithm, digest) = hasher.end();' 'let (algorithm, digest) = hasher.end();
        if self.wanted.len() > 1 {
            return Ok(algorithm);
        }'
mutant other-algorithms section_3_3_4_the_strongest_algorithm_alone_counts read.rt 'integrity.hashes.len() == 0' 'integrity.hashes.len() == 0 || integrity.hashes.len() == 3'
mutant first-hash section_3_3_5_any_hash_of_the_strongest_algorithm_may_match check.rt 'if let Some(digest) = hash.digest() {' 'if wanted.len() > 0 {
                    continue;
                }
                if let Some(digest) = hash.digest() {'
mutant last-hash section_3_3_5_any_hash_of_the_strongest_algorithm_may_match check.rt 'if let Some(digest) = hash.digest() {' 'wanted.clear();
                if let Some(digest) = hash.digest() {'

# What must not pass.
mutant no-hash-passes section_3_3_5_without_a_hash_nothing_passes check.rt 'return Err(CheckError::NoHash) };
        let' 'return Ok(Algorithm::Sha256) };
        let'
mutant mismatch-passes hashes_are_those_that_other_implementations_make check.rt '        Err(CheckError::Mismatch)
    }' '        Ok(algorithm)
    }'
mutant undecodable-no-hash a_digest_of_another_length_matches_nothing_and_still_counts check.rt 'Checker { hasher: Some(Hasher::new(strongest)), wanted }' 'Checker { hasher: if wanted.len() == 0 { None } else { Some(Hasher::new(strongest)) }, wanted }'
mutant undecodable-left-out a_digest_of_another_length_matches_nothing_and_still_counts read.rt 'if let Read::Hash(hash) = read(item) {
                integrity.push(hash);' 'if let Read::Hash(hash) = read(item) {
                if hash.digest().is_none() {
                    continue;
                }
                integrity.push(hash);'
mutant any-length a_digest_of_another_length_matches_nothing_and_still_counts hash.rt 'Ok(digest) if digest.len() == self.algorithm.digest_len() => Some(digest),' 'Ok(digest) => Some(digest),'
mutant at-most-length a_digest_of_another_length_matches_nothing_and_still_counts hash.rt 'digest.len() == self.algorithm' 'digest.len() <= self.algorithm'
mutant unused-bits wrong_base64_does_not_pass hash.rt 'match basilisk::STANDARD_NO_PAD.decode(&digits)' 'match basilisk::decode_forgiving(&digits)'
mutant any-padding wrong_base64_does_not_pass hash.rt 'if padding > 0 && (padding > 2 || digits.len() % 4 + padding != 4) {' 'if false {'
mutant padding-inside wrong_base64_does_not_pass read.rt '&& padding.iter().all(|&byte| byte == b'"'='"')' ''
mutant padding-three wrong_base64_does_not_pass read.rt 'padding.len() <= 2' 'padding.len() <= 3'
mutant any-character wrong_base64_does_not_pass read.rt "|| byte == b'_')" "|| byte == b'_' || byte == b'*')"
mutant no-digits section_3_3_5_without_a_hash_nothing_passes read.rt 'digits.len() > 0
        &&' 'true &&'
mutant md5 section_3_3_5_without_a_hash_nothing_passes hash.rt 'name.eq_ignore_ascii_case(b"sha256")' 'name.eq_ignore_ascii_case(b"sha256") || name.eq_ignore_ascii_case(b"md5")'

# Reading.
mutant name-case section_3_3_3_the_algorithm_is_named_in_any_case hash.rt 'name.eq_ignore_ascii_case(b"sha256")' 'name == b"sha256"'
mutant name-start section_3_3_3_the_algorithm_is_named_in_any_case hash.rt 'name.eq_ignore_ascii_case(b"sha256")' 'name.eq_ignore_ascii_case(b"sha256") || name.starts_with(b"sha256")'
mutant spaces-alone any_ascii_whitespace_separates_hashes read.rt 'byte.is_ascii_whitespace()' "*byte == b' '"
mutant any-control any_ascii_whitespace_separates_hashes read.rt 'byte.is_ascii_whitespace()' '*byte <= 32'
mutant url-minus base64url_and_missing_padding_are_the_same_digest hash.rt "b'-' => digits.push(b'+')," "b'-' => digits.push(b'/'),"
mutant url-underscore base64url_and_missing_padding_are_the_same_digest hash.rt "b'_' => digits.push(b'/')," "b'_' => digits.push(b'+'),"
mutant needs-padding base64url_and_missing_padding_are_the_same_digest hash.rt 'if padding > 0 && (padding > 2' 'if digits.len() % 4 != 0 && (padding > 2'
mutant options-in-value section_3_1_options_change_no_verdict read.rt "let expression = before(item, b'?');" 'let expression = item;'
mutant options-any section_3_1_options_change_no_verdict read.rt 'if !item.iter().all(|byte| byte.is_ascii_graphic()) {' 'if false {'
mutant first-item-alone section_3_1_options_change_no_verdict read.rt 'if let Read::Hash(hash) = read(item) {
                integrity.push(hash);' 'if let Read::Hash(hash) = read(item) {
                integrity.push(hash);
                break;'

# The strict reading.
mutant strict-empty the_strict_reading_says_what_is_wrong_and_where read.rt 'if integrity.hashes.len() == 0 {' 'if false {'
mutant strict-unknown the_strict_reading_says_what_is_wrong_and_where read.rt 'Read::Unknown => return Err(IntegrityError::UnknownAlgorithm { at: *at }),' 'Read::Unknown => continue,'
mutant strict-digest a_digest_of_another_length_matches_nothing_and_still_counts read.rt 'Read::Hash(hash) if hash.digest().is_some() => hash,' 'Read::Hash(hash) => hash,'
mutant position the_strict_reading_says_what_is_wrong_and_where read.rt 'at = at.saturating_add(item.len()).saturating_add(1);' 'at = at.saturating_add(item.len());'

# Writing, and pieces.
mutant written-between what_is_made_is_read_again read.rt 'f.write_str(" ")?;' 'f.write_str(",")?;'
mutant written-first what_is_made_is_read_again read.rt 'let mut is_first = true;' 'let mut is_first = false;'
mutant made-unpadded hashes_are_those_that_other_implementations_make hash.rt 'basilisk::STANDARD.encode(&digest)' 'basilisk::STANDARD_NO_PAD.encode(&digest)'
mutant made-by-another hashes_are_those_that_other_implementations_make hash.rt '(Algorithm::Sha384, hasher.finish().to_vec())' '(Algorithm::Sha256, hasher.finish().to_vec())'
mutant piece-lost pieces_give_what_the_whole_gives check.rt '            hasher.update(data);' '            if data.len() != 1 {
                hasher.update(data);
            }'
mutant message errors_say_what_is_wrong_without_the_input check.rt '"there is no hash to check the data against"' '"no hash"'

[ ${#names[@]} -gt 0 ] || { echo "error: no mutant has such a name" >&2; exit 1; }
status=0
(cd "$work" && "$root/tools/bazel.sh" test --keep_going --jobs="${JOBS:-4}" --test_output=errors //...) > "$work/build.log" 2>&1 || status=$?
(cd "$work" && "$root/tools/bazel.sh" shutdown)
log_of() { echo "$work/bazel-testlogs/$1/tinseal_test/test.log"; }

# Without a defect every test has to pass, or a failure would say nothing. Bazel's status is 3 when only tests fail.
[ "$status" = 3 ] || { echo "error: the build ended with $status and not with failed tests: see $work/build.log" >&2; exit 1; }
grep -E '^//unbroken:tinseal_test .*PASSED' "$work/build.log" > /dev/null ||
  { echo "error: the tests do not pass on the code as it is: see $work/build.log" >&2; exit 1; }

missed=0
for i in "${!names[@]}"; do
  name=${names[i]}
  test=${tests[i]}
  if grep -E "$test.*(FAILED|failed)|(FAILED|failed).*$test" "$(log_of "$name")" > /dev/null; then
    echo "found   $name: the test $test fails"
  else
    echo "MISSED  $name: the test $test does not fail: see $(log_of "$name")"
    missed=1
  fi
done
[ $missed = 0 ] || exit 1
echo "every defect was found: ${#names[@]}"
