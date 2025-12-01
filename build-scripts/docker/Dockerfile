# Som Docker Copyright (C) 2017, Som Inc. (License GPLv2)
FROM amazonlinux:2023 AS builder

ARG VERSION
ARG INDEXER_TAR_NAME

RUN yum update -y && yum install openssl tar findutils shadow-utils jq -y

COPY ${INDEXER_TAR_NAME} /

COPY config/opensearch.yml /

COPY config/config.yml /

COPY config/config.sh /

RUN bash config.sh

################################################################################
# Build stage 1 (the actual Som indexer image):
#
# Copy som-indexer from stage 0
# Add entrypoint

################################################################################
FROM amazonlinux:2023

ENV USER="som-indexer" \
    GROUP="som-indexer" \
    NAME="som-indexer" \
    INSTALL_DIR="/usr/share/som-indexer"

RUN yum update -y && yum install curl-minimal shadow-utils findutils hostname jq -y

RUN getent group $GROUP || groupadd -r -g 1000 $GROUP

RUN useradd --system \
    --uid 1000 \
    --no-create-home \
    --home-dir $INSTALL_DIR \
    --gid $GROUP \
    --shell /sbin/nologin \
    --comment "$USER user" \
    $USER

WORKDIR $INSTALL_DIR

COPY entrypoint.sh /

COPY config/securityadmin.sh /

RUN chmod 700 /entrypoint.sh && chmod 700 /securityadmin.sh

RUN chown 1000:1000 /*.sh

COPY --from=builder --chown=1000:1000 /debian/som-indexer/usr/share/som-indexer /usr/share/som-indexer
COPY --from=builder --chown=0:0 /debian/som-indexer/usr/lib/systemd /usr/lib/systemd
COPY --from=builder --chown=0:0 /debian/som-indexer/usr/lib/sysctl.d /usr/lib/sysctl.d
COPY --from=builder --chown=0:0 /debian/som-indexer/usr/lib/tmpfiles.d /usr/lib/tmpfiles.d

RUN chown -R 1000:1000 /usr/share/som-indexer

RUN mkdir -p /var/lib/som-indexer && chown 1000:1000 /var/lib/som-indexer && \
    mkdir -p /usr/share/som-indexer/logs && chown 1000:1000 /usr/share/som-indexer/logs && \
    mkdir -p /run/som-indexer && chown 1000:1000 /run/som-indexer && \
    mkdir -p /var/log/som-indexer && chown 1000:1000 /var/log/som-indexer && \
    chmod 700 /usr/share/som-indexer && \
    chmod 600 /usr/share/som-indexer/config/jvm.options && \
    chmod 600 /usr/share/som-indexer/config/opensearch.yml

USER som-indexer

# Services ports
EXPOSE 9200

ENTRYPOINT ["/entrypoint.sh"]
# Dummy overridable parameter parsed by entrypoint
CMD ["opensearchwrapper"]
