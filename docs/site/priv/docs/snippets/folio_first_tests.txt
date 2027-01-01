-module(folio_tests).
-include_lib("eunit/include/eunit.hrl").

first_note_test() ->
    App = zev:compile(folio, #{port => 0, request_log => false}),
    #{status := 200, body := Body} = zev_web:handle(App, zev_web:request(get, ~"/")),
    Html = iolist_to_binary(Body),
    ?assertNotEqual(nomatch, binary:match(Html, ~"<h1>Before the ferry</h1>")),
    ?assertNotEqual(nomatch, binary:match(Html, ~"camera &amp; a notebook")),
    ?assertMatch(#{status := 404}, zev_web:handle(App, zev_web:request(get, ~"/missing"))).
