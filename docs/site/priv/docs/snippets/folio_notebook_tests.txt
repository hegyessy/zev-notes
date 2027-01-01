-module(folio_tests).
-include_lib("eunit/include/eunit.hrl").

notebook_test() ->
    App = zev:compile(folio, #{port => 0, request_log => false}),
    Index = page(App, ~"/", 200),
    contains(Index, ~"Lemons &amp; jasmine"),
    [begin
        contains(Index, iolist_to_binary([~"href=\"", Path, ~"\""])),
        contains(page(App, Path, 200), iolist_to_binary([~"<h1>", Title, ~"</h1>"]))
    end || {Path, Title} <- [{~"/notes/ferry", ~"Before the ferry"},
                             {~"/notes/blue", ~"A study in blue"},
                             {~"/notes/garden", ~"Lemons &amp; jasmine"}]],
    contains(page(App, ~"/notes/ferry", 200), ~"camera &amp; a notebook"),
    contains(page(App, ~"/notes/missing", 404), ~"Page not found"),
    contains(page(App, ~"/missing", 404), ~"Page not found").

page(App, Path, Status) ->
    #{status := Status, body := Body} = zev_web:handle(App, zev_web:request(get, Path)),
    iolist_to_binary(Body).

contains(Html, Text) ->
    ?assertNotEqual(nomatch, binary:match(Html, Text)).
