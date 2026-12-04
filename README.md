# nixconf

- <https://mynixos.com>

``` bash
sudo nix-store --gc
sudo nix-store --optimise
sudo nix-store --verify --check-contents --repair

# list generations 
sudo nix-env --list-generations --profile /nix/var/nix/profiles/system
nix-env --list-generations --profile ~/.local/state/nix/profiles/home-manager

# delete generations older than 14d
sudo nix-env --delete-generations 14d --profile /nix/var/nix/profiles/system
nix-env --delete-generations 14d --profile ~/.local/state/nix/profiles/home-manager

# complet clean up which deletes all generations
sudo nix-collect-garbage --delete-old
```

on nixos:

``` bash
# update
sudo nix flake update

# apply configuration
sudo nixos-rebuild switch --upgrade --flake ".#lkshrsch-workstation"

# release upgrade (new NixOS release, kernel, PAM/greetd or dbus changes):
# install as the next boot entry instead of switching the running session, then reboot
sudo nixos-rebuild boot --flake ".#lkshrsch-workstation" && reboot
```

build a nixos on nixos:

``` bash
nix run nixpkgs#nixos-rebuild-ng -- switch --flake .#mercury --target-host root@10.10.1.1 --use-substitutes

nix run nixpkgs#nixos-rebuild-ng -- switch --flake .#phobos --target-host root@192.168.1.12 --use-substitutes
nix run nixpkgs#nixos-rebuild-ng -- switch --flake .#deimos --target-host root@192.168.1.13 --use-substitutes
```

on darwin:

- <https://github.com/DeterminateSystems/nix-installer>
- <https://docs.determinate.systems/determinate-nix>
- <https://nixcademy.com/posts/nix-on-macos/>

``` bash
# update 
sudo determinate-nixd upgrade
sudo nix flake update

# apply configuration
sudo nix run nix-darwin -- switch --flake ".#MacBook-000553" # initial setup
sudo darwin-rebuild switch --flake ".#MacBook-000553"
```

build a nixos on darwin:

<!-- https://github.com/NixOS/nixpkgs/issues/439945 -->

``` bash
# build on deimos because of memory problems on the VPS
nix run nixpkgs#nixos-rebuild-ng -- switch --flake .#mercury --build-host root@10.10.1.18 --target-host root@10.10.1.1 --use-substitutes --option sandbox false
nix run nixpkgs#nixos-rebuild-ng -- switch --flake .#mercury --build-host root@192.168.1.13 --target-host root@10.10.1.1 --use-substitutes --option sandbox false

nix run nixpkgs#nixos-rebuild-ng -- switch --flake .#phobos --build-host root@192.168.1.12 --target-host root@192.168.1.12 --use-substitutes

nix run nixpkgs#nixos-rebuild-ng -- switch --flake .#deimos --build-host root@10.10.1.18 --target-host root@10.10.1.18 --use-substitutes
nix run nixpkgs#nixos-rebuild-ng -- switch --flake .#deimos --build-host root@192.168.1.13 --target-host root@192.168.1.13 --use-substitutes
```

## working with git-crypt

``` bash
# add a new gpg user
gpg --armor --export <KEYID> > new-public-key.asc
gpg --import new-public-key.asc
gpg --edit-key <KEYID>
# Type: trust
# Select trust level (usually 5 for ultimate if you verified it)
# Type: quit
git-crypt add-gpg-user <KEYID>

# unlock the repository
git-crypt unlock
```

## working with sops

``` bash
# edit secrets
SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt sops secrets/secrets.yaml
```

## linting

``` bash
❯ nix fmt                                # format every .nix file
❯ nix run nixpkgs#statix -- check .      # anti-pattern lints
❯ nix run nixpkgs#deadnix -- --fail .    # unused bindings/args
```
