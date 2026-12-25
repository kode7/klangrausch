#!/bin/bash
# ssh to the gaming PC, identity checked against its stored host key.
# tools/pc.env (not in git) may set PC=user@host and PC_KEY=name of the host key in known_hosts.
[ -f "$(dirname "$0")/pc.env" ] && . "$(dirname "$0")/pc.env"
exec ssh -o BatchMode=yes -o ConnectTimeout=6 -o StrictHostKeyChecking=yes ${PC_KEY:+-o HostKeyAlias=$PC_KEY} "${PC:-deck@steamdeck.local}" "$@"
