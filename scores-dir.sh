#!/bin/sh
# /scores holds the shared high score table; nginx (uid 101) writes it.
# The container runs as nginx, so a host-mounted /scores must be owned by 101.
if [ ! -w /scores ]; then
    echo "scores-dir: /scores is not writable by uid $(id -u); chown it to 101:101 on the host" >&2
fi
exit 0
