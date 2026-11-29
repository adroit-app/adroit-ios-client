# Build the link from a pinned adroit-link revision

Status: Accepted

## Context

The app links adroit-link-ffi as a static library for the device and the
simulator. adroit-link publishes no binaries, and its revisions change the
protocol the app decodes.

## Decision

The repository names one adroit-link commit. The build fetches the source at
that commit, builds adroit-link-ffi for every Apple target the app runs on,
and assembles an XCFramework and the Swift bindings from it. Neither is
committed. The protocol vectors the Swift tests read are copied from the same
commit, and CI checks that they still match it.

## Alternatives considered

- **Commit the XCFramework.** No Rust toolchain needed to build the app, but
  every link update adds tens of megabytes of binaries to the history, and
  nothing ties the committed binary to a source revision.
- **A git submodule.** It pins the revision too, but every clone has to know
  to initialise it, and the app needs only what one build produces from it.
- **Depend on the latest adroit-link.** The protocol the app decodes would
  change under it without a change in this repository.

## Consequences

- Taking a newer link is a one-line change, with the vectors copied again
  from the same revision.
- The first build downloads the source and compiles Rust for each Apple target.
- A build can point at a local adroit-link checkout instead, to change both
  at once.
