extends Node3D

## Headless loopback assertions for the DevTools TCP bridge
## (docs/devtools.md): a real StreamPeerTCP client connects to the in-process
## server and exercises the JSON-lines protocol end to end.
## Run: ~/Downloads/Godot.app/Contents/MacOS/Godot --path . --headless \
##          res://tests/test_devtools_bridge.tscn

## Off the default port so a live dev-run game never collides with the suite.
const TEST_PORT := 8652
const POLL_FRAMES := 600

var _failures := 0
var _checks := 0
var _client := StreamPeerTCP.new()


func _ready() -> void:
	DevTools.enable()

	var listen_err := DevTools.start_bridge(TEST_PORT)
	_check(listen_err == OK, "bridge listens on 127.0.0.1:%d" % TEST_PORT)

	await _test_client_connects()
	await _test_help_roundtrip()
	await _test_state_app_reports_this_scene()
	await _test_two_requests_share_one_connection()
	await _test_bridge_serves_while_paused()
	await _test_malformed_json_gets_an_error()
	await _test_screenshot_refuses_headless()

	print("")
	print("%d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  PASS  %s" % label)
	else:
		_failures += 1
		print("  FAIL  %s" % label)


func _send(text: String) -> void:
	_client.put_data((text + "\n").to_utf8_buffer())


## Reads one newline-terminated response, pumping frames so the server's
## _process poll runs. Empty string = timeout.
func _read_line() -> String:
	var buf := ""
	for _i in POLL_FRAMES:
		_client.poll()
		var available := _client.get_available_bytes()
		if available > 0:
			buf += _client.get_utf8_string(available)
			var nl := buf.find("\n")
			if nl >= 0:
				return buf.substr(0, nl)
		await get_tree().process_frame
	return ""


func _request(payload: String) -> Dictionary:
	_send(payload)
	var line := await _read_line()
	if line.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(line)
	return parsed if parsed is Dictionary else {}


func _test_client_connects() -> void:
	_client.connect_to_host("127.0.0.1", TEST_PORT)
	var connected := false
	for _i in POLL_FRAMES:
		_client.poll()
		if _client.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			connected = true
			break
		await get_tree().process_frame
	_check(connected, "client connects over loopback")


func _test_help_roundtrip() -> void:
	var response := await _request('{"id": 7, "cmd": "help"}')
	_check(
		response.get("ok", false) and int(response.get("id", -1)) == 7,
		"help round-trips with the request id echoed"
	)
	_check(
		response.get("data", {}).get("commands", {}).has("enemy.spawn"),
		"help payload carries the command listing"
	)


func _test_state_app_reports_this_scene() -> void:
	var response := await _request('{"id": 8, "cmd": "state.app"}')
	_check(
		response.get("data", {}).get("scene", "") == name and response["data"]["headless"],
		"state.app over the wire sees the running scene"
	)


func _test_two_requests_share_one_connection() -> void:
	var first := await _request('{"id": 9, "cmd": "time.scale", "args": {"value": 3.0}}')
	var second := await _request('{"id": 10, "cmd": "state.app"}')
	_check(
		first.get("ok", false)
			and is_equal_approx(float(second.get("data", {}).get("time_scale", 0.0)), 3.0),
		"sequential requests on one connection see each other's effects"
	)
	await _request('{"id": 11, "cmd": "time.scale", "args": {"value": 1.0}}')


func _test_bridge_serves_while_paused() -> void:
	# Card select and the pause menu pause the tree — the bridge must keep
	# answering or the agent deadlocks exactly when it needs to click.
	var paused := await _request('{"id": 20, "cmd": "time.pause", "args": {"paused": true}}')
	var while_paused := await _request('{"id": 21, "cmd": "state.app"}')
	var unpaused := await _request('{"id": 22, "cmd": "time.pause", "args": {"paused": false}}')
	_check(
		paused.get("ok", false)
			and while_paused.get("data", {}).get("paused", false)
			and unpaused.get("ok", false) and not get_tree().paused,
		"bridge answers while the tree is paused"
	)


func _test_malformed_json_gets_an_error() -> void:
	var response := await _request("this is not json")
	_check(
		response.has("ok") and not response["ok"]
			and String(response.get("error", "")).contains("JSON"),
		"malformed request gets a JSON error, connection survives"
	)
	var after := await _request('{"id": 12, "cmd": "state.app"}')
	_check(after.get("ok", false), "connection still works after the bad line")


func _test_screenshot_refuses_headless() -> void:
	var response := await _request('{"id": 13, "cmd": "screenshot"}')
	_check(
		response.has("ok") and not response["ok"]
			and String(response.get("error", "")).contains("dev-run"),
		"screenshot refuses headless and names the fix"
	)
