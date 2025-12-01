#!/usr/bin/env bash
set -e -o pipefail

cd /usr/share/som-indexer/bin/

/usr/local/bin/docker-entrypoint.sh | tee > /usr/share/som-indexer/logs/console.log
