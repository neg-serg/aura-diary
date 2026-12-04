# aura-diary

The NixOS module behind **Aura**, the single-file offline emotion/CBT diary. It declares one user
unit — `aura-diary.service` — that serves the diary's static tree over loopback with `miniserve`,
so the browser always opens it from the same origin.

The module was extracted from the host configuration (`modules/user/emotion-diary.nix`, 2026-12-04).
The application stays in its own repository, which carries a flake that builds the site
(`nix build .#site`) — this module serves either that artifact or the live checkout.

## Why a server and not `file://`

`localStorage` is scoped to the page origin, and `file://`, `127.0.0.1` and `localhost` are three
different origins with three different storages. Opening `index.html` from disk therefore shows an
empty diary the moment the address changes. `http://127.0.0.1:8080/` is the data contract: the port
is fixed in the module, the server binds the loopback interface only, and the diary never leaves the
host.

## Usage

The host consumes the module as a flake input and points it at the built site:

```nix
inputs.aura-diary = {
  url = "github:neg-serg/aura-diary";
  inputs.nixpkgs.follows = "nixpkgs";
};
inputs.emotion-diary = {
  url = "git+file:///home/neg/src/@main/@projects/emotion-diary";
  inputs.nixpkgs.follows = "nixpkgs";
};
# ...
imports = [ inputs.aura-diary.nixosModules.default ];

services.auraDiary.site = inputs.emotion-diary.packages.x86_64-linux.site;
```

The unit is host glue: it reads `config.lib.neg.systemdUser` for the shared user-unit presets and
`config.lib.neg.homeDir` for the checkout location. A configuration that does not define
`config.lib.neg` cannot import it — the same contract the host's other extracted modules have
(`github:neg-serg/pleamar-config`). `services.auraDiary.enable` (default `true`) gates the unit; the
unit carries `WantedBy=default.target` and `Restart=on-failure` from those presets.

## What it serves

Two modes, picked by `services.auraDiary.site`:

- **`null`** — the document root is `$HOME/src/@main/@projects/emotion-diary`, so an edit or a
  rebuild shows on reload.
- **a directory** — the runtime tree `$XDG_RUNTIME_DIR/aura-diary/site` is built before each start:
  `index.html` is a symlink into the built site and `build/pending.js` is a symlink to
  `services.auraDiary.queue` (default: the checkout's `build/pending.js`). The page is then the
  artifact that passed the application's checks. miniserve follows symlinks unless `--no-symlinks`
  is passed, and nothing else lives in that tree.

The queue link is why the split works: `scripts/aura-record.mjs` — the terminal, the Vicinae
extension, a dictation tool — rewrites `build/pending.js` in the checkout, and the page merges
whatever is there when it opens (by entry id, so a second open adds nothing). The entries themselves
stay in the browser's `localStorage` for the fixed origin.

## No `checks`

`nix flake check` evaluates the module output; it does not evaluate the module itself, because there
is no way to do that outside a host that provides `config.lib.neg`. A standalone check would need a
copy of the host's `lib/systemd-user.nix`, and a copy would drift from the presets the unit is
supposed to follow.
