-module(ws_h).
-export([init/2, websocket_handle/2, websocket_info/2]).
init(Req, State) -> {cowboy_websocket, Req, State, #{max_frame_size => 8}}.
websocket_handle(_, State) -> {[], State}.
websocket_info(_, State) -> {[], State}.
