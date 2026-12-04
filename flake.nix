{
  description = "aura-diary — the user unit that serves the Aura emotion/CBT diary over loopback";

  # Minimal on purpose: the repository owns one NixOS module and nothing else.
  # The host flake imports `nixosModules.default` and makes this input follow its
  # nixpkgs pin, so `pkgs.miniserve` in the unit comes from the same package set
  # as the running system. nixpkgs is here for the formatter (and for the day the
  # module grows a check).
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    {
      nixosModules.default = ./modules/aura-diary.nix;

      formatter = nixpkgs.lib.genAttrs [ "x86_64-linux" ] (
        system: nixpkgs.legacyPackages.${system}.nixfmt
      );
    };
}
