# opentakserver-manet

Deploys OpenTAKServer ([milsimdk/ots-docker](https://github.com/milsimdk/ots-docker)) on Debian-based MANET nodes (CM4, Debian 13). For OpenWrt OpenMANET devices use the `opentakserver` role instead.

## What it does

1. Marks `docker0`, `br-*` and `veth*` as unmanaged for systemd-networkd. MANET's catch-all `.network` file otherwise strips the addresses from Docker's bridges.
2. Writes `/etc/docker/daemon.json` with `iptables`, `ip6tables` and `ip-forward` disabled, **before** Docker is installed. Docker therefore never touches the MANET nftables ruleset or forwarding. Published ports work through `docker-proxy`.
3. Adds forward accepts so `docker0` and `br-*` can reach the uplink. MANET already masquerades the uplink (same idea as putting `br-cloudtak` in OpenWrt's `lan` zone). A networkd-dispatcher hook and a systemd path unit re-apply the rules after `manet-uplink-dispatch` flushes the filter chain.
4. Installs `docker.io`, `docker-cli` and `docker-compose` from Debian.
5. Downloads the upstream ots-docker tarball (MANET images have no `git`) and replaces its `compose.yaml` with [`bash/opentakserver/compose.yaml`](../../../bash/opentakserver/compose.yaml).
6. Creates `.env` with a random `POSTGRESQL_PASSWORD` if none exists. An existing `.env` is never overwritten.
7. With `opentakserver_manet_letsencrypt: true`, copies the Let's Encrypt certificate chain and key to the node. Their paths on the control machine come from `opentakserver_manet_letsencrypt_fullchain` and `opentakserver_manet_letsencrypt_key`, set in the inventory (for example from `~/.acme.sh`). They are never stored in the repo. nginx then serves it on the web UI (8440) and certificate enrollment (8446) ports. The TAK API (8443) and CoT streaming (8089) keep the OpenTAKServer certificate, because they verify client certificates against the OpenTAKServer CA.
8. Runs `docker compose up -d --build`, retrying because PostGIS can fail its healthcheck on first init, then waits for `/api/health`.
9. With `opentakserver_manet_dns_names` set, writes `/etc/dnsmasq.d/opentakserver.conf`. The node's dnsmasq then resolves those names to the node's EUD gateway address, without needing the internet. MANET only rewrites `mesh-eud.conf`, so this drop-in survives address changes, but the address inside it does not follow them. Rerun the role with `--tags ots-dns` after the node's address changes.

## Constraints on MANET

- Containers reach the internet through MANET's uplink masquerade and the Docker egress forward rules above. Image builds still use host networking (`build.network: host` in the compose file).

- MediaMTX uses `network_mode: host` and is behind the `mediamtx` compose profile. Enable it with `opentakserver_manet_compose_profiles: ["mediamtx"]`.
- OpenTAKServer is reachable from the mesh and from the uplink network, because MANET's input chain accepts the uplink interface. This matches the OpenWrt setup.
- Only EUDs that use this node for DNS (its hotspot and wired clients) resolve the local names. Clients on other nodes or on the uplink get the public DuckDNS answer instead.
- Only the listed names are overridden, never the whole `marmal.duckdns.org` zone. Other hosts in that zone, such as the build server, keep their public addresses.
- After acme.sh renews the certificate, rerun with `--tags ots-certs` to copy it and restart nginx.

## Usage

```bash
cd ansible
MANET_RADIO_PASSWORD='...' ansible-playbook playbooks/opentakserver-manet.yml --check --diff
MANET_RADIO_PASSWORD='...' ansible-playbook playbooks/opentakserver-manet.yml
```

Tags: `ots-docker`, `ots-egress`, `ots-fetch`, `ots-nginx`, `ots-certs`, `ots-up`, `ots-dns`.

Connect clients to `ots.marmal.duckdns.org` rather than an IP address, so the certificate name matches.

The default web UI login is `administrator` / `password`. Change it after the first deploy.

## Variables

See [`defaults/main.yml`](defaults/main.yml).
