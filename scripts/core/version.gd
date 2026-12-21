class_name VersionUtil
extends RefCounted

## Version comparison and checksum helpers for the update checker.
##
## Kept free of engine/network state so it can be exercised by the headless
## logic tests.


## Parses "v1.2.3", "1.2.3-beta.1" and "1.2" into numeric components.
## Anything after "-" or "+" (pre-release/build metadata) is ignored: release
## channels are decided by the GitHub release's prerelease flag, not by string
## ordering.
static func parse(text: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	var value := text.strip_edges()
	if value.begins_with("v") or value.begins_with("V"):
		value = value.substr(1)
	for sep in ["-", "+"]:
		var cut := value.find(sep)
		if cut >= 0:
			value = value.substr(0, cut)
	for part in value.split("."):
		if part.is_valid_int():
			out.append(int(part))
		else:
			out.append(0)
	while out.size() < 3:
		out.append(0)
	return out


## Negative when a < b, zero when equal, positive when a > b.
static func compare(a: String, b: String) -> int:
	var pa := parse(a)
	var pb := parse(b)
	var count := maxi(pa.size(), pb.size())
	for i in range(count):
		var va := pa[i] if i < pa.size() else 0
		var vb := pb[i] if i < pb.size() else 0
		if va != vb:
			return va - vb
	return 0


## True when `candidate` is a strictly newer release than `current`.
static func is_newer(candidate: String, current: String) -> bool:
	return compare(candidate, current) > 0


## Compares a GitHub asset digest ("sha256:abcd…") with a locally computed
## digest. Returns false when the expected value is missing or malformed.
static func digest_matches(expected: String, actual_hex: String) -> bool:
	var want := expected.strip_edges().to_lower()
	if want.begins_with("sha256:"):
		want = want.substr(7)
	if want.length() != 64 or actual_hex.length() != 64:
		return false
	return want == actual_hex.to_lower()


## Picks the release asset that belongs on this platform. Windows updates ship
## as a zip (the exe plus data); Android updates ship as an APK. Both are built
## from the same commit and version.
static func pick_asset(assets: Array, mobile: bool) -> Dictionary:
	var extensions := [".apk"] if mobile else [".zip", ".exe"]
	for ext in extensions:
		for asset in assets:
			if typeof(asset) != TYPE_DICTIONARY:
				continue
			var name := str(asset.get("name", "")).to_lower()
			if name.ends_with(ext) and not name.ends_with(".sha256"):
				return asset
	return {}
