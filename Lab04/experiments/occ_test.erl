-module(occ_test).
%% Lost-update check: Clients processes run read-increment-write transactions
%% on entry 1 for Ms milliseconds. With correct concurrency control the final
%% value of entry 1 equals the number of committed transactions.
-export([run/2, pair/3]).

run(Clients, Ms) ->
    Server = server:start(1),
    Self = self(),
    Pids = [spawn(fun() -> worker(Server, Self, 0) end) || _ <- lists:seq(1, Clients)],
    timer:sleep(Ms),
    [P ! stop || P <- Pids],
    Commits = lists:sum([receive {committed, P, C} -> C end || P <- Pids]),
    Server ! {open, self()},
    Final = receive {transaction, V, Store} ->
                H = handler:start(self(), V, Store),
                R = make_ref(), H ! {read, R, 1},
                receive {value, R, X} -> X end
            end,
    Server ! stop,
    io:format("commits=~w final_value=~w -> ~s~n",
              [Commits, Final, if Commits == Final -> "OK"; true -> "LOST UPDATES" end]),
    Commits == Final.

worker(Server, Parent, Committed) ->
    receive stop -> Parent ! {committed, self(), Committed}
    after 0 ->
        Server ! {open, self()},
        receive {transaction, V, Store} ->
            H = handler:start(self(), V, Store),
            R = make_ref(), H ! {read, R, 1},
            X = receive {value, R, Val} -> Val end,
            H ! {write, 1, X + 1},
            C = make_ref(), H ! {commit, C},
            receive
                {C, ok} -> worker(Server, Parent, Committed + 1);
                {C, abort} -> worker(Server, Parent, Committed)
            end
        end
    end.

%% Consistency check: Writers set entries 1 and 2 to the same new value in one
%% transaction; Readers read both and commit. A committed reader that saw
%% different values would be a non-serializable execution.
pair(Writers, Readers, Ms) ->
    Server = server:start(2),
    Self = self(),
    W = [spawn(fun() -> pw(Server, Self, 0) end) || _ <- lists:seq(1, Writers)],
    R = [spawn(fun() -> pr(Server, Self, 0, 0) end) || _ <- lists:seq(1, Readers)],
    timer:sleep(Ms),
    [P ! stop || P <- W ++ R],
    WC = lists:sum([receive {wdone, P, C} -> C end || P <- W]),
    {RC, Bad} = lists:foldl(fun(P, {A, B}) -> receive {rdone, P, C, X} -> {A + C, B + X} end end,
                            {0, 0}, R),
    Server ! stop,
    io:format("writer commits=~w reader commits=~w inconsistent reads committed=~w -> ~s~n",
              [WC, RC, Bad, if Bad == 0 -> "OK"; true -> "NOT SERIALIZABLE" end]),
    Bad == 0.

pw(Server, Parent, N) ->
    receive stop -> Parent ! {wdone, self(), N}
    after 0 ->
        Server ! {open, self()},
        receive {transaction, V, Store} ->
            H = handler:start(self(), V, Store),
            X = erlang:unique_integer([positive]),
            H ! {write, 1, X}, H ! {write, 2, X},
            C = make_ref(), H ! {commit, C},
            receive {C, ok} -> pw(Server, Parent, N + 1);
                    {C, abort} -> pw(Server, Parent, N) end
        end
    end.

pr(Server, Parent, N, Bad) ->
    receive stop -> Parent ! {rdone, self(), N, Bad}
    after 0 ->
        Server ! {open, self()},
        receive {transaction, V, Store} ->
            H = handler:start(self(), V, Store),
            R1 = make_ref(), H ! {read, R1, 1},
            A = receive {value, R1, Va} -> Va end,
            R2 = make_ref(), H ! {read, R2, 2},
            B = receive {value, R2, Vb} -> Vb end,
            C = make_ref(), H ! {commit, C},
            receive
                {C, ok} when A == B -> pr(Server, Parent, N + 1, Bad);
                {C, ok} -> pr(Server, Parent, N + 1, Bad + 1);
                {C, abort} -> pr(Server, Parent, N, Bad)
            end
        end
    end.
