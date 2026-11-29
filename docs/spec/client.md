# The client

What a person using Adroit for iOS can rely on.

## Pairing

The phone pairs with a server by its gateway's address, `host:port`, the port
being 7413 when none is given. It shows a six-digit code; the server's
operator runs `adroit-server remote pair` and types it there. Once the server
has checked the code, the phone keeps the server's fingerprint, and links to
that server only while the server proves the same key.

The phone's key is made on first launch and kept in the Keychain on this
device only. It is not backed up or synced, so a restored or new phone pairs
again.

## Sessions

A server's screen lists the sessions it drives, as the server tells them and
updated as they change, those waiting on the user first.

A new session is started by naming an agent and a folder on the server. A
Claude Code session started from the app stops to ask before it edits or runs
anything, unless the user turns that off when starting it; resumed, it keeps
the mode it last ran in.

## A session

A session's screen shows its conversation from the start of the server's
log: messages as they stream, tool calls with their results and file diffs,
asks, and failed or interrupted turns. Events of a kind the app does not know
are shown as they came, not hidden. When the server's log no longer reaches
back to the start, the screen says so.

From the screen the user can:

- send a prompt; while a turn runs, either into that turn or after it
- interrupt the running turn
- answer an open ask: allow once, always, or deny with an optional reason; pick
  one or several of a choice; type an input
- resume a session whose agent stopped, in the conversation it last had

What the server refuses is shown until dismissed. Requests are sent once; one
whose answer is lost with the link is not sent again.

## The link

The link does not outlive the app being suspended. Returning to the app links
again, and each open session picks up after the last event it showed.
