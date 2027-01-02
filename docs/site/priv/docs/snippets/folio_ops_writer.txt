-module(folio_writer).
-behaviour(zev_model).
-export([main/0, schema/0, create/3, find/2, verify/2]).

schema() ->
    #{table => writers, fields => #{
        username => #{type => text, required => true, unique => true},
        password_hash => #{type => text, required => true}}}.

create(Store, Username, Password) ->
    case valid_username(Username) of
        false -> {error, invalid_username};
        true ->
            try
                case folio_password:hash(Password) of
                    {error, invalid_password} -> {error, invalid_password};
                    {ok, Credential} ->
                        Fields = #{username => Username, password_hash => Credential},
                        case zev_store:create(Store, ?MODULE, Fields) of
                            {ok, _} -> {ok, Username};
                            {error, unique} -> {error, conflict};
                            _ -> {error, unavailable}
                        end
                end
            catch _:_ -> {error, unavailable} end
    end.

find(Store, Username) ->
    case valid_username(Username) of
        false -> not_found;
        true ->
            case zev_store:all(Store, ?MODULE, #{where => #{username => Username}}) of
                {ok, [Account]} -> {ok, Account};
                {ok, []} -> not_found;
                {error, _} -> {error, unavailable}
            end
    end.

verify({ok, #{username := Username, password_hash := Credential}}, Password) ->
    case folio_password:verify(Password, Credential) of
        true -> {ok, Username};
        false -> error
    end;
verify(not_found, Password) ->
    _ = folio_password:verify(Password, folio_password:dummy()),
    error;
verify({error, _}, _) -> {error, unavailable}.

%% Usernames are immutable owner names; no trimming or case conversion.
valid_username(<<First, Rest/binary>>) when First >= $a, First =< $z,
        byte_size(Rest) < 24 -> username_tail(Rest);
valid_username(_) -> false.

username_tail(<<>>) -> true;
username_tail(<<Char, Rest/binary>>) when
        Char >= $a, Char =< $z; Char >= $0, Char =< $9; Char =:= $_ ->
    username_tail(Rest);
username_tail(_) -> false.

%% Called only from the offline writer command with terminal echo off.
main() ->
    ok = io:setopts([{encoding, unicode}]),
    [Username] = init:get_plain_arguments(),
    Name = unicode:characters_to_binary(Username),
    Options = folio_notes:options(),
    #{database := Target, models := Models} = Options,
    Adapter = maps:get(adapter, Options, zev_sqlite),
    Adapter =:= zev_postgres orelse filelib:is_regular(Target) orelse
        fail("Run bin/zev db setup --offline first."),
    Password = read("Password (at least 15 characters): "),
    Password =:= read("Repeat password: ") orelse fail("Passwords differ."),
    {ok, _} = application:ensure_all_started(Adapter),
    Store = case zev_store:open(Adapter, Target, Models) of
        {ok, Connection} -> Connection;
        _ -> fail("Could not connect. Check database settings.")
    end,
    Result = try folio_writer:create(Store, Name, Password)
             after zev_store:close(Store) end,
    case Result of
        {ok, _} -> io:format("Created writer ~ts.~n", [Name]);
        {error, conflict} -> fail("That writer already exists.");
        {error, invalid_username} -> fail("Use 1 to 24 lowercase letters, digits or underscores. Start with a letter.");
        {error, invalid_password} -> fail("Use at least 15 characters and at most 1024 UTF-8 bytes.");
        _ -> fail("Could not create writer. Check the database setup.")
    end.

read(Prompt) ->
    io:put_chars(Prompt),
    Line = io:get_line(""),
    io:nl(),
    case Line of
        Chars when is_list(Chars) -> unicode:characters_to_binary(string:chomp(Chars));
        _ -> fail("Could not read password.")
    end.

fail(Message) ->
    io:format(standard_error, "~s~n", [Message]),
    halt(1).
