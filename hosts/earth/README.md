# earth

earth is the second public VPS of the fleet. It hosts the staudenstuebler.de
WordPress site and is a second wg0 hub and DNS resolver next to mercury, so
wg0 clients keep working while mercury is down.

- Public web host for staudenstuebler.de (WordPress + MySQL, live and test slot)
- Second wg0 backbone hub (`10.10.1.3`, same peer set as mercury): the
  peer-to-peer backup VPN to every server
- NetBird client, like mercury
- Second private DNS endpoint for wg0 clients (Blocky on `10.10.1.3:53`)

Status: **still Ubuntu + Docker Compose, not managed by this flake.** The
migration is planned in [MIGRATION.md](MIGRATION.md). Until it is done,
"Current" below is the truth and "Target" is the plan.

## Hosting

| | |
| --- | --- |
| Provider | netcup (KVM, `product_name` "KVM Server") |
| CPU / RAM | 4 vCPU / 3.8 GiB, no swap |
| Disk | `/dev/vda` 120 GB (Ubuntu: 1 MB bios_grub, 1 GB `/boot`, 119 GB `/`) |
| Firmware | BIOS (no `/sys/firmware/efi`), same as mercury |
| IPv4 | `85.209.49.247/22`, gateway `85.209.48.1` |
| IPv6 | `2a03:4000:41:7e7:b4cc:11ff:fefe:8cd0/64` (no AAAA records published) |
| wg0 | `10.10.1.3/24`, listen `51821/udp` |

## DNS names

Both zones are on Cloudflare (the same account as lukashirsch.de).

| Name | Public record | wg0 Blocky override | Target use |
| --- | --- | --- | --- |
| `earth.staudenstuebler.de` | A `85.209.49.247` | `10.10.1.3` | host name, wg0 peer endpoint |
| `earth.lukashirsch.de` | CNAME `earth.staudenstuebler.de` | `10.10.1.3` | fqdn, `traefik.earth.lukashirsch.de` dashboard |
| `staudenstuebler.de` | A `85.209.49.247` | `10.10.1.3` | live slot |
| `www.staudenstuebler.de` | CNAME `earth.staudenstuebler.de` | `10.10.1.3` (via apex) | live slot |
| `test.staudenstuebler.de` | CNAME `earth.staudenstuebler.de` | `10.10.1.3` (via apex) | test slot, wg0 + NetBird only |
| `npm.earth.staudenstuebler.de` | A `85.209.49.247` | `10.10.1.3` (via apex) | removed with NPM |

Inside wg0 every earth name resolves to `10.10.1.3`. The `wg0Peers.earth`
endpoint (`earth.staudenstuebler.de:51821`) must therefore be resolved by a
non-wg0 resolver.

## Current state (Ubuntu 26.04, Docker Compose)

Everything lives in `/root/stacks/<stack>/compose.yml` with bind mounts next to
it (no named Docker volumes).

| Stack | Container | Image | Purpose | Exposure |
| --- | --- | --- | --- | --- |
| `external-access` | nginx-proxy-manager | `jc21/nginx-proxy-manager:latest` | Reverse proxy + Let's Encrypt (HTTP-01), mounts the Docker socket | `80`, `443` public |
| `wordpress-staudenstuebler-slot1` | wordpress + mysql | `wordpress:7.1`, `mysql:8.0` | Live site (1.7 GB) | `staudenstuebler.de`, `www.` |
| `wordpress-staudenstuebler-slot2` | wordpress + mysql | `wordpress:7.1`, `mysql:8.0` | Test site (1.1 GB) | `test.staudenstuebler.de`, wg0 only |
| `wordpress-staudenstuebler-slot3` | (not running) | same | Empty spare slot (16 KB) | none |
| `dns` | blocky | `spx01/blocky:latest` | wg0 resolver, `customDNS` mirrors mercury's | `10.10.1.3:53` tcp+udp |
| `maintanance` | watchtower | `nickfedor/watchtower:latest` | Daily image updates at 01:00, cleanup on | none |

Host level:

- **wg-quick `wg0`** from `/etc/wireguard/wg0.conf`: 16 peers (11 with a
  preshared key). The peer set matches mercury's `vpn.nix` list, with mercury
  (`10.10.1.1`, endpoint `5.45.99.133:51821`) in place of earth.
- **ufw**: allows `443`, `51821/udp`, and `22/tcp` on wg0 only. Port `80` is
  open anyway because Docker publishes around ufw.
- **NPM proxy hosts**: `npm.earth.staudenstuebler.de` (NPM admin, port 81) and
  `test.staudenstuebler.de` are restricted to `allow 10.10.1.1/24; deny all`;
  the live site is open. No redirection hosts, streams or custom certs.
- **WordPress**: each slot's `wp-data/wp-config.php` hardcodes its URL
  (`WP_HOME`/`WP_SITEURL`, slot1 `https://staudenstuebler.de`, slot2
  `https://test.staudenstuebler.de`). MySQL runs with
  `--default-authentication-plugin=mysql_native_password`, database
  `wordpress`, user `wordpress_user`.
