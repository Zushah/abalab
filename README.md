# Abalab

[Abalab](https://github.com/Zushah/abalab) (Abstract Algebra Laboratory) is a focused command-line interface for exploring [finite groups](https://en.wikipedia.org/wiki/Finite_group). An input such as `S4` becomes a readable dossier of algebraic structural properties and invariants that are computed by [GAP](https://github.com/gap-system/gap) via [GAP.jl](https://github.com/oscar-system/GAP.jl) in [Julia](https://github.com/JuliaLang/julia).

## Installation

Abalab requires the installation of Julia and GAP.jl, which supplies a compatible GAP runtime, so a separate GAP installation is not needed.

Abalab can be straightforwardly installed and invoked as such:

```sh
git clone https://github.com/Zushah/abalab.git
cd abalab
julia --project=. -e 'using Pkg; Pkg.instantiate()'
cd bin
./abalab S4
```

The first installation and invocation can take a while because Julia will install and compile GAP.jl and its dependencies.

Abalab can also be run directly from Julia:

```sh
julia --project=. bin/abalab C8
```

## Groups

| Input | Meaning |
|---|---|
| `C8`, `cyclic:8` | cyclic group of order 8 |
| `S4`, `symmetric:4` | symmetric group on 4 points |
| `A5`, `alternating:5` | alternating group on 5 points |
| `D6`, `dihedral:6` | symmetries of a hexagon |
| `Q8`, `quaternion:8` | generalized quaternion group of the given order |
| `E8`, `elementary-abelian:8` | elementary abelian group of prime-power order |
| `abelian:4,2`, `abelian(4,2)` | finite abelian group `C4 × C2` |
| `C4xC2` | direct product of cyclic groups |
| `S3xC2`, `A4 × C3` | direct product of any supported inputs |
| `small:8,3` | `SmallGroup(8, 3)` from GAP's library |
| `GL(2,3)`, `SL(2,3)` | general or special linear group over `GF(3)` |
| `PGL(2,3)`, `PSL(2,7)` | projective general or special linear group |
| `Sp(4,2)` | symplectic group (the dimension must be even) |
| `SU(3,2)`, `PSU(3,3)` | special or projective special unitary group |
| `M11`, `mathieu:24` | one of the five Mathieu groups |

The field order in a classical-group form must be a prime power. Long forms
such as `general-linear:2,3`, `projective-special-linear:2,7`, and
`symplectic:4,2` are accepted as well. Products can mix these forms, such as `PSL(2,3)xC2`.

For groups that are not included in the convenient syntax, input a GAP expression instead:

```sh
./abalab --gap 'Group((1,2,3),(1,2))'
./abalab 'gap:SL(2,3)'
```

This escape hatch accepts a single expression (no semicolon-separated GAP statements), verifies that its result is a finite group, and analyzes it.

## Reports

The default report includes order and prime factorization, GAP's structure description and library ID where practical, a minimal generator count, common properties (abelian, cyclic, nilpotent, solvable, simple, etc), exponent, the p-group prime where applicable, center and derived subgroup orders, abelianization order, derived length, nilpotency class, Frattini subgroup order, composition-factor orders, conjugacy class count, and a subgroup lattice.

```sh
./abalab S4
./abalab C4xC2
./abalab --full A5
```

The lattice is computed from GAP subgroup objects and actual inclusion tests. It is drawn like the terminal `tree` command, and every branch descends to a maximal proper subgroup, each node shows its structure and order, and `*` marks normal subgroups. Since a subgroup lattice is generally a directed acyclic graph rather than a tree, a subgroup reached through multiple branches keeps the same `H` number and is marked as `shared` when it repeats. Default mode renders lattices for groups of order at most 64 with at most 40 subgroups. The `--full` option raises those limits to order 128 and 120 subgroups. A lattice that exceeds either bound remains as an explicit skipped section rather than printing a misleading partial lattice.

`--full` also requests conjugacy-class sizes, representative orders, the element-order distribution, counts of subgroup classes, and counts of normal subgroups. It remains bounded, as element enumeration stops above order 100,000 and subgroup enumeration above order 2,000. The default report has lower thresholds for structure, generator, and class computations. Every skipped, unsupported, unavailable, or failed field is printed with an explicit status.

While an interactive terminal report is being computed, Abalab displays one
`Running... (X seconds)` status line and replaces it in place once per second.
The line is cleared before the report is printed, and the report ends with
`Done. (X seconds)` using the measured wall-clock duration. Redirected output
omits the transient status line but retains the final duration.

These thresholds prevent obvious exhaustive computation, but they are not hard time limits. Note that an unusual group supplied through `--gap` may make even basic computations expensive.

## Development

Run tests with:

```sh
cd path/to/abalab
julia --project=. -e 'using Pkg; Pkg.test()'
```

The Abalab package has six source files and one executable:
- `./src/Abalab.jl` is the main entry point.
- `./src/Analysis.jl` calls GAP operations directly and converts structured results into values with statuses.
- `./src/CLI.jl` parses the options, reports errors, and returns exit codes.
- `./src/Groups.jl` validates user syntax and constructs GAP group objects.
- `./src/Rendering.jl` does terminal formatting.
- `./src/Types.jl` contains the report model.
- `./bin/abalab` is the executable.

The `--gap` option is the only use of GAP string evaluation. Analysis doesn't capture or scrape GAP's terminal output, so orders, booleans, lists, subgroups, classes, etc cross the boundary between GAP.jl and Abalab as objects, and only the final display values are rendered as text. The code has one runtime dependency, which is GAP.jl. The test suite checks parser behavior, representative mathematical facts, full report details, terminal rendering, and CLI exit behavior.

Abalab is available under the [MIT License](https://github.com/Zushah/abalab/blob/main/LICENSE.md).
