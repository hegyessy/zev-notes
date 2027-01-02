-module(folio_tests).
-include_lib("eunit/include/eunit.hrl").

notebook_test() -> with_notebook(fun journey/1).
search_test() -> with_notebook(fun search/1).

with_notebook(Test) ->
    with_writers(fun(Client) -> Test(login(Client, ~"owner")) end).

with_writers(Test) ->
    {ok, _} = application:ensure_all_started(zev_live),
    with_file(fun(File) ->
        with_store(File, fun(Store) ->
            ok = zev_store:migrate(Store),
            {ok, _} = folio_writer:create(Store, ~"owner", password(~"owner")),
            {ok, _} = folio_writer:create(Store, ~"lee", password(~"lee")),
            ok = zev_store:transaction(Store, fun folio_notes:seed/1)
        end),
        Options = #{database => File, models => maps:get(models, folio_notes:options())},
        {ok, Pool} = zev_pool:start_link(folio_notes, fun() -> Options end),
        try
            ready(200),
            zev_test:with_app(folio, #{request_log => false}, Test)
        after
            case is_process_alive(Pool) of true -> gen_server:stop(Pool); false -> ok end
        end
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
    {ok, Store} = zev_store:open(File, maps:get(models, folio_notes:options())),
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
    {ok, #{notes := Samples}} = folio_notes:page({~"owner", ~"owner"}, #{q => <<>>, tag => <<>>, position => first}),
    ?assertEqual([S || #{slug := S} <- folio_samples:notes()], [S || #{slug := S} <- Samples]),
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
    Tagged = Draft#{~"tags" => ~" Ink, Café, ink, A & B "},
    {BadTags, _} = zev_test:submit(C4, New, Tagged#{~"tags" => binary:copy(~"a", 33)}),
    ?assertMatch(#{status := 422}, BadTags),
    contains(BadTags, ~"Night &amp; day"),
    {Created, C5} = zev_test:submit(C4, New, Tagged),
    #{status := 303, headers := #{~"location" := Path}} = Created,
    {Read, C6} = zev_test:get(C5, Path),
    contains(Read, ~"Night &amp; day"),
    contains(Read, ~"#a &amp; b"),
    contains(Read, ~"#café"),
    {TaggedIndex, _} = zev_test:get(C6, ~"/?tag=INK"),
    contains(TaggedIndex, ~"Night &amp; day"),
    contains(Read, ~"&lt;/textarea&gt;\n雪"),
    EditPath = <<Path/binary, "/edit">>,
    DeletePath = <<Path/binary, "/delete">>,
    {Edit, C7} = form(C6, EditPath),
    {Prefilled, _} = zev_test:get(C7, EditPath),
    contains(Prefilled, ~"a &amp; b, café, ink"),
    {Delete, C8} = form(C7, DeletePath),
    {NoRevision, _} = zev_test:submit(C8, Edit, Draft#{~"revision" => <<>>}),
    ?assertMatch(#{status := 409}, NoRevision),
    {Saved, C9} = zev_test:submit(C8, Edit, Draft#{~"title" => ~"Dawn", ~"tags" => ~"morning"}),
    ?assertMatch(#{status := 303, headers := #{~"location" := Path}}, Saved),
    {Stale, C10} = zev_test:submit(C9, Edit, Draft),
    ?assertMatch(#{status := 409}, Stale),
    contains(Stale, ~"Night &amp; day"),
    {Refused, C11} = zev_test:submit(C10, Delete, #{}),
    ?assertMatch(#{status := 409}, Refused),
    {Current, C12} = zev_test:get(C11, Path),
    contains(Current, ~"<h1>Dawn</h1>"),
    contains(Current, ~"#morning"),
    {NoInk, _} = zev_test:get(C12, ~"/?tag=ink"),
    contains(NoInk, ~"No notes match"),
    {Fresh, C13} = form(C12, DeletePath),
    {Removed, C14} = zev_test:submit(C13, Fresh, #{}),
    ?assertMatch(#{status := 303, headers := #{~"location" := ~"/"}}, Removed),
    {Gone, _} = zev_test:get(C14, Path),
    ?assertMatch(#{status := 404}, Gone),
    {Lost, _} = zev_test:submit(C14, Edit, Draft),
    ?assertMatch(#{status := 404}, Lost),
    contains(Lost, ~"Night &amp; day"),
    ?assertEqual(nomatch, binary:match(zev_test:body(Lost), ~"Save note")).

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

search(Client) ->
    Text = ~"Tea & 50% + 雪",
    Fields = #{title => ~"Same title", body => Text, tags => [~"ink", ~"a & b"], date => ~"Today"},
    Add = fun() ->
        {ok, #{slug := Slug}} = folio_notes:create({~"owner", ~"owner"}, Fields),
        Slug
    end,
    [Oldest | Rest] = [Add() || _ <- lists:seq(1, 11)],
    Query = #{q => Text, tag => ~"ink", position => first},
    {ok, #{notes := Rows, older := Older, newer := false}} = folio_notes:page({~"owner", ~"owner"}, Query),
    ?assertEqual(lists:reverse(Rest), [Slug || #{slug := Slug} <- Rows]),
    {Page, _} = zev_test:get(Client, Older),
    contains(Page, Oldest),
    contains(Page, ~"Newer"),
    {ok, Filters} = folio_search:read(#{request => #{query_string => binary:part(Older, 2, byte_size(Older)-2)}}),
    {ok, #{notes := [#{slug := Oldest}], older := false, newer := Newer}} = folio_notes:page({~"owner", ~"owner"}, Filters),
    {Back, _} = zev_test:get(Client, Newer),
    contains(Back, lists:last(Rest)),
    ?assertEqual(nomatch, binary:match(zev_test:body(Back), Oldest)),
    {ok, #{notes := []}} = folio_notes:page({~"owner", ~"owner"}, Query#{tag => ~"in"}),
    {ok, #{notes := []}} = folio_notes:page({~"owner", ~"owner"}, Query#{q => ~"tea"}),
    {ok, #{notes := [First | _]}} = folio_notes:page({~"owner", ~"owner"}, Query#{q => ~"Same title"}),
    #{slug := Slug, '__meta__' := #{revision := Rev}} = First,
    unavailable = folio_notes:update({~"owner", ~"owner"}, Slug, Rev, Fields#{tags => [null], title => ~"Rollback"}),
    {ok, #{title := ~"Same title", tag_text := ~"a & b, ink"}} = folio_notes:find({~"owner", ~"owner"}, Slug),
    {Rejected, _} = zev_test:get(Client, ~"/?q=Tea%20%26%20coffee&tag=one,two"),
    contains(Rejected, ~"Tea &amp; coffee"),
    contains(Rejected, ~"one,two"),
    contains(Rejected, ~"aria-invalid=\"true\""),
    [begin
        {Bad, _} = zev_test:get(Client, Path),
        ?assertMatch(#{status := 400}, Bad)
    end || Path <- [~"/?older=0", ~"/?newer=1&older=2", ~"/?q=a&q=b", ~"/?tag=one,two",
                   ~"/?older=9223372036854775808", ~"/?q=%FF"]].

autosave_test() ->
    with_notebook(fun(Client) ->
        {New, C1} = form(Client, ~"/new"),
        Draft = #{~"autosave" => ~"yes", ~"title" => ~"Idle", ~"body" => ~"One",
                  ~"tags" => ~"Ferry"},
        {Denied, _} = zev_test:submit(C1, New, Draft#{~"csrf" => ~"wrong"}),
        ?assertMatch(#{status := 403}, Denied),
        [begin
            {Invalid, _} = zev_test:submit(C1, New, Draft#{Field => Bad}),
            ?assertMatch(#{status := 422}, Invalid),
            ?assertMatch(#{~"message" := _, ~"field" := Field}, json:decode(zev_test:body(Invalid)))
        end || {Field, Bad} <- [{~"title", <<>>}, {~"body", <<0>>}, {~"tags", binary:copy(~"x", 33)}]],
        {Created, C2} = zev_test:submit(C1, New, Draft),
        ?assertMatch(#{status := 200, headers := #{~"cache-control" := ~"no-store"}}, Created),
        #{~"slug" := Slug, ~"revision" := Rev} = json:decode(zev_test:body(Created)),
        {Edit, C3} = form(C2, <<"/notes/", Slug/binary, "/edit">>),
        {Updated, C4} = zev_test:submit(C3, Edit, Draft#{~"body" => ~"Two", ~"revision" => Rev}),
        #{~"revision" := Next} = json:decode(zev_test:body(Updated)),
        ?assertNotEqual(Rev, Next),
        {Stale, _} = zev_test:submit(C4, Edit, Draft#{~"revision" => Rev}),
        ?assertMatch(#{status := 409}, Stale),
        ?assertMatch(#{~"message" := _}, json:decode(zev_test:body(Stale))),
        ?assertMatch({ok, #{body := ~"Two", tag_text := ~"ferry"}}, folio_notes:find({~"owner", ~"owner"}, Slug))
    end).

unconfirmed_test() ->
    with_notebook(fun(Client) ->
        {New, Next} = form(Client, ~"/new"),
        ok = gen_server:stop(folio_notes),
        {Page, _} = zev_test:submit(Next, New, #{~"title" => ~"Unsure", ~"body" => ~"My draft"}),
        ?assertMatch(#{status := 503}, Page),
        contains(Page, ~"Save unconfirmed"),
        contains(Page, ~"My draft"),
        ?assertEqual(nomatch, binary:match(zev_test:body(Page), ~"Save note"))
    end).

password(Name) -> <<"Only for testing ", Name/binary>>.

login(Client, Name) ->
    {Login, Anon} = form(Client, ~"/login"),
    {Response, Writer} = zev_test:submit(Anon, Login, #{~"username" => Name, ~"password" => password(Name)}),
    ?assertMatch(#{status := 303, headers := #{~"location" := ~"/"}}, Response),
    ?assertNotEqual(zev_test:cookies(Anon), zev_test:cookies(Writer)),
    {New, _} = form(Writer, ~"/new"),
    ?assertNotEqual(token(Login), token(New)),
    signed_out(Anon, ~"/"),
    Writer.

token(#{fields := #{~"csrf" := Token}}) -> Token.

signed_out(Client, Path) ->
    {Response, _} = zev_test:get(Client, Path),
    ?assertMatch(#{status := 303, headers := #{~"location" := ~"/login"}}, Response).

privacy_test_() -> {timeout, 15, fun privacy/0}.

privacy() ->
    with_writers(fun(Guest) ->
        [signed_out(Guest, Path) || Path <- [~"/", ~"/?q=ferry", ~"/new", ~"/notes/ferry",
                                               ~"/notes/ferry/edit", ~"/notes/ferry/delete"]],
        {Login, Anon} = form(Guest, ~"/login"),
        {NoLive, _} = zev_test:request(Anon, post, ~"/new", #{
            headers => #{~"origin" => zev_test:origin(Anon), ~"x-csrf-token" => token(Login),
                         ~"content-type" => ~"application/json", ~"x-zev-live" => ~"components"},
            body => json:encode(#{op => ~"connect", document => ~"guest", regions => [~"main"]})}),
        ?assertMatch(#{status := 403}, NoLive),
        {Wrong, _} = zev_test:submit(Anon, Login, #{~"username" => ~"owner", ~"password" => password(~"lee")}),
        {Unknown, _} = zev_test:submit(Anon, Login, #{~"username" => ~"who", ~"password" => password(~"lee")}),
        ?assertMatch(#{status := 422}, Wrong),
        ?assertEqual(zev_test:body(Wrong), zev_test:body(Unknown)),
        {Denied, _} = zev_test:submit(Anon, Login#{action => ~"/preview"}, #{~"body" => ~"Draft"}),
        ?assertMatch(#{status := 403}, Denied),
        Owner = login(Guest, ~"owner"),
        Lee = login(Guest, ~"lee"),
        {New, _} = form(Lee, ~"/new"),
        Draft = #{~"title" => ~"Morning", ~"body" => ~"Private entry", ~"tags" => ~"quiet",
                  ~"owner" => ~"owner", ~"autosave" => ~"yes"},
        {Made, _} = zev_test:submit(Lee, New, Draft),
        #{~"slug" := Slug} = json:decode(zev_test:body(Made)),
        Path = <<"/notes/", Slug/binary>>,
        {ok, Before} = folio_notes:find({~"lee", ~"lee"}, Slug),
        ?assertEqual(not_found, folio_notes:find({~"owner", ~"owner"}, Slug)),
        {OwnForm, _} = form(Owner, ~"/new"),
        [begin
            {Hidden, _} = zev_test:get(Owner, Url),
            ?assertMatch(#{status := 404}, Hidden),
            {Actual, _} = form(Lee, Url),
            Forged = Actual#{fields := (maps:get(fields, Actual))#{~"csrf" => token(OwnForm)}},
            {Refused, _} = zev_test:submit(Owner, Forged, Draft#{~"title" => ~"Changed"}),
            ?assertMatch(#{status := 404}, Refused)
        end || Url <- [<<Path/binary, "/edit">>, <<Path/binary, "/delete">>]],
        ?assertEqual({ok, Before}, folio_notes:find({~"lee", ~"lee"}, Slug)),
        {Hidden, _} = zev_test:get(Owner, Path),
        ?assertMatch(#{status := 404}, Hidden),
        [begin
            {Results, _} = zev_test:get(Owner, Query),
            contains(Results, ~"No notes match")
        end || Query <- [~"/?tag=quiet", ~"/?q=Private", ~"/?older=100&tag=quiet"]],
        {Index, _} = zev_test:get(Lee, ~"/"),
        contains(Index, ~"Morning"),
        ?assertEqual(nomatch, binary:match(zev_test:body(Index), ~"ferry")),
        Logout = zev_test:form(Index, ~"/logout"),
        {Invalid, _} = zev_test:submit(Lee, Logout, #{~"csrf" => ~"wrong"}),
        ?assertMatch(#{status := 403}, Invalid),
        {Done, Out} = zev_test:submit(Lee, Logout, #{}),
        ?assertMatch(#{status := 303}, Done),
        signed_out(Out, Path),
        signed_out(Lee, Path),
        {Stale, _} = zev_test:submit(Lee, New, Draft),
        ?assertMatch(#{status := 403}, Stale),
        ?assertEqual({ok, Before}, folio_notes:find({~"lee", ~"lee"}, Slug)),
        {Still, _} = zev_test:get(Owner, ~"/notes/ferry"),
        contains(Still, ~"Before the ferry")
    end).

expiry_test_() -> {timeout, 12, fun expiry/0}.

expiry() ->
    with_writers(fun(_) ->
        Sessions = #{origin => ~"https://app.test", memory => #{idle_timeout_ms => 2500}},
        zev_test:with_app(folio, #{sessions => Sessions}, fun(Client) ->
            Owner = login(Client, ~"owner"),
            {Form, _} = form(Owner, ~"/notes/ferry/delete"),
            {ok, Before} = folio_notes:find({~"owner", ~"owner"}, ~"ferry"),
            timer:sleep(2650),
            signed_out(Owner, ~"/notes/ferry"),
            {Expired, _} = zev_test:submit(Owner, Form, #{}),
            ?assertMatch(#{status := 403}, Expired),
            ?assertEqual({ok, Before}, folio_notes:find({~"owner", ~"owner"}, ~"ferry"))
        end)
    end).

writer_test() ->
    with_file(fun(File) ->
        with_store(File, fun(Store) ->
            ok = zev_store:migrate(Store),
            Name = ~"lee",
            Pass = ~"Testing long words 雪",
            ?assertEqual({error, invalid_password}, folio_writer:create(Store, Name, ~"short")),
            ?assertEqual({error, invalid_username}, folio_writer:create(Store, ~"LEE", Pass)),
            {ok, Name} = folio_writer:create(Store, Name, Pass),
            ?assertEqual({error, conflict}, folio_writer:create(Store, Name, password(Name))),
            Row = folio_writer:find(Store, Name),
            ?assertEqual({ok, Name}, folio_writer:verify(Row, Pass)),
            ?assertEqual(error, folio_writer:verify(Row, password(Name)))
        end)
    end).

preview_test() ->
    {ok, Initial} = folio_preview:mount(#{}),
    Fields = #{~"body" => ~"**Ink** <script>", ~"ticket" => ~"42"},
    {ok, {42, Html} = Result} = folio_preview:handle_event(~"preview", Fields, Initial),
    ?assertNotEqual(nomatch, binary:match(Html, ~"<strong>Ink</strong>")),
    ?assertEqual(nomatch, binary:match(Html, ~"<script>")),
    ?assert(iolist_size(folio_preview:render(Result)) < 262144),
    [ ?assertEqual({ok, Result}, folio_preview:handle_event(~"preview", Bad, Result)) ||
        Bad <- [Fields#{~"ticket" => ~"<"}, Fields#{~"body" => [~"x", ~"y"]},
                Fields#{~"body" => binary:copy(~"x", 65537)}] ].

sharing_test_() -> {timeout, 15, fun sharing/0}.

sharing() ->
    with_writers(fun(Guest) ->
        Book = ~"owner",
        Lee = ~"lee",
        Scope = {Lee, Book},
        Owner = login(Guest, Book),
        Member = login(Guest, Lee),
        {New, _} = form(Member, ~"/new"),
        Invite = #{~"action" => ~"invite", ~"role" => ~"reader", ~"peer" => Lee},
        ?assertEqual(invalid, act(Book, Invite#{~"role" => ~"owner"})),
        ?assertEqual(invalid, act(Book, Invite#{~"peer" => Book})),
        {ok, Pending} = act(Book, Invite),
        Accept = action(Pending, ~"accept", Book),
        ?assertEqual(not_found, folio_notes:find(Scope, ~"ferry")),
        ?assertEqual(invalid, act(Book, Accept)),
        ?assertEqual(stale, act(Lee, action(Pending, ~"editor", Book))),
        {ok, Expired} = zev_pool:run(folio_notes, fun(Store) ->
            zev_store:update(Store, Pending, #{expires => erlang:system_time(second) - 1})
        end),
        ?assertEqual(stale, act(Lee, action(Expired, ~"accept", Book))),
        {ok, Renewed} = act(Book, Invite),
        ?assertEqual(stale, act(Lee, Accept)),
        {ok, Active} = act(Lee, action(Renewed, ~"accept", Book)),
        ?assertEqual(stale, act(Lee, action(Active, ~"accept", Book))),
        {ok, #{revision := Rev} = Original} = folio_notes:find(Scope, ~"ferry"),
        Data = #{title => ~"Late edits", body => ~"Late", tags => [~"late"], date => ~"Today"},
        ?assertEqual(not_found, folio_notes:create(Scope, Data)),
        ?assertEqual(not_found, folio_notes:update(Scope, ~"ferry", Rev, Data)),
        ?assertEqual(not_found, folio_notes:delete(Scope, ~"ferry", Rev)),
        EditPath = ~"/books/owner/notes/ferry/edit",
        Forged = New#{action => EditPath},
        Fields = #{~"revision" => Rev, ~"title" => ~"Late", ~"body" => ~"Late"},
        {ReadOnly, _} = zev_test:submit(Member, Forged, Fields),
        ?assertMatch(#{status := 404}, ReadOnly),
        {ok, Editor} = act(Book, action(Active, ~"editor", Lee)),
        ?assertEqual(stale, act(Book, action(Active, ~"revoke", Lee))),
        ?assertEqual(not_found, folio_notes:delete(Scope, ~"ferry", Rev)),
        {Edit, _} = form(Member, EditPath),
        {Saved, _} = zev_test:submit(Member, Edit, Fields),
        ?assertMatch(#{status := 303, headers := #{~"location" := ~"/books/owner/notes/ferry"}}, Saved),
        {ok, #{revision := V} = Updated} = folio_notes:find(Scope, ~"ferry"),
        ?assertNotEqual(Original, Updated),
        ok = act(Book, action(Editor, ~"revoke", Lee)),
        ?assertEqual(not_found, folio_notes:update(Scope, ~"ferry", V, Data)),
        {Revoked, _} = zev_test:submit(Member, Edit, Fields#{~"revision" => V}),
        ?assertMatch(#{status := 404}, Revoked),
        ?assertEqual(not_found, folio_notes:find(Scope, ~"ferry")),
        ?assertEqual({ok, Updated}, folio_notes:find({Book, Book}, ~"ferry")),
        {Visible, _} = zev_test:get(Owner, ~"/notes/ferry"),
        contains(Visible, ~"Late"),
        {ok, Again} = act(Book, Invite),
        ok = act(Lee, action(Again, ~"leave", Book)),
        ?assertEqual(stale, act(Lee, action(Again, ~"accept", Book)))
    end).

act(Name, Form) ->
    zev_pool:run(folio_notes, fun(Store) ->
        zev_store:transaction(Store, fun(Tx) -> folio_share:change(Tx, Name, Form) end)
    end).

action(#{'__meta__' := #{revision := Rev}}, Action, Peer) ->
    #{~"action" => Action, ~"peer" => Peer, ~"revision" => Rev}.

current_test() ->
    with_writers(fun(Guest) ->
        Owner = login(Guest, ~"owner"),
        Lee = login(Guest, ~"lee"),
        {Edit, _} = form(Owner, ~"/notes/ferry/edit"),
        Read = Edit#{action => ~"/notes/ferry/current"},
        {Reply, _} = zev_test:submit(Owner, Read, #{~"revision" => ~"old"}),
        ?assertMatch(#{status := 200, headers := #{~"cache-control" := ~"no-store"}}, Reply),
        #{~"revision" := R, ~"title" := ~"Before the ferry", ~"body" := _, ~"tag_text" := _}
            = json:decode(zev_test:body(Reply)),
        {Same, _} = zev_test:submit(Owner, Read, #{~"revision" => R}),
        ?assertEqual(#{~"revision" => R}, json:decode(zev_test:body(Same))),
        {Bad, _} = zev_test:submit(Owner, Read, #{~"csrf" => ~"wrong"}),
        ?assertMatch(#{status := 403}, Bad),
        {New, _} = form(Lee, ~"/new"),
        Shared = New#{action => ~"/books/owner/notes/ferry/current"},
        {ok, Offer} = act(~"owner", #{~"action" => ~"invite", ~"peer" => ~"lee", ~"role" => ~"reader"}),
        {ok, Member} = act(~"lee", action(Offer, ~"accept", ~"owner")),
        {Reader, _} = zev_test:submit(Lee, Shared, #{}),
        ?assertMatch(#{status := 404}, Reader),
        {ok, Editor} = act(~"owner", action(Member, ~"editor", ~"lee")),
        {Allowed, _} = zev_test:submit(Lee, Shared, #{}),
        ?assertEqual(zev_test:body(Reply), zev_test:body(Allowed)),
        ok = act(~"owner", action(Editor, ~"revoke", ~"lee")),
        {Denied, _} = zev_test:submit(Lee, Shared, #{}),
        ?assertMatch(#{status := 404}, Denied)
    end).

attachment_test_() -> {timeout, 15, fun attachment/0}.

attachment() ->
    with_writers(fun(Guest) ->
        Owner = login(Guest, ~"owner"),
        Lee = login(Guest, ~"lee"),
        {Edit, _} = form(Owner, ~"/notes/ferry/edit"),
        {New, _} = form(Lee, ~"/new"),
        Path = ~"/notes/ferry/files",
        Fields = #{~"filename" => ~"Café.bin", ~"total" => ~"4"},
        Begin = fun(Values) ->
            {Reply, _} = zev_test:submit(Owner, Edit#{action => Path}, Values),
            Reply
        end,
        ?assertMatch(#{status := 422}, Begin(Fields#{~"total" => integer_to_binary(folio_file:limit() + 1)})),
        ?assertMatch(#{status := 422}, Begin(Fields#{~"filename" => ~"../notes"})),
        Open = fun() ->
            #{~"token" := Token} = json:decode(zev_test:body(Begin(Fields))),
            <<Path/binary, "/", Token/binary>>
        end,
        Bytes = <<0, 127, 128, 255>>,
        File = Open(),
        Shared = <<"/books/owner", File/binary>>,
        ?assertEqual(409, file_post(Owner, Edit, File, ~"/finish", <<>>)),
        ?assertEqual(409, file_post(Owner, Edit, File, ~"/parts/1", Bytes)),
        ?assertEqual(409, file_post(Owner, Edit, File, ~"/parts/0", <<0>>)),
        ?assertEqual(200, file_post(Owner, Edit, File, ~"/parts/0", Bytes)),
        ?assertEqual(409, file_post(Owner, Edit, File, ~"/parts/0", Bytes)),
        ?assertMatch({#{status := 404}, _}, zev_test:get(Owner, File)),
        {ok, Invite} = act(~"owner", #{~"action" => ~"invite", ~"peer" => ~"lee", ~"role" => ~"editor"}),
        {ok, Member} = act(~"lee", action(Invite, ~"accept", ~"owner")),
        ?assertEqual(404, file_post(Lee, New, Shared, ~"/finish", <<>>)),
        ?assertEqual(404, file_post(Lee, New, Shared, ~"/cancel", <<>>)),
        %% Simulate an interrupted commit. A rollback restores the hidden row.
        {error, interrupted} = zev_pool:run(folio_notes, fun(Store) ->
            zev_store:transaction(Store, fun(Tx) ->
                {ok, [Row]} = zev_store:all(Tx, folio_file),
                {ok, _} = zev_store:update(Tx, Row, #{expires => 0}),
                {error, interrupted}
            end)
        end),
        ?assertMatch({#{status := 404}, _}, zev_test:get(Owner, File)),
        ?assertEqual(200, file_post(Owner, Edit, File, ~"/finish", <<>>)),
        ?assertEqual(200, file_post(Owner, Edit, File, ~"/finish", <<>>)),
        ?assertEqual(404, file_post(Owner, Edit, File, ~"/cancel", <<>>)),
        {ok, Reader} = act(~"owner", action(Member, ~"reader", ~"lee")),
        {Download, _} = zev_test:get(Lee, Shared),
        ?assertMatch(#{status := 200, headers := #{~"cache-control" := ~"no-store",
            ~"x-content-type-options" := ~"nosniff"}}, Download),
        ?assertEqual(Bytes, zev_test:body(Download)),
        ?assertEqual(404, file_post(Lee, New, Shared, ~"/remove", <<>>)),
        ?assertMatch({#{status := 404}, _}, zev_test:get(Owner,
            binary:replace(File, ~"/ferry/", ~"/blue/"))),
        ok = act(~"owner", action(Reader, ~"revoke", ~"lee")),
        ?assertMatch({#{status := 404}, _}, zev_test:get(Lee, Shared)),
        Cancelled = Open(),
        200 = file_post(Owner, Edit, Cancelled, ~"/parts/0", Bytes),
        200 = file_post(Owner, Edit, Cancelled, ~"/cancel", <<>>),
        404 = file_post(Owner, Edit, Cancelled, ~"/finish", <<>>),
        file_count(1),
        Expired = Open(),
        200 = file_post(Owner, Edit, Expired, ~"/parts/0", Bytes),
        ok = zev_pool:run(folio_notes, fun(Store) ->
            zev_store:transaction(Store, fun(Tx) ->
                folio_file:expire(Tx, erlang:system_time(second) + 901)
            end)
        end),
        file_count(1),
        ?assertMatch({#{status := 200}, _}, zev_test:get(Owner, File)),
        {Delete, _} = form(Owner, ~"/notes/ferry/delete"),
        ?assertMatch({#{status := 303}, _}, zev_test:submit(Owner, Delete, #{})),
        file_count(0)
    end).

file_post(#{origin := Origin} = Client, #{fields := #{~"csrf" := Token}}, File, Action, Body) ->
    Headers = #{~"origin" => Origin, ~"x-csrf-token" => Token,
                ~"content-type" => ~"application/octet-stream"},
    {#{status := Code}, _} = zev_test:request(Client, post, <<File/binary, Action/binary>>,
        #{headers => Headers, body => Body}),
    Code.

file_count(N) ->
    Counts = zev_pool:run(folio_notes, fun(Store) ->
        [begin
            {ok, Rows} = zev_store:all(Store, Model),
            length(Rows)
        end || Model <- [folio_file, folio_part]]
    end),
    ?assertEqual([N, N], Counts).

recovery_test_() -> {timeout, 15, fun recovery/0}.

recovery() ->
    with_writers(fun(Client) ->
        Owner = login(Client, ~"owner"),
        Lee = login(Client, ~"lee"),
        Scope = {~"owner", ~"owner"},
        {New, C1} = form(Owner, ~"/new"),
        Draft = #{~"title" => ~"Crossing", ~"body" => ~"Early", ~"tags" => ~"ferry, bay",
                  ~"autosave" => ~"yes", ~"attempt" => binary:copy(~"a", 32)},
        {Created, C2} = zev_test:submit(C1, New, Draft),
        #{~"slug" := Slug, ~"revision" := Rev} = json:decode(zev_test:body(Created)),
        {ok, #{revision := Rev}} = folio_notes:update(Scope, Slug, Rev, #{
            title => ~"Crossing", body => ~"Early", tags => [~"ferry", ~"bay"], date => ~"2027-01-01"}),
        ?assertMatch({ok, #{history := []}}, folio_notes:history(Scope, Slug)),
        {Again, _} = zev_test:submit(C2, New, Draft#{~"body" => ~"Changed"}),
        ?assertMatch(#{status := 409}, Again),
        ?assertEqual(#{~"existing" => Slug}, json:decode(zev_test:body(Again))),
        Path = <<"/notes/", Slug/binary, "/history">>,
        {ok, Invite} = act(~"owner", #{~"action" => ~"invite", ~"peer" => ~"lee", ~"role" => ~"editor"}),
        {ok, _} = act(~"lee", action(Invite, ~"accept", ~"owner")),
        Fields = #{title => ~"Later", body => ~"New", tags => [], date => ~"2026-12-31"},
        {ok, #{revision := R2}} = folio_notes:update(Scope, Slug, Rev, Fields),
        {Old, C3} = form(C2, Path),
        ?assertMatch({#{status := 404}, _}, zev_test:get(Lee, <<"/books/owner", Path/binary>>)),
        ?assertEqual(not_found, folio_notes:history({~"lee", ~"owner"}, Slug)),
        {ok, #{revision := R3}} = folio_notes:update(Scope, Slug, R2, Fields#{body => ~"Newest"}),
        {Stale, _} = zev_test:submit(C3, Old, #{}),
        ?assertMatch(#{status := 409}, Stale),
        ?assertMatch({ok, #{body := ~"Newest"}}, folio_notes:find(Scope, Slug)),
        ?assertEqual(conflict, folio_notes:restore(Scope, Slug, R3, ~"missing", ~"today")),
        {Restored, _} = zev_test:submit(C3, Old, #{~"revision" => R3}),
        ?assertMatch(#{status := 303}, Restored),
        {ok, #{body := ~"Early", tag_text := ~"bay, ferry", revision := R4,
               history := [#{body := ~"Newest"} | _]}} = folio_notes:history(Scope, Slug),
        Last = lists:foldl(fun(N, R) ->
            {ok, #{revision := Next}} = folio_notes:update(Scope, Slug, R, Fields#{body => integer_to_binary(N)}),
            Next
        end, R4, lists:seq(1, 12)),
        {ok, #{history := Rows}} = folio_notes:history(Scope, Slug),
        ?assertEqual(10, length(Rows)),
        ?assertMatch(#{body := ~"2"}, lists:last(Rows)),
        ok = folio_notes:delete(Scope, Slug, Last),
        ?assertEqual({ok, []}, zev_pool:run(folio_notes, fun(S) -> zev_store:all(S, folio_history) end))
    end).

database_test() ->
    Keys = ["FOLIO_DB", "ZEV_DATABASE", "PGHOST", "PGPORT", "PGUSER", "PGPASSWORD",
            "PGDATABASE", "PGSSLMODE", "PGSSLROOTCERT"],
    Saved = [{K, os:getenv(K)} || K <- Keys],
    try
        [os:unsetenv(K) || K <- Keys],
        ?assertMatch(#{database := "data/folio.sqlite3"}, folio_notes:options()),
        true = os:putenv("FOLIO_DB", "postgre"),
        ?assertError(check_database_selection, folio_notes:options()),
        true = os:putenv("FOLIO_DB", "postgres"),
        ?assertError({missing_environment, "PGHOST"}, folio_notes:options()),
        [os:putenv(K, V) || {K, V} <- [{"PGHOST", "localhost"}, {"PGPORT", "5432"},
            {"PGUSER", "sample"}, {"PGPASSWORD", "sample"}, {"PGDATABASE", "sample"},
            {"PGSSLMODE", "verify-full"}, {"PGSSLROOTCERT", "sample.pem"}]],
        #{adapter := zev_postgres, size := 1,
          database := #{connection := #{ssl := required, ssl_opts := Opts}}} = folio_notes:options(),
        ?assertEqual(verify_peer, proplists:get_value(verify, Opts)),
        ?assertEqual("localhost", proplists:get_value(server_name_indication, Opts)),
        true = os:putenv("PGSSLMODE", "disable"),
        ?assertError(verified_tls_required, folio_notes:options()),
        true = os:putenv("ZEV_DATABASE", "data/folio.sqlite3"),
        ?assertError(check_database_selection, folio_notes:options())
    after
        [case V of false -> os:unsetenv(K); _ -> os:putenv(K, V) end || {K, V} <- Saved]
    end.
