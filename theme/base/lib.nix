# Color, name and font helpers shared by the targets.
{lib}: rec {
  # "#c6a0ff" -> "c6a0ff"
  hex = lib.removePrefix "#";

  # "#c6a0ff" -> { r = 198; g = 160; b = 255; }
  rgb = color: let
    h = hex color;
    token = builtins.match "@hex_([A-Za-z]+)@" h;
    channel = name: start:
      if token == null
      then lib.fromHexString (builtins.substring start 2 h)
      else "@${name}_${lib.head token}@";
  in {
    r = channel "r" 0;
    g = channel "g" 2;
    b = channel "b" 4;
  };

  # "#c6a0ff" -> "198,160,255"
  rgbCsv = color: let
    c = rgb color;
  in "${toString c.r},${toString c.g},${toString c.b}";

  # Qt's #AARRGGBB, opaque unless an alpha byte is given.
  argb = color: "#ff${hex color}";
  argbAlpha = alpha: color: "#${alpha}${hex color}";

  # "selectionBg" -> "selection-bg"
  kebab = name:
    lib.concatMapStrings (char:
      if char != lib.toLower char
      then "-" + lib.toLower char
      else char) (lib.stringToCharacters name);

  # "hexagon-light" -> "Hexagon Light"
  titleCase = name: lib.concatMapStringsSep " " (word: lib.toUpper (lib.substring 0 1 word) + lib.substring 1 (-1) word) (lib.splitString "-" name);

  # :root { --<prefix>-selection-bg: #...; } for static style sheets that use
  # var(--<prefix>-...).
  cssVariables = prefix: colors: ''
    :root {
    ${lib.concatStrings (lib.mapAttrsToList (name: value: "  --${prefix}-${kebab name}: ${value};\n") colors)}}
  '';

  # @define-color <prefix>_selection_bg #...; for GTK style sheets.
  gtkColors = prefix: colors:
    lib.concatStrings (lib.mapAttrsToList (name: value: "@define-color ${prefix}_${lib.replaceStrings ["-"] ["_"] (kebab name)} ${value};\n") colors);

  # "Noto Sans 11" -> { family = "Noto Sans"; size = "11"; }
  parseFont = font: let
    parts = lib.splitString " " font;
  in {
    family = lib.concatStringsSep " " (lib.init parts);
    size = lib.last parts;
  };

  # Font string in QFont::toString() format.
  qtFont = font: let
    f = parseFont font;
  in "${f.family},${f.size},-1,5,50,0,0,0,0,0";
}
