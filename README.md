<div align="center">

  # NixOS .files 
  [![NixOS Unstable](https://img.shields.io/badge/NixOS-unstable-blue.svg?style=for-the-badge&labelColor=282828&logo=NixOS&logoColor=458588&color=458588)](https://nixos.org)

</div>

## Directory Structure
```bash
.
├── hosts/              # configurations for each host.
│   ├── msi-laptop/ 
│   └── server/
├── modules/            # reusable modules for each host
│   ├── games/          # game server configurations
│   ├── hardware/       # hardware related configurations
│   ├── packages/       # custom packages
│   ├── services/       # modules for the default services namespace
│   └── system/         # system related configurations
├── scripts/            # user scripts
└── secrets/            # sops secrets
```

## Usage
### Prerequisites
* NixOS machine with `nix.settings.experimental-features = [ "nix-command" "flakes" ];` enabled.

### Installation
1. Clone this repository and rename it to .dotfiles:
```bash
git clone --depth 1 https://github.com/JocimSus/dotfiles-nix
mv dotfiles-nix/ .dotfiles/
cd .dotfiles
```

2. Create your own host configuration under `hosts/`: <br>
**NOTE**: change the hostname inside of `configuration.nix` to your own `hostname`.
```bash
mkdir -p hosts/$(hostname) 

# Generate a hardware config
# sudo nixos-generate-config --show-hardware-config > hosts/$(hostname)/hardware-configuration.nix

# or copy your existing hardware config
sudo cp /etc/nixos/hardware-configuration.nix hosts/$(hostname)/hardware-configuration.nix

# Copy configuration as a template
cp hosts/msi-laptop/*.nix hosts/$(hostname)/
cp hosts/msi-laptop/.config hosts/$(hostname)/
# Note: After copying, delete the template's hardware-configuration.nix 
# and use the one generated for your specific machine.
```

3. Rebuild with the template configuration:
```bash
# Change to the hostname inside of configuration.nix
sudo nixos-rebuild switch --flake .#<hostname>
```

4. Setup sops-nix
```bash
mkdir -p ~/.config/sops/age
nix-shell -p ssh-to-age --run "ssh-to-age -private-key -i ~/.ssh/id_ed25519 > ~/.config/sops/age/keys.txt"

# Get the public key
age-keygen -y ~/.config/sops/age/keys.txt
```

# GTNH server

Run these from the repository root on a Linux Nix builder. The server test uses four virtual CPUs, 8 GiB of guest RAM and a disposable 16 GiB disk. It enables the Minecraft EULA option in its guest.

nix build --impure --no-link -L -f tests/gtnh-server package
nix build --impure --no-link -L -f tests/gtnh-server launcher
nix build --impure --no-link -L -f tests/gtnh-server service
nix build --impure --no-link -L -f tests/gtnh-server server

The launcher check exercises two small pack releases. The service check boots a fixture service in stateful and declarative configurations. The server check starts the actual pinned release, requests a ServerUtilities backup through the console FIFO, extracts it into a separate directory and starts the server again.

## Configuring a server

In this repository’s host configuration, import the GTNH service and the package overlay as shown below. Allow the unfree gtnh-server package and enable services.gtnh-server. Set eula = true if you accept the Minecraft EULA. The existing data directory default is /var/lib/minecraft.

```nix
imports = [ ../../modules/games/gtnh-server inputs.self.modules.nixos.jocim ];

services.gtnh-server = {
  enable = true;
  eula = true;
  declarative = true;
  serverProperties.motd = "Our GTNH server";
  managedConfigFiles."serverutilities/serverutilities.cfg" = ./serverutilities.cfg;
};
```

With declarative properties enabled, Nix reapplies the pack defaults and your overrides on each start. Sources of declared settings are readable in the Nix store. A selected mod config gets a writable copy and its pre-existing file is saved under .gtnh-original/. Removing the declaration leaves the live copy in place.

For an upgrade, first stop the server and rehearse on a copy of its data directory. Start legacy installations carrying only .gtnh-version with their installed pack version once to establish the file manifest. An upgrade replaces untouched shipped defaults. For a locally edited file, compare the incoming default in .gtnh-incoming/<version>/ with the active copy. A locally replaced pack JAR stops the upgrade with its path. Keep a stopped copy of the whole directory for rollback since switching a NixOS generation does not roll back world data. ServerUtilities uses its own backup schedule and retention.
