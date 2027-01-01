-module(folio_room).
-behaviour(gen_server).
-export([start_link/0, join/1, names/0, edited/1, init/1, handle_call/3, handle_cast/2, handle_info/2]).

start_link() -> gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

join(Scope) ->
    Server = whereis(?MODULE),
    monitor(process, Server),
    gen_server:call(Server, {join, Scope}).

names() -> gen_server:call(?MODULE, names).

edited({_, Book}) -> gen_server:cast(?MODULE, {edited, Book}).

init([]) -> {ok, {zev_presence:new(), #{}}}.

handle_call({join, {_, Book} = Scope}, {Pid, _}, {Members, Waiting}) ->
    Next = zev_presence:put(Pid, Scope, Members),
    notify(Book, Next, changed),
    {reply, list(Book, Next), {Next, Waiting}};
handle_call(names, {Pid, _}, {Members, Waiting}) ->
    case zev_presence:find(Pid, Members) of
        {ok, {_, Book}} -> {reply, list(Book, Members), {Members, Waiting}};
        _ -> {reply, [], {Members, Waiting}}
    end.

%% Collapse a burst of commits into one hint per notebook per half second.
handle_cast({edited, Book}, {Members, Waiting} = State) ->
    case maps:is_key(Book, Waiting) of
        true -> {noreply, State};
        false ->
            erlang:send_after(500, self(), {refresh, Book}),
            {noreply, {Members, Waiting#{Book => true}}}
    end.

handle_info({refresh, Book}, {Members, Waiting}) ->
    notify(Book, Members, refresh),
    {noreply, {Members, maps:remove(Book, Waiting)}};
handle_info(Message, {Members, Waiting} = State) ->
    case zev_presence:down(Message, Members) of
        {_, {_, Book}, Next} ->
            notify(Book, Next, changed),
            {noreply, {Next, Waiting}};
        ignore -> {noreply, State}
    end.

%% Send only an invalidation to workers in this notebook. Each worker
%% must pass Live's current access check before it can ask for names.
notify(Book, Members, Message) ->
    [Pid ! Message || Pid <- maps:keys(Members),
                      {ok, {_, Room}} <- [zev_presence:find(Pid, Members)], Room =:= Book].

list(Book, Members) ->
    lists:usort([Name || {Name, Room} <- zev_presence:values(Members), Room =:= Book]).
