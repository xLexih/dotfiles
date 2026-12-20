{
  description = "lex's NixOS hosts, users and dotfiles";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";

    hjem = {
      url = "github:feel-co/hjem";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    import-tree.url = "github:denful/import-tree";
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Match upstream cache builds for kernels, agents and AyuGram.
    nix-cachyos-kernel = {
      url = "github:xddxdd/nix-cachyos-kernel/release";
      inputs.flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    llm-agents.url = "github:numtide/llm-agents.nix";
    reach-mcp = {
      url = "github:xyonium/reach-mcp";
      flake = false;
    };
    # Agent instructions only change through an explicit revision bump.
    humanizer = {
      url = "github:blader/humanizer/a32f24407364c74c812b43c15926d638bee1e072";
      flake = false;
    };
    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ayugram-desktop.url = "github:ndfined-crp/ayugram-desktop";
    otrust.url = "git+ssh://git@github.com/othings/otrust.git";
  };

  outputs = {
    self,
    nixpkgs,
    ...
  } @ inputs: let
    inherit (nixpkgs) lib;
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};

    mkHost = host: {users}:
      lib.nixosSystem {
        specialArgs = {inherit inputs host users;};
        modules = [
          ((inputs.import-tree.matchNot ".*/home/.*") (
            [./global ./modules ./hosts/${host}] ++ map (user: ./users/${user}) users
          ))
          ./theme/base
        ];
      };

    ownPackages = import ./lib/packages.nix {inherit inputs pkgs;};
  in {
    nixosConfigurations = lib.mapAttrs mkHost {
      desktop.users = ["lex"];
      laptop.users = ["lex"];
    };

    packages.${system} = removeAttrs ownPackages ["omp-extensions"] // lib.filterAttrs (_: lib.isDerivation) ownPackages.omp-extensions;

    templates.project = {
      path = ./templates/project;
      description = "Blank project: dev shell, just, AGENTS.md and age-encrypted private files";
    };
    templates.default = self.templates.project;

    formatter.${system} = pkgs.alejandra;

    devShells.${system}.default = pkgs.mkShell {
      packages = with pkgs; [alejandra bun just lua nh shellcheck];
    };

    checks.${system} = import ./checks {
      inherit lib pkgs self;
      packages = self.packages.${system};
    };
  };
}
