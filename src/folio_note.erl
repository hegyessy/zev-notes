-module(folio_note).
-behaviour(zev_model).
-export([schema/0]).

schema() ->
    #{table => notes,
      indexes => [#{on => [owner, id]}],
      fields => #{owner => #{type => text, required => true, default => ~"owner"},
                  slug => #{type => text, required => true, unique => true},
                  title => #{type => text, required => true},
                  body => #{type => text, required => true},
                  date => #{type => text, required => true},
                  modified => #{type => integer, required => true}},
      relationships => #{tags => {has_many, folio_tag, note_id}}}.
