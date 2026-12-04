#
# aura-diary — the systemd user unit behind Aura, the local emotion/CBT diary.
#
# Consumed as a flake module: the host imports
# `inputs.aura-diary.nixosModules.default`. The unit is host glue, so it reads
# the host's own helpers instead of carrying them: `config.lib.neg.systemdUser`
# for the shared user-unit presets and `config.lib.neg.homeDir` for the checkout
# location. A configuration without `config.lib.neg` cannot import this module —
# the same contract the host's other extracted modules have
# (github:neg-serg/pleamar-config).
#
# Two document roots, picked by `services.auraDiary.site`:
#
#   - `null` (the default): the checkout itself. The page follows edits and
#     rebuilds on reload, which is what the development loop wants.
#   - a directory (the application's `nix build .#site`): a runtime tree under
#     `$XDG_RUNTIME_DIR/aura-diary/site`, whose `index.html` is a symlink into
#     that directory. The page is then the artifact that passed the
#     application's checks, not whenever the working tree happens to hold.
#
# The write-in queue is a live file in both modes. `scripts/aura-record.mjs`
# (the terminal, Vicinae, a dictation tool) rewrites `build/pending.js` in the
# checkout, and the page merges it on load (`elm/static/glue.js`, by entry id).
# The packaged mode links that file into the runtime tree instead of copying the
# page, so the recorders keep writing where they always did. miniserve follows
# symlinks unless `--no-symlinks` is passed, which is what makes the two-link
# root work; nothing else is served from it.
#
{
  pkgs,
  lib,
  config,
  ...
}:
let
  systemdUser = config.lib.neg.systemdUser;

  # Aura is a single-file offline diary that lives in the user's src tree. It is
  # served over HTTP rather than opened as a file because localStorage is scoped
  # to the page origin: file://, 127.0.0.1 and localhost are three different
  # storages, and a changing address looks like an empty diary.
  checkout = "${config.lib.neg.homeDir}/src/@main/@projects/emotion-diary";

  cfg = config.services.auraDiary;
  packaged = cfg.site != null;

  # The address is part of the data contract: `http://127.0.0.1:8080/` is the
  # origin whose localStorage holds the entries, so the port is fixed here.
  # Bind only to the loopback interface: the diary never leaves this host.
  # miniserve (Rust) serves index.html at / like the Python http.server did.
  serve = pkgs.writeShellScript "aura-diary-serve" ''
    if [ "$#" -ne 1 ]; then
      echo "usage: $0 <document-root>" >&2
      exit 2
    fi
    exec ${lib.getExe pkgs.miniserve} --port 8080 --interfaces 127.0.0.1 \
      --index index.html "$1"
  '';

  # The packaged mode's document root, built before every start (systemd creates
  # the runtime directory first and removes it on stop). Two links, no copies:
  # the page comes from the built site, the queue stays the file the recorders
  # rewrite in place.
  setup = pkgs.writeShellScript "aura-diary-setup" ''
    set -eu
    root="$1"
    mkdir -p "$root/build"
    ln -sfn ${cfg.site}/index.html "$root/index.html"
    ln -sfn ${cfg.queue} "$root/build/pending.js"
  '';

  documentRoot = if packaged then "%t/aura-diary/site" else checkout;
in
{
  options.services.auraDiary = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to run the Aura diary's loopback static server.";
    };

    site = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      example = lib.literalExpression "inputs.emotion-diary.packages.x86_64-linux.site";
      description = ''
        The application's built site (`nix build .#site`): a directory with
        `index.html`. When set, the unit serves that artifact through a runtime
        tree and the page cannot drift into a partially rebuilt working copy.
        When `null`, the checkout is the document root and edits show on reload.
      '';
    };

    queue = lib.mkOption {
      type = lib.types.path;
      default = "${checkout}/build/pending.js";
      description = ''
        The write-in queue the recorders append to and the page merges on load.
        Only the packaged mode links it into the served tree; the default is the
        file `scripts/aura-record.mjs` writes in the checkout.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.user.services.aura-diary = systemdUser.mkUserService {
      description = "Aura — local emotion/CBT diary (static file server)";
      presets = [
        "defaultWanted"
        "restartOnFailure"
      ];
      serviceConfig = {
        ExecStart = "${serve} ${documentRoot}";
      }
      // lib.optionalAttrs packaged {
        # systemd creates `%t/aura-diary` before ExecStartPre and removes it on
        # stop; a restart keeps it and ExecStartPre re-links the tree.
        RuntimeDirectory = "aura-diary";
        ExecStartPre = "${setup} %t/aura-diary/site";
      };
    };
  };
}
