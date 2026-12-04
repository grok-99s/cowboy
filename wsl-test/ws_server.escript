#!/usr/bin/env escript
%% Runs inside WSL2. Usage: escript ws_server.escript CowboyDir Port HandlerDir
-mode(compile).
main([Dir, PortS, HDir]) ->
    [code:add_pathz(P) || P <- [HDir, Dir ++ "/ebin"] ++ filelib:wildcard(Dir ++ "/deps/*/ebin")],
    {ok, _} = application:ensure_all_started(cowboy),
    Dispatch = cowboy_router:compile([{'_', [{"/ws", ws_h, []}]}]),
    {ok, _} = cowboy:start_clear(probe, [{ip, {0,0,0,0}}, {port, list_to_integer(PortS)}],
        #{env => #{dispatch => Dispatch}}),
    io:format("OTP ~s listening on ~s (~s)~n", [erlang:system_info(otp_release), PortS, Dir]),
    receive after infinity -> ok end.
