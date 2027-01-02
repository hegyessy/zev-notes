-module(folio_database).
-export([options/1]).

options(Models) ->
    case {os:getenv("FOLIO_DB", "sqlite"), os:getenv("ZEV_DATABASE", "")} of
        {"sqlite", ""} -> #{database => "data/folio.sqlite3", models => Models};
        {"sqlite", File} -> #{database => File, models => Models};
        {"postgres", ""} -> postgres(Models);
        _ -> error(check_database_selection)
    end.

postgres(Models) ->
    Host = required("PGHOST"),
    case lists:any(fun(C) -> lists:member(C, "/,@") end, Host) of
        true -> error(invalid_pg_host);
        false -> ok
    end,
    Port = port(required("PGPORT")),
    case required("PGSSLMODE") of
        "verify-full" -> ok;
        _ -> error(verified_tls_required)
    end,
    Connection = #{host => Host, port => Port, timeout => 4000,
        database => required("PGDATABASE"), username => required("PGUSER"),
        password => required("PGPASSWORD"), ssl => required,
        ssl_opts => [{verify, verify_peer}, {cacertfile, required("PGSSLROOTCERT")},
            {server_name_indication, Host},
            {customize_hostname_check,
                [{match_fun, public_key:pkix_verify_hostname_match_fun(https)}]}]},
    %% Serialize grants, notebook writes and cleanup in this single app instance.
    #{models => Models, adapter => zev_postgres, size => 1, timeout => 5000,
      database => #{connection => Connection, schema => ~"folio"}}.

port(Text) ->
    case string:to_integer(Text) of
        {N, []} when N >= 1, N =< 65535 -> N;
        _ -> error(invalid_pg_port)
    end.

required(Name) ->
    case os:getenv(Name, "") of
        "" -> error({missing_environment, Name});
        Value -> Value
    end.
