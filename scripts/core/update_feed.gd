class_name UpdateFeed
extends RefCounted

## Pure parsing and network-diagnostic helpers for the update checker.
##
## The updater normally reads GitHub's REST API, but the API host can be
## blocked, rate-limited or unreachable while github.com itself still works.
## These helpers parse github.com's public release feed and asset pages as a
## fallback, read proxy configuration text and turn Godot's HTTPRequest result
## codes into messages a player can act on.
##
## Kept free of engine/network state so the headless logic tests can exercise
## every parser and message directly.

const ATOM_URL := "https://github.com/%s/%s/releases.atom"
const EXPANDED_ASSETS_URL := "https://github.com/%s/%s/releases/expanded_assets/%s"
const TAG_URL := "https://github.com/%s/%s/releases/tag/%s"


static func atom_url(owner: String, repo: String) -> String:
	return ATOM_URL % [owner, repo]


static func expanded_assets_url(owner: String, repo: String, tag: String) -> String:
	return EXPANDED_ASSETS_URL % [owner, repo, tag.uri_encode()]


static func tag_url(owner: String, repo: String, tag: String) -> String:
	return TAG_URL % [owner, repo, tag.uri_encode()]


## Reads the newest entry from github.com's releases Atom feed.
## Returns {} when the feed has no usable release entry, otherwise
## {"tag": "v1.4.1", "version": "1.4.1", "notes": "...", "url": "..."}.
static func parse_atom(xml: String) -> Dictionary:
	var start := xml.find("<entry>")
	if start < 0:
		return {}
	var end := xml.find("</entry>", start)
	if end < 0:
		return {}
	var entry := xml.substr(start, end - start)

	var tag := ""
	var release_url := ""
	var link_pos := entry.find("<link")
	if link_pos >= 0:
		var link_end := entry.find(">", link_pos)
		if link_end > link_pos:
			var link_tag := entry.substr(link_pos, link_end - link_pos + 1)
			var href := _unescape_entities(_attribute(link_tag, "href")).strip_edges()
			release_url = href
			var marker := "/releases/tag/"
			var cut := href.find(marker)
			if cut >= 0:
				tag = href.substr(cut + marker.length()).strip_edges()
	if tag.is_empty():
		var entry_id := _tag_inner(entry, "id")
		var slash := entry_id.rfind("/")
		if slash >= 0:
			tag = entry_id.substr(slash + 1).strip_edges()
	tag = tag.uri_decode()
	if tag.is_empty():
		return {}

	var notes_html := _unescape_entities(_tag_inner(entry, "content"))
	var version := tag.trim_prefix("v").trim_prefix("V")
	return {
		"tag": tag,
		"version": version,
		"notes": html_to_text(notes_html),
		"url": release_url,
	}


## Parses the asset list from github.com's expanded_assets/<tag> HTML page.
## Each GitHub asset row carries its download link and the SHA-256 digest the
## release page displays, which is the same digest the REST API returns.
## Returns an array shaped like the API's "assets": name, browser_download_url,
## size (0: unknown from this page) and digest.
static func parse_expanded_assets(html: String) -> Array:
	var assets: Array = []
	var href_re := RegEx.new()
	href_re.compile("href=\"([^\"]*releases/download/[^\"]+)\"")
	var digest_re := RegEx.new()
	digest_re.compile("sha256:([0-9a-fA-F]{64})")
	for chunk in html.split("<li"):
		var href_match := href_re.search(chunk)
		if href_match == null:
			continue
		var path := _unescape_entities(href_match.get_string(1))
		var file_name := path.get_file().uri_decode()
		if file_name.is_empty():
			continue
		var download_url := path
		if not download_url.begins_with("http://") and not download_url.begins_with("https://"):
			download_url = "https://github.com" + (download_url if download_url.begins_with("/") else "/" + download_url)
		var digest := ""
		var digest_match := digest_re.search(chunk)
		if digest_match != null:
			digest = digest_match.get_string(1).to_lower()
		assets.append({
			"name": file_name,
			"browser_download_url": download_url,
			"size": 0,
			"digest": ("sha256:" + digest) if not digest.is_empty() else "",
		})
	return assets


