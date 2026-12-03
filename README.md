# Thirteen binary constant-weight code bounds in Lean

This project formalizes the 13 constructive lower bounds in Table 1 of Peter
Rafat Adel Iskandar’s [*Thirteen Improved Binary Constant-Weight Codes with
Explicit Cyclic Orbit Certificates*](https://arxiv.org/abs/2611.24958v1).

- Palomar Registry [PALOMAR-2026-12-02-000009 v1](https://palomar-registry.org/entry.html?id=PALOMAR-2026-12-02-000009)
- Zenodo version 1.0.0 [10.5281/zenodo.24764802](https://doi.org/10.5281/zenodo.24764802)
- Zenodo all versions [10.5281/zenodo.24764801](https://doi.org/10.5281/zenodo.24764801)

For each row, [the Lean statement](Challenge.lean) asserts the existence of a
code of exactly the stated size. Its words are binary vectors of the given
length, all have the given Hamming weight, and every pair of distinct words
has Hamming distance at least the given distance. Weight and distance use
Mathlib’s definitions.

| Length | Distance | Weight | Code size |
| ---: | ---: | ---: | ---: |
| 16 | 4 | 7 | 841 |
| 20 | 4 | 5 | 876 |
| 25 | 4 | 6 | 7,800 |
| 29 | 4 | 5 | 4,491 |
| 29 | 6 | 5 | 333 |
| 36 | 4 | 5 | 11,207 |
| 38 | 4 | 5 | 13,737 |
| 39 | 4 | 5 | 15,618 |
| 44 | 4 | 5 | 25,585 |
| 54 | 4 | 5 | 60,632 |
| 55 | 4 | 5 | 66,144 |
| 60 | 4 | 5 | 94,105 |
| 62 | 4 | 5 | 107,360 |

## Proof

The [certificate checker](ThirteenImprovedBinary/Lemmas/Checker.lean) uses
the paper’s cyclic orbit representatives. To check distance, it verifies that
each normalized coordinate subset of the required size is associated with a
single codeword. The [soundness proof](ThirteenImprovedBinary/Lemmas/Construction.lean)
shows that this property prevents excessive intersections between distinct
supports. It also proves the claimed size by counting distinct rotations from
each representative and showing that the selected orbits are disjoint.

[Each row’s certificate](ThirteenImprovedBinary/Certificates) is checked by
Lean’s kernel. [Solution.lean](Solution.lean) connects the checks to the 13
advertised theorems. The [comparator configuration](comparator.json) specifies
the declarations and permitted axioms.

The scope is the constructive lower bounds. The paper’s tabulated upper
bounds, historical comparisons, and original search procedure are outside
the formalization.

## Verify

```sh
lake exe cache get
lake build
./scripts/check-statements.sh
./scripts/kernels-local.sh
```

To regenerate the certificate modules from the version-pinned arXiv ancillary
data, run the following commands. The Lean build uses the generated modules
directly.

```sh
python3 scripts/fetch-arxiv.py 2611.24958v1
python3 tools/generate_certificates.py
python3 tools/generate_certificates.py --check
```

Formalization by David I. Goldstick. The mathematical construction and
witnesses are credited to Peter Rafat Adel Iskandar.
