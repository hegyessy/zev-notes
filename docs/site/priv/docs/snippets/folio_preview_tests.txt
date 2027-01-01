-module(folio_tests).
-include_lib("eunit/include/eunit.hrl").

notebook_test() ->
    {ok, _} = application:ensure_all_started(zev_csrf),
    with_file(fun(File) ->
        with_store(File, fun(Store) ->
            ok = zev_store:migrate(Store),
            ok = zev_store:transaction(Store, fun folio_notes:seed/1)
        end),
        Options = #{database => File, models => [folio_note]},
        {ok, Pool} = zev_pool:start_link(folio_notes, fun() -> Options end),
        try
            ready(200),
            zev_test:with_app(folio, #{request_log => false}, fun journey/1)
        after gen_server:stop(Pool) end
    end).

ready(0) -> error(pool_not_ready);
ready(N) ->
    case zev_pool:status(folio_notes) of
        {ok, #{idle := 1}} -> ok;
        _ -> timer:sleep(10), ready(N - 1)
    end.

with_file(Test) ->
    {ok, _} = application:ensure_all_started(zev_sqlite),
    Dir = "folio-test-" ++ binary_to_list(binary:encode_hex(crypto:strong_rand_bytes(12))),
    ok = file:make_dir(Dir),
    try Test(filename:join(Dir, "notes.sqlite3"))
    after ok = file:del_dir_r(Dir) end.

with_store(File, Test) ->
    {ok, Store} = zev_store:open(File, [folio_note]),
    try Test(Store) after zev_store:close(Store) end.

storage_test() ->
    with_file(fun(File) ->
        with_store(File, fun(A) ->
            ok = zev_store:migrate(A),
            ?assertEqual({ok, []}, zev_store:plan(A)),
            ?assertEqual({ok, []}, zev_store:all(A, folio_note)),
            ok = zev_store:transaction(A, fun folio_notes:seed/1),
            with_store(File, fun(B) ->
                First = ferry(A),
                Second = ferry(B),
                {ok, _} = zev_store:update(A, First, #{title => ~"Saved", body => <<>>}),
                ?assertEqual({error, conflict}, zev_store:update(B, Second, #{title => ~"Late"})),
                ?assertEqual({error, conflict}, zev_store:delete(B, Second))
            end),
            ?assertEqual({error, cancel}, zev_store:transaction(A, fun(Tx) ->
                {ok, _} = zev_store:update(Tx, ferry(Tx), #{title => ~"Uncommitted"}),
                {error, cancel}
            end))
        end),
        with_store(File, fun(Reopened) ->
            ok = zev_store:migrate(Reopened),
            ok = zev_store:transaction(Reopened, fun folio_notes:seed/1),
            {ok, Rows} = zev_store:all(Reopened, folio_note),
            ?assertEqual(3, length(Rows)),
            ?assertMatch(#{title := ~"Saved", body := <<>>}, ferry(Reopened))
        end)
    end).

ferry(Store) ->
    {ok, [Row]} = zev_store:all(Store, folio_note, #{where => #{slug => ~"ferry"}}),
    Row.

journey(C0) ->
    {Index, C1} = zev_test:get(C0, ~"/"),
    contains(Index, ~"Lemons &amp; jasmine"),
    [begin
        contains(Index, [~"href=\"", Path, ~"\""]),
        {Page, _} = zev_test:get(C1, Path),
        contains(Page, [~"<h1>", Title, ~"</h1>"])
    end || {Path, Title} <- [{~"/notes/ferry", ~"Before the ferry"},
                             {~"/notes/blue", ~"A study in blue"},
                             {~"/notes/garden", ~"Lemons &amp; jasmine"}]],
    {Missing, _} = zev_test:get(C1, ~"/notes/missing"),
    ?assertMatch(#{status := 404}, Missing),
    contains(Missing, ~"Page not found"),
    {Unknown, _} = zev_test:get(C1, ~"/missing"),
    ?assertMatch(#{status := 404}, Unknown),
    contains(Unknown, ~"Page not found"),
    {New, C2} = form(C1, ~"/new"),
    Draft = #{~"title" => ~"Night & day", ~"body" => ~"\n</textarea>\n雪"},
    {Forbidden, C3} = zev_test:submit(C2, New, Draft#{~"csrf" => ~"wrong"}),
    ?assertMatch(#{status := 403}, Forbidden),
    #{origin := Origin} = C3,
    #{fields := #{~"csrf" := Token}} = New,
    Headers = #{~"origin" => Origin, ~"content-type" => ~"application/x-www-form-urlencoded"},
    {BadText, _} = zev_test:request(C3, post, ~"/new",
        #{headers => Headers, body => <<"csrf=", Token/binary, "&title=%FF&body=ok">>}),
    ?assertMatch(#{status := 400}, BadText),
    {Invalid, C4} = zev_test:submit(C3, New, Draft#{~"title" => ~"   "}),
    ?assertMatch(#{status := 422}, Invalid),
    contains(Invalid, ~"&lt;/textarea&gt;"),
    {Large, _} = zev_test:submit(C4, New, Draft#{~"body" => binary:copy(~"a", 65537)}),
    ?assertMatch(#{status := 422}, Large),
    {Null, _} = zev_test:submit(C4, New, Draft#{~"body" => <<0>>}),
    ?assertMatch(#{status := 422}, Null),
    {Created, C5} = zev_test:submit(C4, New, Draft),
    #{status := 303, headers := #{~"location" := Path}} = Created,
    {Read, C6} = zev_test:get(C5, Path),
    contains(Read, ~"Night &amp; day"),
    contains(Read, ~"&lt;/textarea&gt;\n雪"),
    EditPath = <<Path/binary, "/edit">>,
    DeletePath = <<Path/binary, "/delete">>,
    {Edit, C7} = form(C6, EditPath),
    {Delete, C8} = form(C7, DeletePath),
    {NoRevision, _} = zev_test:submit(C8, Edit, Draft#{~"revision" => <<>>}),
    ?assertMatch(#{status := 409}, NoRevision),
    {Saved, C9} = zev_test:submit(C8, Edit, Draft#{~"title" => ~"Dawn"}),
    ?assertMatch(#{status := 303, headers := #{~"location" := Path}}, Saved),
    {Stale, C10} = zev_test:submit(C9, Edit, Draft),
    ?assertMatch(#{status := 409}, Stale),
    contains(Stale, ~"Night &amp; day"),
    {Refused, C11} = zev_test:submit(C10, Delete, #{}),
    ?assertMatch(#{status := 409}, Refused),
    {Current, C12} = zev_test:get(C11, Path),
    contains(Current, ~"<h1>Dawn</h1>"),
    {Fresh, C13} = form(C12, DeletePath),
    {Removed, C14} = zev_test:submit(C13, Fresh, #{}),
    ?assertMatch(#{status := 303, headers := #{~"location" := ~"/"}}, Removed),
    {Gone, _} = zev_test:get(C14, Path),
    ?assertMatch(#{status := 404}, Gone).

form(Client, Path) ->
    {Response, Next} = zev_test:get(Client, Path),
    ?assertMatch(#{status := 200}, Response),
    {zev_test:form(Response, Path), Next}.

contains(Response, Text) ->
    ?assertNotEqual(nomatch, binary:match(zev_test:body(Response), iolist_to_binary(Text))).

markdown_test() ->
    Source = ~"""
        # 雪 & sky

        - [ ] sketch
        - [x] **ink**

        `<b>` <em>raw</em> [read](https://example.org)
        [bad](javascript:void) [unsafe](http://example.org) ![alt](https://example.org/image)

        <script>untrusted</script>
        """,
    {ok, Html} = folio_markdown:render(Source),
    [ ?assertNotEqual(nomatch, binary:match(Html, S)) ||
        S <- [~"<h2>雪 &amp; sky</h2>", ~"disabled checked", ~"<strong>ink</strong>",
              ~"<code>&lt;b&gt;</code>", ~"&lt;em&gt;", ~"href=\"https://example.org\"",
              ~"&lt;script&gt;", ~"bad", ~"alt"] ],
    [ ?assertEqual(nomatch, binary:match(Html, S)) ||
        S <- [~"<script", ~"<img", ~"javascript:", ~"http://", ~"/image"] ],
    ?assertEqual({ok, Html}, folio_markdown:render(Source)),
    ?assertNotEqual(nomatch, binary:match(Html, ~"aria-label=\"Completed\"")),
    ?assertNotEqual(nomatch, binary:match(Html, ~"aria-label=\"Not completed\"")),
    ?assertMatch({ok, <<"<ol start=\"3\">", _/binary>>}, folio_markdown:render(~"3. Film")),
    ?assertEqual({ok, ~"<p>[sic] items[0]</p>"}, folio_markdown:render(~"[sic] items[0]")),
    ?assertEqual({ok, ~"<p>2 * 3 and snake_case</p>"}, folio_markdown:render(~"2 * 3 and snake_case")),
    ?assertEqual(fallback, folio_markdown:render(binary:copy(~"a", 65537))),
    ?assertEqual(fallback, folio_markdown:render(<<(binary:copy(~"> ", 40))/binary, "a">>)).
