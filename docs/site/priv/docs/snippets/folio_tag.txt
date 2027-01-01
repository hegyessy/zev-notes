-module(folio_tag).
-behaviour(zev_model).
-export([schema/0, parse/1, present/2, add/3, remove/2]).

schema() ->
    #{table => note_tags,
      fields => #{note_id => #{type => integer, required => true, references => folio_note},
                  name => #{type => text, required => true}},
      indexes => [#{on => [note_id]}, #{on => [name, note_id]}]}.

parse(Text) when byte_size(Text) =< 2048 ->
    Parts = binary:split(Text, ~",", [global]),
    Names = lists:usort([unicode:characters_to_nfc_binary(string:casefold(Name))
                         || Part <- Parts, Name <- [string:trim(Part)], Name =/= <<>>]),
    case length(Names) =< 8 andalso lists:all(fun valid/1, Names) of
        true -> {ok, Names};
        false -> invalid
    end;
parse(_) -> invalid.

valid(Name) ->
    byte_size(Name) =< 128 andalso string:length(Name) =< 32 andalso
    binary:match(Name, [<<0>>, ~"\n", ~"\r"]) =:= nomatch.

present(#{tags := Tags} = Note, Q) ->
    Names = lists:sort([Name || #{name := Name} <- Tags]),
    Search = case Q of <<>> -> []; _ -> [{~"q", Q}] end,
    Links = [#{name => Name, url => <<"/?", (uri_string:compose_query([{~"tag", Name} | Search]))/binary>>}
             || Name <- Names],
    Note#{tags => Links, tag_text => iolist_to_binary(lists:join(~", ", Names))}.

add(_, _, []) -> ok;
add(Tx, Id, [Name | More]) ->
    maybe
        {ok, _} ?= zev_store:create(Tx, ?MODULE, #{note_id => Id, name => Name}),
        add(Tx, Id, More)
    end.

remove(_, []) -> ok;
remove(Tx, [Row | More]) ->
    maybe
        ok ?= zev_store:delete(Tx, Row),
        remove(Tx, More)
    end.
