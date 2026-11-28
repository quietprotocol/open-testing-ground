#!/bin/bash
# Allow Docker bridges to reach the MANET uplink. Docker itself leaves the
# firewall alone (iptables: false); MANET already masquerades all traffic out
# the uplink. This only adds the missing forward accepts.
#
# manet-uplink-dispatch flushes inet filter forward on every gateway update,
# so this script must run again afterwards (networkd-dispatcher + path unit).
set -euo pipefail

ENV_FILE=/run/manet-uplink.env
[[ -r "$ENV_FILE" ]] || exit 0
# shellcheck disable=SC1090
source "$ENV_FILE"

[[ "${UPLINK_MODE:-}" == "gateway" ]] || exit 0
iface=${UPLINK_IFACE:-}
[[ -n "$iface" ]] || exit 0

rules=$(nft -a list chain inet filter forward 2>/dev/null || true)

add_if_missing() {
    local comment=$1
    shift
    if grep -Fq "comment \"$comment\"" <<<"$rules"; then
        return 0
    fi
    nft add rule inet filter forward "$@" comment "$comment"
    rules=$(nft -a list chain inet filter forward 2>/dev/null || true)
}

add_if_missing docker-egress-out-docker0 \
    iifname "docker0" oifname "$iface" accept
add_if_missing docker-egress-out-br \
    iifname "br-*" oifname "$iface" accept
add_if_missing docker-egress-in-docker0 \
    iifname "$iface" oifname "docker0" ct state established,related accept
add_if_missing docker-egress-in-br \
    iifname "$iface" oifname "br-*" ct state established,related accept
