-module(folio_samples).
-export([notes/0]).

notes() ->
    [#{slug => ~"ferry", title => ~"Before the ferry", date => ~"18 June",
       body => ~"Bring the small camera & a notebook. Meet Ada on the upper deck."},
     #{slug => ~"blue", title => ~"A study in blue", date => ~"14 June",
       body => ~"Cobalt on the doors. A stripe of faded paint along the hull.\n\nMix ultramarine with a little burnt sienna for the shadow."},
     #{slug => ~"garden", title => ~"Lemons & jasmine", date => ~"9 June",
       body => ~"The lemon tree has its first flower. Leave the window open tonight."}].
