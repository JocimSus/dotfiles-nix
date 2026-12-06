final: _prev: {
  jocim = import ./default.nix { pkgs = final; };
  inherit (final.jocim) gtnh-java_17_25;
}
