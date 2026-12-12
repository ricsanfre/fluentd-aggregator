# Renovate reads this default to detect new fluent/fluentd releases, and the release
# workflow overrides TAG per matrix entry. Keep it equal to the newest entry in
# .github/workflows/build.yml: [matrix].base
ARG TAG=v1.20.1-debian-1.1

FROM fluent/fluentd:${TAG}

# Elasticsearch client + output plugin are build args because one base image serves two
# images that cannot be mixed: the ES 8 and the ES 9 variant. fluent-plugin-elasticsearch
# 5.x talks ES 8 only, 6.x talks ES 9 only (it validates the server major at startup and
# sends the ES 9 media type), and the plugin gemspec does not pin the client gem, so the
# pair has to be pinned together. Defaults reproduce the newest published ES 8 image; the
# workflow matrix passes the ES 9 pair for the -es9 tag.
ARG ES_GEM_VERSION=8.18.0
ARG ES_PLUGIN_VERSION="~> 5.4.3"

# UPDATE BASE IMAGE WITH PLUGINS

# Use root account to use apk
USER root

# --conservative keeps the fluentd that ships with the base image: without it the
# plugins pull a newer fluentd gem and the published tag stops describing its content
# (v1.18-debian-1 ended up running fluentd 1.19.0 because of exactly that).
RUN buildDeps="sudo make gcc g++ libc-dev" \
 && apt-get update \
 && apt-get install -y --no-install-recommends $buildDeps \
 && sudo gem install --conservative elasticsearch -v "${ES_GEM_VERSION}" \
 && sudo gem install --conservative fluent-plugin-elasticsearch -v "${ES_PLUGIN_VERSION}" \
 && sudo gem install --conservative fluent-plugin-prometheus -v '~> 2.2' \
 && sudo gem install --conservative fluent-plugin-record-modifier -v '~> 2.2'\
 && sudo gem install --conservative fluent-plugin-grafana-loki -v '~> 1.2'\
 && sudo gem sources --clear-all \
 && SUDO_FORCE_REMOVE=yes \
    apt-get purge -y --auto-remove \
                  -o APT::AutoRemove::RecommendsImportant=false \
                  $buildDeps \
 && rm -rf /var/lib/apt/lists/* \
 && rm -rf /tmp/* /var/tmp/* /usr/lib/ruby/gems/*/cache/*.ge


# COPY AGGREGATOR CONF FILES
COPY ./conf/fluent.conf /fluentd/etc/
COPY ./conf/forwarder.conf /fluentd/etc/
COPY ./conf/prometheus.conf /fluentd/etc/

# COPY entry
COPY entrypoint.sh /fluentd/entrypoint.sh

# Provenance labels. The ES major is derived from the client gem version so it stays
# correct for ad-hoc builds that pass only the version build args.
LABEL org.opencontainers.image.title="fluentd-aggregator" \
      org.opencontainers.image.description="Fluentd aggregator image with the Elasticsearch, Prometheus, record-modifier and Loki plugins" \
      org.opencontainers.image.source="https://github.com/ricsanfre/fluentd-aggregator" \
      io.ricsanfre.elasticsearch.client-version="${ES_GEM_VERSION}" \
      io.ricsanfre.elasticsearch.compatible-major="${ES_GEM_VERSION%%.*}" \
      io.ricsanfre.fluent-plugin-elasticsearch.version="${ES_PLUGIN_VERSION}"

# Environment variables
ENV FLUENTD_OPT=""

# Run as fluent user. Do not need to have privileges to access /var/log directory
USER fluent
ENTRYPOINT ["tini",  "--", "/fluentd/entrypoint.sh"]
CMD ["fluentd"]
