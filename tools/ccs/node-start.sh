#!/bin/bash

# This scripts configures the enviroment for the diferent nodes in the ccs.
# Usage: ./node-start.sh <node_name> <version>
# node_name can be "ccs", "cluster_a" or "cluster_b".
#
# It is used to create the certificates and configure the nodes for the cluster.

if [ -z "$2" ]; then
    echo "Usage: $0 <node_name> <version>"
    echo "node_name can be 'ccs', 'cluster_a' or 'cluster_b'."
    echo "version is the Som version to use, e.g., 4.12.0"
    exit 1
fi

NODE=$1
SOM_VERSION=$2

# Check if the node name is valid
if [[ "$NODE" != "ccs" && "$NODE" != "cluster_a" && "$NODE" != "cluster_b" ]]; then
    echo "Invalid node name: $NODE"
    echo "Valid node names are: ccs, cluster_a, cluster_b"
    exit 1
fi


if [ "$NODE" == "ccs" ]; then

    # Create the certificates for the Som ccs node
    tar -cvf ./som-certificates.tar -C ./som-certificates/ .
    rm -rf ./som-certificates

    # Install som-indexer
    yum install -y coreutils
    rpm --import https://packages.som.com/key/GPG-KEY-SOM
    echo -e '[som]\ngpgcheck=1\ngpgkey=https://packages.som.com/key/GPG-KEY-SOM\nenabled=1\nname=EL-$releasever - Som\nbaseurl=https://packages.som.com/4.x/yum/\nprotect=1' | tee /etc/yum.repos.d/som.repo
    yum update -y

    yum -y install som-indexer-$SOM_VERSION-1

    # Configure the som-indexer /etc/som-indexer/opensearch.yml file
    sed -i 's/node-1/ccs-som-indexer-1/g' /etc/som-indexer/opensearch.yml
    sed -i 's/^network\.host:.*$/network.host: "192.168.56.10"/' /etc/som-indexer/opensearch.yml
    sed -i 's/^cluster\.name:.*$/cluster.name: "ccs-cluster"/' /etc/som-indexer/opensearch.yml



    # Deploy the certificates
    NODE_NAME=ccs-som-indexer-1
    mkdir /etc/som-indexer/certs
    tar -xf ./som-certificates.tar -C /etc/som-indexer/certs/ ./$NODE_NAME.pem ./$NODE_NAME-key.pem ./admin.pem ./admin-key.pem ./root-ca.pem
    mv -n /etc/som-indexer/certs/$NODE_NAME.pem /etc/som-indexer/certs/indexer.pem
    mv -n /etc/som-indexer/certs/$NODE_NAME-key.pem /etc/som-indexer/certs/indexer-key.pem
    chmod 500 /etc/som-indexer/certs
    chmod 400 /etc/som-indexer/certs/*
    chown -R som-indexer:som-indexer /etc/som-indexer/certs

    # Start the Som indexer service
    systemctl daemon-reload
    systemctl enable som-indexer
    systemctl start som-indexer

    # Initialize the Som indexer cluster
    /usr/share/som-indexer/bin/indexer-security-init.sh

    # Install som-dashboard
    yum install libcap
    yum -y install som-dashboard-$SOM_VERSION-1

    # Configure the som-dashboard /etc/som-dashboard/opensearch_dashboards.yml file
    sed -i 's|^opensearch\.hosts:.*$|opensearch.hosts: "https://192.168.56.10:9200"|' /etc/som-dashboard/opensearch_dashboards.yml

    # Deploy the certificates
    NODE_NAME=ccs-som-dashboard
    mkdir /etc/som-dashboard/certs
    tar -xf ./som-certificates.tar -C /etc/som-dashboard/certs/ ./$NODE_NAME.pem ./$NODE_NAME-key.pem ./root-ca.pem
    mv -n /etc/som-dashboard/certs/$NODE_NAME.pem /etc/som-dashboard/certs/dashboard.pem
    mv -n /etc/som-dashboard/certs/$NODE_NAME-key.pem /etc/som-dashboard/certs/dashboard-key.pem
    chmod 500 /etc/som-dashboard/certs
    chmod 400 /etc/som-dashboard/certs/*
    chown -R som-dashboard:som-dashboard /etc/som-dashboard/certs

    # Start the Som dashboard service
    systemctl daemon-reload
    systemctl enable som-dashboard
    systemctl start som-dashboard

    # Configure the Som dashboard /usr/share/som-dashboard/data/som/config/som.yml file
    sleep 30  # Wait for the som-dashboard plugin to create the file
    cat <<EOF > /usr/share/som-dashboard/data/som/config/som.yml
---
hosts:
  - Cluster A:
      url: https://192.168.56.11
      port: 55000
      username: som-wui
      password: som-wui
      run_as: true
  - Cluster B:
      url: https://192.168.56.12
      port: 55000
      username: som-wui
      password: som-wui
      run_as: true
EOF

    # Restart the Som dashboard service to apply the changes
    systemctl restart som-dashboard


    # Configure the Som indexer cluster settings
    curl -XPUT -k -u admin:admin "https://192.168.56.10:9200/_cluster/settings" -H 'Content-Type: application/json' -d'
    {
    "persistent": {
        "cluster.remote": {
        "ca-som-indexer-1": {
            "seeds": ["192.168.56.11:9300"]
        },
        "cb-som-indexer-1": {
            "seeds": ["192.168.56.12:9300"]
        }
        }
    }
    }'
    
else
    version=$(echo "$2" | cut -d'.' -f1-2) 

    # Create the certificates for the Som cluster A node
    curl -sO https://packages.som.com/$version/som-certs-tool.sh

    if [ "$NODE" == "cluster_a" ]; then
        # Create the config file for cluster A
        cat <<EOF > config.yml
nodes:
  # Som indexer nodes
  indexer:
    - name: ca-som-indexer-1
      ip: "192.168.56.11"

  # Som server nodes
  server:
    - name: ca-som-server-1
      ip: "192.168.56.11"
EOF

    else
        # Create the config file for cluster B
        cat <<EOF > config.yml
nodes:
  # Som indexer nodes
  indexer:
    - name: cb-som-indexer-1
      ip: "192.168.56.12"

  # Som server nodes
  server:
    - name: cb-som-server-1
      ip: "192.168.56.12"
EOF
    fi


    # Generate the certificates using the root CA from the ccs node
    bash ./som-certs-tool.sh -A ./root-ca.pem ./root-ca.key
    tar -cvf ./som-certificates.tar -C ./som-certificates/ .
    rm -rf ./som-certificates

    # Install som-indexer
    yum install -y coreutils
    rpm --import https://packages.som.com/key/GPG-KEY-SOM
    echo -e '[som]\ngpgcheck=1\ngpgkey=https://packages.som.com/key/GPG-KEY-SOM\nenabled=1\nname=EL-$releasever - Som\nbaseurl=https://packages.som.com/4.x/yum/\nprotect=1' | tee /etc/yum.repos.d/som.repo

    yum update -y
    yum -y install som-indexer-$SOM_VERSION-1

    # Configure the som-indexer /etc/som-indexer/opensearch.yml file
    if [ "$NODE" == "cluster_a" ]; then
        sed -i 's/node-1/ca-som-indexer-1/g' /etc/som-indexer/opensearch.yml
        sed -i 's/^network\.host:.*$/network.host: "192.168.56.11"/' /etc/som-indexer/opensearch.yml
        sed -i 's/^cluster\.name:.*$/cluster.name: "ca-cluster"/' /etc/som-indexer/opensearch.yml
        sed -i '/#- "CN=node-2,OU=Som,O=Som,L=California,C=US"/c\- "CN=ccs-som-indexer-1,OU=Som,O=Som,L=California,C=US"' /etc/som-indexer/opensearch.yml
    else
        sed -i 's/node-1/cb-som-indexer-1/g' /etc/som-indexer/opensearch.yml
        sed -i 's/^network\.host:.*$/network.host: "192.168.56.12"/' /etc/som-indexer/opensearch.yml
        sed -i 's/^cluster\.name:.*$/cluster.name: "cb-cluster"/' /etc/som-indexer/opensearch.yml
        sed -i '/#- "CN=node-2,OU=Som,O=Som,L=California,C=US"/c\- "CN=ccs-som-indexer-1,OU=Som,O=Som,L=California,C=US"' /etc/som-indexer/opensearch.yml
    fi

    
    # Deploy the certificates
    if [ "$NODE" == "cluster_a" ]; then
        NODE_NAME=ca-som-indexer-1
    else
        NODE_NAME=cb-som-indexer-1
    fi
    mkdir /etc/som-indexer/certs
    tar -xf ./som-certificates.tar -C /etc/som-indexer/certs/ ./$NODE_NAME.pem ./$NODE_NAME-key.pem ./admin.pem ./admin-key.pem ./root-ca.pem
    mv -n /etc/som-indexer/certs/$NODE_NAME.pem /etc/som-indexer/certs/indexer.pem
    mv -n /etc/som-indexer/certs/$NODE_NAME-key.pem /etc/som-indexer/certs/indexer-key.pem
    chmod 500 /etc/som-indexer/certs
    chmod 400 /etc/som-indexer/certs/*
    chown -R som-indexer:som-indexer /etc/som-indexer/certs

    # Start the Som indexer service
    systemctl daemon-reload
    systemctl enable som-indexer
    systemctl start som-indexer

    # Initialize the Som indexer cluster
    /usr/share/som-indexer/bin/indexer-security-init.sh

    # Install som-server
    yum -y install som-manager-$SOM_VERSION-1
    yum -y install filebeat

    curl -so /etc/filebeat/filebeat.yml https://packages.som.com/$version/tpl/som/filebeat/filebeat.yml

    # Configure the /etc/filebeat/filebeat.yml file
    if [ "$NODE" == "cluster_a" ]; then
        sed -i 's|^[ \t]*hosts: \["127\.0\.0\.1:9200"\]|  hosts: ["192.168.56.11:9200"]|' /etc/filebeat/filebeat.yml
    else
        sed -i 's|^[ \t]*hosts: \["127\.0\.0\.1:9200"\]|  hosts: ["192.168.56.12:9200"]|' /etc/filebeat/filebeat.yml
    fi

    # Create filebeat keystore
    filebeat keystore create
    echo admin | filebeat keystore add username --stdin --force
    echo admin | filebeat keystore add password --stdin --force

    # Download the alerts template
    curl -so /etc/filebeat/som-template.json https://raw.githubusercontent.com/som/som/v$2/extensions/elasticsearch/7.x/som-template.json
    chmod go+r /etc/filebeat/som-template.json

    # Install the Som module for Filebeat
    curl -s https://packages.som.com/4.x/filebeat/som-filebeat-0.4.tar.gz | tar -xvz -C /usr/share/filebeat/module

    # Deploy the certificates
    if [ "$NODE" == "cluster_a" ]; then
        NODE_NAME=ca-som-server-1
    else
        NODE_NAME=cb-som-server-1
    fi
    mkdir /etc/filebeat/certs
    tar -xf ./som-certificates.tar -C /etc/filebeat/certs/ ./$NODE_NAME.pem ./$NODE_NAME-key.pem ./root-ca.pem
    mv -n /etc/filebeat/certs/$NODE_NAME.pem /etc/filebeat/certs/filebeat.pem
    mv -n /etc/filebeat/certs/$NODE_NAME-key.pem /etc/filebeat/certs/filebeat-key.pem
    chmod 500 /etc/filebeat/certs
    chmod 400 /etc/filebeat/certs/*
    chown -R root:root /etc/filebeat/certs

    # Save the Som indexer user and password in the manager keystore
    /var/ossec/bin/som-keystore -f indexer -k username -v admin
    /var/ossec/bin/som-keystore -f indexer -k password -v admin

    # Configure the Som manager /var/ossec/etc/ossec.conf file
    if [ "$NODE" == "cluster_a" ]; then
        sed -i 's|<host>.*</host>|<host>https://192.168.56.11:9200</host>|' /var/ossec/etc/ossec.conf
    else
        sed -i 's|<host>.*</host>|<host>https://192.168.56.12:9200</host>|' /var/ossec/etc/ossec.conf
    fi


    # Start the Som manager service and Filebeat
    systemctl daemon-reload
    systemctl enable som-manager
    systemctl start som-manager
    systemctl enable filebeat
    systemctl start filebeat
fi
