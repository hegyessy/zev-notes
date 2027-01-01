-module(folio_notes).
-behaviour(gen_server).
-export([start_link/0, all/0, find/1, create/1, update/3, delete/2]).
-export([init/1, handle_call/3, handle_cast/2]).

start_link() -> gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).
all() -> call(all).
find(Slug) -> call({find, Slug}).
create(Fields) -> call({create, Fields}).
update(Slug, Revision, Fields) -> call({change, Slug, Revision, Fields}).
delete(Slug, Revision) -> call({change, Slug, Revision, delete}).

call(Request) ->
    try gen_server:call(?MODULE, Request)
    catch exit:_ -> unavailable
    end.

init([]) ->
    {ok, [Note#{revision => token()} || Note <- folio_samples:notes()]}.

handle_call(all, _, Notes) ->
    {reply, {ok, Notes}, Notes};
handle_call({find, Slug}, _, Notes) ->
    {reply, lookup(Slug, Notes), Notes};
handle_call({create, Fields}, _, Notes) ->
    Note = Fields#{slug => token(), revision => token()},
    {reply, {ok, Note}, [Note | Notes]};
handle_call({change, Slug, Revision, Change}, _, Notes) ->
    case lookup(Slug, Notes) of
        {ok, #{revision := Revision} = Previous} ->
            Rest = lists:delete(Previous, Notes),
            case Change of
                delete -> {reply, ok, Rest};
                _ ->
                    Note = Change#{slug => Slug, revision => token()},
                    {reply, {ok, Note}, [Note | Rest]}
            end;
        _ -> {reply, conflict, Notes}
    end.

handle_cast(_, Notes) -> {noreply, Notes}.

lookup(Slug, Notes) ->
    case lists:search(fun(Note) -> maps:get(slug, Note) =:= Slug end, Notes) of
        {value, Note} -> {ok, Note};
        false -> not_found
    end.

token() -> binary:encode_hex(crypto:strong_rand_bytes(16), lowercase).
