# Concept

This document describes what Adroit for iOS is for and the ideas every design
decision rests on. It is rewritten in place as the concept evolves; decisions
built on it are recorded as ADRs.

## What it is

Adroit for iOS is an Adroit client for the iPhone and iPad. It links to an
Adroit server over Adroit Link, lists the sessions the server drives, shows a
session's conversation as Adroit draws it from the session's events, sends it
prompts, and answers what its agent asks.

## Who it is for

Someone who runs agents through an Adroit server on their own machine and
wants to follow them, and keep them moving, while away from it: approve a
command, pick an option, give the next prompt.

## Principles

- **The same concept as every Adroit client.** Sessions are peers that answer
  to the user, outlive any window, and are drawn from the same events on every
  client. What the phone sees and answers is what Desktop sees and answers;
  there is no phone-only path.
- **Waiting on the user is an open ask, and nothing else.** A session asks
  for attention exactly when its log holds an ask that is not closed; the
  phone shows those first.
- **Touch first.** Keys are not the main input on a phone, so this client is
  exempt from moving in Vim's grammar. Everything is reachable by touch and
  VoiceOver.
- **Trust by key.** The phone has a key of its own, kept in the Keychain on
  this device only, and knows each server by its key's fingerprint, learnt
  once by pairing with a code the server's operator types.
- **One link implementation.** The phone speaks the link through the same
  Rust implementation every other client and the server use, bound for Swift,
  rather than a second implementation in Swift.

## What it does not do

- Run agents, or anything else, on the phone.
- Edit files, open terminals, or open the agent's own TUI. Those need a
  server's file API and terminals, which Desktop and the CLI drive.
- Reach a server from outside its network on its own. That is left to
  Tailscale and the like.
