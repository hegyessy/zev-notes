-module(folio_access).
-export([require/1, current/1, with_book/4]).

require(Need) ->
    fun(#{state := #{writer := Name} = State, params := Params} = Ctx, Next) ->
        Book = maps:get(~"book", Params, Name),
        Scope = {Name, Book},
        case role(Scope) of
            unavailable -> zev_http:text(503, ~"Notebook unavailable.");
            Role ->
                case permits(Role, Need) of
                    true ->
                        Base = case Params of
                            #{~"book" := _} -> <<"/books/", Book/binary>>;
                            _ -> <<>>
                        end,
                        Next(Ctx#{state => State#{scope => Scope, book => Book, base => Base,
                            role => Role, owned => Role =:= owner, editable => permits(Role, edit)}});
                    false -> zev:render(Ctx, 404, ~"404", #{title => ~"Page not found"})
                end
        end
    end.

role({Name, Name}) -> owner;
role({_, Book} = Scope) when byte_size(Book) =< 24 ->
    case zev_pool:run(folio_notes, #{wait => 500}, fun(Store) -> folio_share:role(Store, Scope) end) of
        {error, _} -> unavailable;
        Role -> Role
    end;
role(_) -> denied.

%% Live rechecks the exact role before and after callbacks and while idle.
current(#{state := #{scope := Scope, role := Expected}}) ->
    role(Scope) =:= Expected.

%% Repeat the check inside the same snapshot or transaction as the note.
with_book(Store, {_, Book} = Scope, Need, Fun) ->
    case folio_share:role(Store, Scope) of
        unavailable -> unavailable;
        Role ->
            case permits(Role, Need) of
                true -> Fun(Book);
                false -> not_found
            end
    end.

permits(owner, _) -> true;
permits(editor, Need) -> Need =:= read orelse Need =:= edit;
permits(reader, read) -> true;
permits(_, _) -> false.
