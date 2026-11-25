#!/bin/sh
# Play the endgame on a local test server: a maxed, invincible character (account p2),
# real boss health, Realm 1 closes on arrival so the castle opens, then the Reliquary
# and the Hollow Heart. Nothing is saved. Closing the game stops the server.
set -u
GODOT=/home/hugo/Godot/godot_voxel_editor
GAME=/home/hugo/Godot/Projects/VoxelRealms
PORT=24991
DATA="${HOME}/.cache/voidrealm-endgame-play"
mkdir -p "$DATA/server" "$DATA/client"
XDG_DATA_HOME="$DATA/server" "$GODOT" --headless --path "$GAME" res://scenes/server/dedicated.tscn -- \
	--port=$PORT --test --full-bosses --max-character > "$DATA/server.log" 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT INT TERM
for i in $(seq 1 180); do
	grep -q "creatures ready" "$DATA/server.log" 2>/dev/null && break
	sleep 1
done
sleep 2
XDG_DATA_HOME="$DATA/client" "$GODOT" --path "$GAME" res://main.tscn -- \
	--online=127.0.0.1:$PORT --login=p2:12345 --play --endgame-play "$@"
