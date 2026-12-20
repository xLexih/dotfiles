#!/usr/bin/env bash
# Render a wallpaper palette into an empty staging directory: theme-render IMAGE DIR
set -Eeuo pipefail

wallpaper=$1
work=$2
image=$wallpaper
case ${image,,} in
  *.svg | *.svgz)
    image=$work/source.png
    resvg --width 512 "$wallpaper" "$image" || exit 65
    ;;
esac

brightness=$(magick '-[0]' -background black -alpha remove -colorspace Gray \
  -resize '64x64!' -format '%[fx:mean>=0.5]' info: <"$image") || exit 65
case $brightness in
  0) variant=dark ;;
  1) variant=light ;;
  *) echo "theme: cannot determine brightness of $wallpaper" >&2; exit 1 ;;
esac

scheme() {
  matugen image "$image" --dry-run --json hex --config "$matugen_config" --mode "$variant" "$@"
}

scheme --source-color-index 0 >"$work/dominant.json"
scheme --prefer saturation >"$work/vivid.json"

jq -er --slurpfile dominant "$work/dominant.json" --slurpfile vivid "$work/vivid.json" --arg mode "$variant" '
  def seed($scheme): $scheme.colors.source_color.default.color;
  . as $mapping
  | {dominant: $dominant[0], vivid: $vivid[0]} as $schemes
  | seed($schemes.dominant) as $source
  | .roles[$mode] + (if $source == seed($schemes.vivid) then .sameSource else {} end)
  | "\($source) \($mapping.tint.reference)",
    (to_entries[]
      | (.value | split(".")) as [$scheme, $role]
      | ($schemes[$scheme].colors[$role].default.color | ascii_downcase) as $hex
      | if $hex | test("^#[0-9a-f]{6}$")
        then "\(.key) \($hex) \($mapping.tint[$mode][.key] // 0)"
        else error("Invalid color for \(.key): \($hex)") end)
' "$mapping" | awk -f "$tint" >"$work/colors.sed"

dir=$work/dynamic
cp -rL "$templates/$variant" "$dir"
chmod -R u+w "$dir"
find "$dir" -type f -exec sed -i -f "$work/colors.sed" {} +
jq -e --arg wallpaper "$wallpaper" '.wallpaper = $wallpaper' "$dir/theme.json" >"$work/metadata"
mv -T "$work/metadata" "$dir/theme.json"
