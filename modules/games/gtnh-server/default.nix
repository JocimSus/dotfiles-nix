{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.gtnh-server;

  # We don't allow eula=false anyways
  eulaFile = builtins.toFile "eula.txt" ''
    # eula.txt managed by NixOS Configuration
    eula=true
  '';

  cfgToString = v: if builtins.isBool v then lib.boolToString v else toString v;

  serverPropertiesFile = (pkgs.formats.javaProperties { }).generate "server.properties" (
    lib.mapAttrs (_: cfgToString) cfg.serverProperties
  );
  configure = pkgs.writeShellScript "configure-gtnh" ''
    set -eu
    ln -sfnT ${eulaFile} eula.txt
    ${lib.optionalString cfg.declarative ''
      if [[ -f server.properties && ! -e server.properties.stateful ]]; then
        cp server.properties server.properties.stateful
      fi
      tmp=$(mktemp -p .)
      trap 'rm -f "$tmp"' EXIT
      if [[ -f ${cfg.package}/lib/gtnh-server/server.properties ]]; then
        cat ${cfg.package}/lib/gtnh-server/server.properties > "$tmp"
      fi
      printf '\n' >> "$tmp"
      cat ${serverPropertiesFile} >> "$tmp"
      mv -T "$tmp" server.properties
    ''}
    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (name: source: ''
        dest=${lib.escapeShellArg name}
        [[ "$(realpath -m -- "$dest")" = "$PWD/$dest" ]]
        mkdir -p -- "$(dirname -- "$dest")"
        if [[ -f "$dest" && ! -e ".gtnh-original/$dest" ]]; then
          install -Dm600 -- "$dest" ".gtnh-original/$dest"
        fi
        tmp=$(mktemp -p "$(dirname -- "$dest")")
        install -m600 -- ${lib.escapeShellArg "${source}"} "$tmp"
        mv -T -- "$tmp" "$dest"
      '') cfg.managedConfigFiles
    )}
  '';

  stopScript = pkgs.writeShellScript "gtnh-server-stop" ''
    echo stop > ${config.systemd.sockets.gtnh-server.socketConfig.ListenFIFO}

    # Wait for the PID of the gtnh server to disappear before
    # returning, so systemd doesn't attempt to SIGKILL it.
    while kill -0 "$1" 2> /dev/null; do
      sleep 1s
    done
  '';

  # To be able to open the firewall, we need to read out port values in the
  # server properties, but fall back to the defaults when those don't exist.
  # These defaults are from https://minecraft.wiki/w/Server.properties#Java_Edition
  defaultServerPort = 25565;

  serverPort = cfg.serverProperties.server-port or defaultServerPort;

  rconPort =
    if cfg.serverProperties.enable-rcon or false then
      cfg.serverProperties."rcon.port" or 25575
    else
      null;

  queryPort =
    if cfg.serverProperties.enable-query or false then
      cfg.serverProperties."query.port" or 25565
    else
      null;

