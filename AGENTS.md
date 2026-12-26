# Adroit for iOS

Drive the agents an Adroit server runs from an iPhone or iPad: pair, follow
sessions, send prompts and answer asks.

## How it is built

- **Test first.** Red → green → refactor. Write the failing test before the
  code that makes it pass. Logic lives in `AdroitKit`, where `swift test`
  reaches it; views stay thin.
- **Each layer holds one thing.** Put a fact in the one layer that owns it,
  and nowhere else.

  | Layer | Holds |
  | --- | --- |
  | `docs/concept.md` | what this is and for whom |
  | `docs/adr/` | one decision and why it was made |
  | `docs/spec/` | the behaviour users and other components can rely on |
  | Tests | the details that pin the behaviour down: rules, boundaries, tables |
  | Code | how it is done |
  | Commits | why a change was made |
  | Comments | why it is not done another way |

  Before writing, fixing or reviewing a record, read `docs/adr/README.md`;
  before writing, fixing or reviewing a spec, read `docs/spec/README.md`.
  Follow their writing order.
- **Dependencies are current.** Before adding or bumping one, look up its
  latest release. Do not copy a version from memory or from another
  repository.
- **The link comes from adroit-link.** `LINK_REVISION` names the commit
  `just link` builds. To take a newer one, change it and copy that revision's
  `crates/protocol/tests/vectors/protocol.json` over
  `AdroitKit/Tests/AdroitProtocolTests/Resources/protocol.json`; `just vectors`
  checks they match. `ADROIT_LINK_SOURCE=<checkout> just link` builds a local
  checkout instead.

## Quality gate

Run `just ci` before reporting a change as done. CI runs the same checks:
`just vectors` and the link's build on Linux, then `just app` on a Mac, only
when a change touches what the app is built from (`scripts/app-affected.sh`)
and not again when a pull request is merged.

## Layout

| Path | What lives there |
| --- | --- |
| `Adroit/` | the SwiftUI app: screens and their models |
| `Adroit.xcodeproj/` | the app's Xcode project; `Adroit/` is a synchronized folder, so new files need no project edit |
| `AdroitKit/Sources/AdroitProtocol/` | the wire's session messages, decoded and encoded in Swift |
| `AdroitKit/Sources/AdroitKit/` | the conversation and session list built from them, the link client, pairing, the Keychain |
| `AdroitKit/Sources/AdroitLink/` | UniFFI's generated bindings, written by `just link`, not committed |
| `AdroitKit/Frameworks/` | the XCFramework `just link` builds, not committed |
| `scripts/` | the link build, and what CI asks before it takes a Mac |
| `docs/` | concept, ADRs, specs |

## Language

- README, docs and commit messages: English
- Code comments, log and error messages: English

## Commits

Scoped Commits:

```
<scope>: <description>

<why this change is needed>
```

- The scope names where the change is, from the table below. Several scopes
  are joined with `, `; a change across the whole tree uses `treewide`.
- The description starts in lower case, has no trailing period, and stays
  within 72 characters.
- The body explains why. The code shows how; the tests show what.
- A release commit is `release: vX.Y.Z`.
- A breaking change says so in the body and carries a `BREAKING CHANGE:`
  trailer.

| Scope | Covers |
| --- | --- |
| `app` | `Adroit/`, `Adroit.xcodeproj/` |
| `protocol` | `AdroitKit/Sources/AdroitProtocol/` and its tests |
| `kit` | `AdroitKit/Sources/AdroitKit/`, `AdroitKit/Package.swift` and its tests |
| `docs` | `docs/concept.md`, `README.md`, `AGENTS.md` |
| `adr` | `docs/adr/` |
| `spec` | `docs/spec/` |
| `ci` | `.github/` |
| `nix` | `flake.nix`, `flake.lock` |
| `tooling` | `justfile`, `scripts/`, `rust-toolchain.toml`, `LINK_REVISION`, `.swift-format`, `.envrc.sample`, `.gitattributes`, `.gitignore` |
| `deps` | dependency updates, a new `LINK_REVISION` among them |

Add a row when a new area appears.