- **`/root/stacks/sync-slots.sh <src> <dst>`** rsyncs `db-data/` and `wp-data/`
  between slots. It copies live MySQL files and overwrites the target's
  `wp-config.php` (and with it the target's URL).
- **Backup**: TrueNAS rsync task 2 on mars pulls `root@10.10.1.3:/root/stacks`
  daily at 00:00 into `/mnt/pool/backup/server/earth/root` (archive, compress,
  `--delete`, `--no-perms`, mars root's default key). The MySQL files are
  copied live, so the DB copy is crash-consistent at best. `pool/backup` has
  only a weekly snapshot (task 18, Sunday 00:00, kept 8 weeks).
- No monitoring, no NetBird client. Pending: 24 apt updates and a reboot.

## Target state (NixOS)

Follows mercury's conventions (`.claude/rules/hosts.md`).

| Component | Target |
| --- | --- |
| OS install | nixos-anywhere + disko + nixos-facter, in place on the same VPS, BIOS boot |
| Role | `server` role: native Traefik, Alloy shipping logs and metrics to deimos, `traefik.earth.lukashirsch.de` dashboard |
| Reverse proxy | native Traefik, Cloudflare DNS-01 with an earth-only token (`Zone:DNS:Edit` on `staudenstuebler.de` and `lukashirsch.de`); NPM and its admin host are gone |
| WordPress | two slots (slot1, slot2) as Podman quadlets, `wordpress:7.1` + `mysql:8.0`; slot3 is dropped |
| Slot data | stays in `/root/stacks/wordpress-staudenstuebler-slotN/{db-data,wp-data}` |
| Blocky | Podman quadlet on `10.10.1.3:53`, `customDNS` shared with mercury (one source) |
| wg0 | `networking.wg-quick.interfaces.wg0`, same private key and `10.10.1.3`; peer list shared with mercury |
| NetBird | client with a setup key from sops, like mercury |
| Image updates | `autoUpdate = "registry"` (replaces watchtower) |
| Uptime | own Gatus (`gatus.earth.lukashirsch.de`, server role); every Gatus checks `https://staudenstuebler.de` |
| Firewall | public: `80`, `443`, `51821/udp` (+ NetBird's own ports); SSH and DNS on `wg0` and `wt0` only |

### Live and test slot (blue/green)

- One Nix value, `liveSlot` (`"slot1"` or `"slot2"`), decides which slot gets
  `staudenstuebler.de` + `www.`; the other gets `test.staudenstuebler.de`
  behind `internal-ipallowlist` (wg0 `10.10.1.0/24`, NetBird `10.10.10.0/24`).
- WordPress derives `WP_HOME`/`WP_SITEURL` from the request's host
  (`WORDPRESS_CONFIG_EXTRA` in the slot's sops env file, since quadlet leaves
  `$` unescaped for systemd; the static defines in
  `wp-config.php` are removed), so a slot works under either name and a sync
  never breaks a URL. `www.` redirects to the apex (Traefik middleware), so
  there is one canonical host.
- Workflow:
  1. `wp-sync-slot <live> <test>` brings test up to date.
  2. Work on `test.staudenstuebler.de`.
  3. `wp-promote <test>` rewrites `test.staudenstuebler.de` to
     `staudenstuebler.de` in that slot's database (wp-cli `search-replace`,
     which keeps serialized PHP data intact; plain SQL would break it).
  4. Flip `liveSlot` and deploy. Traefik restarts on the route change, about a
     second of dropped requests.
  5. The old live slot is now test; next cycle starts at step 1.
- Anything written on the live site between step 1 and step 4 (comments, form
  entries, statistics, Ultimate Member signups) is lost on the switch. Accepted:
  sync right before working and keep cycles short.
- `wp-sync-slot <src> <dst>` (installed by Nix) refuses when `dst` is the live
  slot, stops the target, loads a `mysqldump --single-transaction` of the
  source into it, rsyncs `wp-data` and starts the target. The source stays up.
  Replaces `sync-slots.sh`.

### Backups

- A NixOS timer on earth at 23:30 writes a `mysqldump --single-transaction` of
  each slot to `/root/stacks/wordpress-staudenstuebler-slotN/db-dump.sql.gz`.
- Mars rsync task 2 keeps pulling all of `/root/stacks`, `db-data/` included.
  The live `db-data/` copy may be inconsistent; restore from the dump.
- No daily snapshot on `pool/backup` for now (only the weekly one).

### After the migration

- Upgrade MySQL `8.0` (end of life since April 2026) to `8.4` LTS as its own
  step. `mysql_native_password` is off by default in 8.4.
- Review the `wp-file-manager` and `ultimate-member` plugins: both have had
  critical remote-takeover CVEs.

## Deploy (after migration)

```bash
nix run nixpkgs#nixos-rebuild-ng -- switch --flake .#earth --build-host root@10.10.1.3 --target-host root@10.10.1.3
```