in
{
  options = {
    services.gtnh-server = {

      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          If enabled, start a Minecraft Server. The server
          data will be loaded from and saved to
          {option}`services.gtnh-server.dataDir`.
        '';
      };

      declarative = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Whether to use a declarative Minecraft server configuration.
          Only if set to `true`, the option
          {option}`services.gtnh-server.serverProperties` will be
          applied.
        '';
      };

      eula = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Whether you agree to [Mojangs EULA](https://www.minecraft.net/eula).
          This option must be set to `true` to run Minecraft server.
        '';
      };

      dataDir = lib.mkOption {
        type = lib.types.path;
        default = "/var/lib/gtnh-server";
        description = ''
          Directory to store Minecraft database and other state/data files.
        '';
      };

      openFirewall = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Whether to open ports in the firewall for the server.
        '';
      };

      serverProperties = lib.mkOption {
        type =
          with lib.types;
          attrsOf (oneOf [
            bool
            int
            str
          ]);
        default = { };
        example = lib.literalExpression ''
          {
            server-port = 43000;
            difficulty = 3;
            gamemode = 1;
            max-players = 5;
            motd = "NixOS Minecraft server!";
            white-list = true;
            enable-rcon = true;
          }
        '';
        description = ''
          Minecraft server properties for the server.properties file. Only has
          an effect when {option}`services.gtnh-server.declarative`
          is set to `true`. See
          <https://minecraft.wiki/w/Server.properties#Java_Edition>
          for documentation on these values.
        '';
      };

      managedConfigFiles = lib.mkOption {
        type = lib.types.attrsOf lib.types.path;
        default = { };
        description = "Config files to copy into config/ or serverutilities/ on each start. Sources are public in the Nix store.";
      };

      package = lib.mkOption {
        type = lib.types.package;
        default = pkgs.gtnh-java_17_25.gtnh-server-2-8-4;
        defaultText = lib.literalExpression "pkgs.gtnh-java_17_25.gtnh-server-2-8-4";
        description = "GTNH server package.";
      };

      jvmOpts = lib.mkOption {
        type = lib.types.separatedString " ";
        default = "-Xms2G -Xmx6G";
        description = "JVM options for the GTNH server.";
      };
    };
  };

  config = lib.mkIf cfg.enable {

    users.users.gtnh = {
      description = "GTNH server service user";
      home = cfg.dataDir;
      createHome = true;
      isSystemUser = true;
      group = "gtnh";
    };
    users.groups.gtnh = { };

    systemd.sockets.gtnh-server = {
      bindsTo = [ "gtnh-server.service" ];
      socketConfig = {
        ListenFIFO = "/run/gtnh-server.stdin";
        SocketMode = "0660";
        SocketUser = "gtnh";
        SocketGroup = "gtnh";
        RemoveOnStop = true;
        FlushPending = true;
      };
    };

    systemd.services.gtnh-server = {
      description = "GTNH Server Service";
      wantedBy = [ "multi-user.target" ];
      requires = [ "gtnh-server.socket" ];
      after = [
        "network.target"
        "gtnh-server.socket"
      ];

      environment = {
        DATA_DIR = toString cfg.dataDir;
        JVM_OPTS = cfg.jvmOpts;
        GTNH_CONFIGURE = toString configure;
      };
      serviceConfig = {
        ExecStart = "${cfg.package}/bin/gtnh-server";
        ExecStop = "${stopScript} $MAINPID";
        Restart = "on-failure";
        TimeoutStopSec = "5min";
        User = "gtnh";
        WorkingDirectory = cfg.dataDir;

        StandardInput = "socket";
        StandardOutput = "journal";
        StandardError = "journal";

        # Hardening
        CapabilityBoundingSet = [ "" ];
        DeviceAllow = [ "" ];
        LockPersonality = true;
        PrivateDevices = true;
        PrivateTmp = true;
        PrivateUsers = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHome = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectProc = "invisible";
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
        ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        RestrictSUIDSGID = true;
        SystemCallArchitectures = "native";
        UMask = "0077";
      };

      preStart = lib.optionalString (!(cfg.package.configuresAfterPrepare or false)) "${configure}";
    };

    networking.firewall = lib.mkIf cfg.openFirewall (
      if cfg.declarative then
        {
          allowedUDPPorts = lib.optional (queryPort != null) queryPort;
          allowedTCPPorts = [
            serverPort
          ]
          ++ lib.optional (rconPort != null) rconPort;
        }
      else
        {
          allowedTCPPorts = [ defaultServerPort ];
        }
    );

    assertions = [
      {
        assertion = lib.all (
          name:
          builtins.match "(config|serverutilities)/.+" name != null
          && lib.all (
            part:
            !(builtins.elem part [
              ""
              "."
              ".."
            ])
          ) (lib.splitString "/" name)
        ) (builtins.attrNames cfg.managedConfigFiles);
        message = "managedConfigFiles destinations must be relative files below config/ or serverutilities/";
      }
      {
        assertion = cfg.eula;
        message =
          "You must agree to Mojangs EULA to run gtnh-server."
          + " Read https://account.mojang.com/documents/minecraft_eula and"
          + " set `services.gtnh-server.eula` to `true` if you agree.";
      }
    ];

  };
}
