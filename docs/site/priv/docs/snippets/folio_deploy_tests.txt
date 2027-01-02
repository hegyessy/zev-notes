-module(folio_release_tests).
-include_lib("eunit/include/eunit.hrl").

listener_test() ->
    ?assertEqual({{127,0,0,1}, development}, folio_release:listener(false)),
    ?assertEqual({{0,0,0,0}, ~"https://folio.example"}, folio_release:listener("https://folio.example")),
    ?assertError(https_origin_required, folio_release:listener("http://folio.example")).

provision_test() ->
    {ok, _} = application:ensure_all_started(zev_sqlite),
    File = "demo-" ++ binary_to_list(binary:encode_hex(crypto:strong_rand_bytes(12))),
    {ok, Store} = zev_store:open(File, [folio_writer]),
    try
        ok = zev_store:migrate(Store),
        One = "example for writer one",
        Two = "example for writer two",
        ok = folio_release:provision(Store, false, false),
        {error, _} = folio_release:provision(Store, One, false),
        {error, _} = folio_release:provision(Store, One, One),
        {error, _} = folio_release:provision(Store, One, "bad"),
        not_found = folio_writer:find(Store, ~"owner"),
        {ok, _} = folio_writer:create(Store, ~"owner", list_to_binary(One)),
        Before = folio_writer:find(Store, ~"owner"),
        {error, _} = folio_release:provision(Store, One, "bad"),
        ?assert(Before =:= folio_writer:find(Store, ~"owner")),
        ok = folio_release:provision(Store, One, Two),
        ok = folio_release:provision(Store, One, Two),
        {error, _} = folio_release:provision(Store, Two, One),
        ?assertMatch({ok, _}, Before),
        ?assert(Before =:= folio_writer:find(Store, ~"owner"))
    after zev_store:close(Store), file:delete(File) end.

health_test() ->
    ?assertMatch(#{status := 503}, folio_release:health(#{})),
    {ok, _} = application:ensure_all_started(zev_sqlite),
    File = "health-" ++ binary_to_list(binary:encode_hex(crypto:strong_rand_bytes(12))),
    Options = #{database => File, models => [folio_writer]},
    {ok, Store} = zev_store:open(File, [folio_writer]),
    try ok = zev_store:migrate(Store) after zev_store:close(Store) end,
    {ok, Pool} = zev_pool:start_link(folio_notes, fun() -> Options end),
    try
        ready(200),
        ?assertMatch(#{status := 200}, folio_release:health(#{}))
    after gen_server:stop(Pool), file:delete(File) end.

ready(0) -> error(pool_not_ready);
ready(N) ->
    case zev_pool:status(folio_notes) of
        {ok, #{idle := 1}} -> ok;
        _ -> timer:sleep(10), ready(N - 1)
    end.
