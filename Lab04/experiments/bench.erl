-module(bench).
%% Headless benchmark for Opty. Uses the unmodified server/client modules of
%% whatever build is in the code path (backward or forward validation), runs
%% Trials independent trials of Secs seconds each and appends one CSV line per
%% client and trial to OutFile:
%%   cc,label,clients,entries,reads,writes,pct,trial,client,total,ok
-export([run/10]).

run(CC, Label, Clients, Entries, Reads, Writes, Pct, Secs, Trials, OutFile) ->
    Accessed = max(1, round(Entries * Pct / 100)),
    {ok, F} = file:open(OutFile, [append]),
    lists:foreach(
      fun(Trial) ->
          Rows = trial(Clients, Entries, Reads, Writes, Accessed, Secs),
          [io:format(F, "~s,~s,~w,~w,~w,~w,~w,~w,~w,~w,~w~n",
                     [CC, Label, Clients, Entries, Reads, Writes, Pct,
                      Trial, Id, Total, Ok]) || {Id, Total, Ok} <- Rows]
      end, lists:seq(1, Trials)),
    file:close(F).

trial(Clients, Entries, Reads, Writes, Accessed, Secs) ->
    Server = server:start(Entries),
    Pids = [client:start(Id, Entries, Reads, Writes, Server, Accessed)
            || Id <- lists:seq(1, Clients)],
    timer:sleep(Secs * 1000),
    [P ! {stop, self()} || P <- Pids],
    Rows = [receive {done, P, Id, Total, Ok} -> {Id, Total, Ok} end || P <- Pids],
    Ref = erlang:monitor(process, Server),
    Server ! stop,
    receive {'DOWN', Ref, _, _, _} -> ok end,
    timer:sleep(200),                   % let entries/validator wind down
    lists:sort(Rows).
