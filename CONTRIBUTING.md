# Working on tinseal

| Folder | Holds |
|---|---|
| `rack.toml.wstemplate` | The can's name, toolchain, description and needs. Each commit writes `rack.toml` from it, with the commit's version: change this file, not `rack.toml` |
| `rack.toml` | The can's manifest. `rack lock` writes `MODULE.bazel` and `BUILD.bazel` from it |
| `src/`, `specs/`, `proofs/` | The can's source, what its contracts say, and their proofs |
| `limits/` | A crate that proves that it only allocates, and calls every public function of tinseal |
| `tools/` | `bazel.sh`, which builds `limits/`, and `mutants.sh`, which plants defects and checks that the tests find them |

You need rack, the project tool of RattleRack, and its toolchain 0.27.376. Before a change is done:

```sh
rack lock && rack test        # every proof, and the tests
(cd limits && ../tools/bazel.sh build //:limits)   # callers can prove their limits
tools/mutants.sh /tmp/tinseal-mutants             # the tests find planted defects
```

The can holds the first three rows, `README.md` and `LICENSE`: `rack can list` shows what is in it.
