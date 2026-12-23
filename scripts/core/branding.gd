class_name Branding
extends RefCounted

## Single source of truth for the game's public identity.
##
## This is an independently developed falling-block game. It is not affiliated
## with, sponsored by, or endorsed by any commercial publisher, including The
## Tetris Company. "Tetris" is a trademark of its owner and is deliberately not
## used as the product name.
##
## Renaming the game only requires editing the constants below plus the
## window/export configuration in project.godot.

const NAME := "blockblockgo"
const SUBTITLE := "FALLING-BLOCK ARCADE"
const FULL_NAME := "blockblockgo"
const TAGLINE := "STACK · SURVIVE · GO"
const VERSION := "1.3.0"
const VERSION_TAG := "v1.3.0"

## Update source: the public GitHub repository whose Releases page publishes
## blockblockgo updates. The update checker reads /releases/latest from here.
const GITHUB_OWNER := "trexcorcoran-design"
const GITHUB_REPO := "blockblock-go"

## Public release page template (used for "open download page" actions).
const RELEASES_URL := "https://github.com/%s/%s/releases/latest"

## Play-in-the-browser build hosted on GitHub Pages (published from the
## gh-pages branch of the same repository).
const WEB_URL := "https://%s.github.io/%s/" % [GITHUB_OWNER, GITHUB_REPO]

## Save file name kept from the previous title so upgrading players keep their
## settings, records and milestone progress.
const LEGACY_SAVE_PATH := "user://tetris_champions_save.json"

## Copyright / attribution line shown in footers and the credits screen.
const DISCLAIMER := "Independently developed. Not affiliated with or endorsed by The Tetris Company."

## Every playable mode, in menu order.
const MODES: Array[String] = ["champions", "classic", "impossible", "powerup"]

## Lines needed to win a run. Reaching the goal ends the run with a victory
## screen where the player records a name on the local leaderboard.
const WIN_LINES := {
	"champions": 150,
	"classic": 150,
	"impossible": 50,
	"powerup": 100,
}


static func releases_url() -> String:
	if GITHUB_OWNER.is_empty() or GITHUB_REPO.is_empty():
		return ""
	return RELEASES_URL % [GITHUB_OWNER, GITHUB_REPO]


static func update_check_configured() -> bool:
	return not (GITHUB_OWNER.is_empty() or GITHUB_REPO.is_empty())


## Human-readable label for a game mode id.
static func mode_name(mode: String) -> String:
	match mode:
		"champions":
			return "Champions Edition"
		"classic":
			return "Classic Edition"
		"impossible":
			return "Impossible Edition"
		"powerup":
			return "Power-Up Edition"
	return mode.capitalize()


## Short label used on tabs and buttons.
static func mode_short(mode: String) -> String:
	match mode:
		"champions":
			return "CHAMPIONS"
		"classic":
			return "CLASSIC"
		"impossible":
			return "IMPOSSIBLE"
		"powerup":
			return "POWER-UP"
	return mode.to_upper()


## Lines required to win the given mode. Zero means the mode has no goal.
static func win_lines(mode: String) -> int:
	return int(WIN_LINES.get(mode, 0))


## Accent colour that identifies a mode on tabs, cards and records.
static func mode_color(mode: String) -> Color:
	match mode:
		"classic":
			return Color("fbbf24")
		"impossible":
			return Color("f87171")
		"powerup":
			return Color("fb923c")
		"champions":
			return Color("38bdf8")
	return Color("94a3b8")
