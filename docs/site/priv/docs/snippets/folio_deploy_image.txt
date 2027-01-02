FROM erlang:28.5.0.11 AS build
WORKDIR /src
COPY rebar.config rebar.lock ./
COPY config/ config/
COPY src/ src/
COPY priv/ priv/
RUN rebar3 as prod release

FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates libncurses6 libssl3t64 libsqlite3-0 util-linux \
    && rm -rf /var/lib/apt/lists/* && useradd --create-home folio
WORKDIR /opt/folio
COPY --from=build /src/_build/prod/rel/folio/ ./
COPY bin/render /usr/local/bin/folio-start
ENV HOME=/home/folio ERL_EPMD_ADDRESS=127.0.0.1 ERL_CRASH_DUMP_SECONDS=0
ENTRYPOINT ["sh", "/usr/local/bin/folio-start"]
