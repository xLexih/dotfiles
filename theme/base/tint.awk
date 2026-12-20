function linear(byte) {
  byte /= 255
  return byte <= 0.04045 ? byte / 12.92 : ((byte + 0.055) / 1.055) ^ 2.4
}

function encode(c) {
  c = c <= 0.0031308 ? 12.92 * c : 1.055 * c ^ (1 / 2.4) - 0.055
  return int((c < 0 ? 0 : c > 1 ? 1 : c) * 255 + 0.5)
}

function channel(hex, start) {
  return strtonum("0x" substr(hex, start, 2))
}

function oklab(hex,    r, g, b, l, m, s) {
  r = linear(channel(hex, 2))
  g = linear(channel(hex, 4))
  b = linear(channel(hex, 6))
  l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ^ (1 / 3)
  m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ^ (1 / 3)
  s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ^ (1 / 3)
  L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
  A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
  B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
}

function rgb(l, chroma, hue,    a, b, lc, mc, sc) {
  a = chroma * cos(hue)
  b = chroma * sin(hue)
  lc = (l + 0.3963377774 * a + 0.2158037573 * b) ^ 3
  mc = (l - 0.1055613458 * a - 0.0638541728 * b) ^ 3
  sc = (l - 0.0894841775 * a - 1.2914855480 * b) ^ 3
  R = 4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc
  G = -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc
  Blue = -0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc
  return R > -1e-4 && R < 1.0001 && G > -1e-4 && G < 1.0001 && Blue > -1e-4 && Blue < 1.0001
}

function tint(hex, chroma,    low, high, i) {
  oklab(hex)
  if (chroma <= sqrt(A * A + B * B)) return hex
  if (!rgb(L, chroma, hue)) {
    low = 0
    high = chroma
    for (i = 0; i < 24; i++) {
      chroma = (low + high) / 2
      if (rgb(L, chroma, hue)) low = chroma; else high = chroma
    }
    rgb(L, low, hue)
  }
  return sprintf("#%02x%02x%02x", encode(R), encode(G), encode(Blue))
}

function gnomeAccent(r, g, b,    max, min, h) {
  max = r > g ? r : g
  if (b > max) max = b
  min = r < g ? r : g
  if (b < min) min = b
  if (max - min < 26) return "slate"
  if (max == r) h = 60 * ((g - b) / (max - min))
  else if (max == g) h = 60 * ((b - r) / (max - min) + 2)
  else h = 60 * ((r - g) / (max - min) + 4)
  h = (h + 360) % 360
  if (h < 15 || h >= 345) return "red"
  if (h < 45) return "orange"
  if (h < 70) return "yellow"
  if (h < 160) return "green"
  if (h < 195) return "teal"
  if (h < 255) return "blue"
  if (h < 290) return "purple"
  return "pink"
}

NR == 1 {
  oklab($1)
  hue = atan2(B, A)
  scale = sqrt(A * A + B * B) / $2
  if (scale > 1) scale = 1
  next
}

{
  hex = tint($2, $3 * scale)
  r = channel(hex, 2)
  g = channel(hex, 4)
  b = channel(hex, 6)
  printf "s/@hex_%s@/%s/g\n", $1, substr(hex, 2)
  printf "s/@r_%s@/%d/g\ns/@g_%s@/%d/g\ns/@b_%s@/%d/g\n", $1, r, $1, g, $1, b
  if ($1 == "accent") printf "s/@gnomeAccent@/%s/g\n", gnomeAccent(r, g, b)
}
