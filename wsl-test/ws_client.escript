#!/usr/bin/env escript
%% Runs on Windows. Usage: escript ws_client.escript Label Host Port PayloadBytes Runs SummaryFile
-mode(compile).
main([Label, HostS, PortS, SizeS, RunsS, Summary]) ->
    {ok, Host} = inet:parse_address(HostS),
    Port = list_to_integer(PortS), Size = list_to_integer(SizeS),
    io:format("=== ~s port ~p payload ~p, OTP ~s~n", [Label, Port, Size, erlang:system_info(otp_release)]),
    io:format("wslrelay: ~s~n", [os:cmd("tasklist /FI \"IMAGENAME eq wslrelay.exe\"")]),
    [begin
        R = run(Label, Host, Port, Size, N),
        ok = file:write_file(Summary, io_lib:format("| ~s | ~p | ~p | ~s |~n", [Label, Size, N, R]), [append])
     end || N <- lists:seq(1, list_to_integer(RunsS))],
    ok.

run(Label, Host, Port, Len, N) ->
    io:format("~n--- ~s size ~p run ~p~n", [Label, Len, N]),
    {ok, S} = gen_tcp:connect(Host, Port, [binary, {active,false}, {show_econnreset,true},
        {send_timeout, 10000}, {send_timeout_close, true}, {exit_on_close, false}], 5000),
    {ok, Local} = inet:port(S),
    io:format("client local port ~p~n", [Local]),
    ok = gen_tcp:send(S, "GET /ws HTTP/1.1\r\nhost: localhost\r\nupgrade: websocket\r\nconnection: upgrade\r\n"
        "sec-websocket-key: x3JJHMbDL1EzLkh9GBhXDw==\r\nsec-websocket-version: 13\r\n\r\n"),
    {ok, <<"HTTP/1.1 101", _/bits>>} = gen_tcp:recv(S, 0, 5000),
    T0 = erlang:monotonic_time(millisecond),
    ok = gen_tcp:send(S, <<1:1,0:3,2:4,1:1,127:7,Len:64,0:32>>),
    Sends = send_all(S, binary:copy(<<0>>, 65536), Len),
    T1 = erlang:monotonic_time(millisecond),
    Recv = gen_tcp:recv(S, 4, 10000),
    T2 = erlang:monotonic_time(millisecond),
    %% If the close frame arrived, does the TCP close (FIN) follow, or does the socket stay open?
    After = case Recv of
        {ok, _} -> R2 = gen_tcp:recv(S, 0, 10000), {R2, erlang:monotonic_time(millisecond) - T2};
        _ -> n_a
    end,
    io:format("sends ~p (~p ms), recv ~p (~p ms), after ~p~n", [Sends, T1 - T0, Recv, T2 - T1, After]),
    Open = snap(Port, Local, "client still open"),
    gen_tcp:close(S),
    _ = snap(Port, Local, "client closed +0s"),
    timer:sleep(2000), Two = snap(Port, Local, "client closed +2s"),
    timer:sleep(8000), Final = snap(Port, Local, "client closed +10s"),
    lists:flatten(io_lib:format("~s | ~p ms | ~s | ~s | ~s | ~s | ~s",
        [fmt_sends(Sends), T1 - T0, fmt_recv(Recv, T2 - T1), fmt_after(After), Open, Two, Final])).

send_all(S, Chunk, Len) when Len >= 65536 ->
    case gen_tcp:send(S, Chunk) of ok -> send_all(S, Chunk, Len - 65536); E -> {send, E} end;
send_all(S, _, Len) ->
    case gen_tcp:send(S, binary:copy(<<0>>, Len)) of ok -> ok; E -> {send, E} end.

fmt_sends(ok) -> "ok";
fmt_sends({send, {error, E}}) -> atom_to_list(E).
fmt_recv({ok, <<136,2,3,241>>}, T) -> io_lib:format("close 1009 (~p ms)", [T]);
fmt_recv({ok, B}, T) -> io_lib:format("~p (~p ms)", [B, T]);
fmt_recv({error, E}, T) -> io_lib:format("~p (~p ms)", [E, T]).
fmt_after(n_a) -> "-";
fmt_after({{error, E}, T}) -> io_lib:format("~p (~p ms)", [E, T]);
fmt_after({{ok, B}, T}) -> io_lib:format("data ~p B (~p ms)", [byte_size(B), T]).

%% Returns the states of the Windows-side sockets of this connection.
snap(Port, Local, What) ->
    Net = os:cmd("netstat -ano -p tcp"),
    Lines = [L || L <- string:split(Net, "\n", all),
        string:find(L, ":" ++ integer_to_list(Port) ++ " ") =/= nomatch,
        string:find(L, ":" ++ integer_to_list(Local) ++ " ") =/= nomatch],
    io:format("[~s] netstat (Windows):~n~s~n", [What, Lines]),
    io:format("[~s] ss (WSL):~n~s~n", [What, os:cmd("wsl.exe -u root -e ss -tanpo \"( sport = :"
        ++ integer_to_list(Port) ++ " )\"")]),
    States = [begin [_, L1, F1, St | _] = string:lexemes(string:trim(L), " \t\r"),
            lists:flatten([L1, "->", F1, " ", St]) end
        || L <- Lines, length(string:lexemes(string:trim(L), " \t\r")) >= 5],
    case States of [] -> "none"; _ -> lists:flatten(lists:join("; ", States)) end.
