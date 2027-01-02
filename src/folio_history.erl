-module(folio_history).
-behaviour(zev_model).
-export([schema/0, list/2, remember/2, clear/2]).

schema() ->
    #{table => note_history,
      fields => #{note_id => #{type => integer, required => true, references => folio_note},
                  title => #{type => text, required => true},
                  body => #{type => text, required => true},
                  tag_text => #{type => text, required => true},
                  date => #{type => text, required => true}},
      indexes => [#{on => [note_id, id]}]}.

list(Store, Id) ->
    zev_store:all(Store, ?MODULE, #{where => #{note_id => Id}, order_by => [{id, desc}]}).

remember(Tx, #{id := Id} = Note) ->
    Fields = maps:with([title, body, tag_text, date], folio_tag:present(Note, <<>>)),
    maybe
        {ok, _} ?= zev_store:create(Tx, ?MODULE, Fields#{note_id => Id}),
        {ok, Rows} ?= list(Tx, Id),
        remove(Tx, lists:nthtail(min(10, length(Rows)), Rows))
    end.

clear(Tx, Id) ->
    maybe
        {ok, Rows} ?= list(Tx, Id),
        remove(Tx, Rows)
    end.

remove(_, []) -> ok;
remove(Tx, [Row | Rest]) ->
    maybe
        ok ?= zev_store:delete(Tx, Row),
        remove(Tx, Rest)
    end.
