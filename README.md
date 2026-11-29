# Adroit for iOS

Drive the agents an Adroit server runs from an iPhone or iPad: pair, follow
sessions, send prompts and answer asks.

On the machine that runs the agents:

```sh
adroit-server remote gateway   # listens on TCP 7413
adroit-server remote pair      # type the code the phone shows
```

On the phone, tap **Pair**, enter the machine's address (`mac.local`, or
`10.0.0.2:7413`), and type the six digits it shows into
`adroit-server remote pair`. The server's sessions appear, those waiting on
you first. Open one to read the conversation as it streams, approve a
command, pick an option, or send the next prompt.

The phone reaches the server only on the same network. To reach it from
elsewhere, put both on a network such as Tailscale and pair with the address
there.

## Install

There is no App Store release yet. Build it from source (below) and run it in
the simulator, or on a device signed with your own team in Xcode.

## Development

Needs Xcode with the iOS platform. Enter the development shell with
`nix develop` (or copy `.envrc.sample` to `.envrc` and `direnv allow`) for
Rust and just, then:

```sh
just link   # build adroit-link at LINK_REVISION into AdroitKit/Frameworks
just fmt    # format every source
just ci     # everything CI runs: format check, vectors, tests, simulator build
just run    # build and launch in the simulator
```

Then open `Adroit.xcodeproj` in Xcode to work on the app.

The design lives in [docs/concept.md](docs/concept.md), the decisions behind it
in [docs/adr/](docs/adr/), and the behaviour it promises in
[docs/spec/](docs/spec/).

## License

MIT. See [LICENSE](LICENSE).
