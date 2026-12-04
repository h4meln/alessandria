# Repository audit

**Dependencies.** Existing repository and supplied requirements.

**Scope and preservation.** Inventory the actual Java, JS, JNI and Go entry points. Preserve the working tree.

**Validation.** npm.cmd --prefix reader run build; go test ./...

**Completion gate.** Record baseline by target and identify missing source specifications.

**Boundary.** Keep changes within this milestone. See the platform matrix for untested targets and the implementation status for outstanding risks.

Baseline executed on December 4. The Vite release bundle built successfully. With Go 1.26 available, go test ./... compiled all four packages; none contained Go tests. node --test reader/tests/alignment.test.mjs passed both deterministic regression tests. The reader uses no Flutter build target.
