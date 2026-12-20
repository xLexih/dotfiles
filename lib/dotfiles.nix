{
  lib,
  pkgs,
  vars,
  files,
  layers,
}: let
  replaceSuffixes = [".jsonc" ".qml" ".svg" ".toml" ".yaml" ".yml"];
  binarySuffixes = [".png" ".jpg" ".jpeg" ".webp" ".gif" ".ico" ".ttf" ".otf" ".woff" ".woff2"];

  commentStyles = [
    {
      open = "# ";
      close = "";
      suffixes = [".conf" ".ini" ".toml" ".yaml" ".yml" ".sh" ".bash" ".py" ".nix" "bashrc" "direnvrc" "git/config"];
    }
    {
      open = "// ";
      close = "";
      suffixes = [".jsonc" ".js" ".ts" ".qml"];
    }
    {
      open = "/* ";
      close = " */";
      suffixes = [".css" ".scss" ".qss"];
    }
    {
      open = "-- ";
      close = "";
      suffixes = [".lua"];
    }
  ];

  hasSuffixIn = suffixes: path: lib.any (suffix: lib.hasSuffix suffix path) suffixes;

  header = path: let
    style = lib.findFirst (style: hasSuffixIn style.suffixes path) null commentStyles;
  in
    lib.optionalString (style != null)
    "${style.open}Changes to this file are temporary, they get lost upon a NixOS rebuild${style.close}\n";

  resolve = path: name: let
    unknown = throw "dotfiles: unknown placeholder {{${name}}} in ${path}";
  in
    if lib.hasPrefix "pkgs." name
    then toString (lib.attrByPath (lib.splitString "." (lib.removePrefix "pkgs." name)) unknown pkgs)
    else vars.${name} or unknown;

  substitute = path: text:
    lib.concatMapStrings (part:
      if lib.isList part
      then resolve path (lib.head part)
      else part)
    (builtins.split "[{][{]([A-Za-z_][A-Za-z0-9_.-]*)[}][}]" text);

  withNewline = text:
    if text == "" || lib.hasSuffix "\n" text
    then text
    else text + "\n";

  jsonMerge = texts: let
    merge = lower: upper:
      if lib.isAttrs lower && lib.isAttrs upper
      then lib.recursiveUpdate lower upper
      else upper;
    # fromJSON rejects store context. Restore it before passing the result to a builder.
    values = map (text: builtins.fromJSON (builtins.unsafeDiscardStringContext text)) texts;
  in
    builtins.appendContext
    (builtins.toJSON (lib.foldl' merge null values))
    (builtins.getContext (lib.concatStrings texts));

  generated =
    lib.mapAttrs (path: text: {
      inherit text;
      origin = ''dotfiles.files."${path}"'';
      generated = true;
    })
    files;

  fileRender = path: parts: let
    last = lib.last parts;
    texts = map (part:
      if part.generated or false
      then part.text
      else substitute path part.text)
    parts;
    replace = hasSuffixIn replaceSuffixes path || baseNameOf path == "qmldir";
  in
    {contributors = map (part: part.origin) parts;}
    // (
      if hasSuffixIn binarySuffixes path
      then
        {strategy = "binary";}
        // (
          if last ? source
          then {inherit (last) source;}
          else {inherit (last) text;}
        )
      else if lib.hasSuffix ".json" path && lib.length parts > 1
      then {
        strategy = "merge JSON objects, otherwise replace";
        json = jsonMerge texts;
      }
      else {
        strategy =
          if replace
          then "replace"
          else "concatenate";
        text =
          lib.optionalString (!(last.generated or false)) (header path)
          + (
            if replace
            then lib.last texts
            else lib.concatMapStrings withNewline texts
          );
      }
    );
in
  lib.zipAttrsWith fileRender ([generated] ++ layers)
