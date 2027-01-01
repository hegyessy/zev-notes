-module(folio_people).
-behaviour(zev_live).
-export([mount/1, handle_info/2, handle_event/3, render/1]).

mount(#{live := #{connected := false}}) -> {ok, []};
mount(#{state := #{scope := Scope}}) ->
    {ok, folio_room:join(Scope)}.

handle_event(_, _, Names) -> {ok, Names}.

handle_info(changed, _) -> {ok, folio_room:names()};
handle_info({'DOWN', _, process, _, _}, _) -> error(room_stopped);
handle_info(_, Names) -> {ok, Names}.

render([]) -> <<>>;
render(Names) ->
    [~B|<small role="status">Here now · |,
     lists:join(~", ", [zev_view:escape(Name) || Name <- Names]), ~"</small>"].
