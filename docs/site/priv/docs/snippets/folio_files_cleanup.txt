-module(folio_cleanup).
-behaviour(gen_server).
-export([start_link/0, init/1, handle_call/3, handle_cast/2, handle_info/2]).

start_link() -> gen_server:start_link(?MODULE, [], []).

init([]) -> self() ! sweep, {ok, idle}.

handle_call(_, _, State) -> {reply, ok, State}.
handle_cast(_, State) -> {noreply, State}.

handle_info(sweep, State) ->
    Result = zev_pool:run(folio_notes, #{wait => 500}, fun(Store) ->
        zev_store:transaction(Store, fun(Tx) -> folio_file:expire(Tx, erlang:system_time(second)) end)
    end),
    case Result of
        ok -> ok;
        _ -> logger:warning("Attachment cleanup deferred until next sweep")
    end,
    erlang:send_after(60000, self(), sweep),
    {noreply, State};
handle_info(_, State) -> {noreply, State}.
