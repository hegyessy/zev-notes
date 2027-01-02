-module(folio_part).
-behaviour(zev_model).
-export([schema/0, append/4, read/2, remove/2]).

schema() ->
    #{table => file_parts,
      fields => #{file_id => #{type => integer, required => true, references => folio_file},
                  position => #{type => integer, required => true},
                  content => #{type => text, required => true}},
      indexes => [#{on => [file_id, position]}]}.

%% The store's text type needs UTF-8. Only encode at the storage boundary.
append(Tx, Id, Offset, Bytes) ->
    zev_store:create(Tx, ?MODULE, #{file_id => Id, position => Offset, content => base64:encode(Bytes)}).

parts(Store, Id) ->
    zev_store:all(Store, ?MODULE, #{where => #{file_id => Id}, order_by => [{position, asc}]}).

read(View, Id) ->
    maybe
        {ok, Parts} ?= parts(View, Id),
        {ok, [base64:decode(Content) || #{content := Content} <- Parts]}
    end.

remove(Tx, Id) ->
    maybe
        {ok, Parts} ?= parts(Tx, Id),
        delete(Tx, Parts)
    end.

delete(_, []) -> ok;
delete(Tx, [Part | More]) ->
    maybe
        ok ?= zev_store:delete(Tx, Part),
        delete(Tx, More)
    end.
