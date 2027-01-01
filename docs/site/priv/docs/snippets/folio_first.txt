-module(folio).
-behaviour(zev_app).
-export([routes/0, config/0]).

routes() ->
    [zev:get(~"/", fun first_note/1)].

first_note(Ctx) ->
    Note = #{title => ~"Before the ferry",
             body => ~"Bring the small camera & a notebook. Meet Ada on the upper deck."},
    zev:render(Ctx, ~"home", Note).

config() ->
    #{views => #{layout => ~"layouts/site"}, error_handler => #{404 => ~"404"}}.
