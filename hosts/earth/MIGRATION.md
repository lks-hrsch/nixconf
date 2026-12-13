# earth: Ubuntu to NixOS migration

Runbook for reinstalling earth in place (same VPS, same IP) from Ubuntu +
Docker Compose to the NixOS host defined in this repo. The install wipes
`/dev/vda`: nothing survives that is not in the backup. Target design and the
decisions behind it: [README.md](README.md).

## Status

- [ ] 1. Preconditions
- [ ] 2. Host definition in the repo (drafted and evaluating; secrets and `facter.json` pending)
- [ ] 3. Backup
- [ ] 4. Install
- [ ] 5. Restore data
- [ ] 6. Validation
- [ ] 7. Cleanup and follow-ups

## How earth differs from mercury's migration

Do not copy `hosts/mercury/MIGRATION.md` blindly:

| Topic | mercury | earth |
| --- | --- | --- |
| Firmware | BIOS (facter `uefi.supported: false`), hybrid EF02 + ESP disko | BIOS too: mercury's disko and grub settings carry over |
| SSH during install | public | ufw allows 22 on **wg0 only**, and kexec drops wg0 |
| Target address | `mercury.lukashirsch.de` | **`85.209.49.247` literally**: earth names resolve to `10.10.1.3` inside wg0 |
| Data | Docker named volumes | **bind mounts** in `/root/stacks/*`, MySQL needs a dump or a clean stop |
| Proxy | Traefik container to native Traefik | **NPM** (HTTP-01) to native Traefik (Cloudflare DNS-01) |
| wg0 | hub | second hub, keys only in `/etc/wireguard/wg0.conf` today. NixOS drops the mberger/mschuett peers and megan (`.69`, `.128`-`.131`, now NetBird): 11 peers left, 7 with a PSK |
| Off-host backup | none | mars rsync task 2 pulls `/root/stacks` nightly with `--delete` |

During the downtime wg0 clients fall back to mercury (both `10.10.1.1` and
`10.10.1.3` are in their DNS list). The site is down from the stop in step 3
until step 5.

---

## 1. Preconditions

- [ ] netcup SCP: console access works (needed if SSH or wg0 does not come up)
- [ ] Cloudflare: earth-only API token with `Zone:DNS:Edit` on
      `staudenstuebler.de` and `lukashirsch.de`
- [ ] NetBird dashboard: setup key for earth
- [ ] SOPS age key at `~/.config/sops/age/keys.txt`
- [ ] No `CHANGE_ME` left in `secrets/{secrets,stacks,wireguard}-earth.yaml`
      (`sops` each file): a placeholder root hash means no console login, a
      placeholder wg0 key means no tunnel
