-module(folio_notes).
-export([options/0, seed/1, all/0, find/1, create/1, update/3, delete/2]).

options() ->
    File = case os:getenv("ZEV_DATABASE", "") of
        "" -> "data/folio.sqlite3";
        Path -> Path
    end,
    #{database => File, models => [folio_note]}.

%% The offline seed command calls this inside a single transaction.
seed(Store) ->
    Samples = folio_samples:notes(),
    seed(Store, Samples, length(Samples)).

seed(_, [], _) -> ok;
seed(Store, [#{slug := Slug} = Sample | Rest], Rank) ->
    case lookup(Store, Slug) of
        {ok, _} -> seed(Store, Rest, Rank - 1);
        not_found ->
            maybe
                {ok, _} ?= zev_store:create(Store, folio_note, Sample#{modified => Rank}),
                seed(Store, Rest, Rank - 1)
            end;
        Error -> Error
    end.

all() ->
    run(fun(Store) ->
        zev_store:all(Store, folio_note, #{order_by => [{modified, desc}, {id, desc}]})
    end).

find(Slug) ->
    run(fun(Store) -> lookup(Store, Slug) end).

lookup(Store, Slug) ->
    case zev_store:all(Store, folio_note, #{where => #{slug => Slug}, limit => 1}) of
        {ok, [Note]} -> {ok, Note};
        {ok, []} -> not_found;
        Error -> Error
    end.

create(Fields) ->
    Slug = binary:encode_hex(crypto:strong_rand_bytes(16), lowercase),
    run(fun(Store) -> zev_store:create(Store, folio_note, (stamp(Fields))#{slug => Slug}) end).

stamp(Fields) ->
    (maps:with([title, body, date], Fields))#{modified => erlang:system_time(microsecond)}.

update(Slug, Revision, Fields) ->
    change(Slug, Revision, fun(Store, Note) -> zev_store:update(Store, Note, stamp(Fields)) end).

delete(Slug, Revision) ->
    change(Slug, Revision, fun zev_store:delete/2).

change(Slug, Revision, Write) ->
    run(fun(Store) ->
        case lookup(Store, Slug) of
            {ok, #{'__meta__' := #{revision := Revision}} = Note} -> Write(Store, Note);
            {ok, _} -> conflict;
            not_found -> conflict;
            Error -> Error
        end
    end).

run(Fun) ->
    case zev_pool:run(?MODULE, #{wait => 500}, Fun) of
        {ok, #{'__meta__' := #{revision := Rev}} = Row} -> {ok, Row#{revision => Rev}};
        {error, conflict} -> conflict;
        {error, _} -> unavailable;
        Result -> Result
    end.
