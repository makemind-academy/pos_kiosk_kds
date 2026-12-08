# pos-kiosk-kds

One server serves the kiosk, the till and the kitchen; an order placed at the kiosk reaches the kitchen and is charged at the till through a card terminal the app never touches.

- Magazine: [Attach to One Chip and the Attached Device Becomes the Terminal](https://makemind.dev/en/build/one-chip-three-terminals)

## What is here

- `store_server/` — Dart MCP server (`mcp_server` from pub.dev). It owns the order, sales and terminal state and serves the app's pages as `ui://` resources.
- `store_bundle.mbd/` — the menu's photographs and the app manifest. Nothing in it is compiled.
- `terminal_sim/` — C program standing in for the card terminal's secure endpoint, built by `verify.sh`. It answers with the approval result, including an approval code and the card's last four digits; it has no way to read a card number.
- `captures/` — screenshots taken from AppPlayer by `verify.py`.
- `verify.py`, `verify.sh` — the check.

```
terminal_sim (C)              store_server (Dart · mcp_server)          AppPlayer
  card endpoint  ──stdio──▶     order · sales · terminal state  ──MCP──▶  ui://app
  approves only                 one app, three routes                     ui://pages/{kiosk,pos,kds}
```

The three stations are **routes of one application**, not three loose documents: that is why they share a theme none of them declares, and why the player shows them as three tabs rather than needing three apps.

## Open it in AppPlayer

Find the full path of dart with `which dart`, then add a server app with that path as the command and `run <absolute path>/store_server/bin/server.dart` as the arguments. AppPlayer started from the Dock or Finder does not find `dart` by name alone. The server finds its own files from where it is, so no working folder is needed. Three tabs: Order, Till, Kitchen.

## Verify

```bash
bash verify.sh
```

Needs AppPlayer with the debug MCP on (see `tools/README.md`). The script builds the terminal, drives the player through the three tabs, asserts the claim at the top of this file, and writes `captures/`.
