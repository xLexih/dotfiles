# Tern from Stencil's signed upstream release. Tern detects the Nix store:
# self-update, desktop integration and managed omp stay off.
{
  addDriverRunpath,
  alsa-lib,
  autoPatchelfHook,
  fetchurl,
  lib,
  libglvnd,
  libpulseaudio,
  libxcb,
  libxkbcommon,
  linux-pam,
  pipewire,
  stdenv,
  vulkan-loader,
  wayland,
  webkitgtk_4_1,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "stencil-tern";
  version = "1.0.1";
  build = "20261220-234644-5803524";

  # Hash from the release's signed tern-build-manifest.txt.
  src = fetchurl {
    url = "https://dl.stencil.so/builds/tern/${finalAttrs.build}/Tern-${finalAttrs.version}-linux-x86_64.tar.gz";
    hash = "sha256-qfRVenGzHYBBJRl0kqe/fIhLm3tZ7EF+lfrjcYFf23E=";
  };

  sourceRoot = "tern";
  dontStrip = true;
  dontAutoPatchelf = true;
  nativeBuildInputs = [addDriverRunpath autoPatchelfHook];
  buildInputs = [stdenv.cc.cc.lib];

  # Tern dlopens these, so they go into RUNPATH instead of LD_LIBRARY_PATH,
  # which would leak into every shell Tern starts.
  runtimeDependencies = map lib.getLib [
    alsa-lib
    libglvnd
    libpulseaudio
    libxcb
    libxkbcommon
    linux-pam
    pipewire
    vulkan-loader
    wayland
    webkitgtk_4_1
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 tern $out/bin/tern
    install -Dm644 -t $out/share/doc/stencil-tern LICENSE THIRD-PARTY-NOTICES.txt
    runHook postInstall
  '';

  # Tern writes its entries and icons with `tern register`. The file-type
  # entry is left out: it would claim folders, text and images system-wide.
  postFixup = ''
    autoPatchelf $out
    addDriverRunpath $out/bin/tern
    home=$(mktemp -d)
    HOME=$home XDG_DATA_HOME=$home/share XDG_CONFIG_HOME=$home/config \
      $out/bin/tern register >/dev/null
    install -Dm644 -t $out/share/applications \
      $home/share/applications/so.stencil.tern.desktop \
      $home/share/applications/so.stencil.tern.url.desktop
    cp -r $home/share/icons $out/share/
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    $out/bin/tern --version | grep -F "tern ${finalAttrs.version} "
  '';

  meta = {
    description = "Native terminal with sessions that outlive the window";
    homepage = "https://stencil.so/tern";
    changelog = "https://github.com/stencil-hq/tern/blob/main/app/tern/CHANGELOG.md";
    license = lib.licenses.mit;
    sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    mainProgram = "tern";
    platforms = ["x86_64-linux"];
  };
})
