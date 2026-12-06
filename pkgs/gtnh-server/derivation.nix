{
  lib,
  stdenvNoCC,
  python3,
  util-linux,
  coreutils,
  fetchurl,
  makeWrapper,
  unzip,

  jre_headless,
  version,
  url,
  sha256,
  javaVersion,
}:
let
  isJava8 = javaVersion < 17;
  forgeJar =
    if isJava8 then "forge-1.7.10-10.13.4.1614-1.7.10-universal.jar" else "lwjgl3ify-forgePatches.jar";
in
stdenvNoCC.mkDerivation {
  pname = "gtnh-server";
  inherit version;

  src = fetchurl {
    inherit url sha256;
  };

  nativeBuildInputs = [
    makeWrapper
    unzip
  ];

  dontUnpack = true;
  installPhase = ''
    runHook preInstall
    pack="$out/lib/gtnh-server"
    mkdir -p "$pack" "$out/bin"
    unzip -q "$src" -d "$pack"
    test -f "$pack/${forgeJar}"
    test -d "$pack/libraries"
    test -d "$pack/mods"
    test -f "$pack/server.properties"
    ${lib.optionalString (!isJava8) ''test -f "$pack/java9args.txt"''}
    makeWrapper ${stdenvNoCC.shell} "$out/bin/gtnh-server" \
      --set-default JAVA_BIN ${lib.getExe jre_headless} \
      --set-default DATA_DIR /var/lib/gtnh-server \
      --set PACK_DIR "$pack" \
      --set PACK_VERSION ${lib.escapeShellArg version} \
      --set FORGE_JAR ${forgeJar} \
      --set GTNH_PREPARE ${./prepare.py} \
      --prefix PATH : ${
        lib.makeBinPath [
          python3
          util-linux
          coreutils
        ]
      } \
      --add-flags ${./launch.sh}
    runHook postInstall
  '';

  passthru = {
    configuresAfterPrepare = true;
    updateScript = ./update.py;
  };

  meta = {
    description = "Greg Tech New Horizons Server";
    homepage = "https://www.gtnewhorizons.com/";
    license = lib.licenses.unfreeRedistributable;
    platforms = lib.platforms.linux;
  };
}
