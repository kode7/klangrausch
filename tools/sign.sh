#!/bin/bash
# Signs a catalog: tools/sign.sh catalog.json key.pem > catalog.signed. The first line is the signature, then
# comes the catalog as it is; app/scripts/modules.gd reads it.
set -euo pipefail
seal=$(openssl dgst -sha256 -sign "$2" "$1" | openssl base64 -A)
[ -n "$seal" ]; echo "$seal"; cat "$1"
