-module(folio_room).
-behaviour(gen_server).
-export([start_link/0, join/1, names/0, init/1, handle_call/3, handle_cast/2, handle_info/2]).

start_link() -> gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

join(Scope) ->
    Server = whereis(?MODULE),
    monitor(process, Server),
    gen_server:call(Server, {join, Scope}).

names() -> gen_server:call(?MODULE, names).

init([]) -> {ok, zev_presence:new()}.

handle_call({join, {_, Book} = Scope}, {Pid, _}, Members) ->
    Next = zev_presence:put(Pid, Scope, Members),
    notify(Book, Next),
    {reply, list(Book, Next), Next};
handle_call(names, {Pid, _}, Members) ->
    case zev_presence:find(Pid, Members) of
        {ok, {_, Book}} -> {reply, list(Book, Members), Members};
        _ -> {reply, [], Members}
    end.

handle_cast(_, Members) -> {noreply, Members}.

handle_info(Message, Members) ->
    case zev_presence:down(Message, Members) of
        {_, {_, Book}, Next} ->
            notify(Book, Next),
            {noreply, Next};
        ignore -> {noreply, Members}
    end.

%% Send only an invalidation to workers in this notebook. Each worker
%% must pass Live's current access check before it can ask for names.
notify(Book, Members) ->
    [Pid ! changed || Pid <- maps:keys(Members),
                      {ok, {_, Room}} <- [zev_presence:find(Pid, Members)], Room =:= Book].

list(Book, Members) ->
    lists:usort([Name || {Name, Room} <- zev_presence:values(Members), Room =:= Book]).
