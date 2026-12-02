-module(client).
-export([start/5, start/6]).

%% start/5: the client accesses the whole store (as in the statement).
start(ClientID, Entries, Reads, Writes, Server) ->
    start(ClientID, Entries, Reads, Writes, Server, Entries).

%% start/6: the client only accesses a random subset of Accessed entries of
%% the store. Each client draws its own subset (the rand state is per process),
%% so subsets have the same size but differ between clients and are not
%% necessarily contiguous. Read and write operations index into the subset.
start(ClientID, Entries, Reads, Writes, Server, Accessed) ->
    spawn(fun() ->
              Subset = list_to_tuple(subset(Entries, Accessed)),
              open(ClientID, Subset, Reads, Writes, Server, 0, 0)
          end).

subset(Entries, Entries) ->
    lists:seq(1, Entries);
subset(Entries, Accessed) ->
    lists:sublist([X || {_, X} <- lists:sort([{rand:uniform(), E} ||
                                              E <- lists:seq(1, Entries)])],
                  Accessed).

open(ClientID, Entries, Reads, Writes, Server, Total, Ok) ->
    Server ! {open, self()},
    receive
        {stop, From} ->
            io:format("~w: Transactions TOTAL:~w, OK:~w, -> ~w % ~n",
            [ClientID, Total, Ok, 100*Ok/max(Total, 1)]),
            From ! {done, self(), ClientID, Total, Ok},
            ok;
        {transaction, Validator, Store} ->
            Handler = handler:start(self(), Validator, Store),
            case do_transaction(ClientID, Entries, Reads, Writes, Handler) of
                ok ->
                    open(ClientID, Entries, Reads, Writes, Server, Total+1, Ok+1);
                abort ->
                    open(ClientID, Entries, Reads, Writes, Server, Total+1, Ok)
            end
    end.

do_transaction(_, _, 0, 0, Handler) ->
    do_commit(Handler);
do_transaction(ClientID, Entries, 0, Writes, Handler) ->
    do_write(Entries, Handler, ClientID),
    do_transaction(ClientID, Entries, 0, Writes-1, Handler);
do_transaction(ClientID, Entries, Reads, 0, Handler) ->
    do_read(Entries, Handler),
    do_transaction(ClientID, Entries, Reads-1, 0, Handler);
do_transaction(ClientID, Entries, Reads, Writes, Handler) ->
    Op = rand:uniform(),
    if Op >= 0.5 ->
         do_read(Entries, Handler),
         do_transaction(ClientID, Entries, Reads-1, Writes, Handler);
       true ->
         do_write(Entries, Handler, ClientID),
         do_transaction(ClientID, Entries, Reads, Writes-1, Handler)
    end.

%% Entries is the tuple of store indexes this client may access.
pick(Entries) ->
    element(rand:uniform(tuple_size(Entries)), Entries).

do_read(Entries, Handler) ->
    Ref = make_ref(),
    Num = pick(Entries),
    Handler ! {read, Ref, Num},
    receive
        {value, Ref, Value} -> Value
    end.

do_write(Entries, Handler, Value) ->
    Num = pick(Entries),
    Handler ! {write, Num, Value}.

do_commit(Handler) ->
    Ref = make_ref(),
    Handler ! {commit, Ref},
    receive
        {Ref, Value} -> Value
    end.
