{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixos-wsl.url = "github:nix-community/NixOS-WSL/release-26.05";

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # home-manager
    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    # NixVim
    nixvim = {
      url = "github:nix-community/nixvim/nixos-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Claude Code（community flake。main を直接追従し、版は flake.lock で固定）
    claude-code = {
      url = "github:sadjow/claude-code-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # yaziプラグイン（公式リポジトリ）
    yazi-plugins = {
      url = "github:yazi-rs/plugins";
      flake = false;
    };

    # yaziプラグイン（サードパーティ）
    yamb-yazi = {
      url = "github:h-hg/yamb.yazi";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, nixos-wsl, home-manager, nixvim, agenix, claude-code, ... }@inputs: {
    nixosConfigurations = {
      nixos = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          ./configuration.nix
          ./network.nix
          ./mount.nix

          # Claude Code: pkgs.claude-code を community flake 版に差し替え
          # （useGlobalPkgs = true のため home-manager 側にも効く）
          { nixpkgs.overlays = [ claude-code.overlays.default ]; }

          agenix.nixosModules.default
          {
            environment.systemPackages = [
              agenix.packages.x86_64-linux.default
            ];
          }

          nixos-wsl.nixosModules.default
          {
            system.stateVersion = "26.05";
            wsl.enable = true;
          }

          # home-manager設定
          home-manager.nixosModules.home-manager
          {
            # make home-manager as a module of nixos
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;

            home-manager.extraSpecialArgs = { inherit inputs; };
            home-manager.users.nixos = {
              imports = [
                ./home/default.nix
                nixvim.homeModules.nixvim
              ];
            };
          }
        ];
      };
    };
  };
}
