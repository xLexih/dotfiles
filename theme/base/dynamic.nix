let
  shared = {
    overlay = "dominant.outline_variant";
    fg = "dominant.on_surface";
    fgMuted = "dominant.on_surface_variant";
    accent = "vivid.primary";
    accentAlt = "dominant.primary";
    red = "vivid.error";
    green = "vivid.green";
    yellow = "vivid.yellow";
    blue = "vivid.blue";
    cyan = "vivid.cyan";
  };
in {
  roles = {
    dark =
      shared
      // {
        bg = "dominant.surface_container_low";
        bgDark = "dominant.surface";
        bgDarker = "dominant.surface_container_lowest";
        surface = "dominant.surface_container_high";
        accentBright = "vivid.primary_fixed";
        shadow = "dominant.shadow";
      };
    light =
      shared
      // {
        bg = "dominant.surface";
        bgDark = "dominant.surface_container";
        bgDarker = "dominant.surface_container_highest";
        surface = "dominant.surface_container_lowest";
        accentBright = "vivid.on_primary_fixed_variant";
        shadow = "dominant.surface_dim";
      };
  };

  sameSource.accentAlt = "vivid.tertiary";

  tint = {
    reference = 0.05;
    dark = {
      bgDarker = 0.024;
      bgDark = 0.032;
      bg = 0.04;
      surface = 0.056;
      overlay = 0.07;
      fg = 0.024;
      fgMuted = 0.05;
    };
    light = {
      surface = 0.006;
      bg = 0.012;
      bgDark = 0.02;
      bgDarker = 0.03;
      overlay = 0.03;
      shadow = 0.03;
      fg = 0.05;
      fgMuted = 0.055;
    };
  };
}
