-- Wiring: SavedVariables, game events (debounced, never refreshed in combat) and slash commands.
local ADDON, ns = ...

local frame = CreateFrame("Frame")
local queued, deferred, dungeon

-- One chat line on entering a dungeon that still counts toward a Spelunker challenge.
local function DungeonReminder()
	local name = ns.API.Instance()
	if name == dungeon then return end
	dungeon = name
	if not (name and ns.db.settings.dungeons) then return end
	local by, order = {}, {}
	for _, step in ipairs(ns.Recommend.Dungeon(name)) do
		local s = step.s
		if not by[s] then by[s], order[#order + 1] = {}, s end
		table.insert(by[s], step.text)
	end
	for _, s in ipairs(order) do
		ns.Print(("%s counts toward %s: defeat the final boss."):format(table.concat(by[s], ", "), s.name))
	end
end

local function Refresh()
	queued = false
	if InCombatLockdown() then
		deferred = true -- wait for PLAYER_REGEN_ENABLED
	elseif ns.db then
		ns.Progress.Refresh()
		DungeonReminder()
	end
end

-- CRITERIA_UPDATE arrives in bursts; one refresh a second is plenty.
local function Queue()
	if not queued then
		queued = true
		C_Timer.After(1, Refresh)
	end
end

frame:SetScript("OnEvent", function(_, event, arg)
	if event == "ADDON_LOADED" then
		if arg == ADDON then
			LegacyPathDB = ns.Migrate(LegacyPathDB)
			ns.db = LegacyPathDB
			ns.Fire("READY")
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if deferred then
			deferred = false
			Queue()
		end
	else
		if event == "PLAYER_ENTERING_WORLD" and arg then ns.Progress.login = true end -- arg: isInitialLogin
		Queue()
	end
end)
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP",
	"ACHIEVEMENT_EARNED", "CRITERIA_UPDATE", "RECEIVED_ACHIEVEMENT_LIST", "ZONE_CHANGED_NEW_AREA",
	"SKILL_LINES_CHANGED", "TRAIT_CONFIG_UPDATED", "TRAIT_TREE_CURRENCY_INFO_UPDATED" }) do -- trait events: points spent or refunded
	pcall(frame.RegisterEvent, frame, event) -- an event this client lacks is skipped, not an error
end

ns.On("COMPLETED", function(s)
	if ns.db.settings.notify then
		ns.Print(("Legacy Challenge complete: %s (+1 Legacy Point)%s"):format(s.name, ns.Planner.IsPinned(s.id) and " - it was on your plan" or ""))
	end
end)

SLASH_LEGACYPATH1, SLASH_LEGACYPATH2 = "/legacypath", "/lp"
SlashCmdList.LEGACYPATH = function(msg)
	local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
	if cmd == "" then
		ns.UI.Toggle()
	elseif cmd == "next" then
		for i, r in ipairs(ns.Recommend.List(3)) do
			ns.Print(("%d. %s - %s (%s)"):format(i, r.s.name, r.remaining, r.why))
		end
	elseif cmd == "scale" and tonumber(arg) then
		ns.UI.SetScale(tonumber(arg))
	elseif cmd == "minimap" then
		ns.db.settings.minimap = not ns.db.settings.minimap
		ns.Fire("SETTINGS")
		ns.Fire("CHANGED")
	elseif cmd == "points" then
		local points = ns.Progress.points
		if points and points.available > 0 then
			ns.Fire("UNSPENT", points.available)
		else
			ns.Print(points and "No unspent Legacy Points on this character." or "The game reports no Legacy Points for this character yet.")
		end
	elseif cmd == "reset" then
		ns.UI.ResetPosition()
	else
		ns.Print("/lp - open or close | /lp next - top 3 next steps | /lp scale 0.6-1.6 | /lp minimap | /lp points - show the unspent points reminder | /lp reset - recentre the window")
	end
end

function LegacyPath_OnAddonCompartmentClick()
	ns.UI.Toggle()
end
