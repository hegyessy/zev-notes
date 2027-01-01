-module(folio_tests).
-include_lib("eunit/include/eunit.hrl").

notebook_test() ->
    {ok, _} = application:ensure_all_started(zev_csrf),
    {ok, Server} = folio_notes:start_link(),
    try
        zev_test:with_app(folio, #{request_log => false}, fun journey/1)
    after
        gen_server:stop(Server)
    end.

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
