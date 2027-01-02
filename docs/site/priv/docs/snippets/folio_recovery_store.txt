-module(folio_notes).
-export([options/0, attachment/4, seed/1, page/2, find/2, current/2, history/2, restore/5, create/2, update/4, delete/3]).

options() ->
    File = case os:getenv("ZEV_DATABASE", "") of
        "" -> "data/folio.sqlite3";
        Path -> Path
    end,
    #{database => File, models => [folio_note, folio_tag, folio_writer, folio_share, folio_file, folio_part, folio_history]}.

%% The offline seed command calls this inside a single transaction.
seed(Store) ->
    seed(Store, lists:reverse(folio_samples:notes()), 1).

seed(_, [], _) -> ok;
seed(Store, [#{slug := Slug} = Sample | Rest], Rank) ->
    case lookup(Store, ~"owner", Slug) of
        {ok, _} -> seed(Store, Rest, Rank + 1);
        not_found ->
            maybe
                {ok, _} ?= zev_store:create(Store, folio_note, Sample#{owner => ~"owner", modified => Rank}),
                seed(Store, Rest, Rank + 1)
            end;
        Error -> Error
    end.

page(Scope, Filters) ->
    read(Scope, read, fun(View, Owner) -> folio_search:page(View, Owner, Filters) end).

find(Scope, Slug) ->
    read(Scope, read, fun(View, Owner) ->
        maybe
            {ok, #{id := Id} = Row} ?= lookup(View, Owner, Slug),
            {ok, Files} ?= folio_file:listed(View, Id),
            {ok, folio_tag:present(Row#{files => Files}, <<>>)}
        end
    end).

current(Scope, Slug) ->
    read(Scope, edit, fun(View, Owner) ->
        maybe
            {ok, Row} ?= lookup(View, Owner, Slug),
            {ok, folio_tag:present(Row, <<>>)}
        end
    end).

attachment(Scope, Slug, Need, Fun) ->
    Access = case Need of read -> fun read/3; _ -> fun write/3 end,
    Access(Scope, Need, fun(Store, Owner) ->
        maybe
            {ok, #{id := Id}} ?= lookup(Store, Owner, Slug),
            Fun(Store, Id)
        end
    end).

read(Scope, Need, Fun) ->
    run(fun(Store) ->
        zev_store:snapshot(Store, fun(View) ->
            folio_access:with_book(View, Scope, Need, fun(Owner) -> Fun(View, Owner) end)
        end)
    end).

lookup(Store, Owner, Slug) ->
    case zev_store:all(Store, folio_note, #{where => #{owner => Owner, slug => Slug}, limit => 1, include => [tags]}) of
        {ok, [Note]} -> {ok, Note};
        {ok, []} -> not_found;
        Error -> Error
    end.

create({Writer, Book} = Scope, Fields) ->
    Key = maps:get(attempt, Fields, <<>>),
    Slug = case Key of
        <<>> -> binary:encode_hex(crypto:strong_rand_bytes(16), lowercase);
        _ -> binary:encode_hex(crypto:hash(sha256, term_to_binary({Writer, Book, Key})), lowercase)
    end,
    write(Scope, edit, fun(Tx, Owner) ->
        maybe
            not_found ?= case lookup(Tx, Owner, Slug) of
                {ok, _} -> {duplicate, Slug};
                Other -> Other
            end,
            {ok, Row} ?= zev_store:create(Tx, folio_note, (stamp(Fields))#{owner => Owner, slug => Slug}),
            ok ?= folio_tag:add(Tx, maps:get(id, Row), maps:get(tags, Fields)),
            {ok, Row}
        end
    end).

write(Scope, Need, Fun) ->
    run(fun(Store) ->
        zev_store:transaction(Store, fun(Tx) ->
            folio_access:with_book(Tx, Scope, Need, fun(Owner) -> Fun(Tx, Owner) end)
        end)
    end).

stamp(Fields) ->
    (maps:with([title, body, date], Fields))#{modified => erlang:system_time(microsecond)}.

update(Scope, Slug, Revision, Fields) ->
    change(Scope, edit, Slug, Revision, fun(Tx, Note) -> replace(Tx, Note, Fields) end).

history(Scope, Slug) ->
    read(Scope, history, fun(View, Owner) ->
        maybe
            {ok, #{id := Id} = Note} ?= lookup(View, Owner, Slug),
            {ok, Rows} ?= folio_history:list(View, Id),
            {ok, folio_tag:present(Note#{history => Rows}, <<>>)}
        end
    end).

restore(Scope, Slug, Revision, Version, Date) ->
    change(Scope, history, Slug, Revision, fun(Tx, #{id := Id} = Note) ->
        maybe
            {ok, Rows} ?= folio_history:list(Tx, Id),
            case [R || #{id := N} = R <- Rows, integer_to_binary(N) =:= Version] of
                [#{tag_text := Text} = Old] ->
                    Tags = case Text of <<>> -> []; _ -> binary:split(Text, ~", ", [global]) end,
                    replace(Tx, Note, Old#{tags => Tags, date => Date});
                [] -> conflict
            end
        end
    end).

replace(Tx, #{id := Id, tags := Tags} = Note, Fields) ->
    Same = maps:with([title, body], Fields) =:= maps:with([title, body], Note)
        andalso lists:sort(maps:get(tags, Fields)) =:= lists:sort([Name || #{name := Name} <- Tags]),
    case Same of
        true -> {ok, Note};
        false -> save_change(Tx, Id, Tags, Note, Fields)
    end.

save_change(Tx, Id, Tags, Note, Fields) ->
    maybe
        ok ?= folio_history:remember(Tx, Note),
        ok ?= folio_tag:remove(Tx, Tags),
        {ok, Row} ?= zev_store:update(Tx, Note, stamp(Fields)),
        ok ?= folio_tag:add(Tx, Id, maps:get(tags, Fields)),
        {ok, Row}
    end.

delete(Scope, Slug, Revision) ->
    change(Scope, delete, Slug, Revision, fun(Tx, #{id := Id} = Note) ->
        maybe
            ok ?= folio_tag:remove(Tx, maps:get(tags, Note)),
            ok ?= folio_history:clear(Tx, Id),
            ok ?= folio_file:clear(Tx, Id),
            zev_store:delete(Tx, Note)
        end
    end).

change(Scope, Need, Slug, Revision, Write) ->
    write(Scope, Need, fun(Tx, Owner) ->
        case lookup(Tx, Owner, Slug) of
            {ok, #{'__meta__' := #{revision := Revision}} = Note} ->
                Write(Tx, Note);
            {ok, _} -> conflict;
            not_found -> not_found;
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