- [x] PSK map matches (checked 2026-12-13: identical to mercury's): on earth run
      `wg show wg0 preshared-keys | awk '{print $1, ($2=="(none)")?"no":"yes"}'`
      (prints no key) and compare with the `psk` entries of `clients` in
      `secrets/wireguard-wg0.nix`. The list copies mercury's; if earth differs
      (e.g. the Mac `10.10.1.64` sets a PSK for both hubs), `hubClients` needs
      a per-hub flag
- [x] `wp-config.php` reads the env (checked 2026-12-13: both slots eval it, `DB_HOST` from env): `grep -c WORDPRESS_CONFIG_EXTRA` and the
      `DB_HOST` line in both slots (step 5 has the fallback)

## 2. Host definition in the repo

Drafted: the files below exist. Shared with mercury: the spoke list and
`hubClients` in `secrets/wireguard-wg0.nix`, and the Blocky config in
`secrets/blocky-wg0.yml`. Earth runs its own Gatus (server role, like every
server): `monitoring.nix`, plus its callback URL on the Authelia `gatus`
client on mercury (`hosts/mercury/stacks/authelia.nix`). Deploy mercury
before earth so the OIDC login works.

Still to do: replace every `CHANGE_ME` in `secrets/secrets-earth.yaml`,
`secrets/stacks-earth.yaml` and `secrets/wireguard-earth.yaml`
(`sops secrets/<file>`), and add `gatus/oidc_client_secret` to
`secrets/stacks-earth.yaml` (the same value as in `stacks-mars-phobos.yaml`). Until `facter.json` exists (step 4), evaluating earth
throws, and so does `nix flake check`.


- [ ] `hosts/earth/configuration.nix`: `configurations.nixos."earth"`, imports
      `base`, `podman`, `netbird`, `server`, qemu-guest profile; facter report,
      hostname `earth` (fqdn `earth.lukashirsch.de`), netcup nameservers,
      `system.stateVersion`
- [ ] `hosts/earth/disk-config.nix`: copy mercury's (hybrid EF02 + ESP, boots BIOS)
- [ ] Network: mercury has no explicit eth0 config (DHCP). Confirm netcup
      DHCP hands earth `85.209.49.247`; otherwise set the static `/22`,
      gateway `85.209.48.1` and the IPv6 `/64` explicitly. Both access paths
      after the install depend on eth0
- [ ] `rsync` in `environment.systemPackages` (the mars pull and
      `wp-sync-slot` need it; no module installs it today)
- [ ] `hosts/earth/vpn.nix`: wg0 `10.10.1.3/24`, `listenPort = 51821`,
      `mtu = 1432`, peers shared with mercury (one list, each hub drops
      itself); NetBird client with its setup key, like mercury
- [x] Root `authorized_keys` includes the shared `ssh-public-key-mars` secret
      (checked 2026-12-13: same fingerprint as mars root's key),
      as on mercury. Check it is the key of mars's root (`/root/.ssh/id_ed25519.pub`),
      which rsync task 2 uses
- [ ] Firewall: `53` only on `wg0` and `wt0`. SSH stays public for the
      install deploy (lockout guard) and is closed in step 7
- [ ] `hosts/earth/traefik.nix`: env template (token, ACME email),
      `internal-ipallowlist` (`10.10.1.0/24`, `10.10.10.0/24`, proxy bridge)
- [ ] `hosts/earth/stacks/default.nix`: `proxy` network
- [ ] `hosts/earth/stacks/wordpress.nix`:
  - `liveSlot = "slot1"` in a `let`
  - slot1 and slot2 MySQL + WordPress quadlets, bind mounts
    `/root/stacks/wordpress-staudenstuebler-slotN/{db-data,wp-data}`, pinned `proxy` IPs
  - `WORDPRESS_CONFIG_EXTRA` deriving `WP_HOME`/`WP_SITEURL` from `HTTP_HOST`
  - routes: live slot gets `staudenstuebler.de` + `www.`, the other
    `test.staudenstuebler.de` with `internal-ipallowlist`
  - `wp-sync-slot <src> <dst>` and `wp-promote <slot>` scripts (both refuse the live slot)
  - 23:30 timer writing `db-dump.sql.gz` per slot
  - `gatusChecks.earth` for `https://staudenstuebler.de`
- [ ] `hosts/earth/stacks/blocky.nix`: bound to `10.10.1.3:53`, `customDNS`
      shared with `hosts/mercury/stacks/blocky.nix`
- [ ] `secrets/wireguard-earth.yaml`: `wg0/private-key` and every peer PSK
      from earth's current `wg0.conf` (same key, so no client changes)
- [ ] `secrets/stacks-earth.yaml`: per-slot MySQL root and user passwords
      (from the current compose files), Traefik token and ACME email, NetBird setup key
- [ ] `nix flake check --all-systems`, then a real build (`--build-on remote`
      in step 4 builds it if the Mac has no Linux builder)

## 3. Backup

On mars (TrueNAS UI): **disable rsync task 2** now. Otherwise its nightly
`--delete` pull mirrors a half-installed or empty earth over the backup.

On earth over `ssh earth-vpn`. The backup holds DB credentials: keep it in
`hosts/earth/_backup` (gitignored via `_backup/`) or outside the repo, never
committed.

```bash
mkdir -p /root/earth-backup
cp -a /etc/wireguard /root/earth-backup/wireguard
docker ps -a > /root/earth-backup/docker-ps.txt
ufw status verbose > /root/earth-backup/ufw.txt

# Logical dumps first, while MySQL runs
for s in slot1 slot2; do
  docker exec "wordpress-staudenstuebler-${s}-database-staudenstuebler-${s}-1" \
    sh -c 'exec mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --routines --triggers wordpress' \
    > "/root/earth-backup/${s}.sql"
done

# Then stop everything so db-data is consistent, and archive with numeric owners
for d in /root/stacks/*/; do [ -f "$d/compose.yml" ] && docker compose -f "$d/compose.yml" stop; done
tar --numeric-owner -czf /root/earth-backup/stacks.tgz -C /root stacks
tar -czf /root/earth-backup/root-dotfiles.tgz -C /root .bash_history .config .local .ssh
ls -lh /root/earth-backup
```

Copy it off the host and verify:

```bash
scp -r root@10.10.1.3:/root/earth-backup ./hosts/earth/_backup
tar -tzf hosts/earth/_backup/stacks.tgz | grep -c 'wp-data/wp-config.php$'   # 2
tail -1 hosts/earth/_backup/slot1.sql                                         # -- Dump completed
```

- [ ] `stacks.tgz` lists `db-data/` and `wp-data/` for slot1 and slot2
- [ ] both `.sql` dumps end with `-- Dump completed`
- [ ] `wireguard/wg0.conf` copied; its keys are in `secrets/wireguard-earth.yaml`
- [ ] netcup SCP: snapshot taken now, with the containers stopped (rollback path)

## 4. Install

Open SSH publicly for the install (ufw only allows it on wg0):

```bash
ufw allow 22/tcp
```

Prepare the sops key for first boot, so wg0 and the secrets come up at once:

```bash
rm -rf "$HOME/earth-extra"
mkdir -p "$HOME/earth-extra/etc/sops/age"
install -m 600 "$HOME/.config/sops/age/keys.txt" "$HOME/earth-extra/etc/sops/age/keys.txt"
```

Stage earth so the flake sees it. The flake only reads tracked files, and
nixos-anywhere writes `facter.json` into the working tree before it evaluates,
so track a placeholder first (evaluation throws until then):

```bash
echo '{}' > hosts/earth/facter.json
git add hosts/earth
```

Run from the Mac, against the **public IP**:

```bash
sudo -E nix run github:nix-community/nixos-anywhere -- \
  -L --build-on remote \
  --flake .#earth \
  --generate-hardware-config nixos-facter hosts/earth/facter.json \
  --extra-files "$HOME/earth-extra" \
  root@85.209.49.247
```

Then `git add hosts/earth/facter.json`.

## 5. Restore data

From the Mac:

```bash
scp hosts/earth/_backup/stacks.tgz root@10.10.1.3:/root/
```

On earth over `ssh root@10.10.1.3` (wg0), or the netcup console if wg0 is
not up. The quadlets started on empty bind mounts at first boot, so wipe those
before extracting: a fresh InnoDB instance mixed with the restored one corrupts it.

```bash
systemctl stop wordpress-slot{1,2}.service mysql-slot{1,2}.service
rm -rf /root/stacks/wordpress-staudenstuebler-slot{1,2}/{db-data,wp-data}
tar --numeric-owner -xzf /root/stacks.tgz -C /root \
  stacks/wordpress-staudenstuebler-slot1 stacks/wordpress-staudenstuebler-slot2

# wp-config.php is never regenerated, so WORDPRESS_CONFIG_EXTRA only works if
# the restored file evals it. Expect one hit per slot:
grep -c WORDPRESS_CONFIG_EXTRA /root/stacks/wordpress-staudenstuebler-slot{1,2}/wp-data/wp-config.php
# If a slot shows 0: put the host-derived WP_HOME/WP_SITEURL defines into that
# file in place of the static ones instead of deleting them.

# Drop the static URL defines (lines 5-6); WORDPRESS_CONFIG_EXTRA sets them now
sed -i "/define( 'WP_HOME'/d; /define( 'WP_SITEURL'/d" \
  /root/stacks/wordpress-staudenstuebler-slot{1,2}/wp-data/wp-config.php
systemctl start mysql-slot{1,2}.service wordpress-slot{1,2}.service
```

If MySQL refuses the copied `db-data`, start it on an empty dir and import
the `.sql` dump instead. NPM, watchtower, slot3 and the old Blocky config are
not restored.

## 6. Validation

- [ ] `wg show wg0`: handshakes with mercury, deimos, phobos, the Macs
- [ ] `netbird status`: connected
- [ ] `dig @10.10.1.3 deimos.mars.lukashirsch.de` returns `10.10.1.18`
- [ ] `https://staudenstuebler.de` and `https://www.staudenstuebler.de` load
      from outside wg0, valid cert, links stay on the same host
- [ ] `https://test.staudenstuebler.de` loads over wg0 and is refused from outside. NetBird
      clients resolve it publicly and arrive from their public IP, so they need a NetBird DNS
      entry for `test.staudenstuebler.de` pointing at earth's NetBird IP
- [ ] wp-admin login works on the live slot; media display
- [ ] `ss -tulpn`: only 80, 443, 51821 and NetBird's ports on the public IP; 22 and 53 on wg0/wt0
- [ ] `systemctl start <dump service>` writes both `db-dump.sql.gz`
- [ ] `wp-sync-slot slot1 slot2` works; `wp-sync-slot slot2 slot1` is refused
- [ ] `wp-promote slot2` runs (then sync back with `wp-sync-slot slot1 slot2`)
- [ ] `podman exec wordpress-slot1 printenv WORDPRESS_CONFIG_EXTRA` shows the `$_SERVER` code intact
- [ ] `https://www.staudenstuebler.de` redirects to the apex
- [ ] `podman ps` shows everything running after a reboot
- [ ] `https://gatus.earth.lukashirsch.de` logs in via Authelia; every Gatus shows the site green; Grafana has `instance="earth"`

## 7. Cleanup and follow-ups

- [x] Mars rsync task 2: re-enabled (no exclude; `db-data/` is copied too, the
      dump is the consistent DB backup); earth's new host key replaced on mars.
      Check the next run succeeds
- [ ] After wg0 and NetBird are verified: set `services.openssh.openFirewall = false`
      in `hosts/earth/stacks/default.nix` (done in the repo), deploy, confirm public 22 is closed
- [ ] Remove `/root/stacks.tgz` on earth and `$HOME/earth-extra` on the Mac
- [ ] Cloudflare: delete `npm.earth.staudenstuebler.de`
- [ ] Delete the netcup snapshot after a week of normal operation
- [ ] Update `hosts/earth/README.md` (Current = NixOS) and `.claude/rules/hosts.md` (earth role)
- [ ] Remove `docs/earth-tmux.md` (tmux comes from the flake now)
- [x] MySQL 8.0 to 9.7 LTS: dump and reload into a fresh datadir (no in-place path from
      8.0 to 9.x; 9.0 removed `mysql_native_password`). Old datadirs kept as `db-data-mysql80`
- [ ] Review `wp-file-manager` and `ultimate-member` plugin versions
