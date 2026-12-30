extends SceneTree

## Headless test runner for the pure gameplay layer.
##
## Run with:
##   godot --headless --path <project> --script res://tests/logic_tests.gd
##
## Exits 0 when every check passes, 1 otherwise.

var _passed := 0
var _failed := 0


func _initialize() -> void:
	print("=== blockblockgo — logic tests ===")
	_test_tetrominoes()
	_test_wall_kicks()
	_test_board()
	_test_line_clears()
	_test_nes_scoring()
	_test_champions_scoring()
	_test_milestones()
	_test_score_validation()
	_test_ruleset()
	_test_versions()
	_test_update_feed()
	_test_branding_modes_and_migration()
	_test_powerups()
	_test_match_rules()
	_test_tournament_brackets()
	_test_bout_winner()
	_test_party_manager()
	_test_party_tournament()
	_test_net_play_contract()
	_test_net_play_tournament()
	_test_leaderboard_names()
	print("=== %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("  ok    ", label)
	else:
		_failed += 1
		push_error("FAILED: " + label)
		print("  FAIL  ", label)


# ------------------------------------------------------------- tetrominoes

func _test_tetrominoes() -> void:
	print("\n[tetrominoes]")
	_check(Tetromino.TYPES.size() == 7, "seven piece types")
	for type in Tetromino.TYPES:
		var counts: Array[int] = []
		for rot in range(4):
			counts.append(Tetromino.blocks(type, rot).size())
		var all_four := true
		for c in counts:
			if c != 4:
				all_four = false
		_check(all_four, "%s has four blocks in all rotations" % type)
		# Rotation must stay inside a 4x4 box.
		var inside := true
		for rot in range(4):
			for b in Tetromino.blocks(type, rot):
				if b.x < 0 or b.x > 3 or b.y < 0 or b.y > 3:
					inside = false
		_check(inside, "%s rotations fit a 4x4 box" % type)
	_check(Tetromino.blocks("I", 0).size() == 4, "I spawn state has four blocks")
	_check(Tetromino.blocks("T", 1) == Tetromino.blocks("T", 5),
		"cached blocks wrap rotations the same way")
	_check(Tetromino.nes_blocks(3) == Tetromino.nes_blocks(3 + Tetromino.NES_ORIENTATIONS.size()),
		"cached NES blocks follow the orientation cycle")
	_check(Tetromino.spawn_position("O") == Vector2i(4, -1), "O spawn column centred")


func _test_wall_kicks() -> void:
	print("\n[wall kicks]")
	_check(Tetromino.kicks("O", 0, 1) == [Vector2i.ZERO], "O never kicks")
	_check(Tetromino.kicks("I", 0, 1).size() == 5, "I has five SRS candidates")
	_check(Tetromino.kicks("T", 0, 1).size() == 5, "T has five SRS candidates")
	_check(Tetromino.kicks("T", 0, 0)[0] == Vector2i.ZERO, "first candidate is always no offset")


# -------------------------------------------------------------------- board

func _test_board() -> void:
	print("\n[board]")
	var b := Board.new(10, 20)
	_check(b.cells.size() == 20, "board has 20 rows")
	_check(b.cells[0].size() == 10, "rows are 10 wide")
	_check(b.is_free(0, 0), "empty cell is free")
	_check(not b.is_free(-1, 0), "left wall blocks")
	_check(not b.is_free(10, 0), "right wall blocks")
	_check(not b.is_free(0, 20), "floor blocks")
	_check(b.is_free(0, -1), "above the field is free")

	# O piece falls to the floor.
	var blocks := Tetromino.blocks("O", 0)
	var pos := Tetromino.spawn_position("O")
	_check(b.can_place(blocks, pos), "O fits at spawn")
	var distance := b.drop_distance(blocks, pos)
	_check(distance == 19, "O falls 19 rows (spawn y=-1 -> y=18), got %d" % distance)

	b.place(blocks, Vector2i(pos.x, pos.y + distance), Tetromino.color_index("O"))
	_check(b.cells[19][4] == Tetromino.color_index("O"), "O occupies bottom row")
	_check(not b.can_place(blocks, Vector2i(pos.x, pos.y + distance + 1)), "cannot fall through floor")

	var sig0 := b.cell_signature()
	_check(sig0 == b.cell_signature(), "cell signature is stable for an unchanged board")
	b.cells[3][7] = 4
	var sig1 := b.cell_signature()
	_check(sig1 != sig0 and sig1 == b.cell_signature(), "cell signature changes when a cell changes")
	b.cells[3][7] = -1
	_check(b.cell_signature() == sig0, "cell signature returns after undoing the change")


func _test_line_clears() -> void:
	print("\n[line clears]")
	var b := Board.new(10, 20)
	for x in range(10):
		b.cells[19][x] = 0
	b.cells[18][0] = 1
	_check(b.full_rows() == [19], "one full row detected")
	b.clear_rows(b.full_rows())
	_check(b.full_rows().is_empty(), "row cleared")
	_check(b.cells[19][0] == 1, "partial row shifted down")
	_check(b.cells[0][5] == -1, "blank row inserted at top")
	_check(b.cells.size() == 20, "row count preserved")

	# Four-row clear.
	var b2 := Board.new(10, 20)
	for y in range(16, 20):
		for x in range(10):
			b2.cells[y][x] = 2
	_check(b2.full_rows().size() == 4, "four full rows detected")
	b2.clear_rows(b2.full_rows())
	_check(b2.full_rows().is_empty(), "four rows cleared")
	_check(b2.stack_height() == 0, "board empty after clearing all rows")


# ------------------------------------------------------------------ scoring

func _test_nes_scoring() -> void:
	print("\n[nes scoring]")
	_check(Scoring.nes_clear(1, 0) == 40, "single at level 0 = 40")
	_check(Scoring.nes_clear(2, 0) == 100, "double at level 0 = 100")
	_check(Scoring.nes_clear(3, 0) == 300, "triple at level 0 = 300")
	_check(Scoring.nes_clear(4, 0) == 1200, "tetris at level 0 = 1200")
	_check(Scoring.nes_clear(4, 9) == 12000, "tetris at level 9 = 12000")
	_check(Scoring.nes_clear(0, 5) == 0, "no lines = no points")
	_check(Scoring.nes_soft_drop_points(10, 0) == 5, "soft drop 1 pt / 2 rows below level 10")
	_check(Scoring.nes_soft_drop_points(10, 10) == 10, "soft drop 1 pt / row from level 10")
	_check(Scoring.NES_MAX_SCORE == 999999, "NES cap is 999,999")


func _test_champions_scoring() -> void:
	print("\n[champions scoring]")
	_check(Scoring.champions_clear(1, false, false, false, -1, 1) == 100, "single = 100 × level")
	_check(Scoring.champions_clear(2, false, false, false, -1, 1) == 300, "double = 300 × level")
	_check(Scoring.champions_clear(3, false, false, false, -1, 1) == 500, "triple = 500 × level")
	_check(Scoring.champions_clear(4, false, false, false, -1, 1) == 800, "tetris = 800 × level")
	_check(Scoring.champions_clear(4, false, false, false, -1, 10) == 8000, "tetris scales with level")
	_check(Scoring.champions_clear(4, false, false, true, -1, 1) == 1200, "back-to-back tetris ×1.5")
	_check(Scoring.champions_clear(2, true, false, false, -1, 1) == 1200, "T-spin double = 1200")
	_check(Scoring.champions_clear(1, true, true, false, -1, 1) == 200, "T-spin mini single = 200")
	_check(Scoring.champions_clear(4, false, false, false, 1, 1) == 850, "single combo adds 50 × combo × level")


# --------------------------------------------------------------- milestones

func _test_milestones() -> void:
	print("\n[milestones]")
	var achieved := {}
	var first := Milestones.check("champions", {"lines": 0, "score": 0, "level": 1, "tetrises": 0, "tspins": 0, "combo": 0}, achieved)
	_check(first.is_empty(), "no milestones at zero progress")

	var triggered := Milestones.check("champions", {
		"level": 30, "score": 100000, "lines": 100, "tetrises": 1, "tspins": 0, "combo": 0
	}, achieved)
	var ids: Array[String] = []
	for entry in triggered:
		ids.append(str(entry["id"]))
	_check(ids.has("champ_first_tetris"), "first tetris milestone fires")
	_check(ids.has("champ_level_30"), "level 30 milestone fires")
	_check(ids.has("champ_lines_100"), "100 lines milestone fires")
	_check(not ids.has("champ_level_100"), "unreached milestone stays locked")

	var again := Milestones.check("champions", {
		"level": 30, "score": 100000, "lines": 100, "tetrises": 1, "tspins": 0, "combo": 0
	}, achieved)
	_check(again.is_empty(), "achieved milestones never fire twice")

	var classic := Milestones.check("classic", {"score": 0, "level": 29, "lines": 0, "tetrises": 0, "tspins": 0, "combo": 0}, {})
	var has_top_speed := false
	for entry in classic:
		if str(entry["id"]) == "orig_level_29":
			has_top_speed = true
	_check(has_top_speed, "top-speed milestone exists")
	_check(Milestones.by_id("orig_level_29").has("fact"), "milestones carry historical facts")
	_check(Milestones.for_mode("champions").size() > 0, "champions milestone list is populated")
	_check(Milestones.for_mode("classic").size() > 0, "classic milestone list is populated")


# ------------------------------------------------------- save validation

func _test_score_validation() -> void:
	print("\n[score validation]")
	var manager = load("res://scripts/autoload/save_manager.gd").new()
	_check(manager.validate_entry({
		"score": 250000, "level": 30, "lines": 300, "duration": 900
	}), "plausible run accepted")
	_check(not manager.validate_entry({
		"score": -5, "level": 1, "lines": 1, "duration": 10
	}), "negative score rejected")
	_check(not manager.validate_entry({
		"score": 5000, "level": 9999, "lines": 5, "duration": 10
	}), "impossible level rejected")
	_check(not manager.validate_entry({
		"score": 5000, "level": 5, "lines": 999999, "duration": 1
	}), "impossible line rate rejected")
	_check(not manager.validate_entry({
		"score": 99999999999999, "level": 1, "lines": 1, "duration": 10
	}), "out-of-range score rejected")
	manager.free()


func _test_versions() -> void:
	print("\n[update versions]")
	_check(VersionUtil.is_newer("1.2.0", "1.1.0"), "minor version is newer")
	_check(VersionUtil.is_newer("v1.1.1", "1.1.0"), "leading v is ignored")
	_check(not VersionUtil.is_newer("1.1.0", "1.1"), "1.1.0 equals 1.1")
	_check(not VersionUtil.is_newer("1.0.9", "1.1.0"), "older version is not newer")
	_check(not VersionUtil.is_newer("1.1.0-beta.1", "1.1.0"), "pre-release is not offered over the release")
	_check(VersionUtil.compare("2.0", "1.99.99") > 0, "major version dominates")
	_check(VersionUtil.compare("1.1.0", "1.1.0") == 0, "identical versions compare equal")

	var digest := "sha256:" + "a".repeat(64)
	_check(VersionUtil.digest_matches(digest, "a".repeat(64)), "checksum matching accepts a good digest")
	_check(VersionUtil.digest_matches(digest.to_upper(), "a".repeat(64)), "checksum matching is case-insensitive")
	_check(not VersionUtil.digest_matches(digest, "b".repeat(64)), "checksum matching rejects a bad digest")
	_check(not VersionUtil.digest_matches("", "a".repeat(64)), "missing digest never verifies")

	var assets := [
		{"name": "blockblockgo-1.2.0-windows.zip", "browser_download_url": "https://example.test/w.zip"},
		{"name": "blockblockgo-1.2.0.apk", "browser_download_url": "https://example.test/a.apk"},
		{"name": "SHA256SUMS.txt", "browser_download_url": "https://example.test/sums"},
	]
	_check(str(VersionUtil.pick_asset(assets, false).get("name", "")).ends_with(".zip"), "desktop picks the zip")
	_check(str(VersionUtil.pick_asset(assets, true).get("name", "")).ends_with(".apk"), "android picks the apk")
	_check(VersionUtil.pick_asset([], false).is_empty(), "no assets yields an empty pick")


func _test_update_feed() -> void:
	print("\n[update feed fallback]")
	_check(UpdateFeed.atom_url("o", "r") == "https://github.com/o/r/releases.atom", "atom feed URL points at github.com")
	_check(UpdateFeed.expanded_assets_url("o", "r", "v1.2.3").ends_with("/releases/expanded_assets/v1.2.3"), "expanded assets URL includes the tag")
	_check(UpdateFeed.tag_url("o", "r", "v1.2.3").ends_with("/releases/tag/v1.2.3"), "tag page URL includes the tag")

	var atom := "<feed><entry><id>tag:github.com,2008:Repository/1/v1.4.1</id>"
	atom += "<link rel=\"alternate\" type=\"text/html\" href=\"https://github.com/o/r/releases/tag/v1.4.1\"/>"
	atom += "<title>blockblockgo v1.4.1</title>"
	atom += "<content type=\"html\">&lt;h1&gt;blockblockgo v1.4.1&lt;/h1&gt;"
	atom += "&lt;p&gt;Hotfix &amp; polish&lt;/p&gt;&lt;ul&gt;"
	atom += "&lt;li&gt;&lt;strong&gt;Fixed&lt;/strong&gt; the bug&lt;br&gt;and kept it fixed&lt;/li&gt;"
	atom += "&lt;li&gt;Second item&#39;s note&lt;/li&gt;&lt;/ul&gt;</content></entry>"
	atom += "<entry><id>tag:github.com,2008:Repository/1/v1.4.0</id></entry></feed>"
	var latest := UpdateFeed.parse_atom(atom)
	_check(str(latest.get("tag", "")) == "v1.4.1", "atom parser reads the newest release tag")
	_check(str(latest.get("version", "")) == "1.4.1", "atom parser strips the leading v from the version")
	_check(str(latest.get("url", "")) == "https://github.com/o/r/releases/tag/v1.4.1", "atom parser reads the release page link")
	var notes := str(latest.get("notes", ""))
	_check(notes.contains("Hotfix & polish"), "atom notes decode HTML entities")
	_check(notes.contains("- Fixed the bug"), "atom notes turn list items into plain lines")
	_check(notes.contains("Second item's note"), "atom notes decode apostrophe entities")
	_check(not notes.contains("<") and not notes.contains("&lt;"), "atom notes contain no HTML markup")

	var id_only := "<entry><id>tag:github.com,2008:Repository/1/v2.0</id><content type=\"html\">&lt;p&gt;Notes&lt;/p&gt;</content></entry>"
	var from_id := UpdateFeed.parse_atom(id_only)
	_check(str(from_id.get("tag", "")) == "v2.0", "atom parser falls back to the entry id for the tag")
	_check(str(from_id.get("version", "")) == "2.0", "atom parser derives the version from the entry id")
	_check(str(from_id.get("notes", "")) == "Notes", "atom parser keeps plain release notes from the entry")
	_check(UpdateFeed.parse_atom("").is_empty() and UpdateFeed.parse_atom("<feed></feed>").is_empty(), "atom parser rejects feeds without entries")

	_check(UpdateFeed.html_to_text("<p>One</p><p>Two<br>Three</p><ul><li>A</li><li>B</li></ul>") == "One\nTwo\nThree\n- A\n- B", "HTML notes become readable plain text")

	var expanded := "<ul>"
	expanded += "<li class=\"Box-row\"><a href=\"/o/r/releases/download/v1.4.1/blockblockgo-1.4.1-android.apk\">apk</a>"
	expanded += "<span>sha256:d03816bad2c085d6e6d29150aad577b3cc4398ef0e5d013814a9dc2d9d42801e</span></li>"
	expanded += "<li class=\"Box-row\"><a href=\"/o/r/releases/download/v1.4.1/blockblockgo-1.4.1-windows.zip\">zip</a>"
	expanded += "<span>sha256:3fc8c4c757cb73285577c907ff68c36a671e362786289ed69c654688820a860c</span></li>"
	expanded += "<li class=\"Box-row\"><a href=\"/o/r/archive/refs/tags/v1.4.1.zip\">source</a></li></ul>"
	var fallback_assets := UpdateFeed.parse_expanded_assets(expanded)
	_check(fallback_assets.size() == 2, "asset page parser keeps only downloadable release assets")
	var zip_pick := VersionUtil.pick_asset(fallback_assets, false)
	_check(str(zip_pick.get("name", "")) == "blockblockgo-1.4.1-windows.zip", "parsed asset list offers the Windows zip")
	_check(str(zip_pick.get("browser_download_url", "")) == "https://github.com/o/r/releases/download/v1.4.1/blockblockgo-1.4.1-windows.zip", "parsed asset URL points at the release download")
	_check(VersionUtil.digest_matches(str(zip_pick.get("digest", "")), "3fc8c4c757cb73285577c907ff68c36a671e362786289ed69c654688820a860c"), "parsed asset digest matches the published SHA-256")
	var apk_pick := VersionUtil.pick_asset(fallback_assets, true)
	_check(str(apk_pick.get("name", "")) == "blockblockgo-1.4.1-android.apk", "parsed asset list offers the Android APK")
	_check(UpdateFeed.parse_expanded_assets("").is_empty(), "asset page parser accepts an empty page")

	var single := UpdateFeed.parse_proxy("127.0.0.1:7890")
	_check(str(single.get("host", "")) == "127.0.0.1" and int(single.get("port", 0)) == 7890, "proxy parser reads host:port")
	var with_scheme := UpdateFeed.parse_proxy("http://proxy.local:8080/")
	_check(str(with_scheme.get("host", "")) == "proxy.local" and int(with_scheme.get("port", 0)) == 8080, "proxy parser strips the URL scheme and trailing slash")
	var per_scheme := UpdateFeed.parse_proxy("http=a.local:1;https=b.local:2")
	_check(str(per_scheme.get("host", "")) == "b.local" and int(per_scheme.get("port", 0)) == 2, "proxy parser picks the HTTPS entry from a per-scheme list")
	var http_only := UpdateFeed.parse_proxy("http=a.local:1")
	_check(str(http_only.get("host", "")) == "a.local" and int(http_only.get("port", 0)) == 1, "proxy parser reuses the HTTP entry when HTTPS is not listed")
	var http_pick := UpdateFeed.parse_proxy("http=a.local:1;https=b.local:2", "http")
	_check(str(http_pick.get("host", "")) == "a.local" and int(http_pick.get("port", 0)) == 1, "proxy parser honours the requested scheme")
	var ipv6 := UpdateFeed.parse_proxy("[::1]:8888")
	_check(str(ipv6.get("host", "")) == "::1" and int(ipv6.get("port", 0)) == 8888, "proxy parser reads bracketed IPv6 hosts")
	var credentials := UpdateFeed.parse_proxy("user:pass@proxy.local:3128")
	_check(str(credentials.get("host", "")) == "proxy.local" and int(credentials.get("port", 0)) == 3128, "proxy parser drops proxy credentials")
	_check(UpdateFeed.parse_proxy("socks=127.0.0.1:1080").is_empty(), "SOCKS-only proxy values are ignored")
	_check(UpdateFeed.parse_proxy("").is_empty() and UpdateFeed.parse_proxy("proxy.local:abc").is_empty(), "proxy parser rejects empty and malformed values")
	_check(UpdateFeed.parse_proxy("proxy.local:70000").is_empty(), "proxy parser rejects out-of-range ports")

	var reg_text := "HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings\r\n"
	reg_text += "    ProxyEnable    REG_DWORD    0x1\r\n"
	reg_text += "    ProxyServer    REG_SZ    127.0.0.1:7890\r\n"
	reg_text += "    ProxyOverride    REG_SZ    <local>\r\n"
	var reg_proxy := UpdateFeed.parse_windows_proxy_output(reg_text)
	_check(str(reg_proxy.get("host", "")) == "127.0.0.1" and int(reg_proxy.get("port", 0)) == 7890, "Windows registry proxy output is parsed")
	var reg_off := "    ProxyEnable    REG_DWORD    0x0\r\n    ProxyServer    REG_SZ    127.0.0.1:7890\r\n"
	_check(UpdateFeed.parse_windows_proxy_output(reg_off).is_empty(), "disabled Windows proxy is ignored")
	var reg_scheme := "    ProxyEnable    REG_DWORD    0x1\r\n    ProxyServer    REG_SZ    http=a.local:80;https=b.local:8443\r\n"
	var reg_scheme_proxy := UpdateFeed.parse_windows_proxy_output(reg_scheme)
	_check(str(reg_scheme_proxy.get("host", "")) == "b.local" and int(reg_scheme_proxy.get("port", 0)) == 8443, "per-scheme Windows proxy picks HTTPS")

	_check(UpdateFeed.transport_label(HTTPRequest.RESULT_TIMEOUT) == "timed out", "timeout result has a clear label")
	_check(UpdateFeed.transport_label(HTTPRequest.RESULT_CANT_RESOLVE) == "could not resolve host name", "DNS failure has a clear label")
	_check(UpdateFeed.transport_summary(HTTPRequest.RESULT_TIMEOUT).to_lower().contains("too long"), "timeout summary tells the player GitHub was slow")
	_check(UpdateFeed.transport_explanation(HTTPRequest.RESULT_TIMEOUT).to_lower().contains("firewall"), "timeout explanation lists proxy/firewall causes")
	_check(UpdateFeed.transport_summary(HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR).to_lower().contains("secure"), "TLS failure summary mentions the secure connection")
	_check(UpdateFeed.transport_explanation(HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR).to_lower().contains("date"), "TLS failure explanation mentions the clock")
	_check(UpdateFeed.transport_summary(HTTPRequest.RESULT_CANT_RESOLVE).to_lower().contains("dns"), "DNS failure summary mentions DNS")
	_check(UpdateFeed.transport_summary(HTTPRequest.RESULT_CANT_CONNECT).to_lower().contains("proxy"), "connection failure summary mentions proxy")
	var summaries_ok := true
	for code in [0, 2, 3, 4, 5, 6, 7, 8, 9, 12, 13, 99]:
		var message := UpdateFeed.transport_summary(code)
		if message.is_empty() or message.contains("HTTP 0") or not message.contains("GitHub"):
			summaries_ok = false
	_check(summaries_ok, "transport summaries never fall back to an HTTP 0 message")


func _test_ruleset() -> void:
	print("\n[ruleset]")
	_check(Ruleset.REFERENCE.to_lower().contains("classic"), "reference names the Classic rule set")
	_check(Ruleset.REFERENCE.to_lower().contains("original implementation"), "reference states it is an original implementation")
	_check(not Ruleset.REFERENCE.contains("Nintendo"), "reference does not claim a commercial release")
	_check(Ruleset.NOTES.size() >= 8, "ruleset documents its quirks")
	_check(Ruleset.HISTORY.size() > 0, "historical context is kept separate from the rules")


# ----------------------------------------------- branding / modes / migration

func _test_branding_modes_and_migration() -> void:
	print("\n[branding, modes and migration]")
	_check(Branding.NAME == "blockblockgo", "public name is blockblockgo")
	_check(Branding.FULL_NAME == "blockblockgo", "full name is blockblockgo")
	_check(not Branding.DISCLAIMER.to_lower().contains("stratafall"), "disclaimer carries no old name")
	_check(Branding.VERSION == "1.4.4" and Branding.VERSION_TAG == "v1.4.4", "version is 1.4.4")
	_check(Branding.WEB_URL == "https://trexcorcoran-design.github.io/blockblock-go/",
		"web version URL points at the GitHub Pages site")
	_check(Branding.MODES == ["champions", "classic", "impossible"],
		"three solo playable modes in menu order (Power-Up is multiplayer-only)")
	_check(not Branding.MODES.has("powerup"), "Power-Up is not a solo mode")
	_check(Branding.mode_name("impossible") == "Impossible Edition", "impossible mode has a display name")
	_check(Branding.mode_short("impossible") == "IMPOSSIBLE", "impossible mode has a short label")
	_check(Branding.mode_name("powerup") == "Power-Up", "power-up keeps its multiplayer display name")
	_check(Branding.mode_short("powerup") == "POWER-UP", "power-up keeps its short label")
	_check(Branding.mode_color("powerup") != Branding.mode_color("unknown"),
		"power-up keeps its multiplayer accent colour")
	for mode in Branding.MODES:
		_check(Branding.win_lines(mode) > 0, "solo win goal defined for %s" % mode)
		_check(Branding.mode_color(mode) != Branding.mode_color("unknown"),
			"%s has its own accent colour" % mode)
	_check(Branding.win_lines("impossible") < Branding.win_lines("champions"),
		"impossible goal is shorter but harder")
	_check(Branding.win_lines("powerup") == 0, "power-up has no solo win goal")
	_check(Branding.win_lines("unknown") == 0, "unknown mode has no win goal")

	# Impossible rules: fast gravity, tight lock delay, few resets, rising rows.
	var gs = load("res://scripts/game/game_screen.gd")
	_check(gs.IMPOSSIBLE_LOCK_DELAY < gs.LOCK_DELAY, "impossible lock delay is shorter")
	_check(gs.IMPOSSIBLE_MAX_LOCK_RESETS < gs.MAX_LOCK_RESETS, "impossible allows fewer lock resets")
	_check(gs.IMPOSSIBLE_GRAVITY_START < 0.2, "impossible gravity starts fast")
	_check(gs.IMPOSSIBLE_GRAVITY_FLOOR >= 0.016, "impossible gravity stays frame-safe")
	_check(gs.IMPOSSIBLE_GARBAGE_INTERVAL > 0.0, "impossible garbage rises on a timer")
	_check(gs.IMPOSSIBLE_GARBAGE_FIRST > 0.0, "first garbage row gives a short grace period")

	# Legacy save path is kept so upgrading players retain their data.
	var manager = load("res://scripts/autoload/save_manager.gd").new()
	_check(manager.SAVE_PATH == "user://tetris_champions_save.json", "save path stays legacy-compatible")
	manager.data = manager._default_data()
	var default_tracks: Dictionary = manager.data["settings"]["music_tracks"]
	_check(default_tracks.size() == 4 and int(default_tracks.get("menu", -1)) == 0
		and int(default_tracks.get("champions", -1)) == 0 and int(default_tracks.get("classic", -1)) == 0
		and int(default_tracks.get("impossible", -1)) == 0,
		"new saves default every place to its first music track")
	_check(not manager.data["settings"].has("music_style"), "the old single music style setting is gone")
	_check(str(manager.data["settings"].get("output_device", "")) == "Default",
		"new saves follow the system default audio output")
	_check(str(manager.data["settings"].get("touch_controls", "")) == "auto",
		"new saves default on-screen controls to auto-detect")
	_check(Device.normalized_pref("auto") == "auto" and Device.normalized_pref("touch") == "touch"
		and Device.normalized_pref("keyboard") == "keyboard",
		"known on-screen control preferences are kept")
	_check(Device.normalized_pref("sometimes") == "auto" and Device.normalized_pref(42) == "auto"
		and Device.normalized_pref(null) == "auto",
		"unknown on-screen control values fall back to auto-detect")
	_check(manager.data["stats"]["best_score"].has("impossible"), "default stats include impossible")
	_check(not manager.data["stats"]["best_score"].has("powerup")
		and not manager.data["stats"]["best_level"].has("powerup")
		and not manager.data["stats"]["best_lines"].has("powerup"),
		"default stats have no solo power-up bucket")
	_check(manager.data["legacy"] is Dictionary and (manager.data["legacy"] as Dictionary).is_empty(),
		"new saves start with an empty legacy archive")
	_check(manager.archived_powerup().is_empty(), "nothing is archived on a new save")

	# Simulate a pre-rename save and migrate it in place.
	var old: Dictionary = manager._default_data()
	old["stats"]["best_score"] = {"original": 500}
	old["stats"]["best_level"] = {"original": 3}
	old["stats"]["best_lines"] = {"original": 24}
	old["leaderboard"] = [{
		"mode": "original", "name": "OLD", "score": 500, "level": 3, "lines": 24,
		"duration": 120, "sync_id": "abc123",
	}]
	old["player"].erase("names")
	old["settings"].erase("music_tracks")
	old["settings"]["music_style"] = "hyper"
	old["settings"].erase("output_device")
	old["settings"].erase("touch_controls")
	manager.data = old
	manager._migrate()
	_check(manager.data["stats"]["best_score"].get("classic", -1) == 500, "original score migrates to classic")
	_check(not manager.data["stats"]["best_score"].has("original"), "original bucket is removed")
	_check(manager.data["stats"]["best_level"].get("impossible", -1) == 0, "impossible buckets added on migration")
	_check(not manager.data["stats"]["best_score"].has("powerup")
		and not manager.data["stats"]["best_level"].has("powerup")
		and not manager.data["stats"]["best_lines"].has("powerup"),
		"power-up is never added as an active stats bucket")
	_check(str(manager.data["leaderboard"][0]["mode"]) == "classic", "original leaderboard entry migrates to classic")
	var migrated_tracks: Dictionary = manager.data["settings"]["music_tracks"]
	_check(migrated_tracks.size() == 4 and int(migrated_tracks.get("menu", -1)) == 0
		and int(migrated_tracks.get("champions", -1)) == 0 and int(migrated_tracks.get("classic", -1)) == 0
		and int(migrated_tracks.get("impossible", -1)) == 0,
		"old saves gain a default track choice for every place")
	_check(not manager.data["settings"].has("music_style"), "legacy music style is dropped on migration")
	_check(str(manager.data["settings"].get("output_device", "")) == "Default",
		"old saves gain the system default audio output")
	_check(str(manager.data["settings"].get("touch_controls", "")) == "auto",
		"old saves without an on-screen controls choice use auto-detect")
	_check(manager.data["player"].has("names"), "old saves gain the names list")
	old["settings"]["touch_controls"] = "keyboard"
	manager.data = old
	manager._migrate()
	_check(str(manager.data["settings"]["touch_controls"]) == "keyboard",
		"an explicit on-screen controls choice survives migration")
	old["settings"]["touch_controls"] = "sometimes"
	manager.data = old
	manager._migrate()
	_check(str(manager.data["settings"]["touch_controls"]) == "auto",
		"a broken on-screen controls value falls back to auto-detect")

	# Saved per-place choices survive, and broken values are made safe.
	old["settings"]["music_tracks"] = {"menu": 2, "champions": 9, "classic": -3, "impossible": "loud"}
	manager.data = old
	manager._migrate()
	var cleaned: Dictionary = manager.data["settings"]["music_tracks"]
	_check(int(cleaned["menu"]) == 2, "a valid track choice survives migration")
	_check(int(cleaned["champions"]) == 2, "an out-of-range track choice is clamped to the last option")
	_check(int(cleaned["classic"]) == 0, "a negative track choice is clamped to the first option")
	_check(int(cleaned["impossible"]) == 0, "a non-numeric track choice falls back to the default")

	# Output device choice: a real device name survives, junk falls back safely.
	old["settings"]["output_device"] = "  Speakers (Realtek(R) Audio)  "
	manager.data = old
	manager._migrate()
	_check(str(manager.data["settings"]["output_device"]) == "Speakers (Realtek(R) Audio)",
		"a saved output device survives migration")
	old["settings"]["output_device"] = 12345
	manager.data = old
	manager._migrate()
	_check(str(manager.data["settings"]["output_device"]) == "Default",
		"a non-text output device falls back to Default")
	old["settings"]["output_device"] = "   "
	manager.data = old
	manager._migrate()
	_check(str(manager.data["settings"]["output_device"]) == "Default",
		"a blank output device falls back to Default")

	# A save written by 1.2.6 (three modes) keeps its bests and gains no
	# power-up bucket (Power-Up is no longer a solo mode).
	var v126: Dictionary = manager._default_data()
	v126["stats"]["best_score"] = {"classic": 120, "champions": 900, "impossible": 300}
	v126["stats"]["best_level"] = {"classic": 2, "champions": 5, "impossible": 1}
	v126["stats"]["best_lines"] = {"classic": 8, "champions": 40, "impossible": 10}
	manager.data = v126
	manager._migrate()
	_check(int(manager.data["stats"]["best_score"]["champions"]) == 900
		and int(manager.data["stats"]["best_score"]["classic"]) == 120
		and int(manager.data["stats"]["best_score"]["impossible"]) == 300
		and not manager.data["stats"]["best_score"].has("powerup"),
		"1.2.6 bests survive and no power-up bucket appears")
	_check(manager.archived_powerup().is_empty(), "a 1.2.6 save has no solo power-up history to archive")
	_check(int(manager.data["settings"]["music_tracks"].size()) == 4,
		"music keeps the four places without a new track slot")
	manager.free()

	# A 1.3.0 save with solo Power-Up history: the old records are archived and
	# removed from the active boards, so the 1.4.0 leaderboards show three modes.
	var upgrader = load("res://scripts/autoload/save_manager.gd").new()
	var v130: Dictionary = upgrader._default_data()
	v130["stats"]["best_score"]["powerup"] = 4200
	v130["stats"]["best_level"]["powerup"] = 6
	v130["stats"]["best_lines"]["powerup"] = 73
	v130["stats"]["best_score"]["champions"] = 9100
	v130["leaderboard"] = [
		{"mode": "powerup", "name": "POWER", "score": 4200, "level": 6, "lines": 73, "duration": 300, "sync_id": "p1"},
		{"mode": "classic", "name": "CLS", "score": 1500, "level": 4, "lines": 30, "duration": 90, "sync_id": "p2"},
		{"mode": "powerup", "name": "POWER2", "score": 900, "level": 3, "lines": 24, "duration": 60, "sync_id": "p3"},
	]
	upgrader.data = v130
	upgrader._migrate()
	_check(not upgrader.data["stats"]["best_score"].has("powerup")
		and not upgrader.data["stats"]["best_level"].has("powerup")
		and not upgrader.data["stats"]["best_lines"].has("powerup"),
		"1.3.0 power-up bests leave the active stats buckets")
	_check(int(upgrader.data["stats"]["best_score"]["champions"]) == 9100,
		"other bests survive the power-up archive migration")
	_check(upgrader.data["leaderboard"].size() == 1
		and str(upgrader.data["leaderboard"][0]["name"]) == "CLS",
		"solo power-up entries leave the active leaderboard")
	_check(upgrader.leaderboard_for("powerup").is_empty(), "the power-up board is empty after migration")
	var archived: Dictionary = upgrader.archived_powerup()
	_check(str(archived.get("archived_in", "")) == "1.4.0", "archive records the version that retired solo Power-Up")
	_check((archived.get("leaderboard", []) as Array).size() == 2, "both power-up entries are kept in the archive")
	_check(int(archived.get("best_score", 0)) == 4200 and int(archived.get("best_level", 0)) == 6
		and int(archived.get("best_lines", 0)) == 73, "power-up bests are kept in the archive")
	# Archiving is idempotent: migrating again changes nothing.
	upgrader._migrate()
	var again: Dictionary = upgrader.archived_powerup()
	_check((again.get("leaderboard", []) as Array).size() == 2
		and int(again.get("best_score", 0)) == 4200 and int(again.get("best_lines", 0)) == 73
		and upgrader.data["leaderboard"].size() == 1,
		"running the archive migration again is a no-op")
	# A previously archived record is never replaced by a lower one.
	var seeded: Dictionary = upgrader._default_data()
	seeded["legacy"] = {"powerup": {"archived_in": "1.3.9", "leaderboard": [],
		"best_score": 99999, "best_level": 12, "best_lines": 250}}
	seeded["stats"]["best_score"]["powerup"] = 500
	seeded["leaderboard"] = [{"mode": "powerup", "name": "LOW", "score": 500, "level": 2, "lines": 5,
		"duration": 30, "sync_id": "low"}]
	upgrader.data = seeded
	upgrader._migrate()
	var merged: Dictionary = upgrader.archived_powerup()
	_check(int(merged.get("best_score", 0)) == 99999 and int(merged.get("best_level", 0)) == 12
		and int(merged.get("best_lines", 0)) == 250,
		"an existing archive keeps the higher bests")
	_check((merged.get("leaderboard", []) as Array).size() == 1
		and str((merged.get("leaderboard", []) as Array)[0].get("name", "")) == "LOW",
		"new power-up entries are appended to the existing archive")
	var copy: Dictionary = upgrader.archived_powerup()
	(copy["leaderboard"] as Array).clear()
	_check((upgrader.archived_powerup().get("leaderboard", []) as Array).size() == 1,
		"archived_powerup returns a copy the caller cannot corrupt")
	upgrader.free()


# ------------------------------------------------------- leaderboard names

func _test_leaderboard_names() -> void:
	print("\n[leaderboard names]")
	var manager = load("res://scripts/autoload/save_manager.gd").new()
	manager.data = manager._default_data()
	_check(manager.MAX_NAMES == 8, "leaderboard keeps at most 8 names")
	var evicted := ""
	for i in range(10):
		evicted = manager.remember_name("NAME %d" % (i + 1))
	_check(manager.known_names().size() == 8, "name roster is capped at 8")
	_check(manager.known_names()[0] == "NAME 10", "newest name is first")
	_check(manager.known_names().has("NAME 3") and not manager.known_names().has("NAME 1"),
		"oldest names are replaced first")
	_check(evicted == "NAME 2", "remember_name reports the replaced oldest name")
	var evicted_again: String = manager.remember_name("NAME 5")
	_check(evicted_again == "" and manager.known_names().size() == 8
		and manager.known_names()[0] == "NAME 5",
		"reusing a saved name moves it to the front without dropping another name")
	_check(manager.known_names().size() <= manager.MAX_NAMES,
		"known_names never offers more than 8 names")
	# Old saves could store more than 8 names; migration keeps the newest 8.
	var old: Dictionary = manager._default_data()
	var many: Array = []
	for i in range(12):
		many.append("OLD %d" % (i + 1))
	old["player"]["names"] = many
	manager.data = old
	manager._migrate()
	var migrated: Array = manager.data["player"]["names"]
	_check(migrated.size() == 8 and str(migrated[0]) == "OLD 1" and str(migrated[7]) == "OLD 8",
		"migration keeps the newest 8 names from older saves")
	old["player"]["names"] = "not a list"
	manager.data = old
	manager._migrate()
	_check(manager.data["player"]["names"] is Array and manager.data["player"]["names"].is_empty(),
		"broken names data falls back to an empty list")
	manager.free()


# ---------------------------------------------------------------- power-ups

func _test_powerups() -> void:
	print("\n[power-ups]")
	_check(Powerups.ORDER == ["slow", "double", "laser", "shield"],
		"power-up rotation order is slow, surge, laser, shield")
	_check(Powerups.pick(0) != Powerups.pick(1) and Powerups.pick(1) != Powerups.pick(2)
		and Powerups.pick(2) != Powerups.pick(3) and Powerups.pick(3) != Powerups.pick(0),
		"consecutive line clears never give the same power-up")
	_check(Powerups.pick(0) == Powerups.pick(4), "rotation wraps after four clears")
	_check(Powerups.pick(-1) == "shield", "negative clear index wraps safely")
	for id in Powerups.ORDER:
		_check(Powerups.NAMES.has(id) and Powerups.RULES.has(id) and Powerups.COLORS.has(id),
			"%s has a name, colour and rules text" % id)
		_check(not Powerups.describe(id, 1).is_empty(), "%s has a tier-1 description" % id)

	# Tier grows with total cleared lines and multi-line clears.
	_check(Powerups.tier_for(1, 1) == 1, "tier 1 at the start of a run")
	_check(Powerups.tier_for(10, 1) == 2, "ten total lines raises the tier")
	_check(Powerups.tier_for(30, 1) == 4, "thirty total lines raises the tier to 4")
	_check(Powerups.tier_for(10, 4) == 3, "a four-line clear adds a tier bonus")
	_check(Powerups.tier_for(100000, 1) == Powerups.MAX_TIER, "tier is capped")
	# Same power-up gets stronger with tier.
	_check(Powerups.slow_factor(2) < Powerups.slow_factor(1), "higher-tier slow is stronger")
	_check(Powerups.slow_factor(99) >= 0.28, "slow factor has a floor")
	_check(Powerups.slow_duration(2) > Powerups.slow_duration(1), "higher-tier slow lasts longer")
	_check(Powerups.score_multiplier(1) == 2 and Powerups.score_multiplier(3) == 4,
		"score surge multiplier grows with tier")
	_check(Powerups.score_duration(2) > Powerups.score_duration(1), "higher-tier surge lasts longer")
	_check(Powerups.laser_rows(1) == 1 and Powerups.laser_rows(3) == 2
		and Powerups.laser_rows(9) == 5 and Powerups.laser_rows(99) == 5,
		"laser sweeps more rows with tier, capped at 5")
	_check(Powerups.shield_charges(1) == 1 and Powerups.shield_charges(4) == 2
		and Powerups.shield_charges(7) == 3 and Powerups.shield_charges(99) == Powerups.MAX_SHIELDS,
		"shield stores more charges with tier, capped at 3")
	_check(Powerups.shield_rows(1) == 4 and Powerups.shield_rows(4) == 5
		and Powerups.shield_rows(99) == 10, "shield rescue clears more rows with tier, capped at 10")
	_check(Powerups.describe("laser", 3).contains("2 rows"), "laser description reflects tier")


# ----------------------------------------------------------- multiplayer rules

func _test_match_rules() -> void:
	print("\n[multiplayer rules]")
	_check(MatchRules.GOAL == 40 and MatchRules.GOALS == [20, 25, 30, 35, 40, 50],
		"multiplayer races to 40 lines by default and offers 20–50 in steps")
	_check(MatchRules.clean_goal(20) == 20 and MatchRules.clean_goal(50) == 50
		and MatchRules.clean_goal(37) == 40 and MatchRules.clean_goal(0) == 40,
		"only the selectable line goals are accepted")
	_check(MatchRules.mode_rules("versus", 20).contains("First to 20 lines")
		and MatchRules.mode_rules("versus", 20).contains("top out and you lose")
		and MatchRules.mode_rules("versus", 37).contains("First to 40 lines"),
		"mode rules follow the chosen goal and top-out-loses rule")
	_check(MatchRules.tournament_rules("versus", 50).contains("races to 50 lines")
		and MatchRules.tournament_rules("versus", 50).contains("Top out and you lose")
		and MatchRules.tournament_rules("powerup", 25).contains("First to 25 lines")
		and MatchRules.tournament_rules("powerup", 25).contains("power-up"),
		"tournament rules follow the chosen goal and keep the mode rules")
	_check(MatchRules.MIN_PLAYERS == 2 and MatchRules.MAX_PLAYERS == 8, "2 to 8 players")
	_check(MatchRules.MODES == ["versus", "powerup"], "versus and power-up multiplayer modes")
	_check(MatchRules.clean_name("  Alice  ") == "Alice", "names are trimmed")
	_check(MatchRules.clean_name("") == "PLAYER", "empty names fall back")
	_check(MatchRules.clean_name("   ", "P2") == "P2", "custom fallback is used")
	_check(MatchRules.clean_name("a|b") == "a/b", "pipe cannot corrupt roster packets")
	_check(MatchRules.clean_name("x".repeat(50)).length() == MatchRules.MAX_NAME_LENGTH,
		"names are capped to the maximum length")
	_check(MatchRules.clean_name("line\nbreak") == "line break", "newlines are flattened")
	var r1 := MatchRules.rank_entries([
		{"id": 0, "name": "A", "lines": 40, "score": 1000, "elapsed": 120.0, "won": true},
		{"id": 1, "name": "B", "lines": 30, "score": 2000, "elapsed": 90.0, "won": false},
	])
	_check(int(r1[0]["id"]) == 0 and int(r1[0]["rank"]) == 1, "the winner ranks first")
	_check(int(r1[1]["rank"]) == 2, "the loser ranks second")
	_check(not r1[0].has("_order"), "internal sort key is removed")
	var r2 := MatchRules.rank_entries([
		{"id": 0, "name": "A", "lines": 20, "score": 500, "elapsed": 60.0},
		{"id": 1, "name": "B", "lines": 35, "score": 400, "elapsed": 80.0},
		{"id": 2, "name": "C", "lines": 35, "score": 900, "elapsed": 70.0},
	])
	_check(int(r2[0]["id"]) == 2 and int(r2[1]["id"]) == 1 and int(r2[2]["id"]) == 0,
		"more lines then higher score breaks ties")
	var r3 := MatchRules.rank_entries([
		{"id": 0, "name": "A", "lines": 40, "score": 100, "elapsed": 100.0, "won": true},
		{"id": 1, "name": "B", "lines": 40, "score": 200, "elapsed": 80.0, "won": true},
	])
	_check(int(r3[0]["id"]) == 1, "between two winners the faster run ranks first")
	var r4 := MatchRules.rank_entries([
		{"id": 0, "name": "A", "lines": 38, "score": 9000, "elapsed": 70.0, "won": false, "eliminated": true},
		{"id": 1, "name": "B", "lines": 22, "score": 1500, "elapsed": 55.0, "won": false, "eliminated": false},
		{"id": 2, "name": "C", "lines": 0, "score": 0, "elapsed": 0.0, "won": false, "pending": true},
		{"id": 3, "name": "D", "lines": 25, "score": 500, "elapsed": 31.0, "won": true},
	])
	_check(int(r4[0]["id"]) == 3, "a goal run ranks above unfinished and topped-out runs")
	_check(int(r4[1]["id"]) == 1 and int(r4[2]["id"]) == 0 and int(r4[3]["id"]) == 2,
		"a player still running ranks above a top-out, and unplayed turns sit last")
	_check(not r4[1].has("_group") and int(r4[2]["rank"]) == 3, "ranking keys are cleaned up")
	# No garbage concept exists anywhere in the shared rules: only the player
	# facing rules text mentions that line clears never send garbage.
	_check(not _strip_string_literals(_code_without_comments("res://scripts/core/match_rules.gd"))
		.to_lower().contains("garbage"), "match rules code has no garbage fields or functions")
	var rpc_garbage := false
	for line in _code_without_comments("res://scripts/game/game_screen.gd").to_lower().split("\n"):
		if line.contains("rpc") and line.contains("garbage"):
			rpc_garbage = true
	for line in _code_without_comments("res://scripts/autoload/net_play.gd").to_lower().split("\n"):
		if line.contains("rpc") and line.contains("garbage"):
			rpc_garbage = true
	_check(not rpc_garbage, "no network call ever mentions garbage")
	_check(MatchRules.mode_rules("versus").to_lower().contains("never send garbage"),
		"versus rules state line clears never send garbage")
	_check(MatchRules.mode_rules("powerup").contains("power-up"), "power-up rules describe power-ups")
	_check(MatchRules.mode_title("versus") == "VERSUS" and MatchRules.mode_title("powerup") == "POWER-UP",
		"mode titles are set")


# ---------------------------------------------------------- tournament bracket

## Round-by-round signature of a bracket, used to compare seeded draws.
func _bracket_signature(bracket: Dictionary) -> String:
	var out: Array[String] = []
	for raw_list in bracket.get("rounds", []):
		for raw_m in (raw_list as Array):
			var m: Dictionary = raw_m
			out.append("%d/%d/%d/%s" % [int(m.get("a", -1)), int(m.get("b", -1)),
				int(m.get("winner", -1)), str(bool(m.get("done", false)))])
		out.append("|")
	return ",".join(out)


## Plays out every undecided match of a bracket: the player in slot "a" wins
## (or slot "b" when `prefer_slot_a` is false), unless one slot is empty.
## Returns how many real (two-player) matches were decided.
func _play_out_bracket(bracket: Dictionary, prefer_slot_a: bool = true) -> int:
	var played := 0
	var guard := 0
	while not MatchRules.bracket_is_complete(bracket) and guard < 64:
		guard += 1
		var progressed := false
		var rounds: Array = bracket["rounds"]
		for r in range(rounds.size()):
			for mi in range((rounds[r] as Array).size()):
				var mt: Dictionary = (rounds[r] as Array)[mi]
				if bool(mt.get("done", false)):
					continue
				var a := int(mt.get("a", -1))
				var b := int(mt.get("b", -1))
				if a < 0 or b < 0:
					continue
				var winner := a if prefer_slot_a else b
				if MatchRules.bracket_record_winner(bracket, r, mi, winner):
					played += 1
					progressed = true
		if not progressed:
			break
	return played


func _test_tournament_brackets() -> void:
	print("\n[tournament brackets]")
	_check(MatchRules.tournament_rules("versus").to_lower().contains("single-elimination")
		and MatchRules.tournament_rules("versus").to_lower().contains("knockout"),
		"tournament rules describe the knockout format")
	_check(MatchRules.tournament_rules("versus").contains("2–8 players"), "tournament rules state the 2–8 player field")
	_check(MatchRules.tournament_rules("powerup").to_lower().contains("power-up"),
		"tournament rules carry the chosen multiplayer mode")
	_check(MatchRules.bracket_round_name(0, 3) == "QUARTERFINAL" and MatchRules.bracket_round_name(1, 3) == "SEMIFINAL"
		and MatchRules.bracket_round_name(2, 3) == "FINAL" and MatchRules.bracket_round_name(0, 4) == "ROUND 1"
		and MatchRules.bracket_round_name(1, 4) == "QUARTERFINAL",
		"round names follow the remaining rounds")

	# Two players: a single final.
	var b2 := MatchRules.build_bracket(2, 11)
	_check(int(b2["size"]) == 2 and (b2["rounds"] as Array).size() == 1
		and (b2["rounds"][0] as Array).size() == 1, "2 players play a single final")
	_check(MatchRules.bracket_rounds(2) == 1, "a 2-player bracket has one round")
	_check(not MatchRules.bracket_is_complete(b2) and MatchRules.bracket_champion(b2) == -1,
		"a fresh bracket has no champion")
	var f2: Dictionary = MatchRules.bracket_match(b2, 0, 0)
	_check(int(f2["a"]) >= 0 and int(f2["b"]) >= 0 and int(f2["a"]) != int(f2["b"])
		and not bool(f2["done"]), "the final pairs both players")
	_check(MatchRules.bracket_locate(b2, 0, int(f2["a"])) == {"match": 0, "slot": "a"}
		and MatchRules.bracket_locate(b2, 0, int(f2["b"])) == {"match": 0, "slot": "b"},
		"bracket_locate finds a player's match and slot")
	_check(MatchRules.bracket_locate(b2, 0, 7).is_empty() and MatchRules.bracket_locate(b2, 2, 0).is_empty(),
		"bracket_locate returns {} for absent players and rounds")
	_check(not MatchRules.bracket_record_winner(b2, 0, 0, 5), "a winner outside the match is rejected")
	_check(not MatchRules.bracket_record_winner(b2, 1, 0, 0) and not MatchRules.bracket_record_winner(b2, 0, 3, 0),
		"recording into a missing match or round is rejected")
	_check(MatchRules.bracket_record_winner(b2, 0, 0, int(f2["a"])), "recording the final winner succeeds")
	_check(MatchRules.bracket_is_complete(b2) and MatchRules.bracket_champion(b2) == int(f2["a"]),
		"the final winner is the champion")
	_check(MatchRules.bracket_exit_round(b2, int(f2["b"])) == 0
		and MatchRules.bracket_exit_round(b2, int(f2["a"])) == 0, "both finalists appear only in the final round")
	_check(not MatchRules.bracket_record_winner(b2, 0, 0, int(f2["b"])), "a decided match cannot be re-recorded")
	# A final abandoned by both players completes with no champion.
	var dead2 := MatchRules.build_bracket(2, 11)
	var dead2_ok: bool = MatchRules.bracket_record_winner(dead2, 0, 0, -1)
	_check(dead2_ok and MatchRules.bracket_is_complete(dead2) and MatchRules.bracket_champion(dead2) == -1,
		"a dead 2-player final completes with no champion")
	_check(MatchRules.bracket_lines(dead2, ["A", "B"])[0].contains("no result"),
		"a dead final shows 'no result' in the bracket")
	# A match closed while both players are still listed also shows no result.
	var dead_line_b := MatchRules.build_bracket(4, 9)
	MatchRules.bracket_record_winner(dead_line_b, 0, 0, -1)
	_check((MatchRules.bracket_lines(dead_line_b, ["A", "B", "C", "D"])[0] as String).contains("no result"),
		"a match closed with both slots filled shows 'no result'")

	# Same seed => same draw; different seeds shuffle it.
	var d1 := MatchRules.build_bracket(8, 4242)
	var d2 := MatchRules.build_bracket(8, 4242)
	_check(_bracket_signature(d1) == _bracket_signature(d2), "the same shuffle seed draws the same bracket")
	_check(_bracket_signature(MatchRules.build_bracket(8, 0)) == _bracket_signature(MatchRules.build_bracket(8, 1)),
		"seed 0 falls back to a fixed non-zero seed")
	var seen := {}
	for s in range(1, 24):
		seen[_bracket_signature(MatchRules.build_bracket(8, s))] = true
	_check(seen.size() > 1, "different seeds shuffle the draw")
	_check(MatchRules.build_bracket(1, 5)["player_count"] == 2
		and MatchRules.build_bracket(20, 5)["player_count"] == 8, "bracket player counts are clamped to 2–8")
	_check(MatchRules.build_bracket(20, 5)["size"] == 8, "an oversized request still makes an 8-slot bracket")

	var names8 := ["A", "B", "C", "D", "E", "F", "G", "H"]
	var b8 := MatchRules.build_bracket(8, 4242)
	_check(int(b8["size"]) == 8 and (b8["rounds"] as Array).size() == 3, "8 players fill a three-round bracket")
	_check((b8["rounds"][0] as Array).size() == 4 and (b8["rounds"][1] as Array).size() == 2
		and (b8["rounds"][2] as Array).size() == 1, "8-player bracket is 4 quarterfinals, 2 semifinals, 1 final")
	var r0_ok := true
	var r0_seen := {}
	for raw in (b8["rounds"][0] as Array):
		var m: Dictionary = raw
		if int(m["a"]) < 0 or int(m["b"]) < 0 or bool(m["done"]) or int(m["a"]) == int(m["b"]):
			r0_ok = false
		r0_seen[int(m["a"])] = true
		r0_seen[int(m["b"])] = true
	_check(r0_ok and r0_seen.size() == 8, "every player starts in exactly one live first-round match")
	var played8 := _play_out_bracket(b8, true)
	_check(played8 == 7, "an 8-player tournament plays seven bouts")
	_check(MatchRules.bracket_is_complete(b8) and MatchRules.bracket_champion(b8) >= 0,
		"playing out the bracket crowns a champion")
	var final8: Dictionary = MatchRules.bracket_match(b8, 2, 0)
	_check(MatchRules.bracket_champion(b8) == int(final8["winner"]), "the champion is the winner of the final")
	# Winners always sit in slot a in this simulation, so the champion is a
	# chain of slot-a winners: every round's slot a holds the previous a winner.
	var semi8a: Dictionary = MatchRules.bracket_match(b8, 1, 0)
	var semi8b: Dictionary = MatchRules.bracket_match(b8, 1, 1)
	_check(int(semi8a["a"]) >= 0 and int(semi8a["b"]) >= 0 and int(semi8b["a"]) >= 0
		and int(semi8b["b"]) >= 0, "quarterfinal winners fill both semifinals")
	_check(int(final8["a"]) == int(semi8a["winner"]) and int(final8["b"]) == int(semi8b["winner"]),
		"semifinal winners meet in the final (even match feeds slot a, odd feeds slot b)")

	# Odd counts: power-of-two bracket with first-round byes.
	for n in [3, 5, 6, 7]:
		var bn := MatchRules.build_bracket(n, 77)
		var expected_size := 4 if n <= 4 else 8
		_check(int(bn["size"]) == expected_size, "%d players expand to a %d-slot bracket" % [n, expected_size])
		var rounds_n: Array = bn["rounds"]
		_check(rounds_n.size() == MatchRules.bracket_rounds(n), "%d players take %d rounds" % [n, rounds_n.size()])
		var first: Array = rounds_n[0]
		var byes := 0
		var real := 0
		var seen_n := {}
		for raw in first:
			var mt: Dictionary = raw
			var a := int(mt["a"])
			var b := int(mt["b"])
			if a < 0:
				continue
			seen_n[a] = true
			if b < 0:
				byes += 1
				if not (bool(mt["done"]) and int(mt["winner"]) == a):
					byes = -999
			else:
				real += 1
				_check(b >= 0 and b < n and b != a and not bool(mt["done"]),
					"%d players: real first-round match waits to be played" % n)
				seen_n[b] = true
		_check(byes == expected_size - n, "%d players get %d first-round byes" % [n, expected_size - n])
		_check(real == (n - (expected_size - n)) / 2, "%d players: remaining field is paired into 1v1 matches" % n)
		_check(seen_n.size() == n, "%d players: every player appears exactly once in round 1" % n)
		var carried := true
		var next_round: Array = rounds_n[1]
		for m in range(first.size()):
			var mt: Dictionary = first[m]
			if not bool(mt.get("done", false)):
				continue
			var nm: Dictionary = next_round[m / 2]
			var slot := "a" if m % 2 == 0 else "b"
			if int(nm[slot]) != int(mt["winner"]):
				carried = false
		_check(carried, "%d players: byes carry into the next round's slots" % n)
		var played_n := _play_out_bracket(bn, true)
		_check(played_n == n - 1, "%d players: the tournament plays %d bouts" % [n, n - 1])
		_check(MatchRules.bracket_is_complete(bn) and MatchRules.bracket_champion(bn) >= 0
			and MatchRules.bracket_champion(bn) < n, "%d players: the bracket completes with a real champion" % n)
		var all_in := true
		for r in range(rounds_n.size()):
			if not MatchRules.bracket_round_complete(bn, r):
				all_in = false
		_check(all_in, "%d players: every round is marked complete" % n)
		_check(MatchRules.bracket_exit_round(bn, int(MatchRules.bracket_champion(bn)))
			== rounds_n.size() - 1, "%d players: the champion's exit round is the final" % n)
		# Playing the other side out gives a different champion on the same draw.
		var bn_b := MatchRules.build_bracket(n, 77)
		_play_out_bracket(bn_b, false)
		_check(MatchRules.bracket_champion(bn_b) >= 0 and _bracket_signature(bn_b) != _bracket_signature(bn),
			"%d players: slot-b winners follow the other half of the bracket" % n)

	# A match whose feeders both ended without a winner is closed as dead and
	# never mistaken for a bye before the previous round is decided.
	var dead4 := MatchRules.build_bracket(4, 21)
	_check(not bool(MatchRules.bracket_match(dead4, 1, 0)["done"]),
		"an untouched later round is not auto-decided")
	_check(MatchRules.bracket_record_winner(dead4, 0, 0, -1) and MatchRules.bracket_record_winner(dead4, 0, 1, -1),
		"matches can be closed with no winner when everyone left")
	_check(MatchRules.bracket_is_complete(dead4) and MatchRules.bracket_champion(dead4) == -1,
		"a dead final completes the bracket with no champion")
	_check(bool(MatchRules.bracket_match(dead4, 1, 0)["done"]) and int(MatchRules.bracket_match(dead4, 1, 0)["winner"]) == -1,
		"the final between two dead feeders is closed with winner -1")
	# Walkover: one feeder dead, the other alive => the live player advances.
	var wo4 := MatchRules.build_bracket(4, 21)
	_check(MatchRules.bracket_record_winner(wo4, 0, 0, int(MatchRules.bracket_match(wo4, 0, 0)["a"])),
		"first semifinal feeder is decided")
	var live_a := int(MatchRules.bracket_match(wo4, 0, 0)["a"])
	_check(MatchRules.bracket_record_winner(wo4, 0, 1, -1), "second semifinal feeder ends with no winner")
	var wfinal: Dictionary = MatchRules.bracket_match(wo4, 1, 0)
	_check(bool(wfinal["done"]) and int(wfinal["winner"]) == live_a and int(wfinal["a"]) == live_a
		and int(wfinal["b"]) == -1, "a walkover carries the remaining player into the next round")
	_check(MatchRules.bracket_champion(wo4) == live_a, "walkover chain crowns the remaining player")

	# Bracket text lines used by every overlay.
	var bl := MatchRules.bracket_lines(MatchRules.build_bracket(3, 5), ["Alice", "Bob", "Cara"])
	_check(bl.size() == 2 and bl[0].begins_with("SEMIFINAL: ") and bl[1].begins_with("FINAL: "),
		"bracket lines carry one labelled line per round")
	_check(bl[0].contains("— bye") and bl[0].contains(" vs "), "bracket lines mark byes and live matches")
	_check(bl[1].contains("awaiting opponent"), "a later-round empty slot awaits its feeder")
	var done_b := MatchRules.build_bracket(3, 5)
	var f3: Dictionary = MatchRules.bracket_match(done_b, 0, 1)
	MatchRules.bracket_record_winner(done_b, 0, 1, int(f3["a"]))
	var done_final: Dictionary = MatchRules.bracket_match(done_b, 1, 0)
	MatchRules.bracket_record_winner(done_b, 1, 0, int(done_final["a"]))
	var done_names := ["Odd", "Even", "Third"]
	var fin_a := int(done_final["a"])
	var fin_b := int(done_final["b"])
	var lines_done := MatchRules.bracket_lines(done_b, done_names)
	_check(lines_done[1].contains("%s def. %s" % [done_names[fin_a], done_names[fin_b]]),
		"decided matches read '<winner> def. <loser>'")
	_check(MatchRules.bracket_lines(MatchRules.build_bracket(4, 9), ["A", "B", "C", "D"])[0].contains("QUARTERFINAL")
		== false and MatchRules.bracket_lines(MatchRules.build_bracket(4, 9), ["A", "B", "C", "D"])[0].begins_with("SEMIFINAL: "),
		"a 4-player bracket starts at the semifinal")
	_check(MatchRules.bracket_lines(MatchRules.build_bracket(5, 9), ["A", "B", "C", "D", "E"])[0].begins_with("QUARTERFINAL: "),
		"a 5-player bracket starts at the quarterfinal")
	# A round whose feeders all vanished still renders a line.
	var dead_line: Array[String] = MatchRules.bracket_lines(dead4, ["A", "B", "C", "D"])
	_check(dead_line.size() == 2 and dead_line[1].begins_with("FINAL: "),
		"a dead final still renders its round line")


func _test_bout_winner() -> void:
	print("\n[1v1 bout rules]")
	var goal_fast := {"won": true, "lines": 40, "score": 500, "elapsed": 50.0}
	var goal_slow := {"won": true, "lines": 40, "score": 900, "elapsed": 70.0}
	var out_big := {"won": false, "lines": 38, "score": 9000, "elapsed": 60.0}
	var out_small := {"won": false, "lines": 10, "score": 1000, "elapsed": 60.0}
	_check(MatchRules.bout_winner(goal_slow, out_big) == 0, "reaching the goal beats topping out (first slot)")
	_check(MatchRules.bout_winner(out_big, goal_slow) == 1, "reaching the goal wins from either slot")
	_check(MatchRules.bout_winner(goal_fast, goal_slow) == 0, "two goal runs go to the faster time (first faster)")
	_check(MatchRules.bout_winner(goal_slow, goal_fast) == 1, "two goal runs go to the faster time (second faster)")
	# Topping out always loses: two topped-out runs have no winner, no matter
	# how many lines or points either player scored.
	_check(MatchRules.bout_winner(out_big, out_small) == -1,
		"two topped-out runs have no winner even with more lines")
	_check(MatchRules.bout_winner(out_small, out_big) == -1,
		"topping out in either slot never wins the bout")
	_check(MatchRules.bout_winner({"won": false, "lines": 20, "score": 300, "elapsed": 40.0},
		{"won": false, "lines": 20, "score": 500, "elapsed": 50.0}) == -1,
		"a higher score does not rescue a top-out")
	_check(MatchRules.bout_winner({"won": false, "lines": 5, "score": 100, "elapsed": 30.0},
		{"won": false, "lines": 5, "score": 100, "elapsed": 30.0}) == -1,
		"even an identical pair of top-outs has no winner")
	_check(MatchRules.bout_winner({"won": true, "lines": 40, "score": 100, "elapsed": 60.0},
		{"won": true, "lines": 40, "score": 800, "elapsed": 60.0}) == 0,
		"two goal runs at the same time go to the first-listed player")
	_check(MatchRules.bout_winner({}, goal_fast) == 1, "a missing first run loses to a finished one")
	_check(MatchRules.bout_winner(goal_fast, {}) == 0, "a missing second run loses to a finished one")
	_check(MatchRules.bout_winner({}, {}) == -1, "two empty runs have no winner")


# ------------------------------------------------------------ party manager

func _test_party_manager() -> void:
	print("\n[party manager]")
	var pm = load("res://scripts/autoload/party_manager.gd").new()
	pm.start_party("versus", 40, ["Alice", "Bob", "Cara"])
	_check(pm.active and pm.players.size() == 3, "three-player party starts active")
	_check(pm.mode == "versus" and pm.goal == 40, "party keeps its mode and goal")
	_check(pm.current_player() == "Alice", "first player starts")
	var s1: int = pm.seed_value
	pm.start_party("powerup", 40, ["Alice", "Bob"])
	_check(pm.mode == "powerup", "power-up party mode is accepted")
	pm.start_party("bogus", 0, ["A"])
	_check(pm.mode == "versus" and pm.goal == 40, "unknown mode/goal fall back safely")
	pm.start_party("versus", 20, ["A", "B"])
	_check(pm.goal == 20 and pm.mode == "versus", "a party accepts a selectable 20-line goal")
	pm.start_party("versus", 50, ["A", "B"])
	_check(pm.goal == 50, "a party accepts a selectable 50-line goal")
	pm.start_party("versus", 37, ["A", "B"])
	_check(pm.goal == 40, "a goal outside the selectable list falls back to 40")
	# All-play race where everyone tops out: no winner; topped-out turns still rank.
	pm.start_party("versus", 20, ["Ann", "Bob", "Cid"])
	pm.record_result({"lines": 15, "score": 900, "elapsed": 40.0, "won": false})
	pm.advance()
	pm.record_result({"lines": 18, "score": 500, "elapsed": 50.0, "won": false})
	pm.advance()
	pm.record_result({"lines": 9, "score": 1500, "elapsed": 25.0, "won": false})
	var all_out: Array = pm.standings()
	_check(all_out.size() == 3 and not bool(all_out[0].get("won", true))
		and bool(all_out[0].get("eliminated", false)),
		"a party where everyone tops out has no winner")
	_check(str(all_out[0]["name"]) == "Bob" and str(all_out[1]["name"]) == "Ann"
		and str(all_out[2]["name"]) == "Cid",
		"topped-out party turns still rank by lines, score and time")
	# A goal run beats a topped-out turn in the party standings.
	pm.start_party("versus", 20, ["Ann", "Bob"])
	pm.record_result({"lines": 20, "score": 1000, "elapsed": 60.0, "won": true})
	pm.advance()
	pm.record_result({"lines": 19, "score": 5000, "elapsed": 30.0, "won": false})
	var mixed: Array = pm.standings()
	_check(str(mixed[0]["name"]) == "Ann" and str(mixed[1]["name"]) == "Bob"
		and bool(mixed[0]["won"]) and bool(mixed[1]["eliminated"]),
		"a goal run ranks above a topped-out turn in the party standings")
	_check(pm.players.size() == 2, "a one-player party is padded to two players")
	pm.start_party("versus", 40, ["A", "B", "C", "D", "E", "F"])
	_check(pm.players.size() == 6, "a six-player party is kept whole")
	pm.start_party("powerup", 40, ["A", "B", "C", "D", "E", "F", "G", "H"])
	_check(pm.players.size() == 8 and pm.mode == "powerup" and not pm.tournament,
		"an eight-player power-up party starts in race format")
	_check(pm.results.size() == 8 and pm.players[7] == "H", "eight-player party tracks eight turns")
	_check(int(pm.standings()[7].get("rank", 0)) == 8 and bool(pm.standings()[0].get("pending", false)),
		"eight-player standings list all eight before anyone plays")
	pm.start_party("versus", 40, ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"])
	_check(pm.players.size() == 8, "a party is capped at eight players")
	_check(pm.standings().size() == 8 and not pm.tournament, "all-play race is unchanged for eight players")
	pm.start_party("versus", 40, ["", " ", "Cara"])
	_check(pm.players[0] == "PLAYER 1" and pm.players[1] == "PLAYER 2", "blank names get fallbacks")
	_check(pm.results.size() == 3 and pm.results[0] == null, "results start empty")
	pm.record_result({"lines": 40, "score": 1200, "elapsed": 60.0, "won": true})
	_check(pm.has_result(0) and not pm.has_result(1), "only the finished turn has a result")
	_check(str(pm.results[0]["name"]) == "PLAYER 1", "result is tagged with the player's name")
	pm.advance()
	_check(pm.current_player() == "PLAYER 2", "turn advances to the next player")
	pm.record_result({"lines": 17, "score": 300, "elapsed": 45.0, "won": false})
	_check(not pm.is_last_turn(), "second of three turns is not the last")
	pm.advance()
	_check(pm.is_last_turn() and pm.current_player() == "Cara", "third turn is the last")
	var pending: Array = pm.standings()
	_check(pending.size() == 3 and int(pending[0]["rank"]) == 1 and str(pending[0]["name"]) == "PLAYER 1",
		"standings rank a finished winner first before everyone has played")
	_check(bool(pending[2].get("pending", false)), "unplayed players are marked pending")
	pm.record_result({"lines": 40, "score": 900, "elapsed": 40.0, "won": true})
	var final_board: Array = pm.standings()
	_check(str(final_board[0]["name"]) == "Cara" and str(final_board[1]["name"]) == "PLAYER 1",
		"faster winner ranks above the slower winner")
	_check(str(final_board[2]["name"]) == "PLAYER 2", "lower line count ranks last")
	pm.reset_results()
	_check(pm.turn == 0 and pm.results.size() == 3 and pm.results[0] == null,
		"rematch resets results but keeps players")
	pm.clear()
	_check(not pm.active and pm.players.is_empty(), "clear ends the party")
	pm.free()
	_check(s1 != 0, "party seeds are non-zero")


# ------------------------------------------------------- party tournament

func _test_party_tournament() -> void:
	print("\n[Pass & Play tournament]")
	# A 2-player tournament is a single final played over two runs.
	var t = load("res://scripts/autoload/party_manager.gd").new()
	t.start_party("versus", 40, ["Alice", "Bob"], true, 12345)
	_check(t.active and t.tournament and t.players.size() == 2, "two-player tournament starts active")
	_check(t.bracket_rounds() == 1 and t.tournament_round_name() == "FINAL",
		"a two-player tournament is a single final")
	_check(not t.bracket.is_empty() and t.match_history.is_empty(), "the bracket is drawn, no results yet")
	var bout: Dictionary = t.tournament_match()
	_check(not bout.is_empty() and int(bout.get("b", -1)) >= 0 and t.leg == 0,
		"the final starts with its first leg")
	var a_idx: int = t.turn
	var a_name: String = t.current_player()
	var b_name: String = t.tournament_opponent_name()
	var b_idx: int = t.tournament_opponent_index()
	_check(a_name != b_name and b_idx != a_idx and b_idx >= 0 and b_idx < 2,
		"the draw pairs the two finalists")
	_check(t.tournament_match_label() == "FINAL · MATCH 1 OF 1", "match label names the round and match")
	_check(t.champion_index() == -1 and not t.tournament_complete() and not t.is_last_turn(),
		"no champion before the bout is played")
	_check(not t.bout_resolved(), "the bout is not resolved at the start")
	_check(int(t.next_up_preview().get("leg", -1)) == 1 and int(t.next_up_preview().get("player", -1)) == b_idx
		and int(t.next_up_preview().get("opponent", -1)) == a_idx,
		"next-up preview points at the second leg and its opponent")
	var seed_before: int = t.seed_value

	t.record_result({"lines": 40, "score": 1200, "elapsed": 50.0, "won": true})
	_check(t.leg == 0 and t.tournament_opponent_name() == b_name,
		"recording the first run keeps the second player as the opponent")
	_check(t.match_history.is_empty() and not MatchRules.bracket_round_complete(t.bracket, 0),
		"the bout is not decided after one run")
	_check(t.first_leg_result().size() > 0 and int(t.first_leg_result().get("lines", 0)) == 40
		and str(t.first_leg_result().get("name", "")) == a_name,
		"the first-leg result (and its mark) is available for the handoff")
	var leg0_preview: Dictionary = t.next_up_preview()
	_check(int(leg0_preview.get("leg", -1)) == 1 and int(leg0_preview.get("player", -1)) == b_idx,
		"next-up preview hands the device to the second player")

	t.advance()
	_check(t.leg == 1 and t.current_player() == b_name and t.turn == b_idx,
		"advance starts the second leg with the opponent")
	_check(t.tournament_opponent_name() == a_name, "during the second leg the opponent is the first player")
	_check(t.next_up_preview().is_empty(), "a two-player final has no further match to preview")
	_check(not t.bout_resolved() and t.match_history.is_empty(), "the bout still waits for the second run")
	t.record_result({"lines": 40, "score": 900, "elapsed": 70.0, "won": true})
	_check(t.match_history.size() == 1, "the second run closes the bout")
	var rec: Dictionary = t.match_history[0]
	_check(int(rec.get("round", -1)) == 0 and int(rec.get("match", -1)) == 0
		and str(rec.get("round_name", "")) == "FINAL", "history records the round and match")
	_check(str(rec.get("winner_name", "")) == a_name and str(rec.get("loser_name", "")) == b_name
		and int(rec.get("winner", -1)) == a_idx and int(rec.get("loser", -1)) == b_idx,
		"the faster goal run wins the bout")
	_check(int(rec["first"].get("lines", 0)) == 40 and int(rec["second"].get("lines", 0)) == 40
		and int(rec["first"].get("player", -1)) == a_idx and int(rec["second"].get("player", -1)) == b_idx,
		"history keeps both runs tagged with their player index")
	_check(t.bout_resolved() and t.tournament_complete() and t.champion_index() == a_idx
		and t.champion_name() == a_name, "the bout winner is the champion")
	_check(t.seed_value == seed_before, "both legs share the tournament seed")
	_check(t.tournament_match().is_empty() and t.next_up_preview().is_empty(),
		"no match remains after the final")
	_check(t.is_last_turn(), "the final is the last turn")
	t.advance()
	_check(t.tournament_complete() and t.turn == a_idx,
		"advancing after the final leaves the cursor on the champion")
	var board: Array = t.tournament_standings()
	_check(board.size() == 2 and int(board[0]["rank"]) == 1 and str(board[0]["name"]) == a_name
		and bool(board[0]["won"]) and int(board[0]["id"]) == a_idx, "the champion tops the final standings")
	_check(int(board[1]["rank"]) == 2 and str(board[1]["name"]) == b_name and not bool(board[1]["won"]),
		"the beaten finalist is second")
	_check(int(board[0]["lines"]) == 40 and int(board[0]["score"]) == 1200
		and int(board[1]["lines"]) == 40 and int(board[1]["score"]) == 900,
		"standings total each player's lines and score")
	_check(not t.has_result(0), "tournament runs do not leak into the race results array")

	# Rematch: same players, fresh draw, empty history.
	t.reset_results()
	_check(t.tournament and not t.tournament_complete() and t.match_history.is_empty()
		and t.leg == 0 and t.champion_index() == -1 and t.first_leg_result().is_empty(),
		"rematch redraws the bracket and clears tournament history")
	_check(t.bracket_rounds() == 1 and not t.tournament_match().is_empty(),
		"a rematch starts with a fresh final")

	# Second leg ties on goal but is slower -> first player still advances.
	var ra: int = t.turn
	t.record_result({"lines": 40, "score": 2000, "elapsed": 40.0, "won": true})
	t.advance()
	t.record_result({"lines": 40, "score": 100, "elapsed": 80.0, "won": true})
	_check(t.champion_index() == ra, "the faster goal run wins even with a lower score")
	# Topping out in the first leg loses the bout at once: the opponent advances
	# without playing a second run.
	t.reset_results()
	var rb: int = t.tournament_opponent_index()
	var ra_lose: int = t.turn
	t.record_result({"lines": 35, "score": 500, "elapsed": 80.0, "won": false})
	_check(t.champion_index() == rb and rb != ra_lose, "first-leg top-out makes the opponent the champion")
	_check(t.match_history.size() == 1 and bool(t.match_history.back().get("skipped", false))
		and (t.match_history.back().get("second", {}) as Dictionary).is_empty()
		and int(t.match_history.back().get("winner", -1)) == rb
		and str(t.match_history.back().get("first", {}).get("name", "")) == t.players[ra_lose]
		and int(t.match_history.back().get("first", {}).get("lines", 0)) == 35,
		"a first-leg top-out resolves the bout with the first run recorded and no second run")
	_check(t.leg == 1 and t.bout_resolved(), "a resolved first-leg top-out closes the bout")
	t.advance()
	_check(t.turn == rb and t.tournament_complete(), "advancing leaves the cursor on the opponent who advanced")
	# A goal run in the first leg still gives the opponent a second run, and a
	# second-leg top-out loses even with more lines.
	t.reset_results()
	var rc_a: int = t.turn
	var rc_b: int = t.tournament_opponent_index()
	t.record_result({"lines": 40, "score": 400, "elapsed": 120.0, "won": true})
	_check(t.leg == 0 and t.champion_index() == -1, "a first-leg goal run does not decide the bout yet")
	t.advance()
	_check(t.leg == 1 and t.turn == rc_b, "a first-leg goal run hands the second run to the opponent")
	t.record_result({"lines": 39, "score": 9000, "elapsed": 90.0, "won": false})
	_check(t.champion_index() == rc_a and not bool(t.match_history.back().get("skipped", true))
		and not (t.match_history.back().get("second", {}) as Dictionary).is_empty(),
		"a goal run beats a second-leg top-out")
	# A second-leg goal run faster than the mark wins even from the second slot.
	t.reset_results()
	var rd_a: int = t.turn
	var rd_b: int = t.tournament_opponent_index()
	t.record_result({"lines": 40, "score": 1200, "elapsed": 60.0, "won": true})
	t.advance()
	t.record_result({"lines": 40, "score": 400, "elapsed": 45.0, "won": true})
	_check(t.champion_index() == rd_b and rd_b != rd_a, "a faster second goal run wins the bout")
	# A tournament can run on a chosen 20-line goal; topping out in the first
	# round advances the opponent and the next undecided match comes up.
	var tg = load("res://scripts/autoload/party_manager.gd").new()
	tg.start_party("versus", 20, ["A", "B", "C", "D"], true, 321)
	_check(tg.goal == 20 and tg.bracket_rounds() == 2, "a tournament accepts a 20-line goal")
	var tg_a: int = tg.turn
	var tg_b: int = tg.tournament_opponent_index()
	var tg_other: int = tg.match_index + 1
	if tg_other >= 2:
		tg_other = 0
	tg.record_result({"lines": 12, "score": 100, "elapsed": 20.0, "won": false})
	_check(tg.match_history.size() == 1 and int(tg.match_history.back().get("winner", -1)) == tg_b
		and int(tg.match_history.back().get("first", {}).get("player", -1)) == tg_a,
		"a first-leg top-out advances the opponent in the opening round")
	_check(not tg.tournament_complete(), "a first-round top-out does not end a four-player tournament")
	tg.advance()
	_check(tg.leg == 0 and tg.turn != tg_a and tg.turn != tg_b and tg.match_index == tg_other,
		"the next semifinal starts after a top-out")
	tg.free()

	# Power-Up tournaments use the same bracket.
	t.start_party("powerup", 40, ["P1", "P2"], true, 55)
	_check(t.tournament and t.mode == "powerup" and t.goal == 40, "a power-up tournament keeps its mode")
	var pw_a: int = t.turn
	t.record_result({"lines": 40, "score": 100, "elapsed": 60.0, "won": true})
	t.advance()
	t.record_result({"lines": 5, "score": 100, "elapsed": 20.0, "won": false})
	_check(t.tournament_complete() and t.champion_index() == pw_a, "a power-up tournament completes")

	# Every field size 2–8 runs a full single-elimination event.
	for n in range(2, 9):
		var tn = load("res://scripts/autoload/party_manager.gd").new()
		var names: Array = []
		for i in range(n):
			names.append("P%d" % (i + 1))
		tn.start_party("versus", 40, names, true, 1000 + n)
		_check(tn.tournament and tn.players.size() == n, "%d-player tournament starts" % n)
		_check(tn.tournament_round_name() == MatchRules.bracket_round_name(0, tn.bracket_rounds()),
			"%d-player tournament starts in the right round" % n)
		var bouts := 0
		var guard := 0
		var leg_mismatch := false
		var ids_ok := true
		while not tn.tournament_complete() and guard < 80:
			guard += 1
			var mt: Dictionary = tn.tournament_match()
			if mt.is_empty():
				break
			if tn.leg != 0 or tn.turn != int(mt.get("a", -1)):
				leg_mismatch = true
			var first_idx: int = tn.turn
			# First leg: the lower-indexed player reaches the goal.
			tn.record_result({"lines": 40, "score": 1000, "elapsed": 40.0, "won": true})
			tn.advance()
			if tn.leg != 1 or tn.turn != int(mt.get("b", -1)) or tn.tournament_opponent_index() != first_idx:
				leg_mismatch = true
			# Second leg: the opponent tops out.
			tn.record_result({"lines": 6, "score": 200, "elapsed": 30.0, "won": false})
			tn.advance()
			if tn.match_history.size() != bouts + 1:
				ids_ok = false
			else:
				var hr: Dictionary = tn.match_history.back()
				if int(hr.get("winner", -1)) != first_idx:
					ids_ok = false
			bouts += 1
		_check(not leg_mismatch, "%d players: each bout runs first leg then second leg for the right player" % n)
		_check(bouts == n - 1, "%d players: the tournament plays %d bouts" % [n, n - 1])
		_check(tn.tournament_complete() and tn.tournament_match().is_empty(),
			"%d players: no match remains once the champion is crowned" % n)
		var champ: int = tn.champion_index()
		_check(champ >= 0 and champ == int(tn.match_history.back().get("winner", -1))
			and tn.champion_name() == tn.players[champ], "%d players: the last bout winner is the champion" % n)
		_check(ids_ok, "%d players: the first-leg player advances every bout" % n)
		var table: Array = tn.tournament_standings()
		_check(table.size() == n, "%d players: final standings list the whole field" % n)
		var ranks_ok := true
		var unique := {}
		for e in table:
			unique[str(e.get("name", ""))] = true
		for i in range(table.size()):
			if int(table[i].get("rank", 0)) != i + 1:
				ranks_ok = false
		_check(ranks_ok and unique.size() == n, "%d players: standings have ranks 1..%d with every name once" % [n, n])
		_check(int(table[0]["id"]) == champ and bool(table[0]["won"]),
			"%d players: the champion ranks first" % n)
		var runner_up := -1
		for e in tn.match_history:
			if int(e.get("round", -1)) == tn.bracket_rounds() - 1:
				runner_up = int(e.get("loser", -1))
		_check(runner_up >= 0 and int(table[1]["id"]) == runner_up,
			"%d players: the beaten finalist ranks second" % n)
		# Losers of an earlier round never rank above a later-round loser.
		var ordered := true
		for i in range(table.size() - 1):
			if int(table[i].get("exit", -1)) < int(table[i + 1].get("exit", -1)):
				ordered = false
		_check(ordered, "%d players: later-round losers rank higher" % n)
		_check(tn.bracket_lines().size() == tn.bracket_rounds(),
			"%d players: bracket lines cover every round" % n)
		var all_lines_ok := true
		for line in tn.bracket_lines():
			if line.contains(" vs ") or line.contains("awaiting"):
				all_lines_ok = false
		_check(all_lines_ok, "%d players: the finished bracket shows only decided bouts" % n)
		tn.clear()
		_check(not tn.active and not tn.tournament and tn.bracket.is_empty() and tn.match_history.is_empty(),
			"%d players: clear resets the tournament state" % n)
		tn.reset_results()
		_check(tn.tournament_standings().is_empty() and tn.champion_index() == -1,
			"%d players: clearing makes the tournament inert" % n)
		tn.free()
	t.free()


## Source text with whole-line comments removed, so "no garbage" checks look at
## real code rather than doc comments explaining that garbage is absent.
func _code_without_comments(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var kept := ""
	for line in file.get_as_text().split("\n"):
		if line.strip_edges().begins_with("#"):
			continue
		kept += line + "\n"
	return kept


func _strip_string_literals(code: String) -> String:
	var out := ""
	var in_string := false
	for ch in code:
		if ch == "\"":
			in_string = not in_string
		elif not in_string:
			out += ch
	return out


# --------------------------------------------------------------- net play

func _test_net_play_contract() -> void:
	print("\n[LAN / net play]")
	# The site is always on the LAN: no internet, no external accounts.
	var net_script: GDScript = load("res://scripts/autoload/net_play.gd")
	var source := net_script.source_code
	_check(not _code_without_comments("res://scripts/autoload/net_play.gd").to_lower().contains("garbage"),
		"LAN code has no garbage/attack packets at all")
	_check(source.contains("ENetMultiplayerPeer") or source.contains("ENetMultiplayerPeer.new"),
		"LAN uses ENet")
	_check(source.contains("PacketPeerUDP"), "LAN discovery uses UDP broadcast")
	_check(net_script.get_script_constant_map()["PORT"] == 47800, "game port is 47800")
	_check(net_script.get_script_constant_map()["DISCOVERY_PORT"] == 47801, "discovery port is 47801")
	_check(net_script.get_script_constant_map()["DISCOVERY_MAGIC"] == "BBGLOBBY",
		"discovery packets carry the BBGLOBBY magic")
	_check(net_script.get_script_constant_map()["MIN_PLAYERS"] == 2
		and net_script.get_script_constant_map()["MAX_PLAYERS"] == 8, "LAN supports 2-8 players")
	_check(source.contains("tour_round_started"), "LAN exposes a tournament round signal")
	_check(source.contains("is_tournament") and source.contains("bracket_data"),
		"match start carries the tournament bracket to clients")
	# Discovery packet format round-trip (pure helpers).
	var packet: String = net_script.make_discovery_packet("Host", 2, false)
	_check(packet.begins_with("BBGLOBBY|1|"), "discovery packet starts with magic and version")
	var parts: Dictionary = net_script.parse_discovery_packet(packet)
	_check(typeof(parts) == TYPE_DICTIONARY and str(parts.get("name", "")) == "Host"
		and int(parts.get("count", 0)) == 2 and not bool(parts.get("in_match", true)),
		"discovery packet round-trips")
	_check(net_script.parse_discovery_packet("NOPE|1|x|1|47800|0").is_empty(),
		"wrong magic is ignored")
	_check(net_script.parse_discovery_packet("BBGLOBBY|99|x|1|47800|0").is_empty(),
		"wrong discovery version is ignored")
	_check(net_script.parse_discovery_packet("").is_empty(), "empty discovery packet is ignored")
	var clean: Dictionary = net_script.parse_discovery_packet(net_script.make_discovery_packet("a|b", 9, true))
	_check(str(clean.get("name", "")) == "a/b" and int(clean.get("count", 0)) == 8
		and bool(clean.get("in_match", false)), "discovery payload is sanitised and clamped to 8 players")
	_check(int(net_script.parse_discovery_packet(net_script.make_discovery_packet("H", 0, false)).get("count", 0)) == 1,
		"discovery player count never drops below 1")
	# Selectable line goal: lobby state carries it and cleans unknown values.
	var net = load("res://scripts/autoload/net_play.gd").new()
	net.match_mode = "powerup"
	net.tournament = true
	net.goal = 25
	var lobby: Dictionary = net._lobby_state()
	_check(int(lobby.get("goal", 0)) == 25, "lobby state carries the host's chosen line goal")
	net.goal = 40
	net._apply_lobby_state({"order": [1, 2], "players": {}, "running": false,
		"mode": "versus", "tournament": false, "goal": 50})
	_check(net.goal == 50 and net.match_mode == "versus" and not net.tournament,
		"a client follows the host's goal from lobby state")
	net._apply_lobby_state({"order": [], "players": {}, "goal": 37})
	_check(net.goal == 40, "a bad lobby goal falls back to 40 lines")
	net._reset_session()
	_check(net.goal == 40, "leaving a session resets the goal to 40 lines")
	# Client match start accepts a valid goal and cleans a bad one.
	var start_net = load("res://scripts/autoload/net_play.gd").new()
	start_net.session_active = true
	start_net.is_host = false
	var roster: Dictionary = {}
	for pid in [1, 2]:
		roster[pid] = start_net._new_player(pid, "P%d" % pid, true)
	start_net._cli_start("versus", 20, 99, [1, 2], roster, false, {}, [], 0)
	_check(start_net.goal == 20 and start_net.match_running and not start_net.tournament,
		"a client starts a race with the host's chosen goal")
	start_net._cli_start("powerup", 33, 99, [1, 2], roster, true, MatchRules.build_bracket(2, 1), [1, 2], 0)
	_check(start_net.goal == 40 and start_net.tournament and start_net.match_mode == "powerup",
		"a match start with an invalid goal falls back to 40 lines")
	start_net._reset_session()
	_check(start_net.goal == 40, "client session reset restores the default goal")
	start_net.free()
	net.free()


## A fresh NetPlay node configured as a host with the given roster of peer ids.
func _net_host(ids: Array, seed: int) -> Node:
	var np = load("res://scripts/autoload/net_play.gd").new()
	np.session_active = true
	np.is_host = true
	np.tournament = true
	np.match_running = true
	np.match_over = false
	np.match_mode = "versus"
	np.goal = 40
	np.tour_round = 0
	np.champion_id = 0
	np.order.clear()
	for pid in ids:
		np.order.append(int(pid))
		np.players[int(pid)] = np._new_player(int(pid), "P%d" % int(pid), true)
	np.bracket_order = np.order.duplicate()
	np.bracket = MatchRules.build_bracket(ids.size(), seed)
	return np


func _test_net_play_tournament() -> void:
	print("\n[LAN tournament contract]")
	# A 5-player host lobby: 3 first-round byes and one live bout.
	var np = _net_host([1, 11, 12, 13, 14], 4242)
	_check(np.tournament_round_name() == "QUARTERFINAL", "a 5-player LAN tournament opens in the quarterfinal")
	_check(np.bracket_order == [1, 11, 12, 13, 14] and np.bracket_index_of(13) == 3,
		"bracket order maps bracket indices to peer ids")
	_check(np.bracket_pid(0) == 1 and np.bracket_pid(-1) == 0 and np.bracket_pid(9) == 0,
		"bracket_pid resolves in-range slots and rejects the rest")
	_check(np.player_name_of(11) == "P11" and np.player_name_of(99) == "" and np.champion_name() == "",
		"player names resolve by peer id and an empty champion has no name")
	var live: Dictionary = MatchRules.bracket_match(np.bracket, 0, 3)
	var a_idx := int(live["a"])
	var b_idx := int(live["b"])
	var a_pid := int(np.bracket_order[a_idx])
	var b_pid := int(np.bracket_order[b_idx])
	var bye_idx := int(MatchRules.bracket_match(np.bracket, 0, 2)["a"])
	var bye_pid := int(np.bracket_order[bye_idx])
	var bye0_pid := int(np.bracket_order[int(MatchRules.bracket_match(np.bracket, 0, 0)["a"])])
	var a_info: Dictionary = np.tournament_match_for(a_pid)
	var b_info: Dictionary = np.tournament_match_for(b_pid)
	_check(bool(a_info.get("playing", false)) and int(a_info.get("opponent", 0)) == b_pid
		and str(a_info.get("opponent_name", "")) == "P%d" % b_pid,
		"a first-round player sees their opponent and is playing")
	_check(bool(b_info.get("playing", false)) and int(b_info.get("opponent", 0)) == a_pid,
		"the opponent sees the first player back")
	_check(int(a_info.get("match", -1)) == 3 and int(a_info.get("round", -1)) == 0
		and bool(a_info.get("bye", true)) == false and bool(a_info.get("won_match", true)) == false
		and bool(a_info.get("lost_match", true)) == false and bool(a_info.get("done", true)) == false,
		"live bout info has no bye or result flags")
	_check(np.is_player_playing(a_pid) and np.is_player_playing(b_pid), "both bout players are live")
	_check(not np.is_player_playing(bye_pid) and not np.is_player_eliminated(bye_pid),
		"a bye player is neither playing nor eliminated")
	var bye_info: Dictionary = np.tournament_match_for(bye_pid)
	_check(bool(bye_info.get("bye", false)) and bool(bye_info.get("won_match", false))
		and bool(bye_info.get("done", false)) and not bool(bye_info.get("playing", true))
		and int(bye_info.get("opponent", -1)) == 0, "a bye player is already through")
	_check(np.tournament_match_for(9999).is_empty() and not np.is_player_playing(9999)
		and not np.is_player_eliminated(9999), "unknown peer ids are not in the bracket")
	_check(np.bracket_names().size() == 5 and str(np.bracket_names()[0]) == "P1",
		"bracket display names follow bracket order")
	_check(np.bracket_lines().size() == 3 and np.bracket_lines()[0].begins_with("QUARTERFINAL: "),
		"LAN bracket lines are ready for the overlays")
	_check(not MatchRules.bracket_round_complete(np.bracket, 0), "round 0 is not complete before the bout is played")

	# A bout with no results cannot be resolved.
	_check(not np._host_tour_resolve_match(0, 3), "a bout with no results cannot be resolved")
	var pa: Dictionary = np.players[a_pid]
	pa["finished"] = true
	pa["won"] = true
	pa["lines"] = 40
	pa["score"] = 800
	pa["elapsed"] = 55.0
	_check(np._host_tour_resolve_match(0, 3),
		"reaching the goal resolves the bout at once while the opponent is still playing")
	_check(int(MatchRules.bracket_match(np.bracket, 0, 3)["winner"]) == a_idx,
		"the goal run wins the bout even though the opponent never reported")
	_check(not bool((np.players[b_pid] as Dictionary).get("finished", false)),
		"the beaten opponent is eliminated without having to finish their run")
	_check(MatchRules.bracket_round_complete(np.bracket, 0), "round 0 completes with the last bout")
	_check(not np._host_tour_resolve_match(0, 3), "a resolved bout cannot be resolved twice")
	var sf0: Dictionary = MatchRules.bracket_match(np.bracket, 1, 0)
	var sf1: Dictionary = MatchRules.bracket_match(np.bracket, 1, 1)
	var bye0_idx := int(MatchRules.bracket_match(np.bracket, 0, 0)["a"])
	var bye1_idx := int(MatchRules.bracket_match(np.bracket, 0, 1)["a"])
	_check(int(sf0["a"]) == bye0_idx and int(sf0["b"]) == bye1_idx,
		"two first-round bye winners meet in the first semifinal")
	_check(int(sf1["a"]) == bye_idx and int(sf1["b"]) == a_idx,
		"the third bye winner and the bout winner meet in the second semifinal")
	_check(not bool(MatchRules.bracket_match(np.bracket, 1, 0)["done"])
		and not bool(MatchRules.bracket_match(np.bracket, 1, 1)["done"]),
		"semifinals with two known players are not auto-decided")
	# Results sync from the host.
	np.tour_round = 1
	_check(np.tournament_round_name() == "SEMIFINAL", "moving to round 1 labels the semifinals")
	var sf_info: Dictionary = np.tournament_match_for(bye_pid)
	_check(int(sf_info.get("match", -1)) == 1 and bool(sf_info.get("playing", false))
		and str(sf_info.get("opponent_name", "")) == "P%d" % a_pid,
		"once its opponent is known, the bye player is playing the semifinal")
	var a_after: Dictionary = np.tournament_match_for(a_pid)
	_check(not bool(a_after.get("bye", true)) and not bool(a_after.get("done", true))
		and int(a_after.get("match", -1)) == 1 and int(a_after.get("opponent", 0)) == bye_pid,
		"the bout winner sees its live semifinal against the bye winner")
	var elim: Dictionary = np.tournament_match_for(b_pid)
	_check(elim.is_empty() and np.is_player_eliminated(b_pid) and not np.is_player_playing(b_pid),
		"the beaten player is eliminated in the next round")
	_check(np.is_player_eliminated(bye_pid) == false and np.is_player_playing(bye_pid),
		"the bye winner is still alive in the semifinal round")
	var table: Array = np._tournament_standings()
	_check(table.size() == 5, "LAN standings list the whole field")
	_check(int(table[0].get("exit", -1)) >= 1 and int(table[table.size() - 1]["id"]) == b_pid,
		"a first-round loser ranks below players still alive")
	for i in range(table.size()):
		_check(int(table[i]["rank"]) == i + 1, "LAN standings rank %d is sequential" % (i + 1))

	# Walkover: a player who leaves the lobby hands their opponent the bout.
	var np2 = _net_host([1, 21, 22, 23], 13)
	var m0: Dictionary = MatchRules.bracket_match(np2.bracket, 0, 0)
	var w_a_idx := int(m0["a"])
	var w_b_idx := int(m0["b"])
	var w_a_pid := int(np2.bracket_order[w_a_idx])
	var w_b_pid := int(np2.bracket_order[w_b_idx])
	np2.players.erase(w_b_pid)
	_check(int(np2.bracket_pid(w_b_idx)) == 0 and np2.bracket_pid(w_a_idx) == w_a_pid,
		"a departed peer's bracket slot resolves to 0")
	_check(not bool(np2.tournament_match_for(w_a_pid).get("done", true)),
		"the bout is not decided before the walkover is resolved")
	_check(np2._host_tour_resolve_match(0, 0), "a bout with a departed opponent resolves as a walkover")
	_check(int(MatchRules.bracket_match(np2.bracket, 0, 0)["winner"]) == w_a_idx,
		"the present player advances by walkover")
	var other: Dictionary = MatchRules.bracket_match(np2.bracket, 0, 1)
	_check(not bool(other.get("done", false)) and np2._host_tour_resolve_match(0, 1) == false,
		"other bouts in the round are unaffected by a walkover")
	# Both players gone: the bout is closed with no winner.
	np2.players.erase(int(np2.bracket_order[int(other["a"])]))
	np2.players.erase(int(np2.bracket_order[int(other["b"])]))
	_check(np2._host_tour_resolve_match(0, 1), "a bout whose players both left still closes")
	_check(int(MatchRules.bracket_match(np2.bracket, 0, 1)["winner"]) == -1
		and bool(MatchRules.bracket_match(np2.bracket, 0, 1)["done"]),
		"a bout with nobody left is recorded as no result")

	# Topping out loses the bout at once, even while the opponent is still
	# playing: the opponent advances (and wins the final) without reporting.
	var np4 = _net_host([1, 51], 55)
	var m4: Dictionary = MatchRules.bracket_match(np4.bracket, 0, 0)
	var p4a := int(np4.bracket_order[int(m4["a"])])
	var p4b := int(np4.bracket_order[int(m4["b"])])
	np4.players[p4a]["finished"] = true
	np4.players[p4a]["won"] = false
	np4.players[p4a]["lines"] = 34
	np4.players[p4a]["score"] = 5000
	np4.players[p4a]["elapsed"] = 20.0
	_check(bool(np4.tournament_match_for(p4a).get("playing", false))
		and bool(np4.is_player_playing(p4a)), "a player is still live until their result resolves")
	_check(np4._host_tour_resolve_match(0, 0),
		"a top-out resolves the bout at once while the opponent is still playing")
	_check(int(MatchRules.bracket_match(np4.bracket, 0, 0)["winner"]) == int(m4["b"])
		and not bool(np4.players[p4b].get("finished", false)),
		"the opponent advances on a top-out even though they never reported")
	_check(np4.is_player_eliminated(p4a) and not np4.is_player_eliminated(p4b),
		"the topped-out player is eliminated and the opponent stays alive")
	_check(MatchRules.bracket_is_complete(np4.bracket) and MatchRules.bracket_champion(np4.bracket) == int(m4["b"]),
		"the top-out resolves the final bracket in the opponent's favour")
	# Both players topped out: no winner, no lines/score tie-break, no champion.
	var np4b = _net_host([1, 52], 55)
	for pid in [1, 52]:
		np4b.players[pid]["finished"] = true
		np4b.players[pid]["won"] = false
		np4b.players[pid]["lines"] = 20
		np4b.players[pid]["score"] = 1000
		np4b.players[pid]["elapsed"] = 30.0
	np4b.players[52]["lines"] = 25
	np4b.players[52]["score"] = 500
	np4b.players[52]["elapsed"] = 40.0
	_check(np4b._host_tour_resolve_match(0, 0), "two top-outs resolve the bout")
	_check(int(MatchRules.bracket_match(np4b.bracket, 0, 0)["winner"]) == -1
		and bool(MatchRules.bracket_match(np4b.bracket, 0, 0)["done"]),
		"two topped-out runs leave the bout with no winner even with more lines")
	_check(MatchRules.bracket_is_complete(np4b.bracket) and MatchRules.bracket_champion(np4b.bracket) == -1,
		"a final where both top out crowns no champion")
	var table4b: Array = np4b._tournament_standings()
	_check(table4b.size() == 2 and not bool(table4b[0].get("won", true))
		and not bool(table4b[1].get("won", true)),
		"standings after a double top-out mark nobody as the winner")
	# A player who leaves hands the bout to the opponent even if the opponent
	# had already topped out.
	var np5 = _net_host([1, 61], 56)
	var m5: Dictionary = MatchRules.bracket_match(np5.bracket, 0, 0)
	var p5a := int(np5.bracket_order[int(m5["a"])])
	var p5b := int(np5.bracket_order[int(m5["b"])])
	np5.players[p5a]["finished"] = true
	np5.players[p5a]["won"] = false
	np5.players[p5a]["lines"] = 3
	np5.players[p5a]["score"] = 50
	np5.players[p5a]["elapsed"] = 10.0
	np5.players[p5b]["finished"] = true
	np5.players[p5b]["won"] = false
	np5.players[p5b]["left"] = true
	np5.players[p5b]["lines"] = 39
	np5.players[p5b]["score"] = 9000
	np5.players[p5b]["elapsed"] = 50.0
	_check(np5._host_tour_resolve_match(0, 0), "a left opponent resolves the bout as a walkover")
	_check(int(MatchRules.bracket_match(np5.bracket, 0, 0)["winner"]) == int(m5["a"]),
		"the player still in the session advances by walkover even after topping out")

	# Champion and final standings bookkeeping.
	var np3 = _net_host([1, 31, 32, 33], 88)
	np3.players[1]["lines"] = 40
	np3.players[1]["score"] = 1200
	np3.players[31]["lines"] = 20
	np3.players[31]["score"] = 900
	np3.champion_id = 1
	np3.match_over = true
	np3.winner_id = 1
	np3.final_standings = np3._tournament_standings()
	var t3: Array = np3.final_standings
	_check(t3.size() == 4 and int(t3[0]["id"]) == 1 and bool(t3[0]["won"]) and int(t3[0]["rank"]) == 1,
		"the champion tops the LAN final standings")
	_check(np3.champion_name() == "P1", "the champion name resolves for the final overlay")
	_check(np3.is_player_eliminated(31) and not np3.is_player_eliminated(1),
		"after the final everyone except the champion is eliminated")
	# No champion (dead final): everyone is eliminated and champion_name is empty.
	np3.champion_id = 0
	np3.winner_id = 0
	_check(np3.champion_name() == "" and np3.is_player_eliminated(1), "no champion leaves the title empty")

	# Client-side contract: _cli_start sets up the tournament state, _cli_tour_sync
	# and _cli_tour_round update it without touching host state.
	var cl = load("res://scripts/autoload/net_play.gd").new()
	cl.session_active = true
	cl.is_host = false
	var roster: Dictionary = {}
	for pid in [1, 41, 42, 43]:
		roster[pid] = cl._new_player(pid, "C%d" % pid, true)
	var cbracket := MatchRules.build_bracket(4, 99)
	var started := [0]
	cl.match_started.connect(func() -> void: started[0] += 1)
	cl._cli_start("powerup", 40, 777, [1, 41, 42, 43], roster, true, cbracket.duplicate(true),
		[1, 41, 42, 43], 0)
	_check(started[0] == 1 and cl.match_running and cl.tournament and cl.match_mode == "powerup"
		and cl.seed_value == 777 and cl.goal == 40, "a client accepts a tournament match start")
	_check(not cl.bracket.is_empty() and cl.bracket_order == [1, 41, 42, 43] and cl.tour_round == 0
		and cl.champion_id == 0, "a client stores the bracket, order and round from the start packet")
	_check(cl.players.size() == 4 and not cl.is_host, "a client stores the full roster")
	var round_signals := [0]
	var seen_rounds: Array = []
	cl.tour_round_started.connect(func(r: int) -> void:
		round_signals[0] += 1
		seen_rounds.append(r))
	var next_roster: Dictionary = {}
	for pid in [1, 41, 42, 43]:
		next_roster[pid] = cl._new_player(pid, "C%d" % pid, true)
	cl.local_finished = true
	cl.local_won = true
	cl.match_over = true
	cl._cli_tour_round(1, cbracket.duplicate(true), next_roster)
	_check(round_signals[0] == 1 and seen_rounds == [1], "_cli_tour_round announces the new round")
	_check(cl.tour_round == 1 and not cl.local_finished and not cl.local_won and not cl.match_over
		and cl.final_standings.is_empty(), "_cli_tour_round resets per-round client state")
	cl.champion_id = 0
	cl.tour_round = 0
	cl._cli_tour_sync(1, cbracket.duplicate(true), 43)
	_check(cl.tour_round == 1 and cl.champion_id == 43 and cl.champion_name() == "C43",
		"_cli_tour_sync applies the round and champion")
	cl._cli_match_over(43, [{"id": 43, "name": "C43", "rank": 1, "lines": 40, "score": 0, "elapsed": 1.0, "won": true}])
	_check(cl.match_over and cl.winner_id == 43 and cl.champion_id == 43 and not cl.local_won,
		"a client that is not the champion loses the tournament match")
	cl.champion_id = 1
	cl.tournament = true
	cl.match_over = false
	cl._cli_match_over(1, [{"id": 1, "name": "C1", "rank": 1, "lines": 40, "score": 0, "elapsed": 1.0, "won": true}])
	_check(cl.local_won, "the client whose peer id is champion wins the tournament match")
	cl._cli_back_to_lobby({"order": [1, 41, 42, 43], "players": next_roster, "running": false,
		"mode": "powerup", "tournament": true})
	_check(not cl.match_running and cl.tournament and cl.match_over == false and cl.bracket.is_empty()
		and cl.bracket_order.is_empty() and cl.champion_id == 0 and cl.tour_round == 0,
		"returning to the lobby drops the bracket but keeps the host's tournament format")
	_check(cl.match_mode == "powerup" and cl.players.size() == 4, "lobby state restores mode and roster")
	# Inert defaults: a plain node without a session ignores client packets.
	var idle = load("res://scripts/autoload/net_play.gd").new()
	var idle_rounds := [0]
	idle.tour_round_started.connect(func(_r: int) -> void: idle_rounds[0] += 1)
	idle._cli_start("versus", 40, 1, [1, 2], {}, true, {}, [], 0)
	idle._cli_tour_round(1, {}, {})
	idle._cli_tour_sync(1, {}, 1)
	_check(not idle.match_running and idle_rounds[0] == 0 and idle.tour_round == 0 and idle.champion_id == 0,
		"client packets are ignored without an active session")
	_check(idle.tournament_match_for(1).is_empty(), "a non-tournament session has no match info")
	# Spectator snapshot sanitising and storage.
	var dirty := {"cells": PackedByteArray([1, 2, 3]), "piece": PackedInt32Array([1, 2, 3]),
		"piece_color": 99, "lines": -5, "score": -2, "elapsed": -1.0}
	var clean_snap: Dictionary = np._sanitize_spectate(dirty)
	_check((clean_snap["cells"] as PackedByteArray).size() == NetPlay.SPECTATE_CELLS,
		"spectator snapshots pad the board grid to 10x20")
	_check((clean_snap["piece"] as PackedInt32Array).size() == 2
		and int(clean_snap["piece_color"]) == 6 and int(clean_snap["lines"]) == 0
		and int(clean_snap["score"]) == 0 and float(clean_snap["elapsed"]) == 0.0,
		"spectator snapshots trim odd piece data and clamp values")
	var rev_before: int = np.spectate_rev
	var seen := [0]
	np.spectate_changed.connect(func() -> void: seen[0] += 1)
	np._store_spectate(7, clean_snap)
	_check(np.spectate.has(7) and np.spectate_rev == rev_before + 1 and seen[0] == 1,
		"storing a spectator snapshot bumps the revision and notifies views")
	idle.free()
	cl.free()
	np5.free()
	np4.free()
	np3.free()
	np2.free()
	np.free()
