# Kotatsu parsers API — third-party notice (ronde 57)

The Kotlin sources under
`android/app/src/main/kotlin/org/koitharu/kotatsu/parsers/` are
the classic Kotatsu parser contract (`parser-api`), vendored so
user-downloaded classic plugin JARs link against the exact ABI
they were compiled against. Taken from the Kototoro client's
`parser-api` module at commit
`3c5453159776093a20d980320007811a21700ec4` — the commit the
`skepsun/k-parsers-r` plugin build pins as its `compat_ref`.

License: Apache License 2.0 (the Kototoro repository license).
No parser/site implementation code is bundled; plugin JARs are
downloaded by the user at runtime behind the DEX trust gate.
