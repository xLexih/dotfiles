{lib}: theme: let
  t = theme.colors;
  common = {
    "#5294e2" = t.accent;
    "#4693e6" = t.accent;
    "#58acff" = t.accentBright;
    "#3176bf" = t.accentAlt;
    "#0582ff" = t.link;
    "#b74aff" = t.accentAlt;
    "#f04a50" = t.red;
    "#474d5d" = t.activeBg;
    "#5a616e" = t.activeBg;
    "#787878" = t.disabledFg;
    "#7b7b7b" = t.disabledFg;
    "#969696" = t.fgMuted;
    "#a0a0a0" = t.fgMuted;
    "#acb1bc" = t.fgMuted;
    "#eefcff" = t.fg;
    "#000000b4" = t.fg;
    "highlight.text.color=white" = "highlight.text.color=${t.selectionFg}";
    "progress.indicator.text.color=white" = "progress.indicator.text.color=${t.accentFg}";
    "text.press.color=white" = "text.press.color=${t.selectionFg}";
    "text.toggle.color=white" = "text.toggle.color=${t.selectionFg}";
  };
  dark = {
    "#22252e" = t.bgDark;
    "#3c404e" = t.surface;
    "#343844" = t.bgDark;
    "#444a58" = t.surface;
    "#2d303b" = t.bgDark;
    "#383c4a" = t.bg;
    "#414654" = t.surface;
    "#3c434f" = t.surface;
    "#363c48" = t.surface;
    "#2f343f" = t.bgDark;
    "#2d323d" = t.bgDark;
    "#2b2e39" = t.bgDark;
    "#323542" = t.bgDark;
    "#31353f" = t.bgDark;
    "#22242e" = t.bgDarker;
    "#222224" = t.bgDarker;
    "#262933" = t.bgDarker;
    "#404552" = t.surface;
    "#505666" = t.activeBg;
    "#4d5367" = t.activeBg;
    "#474d5b" = t.activeBg;
    "#444448" = t.activeBg;
    "#767b87" = t.overlay;
    "#5f677f" = t.overlay;
    "#1e1e1e" = t.bgDarker;
    "#141414" = t.bgDarker;
    "#111217" = t.bgDarker;
    "#191919" = t.shadow;
    "#313131" = t.shadow;
    "#505050" = t.border;
    "#5a5a5a" = t.border;
    "#666" = t.border;
    "#92959d" = t.fgMuted;
    "#b4b4b4" = t.fgMuted;
    "#c3c3c3" = t.fgMuted;
    "#d2d2d2" = t.fg;
    "#d7d7d7" = t.fg;
    "#5796e8" = t.accent;
    "#39f" = t.link;
    "#009DFF" = t.link;
    "#9E4FFF" = t.accentAlt;
    "#ffffffc8" = t.fg;
    "#ffffffb4" = t.fg;
    "#ffffffd2" = t.fg;
    "#ffffff96" = t.fgMuted;
    "#ffffff78" = t.fgMuted;
    "#ffffff73" = t.disabledFg;
    "#ffffff" = t.fg;
    "#fff" = t.fg;
    "dark.color=black" = "dark.color=${t.bgDarker}";
    "text.focus.color=white" = "text.focus.color=${t.fg}";
  };
  light = {
    "#f5f6f7" = t.bg;
    "#f8f8f8" = t.bgDark;
    "#fbfbfc" = t.surface;
    "#fafbfb" = t.surface;
    "#eef2f2" = t.bgDark;
    "#f0f0f0" = t.bgDark;
    "#eaedf4" = t.bgDark;
    "#e7e8eb" = t.bgDark;
    "#e4e7ea" = t.bgDark;
    "#e1e4eb" = t.bgDarker;
    "#e1e1e1" = t.bgDarker;
    "#dfe3ed" = t.activeBg;
    "#d6d6d8" = t.activeBg;
    "#d2d2d2" = t.border;
    "#cfd6e6" = t.overlay;
    "#ccccce" = t.overlay;
    "#c9cfdb" = t.border;
    "#c8c8c8" = t.border;
    "#bebebe" = t.disabledFg;
    "#b8babf" = t.overlay;
    "#a5afc3" = t.borderStrong;
    "#9b9b9b" = t.fgMuted;
    "#646464" = t.fg;
    "#666" = t.fgMuted;
    "#5a5a5a" = t.fgMuted;
    "#505050" = t.fgMuted;
    "#323232" = t.fg;
    "#141414" = t.fg;
    "#000000c8" = t.fg;
    "#00000096" = t.fgMuted;
    "#0000007d" = t.fgMuted;
    "#00000073" = t.disabledFg;
    "#0057AE" = t.link;
    "#0078f0" = t.link;
    "#452886" = t.accentAlt;
    "#4c85cb" = t.accent;
    "#fff" = t.surface;
    "base.color=white" = "base.color=${t.surface}";
    "light.color=white" = "light.color=${t.surface}";
    "text.focus.color=white" = "text.focus.color=${t.selectionFg}";
    "=black" = "=${t.fg}";
  };
  colors =
    common
    // (
      if theme.variant == "dark"
      then dark
      else light
    );
  # Match longer source colors first: #ffffffc8 before #fff.
  keys = lib.sort (a: b: lib.stringLength a > lib.stringLength b) (lib.attrNames colors);
in
  lib.replaceStrings keys (map (key: colors.${key}) keys)
