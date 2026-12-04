# aura-diary

The NixOS module behind **Aura**, the single-file offline emotion/CBT diary. It declares one user
unit — `aura-diary.service` — that serves the diary's static tree over loopback with `miniserve`,
so the browser always opens it from the same origin.

The module was extracted from the host configuration (`modules/user/emotion-diary.nix`, 2026-12-04);
the diary application itself stays where it lives and is not a package.

## Why a server and not `file://`

`localStorage` is scoped to the page origin, and `file://`, `127.0.0.1` and `localhost` are three
different origins with three different storages. Opening `index.html` from disk therefore shows an
empty diary the moment the address changes. `http://127.0.0.1:8080/` is the data contract: the port
is fixed in the module, the server binds the loopback interface only, and the diary never leaves the
host.

## Usage

The host consumes the module as a flake input:

```nix
inputs.aura-diary = {
  url = "github:neg-serg/aura-diary";
  inputs.nixpkgs.follows = "nixpkgs";
};
# ...
imports = [ inputs.aura-diary.nixosModules.default ];
```

The unit is host glue: it reads `config.lib.neg.systemdUser` for the shared user-unit presets and
`config.lib.neg.homeDir` for the checkout location. A configuration that does not define
`config.lib.neg` cannot import it — the same contract the host's other extracted modules have
(`github:neg-serg/pleamar-config`). The service is unconditional, as it was in the host tree; the
unit carries `WantedBy=default.target` and `Restart=on-failure` from those presets.

## What it serves

`$HOME/src/@main/@projects/emotion-diary` on the host, with `index.html` at `/`. The directory holds
the application (`index.html` and its sources); the diary's entries are the browser's `localStorage`
for the fixed origin, not files in that tree.

## No `checks`

`nix flake check` evaluates the module output; it does not evaluate the module itself, because there
is no way to do that outside a host that provides `config.lib.neg`. A standalone check would need a
copy of the host's `lib/systemd-user.nix`, and a copy would drift from the presets the unit is
supposed to follow.
