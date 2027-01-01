-module(folio_people).
-behaviour(zev_live).
-export([mount/1, handle_info/2, handle_event/3, render/1]).

mount(#{live := #{connected := false}}) -> {ok, []};
mount(#{state := #{scope := Scope}}) ->
    {ok, {folio_room:join(Scope), tick()}}.

%% A fresh marker on mount also covers a missed message during reconnect.
tick() -> integer_to_binary(erlang:unique_integer([positive, monotonic])).

handle_event(_, _, Names) -> {ok, Names}.

handle_info(changed, {_, Tick}) -> {ok, {folio_room:names(), Tick}};
handle_info(refresh, {Names, _}) -> {ok, {Names, tick()}};
handle_info({'DOWN', _, process, _, _}, _) -> error(room_stopped);
handle_info(_, Names) -> {ok, Names}.

render([]) -> <<>>;
render({Names, Tick}) ->
    [~B|<small role="status" data-sync="|, Tick, ~B|">Here now · |,
     lists:join(~", ", [zev_view:escape(Name) || Name <- Names]), ~"</small>"].
