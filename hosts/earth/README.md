# earth

earth is the second public VPS of the fleet. It hosts the staudenstuebler.de
WordPress site and is a second wg0 hub and DNS resolver next to mercury, so
wg0 clients keep working while mercury is down.

- Public web host for staudenstuebler.de (WordPress + MySQL, live and test slot)
- Second wg0 backbone hub (`10.10.1.3`, same peer set as mercury): the
  peer-to-peer backup VPN to every server
- NetBird client, like mercury
- Second private DNS endpoint for wg0 clients (Blocky on `10.10.1.3:53`)

Status: NixOS, managed by this flake since 2026-12 (reinstalled in place from
Ubuntu + Docker Compose; the old setup is in `git log -- hosts/earth`).

## Hosting

| | |
| --- | --- |
| Provider | netcup (KVM, `product_name` "KVM Server") |
| CPU / RAM | 4 vCPU / 3.8 GiB, no swap |
| Disk | `/dev/vda` 120 GB, disko layout copied from mercury (hybrid EF02 + ESP) |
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
| `npm.earth.staudenstuebler.de` | A `85.209.49.247` | `10.10.1.3` (via apex) | NPM is gone: delete the record |

Inside wg0 every earth name resolves to `10.10.1.3`. The `wg0Peers.earth`
endpoint (`earth.staudenstuebler.de:51821`) must therefore be resolved by a
non-wg0 resolver. For the same reason a reinstall must target the public IP
`85.209.49.247` literally.

## Setup (NixOS)

Follows mercury's conventions (`.claude/rules/hosts.md`).

| Component | Target |
| --- | --- |
| OS install | nixos-anywhere + disko + nixos-facter, in place on the same VPS, BIOS boot |
| Role | `server` role: native Traefik, Alloy shipping logs and metrics to deimos, `traefik.earth.lukashirsch.de` dashboard |
| Reverse proxy | native Traefik, Cloudflare DNS-01 with an earth-only token (`Zone:DNS:Edit` on `staudenstuebler.de` and `lukashirsch.de`); NPM and its admin host are gone |
| WordPress | two slots (slot1, slot2) as Podman quadlets, `wordpress:7.1` + `mysql:9.7` |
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
- `hosts/earth/_backup` (gitignored) holds the pre-migration backup, DB
  credentials included: never commit it. Its `stacks.tgz` has MySQL 8.0
  datadirs that 9.7 cannot open; restore from its `.sql` dumps.

### Restore

- **Disable mars rsync task 2 first**: its nightly `--delete` pull would
  mirror an empty or half-restored earth over the backup.
- The quadlets start on empty bind mounts. Stop `wordpress-slotN` and
  `mysql-slotN` and wipe `db-data`/`wp-data` before extracting: a fresh InnoDB
  instance mixed with the restored files corrupts it.
- `wp-config.php` is never regenerated, so it must eval
  `WORDPRESS_CONFIG_EXTRA` (`grep -c WORDPRESS_CONFIG_EXTRA` gives 1 per slot)
  and carry no static `WP_HOME`/`WP_SITEURL` defines.

### Open items

- MySQL 8.0 to 9.7 LTS is done (dump and reload into a fresh datadir); the
  old datadirs are kept as `db-data-mysql80` until deleted by hand.
- Review the `wp-file-manager` and `ultimate-member` plugins: both have had
  critical remote-takeover CVEs.
- NetBird clients resolve `test.staudenstuebler.de` publicly and arrive from
  their public IP, so they need a NetBird DNS entry pointing at earth's
  NetBird IP to pass `internal-ipallowlist`.
- The wg0 peer list is shared with mercury (`hubClients` in
  `secrets/wireguard-wg0.nix`). If a client ever needs a PSK on one hub only,
  it needs a per-hub flag.
- Unverified migration leftovers: Cloudflare `npm.earth.staudenstuebler.de`
  record, the netcup snapshot, `/root/stacks.tgz` on earth, `$HOME/earth-extra`
  on the Mac, public port 22 closed after the deploy.

## Reinstall

As in mercury's README (sops key via `--extra-files`, nixos-anywhere with
`--generate-hardware-config nixos-facter hosts/earth/facter.json`), against
`root@85.209.49.247`. Public SSH is closed and kexec drops wg0, so open public
SSH on the old system first or use the netcup console.

## Deploy

```bash
nix run nixpkgs#nixos-rebuild-ng -- switch --flake .#earth --build-host root@10.10.1.3 --target-host root@10.10.1.3
```
