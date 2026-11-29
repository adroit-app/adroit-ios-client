# Build the UI in SwiftUI, on the Rust link bound through UniFFI

Status: Accepted

## Context

Every Adroit server and client speaks Adroit Link: Noise, multiplexed streams
with their own flow control, and pairing by SPAKE2. adroit-link implements it
once, in Rust, and the server, the CLI, Desktop and Web all build on that one
implementation. An iOS client needs the link and a native UI.

## Decision

The UI is SwiftUI. The link is adroit-link's own Rust implementation, bound
for Swift through UniFFI (`adroit-link-ffi`) and linked into the app as a
static library. What goes over the streams — session events, requests, the
session list — is decoded in Swift, from the wire's JSON.

## Alternatives considered

- **The link in Swift.** A second implementation of the handshake, the
  framing, the flow control and pairing, kept in step with the Rust one by
  hand. The wire spec and its vectors make it possible, but every change to
  the link would be made twice.
- **The whole client in Rust, with a Rust UI.** There is no Rust UI toolkit
  that feels native on iOS, and the platform's accessibility, keyboard and
  Keychain would be reached through bindings the other way.
- **The protocol's types bound through UniFFI too.** Everything the link
  carries would cross the boundary as Rust records, so every change to the
  protocol would need a change to the bindings. JSON decoded in Swift is the
  contract the wire spec already makes.

## Consequences

- Building the app needs a Rust toolchain with the Apple targets, beside
  Xcode.
- The app takes a link release by revision, and has to be rebuilt to take a
  newer one.
- The protocol's types exist twice, in Rust and in Swift. The protocol's
  vectors check that the Swift side reads and writes what the Rust side does.
