# tinseal

Integrity strings such as `sha384-...` for Rattle programs (W3C Subresource Integrity): read, written, made from data, and
data checked against them, whole or in pieces. A check never passes for want of a hash.

```rattle
use tinseal::Integrity;

/// Whether `data` is what its publisher's integrity string says.
pub fn is_intact(data: &[u8], published: &str) -> bool {
    match Integrity::parse(published.as_bytes()) {
        Ok(integrity) => integrity.check(data).is_ok(),
        Err(_) => false,
    }
}
```

## Interface

```rattle
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Algorithm { Sha256, Sha384, Sha512 }

impl Algorithm {
    pub fn name(self) -> &'static str;
    pub fn digest_len(self) -> usize;
}

#[derive(Clone, Drop)]
pub struct Hash { /* private */ }        // Display writes `sha256-...`

impl Hash {
    pub fn of(algorithm: Algorithm, data: &[u8]) -> Hash;
    pub fn algorithm(&self) -> Algorithm;
    pub fn value(&self) -> &[u8];
    pub fn digest(&self) -> Option<Vec<u8>>;
}

#[derive(Clone, Drop)]
pub struct Integrity { /* private */ }   // Display writes the string

impl Integrity {
    pub fn new() -> Integrity;
    pub fn push(&mut self, hash: Hash);
    pub fn parse(text: &[u8]) -> Result<Integrity, IntegrityError>;
    pub fn parse_lenient(text: &[u8]) -> Integrity;
    pub fn hashes(&self) -> &[Hash];
    pub fn strongest(&self) -> Option<Algorithm>;
    pub fn check(&self, data: &[u8]) -> Result<Algorithm, CheckError>;
}

#[derive(Clone, Drop)]
pub struct Hasher { /* private */ }

impl Hasher {
    pub fn new(algorithm: Algorithm) -> Hasher;
    pub fn update(&mut self, data: &[u8]);
    pub fn finish(self) -> Hash;
}

#[derive(Clone, Drop)]
pub struct Checker { /* private */ }

impl Checker {
    pub fn new(integrity: &Integrity) -> Checker;
    pub fn update(&mut self, data: &[u8]);
    pub fn finish(self) -> Result<Algorithm, CheckError>;
}

pub enum IntegrityError {
    Empty,
    UnknownAlgorithm { at: usize },
    InvalidDigest { at: usize },
    InvalidOption { at: usize },
}

pub enum CheckError { NoHash, Mismatch }
```

## What each does

**Checking.** `check` hashes the data by the strongest algorithm of the string, and gives `Ok` with that algorithm if one of
its hashes by that algorithm has the same digest. Hashes by weaker algorithms do not count, right or wrong. `Checker` does the
same for data that arrives in pieces, split anywhere: use none of the data before `finish` gives `Ok`.

| Error | When |
|---|---|
| `Mismatch` | No hash of the strongest algorithm is that of the data. |
| `NoHash` | There was nothing to compare the data with. |

**Reading.** `parse` is for strings that have to be right as a whole, as in a lock file: it refuses a string with anything
wrong in it. `parse_lenient` reads as web pages are read, where what is not understood is left out.

| In the string | `parse` | `parse_lenient` |
|---|---|---|
| Nothing, or only whitespace | `Empty` | no hash |
| Another algorithm, MD5 and SHA-1 among them | `UnknownAlgorithm` | left out |
| A value that is missing or not base64 | `InvalidDigest` | left out |
| Base64 that is no digest of the algorithm: another length, wrong padding, unused bits that are set | `InvalidDigest` | kept: it counts when the strongest algorithm is chosen, and no data matches it |
| base64url, or no padding | read as the same digest | the same |
| Options after a `?` | read over; `InvalidOption` if not printable ASCII | read over |

**What is left out does not protect.** In a string of several hashes, `parse_lenient` leaves out a stronger one whose value is
not base64 at all, so a weaker one beside it decides alone, or none does: `sha512-*** sha256-...` is checked by SHA-256.
web-platform-tests ask for this. A program that must not have it uses `parse`, which refuses the string.

`at` is the position in bytes, from 0, at which the wrong hash starts. Whitespace between hashes is a space, a tab, a line
feed, a form feed or a carriage return. Algorithms are named in upper or lower case. Errors print as a sentence and never
repeat the input.

**Pages.** A browser lets a resource pass if its string has no hash that it understands. tinseal gives that case its own
error, so a program that wants the browser's rule says so:

```rattle
match Integrity::parse_lenient(attribute).check(body) {
    Ok(_) | Err(CheckError::NoHash) => true,
    Err(CheckError::Mismatch) => false,
}
```

**Writing.** `Hash::of` makes the hash of data, and `Hasher` that of data in pieces. Collect several with `Integrity::push`.
An `Integrity` prints as a string with a space between two hashes, each as it was read, with the algorithm in lower case and
without options.

**Comparing hashes.** `Hash` has no `==`, since different texts can stand for one digest. `value` is the text of the digest as
it was written, and `digest` its bytes, or `None` for a value that is no digest of the algorithm.

## Limits

None on length. The time is linear in the string and in the data, and each check hashes the data once. An `Integrity` holds
the values of its hashes, and a `Checker` the digests of the strongest algorithm and at most one block of data.

## What is proved

`rack build` checks these claims, with Rattle toolchain 0.27.376.

| | Claim |
|---|---|
| Every function and method | **Total**: it ends and never panics, for every input. That does not cover running out of memory or stack, nor printing. |
| Every index and sum in them | **In bounds.** |
| `Integrity::check`, `Checker` | An `Integrity` without a hash gives `NoHash`, **never `Ok`**, whatever the data. |
| Every function and method | Does nothing beside giving its result but **allocate** (`specs/Allows.antt`): no file, clock or device. A crate that proves such a limit of itself can call them. |

**Only tested:** how a string is read, which hashes count, that `Ok` means an equal digest, the digests and the text. The tests
in `src/tests.rt` go by the standard's sections, with strings that OpenSSL and npm's ssri made alike for each algorithm, and
strings of web-platform-tests.

Rattle is experimental research software: a proof is checked by that toolchain, under the assumptions that the
toolchain's proof report states. A program built with proofs off has only the tests.

## Standard

W3C Subresource Integrity, the editor's draft of commit `632bf53a`, sections 3.1 to 3.3. `parse_lenient` and `check` differ
from it in this:

- Without a hash, `check` gives an error where the standard's answer is `true`.
- All ASCII whitespace separates hashes. By the letter of section 3.3.3 only a space does, and a hash before a line break
  is then no base64 and is left out: a check that passes by mistake. The standard's own example breaks the line there, and
  its grammar has tabs.
- A value that is not base64 is left out, and base64url and missing padding are accepted, as web-platform-tests have it. The
  parsing algorithm keeps any value and compares its text.

## What it does not do

- **It is not constant-time.** An integrity string is no secret; do not check secret values with it.
- **It says nothing of who made a string.** Take the string from a source that you trust more than the data.
- It fetches nothing and reads no file: read yourself, and `update` with what you read.
- It keeps no options, since the standard defines none.

## Licence

Apache-2.0.
