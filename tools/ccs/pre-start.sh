#!/bin/bash

# This scripts creates the necesary certificates for the Som ccs.
# Usage: ./pre-start.sh

if [ -z "$1" ]; then
    echo "Usage: $0 <version>"
    echo "version is the Som version to use, e.g., 4.12.0"
    exit 1
fi

# Delete the last part of the version as it is not needed for the script
# For example, if the version is 4.12.0, we will use 4.12
version=$(echo "$1" | cut -d'.' -f1-2)  

curl -sO https://packages.som.com/$version/som-certs-tool.sh

chmod +x ./som-certs-tool.sh

cat <<EOF > config.yml
nodes:
  # som indexer nodes
  indexer:
    - name: ccs-som-indexer-1
      ip: "192.168.56.10"

  # Som dashboard nodes
  dashboard:
    - name: ccs-som-dashboard
      ip: "192.168.56.10"
EOF


# Once the config file is created, the certificates can be generated
OPENSSL_CONF="/etc/ssl/openssl.cnf" ./som-certs-tool.sh -A

rm -f som-certs-tool.sh config.yml
