{stdenv}:
stdenv.mkDerivation {
  pname = "hid-send";
  version = "0.0.1";
  src = ./.;

  buildPhase = ''
    runHook preBuild
    $CXX -std=c++17 -Wall -Wextra -O2 hid_send.cpp -o hid-send
    runHook postBuild
  '';

  doCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  checkPhase = ''
    runHook preCheck
    error_expect() {
      if ./hid-send ./missing-device "$1" 2>error || ! grep -Fq "$2" error; then
        echo "Expected '$2' for report '$1'" >&2
        cat error >&2
        exit 1
      fi
    }

    for report in "" :01 01::ff 01: 100 000 -1 +1 ' 1' 0x1 1g; do
      error_expect "$report" 'Invalid byte'
    done
    error_expect 00:1:ff:AF 'Unable to open device'
    printf -v report 'ff:%.0s' {1..255}
    error_expect "''${report}ff" 'Unable to open device'
    error_expect "''${report}ff:ff" 'Report exceeds 256 bytes'
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 hid-send $out/bin/hid-send
    runHook postInstall
  '';

  meta.mainProgram = "hid-send";
}