## Converts a small HTML fragment (release notes) into readable plain text.
static func html_to_text(html: String) -> String:
	var text := html.replace("\r\n", "\n").replace("\r", "\n")
	var br_re := RegEx.new()
	br_re.compile("(?i)<br\\s*/?>")
	text = br_re.sub(text, "\n", true)
	var li_re := RegEx.new()
	li_re.compile("(?i)<li[^>]*>")
	text = li_re.sub(text, "- ", true)
	var close_re := RegEx.new()
	close_re.compile("(?i)</(p|div|li|h[1-6]|ul|ol|blockquote|pre|tr|table)>")
	text = close_re.sub(text, "\n", true)
	var tag_re := RegEx.new()
	tag_re.compile("<[^>]*>")
	text = tag_re.sub(text, "", true)
	text = _unescape_entities(text)

	var space_re := RegEx.new()
	space_re.compile("[ \\t]+")
	var lines := PackedStringArray()
	for raw_line in text.split("\n"):
		var line := space_re.sub(raw_line.strip_edges(), " ", true)
		if line.is_empty() and (lines.is_empty() or lines[lines.size() - 1].is_empty()):
			continue
		lines.append(line)
	while not lines.is_empty() and lines[lines.size() - 1].is_empty():
		lines.remove_at(lines.size() - 1)
	return "\n".join(lines)


## Short label for an HTTPRequest.Result value, used in technical details.
static func transport_label(result: int) -> String:
	match result:
		HTTPRequest.RESULT_SUCCESS:
			return "no response"
		HTTPRequest.RESULT_CANT_CONNECT:
			return "could not connect"
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "could not resolve host name"
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "connection error"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "TLS handshake error"
		HTTPRequest.RESULT_NO_RESPONSE:
			return "no response"
		HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
			return "response too large"
		HTTPRequest.RESULT_BODY_DECOMPRESS_FAILED:
			return "could not decompress response"
		HTTPRequest.RESULT_REQUEST_FAILED:
			return "request failed"
		HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
			return "too many redirects"
		HTTPRequest.RESULT_TIMEOUT:
			return "timed out"
	return "network error %d" % result


