# OMP resolves each plugin symlink before it follows relative imports.
{
  bun,
  lib,
  stdenvNoCC,
}: let
  dirs = lib.filterAttrs (name: type: type == "directory" && name != "shared") (builtins.readDir ./.);
  extension = name: _: let
    dir = ./. + "/${name}";
    path = dir + "/package.json";
    manifest =
      if builtins.pathExists path
      then lib.importJSON path
      else throw "omp-extensions/${name}: missing package.json";
    entry = "./src/index.ts";
  in
    assert lib.assertMsg (manifest.name == "omp-${name}") "omp-extensions/${name}: expected package name omp-${name}";
    assert lib.assertMsg (
      manifest.omp.extensions or [] == [entry] && manifest.main or null == entry && builtins.pathExists (dir + "/src/index.ts")
    ) "omp-extensions/${name}: expected main and omp.extensions to point to ${entry}";
      lib.nameValuePair manifest.name (stdenvNoCC.mkDerivation {
        pname = manifest.name;
        inherit (manifest) version;
        src = lib.fileset.toSource {
          root = ./.;
          fileset = lib.fileset.unions [dir ./shared];
        };

        nativeCheckInputs = [bun];
        doCheck = true;
        checkPhase = ''
          runHook preCheck
          bun test
          runHook postCheck
        '';

        installPhase = ''
          runHook preInstall
          mkdir -p "$out/lib/$pname"
          cp -r ${lib.escapeShellArg name}/{package.json,src} "$out/lib/$pname/"
          install -Dm644 shared/index.ts "$out/lib/shared/index.ts"
          runHook postInstall
        '';

        doInstallCheck = true;
        nativeInstallCheckInputs = [bun];
        installCheckPhase = ''
          runHook preInstallCheck
          mkdir node_modules
          ln -s "$out/lib/$pname" "node_modules/$pname"
          bun --no-install -e '
            const src = require("node:fs").realpathSync(`node_modules/''${process.env.pname}/src`);
            const path = Bun.resolveSync("../../shared/index", src);
            if (path !== `''${process.env.out}/lib/shared/index.ts`) throw new Error(path);
            await import(path);
          '
          runHook postInstallCheck
        '';

        meta =
          {
            inherit (manifest) description;
            platforms = lib.platforms.all;
          }
          // lib.optionalAttrs (manifest ? homepage) {inherit (manifest) homepage;};
      });
in
  lib.recurseIntoAttrs (lib.mapAttrs' extension dirs)
