class_name GameJoltConfig
extends RefCounted

## Game Jolt Game API credentials and score-table ids.
##
## ---------------------------------------------------------------------------
## FILL THESE IN AFTER CREATING THE GAME ON GAME JOLT
## ---------------------------------------------------------------------------
##  1. Register the game at https://gamejolt.com/dashboard (Games → Add Game).
##  2. Copy "Game ID" and "Private Key" from the game's API settings.
##  3. Create two score tables in the dashboard: one named "Champions" and one
##     named "Classic". Copy each table's id below.
##
## Until GAME_ID and PRIVATE_KEY are non-empty the game reports "online
## leaderboard not configured" and stays fully playable offline. It never
## invents online data.
##
## SECURITY: the private key is embedded in the downloadable client and can be
## extracted. It only authorises writes to THIS game's score tables and data
## store. It cannot make scores tamper-proof, and it does not grant access to
## any player's account. Do not treat it as a server secret.

const GAME_ID := ""
const PRIVATE_KEY := ""

## Score table ids from the Game Jolt dashboard. Leave empty to use the default
## table for both modes (not recommended — the modes are not comparable).
const TABLE_CHAMPIONS := ""
const TABLE_CLASSIC := ""

## How many online rows to request per fetch.
const FETCH_LIMIT := 50


static func configured() -> bool:
	return not GAME_ID.is_empty() and not PRIVATE_KEY.is_empty()


static func table_for(mode: String) -> String:
	match mode:
		"champions":
			return TABLE_CHAMPIONS
		"classic":
			return TABLE_CLASSIC
	return ""