## One-line player-facing summary shown in the menu footer and update dialog.
static func transport_summary(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "Couldn't find GitHub. Check your internet or DNS settings."
		HTTPRequest.RESULT_CANT_CONNECT:
			return "Couldn't connect to GitHub. Check your internet, VPN or proxy settings."
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "The connection to GitHub dropped. Check your internet and try again."
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "Couldn't make a secure connection to GitHub. Check your date, time and security software."
		HTTPRequest.RESULT_TIMEOUT:
			return "GitHub took too long to answer. Check your internet connection and try again."
		HTTPRequest.RESULT_NO_RESPONSE:
			return "GitHub closed the connection. Check your proxy, VPN or firewall settings."
		HTTPRequest.RESULT_SUCCESS:
			return "GitHub sent no response. Check your internet, VPN or proxy settings."
	return "Couldn't reach GitHub. Check your internet, VPN or proxy settings."


## Fuller explanation shown inside the update dialog under the summary.
static func transport_explanation(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_RESOLVE:
			return ("GitHub's address could not be looked up (DNS). A network filter, VPN or DNS server "
				+ "may be blocking api.github.com; try another network or DNS server.")
		HTTPRequest.RESULT_CANT_CONNECT:
			return ("No connection could be made to GitHub. A firewall, VPN, proxy or network filter may be "
				+ "blocking the game. If you use a proxy or VPN, make sure it is switched on.")
		HTTPRequest.RESULT_CONNECTION_ERROR:
			return "The connection was interrupted before GitHub answered. Check your internet connection and try again."
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return ("The secure HTTPS handshake was rejected. A wrong computer date/time, or antivirus or "
				+ "web-shield software scanning HTTPS, can cause this. Correct your clock or pause HTTPS "
				+ "scanning, then try again.")
		HTTPRequest.RESULT_TIMEOUT:
			return ("GitHub did not answer in time. A slow connection, VPN, proxy or firewall may be blocking "
				+ "it. Check your connection settings and try again.")
		HTTPRequest.RESULT_NO_RESPONSE:
			return ("GitHub closed the connection without replying. A proxy, VPN or firewall may be blocking "
				+ "it. Check your connection settings and try again.")
		HTTPRequest.RESULT_SUCCESS:
			return ("The request finished without an HTTP response. A firewall, proxy, VPN or content blocker "
				+ "may have stopped it. Check your connection settings and try again.")
	return "No response was received from GitHub. Check your internet, VPN, proxy or firewall settings and try again."


## Parses a proxy value such as "127.0.0.1:7890", "http://host:8080",
## "http=a:1;https=b:2" or "[::1]:8888". Returns {} when the value is empty,
## SOCKS-only or malformed. The proxy protocol is plain HTTP CONNECT.
static func parse_proxy(text: String, scheme := "https") -> Dictionary:
	var raw := text.strip_edges()
	if raw.is_empty():
		return {}
	var picked := ""
	if raw.contains("="):
		var by_scheme := {}
		for part in raw.split(";", false):
			var eq := part.find("=")
			if eq < 0:
				continue
			var key := part.substr(0, eq).strip_edges().to_lower()
			by_scheme[key] = part.substr(eq + 1).strip_edges()
		for key in [scheme.to_lower(), "https", "http"]:
			var value := str(by_scheme.get(key, ""))
			if not value.is_empty():
				picked = value
				break
		if picked.is_empty():
			return {}
	else:
		picked = raw
	picked = picked.strip_edges()
	var lower := picked.to_lower()
	if lower.begins_with("socks"):
		return {}
	if lower.begins_with("http://"):
		picked = picked.substr(7)
	elif lower.begins_with("https://"):
		picked = picked.substr(8)
	# Proxy credentials are not supported by Godot's HTTPRequest proxy API.
	var at := picked.rfind("@")
	if at >= 0:
		picked = picked.substr(at + 1)
	var slash := picked.find("/")
	if slash >= 0:
		picked = picked.substr(0, slash)
	picked = picked.strip_edges()
	if picked.is_empty():
		return {}

	var host := ""
	var port := 80
	if picked.begins_with("["):
		var close := picked.find("]")
		if close < 0:
			return {}
		host = picked.substr(1, close - 1).strip_edges()
		var rest := picked.substr(close + 1)
		if rest.begins_with(":"):
			var port_text := rest.substr(1)
			if not port_text.is_valid_int():
				return {}
			port = int(port_text)
		elif not rest.is_empty():
			return {}
	else:
		var colon := picked.rfind(":")
		if colon >= 0:
			host = picked.substr(0, colon).strip_edges()
			var port_text := picked.substr(colon + 1).strip_edges()
			if not port_text.is_valid_int():
				return {}
			port = int(port_text)
		else:
			host = picked
	if host.is_empty() or port <= 0 or port > 65535:
		return {}
	return {"host": host, "port": port}


## Reads "reg query ...\Internet Settings" output for ProxyEnable/ProxyServer.
static func parse_windows_proxy_output(output: String, scheme := "https") -> Dictionary:
	var enabled := false
	var server := ""
	for line in output.split("\n"):
		var parts := line.strip_edges().split(" ", false)
		if parts.size() < 3:
			continue
		var name := parts[0]
		var value := " ".join(parts.slice(2)).strip_edges()
		if name == "ProxyEnable":
			enabled = value.to_lower() in ["0x1", "1"]
		elif name == "ProxyServer":
			server = value
	if not enabled or server.is_empty():
		return {}
	return parse_proxy(server, scheme)


static func _tag_inner(xml: String, tag_name: String) -> String:
	var open := xml.find("<" + tag_name)
	if open < 0:
		return ""
	var open_end := xml.find(">", open)
	if open_end < 0:
		return ""
	var close := xml.find("</" + tag_name + ">", open_end)
	if close < 0:
		return ""
	return xml.substr(open_end + 1, close - open_end - 1)


static func _attribute(tag_text: String, attr: String) -> String:
	var needles: Array[String] = [" " + attr + "=\"", " " + attr + "='"]
	for needle: String in needles:
		var at := tag_text.find(needle)
		if at >= 0:
			var quote := needle.substr(needle.length() - 1)
			var from := at + needle.length()
			var to := tag_text.find(quote, from)
			if to >= 0:
				return tag_text.substr(from, to - from)
	return ""


static func _unescape_entities(text: String) -> String:
	var out := text.replace("&lt;", "<").replace("&gt;", ">")
	out = out.replace("&quot;", "\"").replace("&#39;", "'").replace("&#x27;", "'").replace("&apos;", "'")
	out = out.replace("&nbsp;", " ").replace("&#160;", " ").replace("&#8217;", "'")
	out = out.replace("&amp;", "&")
	return out
