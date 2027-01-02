-module(folio_release).
-export([listener/1, setup/0, health/1, provision/3]).

listener(false) -> {{127, 0, 0, 1}, development};
listener("https://" ++ [_ | _] = URL) -> {{0, 0, 0, 0}, list_to_binary(URL)};
listener(_) -> error(https_origin_required).

%% Run offline, before the web server or the cleanup worker opens the file.
setup() ->
    try
        #{database := File, models := Models} = Options = folio_notes:options(),
        sqlite = maps:get(adapter, Options, sqlite),
        ok = zev_store:maintenance(setup, Options, []),
        {ok, Store} = zev_store:open(File, Models),
        try
            ok = provision(Store, os:getenv("FOLIO_OWNER_PASSWORD"), os:getenv("FOLIO_LEE_PASSWORD"))
        after zev_store:close(Store) end
    catch _:_ ->
        io:put_chars(standard_error, "Check the disk, schema and writer configuration.\n"),
        halt(1)
    end.

%% An empty first deployment has no accounts. Never reset existing passwords.
provision(_, false, false) -> ok;
provision(Store, Owner, Lee) when is_list(Owner), is_list(Lee), Owner =/= Lee ->
    zev_store:transaction(Store, fun(Tx) ->
        maybe
            ok ?= ensure_writer(Tx, ~"owner", Owner),
            ensure_writer(Tx, ~"lee", Lee)
        end
    end);
provision(_, _, _) -> {error, invalid_credentials}.

ensure_writer(Store, Name, Text) ->
    Password = unicode:characters_to_binary(Text),
    case folio_writer:find(Store, Name) of
        not_found ->
            case folio_writer:create(Store, Name, Password) of
                {ok, Name} -> ok;
                Error -> Error
            end;
        Account ->
            case folio_writer:verify(Account, Password) of
                {ok, Name} -> ok;
                _ -> {error, check_writer}
            end
    end.

health(_) ->
    Result = zev_pool:run(folio_notes, #{wait => 500}, fun(Store) ->
        folio_writer:find(Store, ~"owner")
    end),
    case Result of
        {ok, _} -> zev_http:text(200, ~"ok");
        not_found -> zev_http:text(200, ~"ok");
        _ -> zev_http:text(503, ~"unavailable")
    end.
