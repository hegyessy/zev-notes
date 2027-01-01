-module(folio).
-behaviour(zev_app).
-export([routes/0, config/0]).

routes() ->
    [zev:get(~"/", fun index/1),
     zev:get(~"/notes/:slug", fun show/1)].

index(Ctx) ->
    zev:render(Ctx, ~"home", #{title => ~"Notebook", notes => notes()}).

show(Ctx) ->
    Slug = zev_http:param(~"slug", Ctx),
    case lists:search(fun(Note) -> maps:get(slug, Note) =:= Slug end, notes()) of
        {value, Note} -> zev:render(Ctx, ~"note", Note);
        false -> zev:render(Ctx, 404, ~"404", #{title => ~"Page not found"})
    end.

notes() ->
    [#{slug => ~"ferry", title => ~"Before the ferry", date => ~"18 June",
       body => ~"Bring the small camera & a notebook. Meet Ada on the upper deck."},
     #{slug => ~"blue", title => ~"A study in blue", date => ~"14 June",
       body => ~"Cobalt on the doors. A stripe of faded paint along the hull.\n\nMix ultramarine with a little burnt sienna for the shadow."},
     #{slug => ~"garden", title => ~"Lemons & jasmine", date => ~"9 June",
       body => ~"The lemon tree has its first flower. Leave the window open tonight."}].

config() ->
    #{views => #{layout => ~"layouts/site"}, error_handler => #{404 => ~"404"}}.
