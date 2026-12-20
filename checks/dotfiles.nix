{
  pkgs,
  lib,
}: let
  image = pkgs.runCommand "dotfile-image" {} ''printf '\211PNG\0{{ignored}}' > "$out"'';
  settings = ".config/VSCodium/User/settings.json";
  layer = directory:
    lib.mapAttrs (path: text: {
      inherit text;
      origin = "${directory}/${path}";
    });
  files = import ../lib/dotfiles.nix {
    inherit lib pkgs;
    vars = {
      host = "laptop";
      "app.path" = "${pkgs.coreutils}";
    };
    files = {
      "sample.conf" = "generated";
      "generated.conf" = "{{host}}";
      "nested.json" = ''{"nested":{"keep":true,"list":[1,2],"replace":{}}}'';
      "array.json" = ''[1,2]'';
      "mixed.json" = ''{"discard":1}'';
      "scalar.json" = ''{"discard":1}'';
      "widget.qml" = "discard";
      "asset/qmldir" = "discard";
      "icon.png" = "discard";
    };
    layers = [
      (layer "global/home" {
        "sample.conf" = "global\n";
        "nested.json" = ''{"nested":{"list":[3],"path":"{{app.path}}"}}'';
        "array.json" = ''[3]'';
        "mixed.json" = "null";
        "scalar.json" = "false";
        "single.json" = ''{ "z": true, "a": 0 }'';
        "bad.conf" = "{{missing}}";
        "bad-package.conf" = "{{pkgs.notARealPackage}}";
        "widget.qml" = "discard";
      })
      (layer "hosts/laptop/home" {
        "sample.conf" = "{{host}}";
        "mixed.json" = ''{"keep":true}'';
        "nested.json" = ''{"nested":{"replace":null,"exe":"{{pkgs.jq}}"}}'';
      })
      ((layer "users/test/home" {
          "sample.conf" = "user";
          "widget.qml" = "Item {}";
          "asset/qmldir" = "module Widgets";
          ${settings} = ''{"workbench.colorTheme":"before","editor.fontSize":14}'';
        })
        // {
          "icon.png" = {
            origin = "users/test/home/icon.png";
            source = image;
            text = throw "binary was read as text";
          };
        })
    ];
  };
  sample = files."sample.conf";
  nested = files."nested.json".json;
  parsed = builtins.fromJSON (builtins.unsafeDiscardStringContext nested);
  manifest = lib.genAttrs ["sample.conf" "icon.png" settings] (path: let
    file = files.${path};
  in {
    inherit (file) strategy contributors;
    permissions = "644";
    colors = ["background"];
    scopes = [["keyword"]];
    source = file.source or (pkgs.writeText (baseNameOf path) file.text);
  });
  dotfiles = pkgs.callPackage ../pkgs/dotfiles/package.nix {};
in
  assert sample.text
  == ''
    # Changes to this file are temporary, they get lost upon a NixOS rebuild
    generated
    global
    laptop
    user
  '';
  assert sample.contributors
  == [
    ''dotfiles.files."sample.conf"''
    "global/home/sample.conf"
    "hosts/laptop/home/sample.conf"
    "users/test/home/sample.conf"
  ];
  assert files."generated.conf".text == "{{host}}\n";
  assert files."array.json".json == "[3]";
  assert files."mixed.json".json == ''{"keep":true}'';
  assert files."scalar.json".json == "false";
  assert files."single.json".text == "{ \"z\": true, \"a\": 0 }\n";
  assert parsed.nested
  == {
    keep = true;
    list = [3];
    replace = null;
    path = "${pkgs.coreutils}";
    exe = "${pkgs.jq}";
  };
  assert builtins.getContext nested == builtins.getContext "${pkgs.coreutils}${pkgs.jq}";
  assert files."asset/qmldir".text == "module Widgets";
  assert lib.hasSuffix "\nItem {}" files."widget.qml".text;
  assert !(builtins.tryEval files."bad.conf".text).success;
  assert !(builtins.tryEval files."bad-package.conf".text).success;
    pkgs.runCommand "dotfile-layers" {
      nativeBuildInputs = [dotfiles];
      DOTFILES_MANIFEST = pkgs.writeText "dotfiles.json" (builtins.toJSON manifest);
    } ''
      export HOME="$TMPDIR/home"
      mkdir -p "$HOME/$(dirname ${settings})"
      cd "$HOME"
      install -m644 ${manifest."sample.conf".source} sample.conf
      install -m644 ${image} icon.png
      cat > ${settings} <<'JSON'
      {
        "editor.fontSize": 14,
        "workbench.colorTheme": "after",
        "workbench.colorCustomizations": {"background": "blue"},
        "editor.tokenColorCustomizations": {"textMateRules": [{"scope":["keyword"],"settings":{}}]},
        "editor.semanticHighlighting.enabled": false
      }
      JSON
      chmod 644 ${settings}
      dotfiles status
      dotfiles diff
      dotfiles explain sample.conf > explain
      grep -F 'concatenate' explain
      grep -F '0644' explain
      grep -F 'users/test/home/sample.conf' explain

      expect() {
        local code=0 want="$1"
        shift
        dotfiles "$@" > report 2>&1 || code=$?
        if [[ "$code" != "$want" ]]; then cat report; exit 1; fi
      }

      printf '%s' '{"editor.fontSize":14,"workbench.colorCustomizations":{"personal":"red"},"editor.tokenColorCustomizations":{"textMateRules":[{"scope":"personal.token"}]}}' > ${settings}
      expect 1 diff ${settings}
      grep -F '"personal": "red"' report
      grep -F '"personal.token"' report

      chmod 600 sample.conf
      expect 1 status
      grep -F '0644 -> 0600' report
      printf 'edited' >> sample.conf
      printf 'changed' > icon.png
      printf '{"editor.fontSize":16}' > ${settings}
      expect 1 diff "$HOME/sample.conf"
      grep -F '+edited' report
      ! grep -F 'icon.png' report
      expect 1 diff
      grep -F 'Binary files differ: icon.png' report
      grep -F '+  "editor.fontSize": 16' report
      ! grep -F 'workbench.colorTheme' report
      grep -F 'edited' sample.conf
      rm icon.png
      expect 1 status
      grep -F 'Missing' report
      ln -s ${image} icon.png
      expect 1 status
      grep -F 'Symlink' report
      expect 2 diff unknown
      expect 2 explain ../sample.conf
      touch "$out"
    ''
