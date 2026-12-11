-- Zaibeocuto x Traianimeirl HUB | Unified Build v6.05 (Anti-Fling 100k-Stud Ocean Launch Fix: Strip Foreign Skill BodyMovers + Pre-Physics Combat Anchor + Void Mob Filter + Massless Hitbox + Safe Hover LookAt)
local function _vn(s)
	return (string.gsub(s, "~(%x%x)", function(h)
		return string.char(tonumber(h, 16))
	end))
end
local WEAPON_NONE_TEXT = _vn("None (Tay kh~C3~B4ng)")
local RAID_STATUS_FMT = _vn("[RAID:%s] %s%s | V:%d\nM~E1~BB~A5c ti~C3~AAu: %s | Qu~C3~A1i: %d (#%d) | W:%d L:%d\n[%s] %s | %s (M1:%d Sk:%d)\nHaki: Buso %s | Ken: %s")
local BOSS_STATUS_FMT = _vn("[BOSS] %s%s | Gi~E1~BA~BFt: %d\nM~E1~BB~A5c ti~C3~AAu: %s (%.1f) | S~E1~BB~91ng: %d\nTimer: Sea %s | DK %s | Evt %s%s\n[%s] %s | %s (M1:%d Sk:%d)\nHaki: Buso %s | Ken: %s")
local BOSS_WAIT_TEXT = _vn("Ch~E1~BB~9D Boss xu~E1~BA~A5t hi~E1~BB~87n...")
local SEA2_STATUS_FMT = _vn("[SEA 2] %s%s | Lv.%d | Map: %s\nM~E1~BB~A5c ti~C3~AAu: %s (%.1f) | Qu~C3~A1i: %d\n[%s] %s | %s (M1:%d Sk:%d)\nHaki: Buso %s | Ken: %s")
local SEA2_MAP_YES = _vn("C~C3~93")
local SEA2_MAP_NO = _vn("CH~C6~AFA")

local env = (type(getgenv) == "function" and getgenv()) or _G
if type(env.StopNavController) == "function" then
	pcall(env.StopNavController)
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CoreGui = game:GetService("CoreGui")
local StarterGui = game:GetService("StarterGui")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")

local VirtualInputManager = nil
pcall(function()
	VirtualInputManager = game:GetService("VirtualInputManager")
end)

local VirtualUser = nil
pcall(function()
	VirtualUser = game:GetService("VirtualUser")
end)

local function cleanupOldGui()
	local containers = { CoreGui }
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and typeof(h) == "Instance" then
			table.insert(containers, h)
		end
	end
	local lp = Players.LocalPlayer
	if lp and lp:FindFirstChild("PlayerGui") then
		table.insert(containers, lp.PlayerGui)
	end
	for _, parent in ipairs(containers) do
		pcall(function()
			for _, child in ipairs(parent:GetChildren()) do
				if child.Name == "NavControllerGui" then
					child:Destroy()
				end
			end
		end)
	end
end
cleanupOldGui()

-- ============================================================================
-- MODULE 1: RemoteResolver
-- ============================================================================
local RemoteResolver = {
	Cache = {},
}

function RemoteResolver.Get(dotPath)
	local cached = RemoteResolver.Cache[dotPath]
	if cached and cached.Parent then
		return cached
	end
	local current = ReplicatedStorage
	for segment in string.gmatch(dotPath, "[^%.]+") do
		current = current and current:FindFirstChild(segment)
		if not current then
			return nil
		end
	end
	RemoteResolver.Cache[dotPath] = current
	return current
end

-- ============================================================================
-- MODULE 2: ActionDispatcher (Leak-Free InFlight + Mouse/Cam AimLock + Hybrid)
-- ============================================================================
local ActionDispatcher = {
	Config = {
		NormalCooldown = 0.14,
		FastCooldown = 0.09,
		SkillCooldown = 0.65,
		AbilityKeys = { "Z", "X", "C", "V" },
		M1PerSkill = 5,
		WeaponMode = "Auto", -- "Auto" | "Melee" | "Sword" | "Fruit"
		MaxM1InFlight = 12,
		InvokeTimeout = 1.2,
		SkillKeyHybrid = true,
		SkillKeyHoldDuration = 0.10,
		SwordTips = { "sword", "weapon", "katana", "blade", "scythe", "trident", "spear", "axe", "hammer", "dagger", "cutlass", "staff", "gun", "rifle", "bow" },
		FruitTips = { "fruit", "devil", "blox", "ability", "power", "df" },
		MeleeTips = { "melee", "combat", "fighting", "style", "martial", "fist", "karate", "leg" },
	},
	State = {
		SkillBusy = false,
		PauseM1Until = 0,
		LockTargetUntil = 0,
		AimTargetPart = nil,
		AimLockUntil = 0,
		MouseHooked = false,
		LastFired = 0,
		LastSkillFired = 0,
		M1Count = 0,
		AbilityIndex = 1,
		M1InFlight = 0,
		SkillInFlight = 0,
		TotalCalls = 0,
		TotalErrors = 0,
		LastAction = "READY",
		DetectedWeapon = "None",
		DetectedPrefix = "FS",
		ActiveTool = nil,
		LastEquippedKind = nil,
		PendingSwapEquip = nil,
		LastSwapAt = 0,
		ToolCache = setmetatable({}, { __mode = "k" }),
		WeaponFormatCache = {},
		SkillSlotCache = {},
		LastSkillSlotScan = -10,
		SkillCacheBypassUntil = 0,
		WatcherConns = {},
		Destroyed = false,
	},
}

env.ActionDispatcherAimState = env.ActionDispatcherAimState or {
	AimTargetPart = nil,
	AimLockUntil = 0,
	Destroyed = false,
}

function ActionDispatcher.SyncSharedAimState()
	local shared = env.ActionDispatcherAimState
	if shared then
		shared.AimTargetPart = ActionDispatcher.State.AimTargetPart
		shared.AimLockUntil = ActionDispatcher.State.AimLockUntil
		shared.Destroyed = ActionDispatcher.State.Destroyed
	end
end

function ActionDispatcher.ClearAimLock()
	ActionDispatcher.State.AimTargetPart = nil
	ActionDispatcher.State.AimLockUntil = 0
	ActionDispatcher.SyncSharedAimState()
end

function ActionDispatcher.InitMouseAimHook(player)
	if env.NavControllerMouseHookInstalled then
		ActionDispatcher.State.MouseHooked = true
		return true
	end
	if type(hookmetamethod) ~= "function" or type(checkcaller) ~= "function" then
		return false
	end
	local mouse = player and player:GetMouse()
	if not mouse then
		return false
	end

	local ok = pcall(function()
		local oldIndex
		oldIndex = hookmetamethod(game, "__index", function(self, key)
			if self == mouse and not checkcaller() then
				local shared = env.ActionDispatcherAimState
				if shared and not shared.Destroyed and os.clock() < (shared.AimLockUntil or 0) then
					local part = shared.AimTargetPart
					if part and part.Parent then
						if key == "Hit" then
							return CFrame.new(part.Position)
						elseif key == "Target" then
							return part
						elseif key == "UnitRay" then
							local cam = workspace.CurrentCamera
							local camPos = cam and cam.CFrame.Position or (part.Position + Vector3.new(0, 10, 0))
							local dir = part.Position - camPos
							if dir.Magnitude > 0.001 then
								return Ray.new(camPos, dir.Unit)
							end
						end
					end
				end
			end
			return oldIndex(self, key)
		end)
	end)

	if ok then
		env.NavControllerMouseHookInstalled = true
		ActionDispatcher.State.MouseHooked = true
		return true
	end
	return false
end

local KIND_TO_PREFIX = {
	Melee = "FS",
	Sword = "SW",
	Fruit = "DF",
}

local FALLBACK_KEYS_BY_KIND = {
	Sword = { "Z", "X" },
	Melee = { "Z", "X", "C", "V" },
	Fruit = { "Z", "X", "C", "V" },
}

local KEYCODE_MAP = {
	Z = Enum.KeyCode.Z,
	X = Enum.KeyCode.X,
	C = Enum.KeyCode.C,
	V = Enum.KeyCode.V,
}

local function trimStr(s)
	local res = string.gsub(tostring(s or ""), "^%s*(.-)%s*$", "%1")
	return res
end

local function normalizeKey(s)
	local cleaned = string.gsub(tostring(s or ""), "[%s_%-%p]+", "")
	return string.lower(cleaned)
end

local _instIdMap = setmetatable({}, { __mode = "k" })
local _instIdSeq = 0
local function safeInstanceId(inst)
	if inst == nil then
		return 0
	end
	local id = _instIdMap[inst]
	if not id then
		_instIdSeq = _instIdSeq + 1
		id = _instIdSeq
		_instIdMap[inst] = id
	end
	return id
end

local function matchesAny(text, patterns)
	for _, pattern in ipairs(patterns) do
		if string.find(text, pattern, 1, true) then
			return true
		end
	end
	return false
end

local function kindFromTagString(raw)
	local low = string.lower(tostring(raw or ""))
	if low == "" then
		return nil
	end
	if string.find(low, "^df_") or low == "df" or matchesAny(low, ActionDispatcher.Config.FruitTips) then
		return "Fruit"
	end
	if string.find(low, "^sw_") or low == "sw" or matchesAny(low, ActionDispatcher.Config.SwordTips) then
		return "Sword"
	end
	if string.find(low, "^fs_") or low == "fs" or matchesAny(low, ActionDispatcher.Config.MeleeTips) then
		return "Melee"
	end
	return nil
end

function ActionDispatcher.ReadPlayerWeaponStats(player)
	local info = {
		Sword = nil,
		Fruit = nil,
		Melee = nil,
	}
	if not player then
		return info
	end

	local function inspectValue(name, val)
		if type(val) ~= "string" then
			return
		end
		local cleaned = trimStr(val)
		if cleaned == "" or string.lower(cleaned) == "none" then
			return
		end
		local lowName = string.lower(name)
		if string.find(lowName, "sword", 1, true) or string.find(lowName, "weapon", 1, true) then
			info.Sword = cleaned
		elseif string.find(lowName, "fruit", 1, true) or lowName == "df" or string.find(lowName, "dfname", 1, true) or string.find(lowName, "devilfruit", 1, true) then
			info.Fruit = cleaned
		elseif string.find(lowName, "fight", 1, true) or string.find(lowName, "melee", 1, true) or string.find(lowName, "style", 1, true) or lowName == "fs" or string.find(lowName, "fsname", 1, true) then
			info.Melee = cleaned
		end
	end

	for attrName, val in pairs(player:GetAttributes()) do
		inspectValue(attrName, val)
	end

	local folders = {}
	for _, fname in ipairs({ "PlayerStats", "Data", "Stats" }) do
		local f = player:FindFirstChild(fname)
		if f then
			table.insert(folders, f)
		end
	end
	for _, folder in ipairs(folders) do
		if folder then
			for _, desc in ipairs(folder:GetDescendants()) do
				if desc:IsA("StringValue") then
					inspectValue(desc.Name, desc.Value)
				end
			end
		end
	end

	return info
end

function ActionDispatcher.InspectToolMetadata(tool)
	for attrName, val in pairs(tool:GetAttributes()) do
		if type(val) == "string" then
			local upperVal = string.upper(val)
			local explicitPrefix = string.match(upperVal, "^(FS|SW|DF)_")
			if explicitPrefix then
				local kind = (explicitPrefix == "DF" and "Fruit") or (explicitPrefix == "SW" and "Sword") or "Melee"
				return kind, explicitPrefix
			end
			local lowAttr = string.lower(attrName)
			if string.find(lowAttr, "type", 1, true) or string.find(lowAttr, "kind", 1, true) or string.find(lowAttr, "class", 1, true) or string.find(lowAttr, "cat", 1, true) then
				local k = kindFromTagString(val)
				if k then
					return k, KIND_TO_PREFIX[k]
				end
			end
		end
	end

	for _, desc in ipairs(tool:GetDescendants()) do
		local upperName = string.upper(desc.Name)
		local namePrefix = string.match(upperName, "^(FS|SW|DF)_")
		if namePrefix then
			local kind = (namePrefix == "DF" and "Fruit") or (namePrefix == "SW" and "Sword") or "Melee"
			return kind, namePrefix
		end
		if desc:IsA("StringValue") then
			local valStr = tostring(desc.Value or "")
			local valPrefix = string.match(string.upper(valStr), "^(FS|SW|DF)_")
			if valPrefix then
				local kind = (valPrefix == "DF" and "Fruit") or (valPrefix == "SW" and "Sword") or "Melee"
				return kind, valPrefix
			end
			local lowName = string.lower(desc.Name)
			if string.find(lowName, "type", 1, true) or string.find(lowName, "kind", 1, true) or string.find(lowName, "cat", 1, true) or string.find(lowName, "class", 1, true) then
				local k = kindFromTagString(valStr)
				if k then
					return k, KIND_TO_PREFIX[k]
				end
			end
		end
	end

	return nil, nil
end

function ActionDispatcher.ClassifyTool(tool, player)
	if not tool or not tool:IsA("Tool") then
		return "Melee", "FS"
	end

	local cached = ActionDispatcher.State.ToolCache[tool]
	if cached then
		return cached.Kind, cached.Prefix
	end

	local kind, prefix = nil, nil

	if player then
		local stats = ActionDispatcher.ReadPlayerWeaponStats(player)
		local toolKey = normalizeKey(tool.Name)
		if stats.Sword and normalizeKey(stats.Sword) == toolKey then
			kind, prefix = "Sword", "SW"
		elseif stats.Fruit and normalizeKey(stats.Fruit) == toolKey then
			kind, prefix = "Fruit", "DF"
		elseif stats.Melee and normalizeKey(stats.Melee) == toolKey then
			kind, prefix = "Melee", "FS"
		end
	end

	if not kind then
		kind, prefix = ActionDispatcher.InspectToolMetadata(tool)
	end

	if not kind then
		local tip = string.lower(tool.ToolTip or "")
		local name = string.lower(tool.Name or "")
		local fromTip = kindFromTagString(tip)
		if fromTip then
			kind = fromTip
		elseif matchesAny(name, { "fruit", "love", "flame", "ice", "light", "magma", "dough", "dragon", "phoenix", "quake", "dark", "rumble", "buddha", "venom", "shadow", "control", "spirit", "leopard", "kitsune", "gate", "snow", "gravity", "op", "toy", "magnet", "gas", "sand", "smoke", "bomb", "spike", "spin", "paw", "string", "gold", "soul", "giraffe", "wolf", "allosaurus", "spinosaurus", "brachiosaurus", "mammoth" }) then
			kind = "Fruit"
		elseif matchesAny(name, { "sword", "katana", "cutlass", "pipe", "bisento", "trident", "pole", "saber", "yami", "muramasa", "shark", "blade", "scythe", "anchor", "spear", "dagger", "axe", "hammer", "staff", "wand", "kioru", "authentic", "acroscythe", "longaevus", "phoenixblade", "nightblade", "hellsword", "soulcane", "jitte", "yoru", "shisui", "wando", "saddi", "rengoku", "tushita", "yama", "cdk", "ttk", "enma" }) then
			kind = "Sword"
		elseif matchesAny(name, { "combat", "leg", "karate", "electro", "claw", "cyborg", "step", "boxing", "kung", "fist", "brawler", "talon", "dragonclaw", "waterstyle", "darkleg" }) then
			kind = "Melee"
		else
			local handle = tool:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") and handle.Transparency < 1 then
				kind = "Sword"
			else
				kind = "Melee"
			end
		end
		prefix = KIND_TO_PREFIX[kind] or "FS"
	end

	ActionDispatcher.State.ToolCache[tool] = {
		Kind = kind,
		Prefix = prefix,
	}
	return kind, prefix
end

function ActionDispatcher.InvalidateCache()
	table.clear(ActionDispatcher.State.ToolCache)
end

function ActionDispatcher.GetAllTools(player, character)
	local list = {}
	local seen = {}
	local equipped = character and character:FindFirstChildOfClass("Tool")
	if equipped then
		seen[equipped] = true
		table.insert(list, equipped)
	end
	local backpack = player and player:FindFirstChild("Backpack")
	if backpack then
		for _, item in ipairs(backpack:GetChildren()) do
			if item:IsA("Tool") and not seen[item] then
				seen[item] = true
				table.insert(list, item)
			end
		end
	end
	return list
end

function ActionDispatcher.FindToolByKind(player, character, desiredKind)
	for _, tool in ipairs(ActionDispatcher.GetAllTools(player, character)) do
		local kind = ActionDispatcher.ClassifyTool(tool, player)
		if kind == desiredKind then
			return tool
		end
	end
	return nil
end

function ActionDispatcher.SyncActiveWeaponInfo(player, character)
	local state = ActionDispatcher.State
	local tool = character and character:FindFirstChildOfClass("Tool")
	if tool then
		local kind, prefix = ActionDispatcher.ClassifyTool(tool, player)
		state.ActiveTool = tool
		state.LastEquippedKind = kind
		state.DetectedWeapon = tool.Name
		state.DetectedPrefix = prefix
		return tool, kind, prefix
	end
	state.ActiveTool = nil
	state.DetectedWeapon = WEAPON_NONE_TEXT
	state.DetectedPrefix = "FS"
	return nil, "Melee", "FS"
end

function ActionDispatcher.EnsureEquipped(player, character)
	if not player or not character then
		return nil
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil
	end

	local state = ActionDispatcher.State
	local mode = ActionDispatcher.Config.WeaponMode
	local equipped = character:FindFirstChildOfClass("Tool")

	if mode == "Auto" then
		if equipped then
			ActionDispatcher.SyncActiveWeaponInfo(player, character)
			state.PendingSwapEquip = nil
			return equipped
		end

		local swapTool = state.PendingSwapEquip
		if swapTool and swapTool.Parent == player:FindFirstChild("Backpack") then
			pcall(hum.EquipTool, hum, swapTool)
			state.PendingSwapEquip = nil
			return character:FindFirstChildOfClass("Tool") or swapTool
		end

		if state.LastEquippedKind and (os.clock() - state.LastSwapAt) <= 4 then
			local replacement = ActionDispatcher.FindToolByKind(player, character, state.LastEquippedKind)
			if replacement then
				pcall(hum.EquipTool, hum, replacement)
				return character:FindFirstChildOfClass("Tool") or replacement
			end
		end

		ActionDispatcher.SyncActiveWeaponInfo(player, character)
		return nil
	end

	if equipped then
		local curKind = ActionDispatcher.ClassifyTool(equipped, player)
		if curKind == mode then
			ActionDispatcher.SyncActiveWeaponInfo(player, character)
			return equipped
		end
	end

	local targetTool = ActionDispatcher.FindToolByKind(player, character, mode)
	if targetTool and targetTool.Parent ~= character then
		pcall(hum.EquipTool, hum, targetTool)
		ActionDispatcher.SyncActiveWeaponInfo(player, character)
		return targetTool
	end

	ActionDispatcher.SyncActiveWeaponInfo(player, character)
	return equipped
end

function ActionDispatcher.BindInventoryWatcher(player)
	ActionDispatcher.ClearWatchers()
	if not player then
		return
	end

	local state = ActionDispatcher.State
	local function track(conn)
		table.insert(state.WatcherConns, conn)
	end

	local function onToolChangedInBackpack(child, added)
		if not child or not child:IsA("Tool") then
			return
		end
		ActionDispatcher.InvalidateCache()
		if added then
			local kind = ActionDispatcher.ClassifyTool(child, player)
			state.LastSwapAt = os.clock()
			local char = player.Character
			local curEquipped = char and char:FindFirstChildOfClass("Tool")
			if not curEquipped and (state.LastEquippedKind == kind or ActionDispatcher.Config.WeaponMode == kind) then
				state.PendingSwapEquip = child
			elseif ActionDispatcher.Config.WeaponMode == "Auto" and not curEquipped and (os.clock() - state.LastSwapAt) < 1.5 then
				state.PendingSwapEquip = child
			end
		end
		ActionDispatcher.SyncActiveWeaponInfo(player, player.Character)
	end

	local function bindBackpack(bp)
		if not bp then
			return
		end
		track(bp.ChildAdded:Connect(function(c) onToolChangedInBackpack(c, true) end))
		track(bp.ChildRemoved:Connect(function(c) onToolChangedInBackpack(c, false) end))
	end

	local function bindCharacter(char)
		if not char then
			return
		end
		ActionDispatcher.InvalidateCache()
		track(char.ChildAdded:Connect(function(c)
			if c:IsA("Tool") then
				ActionDispatcher.InvalidateCache()
				ActionDispatcher.SyncActiveWeaponInfo(player, char)
			end
		end))
		track(char.ChildRemoved:Connect(function(c)
			if c:IsA("Tool") then
				local oldKind = ActionDispatcher.State.ToolCache[c] and ActionDispatcher.State.ToolCache[c].Kind or state.LastEquippedKind
				if oldKind then
					state.LastEquippedKind = oldKind
				end
				state.LastSwapAt = os.clock()
				ActionDispatcher.SyncActiveWeaponInfo(player, char)
			end
		end))
		ActionDispatcher.SyncActiveWeaponInfo(player, char)
	end

	local function bindStatFolder(folder)
		if not folder then
			return
		end
		for _, desc in ipairs(folder:GetDescendants()) do
			if desc:IsA("StringValue") then
				track(desc.Changed:Connect(function()
					ActionDispatcher.InvalidateCache()
					state.LastSwapAt = os.clock()
					ActionDispatcher.SyncActiveWeaponInfo(player, player.Character)
				end))
			end
		end
		track(folder.DescendantAdded:Connect(function(desc)
			if desc:IsA("StringValue") then
				ActionDispatcher.InvalidateCache()
				track(desc.Changed:Connect(function()
					ActionDispatcher.InvalidateCache()
					state.LastSwapAt = os.clock()
					ActionDispatcher.SyncActiveWeaponInfo(player, player.Character)
				end))
			end
		end))
	end

	bindBackpack(player:FindFirstChild("Backpack"))
	bindCharacter(player.Character)
	bindStatFolder(player:FindFirstChild("PlayerStats"))
	bindStatFolder(player:FindFirstChild("Data"))

	track(player.ChildAdded:Connect(function(child)
		if child.Name == "Backpack" then
			bindBackpack(child)
		elseif child.Name == "PlayerStats" or child.Name == "Data" then
			bindStatFolder(child)
		end
	end))
	track(player.CharacterAdded:Connect(function(newChar)
		bindCharacter(newChar)
	end))
end

function ActionDispatcher.ClearWatchers()
	for _, conn in ipairs(ActionDispatcher.State.WatcherConns) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(ActionDispatcher.State.WatcherConns)
end

function ActionDispatcher.BuildActionCandidates(player, character, suffix)
	suffix = tostring(suffix)
	local tool = character and character:FindFirstChildOfClass("Tool")
	if not tool then
		return {
			{ Action = "FS_None_" .. suffix, CacheKey = nil, Format = "raw" },
		}
	end

	local rawName = trimStr(tool.Name)
	local noSpaceName = string.gsub(rawName, "%s+", "")
	local kind, prefix = ActionDispatcher.ClassifyTool(tool, player)
	if kind == "Melee" and (string.lower(noSpaceName) == "combat" or string.lower(noSpaceName) == "none" or rawName == "") then
		return {
			{ Action = "FS_None_" .. suffix, CacheKey = nil, Format = "raw" },
		}
	end

	local rawAction = prefix .. "_" .. rawName .. "_" .. suffix
	if rawName == noSpaceName then
		return {
			{ Action = rawAction, CacheKey = nil, Format = "raw" },
		}
	end

	local noSpaceAction = prefix .. "_" .. noSpaceName .. "_" .. suffix
	local cacheKey = prefix .. ":" .. rawName
	local learned = ActionDispatcher.State.WeaponFormatCache[cacheKey]
	if learned == "raw" then
		return {
			{ Action = rawAction, CacheKey = cacheKey, Format = "raw" },
		}
	elseif learned == "nospace" then
		return {
			{ Action = noSpaceAction, CacheKey = cacheKey, Format = "nospace" },
		}
	end

	return {
		{ Action = rawAction, CacheKey = cacheKey, Format = "raw" },
		{ Action = noSpaceAction, CacheKey = cacheKey, Format = "nospace" },
	}
end

function ActionDispatcher.BuildActionString(player, character, suffix)
	local candidates = ActionDispatcher.BuildActionCandidates(player, character, suffix)
	return candidates[1] and candidates[1].Action or ("FS_None_" .. tostring(suffix))
end

local function isGuiChainVisible(obj)
	local cur = obj
	while cur do
		if cur:IsA("ScreenGui") then
			return cur.Enabled
		end
		if cur:IsA("GuiObject") and not cur.Visible then
			return false
		end
		cur = cur.Parent
	end
	return false
end

local function isSkillSlotOnCooldown(slotObj)
	for _, attrName in ipairs({ "Cooldown", "OnCooldown", "Cooling", "Locked", "Disabled" }) do
		local val = slotObj:GetAttribute(attrName)
		if val == true or (type(val) == "number" and val > 0) then
			return true
		end
	end

	local slotAbs = slotObj.AbsoluteSize
	local slotW = math.max(1, slotAbs.X)
	local slotH = math.max(1, slotAbs.Y)

	for _, desc in ipairs(slotObj:GetDescendants()) do
		if desc:IsA("GuiObject") and desc.Visible then
			local lowName = string.lower(desc.Name)
			if string.find(lowName, "cooldown", 1, true)
				or lowName == "cd"
				or string.find(lowName, "lock", 1, true)
			then
				-- Require BOTH X and Y pixel size >= 6 so collapsed 0-height bars like UDim2.new(1,0,0,0) NEVER false-trigger!
				local dAbs = desc.AbsoluteSize
				if dAbs.X >= 6 and dAbs.Y >= 6 then
					local ratioX = dAbs.X / slotW
					local ratioY = dAbs.Y / slotH
					local opaque = (desc.BackgroundTransparency < 0.88)
						or ((desc:IsA("ImageLabel") or desc:IsA("ImageButton")) and desc.ImageTransparency < 0.88)
					if opaque and ratioX > 0.12 and ratioY > 0.12 then
						return true
					end
				end
			end
			if desc:IsA("TextLabel") then
				local txt = trimStr(desc.Text)
				if string.match(txt, "^%d+%.?%d*s?$") then
					local num = tonumber(string.match(txt, "^(%d+%.?%d*)"))
					if num and num > 0 then
						return true
					end
				end
			end
		elseif (desc:IsA("NumberValue") or desc:IsA("IntValue")) then
			local lowName = string.lower(desc.Name)
			if string.find(lowName, "cooldown", 1, true) or lowName == "cd" then
				if desc.Value > 0 then
					return true
				end
			end
		elseif desc:IsA("BoolValue") then
			local lowName = string.lower(desc.Name)
			if (string.find(lowName, "cooldown", 1, true) or string.find(lowName, "lock", 1, true)) and desc.Value then
				return true
			end
		end
	end

	return false
end

function ActionDispatcher.GetReadyAbilityKeys(player, character)
	local tool = character and character:FindFirstChildOfClass("Tool")
	local kind = ActionDispatcher.ClassifyTool(tool, player)
	local fallback = FALLBACK_KEYS_BY_KIND[kind] or ActionDispatcher.Config.AbilityKeys

	local state = ActionDispatcher.State
	local now = os.clock()
	if now < (state.SkillCacheBypassUntil or 0) then
		return fallback
	end

	local pGui = player and player:FindFirstChild("PlayerGui")
	if not pGui then
		return fallback
	end

	local cache = state.SkillSlotCache
	local validCount = 0
	for k, slotObj in pairs(cache) do
		if slotObj and slotObj.Parent and isGuiChainVisible(slotObj) then
			validCount = validCount + 1
		else
			cache[k] = nil
		end
	end

	if validCount < 2 and (now - (state.LastSkillSlotScan or -10)) >= 6.0 then
		state.LastSkillSlotScan = now
		table.clear(cache)
		validCount = 0

		local allowedSet = { Z = true, X = true, C = true, V = true }
		-- Group discovered skill slots by their parent container so random single letters in MainGui are rejected
		local groupMap = {}

		local function recordCandidate(matchedKey, targetSlot)
			local groupRoot = targetSlot.Parent
			if not groupRoot then
				return
			end
			local grp = groupMap[groupRoot]
			if not grp then
				grp = { Count = 0, Slots = {} }
				groupMap[groupRoot] = grp
			end
			if not grp.Slots[matchedKey] then
				grp.Slots[matchedKey] = targetSlot
				grp.Count = grp.Count + 1
			end
		end

		local function walkVisibleGui(obj)
			for _, child in ipairs(obj:GetChildren()) do
				if child:IsA("GuiObject") and child.Visible then
					local matchedKey = nil
					local targetSlot = child
					local objKey = string.upper(trimStr(child.Name))
					if allowedSet[objKey] then
						matchedKey = objKey
					else
						local prefixMatch = string.match(objKey, "^SKILL([ZXCV])$") or string.match(objKey, "^KEY([ZXCV])$")
						if prefixMatch then
							matchedKey = prefixMatch
						end
					end

					if not matchedKey and (child:IsA("TextLabel") or child:IsA("TextButton")) then
						local txtKey = string.upper(trimStr(child.Text))
						if allowedSet[txtKey] then
							local container = child.Parent
							if container and container:IsA("GuiObject") and container.AbsoluteSize.X >= 24 and container.AbsoluteSize.X <= 160 then
								matchedKey = txtKey
								targetSlot = container
							end
						end
					end

					if matchedKey then
						recordCandidate(matchedKey, targetSlot)
					end
					walkVisibleGui(child)
				end
			end
		end

		for _, gui in ipairs(pGui:GetChildren()) do
			if gui:IsA("ScreenGui") and gui.Name ~= "NavControllerGui" and gui.Enabled then
				local gLow = string.lower(gui.Name)
				local isSkillGui = string.find(gLow, "skill", 1, true) ~= nil
					or string.find(gLow, "ability", 1, true) ~= nil
					or string.find(gLow, "combat", 1, true) ~= nil
					or string.find(gLow, "main", 1, true) ~= nil
					or string.find(gLow, "hud", 1, true) ~= nil
				if isSkillGui then
					walkVisibleGui(gui)
				end
			end
		end

		local bestGrp = nil
		for _, grp in pairs(groupMap) do
			if grp.Count >= 2 and (not bestGrp or grp.Count > bestGrp.Count) then
				bestGrp = grp
			end
		end
		if bestGrp then
			for k, slotObj in pairs(bestGrp.Slots) do
				cache[k] = slotObj
				validCount = validCount + 1
			end
		end
	end

	if validCount >= 2 then
		local readyList = {}
		for _, key in ipairs(fallback) do
			local slotObj = cache[key]
			if slotObj and slotObj.Parent and not isSkillSlotOnCooldown(slotObj) then
				table.insert(readyList, key)
			end
		end
		if #readyList > 0 then
			return readyList
		end
		-- Anti-starvation fallback: if GUI cooldown scan blocks all skills for >= 2.2s (common on MuMu/PC), bypass GUI cache and cycle directly!
		if (now - (state.LastSkillFired or 0)) >= 2.2 then
			table.clear(cache)
			state.SkillCacheBypassUntil = now + 20.0
			return fallback
		end
		return readyList
	end

	return fallback
end

function ActionDispatcher.SendHybridKey(key, targetPart)
	if not ActionDispatcher.Config.SkillKeyHybrid then
		return false
	end
	local keyCode = KEYCODE_MAP[string.upper(tostring(key))]
	if not keyCode then
		return false
	end

	local holdDur = ActionDispatcher.Config.SkillKeyHoldDuration or 0.10
	local useCamFallback = not ActionDispatcher.State.MouseHooked

	task.spawn(function()
		local cam = workspace.CurrentCamera
		local savedCamType = nil
		local savedCamCf = nil
		local camConn = nil

		if useCamFallback and cam and targetPart and targetPart.Parent then
			savedCamType = cam.CameraType
			savedCamCf = cam.CFrame
			pcall(function()
				cam.CameraType = Enum.CameraType.Scriptable
			end)
			camConn = RunService.RenderStepped:Connect(function()
				if targetPart and targetPart.Parent and os.clock() < ActionDispatcher.State.AimLockUntil then
					local cPos = cam.CFrame.Position
					if (targetPart.Position - cPos).Magnitude > 0.05 then
						cam.CFrame = CFrame.lookAt(cPos, targetPart.Position)
					end
				end
			end)
		end

		if VirtualInputManager then
			pcall(function()
				VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
				task.wait(holdDur)
				VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
			end)
		else
			local slotObj = ActionDispatcher.State.SkillSlotCache[string.upper(tostring(key))]
			if slotObj and slotObj.Parent and type(firesignal) == "function" then
				local btn = slotObj:IsA("GuiButton") and slotObj or slotObj:FindFirstChildWhichIsA("GuiButton", true)
				if btn then
					pcall(firesignal, btn.Activated)
					pcall(firesignal, btn.MouseButton1Click)
				end
			end
			task.wait(holdDur)
		end

		if useCamFallback then
			local remain = ActionDispatcher.State.AimLockUntil - os.clock()
			if remain > 0 and remain < 0.25 then
				task.wait(remain)
			end
			if camConn then
				camConn:Disconnect()
			end
			if cam and savedCamType then
				pcall(function()
					cam.CameraType = savedCamType
					if savedCamCf then
						cam.CFrame = savedCamCf
					end
				end)
			end
		end
	end)

	return VirtualInputManager ~= nil
end

function ActionDispatcher.BuildAimCFrame(originPos, targetPos)
	local tPos = (typeof(targetPos) == "Vector3") and targetPos or Vector3.new(0, 0, 0)
	if typeof(originPos) == "Vector3" then
		local delta = tPos - originPos
		if delta.Magnitude > 0.05 then
			local dir = delta.Unit
			if math.abs(dir.Y) > 0.99 then
				return CFrame.new(tPos)
			end
			return CFrame.lookAt(tPos, tPos + dir)
		end
	end
	return CFrame.new(tPos)
end

-- Singularity-free downward aim CFrame (avoids collinear (0,-1,0) up-vector glitch in CFrame.lookAt)
local function safeHoverLookAt(hoverPos, targetPos)
	local dx = targetPos.X - hoverPos.X
	local dz = targetPos.Z - hoverPos.Z
	if (dx * dx + dz * dz) < 0.09 then
		return CFrame.new(hoverPos) * CFrame.Angles(math.rad(-90), 0, 0)
	end
	return CFrame.lookAt(hoverPos, targetPos)
end

-- Leak-free M1 Remote invocation with 1.2s auto-release timeout
function ActionDispatcher.InvokeM1Remote(actionStr, payload, cacheKey, formatTag)
	local state = ActionDispatcher.State
	if state.Destroyed or state.M1InFlight >= ActionDispatcher.Config.MaxM1InFlight then
		return false
	end
	local remote = RemoteResolver.Get("Chest.Remotes.Functions.SkillAction")
	if not remote or not remote:IsA("RemoteFunction") then
		return false
	end

	state.M1InFlight = state.M1InFlight + 1
	local released = false
	local function releaseSlot()
		if not released then
			released = true
			state.M1InFlight = math.max(0, state.M1InFlight - 1)
		end
	end

	task.delay(ActionDispatcher.Config.InvokeTimeout, releaseSlot)

	task.spawn(function()
		local ok, res = pcall(remote.InvokeServer, remote, actionStr, payload)
		state.TotalCalls = state.TotalCalls + 1
		if not ok then
			state.TotalErrors = state.TotalErrors + 1
		elseif cacheKey and formatTag and res ~= nil and res ~= false and not state.WeaponFormatCache[cacheKey] then
			state.WeaponFormatCache[cacheKey] = formatTag
		end
		releaseSlot()
	end)

	return true
end

-- Leak-free Skill Remote invocation with 1.2s auto-release timeout
function ActionDispatcher.InvokeSkillPriorityRemote(actionStr, payload, cacheKey, formatTag)
	local state = ActionDispatcher.State
	if state.Destroyed then
		return false
	end
	local remote = RemoteResolver.Get("Chest.Remotes.Functions.SkillAction")
	if not remote or not remote:IsA("RemoteFunction") then
		return false
	end

	state.SkillInFlight = state.SkillInFlight + 1
	local released = false
	local function releaseSlot()
		if not released then
			released = true
			state.SkillInFlight = math.max(0, state.SkillInFlight - 1)
		end
	end

	task.delay(ActionDispatcher.Config.InvokeTimeout, releaseSlot)

	task.spawn(function()
		local ok, res = pcall(remote.InvokeServer, remote, actionStr, payload)
		state.TotalCalls = state.TotalCalls + 1
		if not ok then
			state.TotalErrors = state.TotalErrors + 1
		elseif cacheKey and formatTag and res ~= nil and res ~= false and not state.WeaponFormatCache[cacheKey] then
			state.WeaponFormatCache[cacheKey] = formatTag
		end
		releaseSlot()
	end)

	return true
end

function ActionDispatcher.FireSkill(player, character, key, targetPosition, originPosition, targetRoot)
	local state = ActionDispatcher.State
	if state.Destroyed or state.SkillBusy then
		return false
	end

	local validTargetRoot = (typeof(targetRoot) == "Instance" and targetRoot:IsA("BasePart") and targetRoot.Parent ~= nil) and targetRoot or nil
	local targetPos = (validTargetRoot and validTargetRoot.Position)
		or ((typeof(targetPosition) == "Vector3") and targetPosition)
		or Vector3.new(0, 0, 0)
	local rootPos = (typeof(originPosition) == "Vector3") and originPosition or targetPos
	local mouseHitCf = ActionDispatcher.BuildAimCFrame(rootPos, targetPos)

	-- Set AimLock state BEFORE firing remote or sending virtual keys
	local now = os.clock()
	state.AimTargetPart = validTargetRoot
	state.AimLockUntil = now + 0.30
	ActionDispatcher.SyncSharedAimState()

	local candidates = ActionDispatcher.BuildActionCandidates(player, character, key)
	local actionStr = candidates[1] and candidates[1].Action or ("FS_None_" .. tostring(key))
	local payload = {
		Type = key,
		MouseHit = mouseHitCf,
		Hit = CFrame.new(targetPos),
		Pos = targetPos,
		Target = validTargetRoot,
	}

	local remoteSent = false
	for _, cand in ipairs(candidates) do
		if ActionDispatcher.InvokeSkillPriorityRemote(cand.Action, payload, cand.CacheKey, cand.Format) then
			remoteSent = true
		end
	end
	local keySent = ActionDispatcher.SendHybridKey(key, validTargetRoot)

	if not remoteSent and not keySent then
		ActionDispatcher.ClearAimLock()
		return false
	end

	state.SkillBusy = true
	state.PauseM1Until = now + 0.22
	state.LockTargetUntil = now + 0.30
	state.LastSkillFired = now
	state.LastAction = "[SKILL] " .. actionStr

	task.delay(0.16, function()
		state.SkillBusy = false
	end)
	return true
end

function ActionDispatcher.StepAction(player, character, targetPosition, enableM1, cycleAbilities, fastAttack, originPosition, targetRoot)
	local state = ActionDispatcher.State
	local config = ActionDispatcher.Config
	local now = os.clock()

	local activeTool = ActionDispatcher.EnsureEquipped(player, character)
	ActionDispatcher.SyncActiveWeaponInfo(player, character)

	local validTargetRoot = (typeof(targetRoot) == "Instance" and targetRoot:IsA("BasePart") and targetRoot.Parent ~= nil) and targetRoot or nil
	local hitPos = (validTargetRoot and validTargetRoot.Position)
		or ((typeof(targetPosition) == "Vector3") and targetPosition)
		or Vector3.new(0, 0, 0)

	local readyForSkill = cycleAbilities
		and (not state.SkillBusy)
		and ((now - state.LastSkillFired) >= config.SkillCooldown)
		and ((not enableM1) or (state.M1Count >= config.M1PerSkill))

	if readyForSkill then
		local readyKeys = ActionDispatcher.GetReadyAbilityKeys(player, character)
		if #readyKeys > 0 then
			if state.AbilityIndex > #readyKeys then
				state.AbilityIndex = 1
			end
			local key = readyKeys[state.AbilityIndex]
			if ActionDispatcher.FireSkill(player, character, key, hitPos, originPosition, validTargetRoot) then
				state.AbilityIndex = (state.AbilityIndex % #readyKeys) + 1
				state.M1Count = 0
				return true
			end
		end
	end

	if now < state.PauseM1Until then
		return false
	end

	local cd = fastAttack and config.FastCooldown or config.NormalCooldown
	if not enableM1 or (now - state.LastFired) < cd then
		return false
	end

	local candidates = ActionDispatcher.BuildActionCandidates(player, character, "M1")
	local m1Str = candidates[1] and candidates[1].Action or "FS_None_M1"
	local aimCf = ActionDispatcher.BuildAimCFrame(originPosition, hitPos)

	if activeTool and activeTool:IsA("Tool") then
		pcall(activeTool.Activate, activeTool)
	end

	local m1Payload = {
		Type = "M1",
		MouseHit = aimCf,
		Hit = CFrame.new(hitPos),
		Pos = hitPos,
		Target = validTargetRoot,
	}

	local sent = false
	for _, cand in ipairs(candidates) do
		if ActionDispatcher.InvokeM1Remote(cand.Action, m1Payload, cand.CacheKey, cand.Format) then
			sent = true
		end
	end

	if sent or activeTool then
		state.LastFired = now
		state.LastAction = (fastAttack and "[FAST] " or "") .. m1Str
		state.M1Count = state.M1Count + 1
		return true
	end

	return false
end

-- ============================================================================
-- MODULE 3: HitboxExpander
-- ============================================================================
local HitboxExpander = {
	OriginalSizes = setmetatable({}, { __mode = "k" }),
	OriginalTransparencies = setmetatable({}, { __mode = "k" }),
	LastApplyAt = 0,
}

function HitboxExpander.RestoreAll()
	for rootPart, origSize in pairs(HitboxExpander.OriginalSizes) do
		if rootPart and rootPart.Parent then
			pcall(function()
				rootPart.Size = origSize
				rootPart.Transparency = HitboxExpander.OriginalTransparencies[rootPart] or 1
			end)
		end
		HitboxExpander.OriginalSizes[rootPart] = nil
		HitboxExpander.OriginalTransparencies[rootPart] = nil
	end
end

function HitboxExpander.Apply(mobList, expandHitbox, hitboxSize)
	if not expandHitbox then
		HitboxExpander.RestoreAll()
		return
	end
	if #mobList == 0 then
		return
	end
	local now = os.clock()
	if (now - (HitboxExpander.LastApplyAt or 0)) < 0.25 then
		return
	end
	HitboxExpander.LastApplyAt = now

	for _, entry in ipairs(mobList) do
		local model = entry.Model
		local mRoot = entry.Root or (model and model:FindFirstChild("HumanoidRootPart"))
		local hum = model and (model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildWhichIsA("Humanoid", true))
		local isAlive = (hum and hum.Health > 0) or (not hum and entry.Alive == true)
		if mRoot and mRoot.Parent and isAlive then
			if not HitboxExpander.OriginalSizes[mRoot] then
				HitboxExpander.OriginalSizes[mRoot] = mRoot.Size
				HitboxExpander.OriginalTransparencies[mRoot] = mRoot.Transparency
			end
			local orig = HitboxExpander.OriginalSizes[mRoot]
			local sz = Vector3.new(
				math.max(hitboxSize, orig.X),
				math.max(hitboxSize, orig.Y),
				math.max(hitboxSize, orig.Z)
			)
			if mRoot.Size ~= sz then
				mRoot.Size = sz
				mRoot.Transparency = 0.72
			end
			if mRoot.CanCollide then
				mRoot.CanCollide = false
			end
			if not mRoot.Massless then
				mRoot.Massless = true
			end
		end
	end
end

-- ============================================================================
-- MODULE 4: StatusSync (v5.49 - Live Ken ON/OFF Status + Force Ken After Dodge Increased)
-- ============================================================================
local KEN_TXT_FORCING = _vn("OFF (~C3~89p b~E1~BA~ADt...)")
local KEN_TXT_WAIT_DODGE = _vn("OFF (Ch~E1~BB~9D h~E1~BB~93i n~C3~A9)")
local KEN_TXT_ENABLING = _vn("OFF (~C4~90ang b~E1~BA~ADt...)")
local KEN_TXT_MANUAL_ON = _vn("ON (Th~E1~BB~A7 c~C3~B4ng)")
local VN_DODGE_NE = _vn("n~C3~A9")
local VN_DODGE_TANG = _vn("t~C4~83ng")
local VN_DODGE_HOI = _vn("h~E1~BB~93i")

local StatusSync = {
	Config = {
		AuraInterval = 1.0,
		AllocateInterval = 0.45,
		AmountPerCall = 10,
		PointKeyPatterns = { "availablepoint", "skillpoint", "statpoint", "point" },
	},
	Active = true,
	AutoKenEnabled = false,
	InvokingStat = false,
	InvokingBuso = false,
	InvokingKen = false,
	InvokingKenSince = 0,
	BusoCharLocked = nil,
	KenIsActive = false,
	KenConfirmedLive = false,
	KenBroken = false,
	KenBrokenAt = 0,
	KenForceUntil = 0,
	KenForceAttempts = 0,
	LastDodgeSignalAt = 0,
	LastKenSuccessAt = 0,
	KenActiveChar = nil,
	KenFiredThisLife = false,
	KenBlindAttempts = 0,
	KenTrackedEffect = nil,
	KenEffectBaseTint = nil,
	KenTrackedGui = nil,
	KenTrackedLabel = nil,
	KenTrackedObj = nil,
	KenTrackedAttr = nil,
	KenTracksHighlights = false,
	KenDodgeWatcherBound = false,
	KenRetryAfter = 0,
	LastBusoFire = 0,
	LastKenFire = 0,
	LastEventInfo = "Stats ready",
}

local function isTruthyAuraVal(val)
	if val == true then
		return true
	end
	if type(val) == "number" then
		return val > 0
	end
	if type(val) == "string" then
		local low = string.lower(val)
		return low ~= "" and low ~= "false" and low ~= "0" and low ~= "off" and low ~= "none"
	end
	return false
end

local function isAuraChildActive(obj)
	if not obj then
		return false
	end
	if obj:IsA("ValueBase") then
		return isTruthyAuraVal(obj.Value)
	end
	if obj:IsA("Highlight") or obj:IsA("ParticleEmitter") or obj:IsA("Beam") or obj:IsA("Trail") or obj:IsA("PointLight") then
		return obj.Enabled == true
	end
	if obj:IsA("BasePart") or obj:IsA("Model") or obj:IsA("Folder") or obj:IsA("SpecialMesh") or obj:IsA("SurfaceAppearance") then
		return true
	end
	return false
end

local BUSO_ATTR_NAMES = { "Haki", "Buso", "Armament", "BusoHaki", "ArmamentHaki", "HakiActive", "BusoActive", "ArmamentActive", "BusoOn", "HakiOn" }
local BUSO_LIMB_NAMES = { "RightHand", "LeftHand", "RightLowerArm", "LeftLowerArm", "Right Arm", "Left Arm", "HumanoidRootPart" }
local KEN_DIRECT_ATTR_NAMES = { "KenOpen", "KenActive", "KenOn", "ObservationActive", "ObservationOn", "InstinctActive" }

function StatusSync.IsBusoActive(player, char)
	if not char or not char.Parent then
		return false
	end

	for _, name in ipairs(BUSO_ATTR_NAMES) do
		if isTruthyAuraVal(char:GetAttribute(name)) then
			return true
		end
	end
	for attrName, val in pairs(char:GetAttributes()) do
		if isTruthyAuraVal(val) then
			local low = string.lower(attrName)
			if low == "haki" or string.find(low, "buso", 1, true) or string.find(low, "armament", 1, true) then
				return true
			end
		end
	end

	local containers = { char, char:FindFirstChild("Services") }
	for _, container in ipairs(containers) do
		if container then
			for _, name in ipairs(BUSO_ATTR_NAMES) do
				local obj = container:FindFirstChild(name)
				if obj and isAuraChildActive(obj) then
					return true
				end
			end
			for _, child in ipairs(container:GetChildren()) do
				local low = string.lower(child.Name)
				if (low == "haki" or string.find(low, "buso", 1, true) or string.find(low, "armament", 1, true)) and isAuraChildActive(child) then
					return true
				end
			end
		end
	end

	for _, limbName in ipairs(BUSO_LIMB_NAMES) do
		local limb = char:FindFirstChild(limbName)
		if limb then
			for _, sub in ipairs(limb:GetChildren()) do
				local low = string.lower(sub.Name)
				if (string.find(low, "haki", 1, true) or string.find(low, "buso", 1, true) or string.find(low, "armament", 1, true)) and isAuraChildActive(sub) then
					return true
				end
			end
		end
	end

	return false
end

local KEN_KEY_BLACKLIST = {
	hasken = true,
	hasobservation = true,
	hasinstinct = true,
	kenunlocked = true,
	kenlevel = true,
	kenexp = true,
	kenmax = true,
	maxdodge = true,
	maxdodges = true,
}

local function isStrictKenIdentifier(rawName)
	local low = string.lower(tostring(rawName or ""))
	if low == "" or KEN_KEY_BLACKLIST[low] then
		return false
	end
	if string.find(low, "unlock", 1, true) or string.find(low, "level", 1, true) or string.find(low, "exp", 1, true) or string.find(low, "max", 1, true) then
		return false
	end
	return low == "ken"
		or low == "kenopen"
		or low == "kenon"
		or low == "kenactive"
		or low == "kendodge"
		or low == "kendodges"
		or low == "dodge"
		or low == "dodges"
		or string.sub(low, 1, 3) == "ken"
		or string.find(low, "observ", 1, true) ~= nil
		or string.find(low, "instinct", 1, true) ~= nil
end

local function isKenGuiOrAncestor(inst, stopAt)
	local cur = inst
	local depth = 0
	while cur and cur ~= stopAt and depth < 5 do
		local low = string.lower(tostring(cur.Name or ""))
		if isStrictKenIdentifier(low) or string.find(low, "vignette", 1, true) or string.find(low, "vision", 1, true) then
			return true
		end
		cur = cur.Parent
		depth = depth + 1
	end
	return false
end

local function isTintChanged(c1, c2)
	if not c1 or not c2 then
		return false
	end
	return math.abs(c1.R - c2.R) > 0.03 or math.abs(c1.G - c2.G) > 0.03 or math.abs(c1.B - c2.B) > 0.03
end

local function countActiveHighlights(char)
	local n = 0
	local roots = {}
	for _, rname in ipairs({ "Monster", "MOB" }) do
		local r = workspace:FindFirstChild(rname)
		if r then
			table.insert(roots, r)
		end
	end
	for _, container in ipairs(roots) do
		if container then
			for _, desc in ipairs(container:GetDescendants()) do
				if desc:IsA("Highlight") and desc.Enabled then
					n = n + 1
				end
			end
		end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		local pChar = plr.Character
		if pChar and pChar ~= char then
			for _, child in ipairs(pChar:GetChildren()) do
				if child:IsA("Highlight") and child.Enabled then
					n = n + 1
				end
			end
		end
	end
	return n
end

local function isDodgeTextActive(txt)
	local s = tostring(txt or "")
	if s == "" or #s > 40 then
		return false
	end
	local cur, max = string.match(s, "(%d+)%s*/%s*(%d+)")
	if cur and max then
		return (tonumber(cur) or 0) > 0
	end
	local low = string.lower(s)
	if string.find(low, "ken", 1, true) or string.find(low, "dodge", 1, true) or string.find(low, "observ", 1, true) then
		local num = tonumber(string.match(low, "(%d+)"))
		if num then
			return num > 0
		end
		return true
	end
	return false
end

local function captureKenSnapshot(player, char)
	local snap = {
		Effects = {},
		EffectTints = {},
		Values = {},
		CharAttrs = {},
		PlayerAttrs = {},
		GuiVis = {},
		GuiTexts = {},
		HighlightCount = countActiveHighlights(char),
	}
	local cam = workspace.CurrentCamera
	for _, parent in ipairs({ Lighting, cam }) do
		if parent then
			for _, fx in ipairs(parent:GetChildren()) do
				if fx:IsA("PostEffect") then
					snap.Effects[fx] = fx.Enabled == true
					if fx:IsA("ColorCorrectionEffect") then
						snap.EffectTints[fx] = fx.TintColor
					end
				end
			end
		end
	end
	if char then
		for k, v in pairs(char:GetAttributes()) do
			if isStrictKenIdentifier(k) then
				snap.CharAttrs[k] = v
			end
		end
	end
	if player then
		for k, v in pairs(player:GetAttributes()) do
			if isStrictKenIdentifier(k) then
				snap.PlayerAttrs[k] = v
			end
		end
	end
	local folders = {}
	if char then
		table.insert(folders, char)
		local sv = char:FindFirstChild("Services")
		if sv then table.insert(folders, sv) end
	end
	if player then
		for _, fname in ipairs({ "PlayerStats", "Data", "Stats" }) do
			local f = player:FindFirstChild(fname)
			if f then table.insert(folders, f) end
		end
	end
	for _, folder in ipairs(folders) do
		if folder then
			for _, desc in ipairs(folder:GetDescendants()) do
				if desc:IsA("ValueBase") and isStrictKenIdentifier(desc.Name) then
					snap.Values[desc] = desc.Value
				end
			end
		end
	end
	local pGui = player and player:FindFirstChild("PlayerGui")
	if pGui then
		for _, gui in ipairs(pGui:GetChildren()) do
			if gui:IsA("ScreenGui") and gui.Name ~= "NavControllerGui" then
				if isStrictKenIdentifier(gui.Name) then
					snap.GuiVis[gui] = gui.Enabled == true
				end
				for _, desc in ipairs(gui:GetDescendants()) do
					if desc:IsA("GuiObject") then
						local isKenNamed = isKenGuiOrAncestor(desc, gui)
						if isKenNamed then
							snap.GuiVis[desc] = desc.Visible == true
						end
						if desc:IsA("TextLabel") and desc.Visible and #desc.Text > 0 and #desc.Text <= 40 then
							if isKenNamed or isDodgeTextActive(desc.Text) then
								snap.GuiTexts[desc] = desc.Text
							end
						end
					end
				end
			end
		end
	end
	return snap
end

local function detectKenDelta(player, char, snap)
	local cam = workspace.CurrentCamera
	for _, parent in ipairs({ Lighting, cam }) do
		if parent then
			for _, fx in ipairs(parent:GetChildren()) do
				if fx:IsA("PostEffect") then
					if fx.Enabled and not snap.Effects[fx] then
						StatusSync.KenTrackedEffect = fx
						StatusSync.KenEffectBaseTint = nil
						return true
					end
					if fx:IsA("ColorCorrectionEffect") and fx.Enabled and snap.EffectTints[fx] and isTintChanged(fx.TintColor, snap.EffectTints[fx]) then
						StatusSync.KenTrackedEffect = fx
						StatusSync.KenEffectBaseTint = snap.EffectTints[fx]
						return true
					end
				end
			end
		end
	end
	if char then
		for k, v in pairs(char:GetAttributes()) do
			if isStrictKenIdentifier(k) and isTruthyAuraVal(v) and not isTruthyAuraVal(snap.CharAttrs[k]) then
				StatusSync.KenTrackedObj = char
				StatusSync.KenTrackedAttr = k
				return true
			end
		end
	end
	if player then
		for k, v in pairs(player:GetAttributes()) do
			if isStrictKenIdentifier(k) and isTruthyAuraVal(v) and not isTruthyAuraVal(snap.PlayerAttrs[k]) then
				StatusSync.KenTrackedObj = player
				StatusSync.KenTrackedAttr = k
				return true
			end
		end
	end
	local folders = {}
	if char then
		table.insert(folders, char)
		local sv = char:FindFirstChild("Services")
		if sv then table.insert(folders, sv) end
	end
	if player then
		for _, fname in ipairs({ "PlayerStats", "Data", "Stats" }) do
			local f = player:FindFirstChild(fname)
			if f then table.insert(folders, f) end
		end
	end
	for _, folder in ipairs(folders) do
		if folder then
			for _, desc in ipairs(folder:GetDescendants()) do
				if desc:IsA("ValueBase") and isStrictKenIdentifier(desc.Name) then
					local prev = snap.Values[desc]
					if isTruthyAuraVal(desc.Value) and not isTruthyAuraVal(prev) then
						StatusSync.KenTrackedObj = desc
						StatusSync.KenTrackedAttr = nil
						return true
					end
				end
			end
		end
	end
	local pGui = player and player:FindFirstChild("PlayerGui")
	if pGui then
		for _, gui in ipairs(pGui:GetChildren()) do
			if gui:IsA("ScreenGui") and gui.Name ~= "NavControllerGui" and gui.Enabled then
				if snap.GuiVis[gui] == false and isStrictKenIdentifier(gui.Name) then
					StatusSync.KenTrackedGui = gui
					return true
				end
				for _, desc in ipairs(gui:GetDescendants()) do
					if desc:IsA("GuiObject") and desc.Visible then
						if snap.GuiVis[desc] == false and isKenGuiOrAncestor(desc, gui) then
							StatusSync.KenTrackedGui = desc
							return true
						elseif desc:IsA("TextLabel") then
							local prevTxt = snap.GuiTexts[desc]
							if prevTxt ~= nil and desc.Text ~= prevTxt and isDodgeTextActive(desc.Text) then
								StatusSync.KenTrackedLabel = desc
								return true
							end
						end
					end
				end
			end
		end
	end
	if countActiveHighlights(char) > (snap.HighlightCount or 0) then
		StatusSync.KenTracksHighlights = true
		return true
	end
	return false
end

function StatusSync.IsKenConfirmedOn(player, char)
	if not char or not char.Parent then
		return false
	end

	for _, name in ipairs(KEN_DIRECT_ATTR_NAMES) do
		if isTruthyAuraVal(char:GetAttribute(name)) or (player and isTruthyAuraVal(player:GetAttribute(name))) then
			return true
		end
	end
	local directContainers = { char, char:FindFirstChild("Services") }
	for _, container in ipairs(directContainers) do
		if container then
			for _, name in ipairs(KEN_DIRECT_ATTR_NAMES) do
				local obj = container:FindFirstChild(name)
				if obj and obj:IsA("BoolValue") and obj.Value == true then
					StatusSync.KenTrackedObj = obj
					StatusSync.KenTrackedAttr = nil
					return true
				end
			end
			local kenBool = container:FindFirstChild("Ken")
			if kenBool and kenBool:IsA("BoolValue") and kenBool.Value == true then
				StatusSync.KenTrackedObj = kenBool
				StatusSync.KenTrackedAttr = nil
				return true
			end
		end
	end

	local fx = StatusSync.KenTrackedEffect
	if fx and fx.Parent and fx:IsA("PostEffect") then
		if StatusSync.KenEffectBaseTint and fx:IsA("ColorCorrectionEffect") then
			if fx.Enabled and isTintChanged(fx.TintColor, StatusSync.KenEffectBaseTint) then
				return true
			end
		elseif fx.Enabled then
			return true
		end
	end

	local guiObj = StatusSync.KenTrackedGui
	if guiObj and guiObj.Parent then
		if guiObj:IsA("ScreenGui") and guiObj.Enabled then
			return true
		elseif guiObj:IsA("GuiObject") and guiObj.Visible then
			local cur = guiObj.Parent
			local chainOk = true
			while cur and cur ~= player do
				if cur:IsA("ScreenGui") and not cur.Enabled then
					chainOk = false
					break
				elseif cur:IsA("GuiObject") and not cur.Visible then
					chainOk = false
					break
				end
				cur = cur.Parent
			end
			if chainOk then
				return true
			end
		end
	end

	local lbl = StatusSync.KenTrackedLabel
	if lbl and lbl.Parent and lbl:IsA("TextLabel") and lbl.Visible and isDodgeTextActive(lbl.Text) then
		return true
	end

	local obj = StatusSync.KenTrackedObj
	if obj and obj.Parent then
		if StatusSync.KenTrackedAttr then
			if isTruthyAuraVal(obj:GetAttribute(StatusSync.KenTrackedAttr)) then
				return true
			end
		elseif obj:IsA("ValueBase") and isTruthyAuraVal(obj.Value) then
			return true
		end
	end

	if StatusSync.KenTracksHighlights and countActiveHighlights(char) > 0 then
		return true
	end

	local cam = workspace.CurrentCamera
	for _, parent in ipairs({ Lighting, cam }) do
		if parent then
			for _, inst in ipairs(parent:GetChildren()) do
				if inst:IsA("PostEffect") and inst.Enabled then
					local low = string.lower(inst.Name)
					if low == "ken" or string.sub(low, 1, 3) == "ken" or string.find(low, "observ", 1, true) or string.find(low, "instinct", 1, true) then
						StatusSync.KenTrackedEffect = inst
						return true
					end
				end
			end
		end
	end

	return false
end

function StatusSync.IsKenFastCheck(player, char)
	if not char or not char.Parent then
		return false
	end
	for _, name in ipairs(KEN_DIRECT_ATTR_NAMES) do
		if isTruthyAuraVal(char:GetAttribute(name)) or (player and isTruthyAuraVal(player:GetAttribute(name))) then
			return true
		end
	end
	local fx = StatusSync.KenTrackedEffect
	if fx and fx.Parent and fx:IsA("PostEffect") then
		if StatusSync.KenEffectBaseTint and fx:IsA("ColorCorrectionEffect") then
			if fx.Enabled and isTintChanged(fx.TintColor, StatusSync.KenEffectBaseTint) then
				return true
			end
		elseif fx.Enabled then
			return true
		end
	end
	local obj = StatusSync.KenTrackedObj
	if obj and obj.Parent then
		if StatusSync.KenTrackedAttr then
			if isTruthyAuraVal(obj:GetAttribute(StatusSync.KenTrackedAttr)) then
				return true
			end
		elseif obj:IsA("ValueBase") and isTruthyAuraVal(obj.Value) then
			return true
		end
	end
	local guiObj = StatusSync.KenTrackedGui
	if guiObj and guiObj.Parent then
		if guiObj:IsA("ScreenGui") and guiObj.Enabled then
			return true
		elseif guiObj:IsA("GuiObject") and guiObj.Visible then
			return true
		end
	end
	local lbl = StatusSync.KenTrackedLabel
	if lbl and lbl.Parent and lbl:IsA("TextLabel") and lbl.Visible and isDodgeTextActive(lbl.Text) then
		return true
	end
	return StatusSync.KenConfirmedLive == true
end

function StatusSync.GetBusoStatusText(player, config)
	local char = player and player.Character
	if char and StatusSync.IsBusoActive(player, char) then
		return "ON"
	end
	if not config or not config.AutoAuraA then
		return "OFF"
	end
	if StatusSync.BusoCharLocked == char and char ~= nil then
		return "ON"
	end
	return "OFF"
end

function StatusSync.GetKenStatusText(player, config)
	local char = player and player.Character
	local isOn = StatusSync.IsKenFastCheck(player, char)
	if not config or not config.AutoAuraB then
		return isOn and KEN_TXT_MANUAL_ON or "OFF"
	end
	if isOn then
		return "ON"
	end
	local now = os.clock()
	if now < (StatusSync.KenForceUntil or 0) then
		return KEN_TXT_FORCING
	end
	if StatusSync.KenBroken then
		return KEN_TXT_WAIT_DODGE
	end
	if StatusSync.InvokingKen then
		return KEN_TXT_ENABLING
	end
	if StatusSync.KenIsActive and StatusSync.KenActiveChar == char then
		return "ON"
	end
	return "OFF"
end

function StatusSync.ResetAuraLocks(which)
	if not which or which == "Buso" then
		StatusSync.BusoCharLocked = nil
	end
	if not which or which == "Ken" then
		StatusSync.KenIsActive = false
		StatusSync.KenConfirmedLive = false
		StatusSync.KenBroken = false
		StatusSync.KenBrokenAt = 0
		StatusSync.KenForceUntil = 0
		StatusSync.KenForceAttempts = 0
		StatusSync.LastKenSuccessAt = 0
		StatusSync.KenActiveChar = nil
		StatusSync.KenFiredThisLife = false
		StatusSync.KenBlindAttempts = 0
		StatusSync.KenTrackedEffect = nil
		StatusSync.KenEffectBaseTint = nil
		StatusSync.KenTrackedGui = nil
		StatusSync.KenTrackedLabel = nil
		StatusSync.KenTrackedObj = nil
		StatusSync.KenTrackedAttr = nil
		StatusSync.KenTracksHighlights = false
		StatusSync.KenRetryAfter = 0
		StatusSync.LastKenFire = 0
	end
end

function StatusSync.SyncAurasStep(player, config)
	if not StatusSync.Active or not player then
		return
	end
	local char = player.Character
	if not char or not char.Parent then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end

	local now = os.clock()

	if config.AutoAuraA and not StatusSync.InvokingBuso then
		if StatusSync.IsBusoActive(player, char) then
			StatusSync.BusoCharLocked = nil
		elseif StatusSync.BusoCharLocked ~= char and (now - StatusSync.LastBusoFire) >= 1.5 then
			local armEv = RemoteResolver.Get("Chest.Remotes.Events.Armament")
			if armEv and armEv:IsA("RemoteEvent") then
				StatusSync.InvokingBuso = true
				StatusSync.LastBusoFire = now
				task.spawn(function()
					pcall(armEv.FireServer, armEv, true)
					task.wait(0.65)
					if StatusSync.Active and player.Character == char then
						if StatusSync.IsBusoActive(player, char) then
							StatusSync.BusoCharLocked = nil
						else
							StatusSync.BusoCharLocked = char
						end
					end
					StatusSync.InvokingBuso = false
				end)
			end
		end
	end

	if StatusSync.InvokingKen and (now - (StatusSync.InvokingKenSince or 0)) >= 3.0 then
		StatusSync.InvokingKen = false
	end

	StatusSync.AutoKenEnabled = config.AutoAuraB == true
	local confirmedNow = StatusSync.IsKenConfirmedOn(player, char)
	StatusSync.KenConfirmedLive = confirmedNow

	if config.AutoAuraB and not StatusSync.InvokingKen then
		if StatusSync.KenActiveChar ~= char then
			StatusSync.KenActiveChar = char
			StatusSync.KenIsActive = false
			StatusSync.KenBroken = false
			StatusSync.KenBrokenAt = 0
			StatusSync.KenForceUntil = 0
			StatusSync.KenForceAttempts = 0
			StatusSync.LastKenSuccessAt = 0
			StatusSync.KenFiredThisLife = false
			StatusSync.KenBlindAttempts = 0
			StatusSync.KenRetryAfter = 0
		end

		if confirmedNow then
			StatusSync.KenIsActive = true
			StatusSync.KenBroken = false
			StatusSync.KenForceUntil = 0
			StatusSync.KenForceAttempts = 0
			StatusSync.KenFiredThisLife = true
			StatusSync.KenBlindAttempts = 0
			StatusSync.KenRetryAfter = 0
		else
			local hasSensor = (StatusSync.KenTrackedEffect ~= nil)
				or (StatusSync.KenTrackedGui ~= nil)
				or (StatusSync.KenTrackedLabel ~= nil)
				or (StatusSync.KenTrackedObj ~= nil)
				or StatusSync.KenTracksHighlights

			local inForceWindow = now < (StatusSync.KenForceUntil or 0)

			if StatusSync.KenIsActive and not inForceWindow then
				-- Ken just broke (0 dodges): wait for "Dodge increased" (or 10s safety fallback)
				StatusSync.KenIsActive = false
				StatusSync.KenBroken = true
				StatusSync.KenBrokenAt = now
				StatusSync.KenFiredThisLife = false
				StatusSync.KenBlindAttempts = 0
				StatusSync.KenRetryAfter = now + 10.0
			end

			local canFire = inForceWindow or (not StatusSync.KenFiredThisLife) or hasSensor or StatusSync.KenBroken
			local minGap = inForceWindow and 1.2 or 1.5
			if canFire and now >= (StatusSync.KenRetryAfter or 0) and (now - StatusSync.LastKenFire) >= minGap then
				local kenFn = RemoteResolver.Get("Chest.Remotes.Functions.KenEvent")
				if kenFn and kenFn:IsA("RemoteFunction") then
					StatusSync.InvokingKen = true
					StatusSync.InvokingKenSince = now
					StatusSync.LastKenFire = now
					local snap = captureKenSnapshot(player, char)
					task.spawn(function()
						local ok, res = pcall(kenFn.InvokeServer, kenFn, true)
						local sensorMatched = false
						if ok then
							StatusSync.KenFiredThisLife = true
							for _, delayStep in ipairs({ 0.15, 0.25, 0.40 }) do
								task.wait(delayStep)
								if not StatusSync.Active or player.Character ~= char then
									break
								end
								if detectKenDelta(player, char, snap) or StatusSync.IsKenConfirmedOn(player, char) then
									sensorMatched = true
									break
								end
							end
						end

						if StatusSync.Active and player.Character == char then
							local resPositive = ok and (res == true or (type(res) == "number" and res > 0))
							if sensorMatched or resPositive then
								StatusSync.KenIsActive = true
								StatusSync.KenConfirmedLive = sensorMatched or StatusSync.IsKenConfirmedOn(player, char)
								StatusSync.KenBroken = false
								StatusSync.KenForceUntil = 0
								StatusSync.KenForceAttempts = 0
								StatusSync.KenBlindAttempts = 0
								StatusSync.LastKenSuccessAt = os.clock()
								StatusSync.KenRetryAfter = 0
							elseif ok then
								StatusSync.KenConfirmedLive = false
								if os.clock() < (StatusSync.KenForceUntil or 0) then
									StatusSync.KenForceAttempts = (StatusSync.KenForceAttempts or 0) + 1
									StatusSync.KenFiredThisLife = false
									if StatusSync.KenForceAttempts < 5 then
										StatusSync.KenRetryAfter = os.clock() + 1.5
									else
										StatusSync.KenForceUntil = 0
										StatusSync.KenRetryAfter = os.clock() + 4.5
									end
								else
									StatusSync.KenBlindAttempts = (StatusSync.KenBlindAttempts or 0) + 1
									local backoff = (StatusSync.KenBlindAttempts >= 3) and 6.0 or 3.0
									StatusSync.KenRetryAfter = os.clock() + backoff
								end
							else
								StatusSync.KenConfirmedLive = false
								StatusSync.KenFiredThisLife = false
								StatusSync.KenRetryAfter = os.clock() + 2.0
							end
						end
						StatusSync.InvokingKen = false
					end)
				end
			end
		end
	end
end

function StatusSync.GetAvailablePoints(player)
	for attrName, val in pairs(player:GetAttributes()) do
		if type(val) == "number" and val > 0 and string.find(string.lower(attrName), "point", 1, true) then
			return val, attrName
		end
	end
	for _, desc in ipairs(player:GetDescendants()) do
		if (desc:IsA("IntValue") or desc:IsA("NumberValue")) and desc.Value > 0 then
			local low = string.lower(desc.Name)
			for _, pat in ipairs(StatusSync.Config.PointKeyPatterns) do
				if string.find(low, pat, 1, true) then
					return desc.Value, desc.Name
				end
			end
		end
	end
	return 0, nil
end

function StatusSync.GetStatsRemote(player)
	local pGui = player:FindFirstChild("PlayerGui")
	local mainGui = pGui and pGui:FindFirstChild("MainGui")
	local starterFrame = mainGui and mainGui:FindFirstChild("StarterFrame")
	local statsFrame = starterFrame and starterFrame:FindFirstChild("StatsFrame")
	local remoteEvent = statsFrame and statsFrame:FindFirstChild("RemoteEvent")
	if remoteEvent and remoteEvent:IsA("RemoteEvent") then
		return remoteEvent
	end
	return nil
end

function StatusSync.BindDodgeWatcher(player, config)
	if StatusSync.KenDodgeWatcherBound or not player then
		return
	end
	StatusSync.KenDodgeWatcherBound = true

	local function isDodgeIncreaseMessage(rawText)
		local low = string.lower(tostring(rawText or ""))
		if low == "" or #low > 90 then
			return false
		end
		if string.find(low, "dodge", 1, true) then
			if string.find(low, "increas", 1, true)
				or string.find(low, "recover", 1, true)
				or string.find(low, "restor", 1, true)
				or string.find(low, "regen", 1, true)
				or string.find(low, "+1", 1, true)
				or string.find(low, "ready", 1, true)
			then
				return true
			end
		end
		if string.find(low, VN_DODGE_NE, 1, true) then
			if string.find(low, VN_DODGE_TANG, 1, true)
				or string.find(low, VN_DODGE_HOI, 1, true)
				or string.find(low, "+1", 1, true)
			then
				return true
			end
		end
		return false
	end

	local function onDodgeSignalText(rawText)
		if not StatusSync.Active or not config.AutoAuraB then
			return
		end
		if not isDodgeIncreaseMessage(rawText) then
			return
		end
		local now = os.clock()
		if (now - (StatusSync.LastDodgeSignalAt or 0)) < 0.8 then
			return
		end
		StatusSync.LastDodgeSignalAt = now

		local char = player.Character
		if not char or not char.Parent then
			return
		end
		-- Never toggle OFF if Ken is genuinely confirmed ON right now or was just confirmed ON < 2s ago
		if StatusSync.IsKenConfirmedOn(player, char) then
			StatusSync.KenIsActive = true
			StatusSync.KenConfirmedLive = true
			StatusSync.KenBroken = false
			StatusSync.KenForceUntil = 0
			return
		end
		if (now - (StatusSync.LastKenSuccessAt or 0)) < 2.0 then
			return
		end

		-- Ken is OFF when "Dodge increased" appeared -> enter mandatory enforcement window until Ken is truly ON
		StatusSync.KenIsActive = false
		StatusSync.KenConfirmedLive = false
		StatusSync.KenBroken = true
		StatusSync.KenFiredThisLife = false
		StatusSync.KenBlindAttempts = 0
		StatusSync.KenForceAttempts = 0
		StatusSync.KenForceUntil = now + 14.0
		StatusSync.KenRetryAfter = now + 0.25
		task.delay(0.30, function()
			if StatusSync.Active and config.AutoAuraB then
				StatusSync.SyncAurasStep(player, config)
			end
		end)
	end

	local function hookTextObj(obj)
		if obj:IsA("TextLabel") or obj:IsA("TextButton") then
			if obj.Visible and obj.Text ~= "" then
				onDodgeSignalText(obj.Text)
			end
			obj:GetPropertyChangedSignal("Text"):Connect(function()
				if obj.Visible then
					onDodgeSignalText(obj.Text)
				end
			end)
			obj:GetPropertyChangedSignal("Visible"):Connect(function()
				if obj.Visible and obj.Text ~= "" then
					onDodgeSignalText(obj.Text)
				end
			end)
		end
	end

	task.spawn(function()
		local pGui = player:FindFirstChild("PlayerGui") or player:WaitForChild("PlayerGui", 5)
		if not pGui or not StatusSync.Active then
			return
		end
		for _, desc in ipairs(pGui:GetDescendants()) do
			if not desc:IsDescendantOf(CoreGui) then
				hookTextObj(desc)
			end
		end
		pGui.DescendantAdded:Connect(function(desc)
			if StatusSync.Active then
				hookTextObj(desc)
			end
		end)
	end)
end

function StatusSync.StartLoops(player, config)
	StatusSync.Active = true
	StatusSync.ResetAuraLocks()
	StatusSync.BindDodgeWatcher(player, config)

	task.spawn(function()
		while StatusSync.Active do
			task.wait(StatusSync.Config.AuraInterval)
			if not StatusSync.Active then
				break
			end
			StatusSync.SyncAurasStep(player, config)
		end
	end)

	task.spawn(function()
		while StatusSync.Active do
			task.wait(StatusSync.Config.AllocateInterval)
			if not StatusSync.Active then
				break
			end
			if config.AutoAllocate and config.SelectedStat and not StatusSync.InvokingStat then
				local pts, keyName = StatusSync.GetAvailablePoints(player)
				if pts <= 0 then
					StatusSync.LastEventInfo = "Stats no points"
				else
					local amt = math.min(pts, StatusSync.Config.AmountPerCall)
					local statsEv = StatusSync.GetStatsRemote(player)
					if statsEv then
						pcall(statsEv.FireServer, statsEv, config.SelectedStat, amt)
						StatusSync.LastEventInfo = string.format("+%d %s [%s]", amt, config.SelectedStat, tostring(keyName))
					else
						local upgradeFn = RemoteResolver.Get("Chest.Remotes.Functions.Upgrade")
						if upgradeFn and upgradeFn:IsA("RemoteFunction") then
							StatusSync.InvokingStat = true
							task.spawn(function()
								pcall(upgradeFn.InvokeServer, upgradeFn, config.SelectedStat, amt)
								StatusSync.LastEventInfo = string.format("+%d %s (Fn)", amt, config.SelectedStat)
								StatusSync.InvokingStat = false
							end)
						end
					end
				end
			end
		end
	end)
end

-- ============================================================================
-- MODULE 5: TeleportManager
-- ============================================================================
local TeleportManager = {
	Config = {
		Speed = 300,
		LongRangeSpeed = 340,
		SafeRecoverySpeed = 230,
		UltraSafeSpeed = 185,
		LongRangeThreshold = 60,
		InstantTpMinDist = 140,
		MaxStepPerFrame = 15,
		ArrivalThreshold = 10,
	},
	State = {
		Active = false,
		Destination = nil,
		Label = "Idle",
		IsResume = false,
		Phase = "IDLE",
		LastPrepareAt = 0,
		PrepareWaitUntil = 0,
		VerifyUntil = 0,
		SettleUntil = 0,
		LastExpectedPos = nil,
		LastDist = nil,
		RubberbandCount = 0,
		LastRubberbandAt = 0,
	},
}

local function notifyTeleportPrepare(pos)
	local prep = RemoteResolver.Get("Chest.Remotes.TeleportPrepare")
	if not prep then
		return
	end
	if prep:IsA("RemoteEvent") then
		pcall(prep.FireServer, prep, pos)
	elseif prep:IsA("RemoteFunction") then
		task.spawn(pcall, prep.InvokeServer, prep, pos)
	end
end

function TeleportManager.InstantToCFrame(root, cf, label)
	if not root or typeof(cf) ~= "CFrame" then
		return false
	end
	local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	if hum and hum.Sit then
		hum.Sit = false
	end
	notifyTeleportPrepare(cf.Position)
	TeleportManager.Cancel()
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = cf
	TeleportManager.State.Label = label or "Arrived"
	TeleportManager.State.LastPrepareAt = os.clock()
	return true
end

function TeleportManager.StepShortMove(dt, root, goal)
	if not root or typeof(goal) ~= "CFrame" then
		return
	end
	local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	if hum and hum.Sit then
		hum.Sit = false
	end
	local delta = goal.Position - root.Position
	local dist = delta.Magnitude
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	if dist <= 0.05 then
		root.CFrame = goal
		return
	end
	local now = os.clock()
	local state = TeleportManager.State
	if dist > 50 and (now - (state.LastPrepareAt or 0)) >= 0.65 then
		state.LastPrepareAt = now
		notifyTeleportPrepare(goal.Position)
	end
	local speed = ((state.RubberbandCount or 0) >= 1)
		and TeleportManager.Config.SafeRecoverySpeed
		or TeleportManager.Config.Speed
	local maxStep = TeleportManager.Config.MaxStepPerFrame or 15
	local step = math.min(dist, speed * math.min(dt, 0.04), maxStep)
	root.CFrame = CFrame.new(root.Position + delta.Unit * step) * goal.Rotation
end

function TeleportManager.ToCFrame(cf, label, isResume)
	local state = TeleportManager.State
	if state.Active and state.Destination and (state.Destination.Position - cf.Position).Magnitude <= 8 then
		return
	end
	local now = os.clock()
	if (state.RubberbandCount or 0) > 0 and (now - (state.LastRubberbandAt or 0)) >= 25 then
		state.RubberbandCount = 0
	end
	notifyTeleportPrepare(cf.Position)
	state.LastPrepareAt = now
	state.Destination = cf
	state.Active = true
	state.Label = label or "Target"
	state.IsResume = isResume == true
	state.Phase = "START"
	state.PrepareWaitUntil = 0
	state.VerifyUntil = 0
	state.SettleUntil = 0
	state.LastExpectedPos = nil
	state.LastDist = nil
end

function TeleportManager.Cancel()
	local state = TeleportManager.State
	state.Active = false
	state.Destination = nil
	state.Label = "Idle"
	state.IsResume = false
	state.Phase = "IDLE"
	state.PrepareWaitUntil = 0
	state.VerifyUntil = 0
	state.SettleUntil = 0
	state.LastExpectedPos = nil
	state.LastDist = nil
end

function TeleportManager.Update(dt, root)
	local state = TeleportManager.State
	if not state.Active or not state.Destination or not root then
		return false
	end

	local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	if hum and hum.Sit then
		hum.Sit = false
	end

	local now = os.clock()
	local targetPos = state.Destination.Position
	local delta = targetPos - root.Position
	local dist = delta.Magnitude

	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero

	-- Initial phase decision: try network-safe Instant TP (with 90ms TeleportPrepare lead) for long jumps; fallback to Safe Glide if server snaps back
	if state.Phase == "START" then
		if dist <= TeleportManager.Config.ArrivalThreshold then
			root.CFrame = state.Destination
			TeleportManager.Cancel()
			state.Label = "Arrived"
			return false
		end
		if dist > TeleportManager.Config.InstantTpMinDist and (state.RubberbandCount or 0) < 2 then
			local leadSec = ((state.RubberbandCount or 0) >= 1) and 0.22 or 0.09
			notifyTeleportPrepare(targetPos)
			state.LastPrepareAt = now
			state.Phase = "PREPARE"
			state.PrepareWaitUntil = now + leadSec
			return true
		else
			state.Phase = "GLIDE"
			state.LastExpectedPos = root.Position
			state.LastDist = dist
		end
	end

	-- Phase 1: Wait brief lead window so reliable TeleportPrepare reaches server BEFORE physics CFrame jumps (critical for high-ping emulators)
	if state.Phase == "PREPARE" then
		if now < state.PrepareWaitUntil then
			return true
		end
		notifyTeleportPrepare(targetPos)
		state.LastPrepareAt = now
		root.CFrame = state.Destination
		state.Phase = "VERIFY"
		state.VerifyUntil = now + 0.30
		state.LastExpectedPos = targetPos
		state.LastDist = 0
		return true
	end

	-- Phase 2: Hold at destination for 0.30s to verify server accepted the TP (catches 4000-stud snapbacks immediately!)
	if state.Phase == "VERIFY" then
		if dist > 120 then
			state.RubberbandCount = (state.RubberbandCount or 0) + 1
			state.LastRubberbandAt = now
			if state.RubberbandCount == 1 then
				-- Retry once with 220ms Prepare lead for high-ping emulator
				notifyTeleportPrepare(targetPos)
				state.LastPrepareAt = now
				state.Phase = "PREPARE"
				state.PrepareWaitUntil = now + 0.22
			else
				-- Server rejected Instant TP twice -> switch cleanly to Anti-Rubberband Safe Glide
				notifyTeleportPrepare(targetPos)
				state.LastPrepareAt = now
				state.Phase = "GLIDE"
				state.SettleUntil = now + 0.20
				state.LastExpectedPos = root.Position
				state.LastDist = dist
			end
			return true
		end
		root.CFrame = state.Destination
		if now >= state.VerifyUntil then
			state.RubberbandCount = 0
			TeleportManager.Cancel()
			state.Label = "Arrived"
			return false
		end
		return true
	end

	-- Phase 3: Safe Emulator-Proof Glide (strict per-frame step cap + continuous TeleportPrepare + real-time snapback recovery)
	if now < (state.SettleUntil or 0) then
		state.LastExpectedPos = root.Position
		state.LastDist = dist
		return true
	end

	if state.LastExpectedPos and (root.Position - state.LastExpectedPos).Magnitude > 65 and state.LastDist and dist > (state.LastDist + 60) then
		state.RubberbandCount = (state.RubberbandCount or 0) + 1
		state.LastRubberbandAt = now
		state.SettleUntil = now + 0.22
		notifyTeleportPrepare(targetPos)
		state.LastPrepareAt = now
		state.LastExpectedPos = root.Position
		state.LastDist = dist
		return true
	end

	if dist <= TeleportManager.Config.ArrivalThreshold then
		root.CFrame = state.Destination
		TeleportManager.Cancel()
		state.Label = "Arrived"
		return false
	end

	if dist > 35 and (now - (state.LastPrepareAt or 0)) >= 0.65 then
		state.LastPrepareAt = now
		notifyTeleportPrepare(targetPos)
	end

	local activeSpeed = (dist > TeleportManager.Config.LongRangeThreshold)
		and TeleportManager.Config.LongRangeSpeed
		or TeleportManager.Config.Speed
	local maxStep = TeleportManager.Config.MaxStepPerFrame or 15
	if (state.RubberbandCount or 0) >= 3 then
		activeSpeed = TeleportManager.Config.UltraSafeSpeed
		maxStep = 10
	elseif (state.RubberbandCount or 0) >= 1 then
		activeSpeed = TeleportManager.Config.SafeRecoverySpeed
		maxStep = 12
	end

	-- Cruise safely above ocean water when gliding long horizontal distances, then descend cleanly over target
	local moveTarget = targetPos
	local horizDist = Vector3.new(targetPos.X - root.Position.X, 0, targetPos.Z - root.Position.Z).Magnitude
	if horizDist > 60 then
		local cruiseY = math.max(targetPos.Y, 48)
		moveTarget = Vector3.new(targetPos.X, cruiseY, targetPos.Z)
	end

	local moveDelta = moveTarget - root.Position
	local moveDist = moveDelta.Magnitude
	local step = math.min(moveDist, activeSpeed * math.min(dt, 0.04), maxStep)
	local nextPos = (moveDist > 0.01) and (root.Position + moveDelta.Unit * step) or moveTarget
	root.CFrame = CFrame.new(nextPos) * state.Destination.Rotation
	state.LastExpectedPos = nextPos
	state.LastDist = (targetPos - nextPos).Magnitude
	return true
end

-- ============================================================================
-- MODULE 6: QuestManager (v5.23 - Zero-Lag Cache + Boss Fallback + Auto NPC Travel)
-- ============================================================================
local QuestManager = {
	State = {
		Loaded = false,
		Records = {},
		LastLoad = 0,
		LastKnownLevel = 1,
		CachedLevelObj = nil,
		LastLevelCheck = -10,
		Stage = "Idle",
		CurrentQuest = nil,
		LastTakenQuest = nil,
		TargetMobName = nil,
		ActiveBoardLevel = nil,
		ActiveIsBoss = false,
		NextTakeAt = 0,
		NextAbandonAt = 0,
		LastStepAt = -10,
		LastStepBlock = false,
		LastDismissAt = -10,
		Taking = false,
		RemoteFails = {},
		Blacklist = {},
		BossRequireLiveCheck = {},
		BossLiveProbeAt = {},
		BossSkipPos = {},
		SelectedNpcIndex = 1,
		CachedNpcs = {},
		LastNpcScan = 0,
		CachedGui = {
			QuestFrame = nil,
			Board = nil,
			QuestName = nil,
			QuestCount = nil,
		},
	},
}

function QuestManager.GetPlayerLevel(player)
	local state = QuestManager.State
	local now = os.clock()
	if state.LastKnownLevel > 1 and (now - state.LastLevelCheck) < 1.0 then
		return state.LastKnownLevel
	end
	state.LastLevelCheck = now

	local cachedObj = state.CachedLevelObj
	if cachedObj and cachedObj.Parent then
		local num = tonumber(cachedObj.Value)
		if num and num >= state.LastKnownLevel then
			state.LastKnownLevel = num
		end
		if state.LastKnownLevel > 1 then
			return state.LastKnownLevel
		end
	end

	local bestLvl = 0
	local bestObj = nil
	local statFolders = {}
	for _, fname in ipairs({ "PlayerStats", "leaderstats", "Data" }) do
		local f = player:FindFirstChild(fname)
		if f then table.insert(statFolders, f) end
	end
	for _, folder in ipairs(statFolders) do
		if folder then
			for _, desc in ipairs(folder:GetDescendants()) do
				if desc:IsA("ValueBase") then
					local low = string.lower(desc.Name)
					if low == "level" or low == "lvl" then
						local num = tonumber(desc.Value)
						if num and num > bestLvl then
							bestLvl = num
							bestObj = desc
						end
					end
				end
			end
		end
	end

	for attr, val in pairs(player:GetAttributes()) do
		local low = string.lower(attr)
		if (low == "level" or low == "lvl") and type(val) == "number" and val > bestLvl then
			bestLvl = val
		end
	end

	if bestLvl <= 0 then
		for _, child in ipairs(player:GetChildren()) do
			if not child:IsA("Backpack") and not child:IsA("PlayerGui") and not child:IsA("StarterGear") then
				if child:IsA("ValueBase") then
					local low = string.lower(child.Name)
					if low == "level" or low == "lvl" then
						local num = tonumber(child.Value)
						if num and num > bestLvl then
							bestLvl = num
							bestObj = child
						end
					end
				end
				for _, desc in ipairs(child:GetDescendants()) do
					if desc:IsA("ValueBase") then
						local low = string.lower(desc.Name)
						if low == "level" or low == "lvl" then
							local num = tonumber(desc.Value)
							if num and num > bestLvl then
								bestLvl = num
								bestObj = desc
							end
						end
					end
				end
			end
		end
	end

	if bestObj then
		state.CachedLevelObj = bestObj
	end
	if bestLvl >= state.LastKnownLevel then
		state.LastKnownLevel = bestLvl
	end
	return state.LastKnownLevel
end

-- Bosses that NEVER spawn naturally (require Crystal / Dark Beard's Totem to summon at NPC)
local SUMMON_ONLY_BOSS_LEVELS = {
	[3350] = true, -- The Ice King (Ice Crystal)
	[3375] = true, -- The Crimson Demon (Magma Crystal)
	[3475] = true, -- Dark Beard (Dark Beard's Totem)
}

local function isSummonOnlyQuest(questName, mobName, lvlHint, isSingleBoss)
	local combined = string.lower(tostring(questName or "") .. " " .. tostring(mobName or ""))
	if string.find(combined, "servant", 1, true) ~= nil then
		return false
	end
	if string.find(combined, "ice king", 1, true) ~= nil
		or string.find(combined, "crimson demon", 1, true) ~= nil
		or string.find(combined, "dark beard", 1, true) ~= nil
	then
		return true
	end
	if isSingleBoss and lvlHint and SUMMON_ONLY_BOSS_LEVELS[lvlHint] then
		return true
	end
	return false
end

local function isNonMobQuest(questName, mobName)
	local qLow = string.lower(tostring(questName or ""))
	local mLow = string.lower(tostring(mobName or ""))
	if qLow == "" or mLow == "" then
		return true
	end
	if isSummonOnlyQuest(qLow, mLow) then
		return true
	end
	if string.find(qLow, "find ", 1, true)
		or string.find(qLow, "deliver", 1, true)
		or string.find(qLow, "collect", 1, true)
		or string.find(qLow, "daily", 1, true)
	then
		return true
	end
	return false
end

function QuestManager.LoadFromModule()
	local now = os.clock()
	if QuestManager.State.Loaded and (now - QuestManager.State.LastLoad) < 60 and #QuestManager.State.Records > 0 then
		return QuestManager.State.Records
	end
	QuestManager.State.LastLoad = now

	local modInst = RemoteResolver.Get("Chest.Modules.QuestManager")
	if not modInst or not modInst:IsA("ModuleScript") then
		return QuestManager.State.Records
	end

	local ok, data = pcall(require, modInst)
	if not ok or type(data) ~= "table" then
		return QuestManager.State.Records
	end

	local parsed = {}
	for key, entry in pairs(data) do
		if type(entry) == "table" then
			local qName = (type(entry.Name) == "string" and entry.Name) or (type(key) == "string" and key) or nil
			local mobName = type(entry.Mob) == "string" and entry.Mob or nil
			local reqLvl = tonumber(entry.Level)
			local isDaily = entry.DailyQuest == true
			local isOneTime = entry.OneTimeQuest == true
			local isSpecial = entry.SpecialQuest == true
			local amt = tonumber(entry.Ammount) or tonumber(entry.Amount) or 1
			local isBoss = (amt <= 1) or (entry.Boss == true)

			if qName and mobName and reqLvl and not isDaily and not isOneTime and not isSpecial and not isNonMobQuest(qName, mobName) then
				local qPos = nil
				if typeof(entry.CFrame) == "CFrame" then
					qPos = entry.CFrame.Position
				elseif typeof(entry.Position) == "Vector3" then
					qPos = entry.Position
				end
				table.insert(parsed, {
					QuestName = qName,
					MobName = mobName,
					Level = reqLvl,
					Amount = amt,
					IsBoss = isBoss,
					Position = qPos,
				})
			end
		end
	end

	table.sort(parsed, function(a, b)
		if a.Level == b.Level then
			if a.IsBoss ~= b.IsBoss then
				return not a.IsBoss
			end
			return a.QuestName < b.QuestName
		end
		return a.Level < b.Level
	end)

	QuestManager.State.Records = parsed
	QuestManager.State.Loaded = true
	return parsed
end

function QuestManager.SelectBestQuest(playerLevel, nav, root)
	local records = QuestManager.LoadFromModule()
	local state = QuestManager.State
	local now = os.clock()
	local best = nil

	for _, rec in ipairs(records) do
		if rec.Level <= playerLevel then
			local qKey = rec.QuestName
			local blockedUntil = state.Blacklist[qKey]
			local eligible = (not blockedUntil) or (now >= blockedUntil)

			-- If this Boss was previously skipped for 0 mob, verify it actually respawned before re-accepting
			if eligible and rec.IsBoss and state.BossRequireLiveCheck[qKey] and nav and nav.IsBossPresentRemotely then
				local lastProbe = state.BossLiveProbeAt[qKey] or -10
				if (now - lastProbe) >= 2.5 then
					state.BossLiveProbeAt[qKey] = now
					local isLive = nav:IsBossPresentRemotely(rec.MobName)
					if isLive then
						state.BossRequireLiveCheck[qKey] = nil
						state.Blacklist[qKey] = nil
					else
						-- If we are on/near the Boss's island (<= 900 studs), Roblox would stream it if alive -> definitely still dead; silently extend cooldown
						local skipPos = state.BossSkipPos[qKey]
						local sameIsland = (root ~= nil and skipPos ~= nil and (skipPos - root.Position).Magnitude <= 900)
						if sameIsland or (skipPos == nil) then
							state.Blacklist[qKey] = now + 20
							eligible = false
						else
							-- Different island & full cooldown already elapsed -> allow 1 clean check (and clear flag until next skip)
							state.BossRequireLiveCheck[qKey] = nil
						end
					end
				else
					eligible = false
				end
			end

			if eligible then
				best = rec
			end
		else
			break
		end
	end

	return best
end

function QuestManager.GetNpcCFrame(npc)
	if not npc then
		return nil
	end
	if npc.Root and npc.Root.Parent and npc.Root:IsA("BasePart") then
		return npc.Root.CFrame
	end
	if npc.Model and npc.Model.Parent then
		if npc.Model:IsA("BasePart") then
			return npc.Model.CFrame
		end
		local ok, cf = pcall(npc.Model.GetPivot, npc.Model)
		if ok and typeof(cf) == "CFrame" and cf.Position.Magnitude > 5 then
			return cf
		end
	end
	return npc.CachedCFrame
end

function QuestManager.ScanNpcs()
	local now = os.clock()
	if #QuestManager.State.CachedNpcs > 0 and (now - QuestManager.State.LastNpcScan) < 25 then
		return QuestManager.State.CachedNpcs
	end
	QuestManager.State.LastNpcScan = now

	local list = {}
	local seenNames = {}
	local function extractNpcLevel(obj)
		local lvl = tonumber(obj:GetAttribute("LevelMin"))
			or tonumber(obj:GetAttribute("Level"))
			or tonumber(obj:GetAttribute("Lvl"))
			or tonumber(string.match(obj.Name, "(%d+)"))
		if not lvl then
			for _, vn in ipairs({ "Level", "Lvl", "LevelMin", "LevelRequire" }) do
				local vObj = obj:FindFirstChild(vn)
				if vObj and vObj:IsA("ValueBase") then
					local n = tonumber(vObj.Value)
					if n and n > 0 then
						lvl = n
						break
					end
				end
			end
		end
		return lvl or 0
	end

	local function checkNpcObj(obj)
		if obj:IsA("BasePart") or obj:IsA("Model") then
			local low = string.lower(obj.Name)
			local isIgnored = string.find(low, "daily", 1, true) ~= nil or string.find(low, "find", 1, true) ~= nil
			local hasQuestTag = string.find(low, "quest", 1, true) ~= nil
				or string.match(low, "lvl%s*%d+") ~= nil
				or string.match(low, "level%s*%d+") ~= nil
			local isQuest = (not isIgnored) and hasQuestTag
			if isQuest and not seenNames[obj.Name] then
				local rootPart = nil
				local cf = nil
				if obj:IsA("BasePart") then
					rootPart = obj
					if obj.Position.Magnitude > 5 then
						cf = obj.CFrame
					end
				else
					rootPart = obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart")
					if rootPart and rootPart.Position.Magnitude > 5 then
						cf = rootPart.CFrame
					else
						local ok, piv = pcall(obj.GetPivot, obj)
						if ok and typeof(piv) == "CFrame" and piv.Position.Magnitude > 5 then
							cf = piv
						end
					end
				end
				if cf then
					seenNames[obj.Name] = true
					local lvlMin = extractNpcLevel(obj)
					local lvlMax = tonumber(obj:GetAttribute("LevelMax")) or 99999
					table.insert(list, {
						Model = obj,
						Name = obj.Name,
						Root = rootPart,
						CachedCFrame = cf,
						Level = lvlMin,
						LevelMax = lvlMax,
					})
				end
			end
		end
	end

	local containers = {}
	local wsNpc = workspace:FindFirstChild("AllNPC")
	if wsNpc then table.insert(containers, wsNpc) end
	local rsAllNpc = ReplicatedStorage:FindFirstChild("AllNPC")
	if rsAllNpc then table.insert(containers, rsAllNpc) end
	local rsNpc = ReplicatedStorage:FindFirstChild("NPC")
	if rsNpc then table.insert(containers, rsNpc) end
	local scannedAny = false
	for _, container in ipairs(containers) do
		if container then
			scannedAny = true
			for _, obj in ipairs(container:GetChildren()) do
				checkNpcObj(obj)
				if obj:IsA("Folder") or obj:IsA("BasePart") or obj:IsA("Model") then
					for _, sub in ipairs(obj:GetChildren()) do
						checkNpcObj(sub)
					end
				end
			end
		end
	end
	if not scannedAny then
		for _, obj in ipairs(workspace:GetChildren()) do
			checkNpcObj(obj)
		end
	end

	table.sort(list, function(a, b)
		return a.Level < b.Level
	end)
	QuestManager.State.CachedNpcs = list
	return list
end

function QuestManager.FindNpcForQuest(questRec, playerLevel)
	local list = QuestManager.ScanNpcs()
	if #list == 0 then
		return nil
	end
	local targetLvl = (questRec and questRec.Level) or playerLevel or 0
	local bestNpc = nil
	local bestDiff = math.huge
	for _, npc in ipairs(list) do
		local cf = QuestManager.GetNpcCFrame(npc)
		if cf and npc.Level > 0 then
			local diff = math.abs(npc.Level - targetLvl)
			if npc.Level <= targetLvl and targetLvl <= npc.LevelMax and diff <= 75 then
				if diff < bestDiff then
					bestDiff = diff
					bestNpc = npc
				end
			end
		end
	end
	if not bestNpc then
		for _, npc in ipairs(list) do
			local cf = QuestManager.GetNpcCFrame(npc)
			if cf and npc.Level > 0 then
				local diff = math.abs(npc.Level - targetLvl)
				if diff <= 75 and diff < bestDiff then
					bestDiff = diff
					bestNpc = npc
				end
			end
		end
	end
	return bestNpc
end

function QuestManager.DismissNpcDialogue(player, force)
	local now = os.clock()
	if not force and (now - QuestManager.State.LastDismissAt) < 2.5 then
		return
	end
	QuestManager.State.LastDismissAt = now

	local pGui = player:FindFirstChild("PlayerGui")
	if not pGui then
		return
	end
	for _, gui in ipairs(pGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Name ~= "NavControllerGui" and gui.Enabled then
			local lowName = string.lower(gui.Name)
			if string.find(lowName, "dialogue", 1, true) or string.find(lowName, "dialog", 1, true) or string.find(lowName, "npc", 1, true) then
				gui.Enabled = false
			else
				for _, child in ipairs(gui:GetChildren()) do
					if child:IsA("GuiObject") and child.Visible and child.Name ~= "QuestFrame" and child.Name ~= "QuestBoard" then
						local dLow = string.lower(child.Name)
						if string.find(dLow, "dialogue", 1, true) or string.find(dLow, "dialog", 1, true) or string.find(dLow, "questgiver", 1, true) then
							child.Visible = false
						end
					end
				end
			end
		end
	end
end

function QuestManager.HasActiveQuestGui(player)
	local cache = QuestManager.State.CachedGui
	local questFrame = cache.QuestFrame
	if not questFrame or not questFrame.Parent then
		local pGui = player:FindFirstChild("PlayerGui")
		local mainGui = pGui and pGui:FindFirstChild("MainGui")
		questFrame = mainGui and mainGui:FindFirstChild("QuestFrame")
		cache.QuestFrame = questFrame
		cache.Board = nil
		cache.QuestName = nil
		cache.QuestCount = nil
	end
	if not questFrame or not questFrame:IsA("GuiObject") then
		return false, nil, nil, nil, 0
	end

	local board = cache.Board
	if not board or not board.Parent then
		board = questFrame:FindFirstChild("QuestBoard", true)
		cache.Board = board
		local textFrame = board and board:FindFirstChild("TextFrame")
		cache.QuestName = textFrame and textFrame:FindFirstChild("QuestName")
		cache.QuestCount = textFrame and textFrame:FindFirstChild("QuestCount")
	end

	local visible = questFrame.Visible and (board == nil or board.Visible)
	if not visible then
		return false, nil, nil, nil, 0
	end

	local qNameLbl = cache.QuestName
	local qCountLbl = cache.QuestCount
	local nameText = (qNameLbl and qNameLbl:IsA("TextLabel") and qNameLbl.Text) or ""
	local countText = (qCountLbl and qCountLbl:IsA("TextLabel") and qCountLbl.Text) or ""

	if nameText == "" or nameText == "????" or string.find(countText, "?", 1, true) then
		return false, nil, nil, nil, 0
	end

	local curNum, maxNum = string.match(countText, "(%d+)%s*/%s*(%d+)")
	local curVal = tonumber(curNum) or 0
	local maxVal = tonumber(maxNum)
	if maxVal and curVal >= maxVal then
		return false, nil, nil, nil, curVal
	end

	local boardLvl = tonumber(string.match(nameText, "%[%D*(%d+)%D*%]"))
	if not boardLvl and board then
		for _, sub in ipairs(board:GetDescendants()) do
			if sub:IsA("TextLabel") and sub.Visible then
				local found = tonumber(string.match(sub.Text, "%[%D*(%d+)%D*%]")) or tonumber(string.match(sub.Text, "[Ll][Vv]%.?%s*(%d+)"))
				if found then
					boardLvl = found
					break
				end
			end
		end
	end

	return true, nameText, boardLvl, maxVal, curVal
end

function QuestManager.AbandonActiveQuest(player)
	local now = os.clock()
	if now < QuestManager.State.NextAbandonAt then
		return
	end
	QuestManager.State.NextAbandonAt = now + 1.2
	QuestManager.State.Stage = "AbandonOldQuest"

	task.spawn(function()
		local cancelRem = RemoteResolver.Get("Chest.Remotes.Events.CancelQuestRemote")
		if cancelRem and cancelRem:IsA("RemoteEvent") then
			pcall(cancelRem.FireServer, cancelRem)
		end
		local qRemote = RemoteResolver.Get("Chest.Remotes.Functions.Quest")
		if qRemote and qRemote:IsA("RemoteFunction") then
			pcall(qRemote.InvokeServer, qRemote, "abandon")
			pcall(qRemote.InvokeServer, qRemote, "cancel")
		end

		local pGui = player:FindFirstChild("PlayerGui")
		local mainGui = pGui and pGui:FindFirstChild("MainGui")
		local questFrame = mainGui and mainGui:FindFirstChild("QuestFrame")
		local board = questFrame and questFrame:FindFirstChild("QuestBoard", true)
		if board then
			for _, desc in ipairs(board:GetDescendants()) do
				if desc:IsA("TextButton") or desc:IsA("ImageButton") then
					local low = string.lower(desc.Name)
					local txt = desc:IsA("TextButton") and string.upper(string.gsub(desc.Text, "%s+", "")) or ""
					if txt == "X" or string.find(low, "close", 1, true) or string.find(low, "cancel", 1, true) or string.find(low, "abandon", 1, true) then
						if type(firesignal) == "function" then
							pcall(firesignal, desc.Activated)
							pcall(firesignal, desc.MouseButton1Click)
						end
					end
				end
			end
		end
	end)
end

function QuestManager.MatchQuestFromBoardText(boardText, boardLvl, maxCount)
	local cleanBoard = string.lower(string.gsub(tostring(boardText or ""), "%s*%[.-%]", ""))
	cleanBoard = string.gsub(cleanBoard, "^%s*(.-)%s*$", "%1")
	local records = QuestManager.LoadFromModule()

	if cleanBoard ~= "" then
		local normBoard = normalizeKey(cleanBoard)
		for _, rec in ipairs(records) do
			local cleanMob = string.lower(string.gsub(rec.MobName, "%s*%[.-%]", ""))
			cleanMob = string.gsub(cleanMob, "^%s*(.-)%s*$", "%1")
			local cleanQ = string.lower(string.gsub(rec.QuestName, "%s*%[.-%]", ""))
			cleanQ = string.gsub(cleanQ, "^%s*(.-)%s*$", "%1")
			if cleanMob == cleanBoard
				or cleanQ == cleanBoard
				or (normBoard ~= "" and (normalizeKey(cleanMob) == normBoard or normalizeKey(cleanQ) == normBoard))
			then
				return rec
			end
		end
	end

	local lastTaken = QuestManager.State.LastTakenQuest
	if lastTaken and boardLvl then
		local lastMobLvl = tonumber(string.match(tostring(lastTaken.MobName or ""), "%[%D*(%d+)%D*%]"))
		if lastTaken.Level == boardLvl or lastMobLvl == boardLvl then
			if not maxCount or lastTaken.Amount == maxCount then
				return lastTaken
			end
		end
	end

	if boardLvl then
		local fallback = nil
		for _, rec in ipairs(records) do
			local recMobLvl = tonumber(string.match(tostring(rec.MobName or ""), "%[%D*(%d+)%D*%]"))
			if rec.Level == boardLvl or recMobLvl == boardLvl then
				if maxCount and rec.Amount == maxCount then
					return rec
				end
				fallback = fallback or rec
			end
		end
		if fallback then
			return fallback
		end
	end

	return nil
end

function QuestManager.TriggerTakeAsync(player, candidate)
	if QuestManager.State.Taking then
		return
	end
	local now = os.clock()
	if now < QuestManager.State.NextTakeAt then
		return
	end
	QuestManager.State.NextTakeAt = now + 0.5
	QuestManager.State.Taking = true
	QuestManager.State.Stage = "RemoteTakeQuest"

	task.spawn(function()
		local qRemote = RemoteResolver.Get("Chest.Remotes.Functions.Quest")
		if qRemote and qRemote:IsA("RemoteFunction") then
			pcall(qRemote.InvokeServer, qRemote, "take", candidate.QuestName)
		end

		task.wait(0.18)
		QuestManager.DismissNpcDialogue(player, true)
		local active = QuestManager.HasActiveQuestGui(player)
		if active then
			QuestManager.State.CurrentQuest = candidate
			QuestManager.State.LastTakenQuest = candidate
			QuestManager.State.TargetMobName = candidate.MobName
			QuestManager.State.ActiveIsBoss = candidate.IsBoss == true
			QuestManager.State.RemoteFails[candidate.QuestName] = 0
			QuestManager.State.Stage = "QuestReady"
		else
			local fails = (QuestManager.State.RemoteFails[candidate.QuestName] or 0) + 1
			QuestManager.State.RemoteFails[candidate.QuestName] = fails
			if fails >= 2 then
				QuestManager.State.Blacklist[candidate.QuestName] = os.clock() + 20
				QuestManager.State.RemoteFails[candidate.QuestName] = 0
			end
			QuestManager.State.Stage = "RetryTake"
		end
		QuestManager.State.Taking = false
	end)
end

function QuestManager.BlacklistActiveBoss(player, mobName, durationSec, bossPos)
	local state = QuestManager.State
	local untilAt = os.clock() + (durationSec or 75)
	local targetClean = string.lower(string.gsub(tostring(mobName or ""), "%s*%[.-%]", ""))
	targetClean = string.gsub(targetClean, "^%s*(.-)%s*$", "%1")
	local added = false

	local function markBoss(qName)
		if type(qName) ~= "string" or qName == "" then
			return
		end
		state.Blacklist[qName] = untilAt
		state.BossRequireLiveCheck[qName] = true
		state.BossLiveProbeAt[qName] = 0
		if typeof(bossPos) == "Vector3" and bossPos.Magnitude > 5 then
			state.BossSkipPos[qName] = bossPos
		end
		added = true
	end

	if state.CurrentQuest and state.CurrentQuest.QuestName then
		markBoss(state.CurrentQuest.QuestName)
	end
	if state.LastTakenQuest and state.LastTakenQuest.QuestName and state.LastTakenQuest.IsBoss then
		local lastClean = string.lower(string.gsub(tostring(state.LastTakenQuest.MobName or ""), "%s*%[.-%]", ""))
		lastClean = string.gsub(lastClean, "^%s*(.-)%s*$", "%1")
		if targetClean == "" or lastClean == targetClean then
			markBoss(state.LastTakenQuest.QuestName)
		end
	end
	if targetClean ~= "" then
		for _, rec in ipairs(state.Records) do
			if rec.IsBoss then
				local rClean = string.lower(string.gsub(tostring(rec.MobName or ""), "%s*%[.-%]", ""))
				rClean = string.gsub(rClean, "^%s*(.-)%s*$", "%1")
				if rClean == targetClean then
					markBoss(rec.QuestName)
				end
			end
		end
	end

	state.CurrentQuest = nil
	state.ActiveIsBoss = false
	state.TargetMobName = nil
	QuestManager.AbandonActiveQuest(player)
	return added
end

function QuestManager.Step(player, root, autoAbandonOutdated, nav)
	local state = QuestManager.State
	local now = os.clock()
	if (now - state.LastStepAt) < 0.25 then
		return state.LastStepBlock, state.TargetMobName
	end
	state.LastStepAt = now

	local level = QuestManager.GetPlayerLevel(player)
	QuestManager.DismissNpcDialogue(player, false)

	local bestCandidate = QuestManager.SelectBestQuest(level, nav, root)
	local hasActive, activeBoardText, boardLvl, maxCount, curCount = QuestManager.HasActiveQuestGui(player)

	if hasActive then
		local matched = QuestManager.MatchQuestFromBoardText(activeBoardText, boardLvl, maxCount)
		local activeLvl = (matched and matched.Level) or boardLvl
		local activeIsBoss = (matched and matched.IsBoss) or (maxCount == 1)
		state.ActiveIsBoss = activeIsBoss
		state.ActiveBoardLevel = boardLvl or (matched and tonumber(string.match(tostring(matched.MobName or ""), "%[%D*(%d+)%D*%]"))) or activeLvl

		local hasProgress = (curCount or 0) > 0
		local isOutdated = false
		if isSummonOnlyQuest(activeBoardText, matched and matched.MobName or "", activeLvl or boardLvl, activeIsBoss) then
			isOutdated = true
		elseif matched and state.Blacklist[matched.QuestName] and now < state.Blacklist[matched.QuestName] then
			isOutdated = true
		elseif autoAbandonOutdated and bestCandidate and not hasProgress and not bestCandidate.IsBoss then
			-- Only auto-abandon an untouched (0/x) quest when a HIGHER-level normal mob quest unlocks;
			-- NEVER abandon an in-progress quest (curCount > 0) and NEVER abandon just to chase a Boss quest!
			if activeLvl and activeLvl < bestCandidate.Level then
				isOutdated = true
			elseif not matched and maxCount == 1 and (not boardLvl or boardLvl < bestCandidate.Level) then
				isOutdated = true
			end
		end

		if isOutdated then
			state.CurrentQuest = nil
			state.ActiveIsBoss = false
			state.TargetMobName = bestCandidate and bestCandidate.MobName or nil
			QuestManager.AbandonActiveQuest(player)
			state.LastStepBlock = false
			return false, state.TargetMobName
		end

		state.CurrentQuest = matched
		if matched then
			state.TargetMobName = matched.MobName
		else
			state.TargetMobName = string.gsub(tostring(activeBoardText or ""), "%s*%[.-%]", "")
		end
		state.LastStepBlock = false
		return false, state.TargetMobName
	else
		state.CurrentQuest = nil
		state.ActiveIsBoss = false
		state.ActiveBoardLevel = bestCandidate and (tonumber(string.match(tostring(bestCandidate.MobName or ""), "%[%D*(%d+)%D*%]")) or bestCandidate.Level) or nil
		state.TargetMobName = bestCandidate and bestCandidate.MobName or nil
	end

	if not bestCandidate then
		table.clear(state.Blacklist)
		table.clear(state.BossRequireLiveCheck)
		table.clear(state.BossLiveProbeAt)
		bestCandidate = QuestManager.SelectBestQuest(level, nav, root)
		state.TargetMobName = bestCandidate and bestCandidate.MobName or nil
	end
	if not bestCandidate then
		state.Stage = "WaitQuest (Lv." .. tostring(level) .. ")"
		state.LastStepBlock = true
		return true, nil
	end

	QuestManager.TriggerTakeAsync(player, bestCandidate)
	state.LastStepBlock = false
	return false, bestCandidate.MobName
end

-- ============================================================================
-- MODULE 7: RaidController (v5.62 - Engine-Level Dragon Reset + Anti-Jitter Portal Arrival + Stuck Auto-Reset)
-- ============================================================================
local DEFAULT_RAID_PORTAL_CFRAME = CFrame.new(10964, 133, 1257)
local RAID_DIFFICULTIES = { "Easy", "Normal", "Hard" }

local RaidController = {
	Config = {
		Enabled = false,
		Difficulty = "Normal",
		VoteInterval = 0.65,
		FastVoteInterval = 0.30,
		SafeLeechMode = false,
		WinRewardGraceSec = 0.0,
		SafeHeight = 80,
		LowHpRetreatPercent = 0.30,
		LowHpRecoverPercent = 0.50,
		ArenaRadius = 2500,
		ArenaMinY = 2500,
		LobbyArrivalDist = 8,
		HopInterval = 0.25,
	},
	State = {
		Status = "IDLE",
		InArena = false,
		LowHpRetreating = false,
		CompletedCount = 0,
		FailedCount = 0,
		CurrentTarget = nil,
		CurrentTargetName = "none",
		HitCurrentTarget = false,
		ArenaMobCount = 0,
		HopIndex = 1,
		HopTimer = 0,
		LastArenaAnchor = nil,
		CachedArenaFolder = nil,
		CachedArenaMobs = {},
		LastArenaScan = 0,
		LastBroadScan = 0,
		LobbyCooldownUntil = 0,
		ForcePortalUntil = 0,
		LastWinScan = 0,
		LastHandledClearSig = nil,
		LastClearTriggeredAt = -100,
		WinResetPending = false,
		WinResetAt = 0,
		WinResetChar = nil,
		PostWinResetting = false,
		PostWinResetOldChar = nil,
		PostWinResetStartedAt = 0,
		PostWinRetryStage = 0,
		PostWinRespawnReadyAt = 0,
		PortalTpStuckSince = 0,
		LastStuckResetAt = -100,
		CountedWinThisRun = false,
		NextTpAt = 0,
		NextVoteAt = 0,
		Voting = false,
		VotingStartedAt = 0,
		VoteCount = 0,
		DiedThisRun = false,
		SawEnemiesThisRun = false,
	},
}

local function isGuiVisible(obj)
	local current = obj
	while current do
		if current:IsA("ScreenGui") then
			return current.Enabled
		end
		if current:IsA("GuiObject") and not current.Visible then
			return false
		end
		current = current.Parent
	end
	return false
end

function RaidController.IsInDungeonArena(root)
	if not root then
		return false
	end
	return root.Position.Y >= RaidController.Config.ArenaMinY
end

function RaidController.GetLobbyTarget()
	return DEFAULT_RAID_PORTAL_CFRAME, "Portal (10964,133,1257)"
end

function RaidController.GetDungeonFloor()
	local fl = ReplicatedStorage:GetAttribute("DungeonFloor")
	if type(fl) == "number" then
		return fl
	end
	return tonumber(fl)
end

function RaidController.TryVoteDifficulty()
	local state = RaidController.State
	local cfg = RaidController.Config
	local now = os.clock()

	if now < state.NextVoteAt then
		return false
	end
	if state.Voting and (now - state.VotingStartedAt) < 2.5 then
		return false
	end

	local remote = RemoteResolver.Get("Chest.Remotes.Functions.SelectDungeon")
	if not remote or not remote:IsA("RemoteFunction") then
		return false
	end

	local voteCd = (now < (state.ForcePortalUntil or 0)) and (cfg.FastVoteInterval or 0.30) or cfg.VoteInterval
	state.Voting = true
	state.VotingStartedAt = now
	state.NextVoteAt = now + voteCd
	local diff = tostring(cfg.Difficulty or "Normal")

	task.spawn(function()
		local ok = pcall(remote.InvokeServer, remote, diff)
		if ok then
			state.VoteCount = state.VoteCount + 1
		end
		state.Voting = false
	end)

	return true
end

function RaidController.ResetRunTrackers()
	local state = RaidController.State
	state.WinResetPending = false
	state.WinResetAt = 0
	state.WinResetChar = nil
	state.CountedWinThisRun = false
	state.LastWinScan = 0
end

-- Exact detector for King Legacy's official DungeonClearUI rewards screen
-- ONLY returns true when PlayerGui.DungeonClearUI is actively shown with rewards/countdown
function RaidController.DetectDungeonClearUI(player)
	local pGui = player and player:FindFirstChild("PlayerGui")
	if not pGui then
		return false, nil
	end
	local clearGui = pGui:FindFirstChild("DungeonClearUI")
	if not clearGui or not clearGui:IsA("ScreenGui") or not clearGui.Enabled then
		return false, nil
	end
	local inner = clearGui:FindFirstChild("DungeonClearUI") or clearGui
	if inner:IsA("GuiObject") and not inner.Visible then
		return false, nil
	end

	local rewardCount = 0
	local rewardsNode = inner:FindFirstChild("Rewards", true)
	if rewardsNode then
		for _, child in ipairs(rewardsNode:GetChildren()) do
			if child:IsA("GuiObject") and child.Visible then
				rewardCount = rewardCount + 1
			end
		end
	end

	local timeLbl = inner:FindFirstChild("TimeLabel", true)
	local timeText = (timeLbl and timeLbl:IsA("TextLabel") and isGuiVisible(timeLbl))
		and trimStr(tostring(timeLbl.Text or ""))
		or ""

	local tpLbl = inner:FindFirstChild("TeleportingLabel", true)
	local tpText = (tpLbl and tpLbl:IsA("TextLabel") and isGuiVisible(tpLbl))
		and trimStr(tostring(tpLbl.Text or ""))
		or ""

	local rewardsLbl = inner:FindFirstChild("RewardsLabel", true)
	local rewardsLblVis = (rewardsLbl and rewardsLbl:IsA("TextLabel") and isGuiVisible(rewardsLbl))

	if rewardCount > 0 then
		local sig = tostring(safeInstanceId(clearGui)) .. "|" .. timeText
		return true, sig, true
	end
	if tpText ~= "" and (timeText ~= "" or rewardsLblVis) then
		local sig = tostring(safeInstanceId(clearGui)) .. "|" .. timeText
		return true, sig, false
	end
	return false, nil, false
end

function RaidController.DetectFreshRaidWin(player)
	local state = RaidController.State
	local now = os.clock()
	if (now - (state.LastClearTriggeredAt or -100)) < 15 then
		return false, nil, false
	end
	local isClear, sig, hasRewards = RaidController.DetectDungeonClearUI(player)
	if not isClear or not sig then
		return false, nil, false
	end
	if sig == state.LastHandledClearSig then
		return false, nil, false
	end
	return true, sig, hasRewards
end

-- Multi-layer server-replicated reset that works even in giant Dragon / Beast Fruit forms
-- Stage 1: Official Roblox Engine Reset Signal (replicatesignal ConnectDiedSignalBackend) + ResetButtonCallback + Neck/Dead kill
-- Stage 2/3 (fallback if executor lacks replicatesignal & Dragon rig ignores BreakJoints): Clear fly movers + Void Drop below FallenPartsDestroyHeight
function RaidController.ExecuteServerReset(nav, character, hum, stage)
	local lp = nav and nav.LocalPlayer or Players.LocalPlayer

	-- 1. Exact same server signal fired by Roblox ESC Settings -> Reset Character
	if type(replicatesignal) == "function" and lp then
		pcall(function()
			local sig = lp.ConnectDiedSignalBackend
			if sig then
				replicatesignal(sig)
			end
		end)
	end

	-- 2. Custom ResetButtonCallback BindableEvent (if hooked by the game)
	pcall(function()
		local cb = StarterGui:GetCore("ResetButtonCallback")
		if typeof(cb) == "Instance" and cb:IsA("BindableEvent") then
			cb:Fire()
		end
	end)

	-- 3. Explicit Dead state + Neck joint destruction + BreakJoints
	pcall(function()
		if hum and hum.Parent then
			hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true)
			hum.RequiresNeck = true
			hum:ChangeState(Enum.HumanoidStateType.Dead)
			hum.Health = 0
		end
	end)
	pcall(function()
		if character and character.Parent then
			for _, desc in ipairs(character:GetDescendants()) do
				if desc:IsA("Motor6D") and desc.Name == "Neck" then
					pcall(desc.Destroy, desc)
				end
			end
			character:BreakJoints()
		end
	end)

	-- 4. Stage >= 2 fallback: strip Dragon fly constraints & drop below FallenPartsDestroyHeight so Roblox server kills & respawns
	if (stage or 1) >= 2 and character and character.Parent then
		pcall(function()
			local root = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
			if root and root:IsA("BasePart") then
				for _, child in ipairs(root:GetChildren()) do
					if child:IsA("BodyMover") or child:IsA("AlignPosition") or child:IsA("LinearVelocity") or child:IsA("VectorForce") then
						pcall(child.Destroy, child)
					end
				end
				root.Anchored = false
				local voidY = math.min(-500, tonumber(workspace.FallenPartsDestroyHeight) or -500) - 350
				local dropPos = Vector3.new(root.Position.X, voidY, root.Position.Z)
				notifyTeleportPrepare(dropPos)
				root.AssemblyLinearVelocity = Vector3.new(0, -350, 0)
				root.CFrame = CFrame.new(dropPos)
			end
		end)
	end
end

function RaidController.StartPostWinReset(nav, character, hum, clearSig, countWin)
	local state = RaidController.State
	local now = os.clock()
	if clearSig then
		state.LastHandledClearSig = clearSig
		state.LastClearTriggeredAt = now
	end
	if countWin ~= false and not state.CountedWinThisRun then
		state.CompletedCount = state.CompletedCount + 1
		state.CountedWinThisRun = true
	end
	RaidController.ResetRunTrackers()
	state.InArena = false
	state.LowHpRetreating = false
	state.DiedThisRun = false
	state.SawEnemiesThisRun = false
	state.LastArenaAnchor = nil
	state.CachedArenaFolder = nil
	state.CurrentTarget = nil
	state.CurrentTargetName = "none"
	state.HitCurrentTarget = false
	state.ArenaMobCount = 0
	state.HopIndex = 1
	state.HopTimer = 0
	state.VoteCount = 0
	state.NextVoteAt = 0
	state.NextTpAt = 0
	state.LobbyCooldownUntil = 0
	state.PortalTpStuckSince = 0
	state.ForcePortalUntil = now + 15

	state.PostWinResetting = true
	state.PostWinResetOldChar = character
	state.PostWinResetStartedAt = now
	state.PostWinRetryStage = 1
	state.PostWinRespawnReadyAt = 0
	state.Status = (countWin == false) and "STUCK MODEL -> RESET..." or "WIN -> RESETTING..."

	ActionDispatcher.ClearAimLock()
	TeleportManager.Cancel()
	HitboxExpander.RestoreAll()
	nav:RestoreCollisions()

	RaidController.ExecuteServerReset(nav, character, hum, 1)
end

local IGNORED_WORKSPACE_FOLDERS = {
	map = true,
	effects = true,
	effect = true,
	ignore = true,
	sea = true,
	islands = true,
	island = true,
	allnpc = true,
	lighting = true,
}

-- Full Arena Mob Collector (Throttled + Fast Folder Scan, Zero 60 FPS GetDescendants)
function RaidController.GetArenaMobs(nav, root)
	if not root then
		return {}
	end
	local cfg = RaidController.Config
	local state = RaidController.State
	local now = os.clock()

	if (now - (state.LastArenaScan or 0)) < 0.16 and state.CachedArenaMobs then
		local alive = {}
		for _, entry in ipairs(state.CachedArenaMobs) do
			if nav:IsValidNpc(entry.Model) then
				local mRoot = nav:GetMobRoot(entry.Model)
				if mRoot then
					entry.Pos = mRoot.Position
					entry.Dist = (mRoot.Position - root.Position).Magnitude
					table.insert(alive, entry)
				end
			end
		end
		if #alive > 0 then
			state.CachedArenaMobs = alive
			return alive
		end
	end
	state.LastArenaScan = now

	local list = {}
	local seen = {}
	local minMobY = cfg.ArenaMinY - 150

	local function tryAdd(model)
		if seen[model] or not nav:IsValidNpc(model) then
			return
		end
		local mRoot = nav:GetMobRoot(model)
		if not mRoot then return end
		seen[model] = true
		if mRoot.Position.Y >= minMobY then
			local dist = (mRoot.Position - root.Position).Magnitude
			local horizDist = Vector3.new(mRoot.Position.X - root.Position.X, 0, mRoot.Position.Z - root.Position.Z).Magnitude
			if dist <= cfg.ArenaRadius or horizDist <= cfg.ArenaRadius then
				table.insert(list, {
					Model = model,
					Dist = dist,
					Pos = mRoot.Position,
					Id = safeInstanceId(model),
				})
			end
		end
	end

	local function scanContainerShallow(container)
		if not container or not container.Parent then
			return
		end
		for _, obj in ipairs(container:GetChildren()) do
			if obj:IsA("Model") then
				tryAdd(obj)
			elseif obj:IsA("Folder") then
				for _, sub in ipairs(obj:GetChildren()) do
					if sub:IsA("Model") then
						tryAdd(sub)
					end
				end
			end
		end
	end

	local monsterRoot = workspace:FindFirstChild("Monster")
	if monsterRoot then
		scanContainerShallow(monsterRoot)
	end

	local folder = nav.Config.WorkspaceFolder
	if not folder or not folder.Parent then
		folder = nav:GetDefaultFolder()
		nav.Config.WorkspaceFolder = folder
	end
	if folder and folder.Parent and (not monsterRoot or not folder:IsDescendantOf(monsterRoot)) then
		scanContainerShallow(folder)
	end

	if #list == 0 and state.CachedArenaFolder and state.CachedArenaFolder.Parent then
		scanContainerShallow(state.CachedArenaFolder)
	end

	if #list == 0 then
		if (now - state.LastBroadScan) >= 0.7 then
			state.LastBroadScan = now
			for _, obj in ipairs(workspace:GetChildren()) do
				if obj ~= monsterRoot and not IGNORED_WORKSPACE_FOLDERS[string.lower(obj.Name)] then
					if obj:IsA("Model") then
						tryAdd(obj)
					elseif obj:IsA("Folder") then
						local before = #list
						scanContainerShallow(obj)
						if #list > before then
							state.CachedArenaFolder = obj
						end
					end
				end
			end
		end
	end

	table.sort(list, function(a, b)
		return a.Id < b.Id
	end)

	state.CachedArenaMobs = list
	return list
end

function RaidController.Step(nav, dt, character, root)
	local state = RaidController.State
	local cfg = RaidController.Config
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local now = os.clock()

	if state.PostWinResetting then
		if character == state.PostWinResetOldChar or not hum or hum.Health <= 0 then
			local elapsedReset = now - (state.PostWinResetStartedAt or now)
			if character == state.PostWinResetOldChar then
				if elapsedReset >= 0.55 and (state.PostWinRetryStage or 1) < 2 then
					state.PostWinRetryStage = 2
					RaidController.ExecuteServerReset(nav, character, hum, 2)
				elseif elapsedReset >= 1.35 and (state.PostWinRetryStage or 1) < 3 then
					state.PostWinRetryStage = 3
					RaidController.ExecuteServerReset(nav, character, hum, 3)
				elseif elapsedReset >= 6.5 then
					state.PostWinResetting = false
					state.PostWinResetOldChar = nil
					state.PostWinRetryStage = 0
					state.ForcePortalUntil = now + 10
					state.NextTpAt = 0
					state.LobbyCooldownUntil = 0
				end
			end
			TeleportManager.Cancel()
			HitboxExpander.RestoreAll()
			nav:RestoreCollisions()
			state.Status = string.format("RESET & RESPAWN (S%d %.1fs)", state.PostWinRetryStage or 1, elapsedReset)
			return
		end

		if now < (state.PostWinRespawnReadyAt or 0) then
			nav:RestoreCollisions()
			state.Status = "WIN -> SNAP PORTAL"
			return
		end

		state.PostWinResetting = false
		state.PostWinResetOldChar = nil
		state.PostWinRetryStage = 0
		state.PortalTpStuckSince = 0
		state.InArena = false
		state.LowHpRetreating = false
		state.DiedThisRun = false
		state.SawEnemiesThisRun = false
		state.CountedWinThisRun = false
		state.ForcePortalUntil = now + 10
		state.LobbyCooldownUntil = 0
		state.NextTpAt = 0
		state.NextVoteAt = 0
		state.VoteCount = 0

		-- Immediate portal snap & vote right on first alive frame after respawn
		local lobbyCf, lobbyLabel = RaidController.GetLobbyTarget()
		TeleportManager.InstantToCFrame(root, lobbyCf, lobbyLabel)
		RaidController.TryVoteDifficulty()
	end

	if not hum or hum.Health <= 0 then
		if state.InArena and not state.DiedThisRun then
			state.DiedThisRun = true
			state.FailedCount = state.FailedCount + 1
		end
		state.WinResetPending = false
		TeleportManager.Cancel()
		HitboxExpander.RestoreAll()
		state.LowHpRetreating = false
		state.Status = "DEAD (Waiting End)"
		state.CurrentTarget = nil
		state.CurrentTargetName = "none"
		state.HitCurrentTarget = false
		state.ArenaMobCount = 0
		return
	end

	if hum.Sit then
		hum.Sit = false
	end

	local inArena = RaidController.IsInDungeonArena(root)

	if not state.InArena and inArena then
		RaidController.ResetRunTrackers()
		local staleClear, staleSig = RaidController.DetectDungeonClearUI(nav.LocalPlayer)
		if staleClear and staleSig then
			state.LastHandledClearSig = staleSig
		else
			state.LastHandledClearSig = nil
		end
		state.LowHpRetreating = false
		state.NextVoteAt = 0
		state.Voting = false
		state.ForcePortalUntil = 0
		state.CurrentTarget = nil
		state.HitCurrentTarget = false
		state.HopIndex = 1
		state.HopTimer = 0
	end

	if state.InArena and not inArena then
		local freshWin, clearSig = RaidController.DetectFreshRaidWin(nav.LocalPlayer)
		if freshWin then
			-- Built-in Auto Raid post-win reset: instantly revert giant Fruit model before fast Portal TP
			RaidController.StartPostWinReset(nav, character, hum, clearSig)
			return
		end
		local won = (not state.DiedThisRun and state.SawEnemiesThisRun)
		if won and not state.CountedWinThisRun then
			state.CompletedCount = state.CompletedCount + 1
		end
		RaidController.ResetRunTrackers()
		state.InArena = false
		state.LowHpRetreating = false
		state.DiedThisRun = false
		state.SawEnemiesThisRun = false
		state.LastArenaAnchor = nil
		state.CachedArenaFolder = nil
		state.CurrentTarget = nil
		state.HitCurrentTarget = false
		state.HopIndex = 1
		state.HopTimer = 0
		state.NextTpAt = 0
		state.NextVoteAt = 0
		state.VoteCount = 0
		state.LobbyCooldownUntil = now + 0.1
		HitboxExpander.RestoreAll()
		nav:RestoreCollisions()
		state.Status = won and "WIN -> PORTAL" or "LOBBY -> PORTAL"
		return
	end
	state.InArena = inArena

	if not inArena then
		local freshWinLobby, clearSigLobby = RaidController.DetectFreshRaidWin(nav.LocalPlayer)
		if freshWinLobby then
			RaidController.StartPostWinReset(nav, character, hum, clearSigLobby)
			return
		end
		state.LowHpRetreating = false
		state.CurrentTarget = nil
		state.CurrentTargetName = "none"
		state.HitCurrentTarget = false
		state.ArenaMobCount = 0
		HitboxExpander.RestoreAll()

		if os.clock() < state.LobbyCooldownUntil then
			nav:RestoreCollisions()
			state.Status = "LOBBY (Wait Reset)"
			return
		end

		local lobbyCf, lobbyLabel = RaidController.GetLobbyTarget()
		local horizDist = Vector3.new(lobbyCf.Position.X - root.Position.X, 0, lobbyCf.Position.Z - root.Position.Z).Magnitude
		local vertDiff = math.abs(root.Position.Y - lobbyCf.Position.Y)
		local arrivedAtPortal = (horizDist <= math.max(cfg.LobbyArrivalDist, 14)) and (vertDiff <= 32)
		if not arrivedAtPortal then
			if (state.PortalTpStuckSince or 0) == 0 then
				state.PortalTpStuckSince = now
			end
			-- If giant Dragon/Fruit form keeps rubberbanding / bouncing for >= 2.0s, auto-reset to normal human and snap to portal!
			if horizDist > 18 and (now - state.PortalTpStuckSince) >= 2.0 and (now - (state.LastStuckResetAt or -100)) >= 12 then
				state.LastStuckResetAt = now
				state.PortalTpStuckSince = 0
				RaidController.StartPostWinReset(nav, character, hum, nil, false)
				return
			end
			state.Status = "INSTANT TP -> " .. lobbyLabel
			local tpCd = (now < state.ForcePortalUntil) and 0.08 or 0.25
			if now >= state.NextTpAt then
				state.NextTpAt = now + tpCd
				TeleportManager.InstantToCFrame(root, lobbyCf, lobbyLabel)
			end
			return
		else
			state.PortalTpStuckSince = 0
			nav:RestoreCollisions()
			if root.Position.Y < (lobbyCf.Position.Y - 6) then
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				root.CFrame = lobbyCf
			end

			RaidController.TryVoteDifficulty()
			state.Status = "PORTAL (Vote: " .. cfg.Difficulty .. ")"
		end
		return
	end

	if TeleportManager.State.Active then
		TeleportManager.Cancel()
	end

	local maxHp = hum.MaxHealth
	local hpRatio = (maxHp > 0) and (hum.Health / maxHp) or 1
	local retreatThreshold = cfg.LowHpRetreatPercent or 0.30
	local recoverThreshold = cfg.LowHpRecoverPercent or 0.50
	if hpRatio <= retreatThreshold then
		if not state.LowHpRetreating then
			state.LowHpRetreating = true
			ActionDispatcher.ClearAimLock()
		end
	elseif state.LowHpRetreating and hpRatio >= recoverThreshold then
		state.LowHpRetreating = false
	end

	local safeY = math.clamp(tonumber(cfg.SafeHeight) or 80, 40, 200)
	local isSafeHover = cfg.SafeLeechMode or state.LowHpRetreating

	-- Check official DungeonClearUI every single frame (0ms polling lag -> reset the instant Rewards appear!)
	do
		local freshWin, clearSig, hasRewards = RaidController.DetectFreshRaidWin(nav.LocalPlayer)
		if freshWin then
			if hasRewards then
				-- Server already delivered rewards & rendered DungeonClearUI.Rewards -> reset IMMEDIATELY
				RaidController.StartPostWinReset(nav, character, hum, clearSig)
				return
			else
				if not state.WinResetPending then
					state.WinResetPending = true
					state.WinResetSig = clearSig
					state.WinResetChar = character
					state.WinResetAt = now + 0.12
				elseif now >= (state.WinResetAt or now) then
					RaidController.StartPostWinReset(nav, character, hum, clearSig)
					return
				end
				state.Status = "WIN! REWARD -> INSTANT RESET"
				return
			end
		elseif state.WinResetPending then
			if now >= (state.WinResetAt or now) then
				local pendingSig = state.WinResetSig
				RaidController.StartPostWinReset(nav, character, hum, pendingSig)
				return
			end
			state.Status = "WIN! REWARD -> INSTANT RESET"
			return
		end
	end

	local mobs = RaidController.GetArenaMobs(nav, root)
	state.ArenaMobCount = #mobs

	if #mobs > 0 then
		state.SawEnemiesThisRun = true
		if state.LastHandledClearSig and not RaidController.DetectDungeonClearUI(nav.LocalPlayer) then
			state.LastHandledClearSig = nil
		end

		local hoverY = isSafeHover and safeY or nav.Config.HeightOffset

		local isCastingSkill = ActionDispatcher.State.SkillBusy
			or (now < ActionDispatcher.State.AimLockUntil)
			or (now < ActionDispatcher.State.LockTargetUntil)
		local targetLocked = isCastingSkill
			and state.CurrentTarget ~= nil
			and nav:IsValidNpc(state.CurrentTarget)

		local chosen = nil
		if targetLocked then
			chosen = state.CurrentTarget
			for idx, entry in ipairs(mobs) do
				if entry.Model == chosen then
					state.HopIndex = idx
					break
				end
			end
		else
			if #mobs == 1 then
				state.HopIndex = 1
				state.HopTimer = 0
			else
				if state.HopIndex > #mobs then
					state.HopIndex = 1
					state.HopTimer = 0
					state.HitCurrentTarget = false
				end

				local currentSlotModel = mobs[state.HopIndex].Model
				local currentDiedOrChanged = (state.CurrentTarget ~= nil and state.CurrentTarget ~= currentSlotModel)
					or (state.CurrentTarget ~= nil and not nav:IsValidNpc(state.CurrentTarget))

				if currentDiedOrChanged then
					state.HopTimer = 0
					state.HitCurrentTarget = false
				else
					state.HopTimer = state.HopTimer + dt
					local readyToAdvance = (state.HopTimer >= cfg.HopInterval)
						and (state.HitCurrentTarget or state.HopTimer >= 0.35)

					if readyToAdvance then
						state.HopTimer = 0
						state.HopIndex = (state.HopIndex % #mobs) + 1
						state.HitCurrentTarget = false
					end
				end
			end
			chosen = mobs[state.HopIndex].Model
		end

		if chosen ~= state.CurrentTarget then
			state.CurrentTarget = chosen
			state.HitCurrentTarget = false
		end

		local tRoot = nav:GetMobRoot(chosen)
		if not tRoot then return end
		state.CurrentTargetName = chosen.Name
		state.LastArenaAnchor = tRoot.Position

		HitboxExpander.Apply(mobs, true, nav.Config.HitboxSize)

		local hoverPos
		if isSafeHover then
			local maxMobY = tRoot.Position.Y
			for _, entry in ipairs(mobs) do
				if entry.Pos and entry.Pos.Y > maxMobY then
					maxMobY = entry.Pos.Y
				end
			end
			hoverPos = Vector3.new(tRoot.Position.X, maxMobY + safeY, tRoot.Position.Z)
		else
			hoverPos = tRoot.Position + Vector3.new(0, hoverY, 0)
		end

		local goal
		if isCastingSkill and (tRoot.Position - hoverPos).Magnitude > 0.05 then
			goal = safeHoverLookAt(hoverPos, tRoot.Position)
		else
			goal = CFrame.new(hoverPos) * CFrame.Angles(math.rad(-90), 0, 0)
		end

		local distToGoal = (goal.Position - root.Position).Magnitude
		local snapDist = isSafeHover and 12 or 35
		if distToGoal > snapDist or (isSafeHover and root.Position.Y < (hoverPos.Y - 6)) then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = goal
		else
			local alpha = 1 - (1 - math.clamp(nav.Config.SmoothAlpha, 0.01, 1)) ^ (dt * 60)
			root.CFrame = root.CFrame:Lerp(goal, math.clamp(alpha, 0, 1))
		end

		local dist = (tRoot.Position - root.Position).Magnitude
		local expectedHoverDist = (hoverPos - tRoot.Position).Magnitude
		local attackReach = math.max(nav.Config.AttackRange, expectedHoverDist + 24)
		nav.State.Distance = dist
		nav.State.CandidateCount = #mobs
		nav.State.HopIndex = state.HopIndex

		if state.LowHpRetreating and not cfg.SafeLeechMode then
			state.Status = string.format("LOW HP %d%% -> SAFE ATK (%d)", math.floor(hpRatio * 100 + 0.5), safeY)
		elseif cfg.SafeLeechMode then
			state.Status = isCastingSkill
				and ("SAFE AIM-LOCK (" .. tostring(safeY) .. ")")
				or ("SAFE ATK (" .. tostring(safeY) .. ")")
		else
			if isCastingSkill then
				state.Status = "COMBAT (Skill AIM-LOCK)"
			elseif not state.HitCurrentTarget and #mobs > 1 then
				state.Status = "COMBAT (Hit->Hop)"
			else
				state.Status = "COMBAT (Instant TP)"
			end
		end

		if dist <= attackReach then
			local fired = ActionDispatcher.StepAction(
				nav.LocalPlayer,
				character,
				tRoot.Position,
				true,
				nav.Config.CycleAbilities,
				true,
				root.Position,
				tRoot
			)
			if fired then
				state.HitCurrentTarget = true
			end
		end
	else
		HitboxExpander.RestoreAll()
		state.CurrentTarget = nil
		state.CurrentTargetName = "none"
		state.HitCurrentTarget = false
		nav.State.CandidateCount = 0
		nav.State.Distance = 0

		if not state.SawEnemiesThisRun then
			RaidController.TryVoteDifficulty()
			state.Status = "ARENA (Voting: " .. cfg.Difficulty .. ")"
		else
			local curFloor = RaidController.GetDungeonFloor()
			local floorTag = curFloor and string.format(" (Floor %d)", curFloor) or ""
			state.Status = state.LowHpRetreating
				and string.format("HEAL WAIT %d%% (Safe %d)", math.floor(hpRatio * 100 + 0.5), safeY)
				or ("WAITING_WAVE" .. floorTag)
		end

		if not state.LastArenaAnchor then
			state.LastArenaAnchor = root.Position
		end

		local safeGoal = CFrame.new(state.LastArenaAnchor)
			* CFrame.new(0, safeY, 0)
			* CFrame.Angles(math.rad(-90), 0, 0)
		local distToSafe = (safeGoal.Position - root.Position).Magnitude
		if distToSafe > 35 then
			local step = math.min(distToSafe, TeleportManager.Config.Speed * math.min(dt, 0.1))
			root.CFrame = CFrame.new(root.Position + (safeGoal.Position - root.Position).Unit * step) * safeGoal.Rotation
		elseif distToSafe > 1.5 then
			local alpha = 1 - (1 - math.clamp(nav.Config.SmoothAlpha, 0.01, 1)) ^ (dt * 60)
			root.CFrame = root.CFrame:Lerp(safeGoal, math.clamp(alpha, 0, 1))
		else
			root.CFrame = safeGoal
		end
	end
end

-- ============================================================================
-- MODULE 7.2: BossController (v5.66 - Exact BoardTemplate + Gate of Behemoth T1-T5 & ChestPoint Center TP)
-- ============================================================================
local BOSS_TARGETS = {
	{ Name = "Depth King", Keys = { "depthking", "ancientturtle", "seaturtle" } },
	{ Name = "Drakenfyr, the Inferno King", Keys = { "thirdseadragon", "drakenfyrtheinfernoking", "drakenfyr", "infernoking", "3rddragon", "thirddragon", "draken", "firedragon" } },
	{ Name = "Abyssal Tyrant", Keys = { "seadragon", "abyssaltyrant", "tyrant" } },
	{ Name = "Chaos Kraken", Keys = { "furytentacle", "chaoskraken", "krakententacle", "tentacle", "kraken" } },
	{ Name = "Deepsea Crusher", Keys = { "thirdseaeldritchcrab", "eldritchcrab", "deepseacrusher", "deepseacrab", "giantcrab", "seacrab", "crusher" } },
	{ Name = "Hydra", Keys = { "hydraseaking", "hydrasb", "hydra" } },
	{ Name = "Serpent", Keys = { "serpent", "seaking", "seabeast" } },
	{ Name = "Jack o' Lantern", Keys = { "jackolantern", "jackolatern", "jacklantern", "misterpumpkin" } },
	{ Name = "Chaos Crab", Keys = { "chaoscrab" } },
}

local BOSS_NAME_EXCLUDE = {
	"forger",
	"summon",
	"lore",
	"quest",
	"codex",
	"test",
	"dummy",
	"fortress",
	"voyager",
	"mask",
	"galleon",
	"smasher",
	"fang",
	"scepter",
	"hydrahead",
	"puzzle",
	"picture",
	"board",
	"egg",
	"altar",
	"crystal",
	"spawner",
	"pedestal",
	"shrine",
	"offer",
	"statue",
	"portal",
}

local BOSS_IGNORED_FOLDERS = {
	map = true,
	effects = true,
	effect = true,
	ignore = true,
	islands = true,
	island = true,
	allnpc = true,
	npc = true,
	playercharacters = true,
	lighting = true,
	terrain = true,
	camera = true,
}

local HOP_VISITED_FILE = "ZxT_VisitedServers_v1.json"
local HOP_RESUME_FILE = "ZxT_BossHopState_v1.json"
local HOP_DEFAULT_RELOAD_URL = "https://raw.githubusercontent.com/anhmeke29-glitch/ZxT-Pro/refs/heads/main/ZxT_HUB.lua"

local BossController = {
	Config = {
		Enabled = false,
		AutoServerHop = false,
		TpGateAfterDepthKing = true,
		SavedGatePos = nil,
		HoverHeight = 60,
		HuntHighHP = true,
		HighHPThreshold = 400000,
		HoldSoonMinutes = 5,
		HopWaitSec = 7,
		PostKillGraceSec = 5,
		HitboxSize = 30,
		Selected = {
			["Depth King"] = true,
			["Drakenfyr, the Inferno King"] = true,
			["Abyssal Tyrant"] = true,
			["Chaos Kraken"] = true,
			["Deepsea Crusher"] = true,
			["Serpent"] = true,
			["Hydra"] = true,
			["Jack o' Lantern"] = true,
			["Chaos Crab"] = false,
		},
	},
	State = {
		Status = "IDLE",
		CurrentTarget = nil,
		CurrentTargetName = "none",
		CurrentTargetRoot = nil,
		CurrentTargetWasInWorkspace = false,
		LiveCount = 0,
		KilledCount = 0,
		LiveMap = {},
		UnknownLiveNames = {},
		OfficialNameMap = nil,
		OfficialMapLoaded = false,
		LastScanAt = -10,
		LastBroadScanAt = -10,
		LastPickerAutoScan = -10,
		CachedBosses = {},
		AllLiveModels = {},
		DiscoveredContainers = {},
		LastBossPos = nil,
		LastBossName = nil,
		LastBossCombatAt = 0,
		SafeSeaHoverPos = nil,
		SafeSeaHoverUntil = 0,
		WaterSurfaceY = 20,
		LastWaterCheckAt = -10,
		GateTpPending = false,
		GateTpTargetCf = nil,
		GateTpTargetLabel = nil,
		GateTpTargetPart = nil,
		GateTpYOffset = 3.0,
		GateTpTargetIsChest = false,
		GateTpHoldUntil = 0,
		GateTpStartedAt = 0,
		GateTpArrivedAt = 0,
		GateTpRetryAt = 0,
		GateTpOriginPos = nil,
		DepthChestSeekUntil = 0,
		LastDepthChestScanAt = -10,
		LastChestTouchAt = 0,
		LastPrepareAt = 0,
		RefreshPickerFn = nil,
		NoBossSince = 0,
		MidWaitScanned = false,
		PreHopScanned = false,
		HoldZeroSince = 0,
		LastTimerReadAt = -10,
		CachedTimerInfo = nil,
		SeaTimerAttrName = nil,
		DepthKingTimerObj = nil,
		DepthKingTimerAttr = nil,
		LastDepthKingSearchAt = -20,
		PostKillWaitUntil = 0,
		Hopping = false,
		HopStartedAt = 0,
		NextHopRetryAt = 0,
		LastHopJobId = nil,
		QueuedTeleport = false,
		VisitedJobs = {},
		VisitedLoaded = false,
	},
}

function BossController.GetSelectedCount()
	local n = 0
	for _, def in ipairs(BOSS_TARGETS) do
		if BossController.Config.Selected[def.Name] then
			n = n + 1
		end
	end
	return n
end

local REGION_SHORT_MAP = {
	["united states"] = "US",
	["singapore"] = "SG",
	["germany"] = "DE",
	["united kingdom"] = "UK",
	["japan"] = "JP",
	["netherlands"] = "NL",
	["france"] = "FR",
	["australia"] = "AU",
	["india"] = "IN",
	["brazil"] = "BR",
	["hong kong"] = "HK",
	["south korea"] = "KR",
	["canada"] = "CA",
}

local function parseTimerSeconds(raw)
	if type(raw) == "number" then
		return math.max(0, math.floor(raw))
	end
	if type(raw) ~= "string" then
		return nil
	end
	local h, m, s = string.match(raw, "(%d+)%s*:%s*(%d+)%s*:%s*(%d+)")
	if h and m and s then
		return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s)
	end
	local m2, s2 = string.match(raw, "(%d+)%s*:%s*(%d+)")
	if m2 and s2 then
		return tonumber(m2) * 60 + tonumber(s2)
	end
	return nil
end

local function formatCompactTimer(sec)
	if type(sec) ~= "number" then
		return "--:--"
	end
	sec = math.max(0, math.floor(sec))
	local h = math.floor(sec / 3600)
	local m = math.floor((sec % 3600) / 60)
	local s = sec % 60
	if h > 0 then
		return string.format("%02d:%02d:%02d", h, m, s)
	end
	return string.format("%02d:%02d", m, s)
end

local function readShortServerRegion()
	local regObj = ReplicatedStorage:FindFirstChild("ServerRegion")
	if not regObj or not regObj:IsA("ValueBase") then
		return ""
	end
	local raw = tostring(regObj.Value or "")
	local cleaned = trimStr(string.gsub(raw, "^[Rr]egion%s*:%s*", ""))
	if cleaned == "" then
		return ""
	end
	local short = REGION_SHORT_MAP[string.lower(cleaned)]
	if short then
		return " [" .. short .. "]"
	end
	if #cleaned > 10 then
		cleaned = string.sub(cleaned, 1, 10)
	end
	return " [" .. cleaned .. "]"
end

local function isDepthKingAltarKeyword(name)
	local norm = normalizeKey(tostring(name or ""))
	if norm == "" then
		return false
	end
	return string.find(norm, "depthking", 1, true) ~= nil
		or string.find(norm, "ancientturtle", 1, true) ~= nil
		or string.find(norm, "seaturtle", 1, true) ~= nil
		or string.find(norm, "depthcrystal", 1, true) ~= nil
		or string.find(norm, "depthaltar", 1, true) ~= nil
end

local function extractTimerFromSubtree(rootInst)
	if not rootInst or not rootInst.Parent then
		return nil, nil
	end
	for k, v in pairs(rootInst:GetAttributes()) do
		local low = string.lower(tostring(k))
		if string.find(low, "time", 1, true) or string.find(low, "cd", 1, true) or string.find(low, "cool", 1, true) or string.find(low, "spawn", 1, true) then
			if parseTimerSeconds(v) ~= nil then
				return rootInst, k
			end
		end
	end
	local fallbackLbl = nil
	for _, desc in ipairs(rootInst:GetDescendants()) do
		if desc:IsA("TextLabel") then
			if parseTimerSeconds(desc.Text) ~= nil then
				return desc, nil
			end
			if not fallbackLbl then
				local low = string.lower(desc.Name)
				if string.find(low, "time", 1, true) or string.find(low, "count", 1, true) or string.find(low, "cd", 1, true) then
					fallbackLbl = desc
				end
			end
		elseif desc:IsA("ValueBase") then
			local low = string.lower(desc.Name)
			if string.find(low, "time", 1, true) or string.find(low, "left", 1, true) or string.find(low, "cd", 1, true) or string.find(low, "spawn", 1, true) then
				if parseTimerSeconds(desc.Value) ~= nil then
					return desc, nil
				end
			end
		end
	end
	return fallbackLbl, nil
end

function BossController.TryCacheDepthKingAltar(model)
	if not model or not model.Parent then
		return false
	end
	local st = BossController.State
	if st.DepthKingTimerObj and st.DepthKingTimerObj.Parent then
		return true
	end
	local obj, attr = extractTimerFromSubtree(model)
	if not obj then
		local par = model.Parent
		if par and par ~= workspace and par ~= ReplicatedStorage and string.lower(par.Name) ~= "island" and string.lower(par.Name) ~= "islands" then
			obj, attr = extractTimerFromSubtree(par)
		end
	end
	if obj then
		st.DepthKingTimerObj = obj
		st.DepthKingTimerAttr = attr
		return true
	end
	return false
end

local function findDepthKingTimerSource()
	local st = BossController.State
	if st.DepthKingTimerObj and st.DepthKingTimerObj.Parent then
		return st.DepthKingTimerObj, st.DepthKingTimerAttr
	end

	local now = os.clock()
	if (now - (st.LastDepthKingSearchAt or -20)) < 5.0 then
		return nil, nil
	end
	st.LastDepthKingSearchAt = now

	-- 1. Check ReplicatedStorage attributes / top-level values for Depth King / Turtle timers
	for k, v in pairs(ReplicatedStorage:GetAttributes()) do
		local low = string.lower(tostring(k))
		if (string.find(low, "depth", 1, true) or string.find(low, "turtle", 1, true)) and parseTimerSeconds(v) ~= nil then
			st.DepthKingTimerObj = ReplicatedStorage
			st.DepthKingTimerAttr = k
			return ReplicatedStorage, k
		end
	end
	for _, c in ipairs(ReplicatedStorage:GetChildren()) do
		if c:IsA("ValueBase") then
			local low = string.lower(c.Name)
			if (string.find(low, "depth", 1, true) or string.find(low, "turtle", 1, true)) and parseTimerSeconds(c.Value) ~= nil then
				st.DepthKingTimerObj = c
				st.DepthKingTimerAttr = nil
				return c, nil
			end
		end
	end

	-- 2. Targeted fast check across Workspace top children + Island depth 1-3 for named Depth King altar/crystal
	local function checkNamedNode(inst, depth)
		if not inst or not inst.Parent or depth > 3 then
			return nil, nil
		end
		if isDepthKingAltarKeyword(inst.Name) then
			local hum = inst:FindFirstChildOfClass("Humanoid")
			if not hum or string.find(string.lower(hum.Name), "fake", 1, true) then
				local obj, attr = extractTimerFromSubtree(inst)
				if obj then
					return obj, attr
				end
			end
		end
		if depth < 3 and (inst:IsA("Folder") or inst:IsA("Model")) then
			for _, child in ipairs(inst:GetChildren()) do
				if child:IsA("Folder") or child:IsA("Model") or child:IsA("BasePart") then
					local obj, attr = checkNamedNode(child, depth + 1)
					if obj then
						return obj, attr
					end
				end
			end
		end
		return nil, nil
	end

	for _, child in ipairs(workspace:GetChildren()) do
		local low = string.lower(child.Name)
		if low ~= "playercharacters" and low ~= "effects" and low ~= "terrain" and low ~= "camera" then
			if child:IsA("Folder") or child:IsA("Model") then
				local obj, attr = checkNamedNode(child, 1)
				if obj then
					st.DepthKingTimerObj = obj
					st.DepthKingTimerAttr = attr
					return obj, attr
				end
			end
		end
	end

	-- 3. Fallback: locate the "Offer Material" ProximityPrompt crystal and read its countdown BillboardGui
	local bestObj, bestAttr, bestScore = nil, nil, -1
	local scanRoots = {}
	local isl = workspace:FindFirstChild("Island")
	if isl then table.insert(scanRoots, isl) end
	local isls = workspace:FindFirstChild("Islands")
	if isls then table.insert(scanRoots, isls) end
	table.insert(scanRoots, workspace)

	local checkedPrompts = {}
	for _, rootNode in ipairs(scanRoots) do
		for _, desc in ipairs(rootNode:GetDescendants()) do
			if desc:IsA("ProximityPrompt") and not checkedPrompts[desc] then
				checkedPrompts[desc] = true
				local actLow = string.lower(tostring(desc.ActionText or "") .. " " .. tostring(desc.ObjectText or ""))
				if string.find(actLow, "offer", 1, true) or string.find(actLow, "material", 1, true) or string.find(actLow, "depth", 1, true) then
					local cur = desc.Parent
					local depthUp = 0
					while cur and cur ~= workspace and cur ~= isl and cur ~= isls and depthUp < 3 do
						local obj, attr = extractTimerFromSubtree(cur)
						if obj then
							local score = 1
							if isDepthKingAltarKeyword(cur.Name) or (cur.Parent and isDepthKingAltarKeyword(cur.Parent.Name)) then
								score = 10
							elseif string.find(actLow, "offer", 1, true) and string.find(actLow, "material", 1, true) then
								score = 6
							end
							if score > bestScore then
								bestObj, bestAttr, bestScore = obj, attr, score
							end
							break
						end
						cur = cur.Parent
						depthUp = depthUp + 1
					end
				end
			end
		end
		if bestScore >= 6 then
			break
		end
	end

	if bestObj then
		st.DepthKingTimerObj = bestObj
		st.DepthKingTimerAttr = bestAttr
		return bestObj, bestAttr
	end
	return nil, nil
end

local function readDepthKingRawValue()
	local obj, attr = findDepthKingTimerSource()
	if not obj or not obj.Parent then
		return nil
	end
	if attr then
		return obj:GetAttribute(attr)
	end
	if obj:IsA("TextLabel") then
		return obj.Text
	end
	if obj:IsA("ValueBase") then
		return obj.Value
	end
	return nil
end

function BossController.ReadBossTimers(force)
	local st = BossController.State
	local now = os.clock()
	if not force and st.CachedTimerInfo and (now - (st.LastTimerReadAt or -10)) < 0.25 then
		return st.CachedTimerInfo
	end
	st.LastTimerReadAt = now

	local seaRaw = nil
	if st.SeaTimerAttrName then
		seaRaw = ReplicatedStorage:GetAttribute(st.SeaTimerAttrName)
	end
	if seaRaw == nil or seaRaw == "" then
		seaRaw = ReplicatedStorage:GetAttribute("ThirdSeaMonsterSpawnText")
		if seaRaw ~= nil and seaRaw ~= "" then
			st.SeaTimerAttrName = "ThirdSeaMonsterSpawnText"
		else
			for k, v in pairs(ReplicatedStorage:GetAttributes()) do
				local low = string.lower(tostring(k))
				if (string.find(low, "seamonster", 1, true) or string.find(low, "seaboss", 1, true))
					and string.find(low, "spawn", 1, true)
				then
					st.SeaTimerAttrName = k
					seaRaw = v
					break
				end
			end
		end
	end

	local eventRaw = nil
	local tlObj = ReplicatedStorage:FindFirstChild("TimeLeft")
	if tlObj and tlObj:IsA("ValueBase") then
		eventRaw = tlObj.Value
	end

	local seaSec = parseTimerSeconds(seaRaw)
	local eventSec = parseTimerSeconds(eventRaw)

	local function formatTimerOrRaw(sec, raw)
		if type(sec) == "number" then
			return formatCompactTimer(sec), (sec == 0)
		end
		if type(raw) == "string" then
			local cleaned = trimStr(raw)
			if cleaned ~= "" then
				if #cleaned > 20 then
					cleaned = string.sub(cleaned, 1, 20)
				end
				return cleaned, true
			end
		end
		return "--:--", false
	end

	local seaText, seaSpawned = formatTimerOrRaw(seaSec, seaRaw)
	local eventText, eventSpawned = formatTimerOrRaw(eventSec, eventRaw)

	local dkSec, dkText, dkSpawned = nil, "--:--", false
	if st.LiveMap and st.LiveMap["Depth King"] == true then
		dkSec = 0
		dkText = "LIVE"
		dkSpawned = true
	else
		local dkRaw = readDepthKingRawValue()
		dkSec = parseTimerSeconds(dkRaw)
		if type(dkSec) == "number" then
			dkText = formatCompactTimer(dkSec)
			dkSpawned = (dkSec == 0)
		elseif type(dkRaw) == "string" then
			local cleaned = trimStr(dkRaw)
			local low = string.lower(cleaned)
			if cleaned ~= "" and not string.find(low, "offer", 1, true) and not string.find(low, "material", 1, true) then
				if #cleaned > 14 then
					cleaned = string.sub(cleaned, 1, 14)
				end
				dkText = cleaned
				dkSpawned = (string.find(low, "spawn", 1, true) ~= nil or string.find(low, "ready", 1, true) ~= nil or string.find(low, "live", 1, true) ~= nil)
			end
		end
	end

	local info = {
		SeaSec = seaSec,
		SeaText = seaText,
		SeaIsSpawned = seaSpawned,
		DKSec = dkSec,
		DKText = dkText,
		DKIsSpawned = dkSpawned,
		EventSec = eventSec,
		EventText = eventText,
		EventIsSpawned = eventSpawned,
		RegionTag = readShortServerRegion(),
	}
	st.CachedTimerInfo = info
	return info
end

function BossController.GetOfficialDisplayName(rawName)
	local st = BossController.State
	if not st.OfficialMapLoaded then
		st.OfficialMapLoaded = true
		st.OfficialNameMap = {}
		pcall(function()
			local chest = ReplicatedStorage:FindFirstChild("Chest")
			local mods = chest and chest:FindFirstChild("Modules")
			local rbl = mods and mods:FindFirstChild("RaidBossList")
			if rbl and rbl:IsA("ModuleScript") then
				local ok, tbl = pcall(require, rbl)
				if ok and type(tbl) == "table" then
					for k, v in pairs(tbl) do
						if type(k) == "string" and type(v) == "table" then
							local disp = v.Name or v.DisplayName or v.BossName
							if type(disp) == "string" and disp ~= "" then
								st.OfficialNameMap[k] = disp
								st.OfficialNameMap[normalizeKey(k)] = disp
							end
						end
					end
				end
			end
		end)
	end
	local map = st.OfficialNameMap
	if map and type(rawName) == "string" then
		local direct = map[rawName] or map[normalizeKey(rawName)]
		if direct and direct ~= "" then
			return direct
		end
	end
	return tostring(rawName or "Unknown Boss")
end

function BossController.MatchBossDef(modelName)
	local clean = string.gsub(tostring(modelName or ""), "%s*%[.-%]", "")
	local norm = normalizeKey(clean)
	if norm == "" then
		return nil
	end
	for _, ex in ipairs(BOSS_NAME_EXCLUDE) do
		if string.find(norm, ex, 1, true) then
			return nil
		end
	end
	for _, def in ipairs(BOSS_TARGETS) do
		for _, key in ipairs(def.Keys) do
			if norm == key or string.find(norm, key, 1, true) then
				return def
			end
		end
	end
	return nil
end

function BossController.InspectBossModel(nav, model)
	if not model or not model.Parent or not model:IsA("Model") then
		return false, nil, nil, false
	end
	if model == nav.LocalPlayer.Character or Players:GetPlayerFromCharacter(model) then
		return false, nil, nil, false
	end

	local inWorkspace = model:IsDescendantOf(workspace)
	if inWorkspace then
		local allNpc = workspace:FindFirstChild("AllNPC")
		if allNpc and model:IsDescendantOf(allNpc) then
			return false, nil, nil, true
		end
	else
		local chestFolder = ReplicatedStorage:FindFirstChild("Chest")
		if chestFolder and model:IsDescendantOf(chestFolder) then
			return false, nil, nil, false
		end
		local npcFolder = ReplicatedStorage:FindFirstChild("NPC")
		if npcFolder and model:IsDescendantOf(npcFolder) then
			return false, nil, nil, false
		end
	end

	-- Reject interactive props, summon altars ("Offer Material"), countdown crystals, and NPC dialogue rigs
	if model:FindFirstChildWhichIsA("ProximityPrompt", true) or model:FindFirstChildWhichIsA("ClickDetector", true) then
		return false, nil, nil, inWorkspace
	end

	-- MUST have a real living combat Humanoid OR an explicit finite positive Health/HP value
	local hasRealLife = false
	local hum = model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildWhichIsA("Humanoid", true)
	if hum then
		if string.find(string.lower(hum.Name), "fake", 1, true) then
			return false, nil, nil, inWorkspace
		end
		if hum.Health <= 0 or hum.MaxHealth <= 0 or hum.MaxHealth >= 1e12 or hum.Health ~= hum.Health then
			return false, nil, nil, inWorkspace
		end
		hasRealLife = true
	else
		local hpAttr = model:GetAttribute("Health") or model:GetAttribute("HP")
		if type(hpAttr) == "number" then
			if hpAttr <= 0 or hpAttr >= 1e12 or hpAttr ~= hpAttr then
				return false, nil, nil, inWorkspace
			end
			hasRealLife = true
		else
			local hpObj = model:FindFirstChild("Health")
				or model:FindFirstChild("HP")
				or model:FindFirstChild("Health", true)
				or model:FindFirstChild("HP", true)
			if hpObj and (hpObj:IsA("NumberValue") or hpObj:IsA("IntValue")) then
				if hpObj.Value <= 0 or hpObj.Value >= 1e12 or hpObj.Value ~= hpObj.Value then
					return false, nil, nil, inWorkspace
				end
				hasRealLife = true
			end
		end
	end

	if not hasRealLife then
		return false, nil, nil, inWorkspace
	end

	local bRoot = model:FindFirstChild("HumanoidRootPart")
		or model.PrimaryPart
		or model:FindFirstChild("HumanoidRootPart", true)
		or model:FindFirstChild("UpperTorso")
		or model:FindFirstChild("Torso")
		or model:FindFirstChild("Head")
		or model:FindFirstChild("RootPart")
		or model:FindFirstChild("Root")
		or model:FindFirstChild("Hitbox")
		or model:FindFirstChildWhichIsA("BasePart")
		or model:FindFirstChildWhichIsA("BasePart", true)

	local minMag = inWorkspace and 5 or 25

	if bRoot and bRoot:IsA("BasePart") and bRoot.Position.Magnitude > minMag then
		if inWorkspace then
			return true, bRoot, bRoot.Position, true
		else
			return true, nil, bRoot.Position, false
		end
	end

	local ok, piv = pcall(model.GetPivot, model)
	if ok and typeof(piv) == "CFrame" and piv.Position.Magnitude > minMag then
		return true, nil, piv.Position, inWorkspace
	end

	local okBox, boxCf = pcall(model.GetBoundingBox, model)
	if okBox and typeof(boxCf) == "CFrame" and boxCf.Position.Magnitude > minMag then
		return true, nil, boxCf.Position, inWorkspace
	end

	return false, nil, nil, inWorkspace
end

local SEA_BOSS_NAMES = {
	["Depth King"] = true,
	["Drakenfyr, the Inferno King"] = true,
	["Abyssal Tyrant"] = true,
	["Chaos Kraken"] = true,
	["Deepsea Crusher"] = true,
	["Hydra"] = true,
	["Serpent"] = true,
}

function BossController.IsSeaBossName(name)
	return SEA_BOSS_NAMES[tostring(name or "")] == true
end

function BossController.NeedsHover()
	local st = BossController.State
	return (st.CurrentTarget ~= nil)
		or (st.GateTpPending == true)
		or (st.SafeSeaHoverPos ~= nil)
end

function BossController.CheckIsOverWater(pos, character)
	if not pos then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList = {}
	if character then
		table.insert(ignoreList, character)
	end
	local seaFolder = workspace:FindFirstChild("SeaMonster")
	if seaFolder then
		table.insert(ignoreList, seaFolder)
	end
	local monsterFolder = workspace:FindFirstChild("Monster")
	if monsterFolder then
		table.insert(ignoreList, monsterFolder)
	end
	params.FilterDescendantsInstances = ignoreList
	local ok, res = pcall(workspace.Raycast, workspace, Vector3.new(pos.X, math.max(pos.Y + 40, 120), pos.Z), Vector3.new(0, -340, 0), params)
	if not ok or not res then
		return true
	end
	if res.Material == Enum.Material.Water then
		return true
	end
	return false
end

function BossController.GetWaterSurfaceY(pos, character)
	local st = BossController.State
	local now = os.clock()
	if (now - (st.LastWaterCheckAt or -10)) < 0.65 and type(st.WaterSurfaceY) == "number" then
		return st.WaterSurfaceY
	end
	st.LastWaterCheckAt = now
	if pos then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = character and { character } or {}
		local ok, res = pcall(workspace.Raycast, workspace, Vector3.new(pos.X, 260, pos.Z), Vector3.new(0, -360, 0), params)
		if ok and res and res.Material == Enum.Material.Water then
			st.WaterSurfaceY = res.Position.Y
			return st.WaterSurfaceY
		end
	end
	st.WaterSurfaceY = math.max(st.WaterSurfaceY or 20, 16)
	return st.WaterSurfaceY
end

local function getInstCenterPos(inst)
	if not inst or not inst.Parent then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst.Position
	end
	if inst:IsA("PVInstance") then
		local ok, piv = pcall(inst.GetPivot, inst)
		if ok and typeof(piv) == "CFrame" then
			return piv.Position
		end
	end
	local p = inst:FindFirstChildWhichIsA("BasePart", true)
	return p and p.Position or nil
end

function BossController.FindDryGroundNear(targetPos, character)
	if not targetPos then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignoreList = {}
	if character then table.insert(ignoreList, character) end
	local seaF = workspace:FindFirstChild("SeaMonster")
	if seaF then table.insert(ignoreList, seaF) end
	local monF = workspace:FindFirstChild("Monster")
	if monF then table.insert(ignoreList, monF) end
	local effF = workspace:FindFirstChild("Effects")
	if effF then table.insert(ignoreList, effF) end
	params.FilterDescendantsInstances = ignoreList

	local function probeDry(x, startY, z, downDist)
		local ok, res = pcall(workspace.Raycast, workspace, Vector3.new(x, startY, z), Vector3.new(0, -downDist, 0), params)
		if ok and res and res.Material ~= Enum.Material.Water then
			return res.Position + Vector3.new(0, 5.5, 0)
		end
		return nil
	end

	-- 1. Short probe directly under targetPos (lands cleanly inside cave/doorway instead of roof)
	local hit = probeDry(targetPos.X, targetPos.Y + 14, targetPos.Z, 42)
	if hit then
		return hit
	end

	-- 2. High vertical probe straight down onto island surface
	hit = probeDry(targetPos.X, math.max(targetPos.Y + 95, 160), targetPos.Z, 300)
	if hit then
		return hit
	end

	-- 3. Radial dry-ground search around targetPos so we never drop into ocean water
	local offsets = {
		{ 18, 0 }, { -18, 0 }, { 0, 18 }, { 0, -18 },
		{ 35, 35 }, { -35, 35 }, { 35, -35 }, { -35, -35 },
		{ 60, 0 }, { -60, 0 }, { 0, 60 }, { 0, -60 },
	}
	for _, off in ipairs(offsets) do
		hit = probeDry(targetPos.X + off[1], math.max(targetPos.Y + 95, 160), targetPos.Z + off[2], 300)
		if hit then
			return hit
		end
	end
	return nil
end

local DEPTH_CHEST_EXCLUDE = {
	"offer",
	"material",
	"altar",
	"crystal",
	"shop",
	"quest",
	"forger",
	"dummy",
	"boat",
	"ship",
	"spawn",
	"npc",
	"sell",
	"buy",
	"gacha",
	"trade",
	"dealer",
	"portal",
}

local function strHasAny(low, list)
	if not low or low == "" then
		return false
	end
	for _, k in ipairs(list) do
		if string.find(low, k, 1, true) then
			return true
		end
	end
	return false
end

local function stripRichTags(s)
	local noTags = string.gsub(tostring(s or ""), "<[^>]+>", "")
	return trimStr(noTags)
end

local function resolvePartForNode(node)
	if not node or not node.Parent then
		return nil
	end
	if node:IsA("BasePart") then
		return node
	end
	if node:IsA("Model") then
		return node.PrimaryPart
			or node:FindFirstChild("HumanoidRootPart")
			or node:FindFirstChild("Hitbox")
			or node:FindFirstChild("Main")
			or node:FindFirstChild("Base")
			or node:FindFirstChildWhichIsA("BasePart")
			or node:FindFirstChildWhichIsA("BasePart", true)
	end
	return node:FindFirstAncestorWhichIsA("BasePart")
end

local function resolveChestLandingPoint(node)
	if not node or not node.Parent then
		return nil, 2.5
	end
	-- If node is inside a Map container that has ChestPoint, ChestPoint is the exact floor center (Base top Y)
	local mapParent = node.Parent
	if mapParent then
		local cp = mapParent:FindFirstChild("ChestPoint")
		if cp and cp:IsA("BasePart") then
			return cp, 3.0
		end
	end
	if node:IsA("BasePart") then
		local lowN = string.lower(node.Name)
		if lowN == "chestpoint" then
			return node, 3.0
		elseif lowN == "rootpart" then
			return node, 1.8
		end
		return node, 2.2
	end
	if node:IsA("Model") then
		local rp = node:FindFirstChild("RootPart")
		if rp and rp:IsA("BasePart") then
			return rp, 1.8
		end
		local p = resolvePartForNode(node)
		if p then
			return p, 2.2
		end
	end
	local fallback = resolvePartForNode(node)
	return fallback, 2.2
end

local function isTierChestModelName(name)
	local s = trimStr(tostring(name or ""))
	if string.match(s, "^[Tt][1-9]$") ~= nil then
		return true
	end
	if string.match(string.lower(s), "^tier%s*[1-9]$") ~= nil then
		return true
	end
	return false
end

-- Exact probe-verified Depth King reward chest finder:
--   Priority 1: PlayerGui.BoardTemplate (Enabled BillboardGui with "REWARDS" -> Adornee = Gate of Behemoth X.Map.T1..T5)
--   Priority 2: Workspace.Island["Gate of Behemoth*"].Map.T1..T5 (exact live spawned Tier chest model -> ChestPoint/RootPart)
--   Priority 3: Fallback Workspace REWARDS BillboardGui / TouchTransmitter Chest
function BossController.FindDepthKingLiveChest(character, originPos)
	local st = BossController.State
	local lp = Players.LocalPlayer
	local allNpc = workspace:FindFirstChild("AllNPC")
	local playerChars = workspace:FindFirstChild("PlayerCharacters")
	local monsterRoot = workspace:FindFirstChild("Monster")
	local mobRoot = workspace:FindFirstChild("MOB")
	local islFolder = workspace:FindFirstChild("Island")
	local islsFolder = workspace:FindFirstChild("Islands")

	local refPos = originPos
	if not refPos and character then
		local r = character:FindFirstChild("HumanoidRootPart")
		refPos = r and r.Position or nil
	end

	local bestPart, bestPos, bestLabel, bestScore, bestYOff = nil, nil, nil, -1, 3.0

	local function isIgnoredBranch(inst)
		return (allNpc ~= nil and inst:IsDescendantOf(allNpc))
			or (playerChars ~= nil and inst:IsDescendantOf(playerChars))
			or (monsterRoot ~= nil and inst:IsDescendantOf(monsterRoot))
			or (mobRoot ~= nil and inst:IsDescendantOf(mobRoot))
			or (character ~= nil and inst:IsDescendantOf(character))
	end

	local function considerChest(part, label, baseScore, yOff, maxDist)
		if not part or not part.Parent or not part:IsA("BasePart") then
			return
		end
		if isIgnoredBranch(part) then
			return
		end
		local pos = part.Position
		if pos.Magnitude < 25 then
			return
		end
		local dist = refPos and (pos - refPos).Magnitude or 0
		if maxDist and dist > maxDist then
			return
		end
		-- Small distance tie-breaker so cross-map exact chests still win over far-away noise
		local score = baseScore - math.min(dist * 0.0004, 25)
		if score > bestScore then
			bestPart = part
			bestPos = pos
			bestLabel = label
			bestScore = score
			bestYOff = yOff or 3.0
		end
	end

	-- Priority 1: PlayerGui.BoardTemplate (exact official King Legacy REWARDS chest indicator!)
	local pGui = lp and lp:FindFirstChild("PlayerGui")
	if pGui then
		local function checkPlayerBillboard(bb)
			if not bb or not bb.Parent or not bb:IsA("BillboardGui") or not bb.Enabled then
				return
			end
			local ad = bb.Adornee
			if not ad or not ad.Parent or not ad:IsDescendantOf(workspace) then
				return
			end
			local hasRewards = false
			for _, sub in ipairs(bb:GetDescendants()) do
				if sub:IsA("TextLabel") or sub:IsA("TextButton") then
					local clean = string.lower(stripRichTags(sub.Text))
					if clean == "rewards" or clean == "reward" or string.find(clean, "rewards", 1, true) then
						hasRewards = true
						break
					end
				end
			end
			if hasRewards then
				local landPart, yOff = resolveChestLandingPoint(ad)
				if landPart then
					local islandTag = (ad.Parent and ad.Parent.Parent and ad.Parent.Parent ~= workspace) and ad.Parent.Parent.Name or "Chest"
					considerChest(landPart, "Chest " .. ad.Name .. " (" .. islandTag .. ")", 520, yOff, nil)
				end
			end
		end

		local directBoard = pGui:FindFirstChild("BoardTemplate")
		if directBoard then
			checkPlayerBillboard(directBoard)
		end
		for _, child in ipairs(pGui:GetChildren()) do
			if child ~= directBoard and child:IsA("BillboardGui") and child.Enabled and child.Adornee then
				checkPlayerBillboard(child)
			end
		end
	end

	-- Priority 2: Direct scan of Workspace.Island / Islands for Gate of Behemoth* -> Map -> T1..T5 (exact chest model!)
	for _, folder in ipairs({ islFolder, islsFolder, workspace }) do
		if folder then
			for _, isl in ipairs(folder:GetChildren()) do
				local norm = normalizeKey(isl.Name)
				if string.find(norm, "gateofbehemoth", 1, true)
					or string.find(norm, "behemoth", 1, true)
					or string.find(norm, "legacy", 1, true)
				then
					local mapNode = isl:FindFirstChild("Map") or isl
					local chestPoint = mapNode:FindFirstChild("ChestPoint") or isl:FindFirstChild("ChestPoint", true)
					for _, child in ipairs(mapNode:GetChildren()) do
						if child:IsA("Model") and isTierChestModelName(child.Name) then
							local landPart, yOff
							if chestPoint and chestPoint:IsA("BasePart") then
								landPart, yOff = chestPoint, 3.0
							else
								landPart, yOff = resolveChestLandingPoint(child)
							end
							if landPart then
								considerChest(landPart, "Chest " .. child.Name .. " (" .. isl.Name .. ")", 440, yOff, nil)
							end
						end
					end
				end
			end
		end
	end

	if bestPos and bestPart then
		return CFrame.new(bestPos + Vector3.new(0, bestYOff, 0)), bestLabel, bestPart, bestYOff
	end

	-- Priority 3: Fallback scan for any other Workspace REWARDS BillboardGui / TouchTransmitter chest
	local seenPart = {}
	local scanNodes = {}
	local added = {}
	local function addNode(inst)
		if inst and inst.Parent and not added[inst] and not isIgnoredBranch(inst) then
			added[inst] = true
			table.insert(scanNodes, inst)
		end
	end
	for _, fName in ipairs({
		"AllChest", "Chest", "Chests", "Treasure", "Treasures",
		"Rewards", "Drops", "BossChests", "SeaEvents", "Events",
	}) do
		addNode(workspace:FindFirstChild(fName))
	end
	for _, node in ipairs(scanNodes) do
		for _, desc in ipairs(node:GetDescendants()) do
			if desc:IsA("BillboardGui") and desc.Enabled then
				local hasRewardText = false
				for _, sub in ipairs(desc:GetDescendants()) do
					if sub:IsA("TextLabel") or sub:IsA("TextButton") then
						local clean = string.lower(stripRichTags(sub.Text))
						if clean == "rewards" or clean == "reward" or string.find(clean, "rewards", 1, true) then
							hasRewardText = true
							break
						end
					end
				end
				if hasRewardText then
					local part, yOff = resolveChestLandingPoint(desc.Adornee or desc.Parent)
					if part and not seenPart[part] then
						local owner = part:FindFirstAncestorWhichIsA("Model") or part
						if not strHasAny(string.lower(owner.Name .. " " .. part.Name), DEPTH_CHEST_EXCLUDE) then
							seenPart[part] = true
							considerChest(part, "REWARDS (" .. owner.Name .. ")", 230, yOff, 5000)
						end
					end
				end
			elseif desc:IsA("TouchTransmitter") then
				local part = desc.Parent
				if part and part:IsA("BasePart") and not seenPart[part] then
					local owner = part:FindFirstAncestorWhichIsA("Model") or part
					local chain = string.lower(owner.Name .. " " .. part.Name)
					if not strHasAny(chain, DEPTH_CHEST_EXCLUDE) and (string.find(chain, "chest", 1, true) or string.find(chain, "reward", 1, true)) then
						seenPart[part] = true
						considerChest(part, "Chest (" .. owner.Name .. ")", 175, 2.5, 5000)
					end
				end
			end
		end
	end

	if bestPos and bestPart then
		return CFrame.new(bestPos + Vector3.new(0, bestYOff, 0)), bestLabel, bestPart, bestYOff
	end
	return nil, nil, nil, 3.0
end

function BossController.TouchChestPart(root, part)
	if not root or not root.Parent or not part or not part.Parent then
		return
	end
	if type(firetouchinterest) == "function" then
		pcall(firetouchinterest, root, part, 0)
		task.delay(0.06, function()
			if root and root.Parent and part and part.Parent then
				pcall(firetouchinterest, root, part, 1)
			end
		end)
	end
	local cd = part:FindFirstChildWhichIsA("ClickDetector", true)
		or (part.Parent and part.Parent:FindFirstChildWhichIsA("ClickDetector", true))
	if cd and cd.Parent and type(fireclickdetector) == "function" then
		pcall(fireclickdetector, cd)
	end
end

function BossController.FindGateOfBehemothLanding(character, originPos)
	local st = BossController.State

	-- Priority 1 (ALWAYS FIRST): Live Reward Chest (BoardTemplate or Gate of Behemoth X.Map.T1..T5)
	local chestCf, chestLabel, chestPart, chestYOff = BossController.FindDepthKingLiveChest(character, originPos)
	if chestCf then
		return chestCf, chestLabel, chestPart, true, chestYOff
	end

	-- Priority 2: Exact Map.ChestPoint inside Gate of Behemoth* (already inside Chest Room floor center even 1s before T1..T5 appears!)
	local islFolder = workspace:FindFirstChild("Island")
	local islsFolder = workspace:FindFirstChild("Islands")
	local refPos = originPos
	if not refPos and character then
		local r = character:FindFirstChild("HumanoidRootPart")
		refPos = r and r.Position or nil
	end

	local bestCpPart, bestCpLabel, bestCpDist = nil, nil, math.huge
	for _, folder in ipairs({ islFolder, islsFolder, workspace }) do
		if folder then
			for _, isl in ipairs(folder:GetChildren()) do
				local norm = normalizeKey(isl.Name)
				if string.find(norm, "gateofbehemoth", 1, true) or string.find(norm, "behemoth", 1, true) then
					local mapNode = isl:FindFirstChild("Map") or isl
					local cp = mapNode:FindFirstChild("ChestPoint") or isl:FindFirstChild("ChestPoint", true)
					if cp and cp:IsA("BasePart") and cp.Position.Magnitude > 25 then
						local d = refPos and (cp.Position - refPos).Magnitude or 0
						if d < bestCpDist then
							bestCpDist = d
							bestCpPart = cp
							bestCpLabel = "ChestPoint (" .. isl.Name .. ")"
						end
					end
				end
			end
		end
	end
	if bestCpPart then
		return CFrame.new(bestCpPart.Position + Vector3.new(0, 3.0, 0)), bestCpLabel, bestCpPart, false, 3.0
	end

	-- Priority 3: Depth King altar / nearest dry island fallback
	local bestPos, bestLabel, bestScore = nil, nil, -1
	local function consider(pos, label, score)
		if pos and score > bestScore then
			bestPos = pos
			bestLabel = label
			bestScore = score
		end
	end

	local dkObj = st.DepthKingTimerObj
	if not dkObj or not dkObj.Parent then
		BossController.ReadBossTimers(true)
		dkObj = st.DepthKingTimerObj
	end
	if dkObj and dkObj.Parent and dkObj ~= ReplicatedStorage then
		local altarPart = dkObj:IsA("BasePart") and dkObj or dkObj:FindFirstAncestorWhichIsA("BasePart")
		local altarModel = dkObj:FindFirstAncestorWhichIsA("Model")
		local altarPos = (altarPart and altarPart.Position) or getInstCenterPos(altarModel)
		if altarPos and altarPos.Magnitude > 25 then
			consider(altarPos, "Legacy Island (Altar)", 60)
		end
	end

	if not bestPos and refPos then
		local nearestPos, nearestName, nearestDist = nil, nil, 4000
		for _, folder in ipairs({ islFolder, islsFolder }) do
			if folder then
				for _, island in ipairs(folder:GetChildren()) do
					local iPos = getInstCenterPos(island)
					if iPos then
						local d = (iPos - refPos).Magnitude
						if d < nearestDist then
							nearestDist = d
							nearestPos = iPos
							nearestName = island.Name
						end
					end
				end
			end
		end
		if nearestPos then
			consider(nearestPos, "Island (" .. tostring(nearestName) .. ")", 25)
		end
	end

	if not bestPos then
		return nil, nil, nil, false, 3.0
	end

	local dryPos = BossController.FindDryGroundNear(bestPos, character)
	local finalPos = dryPos or (bestPos + Vector3.new(0, 8, 0))
	return CFrame.new(finalPos), bestLabel or "Gate of Behemoth", nil, false, 3.0
end

function BossController.TriggerGateOfBehemothTP(character, originPos)
	local st = BossController.State
	local now = os.clock()
	st.GateTpOriginPos = originPos
	st.DepthChestSeekUntil = now + 18.0
	st.LastDepthChestScanAt = -10
	st.LastChestTouchAt = 0

	local targetCf, targetLabel, targetPart, isChest, yOff = BossController.FindGateOfBehemothLanding(character, originPos)
	if targetCf then
		st.GateTpPending = true
		st.GateTpTargetCf = targetCf
		st.GateTpTargetLabel = targetLabel
		st.GateTpTargetPart = targetPart
		st.GateTpYOffset = yOff or 3.0
		st.GateTpTargetIsChest = (isChest == true)
		st.GateTpStartedAt = now
		st.GateTpHoldUntil = 0
		st.GateTpRetryAt = 0
		st.SafeSeaHoverPos = nil
		st.SafeSeaHoverUntil = 0
		return true
	end
	return false
end

function BossController.ScanBosses(nav, root, forceRefresh)
	local state = BossController.State
	local now = os.clock()
	if not forceRefresh and (now - state.LastScanAt) < 0.35 then
		local stillAlive = {}
		for _, entry in ipairs(state.CachedBosses) do
			if (entry.Def.AutoHighHP and BossController.Config.HuntHighHP) or entry.Def.AutoSea or BossController.Config.Selected[entry.Def.Name] then
				local okAlive, bRoot, bPos, inWs = BossController.InspectBossModel(nav, entry.Model)
				if okAlive and bPos then
					entry.Root = bRoot
					entry.Pos = bPos
					entry.InWorkspace = inWs
					entry.Dist = root and (bPos - root.Position).Magnitude or 0
					table.insert(stillAlive, entry)
				end
			end
		end
		state.CachedBosses = stillAlive
		state.LiveCount = #stillAlive
		return stillAlive
	end

	state.LastScanAt = now
	local liveMap = {}
	local unknownLive = {}
	local unknownSeen = {}
	local found = {}
	local allLive = {}
	local seen = {}

	local function matchModelDef(model)
		local def = BossController.MatchBossDef(model.Name)
		if def then
			return def
		end
		local hum = model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildWhichIsA("Humanoid", true)
		if hum and type(hum.DisplayName) == "string" and hum.DisplayName ~= "" then
			def = BossController.MatchBossDef(hum.DisplayName)
			if def then
				return def
			end
		end
		local dispAttr = model:GetAttribute("DisplayName") or model:GetAttribute("BossName") or model:GetAttribute("MobName")
		if type(dispAttr) == "string" and dispAttr ~= "" then
			def = BossController.MatchBossDef(dispAttr)
			if def then
				return def
			end
		end
		if hum then
			local head = model:FindFirstChild("Head") or model:FindFirstChild("HumanoidRootPart")
			if head then
				local bb = head:FindFirstChildOfClass("BillboardGui")
				if bb then
					for _, sub in ipairs(bb:GetDescendants()) do
						if sub:IsA("TextLabel") and sub.Text ~= "" then
							def = BossController.MatchBossDef(sub.Text)
							if def then
								return def
							end
						end
					end
				end
			end
		end
		return nil
	end

	local function rememberContainer(model)
		local cur = model.Parent
		while cur and cur.Parent and cur.Parent ~= workspace and cur.Parent ~= ReplicatedStorage do
			cur = cur.Parent
		end
		if cur and (cur.Parent == workspace or cur.Parent == ReplicatedStorage) then
			state.DiscoveredContainers[cur] = true
		end
	end

	local seaMonsterFolder = workspace:FindFirstChild("SeaMonster")
	local ghostMonsterFolder = workspace:FindFirstChild("GhostMonster")

	local function isInsideSeaFolder(inst)
		return (seaMonsterFolder ~= nil and inst:IsDescendantOf(seaMonsterFolder))
			or (ghostMonsterFolder ~= nil and inst:IsDescendantOf(ghostMonsterFolder))
	end

	local function findActiveBossBarDef()
		local pGui = nav.LocalPlayer and nav.LocalPlayer:FindFirstChild("PlayerGui")
		local mainGui = pGui and pGui:FindFirstChild("MainGui")
		local starter = mainGui and mainGui:FindFirstChild("StarterFrame")
		if not starter then
			return nil
		end
		local bhb = starter:FindFirstChild("BossesHealthBar")
		local frames = bhb and bhb:FindFirstChild("Frames")
		if frames then
			for _, f in ipairs(frames:GetChildren()) do
				if f:IsA("GuiObject") and f.Visible then
					local d = BossController.MatchBossDef(f.Name)
					if d and d.Name ~= "Chaos Crab" then
						return d
					end
					local hpFrame = f:FindFirstChild("HPFrame")
					local lbl = hpFrame and hpFrame:FindFirstChild("BossName")
					if lbl and lbl:IsA("TextLabel") and lbl.Text ~= "" then
						d = BossController.MatchBossDef(lbl.Text)
						if d and d.Name ~= "Chaos Crab" then
							return d
						end
					end
				end
			end
		end
		return nil
	end

	local function findBossTargetByName(targetName)
		for _, d in ipairs(BOSS_TARGETS) do
			if d.Name == targetName then
				return d
			end
		end
		return nil
	end

	local function isExcludedModelName(rawName)
		local norm = normalizeKey(string.gsub(tostring(rawName or ""), "%s*%[.-%]", ""))
		if norm == "" then
			return true
		end
		for _, ex in ipairs(BOSS_NAME_EXCLUDE) do
			if string.find(norm, ex, 1, true) then
				return true
			end
		end
		return false
	end

	local function tryModel(model, forceSeaFallback)
		if seen[model] or not model:IsA("Model") then
			return false
		end
		seen[model] = true
		local def = matchModelDef(model)
		local isAutoSea = false
		local isAutoHighHP = false

		if not def and not isExcludedModelName(model.Name) then
			local inSea = forceSeaFallback or isInsideSeaFolder(model)
			local hum = model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildWhichIsA("Humanoid", true)
			local isFakeNpcHum = hum and string.find(string.lower(hum.Name), "fake", 1, true) ~= nil
			local realMaxHp = (hum and not isFakeNpcHum and type(hum.MaxHealth) == "number" and hum.MaxHealth < 1e12) and hum.MaxHealth or 0
			if realMaxHp <= 0 then
				local attrMax = model:GetAttribute("MaxHealth") or model:GetAttribute("MaxHP")
				if type(attrMax) == "number" and attrMax < 1e12 then
					realMaxHp = attrMax
				end
			end
			local hasHpObj = (model:GetAttribute("Health") ~= nil) or (model:FindFirstChild("Health") ~= nil) or (model:FindFirstChild("HP") ~= nil)
			local hpThresh = BossController.Config.HighHPThreshold or 400000

			if inSea and ((hum and not isFakeNpcHum) or hasHpObj) then
				local normM = normalizeKey(model.Name)
				if string.find(normM, "crab", 1, true) and not string.find(normM, "chaos", 1, true) then
					def = findBossTargetByName("Deepsea Crusher")
				elseif string.find(normM, "turtle", 1, true) then
					def = findBossTargetByName("Depth King")
				else
					local barDef = findActiveBossBarDef()
					if barDef then
						def = barDef
					else
						def = { Name = BossController.GetOfficialDisplayName(model.Name), AutoSea = true, AutoHighHP = true }
						isAutoSea = true
						isAutoHighHP = true
					end
				end
			elseif model:IsDescendantOf(workspace) and realMaxHp >= hpThresh and hum and not isFakeNpcHum and hum.Health > 0 then
				-- Unlisted high-HP Boss (>= 400k MaxHealth) anywhere in Workspace
				local allNpcFolder = workspace:FindFirstChild("AllNPC")
				if not (allNpcFolder and model:IsDescendantOf(allNpcFolder)) and not Players:GetPlayerFromCharacter(model) then
					def = { Name = BossController.GetOfficialDisplayName(model.Name), AutoHighHP = true }
					isAutoHighHP = true
				end
			end
		end

		if not def then
			return false
		end
		local okAlive, bRoot, bPos, inWs = BossController.InspectBossModel(nav, model)
		if okAlive and bPos then
			-- Skip unlisted >400k HP models locked inside skybox raid/dungeon arenas (Y >= 4500) unless in SeaMonster
			if isAutoHighHP and not isAutoSea and bPos.Y >= 4500 then
				return false
			end
			rememberContainer(model)
			liveMap[def.Name] = true
			if (isAutoHighHP or isAutoSea) and not unknownSeen[def.Name] then
				unknownSeen[def.Name] = true
				table.insert(unknownLive, def.Name)
			end
			local dist = root and (bPos - root.Position).Magnitude or 0
			local entry = {
				Model = model,
				Def = def,
				Root = bRoot,
				Pos = bPos,
				Dist = dist,
				InWorkspace = inWs,
				Alive = true,
			}
			table.insert(allLive, entry)
			-- Hunt if explicitly selected in list, OR if unlisted >=400k HP / Sea Boss while HuntHighHP is ON
			if BossController.Config.Selected[def.Name]
				or ((isAutoHighHP or isAutoSea) and BossController.Config.HuntHighHP)
			then
				table.insert(found, entry)
			end
			return true
		end
		if def and def.Name == "Depth King" then
			BossController.TryCacheDepthKingAltar(model)
		end
		return false
	end

	local function scanContainer(container, depth, forceSeaFallback)
		if not container or not container.Parent or depth > 5 then
			return
		end
		for _, obj in ipairs(container:GetChildren()) do
			if obj:IsA("Model") then
				local matched = tryModel(obj, forceSeaFallback)
				if not matched and depth < 5 and not Players:GetPlayerFromCharacter(obj) and not obj:FindFirstChildOfClass("Humanoid") then
					scanContainer(obj, depth + 1, forceSeaFallback)
				end
			elseif obj:IsA("Folder") then
				local low = string.lower(obj.Name)
				if not BOSS_IGNORED_FOLDERS[low] then
					scanContainer(obj, depth + 1, forceSeaFallback)
				end
			end
		end
	end

	local bossFolders = {}
	local function addScanFolder(inst)
		if inst and inst.Parent then
			table.insert(bossFolders, inst)
		end
	end

	local monsterRoot = workspace:FindFirstChild("Monster")
	if monsterRoot then
		addScanFolder(monsterRoot:FindFirstChild("Boss"))
		addScanFolder(monsterRoot:FindFirstChild("Mon"))
		addScanFolder(monsterRoot)
	end
	for _, wName in ipairs({
		"MOB", "SeaMonster", "GhostMonster", "Boss", "Bosses",
		"WorldBoss", "RaidBoss", "EventBoss", "SeaBoss",
		"Events", "SeaEvents", "Sea", "Halloween",
		"Characters", "Enemies", "Entities", "NPCs",
	}) do
		addScanFolder(workspace:FindFirstChild(wName))
	end
	addScanFolder(nav.Config.WorkspaceFolder)

	-- Distance-culled live bosses in ReplicatedStorage (never ReplicatedStorage.Chest or NPC)
	for _, rName in ipairs({
		"MOB", "Monster", "SeaMonster", "GhostMonster", "Boss",
		"Bosses", "WorldBoss", "EventBoss", "SeaBoss", "SeaEvents",
	}) do
		addScanFolder(ReplicatedStorage:FindFirstChild(rName))
	end
	for container in pairs(state.DiscoveredContainers) do
		if container and container.Parent then
			table.insert(bossFolders, container)
		else
			state.DiscoveredContainers[container] = nil
		end
	end

	local scannedFolders = {}
	for _, folder in ipairs(bossFolders) do
		if folder and folder.Parent and not scannedFolders[folder] then
			scannedFolders[folder] = true
			scanContainer(folder, 1)
		end
	end

	local didBroadScan = false
	if forceRefresh or (now - state.LastBroadScanAt) >= 1.2 then
		didBroadScan = true
		state.LastBroadScanAt = now
		for _, obj in ipairs(workspace:GetChildren()) do
			if not scannedFolders[obj] then
				local low = string.lower(obj.Name)
				if not BOSS_IGNORED_FOLDERS[low] then
					if obj:IsA("Model") then
						local matched = tryModel(obj)
						if not matched and not Players:GetPlayerFromCharacter(obj) and not obj:FindFirstChildOfClass("Humanoid") then
							scanContainer(obj, 2)
						end
					elseif obj:IsA("Folder") then
						scanContainer(obj, 2)
					end
				end
			end
		end
		-- Lightweight depth 1-2 check inside Workspace.Island / Islands for event bosses spawned on temporary islands
		for _, iName in ipairs({ "Island", "Islands" }) do
			local iFolder = workspace:FindFirstChild(iName)
			if iFolder then
				for _, child in ipairs(iFolder:GetChildren()) do
					if child:IsA("Model") then
						if not tryModel(child) then
							for _, sub in ipairs(child:GetChildren()) do
								if sub:IsA("Model") then
									tryModel(sub)
								end
							end
						end
					elseif child:IsA("Folder") then
						for _, sub in ipairs(child:GetChildren()) do
							if sub:IsA("Model") then
								tryModel(sub)
							end
						end
					end
				end
			end
		end
	end

	-- Preserve previously discovered live bosses between broad-scan ticks so they never flicker out
	if not didBroadScan and state.AllLiveModels then
		for _, prevEntry in ipairs(state.AllLiveModels) do
			if prevEntry.Model and not seen[prevEntry.Model] then
				tryModel(prevEntry.Model)
			end
		end
	end

	-- Prefer real Workspace models over ReplicatedStorage streamed-out copies if the same boss appears in both
	local wsDefs = {}
	for _, entry in ipairs(found) do
		if entry.InWorkspace then
			wsDefs[entry.Def.Name] = true
		end
	end
	if next(wsDefs) ~= nil then
		local deduped = {}
		for _, entry in ipairs(found) do
			if entry.InWorkspace or not wsDefs[entry.Def.Name] then
				table.insert(deduped, entry)
			end
		end
		found = deduped
	end

	table.sort(found, function(a, b)
		if a.InWorkspace ~= b.InWorkspace then
			return a.InWorkspace == true
		end
		return a.Dist < b.Dist
	end)

	state.AllLiveModels = allLive
	state.LiveMap = liveMap
	state.UnknownLiveNames = unknownLive
	state.CachedBosses = found
	state.LiveCount = #found
	return found
end

function BossController.LoadVisitedJobs()
	local st = BossController.State
	if st.VisitedLoaded then
		return st.VisitedJobs
	end
	st.VisitedLoaded = true
	local now = os.time()
	local visited = {}

	if type(isfile) == "function" and type(readfile) == "function" then
		local ok, raw = pcall(function()
			if isfile(HOP_VISITED_FILE) then
				return readfile(HOP_VISITED_FILE)
			end
			return nil
		end)
		if ok and type(raw) == "string" and #raw > 2 then
			local dok, parsed = pcall(HttpService.JSONDecode, HttpService, raw)
			if dok and type(parsed) == "table" and parsed.PlaceId == game.PlaceId and type(parsed.Visited) == "table" then
				for jobId, ts in pairs(parsed.Visited) do
					if type(jobId) == "string" and type(ts) == "number" and (now - ts) < 1200 then
						visited[jobId] = ts
					end
				end
			end
		end
	end

	if type(game.JobId) == "string" and game.JobId ~= "" then
		visited[game.JobId] = now
	end
	st.VisitedJobs = visited
	return visited
end

function BossController.SaveVisitedJobs()
	local visited = BossController.LoadVisitedJobs()
	local now = os.time()
	local pruned = {}
	local count = 0
	for jobId, ts in pairs(visited) do
		if type(ts) == "number" and (now - ts) < 1200 then
			pruned[jobId] = ts
			count = count + 1
		end
	end
	if count > 45 then
		pruned = {}
		if type(game.JobId) == "string" and game.JobId ~= "" then
			pruned[game.JobId] = now
		end
	end
	BossController.State.VisitedJobs = pruned

	if type(writefile) == "function" then
		pcall(function()
			local encoded = HttpService:JSONEncode({
				PlaceId = game.PlaceId,
				Visited = pruned,
			})
			writefile(HOP_VISITED_FILE, encoded)
		end)
	end
end

function BossController.MarkJobVisited(jobId)
	if type(jobId) ~= "string" or jobId == "" then
		return
	end
	local visited = BossController.LoadVisitedJobs()
	visited[jobId] = os.time()
	BossController.SaveVisitedJobs()
end

function BossController.SaveHopResume(nav)
	if type(writefile) ~= "function" then
		return
	end
	local selectedCopy = {}
	for _, def in ipairs(BOSS_TARGETS) do
		selectedCopy[def.Name] = BossController.Config.Selected[def.Name] == true
	end
	pcall(function()
		local payload = {
			PlaceId = game.PlaceId,
			SavedAt = os.time(),
			AutoBoss = true,
			AutoServerHop = BossController.Config.AutoServerHop == true,
			TpGateAfterDepthKing = BossController.Config.TpGateAfterDepthKing == true,
			SavedGatePos = BossController.Config.SavedGatePos,
			HoverHeight = BossController.Config.HoverHeight,
			HuntHighHP = BossController.Config.HuntHighHP == true,
			HoldSoonMinutes = BossController.Config.HoldSoonMinutes,
			Selected = selectedCopy,
			CycleAbilities = nav.Config.CycleAbilities == true,
			AutoAuraA = nav.Config.AutoAuraA == true,
			AutoAuraB = nav.Config.AutoAuraB == true,
			AutoAllocate = nav.Config.AutoAllocate == true,
			SelectedStat = nav.Config.SelectedStat,
			WeaponMode = ActionDispatcher.Config.WeaponMode,
			FastCooldown = ActionDispatcher.Config.FastCooldown,
			FastMode = FastModeController.Enabled == true,
		}
		writefile(HOP_RESUME_FILE, HttpService:JSONEncode(payload))
	end)
end

function BossController.ClearHopResume()
	if type(delfile) == "function" and type(isfile) == "function" then
		pcall(function()
			if isfile(HOP_RESUME_FILE) then
				delfile(HOP_RESUME_FILE)
			end
		end)
	elseif type(writefile) == "function" then
		pcall(writefile, HOP_RESUME_FILE, "{}")
	end
end

function BossController.TryResumeAfterHop(nav)
	if type(isfile) ~= "function" or type(readfile) ~= "function" then
		return false
	end
	local ok, raw = pcall(function()
		if isfile(HOP_RESUME_FILE) then
			return readfile(HOP_RESUME_FILE)
		end
		return nil
	end)
	if not ok or type(raw) ~= "string" or #raw < 10 then
		return false
	end

	local dok, saved = pcall(HttpService.JSONDecode, HttpService, raw)
	if not dok or type(saved) ~= "table" or saved.AutoBoss ~= true then
		return false
	end
	if saved.PlaceId ~= game.PlaceId then
		return false
	end
	if type(saved.SavedAt) ~= "number" or (os.time() - saved.SavedAt) > 150 then
		BossController.ClearHopResume()
		return false
	end

	if type(saved.Selected) == "table" then
		for _, def in ipairs(BOSS_TARGETS) do
			if saved.Selected[def.Name] ~= nil then
				BossController.Config.Selected[def.Name] = saved.Selected[def.Name] == true
			end
		end
	end
	BossController.Config.AutoServerHop = saved.AutoServerHop == true
	if type(saved.TpGateAfterDepthKing) == "boolean" then
		BossController.Config.TpGateAfterDepthKing = saved.TpGateAfterDepthKing
	end
	if type(saved.SavedGatePos) == "table" and type(saved.SavedGatePos.X) == "number" and type(saved.SavedGatePos.Y) == "number" and type(saved.SavedGatePos.Z) == "number" then
		BossController.Config.SavedGatePos = { X = saved.SavedGatePos.X, Y = saved.SavedGatePos.Y, Z = saved.SavedGatePos.Z }
	end
	if type(saved.HoverHeight) == "number" then
		BossController.Config.HoverHeight = math.floor(math.clamp(saved.HoverHeight, 20, 140) + 0.5)
	end
	if type(saved.HuntHighHP) == "boolean" then
		BossController.Config.HuntHighHP = saved.HuntHighHP
	end
	if type(saved.HoldSoonMinutes) == "number" then
		BossController.Config.HoldSoonMinutes = math.floor(math.clamp(saved.HoldSoonMinutes, 0, 20) + 0.5)
	end
	nav.Config.CycleAbilities = saved.CycleAbilities == true
	nav.Config.AutoAuraA = saved.AutoAuraA == true
	nav.Config.AutoAuraB = saved.AutoAuraB == true
	nav.Config.AutoAllocate = saved.AutoAllocate == true
	if type(saved.SelectedStat) == "string" and table.find(nav.StatOptions, saved.SelectedStat) then
		nav.Config.SelectedStat = saved.SelectedStat
	end
	if type(saved.WeaponMode) == "string" and table.find(nav.WeaponModes, saved.WeaponMode) then
		ActionDispatcher.Config.WeaponMode = saved.WeaponMode
		ActionDispatcher.InvalidateCache()
	end
	if type(saved.FastCooldown) == "number" then
		ActionDispatcher.Config.FastCooldown = math.clamp(saved.FastCooldown, 0.05, 0.25)
	end
	if saved.FastMode == true then
		FastModeController.SetEnabled(true, false)
	end

	BossController.MarkJobVisited(game.JobId)
	nav:SetAutoBoss(true)
	BossController.State.PostKillWaitUntil = os.clock() + 2.5

	for _, refreshFn in pairs(nav.State.RefreshFns) do
		pcall(refreshFn)
	end
	if BossController.State.RefreshPickerFn then
		pcall(BossController.State.RefreshPickerFn)
	end
	if nav.Config.AutoAuraA or nav.Config.AutoAuraB then
		task.delay(1.5, function()
			if not nav.State.Stopped then
				StatusSync.SyncAurasStep(nav.LocalPlayer, nav.Config)
			end
		end)
	end
	return true
end

function BossController.QueueReloadOnTeleport()
	if BossController.State.QueuedTeleport then
		return
	end
	local qot = (type(queue_on_teleport) == "function" and queue_on_teleport)
		or (type(queueonteleport) == "function" and queueonteleport)
		or (type(syn) == "table" and type(syn.queue_on_teleport) == "function" and syn.queue_on_teleport)
		or (type(fluxus) == "table" and type(fluxus.queue_on_teleport) == "function" and fluxus.queue_on_teleport)
	if not qot then
		return
	end

	local reloadUrl = (type(env.ZxT_ReloadUrl) == "string" and env.ZxT_ReloadUrl ~= "")
		and env.ZxT_ReloadUrl
		or HOP_DEFAULT_RELOAD_URL
	local snippet = string.format(
		'task.wait(2); loadstring(game:HttpGet(%q .. "?hop=" .. tostring(os.time())))()',
		reloadUrl
	)
	local ok = pcall(qot, snippet)
	if ok then
		BossController.State.QueuedTeleport = true
	end
end

local function httpGetJson(url)
	local ok, body = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(body) == "string" and #body > 2 then
		local dok, parsed = pcall(HttpService.JSONDecode, HttpService, body)
		if dok and type(parsed) == "table" then
			return parsed
		end
	end

	local reqFn = (type(request) == "function" and request)
		or (type(http_request) == "function" and http_request)
		or (type(syn) == "table" and type(syn.request) == "function" and syn.request)
	if reqFn then
		local rok, res = pcall(reqFn, { Url = url, Method = "GET" })
		if rok and type(res) == "table" and type(res.Body) == "string" and #res.Body > 2 then
			local dok, parsed = pcall(HttpService.JSONDecode, HttpService, res.Body)
			if dok and type(parsed) == "table" then
				return parsed
			end
		end
	end
	return nil
end

function BossController.FetchHopCandidate()
	local visited = BossController.LoadVisitedJobs()
	local preferred = {}
	local fallbackOpen = {}
	local revisitedFallback = {}

	local function queryOrder(sortOrder, maxPages)
		local cursor = nil
		for _ = 1, maxPages do
			local url = string.format(
				"https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=%s&limit=100%s",
				game.PlaceId,
				sortOrder,
				cursor and ("&cursor=" .. HttpService:UrlEncode(cursor)) or ""
			)
			local data = httpGetJson(url)
			if not data or type(data.data) ~= "table" then
				break
			end
			for _, srv in ipairs(data.data) do
				local sid = type(srv) == "table" and srv.id or nil
				local playing = tonumber(srv.playing) or 0
				local maxP = tonumber(srv.maxPlayers) or 0
				if type(sid) == "string" and sid ~= "" and sid ~= game.JobId and maxP > 0 and playing >= 1 and playing < maxP then
					if not visited[sid] then
						if (maxP - playing) >= 2 then
							table.insert(preferred, sid)
						else
							table.insert(fallbackOpen, sid)
						end
					else
						table.insert(revisitedFallback, sid)
					end
				end
			end
			if #preferred >= 6 then
				break
			end
			cursor = type(data.nextPageCursor) == "string" and data.nextPageCursor ~= "" and data.nextPageCursor or nil
			if not cursor then
				break
			end
		end
	end

	queryOrder("Asc", 3)
	if #preferred == 0 and #fallbackOpen == 0 then
		queryOrder("Desc", 1)
	end

	local pool = (#preferred > 0 and preferred) or (#fallbackOpen > 0 and fallbackOpen) or nil
	if not pool and #revisitedFallback > 0 then
		BossController.State.VisitedJobs = {}
		BossController.MarkJobVisited(game.JobId)
		pool = revisitedFallback
	end

	if pool and #pool > 0 then
		local maxPick = math.min(#pool, 8)
		return pool[math.random(1, maxPick)]
	end
	return nil
end

function BossController.TriggerServerHop(nav)
	local state = BossController.State
	if state.Hopping or nav.State.Stopped or not BossController.Config.Enabled or not BossController.Config.AutoServerHop then
		return
	end
	local now = os.clock()
	if now < state.NextHopRetryAt then
		return
	end

	state.Hopping = true
	state.HopStartedAt = now
	state.Status = "HOP: FINDING SERVER..."

	task.spawn(function()
		BossController.MarkJobVisited(game.JobId)
		BossController.SaveHopResume(nav)
		BossController.QueueReloadOnTeleport()

		local targetJob = BossController.FetchHopCandidate()
		if nav.State.Stopped or not BossController.Config.Enabled or not BossController.Config.AutoServerHop then
			state.Hopping = false
			return
		end

		if targetJob then
			state.LastHopJobId = targetJob
			BossController.MarkJobVisited(targetJob)
			state.Status = "HOPPING SERVER..."
			local ok = pcall(function()
				TeleportService:TeleportToPlaceInstance(game.PlaceId, targetJob, nav.LocalPlayer)
			end)
			if not ok then
				state.Hopping = false
				state.NextHopRetryAt = os.clock() + 4.0
				state.Status = "HOP ERROR -> RETRY"
				return
			end
		else
			state.Status = "HOP: NO SERVER (RETRY)"
			state.Hopping = false
			state.NextHopRetryAt = os.clock() + 6.0
			return
		end

		local tokenTime = state.HopStartedAt
		task.delay(14, function()
			if state.Hopping and state.HopStartedAt == tokenTime and not nav.State.Stopped then
				state.Hopping = false
				state.NextHopRetryAt = os.clock() + 3.0
				state.Status = "HOP TIMEOUT -> RETRY"
			end
		end)
	end)
end

function BossController.Step(nav, dt, character, root)
	local state = BossController.State
	local cfg = BossController.Config
	local hum = character and character:FindFirstChildOfClass("Humanoid")

	if not hum or hum.Health <= 0 then
		TeleportManager.Cancel()
		HitboxExpander.RestoreAll()
		state.Status = "DEAD (Respawning)"
		state.CurrentTarget = nil
		state.CurrentTargetRoot = nil
		state.CurrentTargetWasInWorkspace = false
		state.SafeSeaHoverPos = nil
		return
	end

	if hum.Sit then
		hum.Sit = false
	end

	local prevModel = state.CurrentTarget
	local bosses = BossController.ScanBosses(nav, root, false)
	local chosen = nil

	local now = os.clock()
	local targetHover = math.clamp(tonumber(cfg.HoverHeight) or 55, 20, 140)

	if prevModel then
		for _, entry in ipairs(bosses) do
			if entry.Model == prevModel then
				chosen = entry
				break
			end
		end
		if not chosen then
			local stillAlive = BossController.InspectBossModel(nav, prevModel)
			if not stillAlive and state.CurrentTargetWasInWorkspace then
				state.KilledCount = state.KilledCount + 1
				state.NoBossSince = 0
				state.MidWaitScanned = false
				state.PreHopScanned = false

				local killedDepthKing = (state.LastBossName == "Depth King")
				local startedGateTp = false
				if killedDepthKing and cfg.TpGateAfterDepthKing then
					startedGateTp = BossController.TriggerGateOfBehemothTP(character, state.LastBossPos or root.Position)
					state.PostKillWaitUntil = now + 25
				else
					state.PostKillWaitUntil = now + cfg.PostKillGraceSec
				end

				if not startedGateTp then
					local checkPos = root.Position
					if BossController.IsSeaBossName(state.LastBossName) or BossController.CheckIsOverWater(checkPos, character) then
						local wY = BossController.GetWaterSurfaceY(checkPos, character)
						local safeY = math.max(checkPos.Y, wY + math.max(46, targetHover), 66)
						state.SafeSeaHoverPos = Vector3.new(checkPos.X, safeY, checkPos.Z)
					else
						state.SafeSeaHoverPos = nil
					end
				end
			end
		end
	end

	if not chosen and #bosses > 0 then
		chosen = bosses[1]
	end

	if chosen then
		state.NoBossSince = 0
		state.MidWaitScanned = false
		state.PreHopScanned = false
		state.HoldZeroSince = 0
		state.CurrentTarget = chosen.Model
		state.CurrentTargetName = (chosen.Def and chosen.Def.Name) or chosen.Model.Name
		state.CurrentTargetRoot = chosen.Root
		state.CurrentTargetWasInWorkspace = (chosen.InWorkspace == true)
		state.LastBossPos = chosen.Pos
		state.LastBossName = state.CurrentTargetName
		state.LastBossCombatAt = now
		state.SafeSeaHoverPos = nil
		state.SafeSeaHoverUntil = 0
		state.GateTpPending = false
		state.GateTpTargetCf = nil
		state.GateTpTargetPart = nil
		state.GateTpTargetIsChest = false
		state.GateTpHoldUntil = 0
		state.DepthChestSeekUntil = 0

		local isSeaBoss = BossController.IsSeaBossName(state.CurrentTargetName)
		local isCastingSkill = ActionDispatcher.State.SkillBusy
			or (now < ActionDispatcher.State.AimLockUntil)
			or (now < ActionDispatcher.State.LockTargetUntil)

		if chosen.Root and chosen.Root.Parent then
			local tRoot = chosen.Root
			local origSz = HitboxExpander.OriginalSizes[tRoot] or tRoot.Size
			local hoverY = math.max(origSz.Y * 0.5 + 14, targetHover)
			local desiredY = tRoot.Position.Y + hoverY

			if isSeaBoss or BossController.CheckIsOverWater(tRoot.Position, character) then
				local waterY = BossController.GetWaterSurfaceY(tRoot.Position, character)
				local minSeaSafeY = waterY + math.max(50, targetHover)
				if desiredY < minSeaSafeY then
					desiredY = minSeaSafeY
				end
			end

			HitboxExpander.Apply({ chosen }, true, cfg.HitboxSize)

			local hoverPos = Vector3.new(tRoot.Position.X, desiredY, tRoot.Position.Z)
			local expectedHoverDist = (hoverPos - tRoot.Position).Magnitude
			local attackReach = math.max(nav.Config.AttackRange, expectedHoverDist + 34)

			local goal
			if isCastingSkill and (tRoot.Position - hoverPos).Magnitude > 0.05 then
				goal = safeHoverLookAt(hoverPos, tRoot.Position)
			else
				goal = CFrame.new(hoverPos) * CFrame.Angles(math.rad(-90), 0, 0)
			end

			local distToGoal = (goal.Position - root.Position).Magnitude
			if distToGoal > 35 or (isSeaBoss and root.Position.Y < (desiredY - 12)) then
				if distToGoal > 35 and (now - (state.LastPrepareAt or 0)) >= 0.35 then
					state.LastPrepareAt = now
					TeleportManager.InstantToCFrame(root, goal, chosen.Model.Name)
				else
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
					root.CFrame = goal
				end
			else
				local alpha = 1 - (1 - math.clamp(nav.Config.SmoothAlpha, 0.01, 1)) ^ (dt * 60)
				root.CFrame = root.CFrame:Lerp(goal, math.clamp(alpha, 0, 1))
			end

			local dist = (tRoot.Position - root.Position).Magnitude
			nav.State.Distance = dist
			nav.State.CandidateCount = #bosses

			if isCastingSkill then
				state.Status = string.format("Skill AIM-LOCK (Y:%.0f)", desiredY)
			elseif distToGoal > 35 then
				state.Status = "InstantTP->Boss"
			else
				state.Status = string.format("Attack Boss (Y:%.0f)", desiredY)
			end

			if dist <= attackReach then
				ActionDispatcher.StepAction(
					nav.LocalPlayer,
					character,
					tRoot.Position,
					true,
					nav.Config.CycleAbilities,
					true,
					root.Position,
					tRoot
				)
			end
		else
			local streamY = math.max(chosen.Pos.Y + targetHover, isSeaBoss and 70 or (chosen.Pos.Y + 26))
			local goalPos = Vector3.new(chosen.Pos.X, streamY, chosen.Pos.Z)
			local goal = CFrame.new(goalPos) * CFrame.Angles(math.rad(-90), 0, 0)
			local distToGoal = (goalPos - root.Position).Magnitude
			if distToGoal > 35 then
				if (now - (state.LastPrepareAt or 0)) >= 0.35 then
					state.LastPrepareAt = now
					TeleportManager.InstantToCFrame(root, goal, chosen.Model.Name)
				else
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
					root.CFrame = goal
				end
			else
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				root.CFrame = goal
			end
			nav.State.Distance = (chosen.Pos - root.Position).Magnitude
			nav.State.CandidateCount = #bosses
			state.Status = "InstantTP->StreamBoss"
		end
	else
		HitboxExpander.RestoreAll()
		state.CurrentTarget = nil
		state.CurrentTargetName = BOSS_WAIT_TEXT
		state.CurrentTargetRoot = nil
		state.CurrentTargetWasInWorkspace = false
		nav.State.Distance = 0
		nav.State.CandidateCount = 0

		-- POST-DEPTH KING DYNAMIC LIVE CHEST SEEKER (Upgrade target dynamically the moment REWARDS chest spawns!)
		if not state.GateTpTargetIsChest and now < (state.DepthChestSeekUntil or 0) and (now - (state.LastDepthChestScanAt or -10)) >= 0.35 then
			state.LastDepthChestScanAt = now
			local liveChestCf, liveChestLbl, liveChestPart, liveYOff = BossController.FindDepthKingLiveChest(character, state.GateTpOriginPos or state.LastBossPos or root.Position)
			if liveChestCf then
				state.GateTpPending = true
				state.GateTpTargetCf = liveChestCf
				state.GateTpTargetLabel = liveChestLbl
				state.GateTpTargetPart = liveChestPart
				state.GateTpYOffset = liveYOff or 3.0
				state.GateTpTargetIsChest = true
				state.GateTpStartedAt = now
				state.GateTpHoldUntil = 0
				state.GateTpRetryAt = 0
				state.SafeSeaHoverPos = nil
			end
		end

		-- POST-DEPTH KING IMMEDIATE TP -> LIVE REWARDS CHEST (Exact ChestPoint / T1-T5 center)
		if state.GateTpPending then
			local targetCf = state.GateTpTargetCf
			if not targetCf then
				local foundCf, foundLbl, foundPart, isChest, yOff = BossController.FindGateOfBehemothLanding(character, state.GateTpOriginPos or state.LastBossPos or root.Position)
				targetCf = foundCf
				state.GateTpTargetCf = foundCf
				state.GateTpTargetLabel = foundLbl
				state.GateTpTargetPart = foundPart
				state.GateTpYOffset = yOff or 3.0
				state.GateTpTargetIsChest = (isChest == true)
			end

			if not targetCf or (now - (state.GateTpStartedAt or now)) >= 7.0 then
				state.GateTpPending = false
				state.GateTpTargetCf = nil
				state.GateTpTargetPart = nil
				state.GateTpHoldUntil = 0
				if BossController.CheckIsOverWater(root.Position, character) then
					local wY = BossController.GetWaterSurfaceY(root.Position, character)
					state.SafeSeaHoverPos = Vector3.new(root.Position.X, math.max(root.Position.Y, wY + 50, 66), root.Position.Z)
				else
					nav:RestoreCollisions()
				end
			else
				if state.GateTpTargetPart and state.GateTpTargetPart.Parent then
					local yOff = tonumber(state.GateTpYOffset) or 3.0
					targetCf = CFrame.new(state.GateTpTargetPart.Position + Vector3.new(0, yOff, 0))
					state.GateTpTargetCf = targetCf
				end
				local distGate = (targetCf.Position - root.Position).Magnitude
				local arriveThresh = state.GateTpTargetIsChest and 3.5 or 6
				if distGate > arriveThresh then
					if now >= (state.GateTpRetryAt or 0) then
						state.GateTpRetryAt = now + 0.12
						TeleportManager.InstantToCFrame(root, targetCf, state.GateTpTargetLabel or "Depth Chest")
					else
						root.AssemblyLinearVelocity = Vector3.zero
						root.AssemblyAngularVelocity = Vector3.zero
						root.CFrame = targetCf
					end
					state.CurrentTargetName = state.GateTpTargetLabel or "Depth Chest"
					nav.State.Distance = distGate
					state.Status = state.GateTpTargetIsChest and "TP -> DEPTH CHEST" or "TP -> CHESTPOINT"
					return
				else
					if (state.GateTpHoldUntil or 0) == 0 then
						state.GateTpHoldUntil = now + 0.90
					end
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
					root.CFrame = targetCf
					if state.GateTpTargetIsChest and state.GateTpTargetPart and state.GateTpTargetPart.Parent and (now - (state.LastChestTouchAt or 0)) >= 0.2 then
						state.LastChestTouchAt = now
						BossController.TouchChestPart(root, state.GateTpTargetPart)
					end
					if now >= state.GateTpHoldUntil then
						local wasChest = state.GateTpTargetIsChest
						state.GateTpPending = false
						state.GateTpTargetCf = nil
						state.GateTpTargetPart = nil
						state.GateTpHoldUntil = 0
						state.GateTpArrivedAt = now
						state.SafeSeaHoverPos = nil
						if wasChest then
							state.DepthChestSeekUntil = 0
						end
						nav:RestoreCollisions()
						state.Status = wasChest and "AT DEPTH CHEST (REWARDS)" or "AT GATE (TIM RUONG...)"
						return
					end
					state.CurrentTargetName = state.GateTpTargetLabel or "Depth Chest"
					nav.State.Distance = distGate
					state.Status = state.GateTpTargetIsChest and "OPENING DEPTH CHEST..." or "LANDING GATE..."
					return
				end
			end
		end

		-- NON-DROP SEA SAFETY HOVER: Never drop player into ocean water; release automatically as soon as player moves onto dry land!
		if state.SafeSeaHoverPos then
			if not BossController.CheckIsOverWater(root.Position, character) then
				state.SafeSeaHoverPos = nil
				nav:RestoreCollisions()
			else
				local wY = BossController.GetWaterSurfaceY(root.Position, character)
				local safeMinY = math.max(wY + 46, 64)
				local horizMove = Vector3.new(root.Position.X - state.SafeSeaHoverPos.X, 0, root.Position.Z - state.SafeSeaHoverPos.Z).Magnitude
				if horizMove > 22 then
					-- Player is flying/moving manually -> follow their X/Z instead of pulling them back
					state.SafeSeaHoverPos = Vector3.new(root.Position.X, math.max(root.Position.Y, safeMinY), root.Position.Z)
				end
				if root.Position.Y < (safeMinY - 4) then
					local liftCf = CFrame.new(root.Position.X, safeMinY, root.Position.Z)
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
					root.CFrame = liftCf
					state.SafeSeaHoverPos = liftCf.Position
				end
			end
		else
			if next(nav.State.CollisionCache) ~= nil or nav.State.HoverBV ~= nil then
				nav:RestoreCollisions()
			end
		end

		local selCount = BossController.GetSelectedCount()
		if cfg.AutoServerHop and (selCount > 0 or cfg.HuntHighHP) then
			local now = os.clock()
			if state.Hopping then
				return
			end
			if now < state.PostKillWaitUntil then
				local remainGrace = math.max(1, math.ceil(state.PostKillWaitUntil - now))
				state.Status = "DROP WAIT (" .. tostring(remainGrace) .. "s)"
				return
			end
			if now < state.NextHopRetryAt then
				local remainRetry = math.max(1, math.ceil(state.NextHopRetryAt - now))
				state.Status = "HOP RETRY (" .. tostring(remainRetry) .. "s)"
				return
			end

			local holdMin = tonumber(cfg.HoldSoonMinutes) or 0
			if holdMin > 0 then
				local holdSec = holdMin * 60
				local tInfo = BossController.ReadBossTimers(false)
				local bestPosSec, bestPosTag, bestPosText = nil, nil, nil
				local zeroTag = nil

				if type(tInfo.SeaSec) == "number" and tInfo.SeaSec > 0 and tInfo.SeaSec <= holdSec then
					bestPosSec = tInfo.SeaSec
					bestPosTag = "Sea"
					bestPosText = tInfo.SeaText
				elseif tInfo.SeaIsSpawned then
					zeroTag = "Sea"
				end
				if cfg.Selected["Depth King"] then
					if type(tInfo.DKSec) == "number" and tInfo.DKSec > 0 and tInfo.DKSec <= holdSec then
						if not bestPosSec or tInfo.DKSec < bestPosSec then
							bestPosSec = tInfo.DKSec
							bestPosTag = "DK"
							bestPosText = tInfo.DKText
						end
					elseif tInfo.DKIsSpawned and not zeroTag then
						zeroTag = "DK"
					end
				end
				if type(tInfo.EventSec) == "number" and tInfo.EventSec > 0 and tInfo.EventSec <= holdSec then
					if not bestPosSec or tInfo.EventSec < bestPosSec then
						bestPosSec = tInfo.EventSec
						bestPosTag = "Evt"
						bestPosText = tInfo.EventText
					end
				elseif tInfo.EventIsSpawned and not zeroTag then
					zeroTag = "Evt"
				end

				if bestPosSec then
					state.NoBossSince = 0
					state.MidWaitScanned = false
					state.PreHopScanned = false
					state.HoldZeroSince = 0
					state.Status = string.format("HOLD SV (%s %s)", bestPosTag, bestPosText)
					return
				elseif zeroTag then
					if (state.HoldZeroSince or 0) == 0 then
						state.HoldZeroSince = now
					end
					if (now - state.HoldZeroSince) < 20 then
						state.NoBossSince = 0
						state.MidWaitScanned = false
						state.PreHopScanned = false
						state.Status = string.format("HOLD SV (%s SPAWN)", zeroTag)
						return
					end
				else
					state.HoldZeroSince = 0
				end
			else
				state.HoldZeroSince = 0
			end

			if state.NoBossSince == 0 then
				local initRecheck = BossController.ScanBosses(nav, root, true)
				if #initRecheck > 0 then
					return
				end
				state.NoBossSince = now
				state.MidWaitScanned = false
				state.PreHopScanned = false
			end
			local elapsed = now - state.NoBossSince
			if not state.MidWaitScanned and elapsed >= (cfg.HopWaitSec * 0.5) then
				state.MidWaitScanned = true
				local recheck = BossController.ScanBosses(nav, root, true)
				if #recheck > 0 then
					state.NoBossSince = 0
					return
				end
			end
			if elapsed >= cfg.HopWaitSec then
				if not state.PreHopScanned then
					state.PreHopScanned = true
					local finalRecheck = BossController.ScanBosses(nav, root, true)
					if #finalRecheck > 0 then
						state.NoBossSince = 0
						return
					end
				end
				BossController.TriggerServerHop(nav)
			else
				local remain = math.max(1, math.ceil(cfg.HopWaitSec - elapsed))
				state.Status = "NO BOSS -> HOP " .. tostring(remain) .. "s"
			end
		elseif (now - (state.GateTpArrivedAt or 0)) < 25 then
			state.Status = "AT GATE (MO RUONG THU CONG)"
		elseif state.SafeSeaHoverPos then
			state.Status = "SAFE AIR (Chong rot bien)"
		else
			state.Status = "WAIT SPAWN (" .. tostring(selCount) .. "/" .. tostring(#BOSS_TARGETS) .. (cfg.HuntHighHP and " +400k" or "") .. ")"
		end
	end
end

-- ============================================================================
-- MODULE 7.3: Sea2Controller (v5.79 - Exact SecondSeaProgression & QuestProgression Completion Detection + Session Resume at Elite Pirate)
-- ============================================================================
local SEA2_MIN_LEVEL = 2250
local SEA2_PLACE_IDS = {
	[4520749081] = 1,
	[6381829480] = 2,
	[15759515082] = 3,
}

-- Exact Sea 1 coordinates verified from live probe (used only as fallback if NPC hasn't streamed yet)
local SEA1_TRAVELER_FALLBACK_CF = CFrame.new(2588, 97, -1879)
local SEA1_ELITE_PIRATE_FALLBACK_CF = CFrame.new(-2163, 18, -3988)
local SEA1_FISHLAND_FALLBACK_CF = CFrame.new(-1677, 46, 6543)

local SEA2_POS_BUTTON_WORDS = {
	"yes",
	"accept",
	"confirm",
	"sure",
	"okay",
	"ok",
	"next",
	"continue",
	"talk",
	"travel",
	"sail",
	"teleport",
	"second sea",
	"new world",
	"sea 2",
	"go",
	"ready",
	"give",
	"hand",
	"deliver",
	_vn("~C4~91~E1~BB~93ng ~C3~BD"),
	_vn("ti~E1~BA~BFp t~E1~BB~A5c"),
	_vn("ch~E1~BA~A5p nh~E1~BA~ADn"),
	_vn("x~C3~A1c nh~E1~BA~ADn"),
	_vn("c~C3~B3"),
	_vn("~C4~91~C3~BAng"),
	_vn("~C4~91~C6~B0~E1~BB~A3c"),
	_vn("v~C3~A2ng"),
	_vn("s~E1~BA~B5n s~C3~A0ng"),
	_vn("n~C3~B3i chuy~E1~BB~87n"),
}

local SEA2_NEG_BUTTON_WORDS = {
	"no",
	"nope",
	"cancel",
	"decline",
	"close",
	"exit",
	"leave",
	"nevermind",
	"never mind",
	"back",
	"later",
	"not now",
	"reject",
	_vn("kh~C3~B4ng"),
	_vn("h~E1~BB~A7y"),
	_vn("~C4~91~C3~B3ng"),
	_vn("tho~C3~A1t"),
	_vn("t~E1~BB~AB ch~E1~BB~91i"),
}

local SEA2_IGNORED_GUI_NAMES = {
	navcontrollergui = true,
	chat = true,
	bubblechat = true,
	proximityprompts = true,
	statsframe = true,
	shopframe = true,
	inventory_frame = true,
	settingsframe = true,
	battlepass_frame = true,
	gacha_frame = true,
	tradeframe = true,
	tradingframe = true,
	crewframe = true,
	mapframe = true,
	serverbrowserframe = true,
	dropslistframe = true,
	dropboostframe = true,
	updatelogframe = true,
	questframe = true,
	baseframe = true,
	baseframeog = true,
	bosseshealthbar = true,
	allies = true,
	allyframe = true,
	globalgiftmainframe = true,
	popup = true,
}

local Sea2Controller = {
	Config = {
		Enabled = false,
		MinLevel = SEA2_MIN_LEVEL,
		HopInterval = 0.25,
	},
	State = {
		Status = "IDLE",
		Stage = "IDLE",
		CurrentSea = nil,
		HasMap = false,
		HasBringMapQuest = false,
		HasOtherQuest = false,
		HasQuestAccepted = false,
		HasSea2Access = false,
		ConfirmedSea2Unlocked = false,
		DirectTakeBusy = false,
		DirectTakeTriedAt = -10,
		BringMapQuestKey = nil,
		AbandonWaitUntil = 0,
		LastProgressCheck = -10,
		TravelerTalkCount = 0,
		TravelerStepStartedAt = 0,
		TravelerConfirmClicks = 0,
		TurnInStartedWithMap = false,
		TurnInConfirmClicks = 0,
		TurnInTalkCount = 0,
		LastNpcInteractAt = 0,
		InteractAttemptCount = 0,
		CheckQuestBusy = false,
		CheckQuestStartedAt = 0,
		LastDialogueClickAt = 0,
		DialogueClickRetries = 0,
		AcceptAttemptCount = 0,
		ContinueTapCount = 0,
		AcceptButtonReadyAt = 0,
		RepSigSentAt = 0,
		DialogueFirstSeenAt = 0,
		LastDialogueOpenAt = 0,
		DialogueWasOpen = false,
		LastPrepareAt = 0,
		CurrentTarget = nil,
		CurrentTargetName = "none",
		HitCurrentTarget = false,
		FishmanCount = 0,
		HopIndex = 1,
		HopTimer = 0,
		LastMobScan = -10,
		CachedMobs = {},
		NpcCache = {},
		LastNpcScanAt = {},
		BaselineGuis = {},
	},
}

function Sea2Controller.ResetState()
	local st = Sea2Controller.State
	st.Status = "IDLE"
	st.Stage = "IDLE"
	st.HasMap = false
	st.HasBringMapQuest = false
	st.HasOtherQuest = false
	st.HasQuestAccepted = false
	st.HasSea2Access = false
	st.DirectTakeBusy = false
	st.DirectTakeTriedAt = -10
	st.AbandonWaitUntil = 0
	st.LastProgressCheck = -10
	st.TravelerTalkCount = 0
	st.TravelerStepStartedAt = 0
	st.TravelerConfirmClicks = 0
	st.TurnInStartedWithMap = false
	st.TurnInConfirmClicks = 0
	st.TurnInTalkCount = 0
	st.LastNpcInteractAt = 0
	st.InteractAttemptCount = 0
	st.CheckQuestBusy = false
	st.CheckQuestStartedAt = 0
	st.LastDialogueClickAt = 0
	st.DialogueClickRetries = 0
	st.AcceptAttemptCount = 0
	st.ContinueTapCount = 0
	st.AcceptButtonReadyAt = 0
	st.RepSigSentAt = 0
	st.DialogueFirstSeenAt = 0
	st.LastDialogueOpenAt = 0
	st.DialogueWasOpen = false
	st.CurrentTarget = nil
	st.CurrentTargetName = "none"
	st.HitCurrentTarget = false
	st.FishmanCount = 0
	st.HopIndex = 1
	st.HopTimer = 0
	st.LastMobScan = -10
	st.CachedMobs = {}
	table.clear(st.NpcCache)
	table.clear(st.LastNpcScanAt)
	table.clear(st.BaselineGuis)
end

function Sea2Controller.DetectCurrentSea()
	local st = Sea2Controller.State
	if st.CurrentSea ~= nil then
		return st.CurrentSea
	end

	local placeId = game.PlaceId
	if SEA2_PLACE_IDS[placeId] then
		st.CurrentSea = SEA2_PLACE_IDS[placeId]
		return st.CurrentSea
	end

	pcall(function()
		local chest = ReplicatedStorage:FindFirstChild("Chest")
		local mods = chest and chest:FindFirstChild("Modules")
		local wMod = mods and mods:FindFirstChild("WorldsId")
		if wMod and wMod:IsA("ModuleScript") then
			local ok, tbl = pcall(require, wMod)
			if ok and type(tbl) == "table" then
				for k, v in pairs(tbl) do
					local idNum = tonumber(v) or tonumber(k)
					local tag = string.lower(tostring(type(k) == "string" and k or v))
					if idNum == placeId then
						if string.find(tag, "third", 1, true) or string.find(tag, "3", 1, true) then
							st.CurrentSea = 3
						elseif string.find(tag, "second", 1, true) or string.find(tag, "2", 1, true) or string.find(tag, "new", 1, true) then
							st.CurrentSea = 2
						elseif string.find(tag, "first", 1, true) or string.find(tag, "1", 1, true) or string.find(tag, "old", 1, true) then
							st.CurrentSea = 1
						end
					end
				end
			end
		end
	end)
	if st.CurrentSea ~= nil then
		return st.CurrentSea
	end

	if ReplicatedStorage:GetAttribute("ThirdSeaMonsterSpawnText") ~= nil then
		st.CurrentSea = 3
		return 3
	end

	local npcBoxes = {}
	local wsAllNpc = workspace:FindFirstChild("AllNPC")
	if wsAllNpc then table.insert(npcBoxes, wsAllNpc) end
	local rsNpc = ReplicatedStorage:FindFirstChild("NPC")
	if rsNpc then table.insert(npcBoxes, rsNpc) end
	for _, box in ipairs(npcBoxes) do
		for _, child in ipairs(box:GetChildren()) do
			local norm = normalizeKey(child.Name)
			if norm == "traveler" or norm == "traveller" or norm == "elitepirate" then
				st.CurrentSea = 1
				return 1
			end
		end
	end

	local islFolder = workspace:FindFirstChild("Island") or workspace:FindFirstChild("Islands")
	if islFolder then
		for _, child in ipairs(islFolder:GetChildren()) do
			local norm = normalizeKey(child.Name)
			if string.find(norm, "warisland", 1, true) or string.find(norm, "fishland", 1, true) then
				st.CurrentSea = 1
				return 1
			end
		end
	end

	st.CurrentSea = 2
	return 2
end

function Sea2Controller.IsActive(player)
	if not Sea2Controller.Config.Enabled then
		return false
	end
	local sea = Sea2Controller.DetectCurrentSea()
	if sea ~= 1 then
		return false
	end
	local lvl = QuestManager.GetPlayerLevel(player)
	return lvl >= (Sea2Controller.Config.MinLevel or SEA2_MIN_LEVEL)
end

function Sea2Controller.NeedsHover()
	local st = Sea2Controller.State
	return Sea2Controller.Config.Enabled
		and st.CurrentSea == 1
		and st.Stage == "FARM_FISHMAN_MAP"
end

local function isMapKeyName(rawKey)
	local norm = normalizeKey(rawKey)
	return norm == "map" or norm == "sea2map" or norm == "newworldmap" or norm == "treasuremap" or norm == "secondseamap"
end

local function isPositiveFlagValue(val)
	if val == true then
		return true
	end
	if type(val) == "number" then
		return val > 0
	end
	if type(val) == "string" then
		local vl = string.lower(trimStr(val))
		if vl == "" or vl == "no" or vl == "false" or vl == "none" or vl == "0" or vl == "nil" then
			return false
		end
		return true
	end
	return false
end

-- Reads exact probe-verified PlayerStats flags:
--   PlayerStats.IsSecondSea ("No" -> "Yes")
--   PlayerStats.SecondSeaProgression ("No" -> accepted/in-progress)
--   PlayerStats.Material (JSON string containing "Map": 1+)
function Sea2Controller.CheckProgress(player, character, force)
	local st = Sea2Controller.State
	local now = os.clock()
	if not force and (now - (st.LastProgressCheck or -10)) < 0.40 then
		return st.HasMap, st.HasQuestAccepted, st.HasSea2Access
	end
	st.LastProgressCheck = now

	local hasMap = false
	local questAccepted = false
	local unlockedSea2 = st.ConfirmedSea2Unlocked == true
	local secondSeaProgPositive = false

	local function inspectValueObj(vObj)
		local low = string.lower(vObj.Name)
		local norm = normalizeKey(vObj.Name)

		-- Exact King Legacy Sea 2 unlock flag
		if norm == "issecondsea" or norm == "unlockedsea2" or norm == "sea2" then
			if isPositiveFlagValue(vObj.Value) then
				unlockedSea2 = true
			end
		-- Exact King Legacy Sea 2 quest completion flag (stays "No" while quest is 0/1, becomes "Yes" after map turn-in!)
		elseif norm == "secondseaprogression" then
			local raw = vObj.Value
			if isPositiveFlagValue(raw) then
				secondSeaProgPositive = true
			end
		end

		if isMapKeyName(vObj.Name) and isPositiveFlagValue(vObj.Value) then
			hasMap = true
		end

		-- King Legacy JSON Material StringValue (PlayerStats.Material)
		if vObj:IsA("StringValue") and (low == "material" or string.find(low, "material", 1, true) or string.find(low, "inventory", 1, true) or string.find(low, "item", 1, true)) then
			if low ~= "materialdealer" then
				local raw = vObj.Value
				if type(raw) == "string" and #raw >= 2 and string.find(string.lower(raw), "map", 1, true) then
					local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
					if ok and type(decoded) == "table" then
						for k, v in pairs(decoded) do
							if isMapKeyName(k) then
								if v == true or (type(v) == "number" and v > 0) or (type(v) == "table" and ((tonumber(v.Amount or v.Count or v.Quantity) or 0) > 0)) then
									hasMap = true
									break
								end
							elseif type(v) == "string" and isMapKeyName(v) then
								hasMap = true
								break
							end
						end
					end
				end
			end
		end
	end

	if player then
		for _, fname in ipairs({ "PlayerStats", "Data", "Inventory", "Materials", "Items" }) do
			local folder = player:FindFirstChild(fname)
			if folder then
				for _, desc in ipairs(folder:GetDescendants()) do
					if desc:IsA("ValueBase") then
						inspectValueObj(desc)
					end
				end
			end
		end

		-- Check Backpack & Character for Map tool (no ipairs nil-hole!)
		if not hasMap then
			local toolContainers = {}
			local bp = player:FindFirstChildOfClass("Backpack")
			if bp then table.insert(toolContainers, bp) end
			if character then table.insert(toolContainers, character) end
			for _, container in ipairs(toolContainers) do
				for _, item in ipairs(container:GetChildren()) do
					if item:IsA("Tool") and isMapKeyName(item.Name) then
						hasMap = true
						break
					end
				end
			end
		end
	end

	-- Also inspect active QuestFrame / QuestBoard & QuestProgression for "Bring map to Traveler"
	local hasBringMap = false
	local hasOtherQuest = false
	local function textMatchesBringMap(rawStr)
		local raw = trimStr(tostring(rawStr or ""))
		if raw == "" then
			return false
		end
		local tl = string.lower(raw)
		if string.find(tl, "bring map", 1, true)
			or string.find(tl, "second sea map", 1, true)
			or string.find(tl, "map to traveler", 1, true)
			or string.find(tl, "find a map", 1, true)
			or (string.find(tl, "traveler", 1, true) and string.find(tl, "map", 1, true))
		then
			return true
		end
		-- Handle both lowercase and uppercase Vietnamese UTF-8 (Lua string.lower only lowercases ASCII!)
		local hasBanDo = (string.find(raw, _vn("b~E1~BA~A3n"), 1, true) or string.find(raw, _vn("B~E1~BA~A3n"), 1, true))
			and (string.find(raw, _vn("~C4~91~E1~BB~93"), 1, true) or string.find(raw, _vn("~C4~90~E1~BB~93"), 1, true))
		local hasTravelerVn = string.find(tl, _vn("du h~C3~A0nh"), 1, true)
			or string.find(tl, _vn("l~E1~BB~AF kh~C3~A1ch"), 1, true)
			or string.find(raw, _vn("L~E1~BB~AF kh~C3~A1ch"), 1, true)
			or string.find(tl, "traveler", 1, true)
		if hasBanDo and hasTravelerVn then
			return true
		end
		return false
	end

	local function isNormalMobQuestText(rawStr)
		local tl = string.lower(trimStr(tostring(rawStr or "")))
		if tl == "" then
			return false
		end
		return string.find(tl, "[lv", 1, true) ~= nil
			or string.find(tl, "lv.", 1, true) ~= nil
			or string.find(tl, "kill ", 1, true) ~= nil
			or string.find(tl, "defeat ", 1, true) ~= nil
	end

	local completedInQuestProg = false
	if player then
		local ps = player:FindFirstChild("PlayerStats")
		local qp = ps and ps:FindFirstChild("QuestProgression")
		if qp and qp:IsA("ValueBase") and textMatchesBringMap(qp.Value) then
			-- QuestProgression stores COMPLETED OneTimeQuests (e.g. ["Second Sea Map"])
			completedInQuestProg = true
		end

		local pGui = player:FindFirstChild("PlayerGui")
		local mainGui = pGui and pGui:FindFirstChild("MainGui")
		local qFrame = mainGui and mainGui:FindFirstChild("QuestFrame")
		if mainGui and mainGui.Enabled and qFrame and qFrame:IsA("GuiObject") and qFrame.Visible then
			local foundNormalMobQuest = false
			for _, desc in ipairs(qFrame:GetDescendants()) do
				if desc:IsA("TextLabel") and desc.Visible and isGuiChainVisible(desc) then
					local t = trimStr(stripRichTags(desc.Text))
					if t ~= "" and t ~= "????" and t ~= "Objective Placement" then
						if textMatchesBringMap(t) then
							hasBringMap = true
						elseif desc.Name == "QuestName" and isNormalMobQuestText(t) then
							foundNormalMobQuest = true
						end
					end
				end
			end
			if foundNormalMobQuest and not hasBringMap then
				hasOtherQuest = true
			end
		end
	end

	-- If SecondSeaProgression is positive ("Yes") OR QuestProgression lists "Second Sea Map"
	-- AND the Bring Map quest is NOT actively sitting on QuestFrame -> Map was ALREADY turned in!
	if (secondSeaProgPositive or completedInQuestProg) and not hasBringMap then
		unlockedSea2 = true
	elseif secondSeaProgPositive and hasBringMap then
		questAccepted = true
	end

	st.HasMap = hasMap
	st.HasBringMapQuest = hasBringMap
	st.HasOtherQuest = hasOtherQuest
	if questAccepted or hasBringMap then
		st.HasQuestAccepted = true
	end
	if unlockedSea2 then
		st.HasSea2Access = true
		st.ConfirmedSea2Unlocked = true
	end
	return st.HasMap, st.HasQuestAccepted, st.HasSea2Access
end

function Sea2Controller.FindBringMapQuestKey()
	local st = Sea2Controller.State
	if st.BringMapQuestKey then
		return st.BringMapQuestKey
	end
	local modInst = RemoteResolver.Get("Chest.Modules.QuestManager")
	if modInst and modInst:IsA("ModuleScript") then
		local ok, data = pcall(require, modInst)
		if ok and type(data) == "table" then
			if data["Second Sea Map"] ~= nil then
				st.BringMapQuestKey = "Second Sea Map"
				return st.BringMapQuestKey
			end
			for key, entry in pairs(data) do
				local kStr = tostring(key or "")
				local nStr = (type(entry) == "table" and type(entry.Name) == "string") and entry.Name or ""
				local low = string.lower(kStr .. " " .. nStr)
				if string.find(low, "second sea map", 1, true)
					or string.find(low, "bring map", 1, true)
					or (string.find(low, "traveler", 1, true) and string.find(low, "map", 1, true))
				then
					st.BringMapQuestKey = (kStr ~= "" and kStr) or nStr
					return st.BringMapQuestKey
				end
			end
		end
	end
	return "Second Sea Map"
end

function Sea2Controller.TryDirectTakeBringMapQuest(player)
	local st = Sea2Controller.State
	local now = os.clock()
	if st.DirectTakeBusy or (now - (st.DirectTakeTriedAt or -10)) < 6.0 then
		return false
	end
	local qRemote = RemoteResolver.Get("Chest.Remotes.Functions.Quest")
	if not qRemote or not qRemote:IsA("RemoteFunction") then
		return false
	end
	st.DirectTakeBusy = true
	st.DirectTakeTriedAt = now
	local foundKey = Sea2Controller.FindBringMapQuestKey()
	task.spawn(function()
		local candidates = {}
		if foundKey then table.insert(candidates, foundKey) end
		table.insert(candidates, "Second Sea Map")
		table.insert(candidates, "Bring map to Traveler")
		local seen = {}
		for _, qKey in ipairs(candidates) do
			if not seen[qKey] then
				seen[qKey] = true
				pcall(qRemote.InvokeServer, qRemote, "take", qKey)
				task.wait(0.15)
				local _, qAcc = Sea2Controller.CheckProgress(player, player and player.Character, true)
				if qAcc then
					break
				end
			end
		end
		st.DirectTakeBusy = false
	end)
	return true
end

local function getNodeWorldCFrame(inst)
	if not inst or not inst.Parent then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst.CFrame
	end
	if inst:IsA("Model") then
		local hrp = inst:FindFirstChild("HumanoidRootPart") or inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
		if hrp and hrp.Position.Magnitude > 5 then
			return hrp.CFrame
		end
		local ok, piv = pcall(inst.GetPivot, inst)
		if ok and typeof(piv) == "CFrame" and piv.Position.Magnitude > 5 then
			return piv
		end
	end
	local p = inst:FindFirstChildWhichIsA("BasePart", true)
	if p and p.Position.Magnitude > 5 then
		return p.CFrame
	end
	return nil
end

function Sea2Controller.FindIslandCFrame(islandKeys)
	for _, key in ipairs(islandKeys) do
		for _, folderName in ipairs({ "Island", "Islands" }) do
			local folder = workspace:FindFirstChild(folderName)
			if folder then
				for _, isl in ipairs(folder:GetChildren()) do
					local norm = normalizeKey(isl.Name)
					if norm == key or string.find(norm, key, 1, true) then
						local cf = getNodeWorldCFrame(isl)
						if cf then
							return cf, isl.Name
						end
					end
				end
			end
		end
	end
	return nil, nil
end

-- Hole-free NPC finder: ALWAYS prefers live streamed Workspace NPC over ReplicatedStorage.NPC!
-- Returns: model, worldCFrame, inWorkspace
function Sea2Controller.FindNpc(cacheKey, nameKeys, fallbackCf)
	local st = Sea2Controller.State
	local now = os.clock()
	local cached = st.NpcCache[cacheKey]
	if cached and cached.Model and cached.Model.Parent and cached.Model:IsDescendantOf(workspace) then
		local cf = getNodeWorldCFrame(cached.Model)
		if cf then
			cached.CFrame = cf
			return cached.Model, cf, true
		end
	end

	if (now - (st.LastNpcScanAt[cacheKey] or -10)) < 0.45 and cached and cached.CFrame then
		local inWs = cached.Model ~= nil and cached.Model.Parent ~= nil and cached.Model:IsDescendantOf(workspace)
		return cached.Model, cached.CFrame, inWs
	end
	st.LastNpcScanAt[cacheKey] = now

	local function matchesNpc(name)
		local norm = normalizeKey(name)
		if norm == "" then
			return false
		end
		for _, k in ipairs(nameKeys) do
			if norm == k or string.find(norm, k, 1, true) then
				return true
			end
		end
		return false
	end

	local function searchContainer(container, maxDepth, depth)
		if not container or not container.Parent or depth > maxDepth then
			return nil, nil
		end
		for _, obj in ipairs(container:GetChildren()) do
			if (obj:IsA("BasePart") or obj:IsA("Model") or obj:IsA("Folder")) and matchesNpc(obj.Name) then
				local cf = getNodeWorldCFrame(obj)
				if cf then
					return obj, cf
				end
			elseif (obj:IsA("Folder") or obj:IsA("Model") or obj:IsA("BasePart")) and depth < maxDepth then
				local m, c = searchContainer(obj, maxDepth, depth + 1)
				if m then
					return m, c
				end
			end
		end
		return nil, nil
	end

	-- 1. Live Workspace NPC containers FIRST (no ipairs nil-hole!)
	local wsBoxes = {}
	for _, wName in ipairs({ "AllNPC", "NPCs", "NPC" }) do
		local f = workspace:FindFirstChild(wName)
		if f then table.insert(wsBoxes, f) end
	end
	for _, box in ipairs(wsBoxes) do
		local m, cf = searchContainer(box, 2, 1)
		if m and cf then
			st.NpcCache[cacheKey] = { Model = m, CFrame = cf }
			return m, cf, true
		end
	end

	-- 2. ReplicatedStorage.NPC / AllNPC (gives EXACT coordinates so we can TP right next to NPC to stream it in!)
	local rsBoxes = {}
	for _, rName in ipairs({ "NPC", "AllNPC" }) do
		local f = ReplicatedStorage:FindFirstChild(rName)
		if f then table.insert(rsBoxes, f) end
	end
	for _, box in ipairs(rsBoxes) do
		local m, cf = searchContainer(box, 2, 1)
		if m and cf then
			st.NpcCache[cacheKey] = { Model = m, CFrame = cf }
			return m, cf, false
		end
	end

	if fallbackCf then
		return nil, fallbackCf, false
	end
	return nil, nil, false
end

-- Helper: if our own NavControllerGui.Panel overlaps a screen point (cx, cy), temporarily hide it during the VIM click
local function withUnobstructedPoint(nav, cx, cy, fn)
	local panel = nav and nav.State and nav.State.Panel or nil
	local hidPanel = false
	if panel and panel.Parent and panel.Visible then
		local pPos = panel.AbsolutePosition
		local pSz = panel.AbsoluteSize
		if cx >= (pPos.X - 6) and cx <= (pPos.X + pSz.X + 6) and cy >= (pPos.Y - 6) and cy <= (pPos.Y + pSz.Y + 6) then
			panel.Visible = false
			hidPanel = true
		end
	end
	local ok, err = pcall(fn)
	if hidPanel and panel and panel.Parent then
		panel.Visible = true
	end
	return ok, err
end

-- Cleanly close an NPC ScreenGui via its DelGui RemoteEvent and unlock _G.NPCTalk
function Sea2Controller.CloseNpcGui(player, guiNameHint)
	pcall(function()
		_G.NPCTalk = false
	end)
	local pGui = player and player:FindFirstChild("PlayerGui")
	if not pGui then
		return false
	end
	local hintLow = string.lower(tostring(guiNameHint or ""))
	local closed = false
	for _, gui in ipairs(pGui:GetChildren()) do
		if gui:IsA("ScreenGui") then
			local gLow = string.lower(gui.Name)
			local delRem = gui:FindFirstChild("DelGui")
			if delRem and delRem:IsA("RemoteEvent") then
				if hintLow == "" or string.find(gLow, hintLow, 1, true) then
					pcall(delRem.FireServer, delRem)
					closed = true
				end
			end
		end
	end
	return closed
end

-- Live-verified button clicker (works on iOS Delta Mobile, Android, MuMu, and PC):
--   mode 1 (T1+Client): replicatesignal(btn.MouseButton1Click) [Triggers Server Accept.Script directly on ALL devices!]
--                       + delayed 0.30s firesignal(btn.MouseButton1Click) so LocalText advances cleanly too!
--   mode 2 (T2): VIM Mouse Move -> 60ms hover -> MouseDown(0) -> 80ms -> MouseUp(0)
--   mode 3 (T3): VIM Touch Start -> 80ms -> Touch End
function Sea2Controller.ClickGuiButton(btn, mode, nav)
	if not btn or not btn.Parent then
		return false
	end

	local st = Sea2Controller.State
	local m = tonumber(mode) or 1

	if m == 1 and type(replicatesignal) == "function" then
		local ok = pcall(replicatesignal, btn.MouseButton1Click)
		if ok then
			st.RepSigSentAt = os.clock()
			if type(firesignal) == "function" then
				task.delay(0.30, function()
					if btn and btn.Parent and btn.Visible then
						pcall(firesignal, btn.MouseButton1Click)
					end
				end)
			end
			return true
		end
	end

	if (m == 1 or m == 2) and VirtualInputManager then
		task.spawn(function()
			local screenGui = btn:FindFirstAncestorOfClass("ScreenGui")
			local inset = (screenGui and screenGui.IgnoreGuiInset) and Vector2.zero or GuiService:GetGuiInset()
			local cx = math.floor(btn.AbsolutePosition.X + btn.AbsoluteSize.X * 0.5 + inset.X)
			local cy = math.floor(btn.AbsolutePosition.Y + btn.AbsoluteSize.Y * 0.5 + inset.Y)
			withUnobstructedPoint(nav, cx, cy, function()
				VirtualInputManager:SendMouseMoveEvent(cx, cy, game)
				task.wait(0.06)
				VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, true, game, 0)
				task.wait(0.08)
				VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, false, game, 0)
				task.wait(0.04)
			end)
		end)
		return true
	end

	if VirtualInputManager then
		task.spawn(function()
			local screenGui = btn:FindFirstAncestorOfClass("ScreenGui")
			local inset = (screenGui and screenGui.IgnoreGuiInset) and Vector2.zero or GuiService:GetGuiInset()
			local cx = math.floor(btn.AbsolutePosition.X + btn.AbsoluteSize.X * 0.5 + inset.X)
			local cy = math.floor(btn.AbsolutePosition.Y + btn.AbsoluteSize.Y * 0.5 + inset.Y)
			withUnobstructedPoint(nav, cx, cy, function()
				VirtualInputManager:SendTouchEvent(7, 0, cx, cy)
				task.wait(0.08)
				VirtualInputManager:SendTouchEvent(7, 2, cx, cy)
				task.wait(0.04)
			end)
		end)
		return true
	end

	if type(firesignal) == "function" then
		pcall(firesignal, btn.MouseButton1Click)
		return true
	end
	return false
end

-- Exact SimpleSpy-verified King Legacy NPC talk trigger:
--   ReplicatedStorage.Chest.Remotes.Functions.CheckQuest:InvokeServer(workspace.AllNPC.Traveler)
--   (Same pattern for workspace.AllNPC["Elite Pirate"])
function Sea2Controller.InteractNpc(player, root, npcObj)
	if not npcObj or not npcObj.Parent then
		return false
	end
	local st = Sea2Controller.State
	local now = os.clock()
	if st.CheckQuestBusy and (now - (st.CheckQuestStartedAt or 0)) < 2.2 then
		return false
	end

	st.InteractAttemptCount = (st.InteractAttemptCount or 0) + 1
	local attempt = st.InteractAttemptCount

	-- Always resolve the direct child of workspace.AllNPC (exact SimpleSpy arg[1] = workspace.AllNPC.Traveler)
	local targetArg = npcObj
	local allNpcRoot = workspace:FindFirstChild("AllNPC")
	if allNpcRoot and npcObj:IsDescendantOf(allNpcRoot) then
		local cur = npcObj
		while cur and cur.Parent and cur.Parent ~= allNpcRoot do
			cur = cur.Parent
		end
		if cur and cur.Parent == allNpcRoot then
			targetArg = cur
		end
	end

	local checkQuestRem = RemoteResolver.Get("Chest.Remotes.Functions.CheckQuest")
	if checkQuestRem and checkQuestRem:IsA("RemoteFunction") then
		st.CheckQuestBusy = true
		st.CheckQuestStartedAt = now
		task.spawn(function()
			pcall(checkQuestRem.InvokeServer, checkQuestRem, targetArg)
			st.CheckQuestBusy = false
		end)
		return true
	end

	-- Fallback only if CheckQuest remote is missing
	local prompt = npcObj:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt and prompt.Parent and prompt.Enabled then
		pcall(function() prompt.HoldDuration = 0 end)
		if type(fireproximityprompt) == "function" then
			pcall(fireproximityprompt, prompt)
		end
		pcall(function() prompt:InputHoldBegin() end)
		task.delay(0.06, function()
			if prompt and prompt.Parent then
				pcall(prompt.InputHoldEnd, prompt)
			end
		end)
		return true
	end

	local cd = npcObj:FindFirstChildWhichIsA("ClickDetector", true)
	if cd and cd.Parent and type(fireclickdetector) == "function" then
		pcall(fireclickdetector, cd)
		return true
	end

	return (attempt > 0)
end

local function matchAnyWord(lowText, wordList)
	for _, w in ipairs(wordList) do
		if lowText == w or string.find(lowText, "%f[%w]" .. w .. "%f[%W]") or (#w >= 4 and string.find(lowText, w, 1, true)) then
			return true
		end
	end
	return false
end

local function extractDialogueBodyText(dlgRoot)
	local words = {}
	local textFrame = dlgRoot:FindFirstChild("TextFrame", true)
	if textFrame then
		local groupLabels = {}
		for _, desc in ipairs(textFrame:GetDescendants()) do
			if desc:IsA("TextLabel") and string.match(desc.Name, "^Group%d+$") then
				table.insert(groupLabels, desc)
			end
		end
		if #groupLabels > 0 then
			table.sort(groupLabels, function(a, b)
				local pA = a.Parent and a.Parent.Parent and a.Parent.Parent.Name or ""
				local pB = b.Parent and b.Parent.Parent and b.Parent.Parent.Name or ""
				if pA ~= pB then
					return pA < pB
				end
				return a.Name < b.Name
			end)
			for _, lbl in ipairs(groupLabels) do
				local piece = string.gsub(tostring(lbl.Text or ""), "<[^>]+>", "")
				table.insert(words, piece)
			end
			return string.lower(trimStr(table.concat(words, "")))
		end
	end

	for _, desc in ipairs(dlgRoot:GetDescendants()) do
		if desc:IsA("TextLabel") and desc.Visible and not string.match(desc.Name, "^Char%d+$") then
			local t = stripRichTags(desc.Text)
			if t ~= "" and #t <= 240 then
				table.insert(words, string.lower(t))
			end
		end
	end
	return table.concat(words, " ")
end

-- Exact SimpleSpy-verified NPC dialogue processor:
--   1. Detects PlayerGui.Traveler (or PlayerGui["Elite Pirate"] / active NPC ScreenGui)
--   2. Fires exact SimpleSpy accept remote: targetGui.DelGui:FireServer() for Traveler (and clicks Accept / fires DelGui for Elite Pirate)
--   3. STRICTLY ignores MainGui.Dialogue template ("Peodude") & MainGui.StarterFrame
function Sea2Controller.ProcessNpcDialogue(player, expectedNpcHint, nav)
	local pGui = player and player:FindFirstChild("PlayerGui")
	if not pGui then
		return false, false, ""
	end

	local st = Sea2Controller.State
	local now = os.clock()
	local hintLow = string.lower(tostring(expectedNpcHint or ""))
	local targetGui = nil
	local targetDialogue = nil

	local skipTopGui = {
		maingui = true,
		navcontrollergui = true,
		chat = true,
		bubblechat = true,
		freecam = true,
		touchgui = true,
		backpack = true,
		popup = true,
		skillcooldown = true,
		proximityprompts = true,
		locationmarkgui = true,
		gamefx = true,
		gamefx_back = true,
		damagecombohud = true,
		mouselockgui = true,
		mouselockcentergui = true,
		topbarstandard = true,
		topbarstandardclipped = true,
		topbarcentered = true,
		topbarcenteredclipped = true,
		zxt_travelerprobe = true,
		zxt_sea2probegui = true,
	}

	-- Priority 1: Exact top-level NPC ScreenGui (e.g. PlayerGui.Traveler or PlayerGui["Elite Pirate"])
	for _, gui in ipairs(pGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled then
			local gLow = string.lower(gui.Name)
			if not skipTopGui[gLow] then
				local dlg = gui:FindFirstChild("Dialogue") or gui:FindFirstChild("Dialog")
				local delRem = gui:FindFirstChild("DelGui")
				local isNpcGui = (dlg ~= nil and dlg:IsA("GuiObject") and dlg.Visible)
					or (delRem ~= nil and delRem:IsA("RemoteEvent"))
				if isNpcGui then
					if hintLow ~= "" and string.find(gLow, hintLow, 1, true) then
						targetGui = gui
						targetDialogue = (dlg and dlg:IsA("GuiObject")) and dlg or gui
						break
					end
					if not targetGui then
						targetGui = gui
						targetDialogue = (dlg and dlg:IsA("GuiObject")) and dlg or gui
					end
				end
			end
		end
	end

	-- Priority 2: Active MainGui.Dialogue ONLY if NOT placeholder "Peodude" and actually visible on-screen
	if not targetGui then
		local mainGui = pGui:FindFirstChild("MainGui")
		local mDlg = mainGui and mainGui:FindFirstChild("Dialogue")
		if mainGui and mainGui.Enabled and mDlg and mDlg:IsA("GuiObject") and mDlg.Visible then
			local lvlReq = mDlg:FindFirstChild("LevelRequire")
			local speaker = (lvlReq and lvlReq:IsA("TextLabel")) and string.lower(trimStr(lvlReq.Text)) or ""
			local cam = workspace.CurrentCamera
			local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
			local pos = mDlg.AbsolutePosition
			local onScreen = (pos.Y >= -20 and pos.Y < (vp.Y - 10) and pos.X >= -20 and pos.X < (vp.X - 10))
			if speaker ~= "" and speaker ~= "peodude" and onScreen then
				targetGui = mainGui
				targetDialogue = mDlg
			end
		end
	end

	if not targetGui or not targetDialogue then
		st.DialogueClickRetries = 0
		st.AcceptAttemptCount = 0
		st.ContinueTapCount = 0
		st.AcceptButtonReadyAt = 0
		st.RepSigSentAt = 0
		st.DialogueFirstSeenAt = 0
		return false, false, "", false
	end

	if (st.DialogueFirstSeenAt or 0) == 0 then
		st.DialogueFirstSeenAt = now
	end

	local okTxt, parsedTxt = pcall(extractDialogueBodyText, targetDialogue)
	local bodyTxt = (okTxt and type(parsedTxt) == "string") and parsedTxt or ""
	local hasContinueLbl = (targetDialogue:FindFirstChild("ContinueLabel", true) ~= nil)

	-- Look for visible, fully-tweened Accept / Yes / Confirm button inside Dialogue
	local bestBtn = nil
	local bestScore = -1
	local directAccept = targetDialogue:FindFirstChild("Accept")
		or targetDialogue:FindFirstChild("Yes")
		or targetDialogue:FindFirstChild("Confirm")
	if directAccept
		and (directAccept:IsA("TextButton") or directAccept:IsA("ImageButton"))
		and directAccept.Visible
		and directAccept.AbsoluteSize.X >= 16
		and directAccept.AbsoluteSize.Y >= 10
	then
		bestBtn = directAccept
		bestScore = 200
	end
	if not bestBtn then
		for _, desc in ipairs(targetDialogue:GetDescendants()) do
			if (desc:IsA("TextButton") or desc:IsA("ImageButton")) and desc.Visible and isGuiChainVisible(desc) then
				if desc.AbsoluteSize.X >= 16 and desc.AbsoluteSize.Y >= 10 then
					local rawB = desc:IsA("TextButton") and trimStr(stripRichTags(desc.Text)) or ""
					if rawB == "" then
						local innerLbl = desc:FindFirstChildWhichIsA("TextLabel", true)
						if innerLbl then
							rawB = trimStr(stripRichTags(innerLbl.Text))
						end
					end
					local t = string.lower(rawB)
					local n = string.lower(desc.Name)
					local isNeg = matchAnyWord(t, SEA2_NEG_BUTTON_WORDS) or matchAnyWord(n, SEA2_NEG_BUTTON_WORDS) or t == "x"
					if not isNeg then
						local sc = 0
						if matchAnyWord(n, SEA2_POS_BUTTON_WORDS) then
							sc = 120
						elseif matchAnyWord(t, SEA2_POS_BUTTON_WORDS) then
							sc = 110
						elseif string.find(n, "option1", 1, true) or string.find(n, "choice1", 1, true) or string.find(n, "button1", 1, true) then
							sc = 90
						elseif t ~= "" then
							sc = 50
						end
						if sc > bestScore then
							bestScore = sc
							bestBtn = desc
						end
					end
				end
			end
		end
	end

	local clicked = false

	-- Case A: Accept / Yes button is visible -> wait 0.20s for showButton tween, then run T2 (Mouse) -> T3 (Touch) -> T1 (replicatesignal)
	if bestBtn and bestScore >= 40 then
		if (st.AcceptButtonReadyAt or 0) == 0 then
			st.AcceptButtonReadyAt = now
		end
		if (now - st.AcceptButtonReadyAt) >= 0.20 and (now - (st.LastDialogueClickAt or 0)) >= 0.85 then
			st.LastDialogueClickAt = now
			st.AcceptAttemptCount = (st.AcceptAttemptCount or 0) + 1
			st.DialogueClickRetries = st.AcceptAttemptCount
			local mode = ((st.AcceptAttemptCount - 1) % 3) + 1
			clicked = Sea2Controller.ClickGuiButton(bestBtn, mode, nav)
		end
		return true, clicked, bodyTxt, true
	end

	-- Case B: ContinueLabel is active (WaitForInteraction() after Accept / "Good luck...") -> tap to dismiss cleanly!
	if hasContinueLbl then
		if (now - (st.LastDialogueClickAt or 0)) >= 0.55 then
			st.LastDialogueClickAt = now
			st.ContinueTapCount = (st.ContinueTapCount or 0) + 1
			if st.ContinueTapCount >= 2 then
				pcall(function()
					_G.NPCTalk = false
				end)
				local delRem = targetGui:FindFirstChild("DelGui")
				if delRem and delRem:IsA("RemoteEvent") then
					pcall(delRem.FireServer, delRem)
				end
				clicked = true
			elseif VirtualInputManager and targetDialogue:IsA("GuiObject") then
				task.spawn(function()
					pcall(function()
						local inset = (targetGui and targetGui.IgnoreGuiInset) and Vector2.zero or GuiService:GetGuiInset()
						local cx = math.floor(targetDialogue.AbsolutePosition.X + targetDialogue.AbsoluteSize.X * 0.5 + inset.X)
						local cy = math.floor(targetDialogue.AbsolutePosition.Y + targetDialogue.AbsoluteSize.Y * 0.5 + inset.Y)
						if st.ContinueTapCount % 2 == 1 then
							VirtualInputManager:SendMouseMoveEvent(cx, cy, game)
							task.wait(0.05)
							VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, true, game, 0)
							task.wait(0.07)
							VirtualInputManager:SendMouseButtonEvent(cx, cy, 0, false, game, 0)
						else
							VirtualInputManager:SendTouchEvent(7, 0, cx, cy)
							task.wait(0.07)
							VirtualInputManager:SendTouchEvent(7, 2, cx, cy)
						end
					end)
				end)
				clicked = true
			end
		end
		return true, clicked, bodyTxt, false
	end

	-- Case C: NPC is still playing open/typewriter animation (Accept not visible yet & no ContinueLabel) -> wait patiently!
	return true, false, bodyTxt, false
end

-- Find Fishland / Bubbleland Fishman mobs (Lv.2000-2200, strictly excluding Lv.180-230 Shark Island mobs!)
function Sea2Controller.GetFishmanMobs(nav, root)
	local st = Sea2Controller.State
	local now = os.clock()
	if (now - (st.LastMobScan or -10)) < 0.20 and st.CachedMobs then
		local alive = {}
		for _, entry in ipairs(st.CachedMobs) do
			if nav:IsValidNpc(entry.Model) then
				local mRoot = nav:GetMobRoot(entry.Model)
				if mRoot then
					entry.Pos = mRoot.Position
					entry.Dist = (mRoot.Position - root.Position).Magnitude
					table.insert(alive, entry)
				end
			end
		end
		if #alive > 0 then
			st.CachedMobs = alive
			return alive
		end
	end
	st.LastMobScan = now

	local list = {}
	local seen = {}
	local function classifyFishman(model)
		local raw = tostring(model.Name or "")
		local low = string.lower(raw)
		if not string.find(low, "fishman", 1, true) then
			return nil
		end
		if string.find(low, "boss", 1, true) or string.find(low, "guard", 1, true) or string.find(low, "king", 1, true) then
			return nil
		end
		if string.find(low, "true karate", 1, true) then
			return nil
		end
		local lvl = tonumber(string.match(raw, "%[.-(%d+)"))
		if lvl and lvl < 1950 then
			return nil
		end
		if string.find(low, "seasoned", 1, true) or string.find(low, "soldier", 1, true) then
			return 1
		end
		if string.find(low, "sword", 1, true) or string.find(low, "combat", 1, true) or (lvl and lvl >= 1950) then
			return 2
		end
		return nil
	end

	local function tryAdd(model)
		if seen[model] or not nav:IsValidNpc(model) then
			return
		end
		local prio = classifyFishman(model)
		if not prio then
			return
		end
		local mRoot = nav:GetMobRoot(model)
		if not mRoot then return end
		seen[model] = true
		table.insert(list, {
			Model = model,
			Pos = mRoot.Position,
			Dist = (mRoot.Position - root.Position).Magnitude,
			Priority = prio,
			Id = safeInstanceId(model),
		})
	end

	local function scanShallow(container)
		if not container or not container.Parent then
			return
		end
		for _, obj in ipairs(container:GetChildren()) do
			if obj:IsA("Model") then
				tryAdd(obj)
			elseif obj:IsA("Folder") then
				for _, sub in ipairs(obj:GetChildren()) do
					if sub:IsA("Model") then
						tryAdd(sub)
					end
				end
			end
		end
	end

	scanShallow(workspace:FindFirstChild("Monster"))
	scanShallow(workspace:FindFirstChild("MOB"))
	scanShallow(nav.Config.WorkspaceFolder)

	table.sort(list, function(a, b)
		if a.Priority ~= b.Priority then
			return a.Priority < b.Priority
		end
		return a.Dist < b.Dist
	end)

	st.CachedMobs = list
	return list
end

function Sea2Controller.FindFishmanIslandSpot()
	-- Hole-free scan of ReplicatedStorage.Monster / MOB for exact Seasoned/Soldier Fishman coordinates
	local rsBoxes = {}
	local rsMon = ReplicatedStorage:FindFirstChild("Monster")
	if rsMon then table.insert(rsBoxes, rsMon) end
	local rsMob = ReplicatedStorage:FindFirstChild("MOB")
	if rsMob then table.insert(rsBoxes, rsMob) end
	for _, container in ipairs(rsBoxes) do
		for _, obj in ipairs(container:GetDescendants()) do
			if obj:IsA("Model") then
				local low = string.lower(obj.Name)
				if string.find(low, "seasoned fishman", 1, true) or string.find(low, "soldier fishman", 1, true) or string.find(low, "fishman soldier", 1, true) then
					local cf = getNodeWorldCFrame(obj)
					if cf then
						return cf + Vector3.new(0, 18, 0), obj.Name
					end
				end
			end
		end
	end
	-- Prioritize Island.M - Fishland FIRST (never Bubbleland unless Fishland doesn't exist!)
	local islCf, islName = Sea2Controller.FindIslandCFrame({ "fishland", "fishman", "bubbleland" })
	if islCf then
		return islCf + Vector3.new(0, 18, 0), islName or "Fishland"
	end
	return SEA1_FISHLAND_FALLBACK_CF, "Fishland"
end

function Sea2Controller.Step(nav, dt, character, root)
	local st = Sea2Controller.State
	local cfg = Sea2Controller.Config
	local player = nav.LocalPlayer
	local now = os.clock()

	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		TeleportManager.Cancel()
		HitboxExpander.RestoreAll()
		st.CurrentTarget = nil
		st.CurrentTargetName = "none"
		st.Status = "DEAD (Respawning)"
		return
	end
	if hum.Sit then
		hum.Sit = false
	end

	local hasMap, questAccepted, hasSea2 = Sea2Controller.CheckProgress(player, character, false)

	-- Exact state transitions driven by PlayerStats.IsSecondSea, SecondSeaProgression & Material["Map"]
	if hasSea2 then
		st.Stage = "TALK_ELITE_PIRATE"
	elseif st.Stage == "IDLE" then
		if hasMap then
			st.Stage = "TALK_TRAVELER_TURNIN"
			st.TurnInStartedWithMap = true
		elseif questAccepted then
			st.Stage = "FARM_FISHMAN_MAP"
		else
			st.Stage = "TALK_TRAVELER_ACCEPT"
			st.TravelerStepStartedAt = now
		end
	elseif st.Stage == "TALK_TRAVELER_ACCEPT" and (questAccepted or hasMap) then
		Sea2Controller.CloseNpcGui(player, "travel")
		QuestManager.DismissNpcDialogue(player, true)
		st.Stage = hasMap and "TALK_TRAVELER_TURNIN" or "FARM_FISHMAN_MAP"
		if hasMap then st.TurnInStartedWithMap = true end
	elseif st.Stage == "FARM_FISHMAN_MAP" and hasMap then
		HitboxExpander.RestoreAll()
		st.CurrentTarget = nil
		st.Stage = "TALK_TRAVELER_TURNIN"
		st.TurnInStartedWithMap = true
		st.TurnInConfirmClicks = 0
		st.LastNpcInteractAt = 0
	end

	local function snapToCFrame(goalCf, label)
		local dist = (goalCf.Position - root.Position).Magnitude
		nav.State.Distance = dist
		if dist > 35 then
			if (now - (st.LastPrepareAt or 0)) >= 0.35 then
				st.LastPrepareAt = now
				TeleportManager.InstantToCFrame(root, goalCf, label)
			else
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				root.CFrame = goalCf
			end
			return false
		elseif dist > 12 then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = goalCf
			return false
		else
			return true
		end
	end

	-- STEP 1: Accept "Bring map to Traveler" quest on War Island (2588, 96, -1879)
	if st.Stage == "TALK_TRAVELER_ACCEPT" then
		HitboxExpander.RestoreAll()
		st.FishmanCount = 0

		-- 1A. Clear any conflicting normal mob quest first so "Bring map to Traveler" can be accepted cleanly
		if st.HasOtherQuest and not st.HasBringMapQuest then
			if now >= (st.AbandonWaitUntil or 0) then
				QuestManager.AbandonActiveQuest(player)
				st.AbandonWaitUntil = now + 1.2
			end
			st.Status = "B1: Huy Q cu de nhan Bring Map..."
			return
		end

		-- 1B. If Traveler dialogue is ALREADY open, process Accept immediately without re-snapping CFrame!
		local dlgOpen, clicked, bodyTxt, hasAcceptBtn = Sea2Controller.ProcessNpcDialogue(player, "travel", nav)
		if dlgOpen then
			st.DialogueWasOpen = true
			st.LastDialogueOpenAt = now
			if next(nav.State.CollisionCache) ~= nil or nav.State.HoverBV ~= nil then
				nav:RestoreCollisions()
			end
			if not hasAcceptBtn and (string.find(bodyTxt, "elite pirate", 1, true) or string.find(bodyTxt, "starter island", 1, true) or string.find(bodyTxt, "already", 1, true)) then
				Sea2Controller.CloseNpcGui(player, "travel")
				st.HasSea2Access = true
				st.ConfirmedSea2Unlocked = true
				st.Stage = "TALK_ELITE_PIRATE"
				return
			end
			if not hasAcceptBtn and (
				string.find(bodyTxt, "good luck", 1, true)
				or string.find(bodyTxt, "fishman", 1, true)
				or string.find(bodyTxt, "fishland", 1, true)
				or (string.find(bodyTxt, "where", 1, true) and string.find(bodyTxt, "map", 1, true))
			) then
				st.HasQuestAccepted = true
			end
			if clicked and hasAcceptBtn then
				st.TravelerConfirmClicks = (st.TravelerConfirmClicks or 0) + 1
				st.LastProgressCheck = now - 0.10
			end
			-- Live-verified guarantee: if replicatesignal (Mode 3) already fired on Accept and waited 0.9s,
			-- the quest IS accepted on the server even if LocalText kept Accept/Decline visible -> close GUI & go farm Fishland!
			if hasAcceptBtn and (st.RepSigSentAt or 0) > 0 and (now - st.RepSigSentAt) >= 0.90 then
				Sea2Controller.CloseNpcGui(player, "travel")
				st.HasQuestAccepted = true
				st.RepSigSentAt = 0
				st.DialogueWasOpen = false
				st.Stage = hasMap and "TALK_TRAVELER_TURNIN" or "FARM_FISHMAN_MAP"
				st.Status = hasMap and "B3: Tra Map cho Traveler" or "B2: Da nhan Q -> Qua Fishland"
				return
			end
			if hasAcceptBtn then
				st.Status = string.format("B1: Bam Accept [M%d #%d]", (((math.max(1, st.AcceptAttemptCount or 1) - 1) % 3) + 1), math.max(1, st.AcceptAttemptCount or 1))
			else
				st.Status = "B1: Cho thoai Traveler..."
			end
			return
		end

		local npcModel, npcCf, inWs = Sea2Controller.FindNpc("Traveler", { "traveler", "traveller" }, SEA1_TRAVELER_FALLBACK_CF)
		local standCf = CFrame.new(npcCf.Position + Vector3.new(0, 1.5, 4.5), npcCf.Position)
		st.CurrentTargetName = "Traveler (War Island)"

		local arrived = snapToCFrame(standCf, "Traveler (War Island)")
		if not arrived then
			st.Status = "B1: TP -> Traveler (War Island)"
			return
		end

		if next(nav.State.CollisionCache) ~= nil or nav.State.HoverBV ~= nil then
			nav:RestoreCollisions()
		end
		if not inWs or not npcModel or not npcModel:IsDescendantOf(workspace) then
			st.Status = "B1: Doi Traveler tai xong..."
			return
		end

		-- 1C. Try direct Quest remote ("take", "Second Sea Map") once when standing next to Traveler
		if (st.DirectTakeTriedAt or -10) < 0 then
			Sea2Controller.TryDirectTakeBringMapQuest(player)
		end

		if st.DialogueWasOpen and (now - (st.LastDialogueOpenAt or 0)) >= 0.45 then
			st.DialogueWasOpen = false
			st.TravelerTalkCount = (st.TravelerTalkCount or 0) + 1
			local hasMapNow, qAccNow = Sea2Controller.CheckProgress(player, character, true)
			if qAccNow or hasMapNow then
				st.Stage = hasMapNow and "TALK_TRAVELER_TURNIN" or "FARM_FISHMAN_MAP"
				st.Status = hasMapNow and "B3: Tra Map cho Traveler" or "B2: Da nhan Q -> Qua Fishland"
				return
			end
		end

		-- Advance after confirmed Accept if QuestBoard text was auto-translated differently
		if (st.TravelerTalkCount or 0) >= 2 and (st.TravelerConfirmClicks or 0) >= 1 then
			st.Stage = hasMap and "TALK_TRAVELER_TURNIN" or "FARM_FISHMAN_MAP"
			st.Status = hasMap and "B3: Tra Map cho Traveler" or "B2: Qua Fishland tim Map"
			return
		end

		if (now - (st.LastNpcInteractAt or 0)) >= 1.15 then
			st.LastNpcInteractAt = now
			Sea2Controller.InteractNpc(player, root, npcModel)
		end
		st.Status = string.format("B1: Mo thoai Traveler (%d/2)", math.min(2, (st.TravelerTalkCount or 0) + 1))
		return
	end

	-- STEP 2: Farm Fishland (Seasoned Fishman Lv.2200 / Soldier Fishman Lv.2150) until Map drops
	if st.Stage == "FARM_FISHMAN_MAP" then
		local mobs = Sea2Controller.GetFishmanMobs(nav, root)
		st.FishmanCount = #mobs
		nav.State.CandidateCount = #mobs

		if #mobs == 0 then
			HitboxExpander.RestoreAll()
			st.CurrentTarget = nil
			local spotCf, spotLabel = Sea2Controller.FindFishmanIslandSpot()
			st.CurrentTargetName = spotLabel or "Fishland"
			snapToCFrame(spotCf, spotLabel or "Fishland")
			st.Status = "B2: TP -> Fishland tim Map"
			return
		end

		local isCastingSkill = ActionDispatcher.State.SkillBusy
			or (now < ActionDispatcher.State.AimLockUntil)
			or (now < ActionDispatcher.State.LockTargetUntil)
		local targetLocked = isCastingSkill and st.CurrentTarget ~= nil and nav:IsValidNpc(st.CurrentTarget)

		local chosen = nil
		if targetLocked then
			chosen = st.CurrentTarget
		else
			if #mobs == 1 then
				st.HopIndex = 1
				st.HopTimer = 0
			else
				if st.HopIndex > #mobs then
					st.HopIndex = 1
					st.HopTimer = 0
					st.HitCurrentTarget = false
				end
				local curSlot = mobs[st.HopIndex].Model
				local changed = (st.CurrentTarget ~= nil and st.CurrentTarget ~= curSlot)
					or (st.CurrentTarget ~= nil and not nav:IsValidNpc(st.CurrentTarget))
				if changed then
					st.HopTimer = 0
					st.HitCurrentTarget = false
				else
					st.HopTimer = st.HopTimer + dt
					if st.HopTimer >= cfg.HopInterval and (st.HitCurrentTarget or st.HopTimer >= 0.35) then
						st.HopTimer = 0
						st.HopIndex = (st.HopIndex % #mobs) + 1
						st.HitCurrentTarget = false
					end
				end
			end
			chosen = mobs[st.HopIndex].Model
		end

		if chosen ~= st.CurrentTarget then
			st.CurrentTarget = chosen
			st.HitCurrentTarget = false
		end

		local tRoot = nav:GetMobRoot(chosen)
		if not tRoot then return end
		st.CurrentTargetName = chosen.Name
		HitboxExpander.Apply(mobs, true, nav.Config.HitboxSize)

		local hoverPos = tRoot.Position + Vector3.new(0, nav.Config.HeightOffset, 0)
		local goal
		if isCastingSkill and (tRoot.Position - hoverPos).Magnitude > 0.05 then
			goal = safeHoverLookAt(hoverPos, tRoot.Position)
		else
			goal = CFrame.new(hoverPos) * CFrame.Angles(math.rad(-90), 0, 0)
		end

		local distToGoal = (goal.Position - root.Position).Magnitude
		if distToGoal > 35 then
			if (now - (st.LastPrepareAt or 0)) >= 0.35 then
				st.LastPrepareAt = now
				TeleportManager.InstantToCFrame(root, goal, chosen.Name)
			else
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				root.CFrame = goal
			end
		else
			local alpha = 1 - (1 - math.clamp(nav.Config.SmoothAlpha, 0.01, 1)) ^ (dt * 60)
			root.CFrame = root.CFrame:Lerp(goal, math.clamp(alpha, 0, 1))
		end

		local dist = (tRoot.Position - root.Position).Magnitude
		nav.State.Distance = dist
		local attackReach = math.max(nav.Config.AttackRange, nav.Config.HeightOffset + 22)
		st.Status = "B2: Farm Fishland tim Map"

		if dist <= attackReach then
			local fired = ActionDispatcher.StepAction(
				player,
				character,
				tRoot.Position,
				true,
				nav.Config.CycleAbilities,
				true,
				root.Position,
				tRoot
			)
			if fired then
				st.HitCurrentTarget = true
			end
		end
		return
	end

	-- STEP 3: Return to Traveler on War Island (2588, 96, -1879) and hand in the Map
	-- Handles BOTH: (a) Talk #1 accepting the quest if player already had a Map, AND (b) Talk #2 turning in the Map!
	if st.Stage == "TALK_TRAVELER_TURNIN" then
		HitboxExpander.RestoreAll()
		st.FishmanCount = 0

		-- 3A. Instant check if Map was already consumed or IsSecondSea unlocked
		if hasSea2 or (st.TurnInStartedWithMap and not hasMap) then
			Sea2Controller.CloseNpcGui(player, "travel")
			st.HasSea2Access = true
			st.ConfirmedSea2Unlocked = true
			st.RepSigSentAt = 0
			st.DialogueWasOpen = false
			st.LastNpcInteractAt = 0
			st.Stage = "TALK_ELITE_PIRATE"
			st.Status = "B4: Qua Starter Island (Elite Pirate)"
			return
		end

		-- 3B. Process an ALREADY-OPEN Traveler dialogue FIRST (never interrupt with snapToCFrame!)
		local dlgOpen, clicked, bodyTxt, hasAcceptBtn = Sea2Controller.ProcessNpcDialogue(player, "travel", nav)
		if dlgOpen then
			st.DialogueWasOpen = true
			st.LastDialogueOpenAt = now
			if next(nav.State.CollisionCache) ~= nil or nav.State.HoverBV ~= nil then
				nav:RestoreCollisions()
			end
			if clicked and hasAcceptBtn then
				st.TurnInConfirmClicks = (st.TurnInConfirmClicks or 0) + 1
				st.LastProgressCheck = now - 0.15
			end
			if not hasAcceptBtn and (
				string.find(bodyTxt, "elite pirate", 1, true)
				or string.find(bodyTxt, "starter island", 1, true)
				or string.find(bodyTxt, "already", 1, true)
			) then
				Sea2Controller.CloseNpcGui(player, "travel")
				st.HasSea2Access = true
				st.ConfirmedSea2Unlocked = true
				st.RepSigSentAt = 0
				st.DialogueWasOpen = false
				st.LastNpcInteractAt = 0
				st.Stage = "TALK_ELITE_PIRATE"
				st.Status = "B4: Da giao Map -> Elite Pirate"
				return
			end
			-- Deadlock-breaker for iOS / Mobile / MuMu:
			-- If replicatesignal already fired on Accept and dialogue stayed open for >= 0.90s,
			-- close Traveler cleanly via DelGui so Step 3 immediately checks IsSecondSea/Map OR starts Talk #2!
			if (st.RepSigSentAt or 0) > 0 and (now - st.RepSigSentAt) >= 0.90 then
				Sea2Controller.CloseNpcGui(player, "travel")
				st.RepSigSentAt = 0
				st.DialogueWasOpen = false
				st.TurnInTalkCount = (st.TurnInTalkCount or 0) + 1
				st.LastNpcInteractAt = now - 0.25
				local stillHasMapNow, _, unlockedNow = Sea2Controller.CheckProgress(player, character, true)
				if unlockedNow or (st.TurnInStartedWithMap and not stillHasMapNow) then
					st.HasSea2Access = true
					st.ConfirmedSea2Unlocked = true
					st.Stage = "TALK_ELITE_PIRATE"
					st.LastNpcInteractAt = 0
					st.Status = "B4: Da giao Map -> Elite Pirate"
				else
					st.Status = string.format("B3: Mo lai Traveler giao Map (%d)...", st.TurnInTalkCount + 1)
				end
				return
			end
			if hasAcceptBtn then
				st.Status = string.format("B3: Giao Map [T%d M%d #%d]", (st.TurnInTalkCount or 0) + 1, (((math.max(1, st.AcceptAttemptCount or 1) - 1) % 3) + 1), math.max(1, st.AcceptAttemptCount or 1))
			else
				st.Status = "B3: Cho thoai Traveler..."
			end
			return
		end

		if st.DialogueWasOpen and (now - (st.LastDialogueOpenAt or 0)) >= 0.35 then
			st.DialogueWasOpen = false
			st.TurnInTalkCount = (st.TurnInTalkCount or 0) + 1
			local stillHasMap, _, unlockedNow = Sea2Controller.CheckProgress(player, character, true)
			if unlockedNow or (st.TurnInStartedWithMap and not stillHasMap) then
				st.HasSea2Access = true
				st.ConfirmedSea2Unlocked = true
				st.Stage = "TALK_ELITE_PIRATE"
				st.LastNpcInteractAt = 0
				st.Status = "B4: Qua Starter Island (Elite Pirate)"
				return
			end
		end

		local npcModel, npcCf, inWs = Sea2Controller.FindNpc("Traveler", { "traveler", "traveller" }, SEA1_TRAVELER_FALLBACK_CF)
		local standCf = CFrame.new(npcCf.Position + Vector3.new(0, 1.5, 4.5), npcCf.Position)
		st.CurrentTargetName = "Traveler (Tra Map)"

		local arrived = snapToCFrame(standCf, "Traveler (Tra Map)")
		if not arrived then
			st.Status = "B3: TP -> War Island tra Map"
			return
		end

		if next(nav.State.CollisionCache) ~= nil or nav.State.HoverBV ~= nil then
			nav:RestoreCollisions()
		end
		if not inWs or not npcModel or not npcModel:IsDescendantOf(workspace) then
			st.Status = "B3: Doi Traveler tai xong..."
			return
		end

		local stillHasMap, _, unlockedNow = Sea2Controller.CheckProgress(player, character, true)
		if unlockedNow or (st.TurnInStartedWithMap and not stillHasMap) then
			st.HasSea2Access = true
			st.ConfirmedSea2Unlocked = true
			st.Stage = "TALK_ELITE_PIRATE"
			st.LastNpcInteractAt = 0
			st.Status = "B4: Qua Starter Island (Elite Pirate)"
			return
		end

		if (now - (st.LastNpcInteractAt or 0)) >= 0.95 then
			st.LastNpcInteractAt = now
			Sea2Controller.InteractNpc(player, root, npcModel)
		end
		st.Status = string.format("B3: Noi chuyen Traveler tra Map (%d)", (st.TurnInTalkCount or 0) + 1)
		return
	end

	-- STEP 4: Go to Starter Island dock (-2163, 17, -3988) -> talk to Elite Pirate -> Sea 2
	if st.Stage == "TALK_ELITE_PIRATE" then
		HitboxExpander.RestoreAll()
		st.FishmanCount = 0

		-- 4A. Process an ALREADY-OPEN Elite Pirate dialogue FIRST
		local dlgOpen, clicked, _, hasAcceptBtn = Sea2Controller.ProcessNpcDialogue(player, "elite", nav)
		if dlgOpen then
			st.DialogueWasOpen = true
			st.LastDialogueOpenAt = now
			if next(nav.State.CollisionCache) ~= nil or nav.State.HoverBV ~= nil then
				nav:RestoreCollisions()
			end
			if (st.RepSigSentAt or 0) > 0 and (now - st.RepSigSentAt) >= 2.2 then
				Sea2Controller.CloseNpcGui(player, "elite")
				st.RepSigSentAt = 0
				st.DialogueWasOpen = false
				st.LastNpcInteractAt = now - 0.25
				st.Status = "B4: Thu lai Elite Pirate -> Sea 2..."
				return
			end
			if hasAcceptBtn then
				st.Status = string.format("B4: Xac nhan Sea 2 [M%d #%d]", (((math.max(1, st.AcceptAttemptCount or 1) - 1) % 3) + 1), math.max(1, st.AcceptAttemptCount or 1))
			elseif clicked then
				st.Status = "B4: Dang dich chuyen sang Sea 2..."
			else
				st.Status = "B4: Cho thoai Elite Pirate..."
			end
			return
		end

		local npcModel, npcCf, inWs = Sea2Controller.FindNpc("ElitePirate", { "elitepirate" }, SEA1_ELITE_PIRATE_FALLBACK_CF)
		local standCf = CFrame.new(npcCf.Position + Vector3.new(0, 1.5, 4.5), npcCf.Position)
		st.CurrentTargetName = "Elite Pirate (Starter Island)"

		local arrived = snapToCFrame(standCf, "Elite Pirate (Sea 2)")
		if not arrived then
			st.Status = "B4: TP -> Elite Pirate (Starter Island)"
			return
		end

		if next(nav.State.CollisionCache) ~= nil or nav.State.HoverBV ~= nil then
			nav:RestoreCollisions()
		end
		if not inWs or not npcModel or not npcModel:IsDescendantOf(workspace) then
			st.Status = "B4: Doi Elite Pirate tai xong..."
			return
		end

		if (now - (st.LastNpcInteractAt or 0)) >= 1.1 then
			st.LastNpcInteractAt = now
			Sea2Controller.InteractNpc(player, root, npcModel)
		end
		st.Status = "B4: Noi chuyen Elite Pirate -> Sea 2"
		return
	end
end

-- MODULE 7.5: FastModeController (v5.33 - FPS Boost / Low GFX, Reversible)
-- ============================================================================
local FastModeController = {
	Enabled = false,
	RunToken = 0,
	WorkspaceConn = nil,
	LightingConn = nil,
	SavedLighting = nil,
	SavedTerrain = nil,
	SavedQuality = nil,
	SavedEnabled = setmetatable({}, { __mode = "k" }),
	SavedVisible = setmetatable({}, { __mode = "k" }),
	SavedTransparency = setmetatable({}, { __mode = "k" }),
	SavedMaterial = setmetatable({}, { __mode = "k" }),
	SavedCastShadow = setmetatable({}, { __mode = "k" }),
	SavedReflectance = setmetatable({}, { __mode = "k" }),
	SavedAtmos = setmetatable({}, { __mode = "k" }),
}

local function isProtectedHakiVisual(inst)
	local lp = Players.LocalPlayer
	local char = lp and lp.Character
	if not char or not inst:IsDescendantOf(char) then
		return false
	end
	local low = string.lower(inst.Name)
	return string.find(low, "haki", 1, true) ~= nil
		or string.find(low, "buso", 1, true) ~= nil
		or string.find(low, "armament", 1, true) ~= nil
		or low == "ken"
		or string.sub(low, 1, 3) == "ken"
		or string.find(low, "observ", 1, true) ~= nil
end

local function isProtectedKenLighting(inst)
	if inst.Parent ~= Lighting then
		return false
	end
	local low = string.lower(inst.Name)
	return low == "ken"
		or string.sub(low, 1, 3) == "ken"
		or string.find(low, "observ", 1, true) ~= nil
		or string.find(low, "instinct", 1, true) ~= nil
		or string.find(low, "vision", 1, true) ~= nil
end

function FastModeController.ApplyToInstance(inst)
	if not inst or not inst.Parent then
		return
	end

	if inst:IsA("ParticleEmitter")
		or inst:IsA("Trail")
		or inst:IsA("Beam")
		or inst:IsA("Fire")
		or inst:IsA("Smoke")
		or inst:IsA("Sparkles")
		or inst:IsA("PointLight")
		or inst:IsA("SpotLight")
		or inst:IsA("SurfaceLight")
		or inst:IsA("Highlight")
	then
		if isProtectedHakiVisual(inst) or (inst:IsA("Highlight") and StatusSync.AutoKenEnabled) then
			return
		end
		if inst.Enabled then
			if FastModeController.SavedEnabled[inst] == nil then
				FastModeController.SavedEnabled[inst] = true
			end
			pcall(function() inst.Enabled = false end)
		end
		return
	end

	if inst:IsA("Explosion") then
		if inst.Visible then
			if FastModeController.SavedVisible[inst] == nil then
				FastModeController.SavedVisible[inst] = true
			end
			pcall(function() inst.Visible = false end)
		end
		return
	end

	if inst:IsA("PostEffect") or inst:IsA("Clouds") then
		if isProtectedKenLighting(inst) or inst == StatusSync.KenTrackedEffect then
			return
		end
		if inst.Enabled then
			if FastModeController.SavedEnabled[inst] == nil then
				FastModeController.SavedEnabled[inst] = true
			end
			pcall(function() inst.Enabled = false end)
		end
		return
	end

	if inst:IsA("Atmosphere") then
		if not FastModeController.SavedAtmos[inst] then
			FastModeController.SavedAtmos[inst] = {
				Density = inst.Density,
				Haze = inst.Haze,
				Glare = inst.Glare,
			}
		end
		pcall(function()
			inst.Density = 0
			inst.Haze = 0
			inst.Glare = 0
		end)
		return
	end

	if inst:IsA("Decal") or inst:IsA("Texture") then
		local lp = Players.LocalPlayer
		local char = lp and lp.Character
		if char and inst:IsDescendantOf(char) then
			return
		end
		if inst.Transparency < 1 then
			if FastModeController.SavedTransparency[inst] == nil then
				FastModeController.SavedTransparency[inst] = inst.Transparency
			end
			pcall(function() inst.Transparency = 1 end)
		end
		return
	end

	if inst:IsA("BasePart") and not inst:IsA("Terrain") then
		if inst.CastShadow then
			if FastModeController.SavedCastShadow[inst] == nil then
				FastModeController.SavedCastShadow[inst] = true
			end
			pcall(function() inst.CastShadow = false end)
		end
		if inst.Material ~= Enum.Material.SmoothPlastic then
			if FastModeController.SavedMaterial[inst] == nil then
				FastModeController.SavedMaterial[inst] = inst.Material
			end
			pcall(function() inst.Material = Enum.Material.SmoothPlastic end)
		end
		if inst.Reflectance ~= 0 then
			if FastModeController.SavedReflectance[inst] == nil then
				FastModeController.SavedReflectance[inst] = inst.Reflectance
			end
			pcall(function() inst.Reflectance = 0 end)
		end
	end
end

function FastModeController.DisconnectListeners()
	if FastModeController.WorkspaceConn then
		pcall(function() FastModeController.WorkspaceConn:Disconnect() end)
		FastModeController.WorkspaceConn = nil
	end
	if FastModeController.LightingConn then
		pcall(function() FastModeController.LightingConn:Disconnect() end)
		FastModeController.LightingConn = nil
	end
end

function FastModeController.SetEnabled(enable, immediate)
	local want = enable == true
	if FastModeController.Enabled == want then
		return
	end
	FastModeController.Enabled = want
	FastModeController.RunToken = FastModeController.RunToken + 1
	local token = FastModeController.RunToken
	FastModeController.DisconnectListeners()

	if want then
		if not FastModeController.SavedLighting then
			local savedL = {}
			pcall(function() savedL.GlobalShadows = Lighting.GlobalShadows end)
			pcall(function() savedL.FogEnd = Lighting.FogEnd end)
			pcall(function() savedL.EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale end)
			pcall(function() savedL.EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale end)
			pcall(function() savedL.ShadowSoftness = Lighting.ShadowSoftness end)
			FastModeController.SavedLighting = savedL
		end
		pcall(function() Lighting.GlobalShadows = false end)
		pcall(function() Lighting.FogEnd = 9e9 end)
		pcall(function() Lighting.EnvironmentDiffuseScale = 0 end)
		pcall(function() Lighting.EnvironmentSpecularScale = 0 end)
		pcall(function() Lighting.ShadowSoftness = 0 end)

		local terrain = workspace:FindFirstChildOfClass("Terrain")
		if terrain then
			if not FastModeController.SavedTerrain then
				local savedT = {}
				pcall(function() savedT.WaterWaveSize = terrain.WaterWaveSize end)
				pcall(function() savedT.WaterWaveSpeed = terrain.WaterWaveSpeed end)
				pcall(function() savedT.WaterReflectance = terrain.WaterReflectance end)
				pcall(function() savedT.WaterTransparency = terrain.WaterTransparency end)
				FastModeController.SavedTerrain = savedT
			end
			pcall(function()
				terrain.WaterWaveSize = 0
				terrain.WaterWaveSpeed = 0
				terrain.WaterReflectance = 0
				terrain.WaterTransparency = 0
			end)
		end

		pcall(function()
			local renderSettings = settings().Rendering
			if renderSettings then
				if FastModeController.SavedQuality == nil then
					FastModeController.SavedQuality = renderSettings.QualityLevel
				end
				renderSettings.QualityLevel = Enum.QualityLevel.Level01
			end
		end)

		for _, child in ipairs(Lighting:GetChildren()) do
			FastModeController.ApplyToInstance(child)
		end

		FastModeController.LightingConn = Lighting.ChildAdded:Connect(function(child)
			if FastModeController.Enabled then
				FastModeController.ApplyToInstance(child)
			end
		end)
		FastModeController.WorkspaceConn = workspace.DescendantAdded:Connect(function(desc)
			if FastModeController.Enabled then
				FastModeController.ApplyToInstance(desc)
			end
		end)

		task.spawn(function()
			local list = workspace:GetDescendants()
			local count = 0
			for _, desc in ipairs(list) do
				if FastModeController.RunToken ~= token or not FastModeController.Enabled then
					return
				end
				FastModeController.ApplyToInstance(desc)
				count = count + 1
				if count >= 400 then
					count = 0
					task.wait()
				end
			end
		end)
	else
		local savedL = FastModeController.SavedLighting
		if savedL then
			pcall(function() if savedL.GlobalShadows ~= nil then Lighting.GlobalShadows = savedL.GlobalShadows end end)
			pcall(function() if savedL.FogEnd ~= nil then Lighting.FogEnd = savedL.FogEnd end end)
			pcall(function() if savedL.EnvironmentDiffuseScale ~= nil then Lighting.EnvironmentDiffuseScale = savedL.EnvironmentDiffuseScale end end)
			pcall(function() if savedL.EnvironmentSpecularScale ~= nil then Lighting.EnvironmentSpecularScale = savedL.EnvironmentSpecularScale end end)
			pcall(function() if savedL.ShadowSoftness ~= nil then Lighting.ShadowSoftness = savedL.ShadowSoftness end end)
			FastModeController.SavedLighting = nil
		end

		local terrain = workspace:FindFirstChildOfClass("Terrain")
		local savedT = FastModeController.SavedTerrain
		if terrain and savedT then
			pcall(function()
				if savedT.WaterWaveSize ~= nil then terrain.WaterWaveSize = savedT.WaterWaveSize end
				if savedT.WaterWaveSpeed ~= nil then terrain.WaterWaveSpeed = savedT.WaterWaveSpeed end
				if savedT.WaterReflectance ~= nil then terrain.WaterReflectance = savedT.WaterReflectance end
				if savedT.WaterTransparency ~= nil then terrain.WaterTransparency = savedT.WaterTransparency end
			end)
			FastModeController.SavedTerrain = nil
		end

		if FastModeController.SavedQuality ~= nil then
			local prevQ = FastModeController.SavedQuality
			FastModeController.SavedQuality = nil
			pcall(function()
				local renderSettings = settings().Rendering
				if renderSettings then
					renderSettings.QualityLevel = prevQ
				end
			end)
		end

		local function restoreTables()
			local step = 0
			local function bump()
				if immediate then
					return false
				end
				step = step + 1
				if step >= 500 then
					step = 0
					task.wait()
					return FastModeController.RunToken ~= token or FastModeController.Enabled
				end
				return false
			end

			for inst, val in pairs(FastModeController.SavedEnabled) do
				if inst and inst.Parent then pcall(function() inst.Enabled = val end) end
				FastModeController.SavedEnabled[inst] = nil
				if bump() then return end
			end
			for inst, val in pairs(FastModeController.SavedVisible) do
				if inst and inst.Parent then pcall(function() inst.Visible = val end) end
				FastModeController.SavedVisible[inst] = nil
				if bump() then return end
			end
			for inst, val in pairs(FastModeController.SavedAtmos) do
				if inst and inst.Parent then
					pcall(function()
						inst.Density = val.Density
						inst.Haze = val.Haze
						inst.Glare = val.Glare
					end)
				end
				FastModeController.SavedAtmos[inst] = nil
				if bump() then return end
			end
			for inst, val in pairs(FastModeController.SavedTransparency) do
				if inst and inst.Parent then pcall(function() inst.Transparency = val end) end
				FastModeController.SavedTransparency[inst] = nil
				if bump() then return end
			end
			for inst, val in pairs(FastModeController.SavedCastShadow) do
				if inst and inst.Parent then pcall(function() inst.CastShadow = val end) end
				FastModeController.SavedCastShadow[inst] = nil
				if bump() then return end
			end
			for inst, val in pairs(FastModeController.SavedMaterial) do
				if inst and inst.Parent then pcall(function() inst.Material = val end) end
				FastModeController.SavedMaterial[inst] = nil
				if bump() then return end
			end
			for inst, val in pairs(FastModeController.SavedReflectance) do
				if inst and inst.Parent then pcall(function() inst.Reflectance = val end) end
				FastModeController.SavedReflectance[inst] = nil
				if bump() then return end
			end
		end

		if immediate then
			restoreTables()
		else
			task.spawn(restoreTables)
		end
	end
end

-- ============================================================================
-- MODULE 7.4: Sea3Controller (v5.87 - Auto Sea 3: Lv.4000 + 6 Materials + Jack Stones + The Squid + Kraken Tentacle + Whirlpool)
-- ============================================================================
local SEA3_MIN_LEVEL = 4000
local SEA2_JACK_STONES_FALLBACK_CF = CFrame.new(6559, 457, -3230)
local SEA2_THE_SQUID_FALLBACK_CF = CFrame.new(-6127, 17, 1805)
local SEA2_SUMMON_TENTACLE_FALLBACK_CF = CFrame.new(-8056, 33, 3222)

local SEA3_REQUIRED_MATERIALS = {
	{ Key = "Log", Label = "Log", Need = 50, Aliases = { "log", "woodlog" } },
	{ Key = "Fresh Fish", Label = "Fish", Need = 50, Aliases = { "freshfish", "fresh fish" } },
	{ Key = "Angellic's Feather", Label = "Feather", Need = 15, Aliases = { "angellicsfeather", "angelicsfeather", "angellicfeather", "angelicfeather" } },
	{ Key = "Pile of Bones", Label = "Bones", Need = 10, Aliases = { "pileofbones", "pileofbone" } },
	{ Key = "Undead's Ooze", Label = "Ooze", Need = 10, Aliases = { "undeadsooze", "undeadooze" } },
	{ Key = "Sea King's Blood", Label = "SKBlood", Need = 1, Aliases = { "seakingsblood", "seakingblood", "skblood" } },
}

local SEA3_CRAFT_WORDS = {
	"craft", "make", "create", "forge", "heart of sea", "yes", "accept", "confirm", "sure",
	"ok", "okay", "next", "continue", "talk", "third sea", "sea 3", "sail", "travel", "go",
	"ready", "unlock", "enter",
	_vn("ch~E1~BA~BF t~E1~BA~A1o"),
	_vn("~C4~91~E1~BB~93ng ~C3~BD"),
	_vn("ti~E1~BA~BFp t~E1~BB~A5c"),
	_vn("ch~E1~BA~A5p nh~E1~BA~ADn"),
	_vn("x~C3~A1c nh~E1~BA~ADn"),
	_vn("c~C3~B3"),
}

local Sea3Controller = {
	Config = {
		Enabled = false,
		MinLevel = SEA3_MIN_LEVEL,
		HoverHeight = 24,
		LowHpHoverHeight = 18,
		MinWaterClearance = 20,
		SafeHeight = 45,
		HitboxSize = 36,
	},
	State = {
		Status = "IDLE",
		CurrentTargetName = "none",
		HasHeartOfSea = false,
		AllMaterialsReady = false,
		MissingSummary = "",
		QuestActive = false,
		SquidQuestAccepted = false,
		SquidInteractCount = 0,
		SquidAcceptedAt = 0,
		UnlockedSea3 = false,
		KrakenKilled = false,
		SawKrakenLive = false,
		KrakenCount = 0,
		LastProgressCheck = -10,
		LastInteractAt = -10,
		LastDialogueAt = -10,
		LastAltarScanAt = -10,
		LastWhirlpoolScanAt = -10,
		CachedAltarCf = nil,
		CachedAltarObj = nil,
		CachedWhirlpoolPart = nil,
		MaterialCounts = {},
		HopTimer = 0,
		HopIndex = 1,
		HitCurrentTarget = false,
		CurrentTarget = nil,
		NpcCache = {},
		IsFlying = false,
		LastPrepareAt = 0,
		KrakenLostSince = 0,
		LastKrakenPos = nil,
		KrakenSkipUntil = setmetatable({}, { __mode = "k" }),
		KrakenTrackModel = nil,
		KrakenTrackHp = -1,
		KrakenLastDropAt = 0,
		CraftCloseTries = 0,
	},
}

function Sea3Controller.ResetState()
	local st = Sea3Controller.State
	st.Status = "IDLE"
	st.CurrentTargetName = "none"
	st.HasHeartOfSea = false
	st.AllMaterialsReady = false
	st.MissingSummary = ""
	st.QuestActive = false
	st.SquidQuestAccepted = false
	st.SquidInteractCount = 0
	st.SquidAcceptedAt = 0
	st.UnlockedSea3 = false
	st.KrakenKilled = false
	st.SawKrakenLive = false
	st.KrakenCount = 0
	st.LastProgressCheck = -10
	st.LastInteractAt = -10
	st.LastDialogueAt = -10
	st.LastAltarScanAt = -10
	st.LastWhirlpoolScanAt = -10
	st.CachedAltarCf = nil
	st.CachedAltarObj = nil
	st.CachedWhirlpoolPart = nil
	st.MaterialCounts = {}
	st.HopTimer = 0
	st.HopIndex = 1
	st.HitCurrentTarget = false
	st.CurrentTarget = nil
	st.NpcCache = {}
	st.IsFlying = false
	st.LastPrepareAt = 0
	st.KrakenLostSince = 0
	st.LastKrakenPos = nil
	table.clear(st.KrakenSkipUntil)
	st.KrakenTrackModel = nil
	st.KrakenTrackHp = -1
	st.KrakenLastDropAt = 0
	st.CraftCloseTries = 0
end

function Sea3Controller.NeedsHover()
	local st = Sea3Controller.State
	return st.IsFlying == true or (st.KrakenCount or 0) > 0
end

function Sea3Controller.IsActive(player)
	if not Sea3Controller.Config.Enabled then
		return false
	end
	local sea = Sea2Controller.DetectCurrentSea()
	if sea ~= 2 then
		return false
	end
	local lvl = QuestManager.GetPlayerLevel(player)
	return lvl >= (Sea3Controller.Config.MinLevel or SEA3_MIN_LEVEL)
end

function Sea3Controller.CheckProgress(player, character, force)
	local st = Sea3Controller.State
	local now = os.clock()
	if not force and (now - st.LastProgressCheck) < 1.2 then
		return st
	end
	st.LastProgressCheck = now

	local counts = {}
	for _, m in ipairs(SEA3_REQUIRED_MATERIALS) do
		counts[m.Key] = 0
	end

	local hasHeart = false
	local unlocked = st.UnlockedSea3

	local function recordItem(rawName, rawAmt)
		local norm = normalizeKey(tostring(rawName or ""))
		if norm == "" then
			return
		end
		local amt = tonumber(rawAmt) or 1
		if norm == "heartofsea" or string.find(norm, "heartofsea", 1, true) then
			if amt > 0 then
				hasHeart = true
			end
		end
		if norm == "krakenscache" or norm == "krakencache" or string.find(norm, "krakenscache", 1, true) or string.find(norm, "krakencache", 1, true) then
			if amt > 0 then
				unlocked = true
			end
		end
		for _, m in ipairs(SEA3_REQUIRED_MATERIALS) do
			for _, alias in ipairs(m.Aliases) do
				if norm == normalizeKey(alias) then
					if amt > (counts[m.Key] or 0) then
						counts[m.Key] = amt
					end
					break
				end
			end
		end
	end

	local function scanToolContainer(container)
		if not container then return end
		for _, obj in ipairs(container:GetChildren()) do
			recordItem(obj.Name, 1)
		end
	end

	scanToolContainer(player:FindFirstChild("Backpack"))
	scanToolContainer(character)

	local pStats = player:FindFirstChild("PlayerStats")
	if pStats then
		for _, obj in ipairs(pStats:GetChildren()) do
			local lowName = string.lower(obj.Name)
			if obj:IsA("StringValue") then
				local val = tostring(obj.Value or "")
				if lowName == "material" or lowName == "materials" or lowName == "inventory" or lowName == "items" then
					local okJ, decoded = pcall(HttpService.JSONDecode, HttpService, val)
					if okJ and type(decoded) == "table" then
						for k, v in pairs(decoded) do
							if type(v) == "number" then
								recordItem(k, v)
							elseif type(v) == "table" then
								local nm = v.Name or v.Item or k
								local am = v.Amount or v.Count or v.Quantity or 1
								recordItem(nm, am)
							elseif type(v) == "string" then
								recordItem(v, 1)
							end
						end
					end
				elseif string.find(lowName, "thirdsea", 1, true)
					or string.find(lowName, "sea3", 1, true)
					or string.find(lowName, "kraken", 1, true)
					or string.find(lowName, "tentacle", 1, true)
					or lowName == "questprogression"
				then
					local lowVal = string.lower(val)
					if string.find(lowVal, "thirdsea", 1, true)
						or string.find(lowVal, "sea3", 1, true)
						or string.find(lowVal, "kraken", 1, true)
						or string.find(lowVal, "tentacle", 1, true)
						or string.find(lowVal, "squid", 1, true)
						or string.find(lowVal, "unlock", 1, true)
						or string.find(lowVal, "done", 1, true)
						or string.find(lowVal, "yes", 1, true)
						or string.find(lowVal, "true", 1, true)
					then
						if lowName ~= "questprogression" then
							unlocked = true
						elseif string.find(lowVal, "thirdsea", 1, true)
							or string.find(lowVal, "sea3", 1, true)
							or string.find(lowVal, "kraken", 1, true)
							or string.find(lowVal, "tentacle", 1, true)
						then
							unlocked = true
						end
					end
				end
			elseif obj:IsA("BoolValue") then
				if (string.find(lowName, "thirdsea", 1, true) or string.find(lowName, "sea3", 1, true)) and obj.Value == true then
					unlocked = true
				end
			elseif obj:IsA("NumberValue") or obj:IsA("IntValue") then
				if (string.find(lowName, "thirdsea", 1, true) or string.find(lowName, "sea3", 1, true)) and obj.Value >= 1 then
					unlocked = true
				end
				recordItem(obj.Name, obj.Value)
			end
		end
	end

	local missingParts = {}
	local allReady = true
	for _, m in ipairs(SEA3_REQUIRED_MATERIALS) do
		local cur = counts[m.Key] or 0
		if cur < m.Need then
			allReady = false
			table.insert(missingParts, string.format("%s %d/%d", m.Label, cur, m.Need))
		end
	end

	local questActive = false
	local hasActiveQ, activeText = QuestManager.HasActiveQuestGui(player)
	if hasActiveQ and type(activeText) == "string" then
		local lowQ = string.lower(activeText)
		if string.find(lowQ, "kraken", 1, true)
			or string.find(lowQ, "tentacle", 1, true)
			or string.find(lowQ, "squid", 1, true)
			or string.find(lowQ, "heart of sea", 1, true)
			or string.find(lowQ, "third sea", 1, true)
		then
			questActive = true
		end
	end

	st.MaterialCounts = counts
	st.HasHeartOfSea = hasHeart
	st.AllMaterialsReady = allReady
	st.MissingSummary = (#missingParts > 0) and table.concat(missingParts, ", ") or "DU 6/6 NL"
	st.QuestActive = questActive or (st.SquidQuestAccepted == true)
	if unlocked then
		st.UnlockedSea3 = true
	end
	return st
end

function Sea3Controller.FindKrakenMobs(nav, root, character, forceBroad)
	local st = Sea3Controller.State
	local now = os.clock()
	local list = {}
	local seen = {}
	local altarPos = SEA2_SUMMON_TENTACLE_FALLBACK_CF.Position
	local nearAltar = root and ((root.Position - altarPos).Magnitude <= 600)
	local refWaterY = BossController.GetWaterSurfaceY(altarPos, character)

	local function addIfValid(model, requireName)
		if seen[model] or not nav:IsValidNpc(model) then
			return
		end
		local mRoot = nav:GetMobRoot(model)
		if not mRoot then
			return
		end
		if requireName then
			local low = string.lower(model.Name)
			if not (string.find(low, "kraken", 1, true) or string.find(low, "tentacle", 1, true)) then
				return
			end
		else
			if (mRoot.Position - altarPos).Magnitude > 450 then
				return
			end
		end
		local kHum = model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildWhichIsA("Humanoid", true)
		local hpVal = kHum and kHum.Health or 1e9
		local maxHpVal = (kHum and kHum.MaxHealth > 0) and kHum.MaxHealth or 1e9
		local skipUntil = st.KrakenSkipUntil[model]
		local isSkipped = (skipUntil ~= nil and now < skipUntil)
		-- Detect bugged upside-down / sky-floating tentacle (abnormally high above ocean surface)
		local isFloating = (mRoot.Position.Y > (refWaterY + 50)) or (mRoot.Position.Y < (refWaterY - 65))
		seen[model] = true
		table.insert(list, {
			Model = model,
			Root = mRoot,
			Humanoid = kHum,
			Health = hpVal,
			MaxHealth = maxHpVal,
			Alive = true,
			IsSkipped = isSkipped,
			IsFloating = isFloating,
			Dist = (mRoot.Position - root.Position).Magnitude,
			Id = safeInstanceId(model),
		})
	end

	local models = nav:CollectMonsterModels(false)
	for _, model in ipairs(models) do
		addIfValid(model, true)
	end
	-- Always do a broad scan if forceBroad or <= 1 tentacle found near altar so a 2nd healthy tentacle is never missed!
	if forceBroad or (#list <= 1 and nearAltar) then
		local broadModels = nav:CollectMonsterModels(true)
		for _, model in ipairs(broadModels) do
			addIfValid(model, true)
		end
		if #list == 0 and nearAltar then
			for _, model in ipairs(broadModels) do
				addIfValid(model, false)
			end
		end
	end

	table.sort(list, function(a, b)
		-- 1. Unskipped (not stalled/bugged) ALWAYS first
		if a.IsSkipped ~= b.IsSkipped then
			return not a.IsSkipped
		end
		-- 2. Normal sea-level tentacle ALWAYS before a sky-floating bugged tentacle
		if a.IsFloating ~= b.IsFloating then
			return not a.IsFloating
		end
		-- 3. Finish damaged/lowest-HP tentacle first
		if math.abs(a.Health - b.Health) >= 50 then
			return a.Health < b.Health
		end
		-- 4. Nearest tentacle
		if math.abs(a.Dist - b.Dist) >= 2 then
			return a.Dist < b.Dist
		end
		return a.Id < b.Id
	end)
	return list
end

function Sea3Controller.FindAltarCFrame(squidCf)
	local st = Sea3Controller.State
	local now = os.clock()

	-- 1. Direct NPC lookup for "Summon Tentacle" (display name: Mystery Altar) in workspace.AllNPC / ReplicatedStorage.NPC
	local npcObj, npcCf = Sea2Controller.FindNpc("SummonTentacle", { "summontentacle", "summon tentacle", "mysteryaltar", "mystery altar" }, SEA2_SUMMON_TENTACLE_FALLBACK_CF)
	if npcCf then
		st.CachedAltarCf = npcCf
		st.CachedAltarObj = npcObj
		return npcCf, npcObj
	end

	if st.CachedAltarCf and (now - st.LastAltarScanAt) < 5 then
		return st.CachedAltarCf, st.CachedAltarObj
	end
	st.LastAltarScanAt = now

	local bestCf, bestObj, bestScore = nil, nil, -1
	local function consider(obj, score)
		local cf = nil
		if obj:IsA("BasePart") and obj.Position.Magnitude > 5 then
			cf = obj.CFrame
		elseif obj:IsA("Model") then
			local p = obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart")
			if p and p.Position.Magnitude > 5 then
				cf = p.CFrame
			else
				local ok, piv = pcall(obj.GetPivot, obj)
				if ok and typeof(piv) == "CFrame" and piv.Position.Magnitude > 5 then
					cf = piv
				end
			end
		end
		if cf and score > bestScore then
			bestScore = score
			bestCf = cf
			bestObj = obj
		end
	end

	local squidPos = squidCf and squidCf.Position or nil
	local containers = {}
	for _, fName in ipairs({ "AllNPC", "NPCs", "NPC", "Island", "Islands" }) do
		local f = workspace:FindFirstChild(fName)
		if f then table.insert(containers, f) end
	end
	local rsNpc = ReplicatedStorage:FindFirstChild("NPC")
	if rsNpc then table.insert(containers, rsNpc) end

	for _, folder in ipairs(containers) do
		for _, desc in ipairs(folder:GetDescendants()) do
			if desc:IsA("Model") or desc:IsA("BasePart") then
				local low = string.lower(desc.Name)
				local norm = normalizeKey(low)
				if string.find(norm, "mysteryaltar", 1, true) or string.find(low, "mystery altar", 1, true) then
					consider(desc, 200)
				elseif (string.find(low, "altar", 1, true) or string.find(low, "kraken", 1, true)) and not string.find(low, "summonaltar", 1, true) then
					local pos = nil
					if desc:IsA("BasePart") then
						pos = desc.Position
					elseif desc:IsA("Model") then
						local p = desc:FindFirstChild("HumanoidRootPart") or desc.PrimaryPart or desc:FindFirstChildWhichIsA("BasePart")
						pos = p and p.Position or nil
					end
					if pos and (not squidPos or (pos - squidPos).Magnitude <= 3500) then
						local sc = 40
						if desc:FindFirstChildWhichIsA("ProximityPrompt", true) or desc:FindFirstChildWhichIsA("ClickDetector", true) then
							sc = sc + 50
						end
						consider(desc, sc)
					end
				end
			end
		end
	end

	if bestCf then
		st.CachedAltarCf = bestCf
		st.CachedAltarObj = bestObj
		return bestCf, bestObj
	end
	return nil, nil
end

function Sea3Controller.FindWhirlpool(refPos)
	local st = Sea3Controller.State
	local now = os.clock()
	if st.CachedWhirlpoolPart and st.CachedWhirlpoolPart.Parent and (now - st.LastWhirlpoolScanAt) < 8 then
		return st.CachedWhirlpoolPart
	end
	st.LastWhirlpoolScanAt = now

	local bestPart, bestScore = nil, -1
	for _, desc in ipairs(workspace:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Position.Magnitude > 5 then
			local low = string.lower(desc.Name)
			local pLow = desc.Parent and string.lower(desc.Parent.Name) or ""
			if string.find(low, "whirlpool", 1, true)
				or string.find(low, "vortex", 1, true)
				or string.find(low, "thirdsea", 1, true)
				or string.find(low, "sea3", 1, true)
				or string.find(pLow, "whirlpool", 1, true)
				or string.find(pLow, "thirdsea", 1, true)
			then
				local sc = 30
				if refPos and (desc.Position - refPos).Magnitude < 1800 then
					sc = sc + 40
				end
				if desc:FindFirstChildOfClass("TouchTransmitter") or desc:FindFirstChildOfClass("ProximityPrompt") then
					sc = sc + 30
				end
				if sc > bestScore then
					bestScore = sc
					bestPart = desc
				end
			end
		end
	end

	st.CachedWhirlpoolPart = bestPart
	return bestPart
end

local function isGuiObjTrulyVisible(obj)
	if not obj or not obj.Parent then
		return false
	end
	if obj:IsA("GuiObject") then
		if not obj.Visible then
			return false
		end
		local sz = obj.AbsoluteSize
		if sz.X < 4 or sz.Y < 4 then
			return false
		end
	end
	local cur = obj.Parent
	while cur do
		if cur:IsA("ScreenGui") then
			return cur.Enabled == true
		end
		if cur:IsA("GuiObject") then
			if not cur.Visible then
				return false
			end
			local cLow = string.lower(cur.Name)
			if cLow == "starterframe" or cLow == "questframe" or cLow == "questboard" then
				return false
			end
		end
		cur = cur.Parent
	end
	return false
end

local function getButtonDisplayText(btn)
	local txt = ""
	if btn:IsA("TextButton") then
		txt = string.lower(stripRichTags(btn.Text))
	end
	if txt == "" then
		for _, lbl in ipairs(btn:GetDescendants()) do
			if lbl:IsA("TextLabel") and lbl.Visible then
				local t = string.lower(stripRichTags(lbl.Text))
				if t ~= "" then
					txt = t
					break
				end
			end
		end
	end
	return txt
end

local SEA3_EXACT_ACTION_WORDS = {
	["heart of sea"] = 100,
	["craft"] = 90,
	["forge"] = 90,
	["make"] = 85,
	["create"] = 85,
	["buy"] = 85,
	["accept"] = 80,
	["confirm"] = 80,
	["yes"] = 75,
	["sure"] = 70,
	["ok"] = 65,
	["okay"] = 65,
	["next"] = 60,
	["continue"] = 60,
	["unlock"] = 75,
	["enter"] = 70,
	["third sea"] = 75,
	["sea 3"] = 75,
	[_vn("ch~E1~BA~BF t~E1~BA~A1o")] = 90,
	[_vn("~C4~91~E1~BB~93ng ~C3~BD")] = 80,
	[_vn("ch~E1~BA~A5p nh~E1~BA~ADn")] = 80,
	[_vn("x~C3~A1c nh~E1~BA~ADn")] = 80,
	[_vn("ti~E1~BA~BFp t~E1~BB~A5c")] = 65,
}

local function isHeartOfSeaText(rawStr)
	local low = string.lower(stripRichTags(tostring(rawStr or "")))
	local norm = normalizeKey(low)
	return string.find(low, "heart of sea", 1, true) ~= nil or string.find(norm, "heartofsea", 1, true) ~= nil
end

local function findOpenRecipeCraftButton(pGui)
	for _, gui in ipairs(pGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled and not SEA2_IGNORED_GUI_NAMES[string.lower(gui.Name)] then
			for _, desc in ipairs(gui:GetDescendants()) do
				if desc:IsA("TextLabel") and isGuiObjTrulyVisible(desc) then
					local t = string.lower(stripRichTags(desc.Text))
					-- Only match when the Heart of Sea detail popup itself is open (unique description text), NOT the main craft grid!
					if string.find(t, "precious gemstone", 1, true) or string.find(t, "hidden secrets", 1, true) then
						local popup = desc.Parent
						while popup and popup.Parent and popup.Parent ~= gui and popup:IsA("GuiObject") do
							local sz = popup.AbsoluteSize
							if sz.X >= 180 and sz.Y >= 120 then
								break
							end
							popup = popup.Parent
						end
						if popup and popup:IsA("GuiObject") then
							local pPos = popup.AbsolutePosition
							local pSz = popup.AbsoluteSize
							local craftBtn, craftScore = nil, -1
							for _, child in ipairs(popup:GetDescendants()) do
								if (child:IsA("ImageButton") or child:IsA("TextButton")) and isGuiObjTrulyVisible(child) then
									local cName = string.lower(child.Name)
									local cTxt = getButtonDisplayText(child)
									local isClose = (cTxt == "x" or string.find(cName, "close", 1, true) or string.find(cName, "exit", 1, true) or string.find(cName, "cancel", 1, true) or string.find(cName, "back", 1, true))
									local isTopRight = (child.AbsolutePosition.Y < pPos.Y + pSz.Y * 0.28) and (child.AbsolutePosition.X > pPos.X + pSz.X * 0.75)
									local isHeartCard = isHeartOfSeaText(cTxt) or isHeartOfSeaText(cName)
									local inBottomRight = (child.AbsolutePosition.Y >= pPos.Y + pSz.Y * 0.60) and (child.AbsolutePosition.X >= pPos.X + pSz.X * 0.50)
									local hasCraftWord = string.find(cName, "craft", 1, true) or string.find(cName, "forge", 1, true) or string.find(cName, "hammer", 1, true) or string.find(cName, "build", 1, true) or string.find(cName, "buy", 1, true) or string.find(cName, "make", 1, true)
										or string.find(cTxt, "craft", 1, true) or string.find(cTxt, "forge", 1, true) or string.find(cTxt, "make", 1, true) or string.find(cTxt, "buy", 1, true)
									if not isClose and not isTopRight and not isHeartCard and (inBottomRight or hasCraftWord) then
										local sc = (hasCraftWord and 100 or 0) + (inBottomRight and 70 or 0)
										if sc > craftScore then
											craftScore = sc
											craftBtn = child
										end
									end
								end
							end
							if craftBtn then
								return craftBtn, true
							end
						end
					end
				end
			end
		end
	end
	return nil, false
end

local function hasSiblingHeartOfSeaLabel(btn)
	local parent = btn.Parent
	if not parent or not parent:IsA("GuiObject") then
		return false
	end
	local pSz = parent.AbsoluteSize
	if pSz.X > 320 or pSz.Y > 320 then
		return false
	end
	if isHeartOfSeaText(parent.Name) then
		return true
	end
	for _, sib in ipairs(parent:GetChildren()) do
		if sib ~= btn and sib:IsA("TextLabel") and isGuiObjTrulyVisible(sib) and isHeartOfSeaText(sib.Text) then
			return true
		end
	end
	return false
end

local function isCraftPanelMarkerText(rawStr)
	local low = string.lower(stripRichTags(tostring(rawStr or "")))
	return isHeartOfSeaText(low)
		or string.find(low, "diamond key", 1, true) ~= nil
		or string.find(low, "precious gemstone", 1, true) ~= nil
		or string.find(low, "hidden secrets", 1, true) ~= nil
end

function Sea3Controller.FindCraftGuiCloseButton(player)
	local pGui = player:FindFirstChild("PlayerGui")
	if not pGui then return nil, nil, nil end

	for _, gui in ipairs(pGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled then
			local gLow = string.lower(gui.Name)
			if not SEA2_IGNORED_GUI_NAMES[gLow] then
				local isMainGui = (gLow == "maingui")
				local craftAnchor = nil
				for _, desc in ipairs(gui:GetDescendants()) do
					if (desc:IsA("TextLabel") or desc:IsA("TextButton")) and isGuiObjTrulyVisible(desc) then
						if isCraftPanelMarkerText(desc.Text) then
							craftAnchor = desc
							break
						end
					end
				end
				if not craftAnchor and not isMainGui and (string.find(gLow, "jack", 1, true) or string.find(gLow, "craft", 1, true)) then
					craftAnchor = gui:FindFirstChildWhichIsA("GuiObject")
				end
				if craftAnchor then
					-- Walk up to the top-level craft container Frame inside ScreenGui
					local container = craftAnchor
					while container.Parent and container.Parent ~= gui and container.Parent:IsA("GuiObject") do
						local pNameLow = string.lower(container.Parent.Name)
						if isMainGui and (pNameLow == "maingui" or pNameLow == "hud") then
							break
						end
						container = container.Parent
					end
					local cPos = container:IsA("GuiObject") and container.AbsolutePosition or Vector2.zero
					local cSz = container:IsA("GuiObject") and container.AbsoluteSize or Vector2.new(400, 300)
					local bestX, bestXScore = nil, -1
					local searchRoot = isMainGui and container or gui
					for _, b in ipairs(searchRoot:GetDescendants()) do
						if (b:IsA("TextButton") or b:IsA("ImageButton")) and isGuiObjTrulyVisible(b) then
							local bName = string.lower(b.Name)
							local bTxt = getButtonDisplayText(b)
							local sc = -1
							if bTxt == "x" then
								sc = 120
							elseif string.find(bName, "close", 1, true) or string.find(bName, "exit", 1, true) then
								sc = 100
							elseif b.AbsoluteSize.X <= 64 and b.AbsoluteSize.Y <= 64
								and b.AbsolutePosition.X >= (cPos.X + cSz.X * 0.72)
								and b.AbsolutePosition.Y <= (cPos.Y + cSz.Y * 0.30)
							then
								sc = 80
							end
							if sc > bestXScore then
								bestXScore = sc
								bestX = b
							end
						end
					end
					return bestX, container, gui
				end
			end
		end
	end
	return nil, nil, nil
end

function Sea3Controller.CloseCraftGui(player, nav)
	local st = Sea3Controller.State
	pcall(function()
		_G.NPCTalk = false
	end)
	local closeBtn, container, screenGui = Sea3Controller.FindCraftGuiCloseButton(player)
	if not container and not screenGui then
		st.CraftCloseTries = 0
		return false
	end

	st.CraftCloseTries = (st.CraftCloseTries or 0) + 1

	-- 1. Fire DelGui RemoteEvent if the ScreenGui has one (clean server-side unlock)
	if screenGui then
		local delRem = screenGui:FindFirstChild("DelGui")
		if delRem and delRem:IsA("RemoteEvent") then
			pcall(delRem.FireServer, delRem)
		end
	end

	-- 2. Click the red X close button (Try replicatesignal on try 1, VIM click on try 2, Touch on try 3)
	if closeBtn then
		local mode = (st.CraftCloseTries == 1) and 1 or ((st.CraftCloseTries == 2) and 2 or 3)
		Sea2Controller.ClickGuiButton(closeBtn, mode, nav)
	end

	-- 3. Hard fallback after 3 tries: directly hide the craft panel/GUI so The Squid can never be blocked!
	if st.CraftCloseTries >= 3 then
		if screenGui and string.lower(screenGui.Name) ~= "maingui" then
			pcall(function() screenGui.Enabled = false end)
		elseif container and container:IsA("GuiObject") then
			pcall(function() container.Visible = false end)
		end
		st.CraftCloseTries = 0
	end
	return true
end

function Sea3Controller.FindBestActionButton(player, allowCraft)
	local pGui = player:FindFirstChild("PlayerGui")
	if not pGui then return nil, false end

	-- Priority 1 (Step 2 only): if the Heart of Sea Recipes popup is open, click its Hammer/Craft button
	if allowCraft then
		local recipeBtn, recipeOpen = findOpenRecipeCraftButton(pGui)
		if recipeOpen and recipeBtn then
			return recipeBtn, true
		end
	end

	local bestBtn, bestScore = nil, -1
	local hasAnyNpcGui = false

	for _, gui in ipairs(pGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled then
			local gLow = string.lower(gui.Name)
			if not SEA2_IGNORED_GUI_NAMES[gLow] then
				local isMainGui = (gLow == "maingui")
				for _, desc in ipairs(gui:GetDescendants()) do
					if (desc:IsA("TextButton") or desc:IsA("ImageButton")) and isGuiObjTrulyVisible(desc) then
						-- Skip MainGui's hidden/template Dialogue ("Peodude")
						local skipDesc = false
						if isMainGui then
							local p = desc.Parent
							while p and p ~= gui do
								if string.lower(p.Name) == "dialogue" then
									skipDesc = true
									break
								end
								p = p.Parent
							end
						end
						if not skipDesc then
							local txt = getButtonDisplayText(desc)
							local nameLow = string.lower(desc.Name)
							local isNeg = false
							for _, nw in ipairs(SEA2_NEG_BUTTON_WORDS) do
								if txt == nw or nameLow == nw or string.find(nameLow, "close", 1, true) or string.find(nameLow, "cancel", 1, true) or string.find(nameLow, "decline", 1, true) then
									isNeg = true
									break
								end
							end
							if not isNeg then
								local isHeartOrCraft = isHeartOfSeaText(txt) or isHeartOfSeaText(nameLow) or hasSiblingHeartOfSeaLabel(desc)
									or string.find(txt, "craft", 1, true) ~= nil or string.find(nameLow, "craft", 1, true) ~= nil
								local score = -1
								if isHeartOrCraft then
									if allowCraft then
										score = (isHeartOfSeaText(txt) or isHeartOfSeaText(nameLow) or hasSiblingHeartOfSeaLabel(desc)) and 110 or 88
									end
								else
									score = SEA3_EXACT_ACTION_WORDS[txt] or SEA3_EXACT_ACTION_WORDS[nameLow] or -1
									if score < 0 and (string.find(txt, "accept", 1, true) or string.find(nameLow, "accept", 1, true)) then
										score = 78
									end
								end
								if score > 0 then
									hasAnyNpcGui = true
									if not isMainGui then
										score = score + 10
									end
									if score > bestScore then
										bestScore = score
										bestBtn = desc
									end
								end
							end
						end
					end
				end
			end
		end
	end

	-- Fallback (Step 2 only): if "Heart of Sea" is a TextLabel inside a card Frame whose clickable button is nested deeper
	if allowCraft and not bestBtn then
		for _, gui in ipairs(pGui:GetChildren()) do
			if gui:IsA("ScreenGui") and gui.Enabled and not SEA2_IGNORED_GUI_NAMES[string.lower(gui.Name)] then
				for _, desc in ipairs(gui:GetDescendants()) do
					if desc:IsA("TextLabel") and isGuiObjTrulyVisible(desc) and isHeartOfSeaText(desc.Text) then
						local card = desc.Parent
						if card and card:IsA("GuiObject") and card.AbsoluteSize.X <= 320 and card.AbsoluteSize.Y <= 320 then
							for _, sub in ipairs(card:GetDescendants()) do
								if (sub:IsA("TextButton") or sub:IsA("ImageButton")) and isGuiObjTrulyVisible(sub) then
									return sub, true
								end
							end
						end
					end
				end
			end
		end
	end

	return bestBtn, hasAnyNpcGui
end

function Sea3Controller.TryClickSea3Dialogue(player, nav, allowCraft)
	local btn, hasOpen = Sea3Controller.FindBestActionButton(player, allowCraft)
	if btn then
		Sea2Controller.ClickGuiButton(btn, "Sea3", nav)
		return true, true
	end
	return false, hasOpen
end

function Sea3Controller.Step(nav, dt, character, root)
	local st = Sea3Controller.State
	local player = nav.LocalPlayer
	local now = os.clock()

	if not Sea3Controller.IsActive(player) then
		return
	end

	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		st.Status = "CHO HOI SINH..."
		return
	end

	Sea3Controller.CheckProgress(player, character, false)

	local function flyTo(goalCf, label)
		if not goalCf then return false end
		local dist = (goalCf.Position - root.Position).Magnitude
		nav.State.Distance = dist
		if dist > 35 then
			st.IsFlying = true
			nav:SetHoverStabilizer(root, true)
			if (now - (st.LastPrepareAt or 0)) >= 0.35 then
				st.LastPrepareAt = now
				TeleportManager.InstantToCFrame(root, goalCf, label or "Sea3")
			else
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				root.CFrame = goalCf
			end
			return false
		end
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		if dist > 12 then
			st.IsFlying = false
			root.CFrame = goalCf
			return false
		end
		st.IsFlying = false
		return true
	end

	-- STEP 4B: If Kraken Tentacle is live right now -> Skip bugged/floating tentacles + Auto-switch on 2.5s HP stall!
	local krakens = Sea3Controller.FindKrakenMobs(nav, root, character, false)
	st.KrakenCount = #krakens
	if #krakens > 0 then
		st.SawKrakenLive = true
		st.KrakenLostSince = 0

		local hasHealthyTentacle = (not krakens[1].IsSkipped) and (not krakens[1].IsFloating)

		-- Sticky lock ONLY while current target is healthy (not skipped, not floating in the sky)
		local chosen = nil
		if st.CurrentTarget and nav:IsValidNpc(st.CurrentTarget) then
			for _, entry in ipairs(krakens) do
				if entry.Model == st.CurrentTarget then
					if (not entry.IsSkipped) and (not entry.IsFloating or not hasHealthyTentacle) then
						chosen = entry
					end
					break
				end
			end
		end
		if not chosen then
			chosen = krakens[1]
		end

		-- Track HP drop on the active tentacle so bugged/invulnerable tentacles NEVER waste time!
		if st.KrakenTrackModel ~= chosen.Model then
			st.KrakenTrackModel = chosen.Model
			st.KrakenTrackHp = chosen.Health
			st.KrakenLastDropAt = now
		elseif chosen.Health < (st.KrakenTrackHp - 1) then
			st.KrakenTrackHp = chosen.Health
			st.KrakenLastDropAt = now
		end

		st.CurrentTarget = chosen.Model
		st.CurrentTargetName = chosen.Model.Name
		st.IsFlying = true
		nav:SetHoverStabilizer(root, true)

		local tRoot = chosen.Root
		local aimPos = tRoot.Position
		local waterY = BossController.GetWaterSurfaceY(aimPos, character)
		-- If this tentacle's root is floating high in the sky, try aiming at its lowest valid body part above water
		if aimPos.Y > (waterY + 50) then
			local bestPartPos = aimPos
			for _, sub in ipairs(chosen.Model:GetDescendants()) do
				if sub:IsA("BasePart") and sub ~= tRoot and sub.Position.Magnitude > 5 then
					if sub.Position.Y >= (waterY - 10) and sub.Position.Y < bestPartPos.Y then
						bestPartPos = sub.Position
					end
				end
			end
			aimPos = bestPartPos
		end

		st.LastKrakenPos = aimPos
		local hpRatio = (chosen.MaxHealth and chosen.MaxHealth > 0 and chosen.MaxHealth < 1e9)
			and (chosen.Health / chosen.MaxHealth)
			or 1

		local baseHover = (hpRatio <= 0.30)
			and (Sea3Controller.Config.LowHpHoverHeight or 18)
			or (Sea3Controller.Config.HoverHeight or 24)
		local desiredY = aimPos.Y + baseHover

		local minClear = (hpRatio <= 0.30) and 18 or (Sea3Controller.Config.MinWaterClearance or 20)
		local minSeaSafeY = waterY + minClear
		if desiredY < minSeaSafeY then
			desiredY = minSeaSafeY
		end

		HitboxExpander.Apply(krakens, true, Sea3Controller.Config.HitboxSize or 36)

		local hoverPos = Vector3.new(aimPos.X, desiredY, aimPos.Z)
		local expectedHoverDist = (hoverPos - aimPos).Magnitude
		local attackReach = math.max(nav.Config.AttackRange, expectedHoverDist + 38)

		local isCastingSkill = ActionDispatcher.State.SkillBusy
			or (now < ActionDispatcher.State.AimLockUntil)
			or (now < ActionDispatcher.State.LockTargetUntil)

		local goal
		if isCastingSkill and (aimPos - hoverPos).Magnitude > 0.05 then
			goal = safeHoverLookAt(hoverPos, aimPos)
		else
			goal = CFrame.new(hoverPos) * CFrame.Angles(math.rad(-90), 0, 0)
		end

		local distToGoal = (goal.Position - root.Position).Magnitude
		if distToGoal > 25 or root.Position.Y < (desiredY - 8) then
			if distToGoal > 30 and (now - (st.LastPrepareAt or 0)) >= 0.35 then
				st.LastPrepareAt = now
				TeleportManager.InstantToCFrame(root, goal, chosen.Model.Name)
			else
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				root.CFrame = goal
			end
		else
			local alpha = 1 - (1 - math.clamp(nav.Config.SmoothAlpha, 0.01, 1)) ^ (dt * 60)
			root.CFrame = root.CFrame:Lerp(goal, math.clamp(alpha, 0, 1))
		end

		local dist = (aimPos - root.Position).Magnitude
		nav.State.Distance = dist

		-- 2.5s HP-stall guard: if attacking this tentacle deals 0 damage for 2.5s, skip it for 15s and instantly teleport to another tentacle!
		if dist <= attackReach and (now - st.KrakenLastDropAt) >= 2.5 then
			local broadList = (#krakens > 1) and krakens or Sea3Controller.FindKrakenMobs(nav, root, character, true)
			local alt = nil
			for _, entry in ipairs(broadList) do
				if entry.Model ~= chosen.Model and not entry.IsSkipped then
					alt = entry
					break
				end
			end
			if alt then
				st.KrakenSkipUntil[chosen.Model] = now + 15
				st.CurrentTarget = alt.Model
				st.KrakenTrackModel = alt.Model
				st.KrakenTrackHp = alt.Health
				st.KrakenLastDropAt = now
				local altPos = alt.Root.Position
				local altWY = BossController.GetWaterSurfaceY(altPos, character)
				local altGoal = CFrame.new(altPos.X, math.max(altPos.Y + 24, altWY + 22), altPos.Z) * CFrame.Angles(math.rad(-90), 0, 0)
				TeleportManager.InstantToCFrame(root, altGoal, alt.Model.Name)
				st.Status = "B4: BO XUC TU LOI -> DOI MUC TIEU!"
				return
			else
				-- Only 1 tentacle left: reset stall timer so we keep attacking without freezing
				st.KrakenLastDropAt = now
			end
		end

		st.Status = string.format("B4: DANH KRAKEN (%d | HP:%d%% | Y:%.0f)", #krakens, math.floor(math.clamp(hpRatio * 100, 0, 100) + 0.5), desiredY)
		if dist <= attackReach then
			ActionDispatcher.StepAction(player, character, aimPos, true, nav.Config.CycleAbilities, true, root.Position, tRoot)
		end
		return
	end

	local function interactAndProcess(npcObj, npcHint, allowCraft)
		local _, hasOpenGui = Sea3Controller.FindBestActionButton(player, allowCraft)
		if (now - st.LastDialogueAt) >= 0.45 then
			st.LastDialogueAt = now
			local clicked, stillOpen = Sea3Controller.TryClickSea3Dialogue(player, nav, allowCraft)
			if clicked or stillOpen then
				hasOpenGui = true
				st.LastInteractAt = now
				Sea3Controller.CheckProgress(player, character, true)
				return
			end
		end
		if hasOpenGui then
			return
		end
		if (now - st.LastInteractAt) >= 1.8 then
			st.LastInteractAt = now
			if npcObj then
				Sea2Controller.InteractNpc(player, root, npcObj)
				local pp = npcObj:FindFirstChildWhichIsA("ProximityPrompt", true)
				if pp and pp.Enabled and type(fireproximityprompt) == "function" then
					pcall(fireproximityprompt, pp)
				end
				local cd = npcObj:FindFirstChildWhichIsA("ClickDetector", true)
				if cd and type(fireclickdetector) == "function" then
					pcall(fireclickdetector, cd)
				end
			end
			Sea3Controller.CheckProgress(player, character, true)
		end
	end

	-- Anti-bounce post-Kraken verification: never bolt back to The Squid on a 1-frame flicker!
	if st.SawKrakenLive and #krakens == 0 then
		Sea3Controller.CheckProgress(player, character, true)
		if st.UnlockedSea3 then
			st.SawKrakenLive = false
			st.KrakenKilled = true
			st.KrakenLostSince = 0
			st.Status = "B5: CO KRAKEN CACHE -> VE THE SQUID"
		else
			if st.KrakenLostSince == 0 then
				st.KrakenLostSince = now
			end
			local waitSec = now - st.KrakenLostSince
			local anchorPos = st.LastKrakenPos or SEA2_SUMMON_TENTACLE_FALLBACK_CF.Position
			local wY = BossController.GetWaterSurfaceY(anchorPos, character)
			local safeHoverCf = CFrame.new(anchorPos.X, math.max(anchorPos.Y + 28, wY + 26), anchorPos.Z) * CFrame.Angles(math.rad(-90), 0, 0)
			if waitSec < 8.0 then
				st.IsFlying = true
				nav:SetHoverStabilizer(root, true)
				flyTo(safeHoverCf, "WaitKraken")
				st.Status = string.format("B4: CHO XUC TU / CACHE (%.1fs)", 8.0 - waitSec)
				return
			end
			st.SawKrakenLive = false
			st.KrakenLostSince = 0
			if not st.HasHeartOfSea then
				st.KrakenKilled = true
				st.UnlockedSea3 = true
				st.Status = "B5: XONG KRAKEN -> VE THE SQUID"
			end
		end
	end

	-- STEP 5: Unlocked Sea 3 -> Talk to The Squid & enter Whirlpool
	if st.UnlockedSea3 then
		local squidObj, squidCf = Sea2Controller.FindNpc("TheSquid", { "thesquid", "squid" }, SEA2_THE_SQUID_FALLBACK_CF)
		local wp = Sea3Controller.FindWhirlpool(squidCf and squidCf.Position or root.Position)
		if wp and wp.Parent then
			st.CurrentTargetName = "Whirlpool (Sea 3)"
			st.Status = "B5: VAO LOC XOAY -> SEA 3"
			local arrived = flyTo(CFrame.new(wp.Position + Vector3.new(0, 4, 0)), "Whirlpool")
			if arrived and (now - st.LastInteractAt) >= 1.2 then
				st.LastInteractAt = now
				local pp = wp:FindFirstChildWhichIsA("ProximityPrompt", true)
				if pp and type(fireproximityprompt) == "function" then
					pcall(fireproximityprompt, pp)
				end
				if type(firetouchinterest) == "function" then
					pcall(firetouchinterest, root, wp, 0)
					task.delay(0.15, function()
						pcall(firetouchinterest, root, wp, 1)
					end)
				end
			end
			return
		end
		if squidCf then
			st.CurrentTargetName = "The Squid (Viridians)"
			st.Status = "B5: NOI CHUYEN THE SQUID -> SEA 3"
			local arrived = flyTo(CFrame.new(squidCf.Position + Vector3.new(0, 3, -5)), "The Squid")
			if arrived then
				nav:SetHoverStabilizer(root, false)
				interactAndProcess(squidObj, "The Squid")
			end
			return
		end
	end

	-- STEP 4A: Quest Active -> Go to Mystery Altar & summon Kraken Tentacle
	if st.QuestActive then
		local _, squidCf = Sea2Controller.FindNpc("TheSquid", { "thesquid", "squid" }, SEA2_THE_SQUID_FALLBACK_CF)
		local altarCf, altarObj = Sea3Controller.FindAltarCFrame(squidCf)
		if altarCf then
			st.CurrentTargetName = "Mystery Altar (Kraken)"
			st.Status = "B4: TRIEU HOI KRAKEN TAI MYSTERY ALTAR"
			local arrived = flyTo(CFrame.new(altarCf.Position + Vector3.new(0, 3, -5)), "Mystery Altar")
			if arrived then
				nav:SetHoverStabilizer(root, false)
				local bp = player:FindFirstChild("Backpack")
				if bp then
					for _, tool in ipairs(bp:GetChildren()) do
						if tool:IsA("Tool") and string.find(normalizeKey(tool.Name), "heartofsea", 1, true) then
							pcall(function() hum:EquipTool(tool) end)
							break
						end
					end
				end
				local pGuiA = player:FindFirstChild("PlayerGui")
				if pGuiA then
					for _, g in ipairs(pGuiA:GetChildren()) do
						if g:IsA("ScreenGui") and g.Enabled and not SEA2_IGNORED_GUI_NAMES[string.lower(g.Name)] and string.lower(g.Name) ~= "maingui" then
							local okBody, bodyTxt = pcall(extractDialogueBodyText, g)
							if okBody and type(bodyTxt) == "string" and string.find(bodyTxt, "already strong", 1, true) then
								st.KrakenKilled = true
								st.UnlockedSea3 = true
								st.Status = "B5: DA MO SEA 3 -> VE THE SQUID"
								return
							end
						end
					end
				end
				interactAndProcess(altarObj, "Summon Tentacle")
			end
			return
		end
		st.CurrentTargetName = "Mystery Altar"
		st.Status = "B4: DANG TIM MYSTERY ALTAR..."
		return
	end

	-- STEP 3: Have Heart of Sea -> First close Jack Stones Craft GUI (red X), then go to The Squid
	if st.HasHeartOfSea then
		local xBtn, craftFrame, craftGui = Sea3Controller.FindCraftGuiCloseButton(player)
		if xBtn or craftFrame or craftGui then
			st.CurrentTargetName = "Dong bang che tao"
			st.Status = "B2->B3: BAM DAU X TAT BANG CHE TAO..."
			if (now - st.LastDialogueAt) >= 0.40 then
				st.LastDialogueAt = now
				Sea3Controller.CloseCraftGui(player, nav)
			end
			return
		end
		local squidObj, squidCf = Sea2Controller.FindNpc("TheSquid", { "thesquid", "squid" }, SEA2_THE_SQUID_FALLBACK_CF)
		if squidCf then
			st.CurrentTargetName = "The Squid (Japan)"
			st.Status = "B3: GAP THE SQUID NHAN NV"
			local arrived = flyTo(CFrame.new(squidCf.Position + Vector3.new(0, 3, -5)), "The Squid")
			if arrived then
				nav:SetHoverStabilizer(root, false)
				-- 1. If we already clicked Accept on The Squid >= 1.2s ago, advance straight to Altar Island
				if st.SquidAcceptedAt > 0 and (now - st.SquidAcceptedAt) >= 1.2 then
					st.SquidQuestAccepted = true
					st.QuestActive = true
					st.Status = "B4: DA NHAN NV -> RA BE THO"
					return
				end
				-- 2. Read FULL assembled dialogue text (handles split Group/Char TextLabels like "Good Luck...")
				local pGui = player:FindFirstChild("PlayerGui")
				if pGui then
					for _, g in ipairs(pGui:GetChildren()) do
						if g:IsA("ScreenGui") and g.Enabled and not SEA2_IGNORED_GUI_NAMES[string.lower(g.Name)] and string.lower(g.Name) ~= "maingui" then
							local okBody, bodyTxt = pcall(extractDialogueBodyText, g)
							if okBody and type(bodyTxt) == "string" and string.find(bodyTxt, "good luck", 1, true) then
								st.SquidQuestAccepted = true
								st.QuestActive = true
								st.Status = "B4: DA NHAN NV -> RA BE THO"
								return
							end
						end
					end
				end
				-- 3. Click Accept if dialogue is open and record SquidAcceptedAt
				local btn, hasOpen = Sea3Controller.FindBestActionButton(player, false)
				if btn and (now - st.LastDialogueAt) >= 0.45 then
					st.LastDialogueAt = now
					st.LastInteractAt = now
					Sea2Controller.ClickGuiButton(btn, "Sea3", nav)
					st.SquidAcceptedAt = now
					return
				end
				if hasOpen then
					return
				end
				-- 4. Open The Squid dialogue; after 3 attempts with no Accept button (quest already accepted), move to Altar
				if (now - st.LastInteractAt) >= 1.8 then
					st.LastInteractAt = now
					st.SquidInteractCount = (st.SquidInteractCount or 0) + 1
					if st.SquidInteractCount >= 3 then
						st.SquidQuestAccepted = true
						st.QuestActive = true
						st.Status = "B4: CHUYEN RA BE THO"
						return
					end
					if squidObj then
						Sea2Controller.InteractNpc(player, root, squidObj)
					end
				end
			end
			return
		end
		st.Status = "B3: TIM DAO JAPAN / THE SQUID..."
		return
	end

	-- STEP 2: All 6 Materials Ready -> Go to Fiore Mansion & craft Heart of Sea at Jack Stones
	if st.AllMaterialsReady then
		local jackObj, jackCf = Sea2Controller.FindNpc("JackStones", { "jackstones", "jackstone" }, SEA2_JACK_STONES_FALLBACK_CF)
		if jackCf then
			st.CurrentTargetName = "Jack Stones (Fiore)"
			st.Status = "B2: CHE TAO HEART OF SEA"
			local arrived = flyTo(CFrame.new(jackCf.Position + Vector3.new(0, 3, -5)), "Jack Stones")
			if arrived then
				nav:SetHoverStabilizer(root, false)
				interactAndProcess(jackObj, "Jack Stones", true)
			end
			return
		end
		st.Status = "B2: TIM FIORE / JACK STONES..."
		return
	end

	-- STEP 1: Missing one or more of the 6 materials -> Display exact missing list
	st.IsFlying = false
	st.CurrentTargetName = "Thieu Nguyen Lieu"
	st.Status = "B1: THIEU NL -> " .. st.MissingSummary
	nav:RestoreCollisions()
end

-- ============================================================================
-- MODULE 7.8: SettingsManager (v5.40 - Persistent Auto-Save & Auto-Load Config)
-- ============================================================================
local SETTINGS_FILE = "ZxT_HubSettings_v1.json"

local SettingsManager = {
	Loading = false,
	PendingFastMode = false,
}

local NON_PERSIST_TOGGLES = {
	AutoRaid = true,
	AutoBoss = true,
	AutoQuestFarm = true,
	AutoSea2 = true,
	AutoSea3 = true,
	Enabled = true,
}

local function roundDec(val, decimals)
	local f = 10 ^ decimals
	return math.floor(val * f + 0.5) / f
end

function SettingsManager.Save(nav)
	if SettingsManager.Loading or not nav then
		return false
	end
	if type(writefile) ~= "function" then
		return false
	end

	local bossSel = {}
	for _, def in ipairs(BOSS_TARGETS) do
		bossSel[def.Name] = BossController.Config.Selected[def.Name] == true
	end

	local payload = {
		Version = 605,
		RaidDifficulty = RaidController.Config.Difficulty,
		RaidSafeMode = RaidController.Config.SafeLeechMode == true,
		RaidSafeHeight = RaidController.Config.SafeHeight,
		RaidHopInterval = RaidController.Config.HopInterval,
		RaidArenaMinY = RaidController.Config.ArenaMinY,
		BossSelected = bossSel,
		BossAutoHop = BossController.Config.AutoServerHop == true,
		BossTpGateAfterDepthKing = BossController.Config.TpGateAfterDepthKing == true,
		BossSavedGatePos = BossController.Config.SavedGatePos,
		BossHoverHeight = BossController.Config.HoverHeight,
		BossHuntHighHP = BossController.Config.HuntHighHP == true,
		BossHoldSoonMin = BossController.Config.HoldSoonMinutes,
		CycleAbilities = nav.Config.CycleAbilities == true,
		WeaponMode = ActionDispatcher.Config.WeaponMode,
		FastCooldown = ActionDispatcher.Config.FastCooldown,
		MobHopInterval = nav.Config.HopInterval,
		AutoAuraA = nav.Config.AutoAuraA == true,
		AutoAuraB = nav.Config.AutoAuraB == true,
		AutoAllocate = nav.Config.AutoAllocate == true,
		SelectedStat = nav.Config.SelectedStat,
		FastMode = FastModeController.Enabled == true,
	}

	local ok = pcall(function()
		writefile(SETTINGS_FILE, HttpService:JSONEncode(payload))
	end)
	return ok
end

function SettingsManager.Load(nav)
	if not nav or type(isfile) ~= "function" or type(readfile) ~= "function" then
		return false
	end

	local ok, raw = pcall(function()
		if isfile(SETTINGS_FILE) then
			return readfile(SETTINGS_FILE)
		end
		return nil
	end)
	if not ok or type(raw) ~= "string" or #raw < 2 then
		return false
	end

	local dok, data = pcall(HttpService.JSONDecode, HttpService, raw)
	if not dok or type(data) ~= "table" then
		return false
	end

	SettingsManager.Loading = true
	pcall(function()
		if type(data.RaidDifficulty) == "string" and table.find(RAID_DIFFICULTIES, data.RaidDifficulty) then
			RaidController.Config.Difficulty = data.RaidDifficulty
		end
		if type(data.RaidSafeMode) == "boolean" then
			RaidController.Config.SafeLeechMode = data.RaidSafeMode
		end
		if type(data.RaidSafeHeight) == "number" then
			RaidController.Config.SafeHeight = roundDec(math.clamp(data.RaidSafeHeight, 40, 200), 0)
		end
		if type(data.RaidHopInterval) == "number" then
			RaidController.Config.HopInterval = roundDec(math.clamp(data.RaidHopInterval, 0.05, 1.5), 2)
		end
		if type(data.RaidArenaMinY) == "number" then
			RaidController.Config.ArenaMinY = roundDec(math.clamp(data.RaidArenaMinY, 500, 10000), 0)
		end

		if type(data.BossSelected) == "table" then
			for _, def in ipairs(BOSS_TARGETS) do
				if type(data.BossSelected[def.Name]) == "boolean" then
					BossController.Config.Selected[def.Name] = data.BossSelected[def.Name]
				end
			end
		end
		if type(data.BossAutoHop) == "boolean" then
			BossController.Config.AutoServerHop = data.BossAutoHop
		end
		if type(data.BossTpGateAfterDepthKing) == "boolean" then
			BossController.Config.TpGateAfterDepthKing = data.BossTpGateAfterDepthKing
		end
		if type(data.BossSavedGatePos) == "table" and type(data.BossSavedGatePos.X) == "number" and type(data.BossSavedGatePos.Y) == "number" and type(data.BossSavedGatePos.Z) == "number" then
			BossController.Config.SavedGatePos = { X = data.BossSavedGatePos.X, Y = data.BossSavedGatePos.Y, Z = data.BossSavedGatePos.Z }
		end
		if type(data.BossHoverHeight) == "number" then
			BossController.Config.HoverHeight = roundDec(math.clamp(data.BossHoverHeight, 20, 140), 0)
		end
		if type(data.BossHuntHighHP) == "boolean" then
			BossController.Config.HuntHighHP = data.BossHuntHighHP
		end
		if type(data.BossHoldSoonMin) == "number" then
			BossController.Config.HoldSoonMinutes = roundDec(math.clamp(data.BossHoldSoonMin, 0, 20), 0)
		end

		if type(data.CycleAbilities) == "boolean" then
			nav.Config.CycleAbilities = data.CycleAbilities
		end
		if type(data.WeaponMode) == "string" and table.find(nav.WeaponModes, data.WeaponMode) then
			ActionDispatcher.Config.WeaponMode = data.WeaponMode
			ActionDispatcher.InvalidateCache()
		end
		if type(data.FastCooldown) == "number" then
			ActionDispatcher.Config.FastCooldown = roundDec(math.clamp(data.FastCooldown, 0.05, 0.25), 2)
		end
		if type(data.MobHopInterval) == "number" then
			nav.Config.HopInterval = roundDec(math.clamp(data.MobHopInterval, 0.05, 2.0), 2)
		end

		if type(data.AutoAuraA) == "boolean" then
			nav.Config.AutoAuraA = data.AutoAuraA
		end
		if type(data.AutoAuraB) == "boolean" then
			nav.Config.AutoAuraB = data.AutoAuraB
		end
		if type(data.AutoAllocate) == "boolean" then
			nav.Config.AutoAllocate = data.AutoAllocate
		end
		if type(data.SelectedStat) == "string" and table.find(nav.StatOptions, data.SelectedStat) then
			nav.Config.SelectedStat = data.SelectedStat
		end
		SettingsManager.PendingFastMode = (data.FastMode == true)
	end)
	SettingsManager.Loading = false
	return true
end

-- ============================================================================
-- MODULE 8: NavController
-- ============================================================================
local MINI_ICON_ASSET = "" --  trng  dng nh GitHub; in rbxassetid://... nu dng nh Roblox
local MINI_ICON_URL = "https://raw.githubusercontent.com/anhmeke29-glitch/ZxT-Pro/main/ZxT_MiniIcon.jpg"
local MINI_ICON_FALLBACK_URL = "https://raw.githubusercontent.com/anhmeke29-glitch/Script-ZxT/main/ZxT_MiniIcon.jpg"
local MINI_ICON_FILE = "ZxT_MiniIcon_v2.jpg"
local LED_SPEED = 140 -- Tc  xoay c nh (/giy)
local LED_STEP = 0.03 -- Nhp cp nht c nh (~33 FPS) cho nh my

local NavController = {
	Config = {
		Enabled = false,
		AutoQuestFarm = false,
		HopInterval = 0.45,
		CycleAbilities = true,
		HitboxSize = 26,
		AutoAuraA = false,
		AutoAuraB = false,
		AutoAllocate = false,
		SelectedStat = "Melee",
		HeightOffset = 8.5,
		SafeHoverOffset = 22,
		HopRadius = 180,
		MaxSearchRadius = 2500,
		SmoothAlpha = 0.45,
		AttackRange = 32,
		WorkspaceFolderName = "Monster.Mon",
		WorkspaceFolder = nil,
		StatusInterval = 0.35,
	},
	State = {
		Connections = {},
		Gui = nil,
		Panel = nil,
		Content = nil,
		StatusLabel = nil,
		Target = nil,
		HitCurrentTarget = false,
		HopIndex = 1,
		HopTimer = 0,
		CandidateCount = 0,
		Distance = 0,
		StatusTimer = 0,
		LastMobPos = nil,
		LastMobName = "",
		LastFarmCFrame = nil,
		CombatAnchorCf = nil,
		CombatAnchorUntil = 0,
		LastInstantPrepareAt = 0,
		SpawnPointCache = {},
		LastFarmLabel = "Last Spot",
		CollisionCache = setmetatable({}, { __mode = "k" }),
		CharacterParts = {},
		CharPartConns = {},
		CachedMobs = {},
		CachedMobQuery = "",
		LastMobScan = -10,
		NoMobSince = 0,
		TravelMobKey = "",
		LastNpcSeekAt = -10,
		WaitSpotIsNpc = false,
		LastWaitRefineAt = -10,
		DiscoveredMobContainers = {},
		LastBroadMobScanAt = -10,
		LastReseekAt = -10,
		Stopped = false,
		RefreshFns = {},
		LedGradients = {},
		LedAngle = 0,
		LedTimer = 0,
		LastAntiAfkPulse = 0,
	},
	StatOptions = { "Melee", "Defense", "Sword", "Fruit" },
	WeaponModes = { "Auto", "Melee", "Sword", "Fruit" },
	WeaponModeLabels = {
		Auto = _vn("T~E1~BB~B1 nh~E1~BA~ADn (~C4~90ang c~E1~BA~A7m / ~C4~90~E1~BB~95i kho)"),
		Melee = _vn("T~E1~BB~B1 c~E1~BA~A7m: V~C3~B5 (Melee)"),
		Sword = _vn("T~E1~BB~B1 c~E1~BA~A7m: Ki~E1~BA~BFm (Sword)"),
		Fruit = _vn("T~E1~BB~B1 c~E1~BA~A7m: Tr~C3~A1i (Fruit)"),
	},
	UI = {},
}

NavController.LocalPlayer = Players.LocalPlayer

function NavController:Connect(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(self.State.Connections, connection)
	return connection
end

function NavController:ResolveFolder(path)
	local current = workspace
	for segment in string.gmatch(path, "[^%.]+") do
		if segment ~= "workspace" and segment ~= "Workspace" then
			current = current and current:FindFirstChild(segment)
		end
		if not current then
			return nil
		end
	end
	return current
end

function NavController:GetDefaultFolder()
	local mon = self:ResolveFolder("Monster.Mon")
	if mon then
		self.Config.WorkspaceFolderName = "Monster.Mon"
		return mon
	end
	local monster = self:ResolveFolder("Monster")
	if monster then
		self.Config.WorkspaceFolderName = "Monster"
		return monster
	end
	return self:ResolveFolder(self.Config.WorkspaceFolderName)
end

function NavController:GetCharacterRoot()
	local character = self.LocalPlayer.Character
	if not character then
		return nil, nil
	end
	return character, character:FindFirstChild("HumanoidRootPart")
end

local MOB_SCAN_IGNORED = {
	allnpc = true,
	playercharacters = true,
	effects = true,
	terrain = true,
	camera = true,
	lighting = true,
	debris = true,
	map = true,
	weather = true,
	projectiles = true,
}

function NavController:GetMobRoot(model)
	if not model or not model.Parent or not model:IsA("Model") then
		return nil
	end
	local hrp = model:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	local pp = model.PrimaryPart
	if pp and pp:IsA("BasePart") then
		return pp
	end
	for _, partName in ipairs({ "UpperTorso", "Torso", "Head", "RootPart", "Root", "Hitbox" }) do
		local p = model:FindFirstChild(partName)
		if p and p:IsA("BasePart") then
			return p
		end
	end
	local deepHrp = model:FindFirstChild("HumanoidRootPart", true)
	if deepHrp and deepHrp:IsA("BasePart") then
		return deepHrp
	end
	return model:FindFirstChildWhichIsA("BasePart") or model:FindFirstChildWhichIsA("BasePart", true)
end

function NavController:IsValidNpc(model)
	if not model or not model.Parent or not model:IsA("Model") or model == self.LocalPlayer.Character then
		return false
	end
	if Players:GetPlayerFromCharacter(model) then
		return false
	end
	local allNpc = workspace:FindFirstChild("AllNPC")
	if allNpc and model:IsDescendantOf(allNpc) then
		return false
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildWhichIsA("Humanoid", true)
	if not humanoid then
		return false
	end
	if string.find(string.lower(humanoid.Name), "fake", 1, true) then
		return false
	end
	if humanoid.Health <= 0 or humanoid.MaxHealth <= 0 or humanoid.MaxHealth >= 1e12 or humanoid.Health ~= humanoid.Health then
		return false
	end
	if model:FindFirstChildWhichIsA("ProximityPrompt", true) or model:FindFirstChildWhichIsA("ClickDetector", true) then
		return false
	end
	local root = self:GetMobRoot(model)
	if not root or not root:IsA("BasePart") then
		return false
	end
	local p = root.Position
	if p.X ~= p.X or p.Y ~= p.Y or p.Z ~= p.Z then
		return false
	end
	if math.abs(p.X) > 35000 or math.abs(p.Z) > 35000 or p.Y < -250 or p.Y > 15000 then
		return false
	end
	return true
end

local function stripLevelTag(name)
	local step1 = string.gsub(tostring(name or ""), "%s*%[.-%]", "")
	local step2 = string.gsub(step1, "^%s*(.-)%s*$", "%1")
	return step2
end

local function extractLevelTag(name)
	local num = string.match(tostring(name or ""), "%[%D*(%d+)%D*%]")
	if num then
		return tonumber(num)
	end
	local lv2 = string.match(tostring(name or ""), "[Ll][Vv]%.?%s*(%d+)")
	return lv2 and tonumber(lv2) or nil
end

local function stripLeadingThe(cleanLow)
	local res = string.gsub(tostring(cleanLow or ""), "^the%s+", "")
	return res
end

local function getMobBillboardInfo(model)
	local bestClean, bestLvl = "", nil
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BillboardGui") then
			for _, lbl in ipairs(desc:GetDescendants()) do
				if lbl:IsA("TextLabel") then
					local raw = stripRichTags(lbl.Text)
					if raw ~= "" and #raw <= 80 then
						local lv = extractLevelTag(raw)
						if lv and not bestLvl then
							bestLvl = lv
						end
						local cl = string.lower(stripLevelTag(raw))
						if cl ~= "" and not string.match(cl, "^%d") and bestClean == "" then
							bestClean = cl
						end
						if bestLvl and bestClean ~= "" then
							return bestClean, bestLvl
						end
					end
				end
			end
		end
	end
	return bestClean, bestLvl
end

function NavController:CollectMonsterModels(includeBroadWorkspace)
	local models = {}
	local seen = {}
	local function addContainer(container, depth)
		if not container or not container.Parent or depth > 5 then
			return
		end
		for _, obj in ipairs(container:GetChildren()) do
			if obj:IsA("Model") then
				if not Players:GetPlayerFromCharacter(obj) then
					local hasHum = obj:FindFirstChildOfClass("Humanoid") ~= nil
					if hasHum then
						if not seen[obj] then
							seen[obj] = true
							table.insert(models, obj)
						end
					else
						if not seen[obj] then
							seen[obj] = true
							table.insert(models, obj)
						end
						if depth < 5 and not MOB_SCAN_IGNORED[string.lower(obj.Name)] then
							addContainer(obj, depth + 1)
						end
					end
				end
			elseif obj:IsA("Folder") then
				if not MOB_SCAN_IGNORED[string.lower(obj.Name)] then
					addContainer(obj, depth + 1)
				end
			end
		end
	end

	local folder = self.Config.WorkspaceFolder
	if not folder or not folder.Parent then
		folder = self:GetDefaultFolder()
		self.Config.WorkspaceFolder = folder
	end

	local scannedRoots = {}
	local function tryRoot(inst)
		if inst and inst.Parent and not scannedRoots[inst] then
			scannedRoots[inst] = true
			addContainer(inst, 1)
		end
	end

	for _, rName in ipairs({
		"Monster", "MOB", "Monsters", "Enemies",
		"Boss", "Bosses", "GhostMonster", "SeaMonster",
		"WorldBoss", "RaidBoss", "EventBoss", "SeaBoss",
		"Characters", "Entities", "NPCs",
	}) do
		tryRoot(workspace:FindFirstChild(rName))
	end

	if folder and folder.Parent and not scannedRoots[folder] then
		local alreadyChild = false
		for r in pairs(scannedRoots) do
			if folder:IsDescendantOf(r) then
				alreadyChild = true
				break
			end
		end
		if not alreadyChild then
			tryRoot(folder)
		end
	end

	for container in pairs(self.State.DiscoveredMobContainers) do
		if container and container.Parent and container:IsDescendantOf(workspace) then
			tryRoot(container)
		else
			self.State.DiscoveredMobContainers[container] = nil
		end
	end

	if includeBroadWorkspace then
		local allNpc = workspace:FindFirstChild("AllNPC")
		for _, obj in ipairs(workspace:GetChildren()) do
			if obj ~= allNpc and not scannedRoots[obj] then
				local low = string.lower(obj.Name)
				if not MOB_SCAN_IGNORED[low] then
					if obj:IsA("Model") then
						if not Players:GetPlayerFromCharacter(obj) then
							if obj:FindFirstChildOfClass("Humanoid") then
								if not seen[obj] then
									seen[obj] = true
									table.insert(models, obj)
								end
							else
								addContainer(obj, 3)
							end
						end
					elseif obj:IsA("Folder") then
						addContainer(obj, 3)
					end
				end
			end
		end
	end

	return models
end

function NavController:HasLiveMob(mobName)
	local cleanTarget = string.lower(stripLevelTag(mobName))
	local noTheTarget = stripLeadingThe(cleanTarget)
	local normTarget = normalizeKey(cleanTarget)
	local normNoTheTarget = normalizeKey(noTheTarget)
	local strictMobLvl = extractLevelTag(mobName)
	if cleanTarget == "" then
		return false
	end
	local models = self:CollectMonsterModels(false)
	for _, model in ipairs(models) do
		if self:IsValidNpc(model) then
			local mClean = string.lower(stripLevelTag(model.Name))
			local hum = model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildWhichIsA("Humanoid", true)
			local dRaw = (hum and type(hum.DisplayName) == "string") and hum.DisplayName or ""
			local dClean = (dRaw ~= "") and string.lower(stripLevelTag(dRaw)) or ""
			local mobLvl = extractLevelTag(model.Name) or extractLevelTag(dRaw) or tonumber(model:GetAttribute("Level"))
			if not (strictMobLvl and mobLvl and mobLvl ~= strictMobLvl) then
				if mClean == cleanTarget or dClean == cleanTarget
					or (noTheTarget ~= "" and (stripLeadingThe(mClean) == noTheTarget or (dClean ~= "" and stripLeadingThe(dClean) == noTheTarget)))
					or (normTarget ~= "" and (normalizeKey(mClean) == normTarget or (dClean ~= "" and normalizeKey(dClean) == normTarget)))
					or (normNoTheTarget ~= "" and (normalizeKey(stripLeadingThe(mClean)) == normNoTheTarget or (dClean ~= "" and normalizeKey(stripLeadingThe(dClean)) == normNoTheTarget)))
				then
					return true
				end
			end
		end
	end
	return false
end

function NavController:IsBossPresentRemotely(mobName)
	if self:HasLiveMob(mobName) then
		return true
	end
	local cf = self:FindStreamedOutMobCFrame(mobName, true)
	return cf ~= nil
end

function NavController:GetMatchingMobs(mobName, forceRefresh)
	local _, root = self:GetCharacterRoot()
	if not root then
		return {}
	end

	local cleanTarget = string.lower(stripLevelTag(mobName))
	local noTheTarget = stripLeadingThe(cleanTarget)
	local normTarget = normalizeKey(cleanTarget)
	local normNoTheTarget = normalizeKey(noTheTarget)
	local exactLower = string.lower(tostring(mobName or ""))

	if self.Config.AutoQuestFarm and cleanTarget == "" and exactLower == "" then
		return {}
	end

	local state = self.State
	local now = os.clock()
	local queryKey = (self.Config.AutoQuestFarm and "Q:" or "F:") .. exactLower
	local scanCooldown = (#state.CachedMobs == 0) and 0.25 or 0.18

	if not forceRefresh and state.CachedMobQuery == queryKey and (now - state.LastMobScan) < scanCooldown then
		if #state.CachedMobs == 0 then
			return state.CachedMobs
		end
		local alive = {}
		for _, entry in ipairs(state.CachedMobs) do
			if self:IsValidNpc(entry.Model) then
				local mRoot = self:GetMobRoot(entry.Model)
				if mRoot then
					entry.Root = mRoot
					entry.Dist = (mRoot.Position - root.Position).Magnitude
					table.insert(alive, entry)
				end
			end
		end
		state.CachedMobs = alive
		if #alive > 0 then
			return alive
		end
	end

	local playerLvl = QuestManager.GetPlayerLevel(self.LocalPlayer)
	local maxAllowedLvl = playerLvl + 60
	local strictMobLvl = extractLevelTag(mobName)
	local targetLvl = strictMobLvl or QuestManager.State.ActiveBoardLevel
	local wantBoss = QuestManager.State.ActiveIsBoss == true

	local function nameMatchesCandidate(cClean)
		if cClean == "" then
			return false
		end
		if cleanTarget ~= "" and cClean == cleanTarget then
			return true
		end
		local noTheC = stripLeadingThe(cClean)
		if noTheTarget ~= "" and noTheC == noTheTarget then
			return true
		end
		local normC = normalizeKey(cClean)
		if normTarget ~= "" and normC == normTarget then
			return true
		end
		if normNoTheTarget ~= "" and normalizeKey(noTheC) == normNoTheTarget then
			return true
		end
		return false
	end

	local function runMatchPass(models, allowBillboard)
		local exactList = {}
		local lvlPrimary = {}
		local lvlSecondary = {}

		for _, model in ipairs(models) do
			if self:IsValidNpc(model) then
				local mRoot = self:GetMobRoot(model)
				if mRoot then
					local mLow = string.lower(model.Name)
					local mClean = string.lower(stripLevelTag(model.Name))
					local hum = model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildWhichIsA("Humanoid", true)
					local dRaw = (hum and type(hum.DisplayName) == "string") and hum.DisplayName or ""
					local dClean = (dRaw ~= "") and string.lower(stripLevelTag(dRaw)) or ""
					local mobLvl = extractLevelTag(model.Name) or extractLevelTag(dRaw) or tonumber(model:GetAttribute("Level"))

					local bbClean, bbLvl = "", nil
					local isExact = (exactLower ~= "" and mLow == exactLower)
						or nameMatchesCandidate(mClean)
						or nameMatchesCandidate(dClean)
						or (not self.Config.AutoQuestFarm and exactLower == "" and cleanTarget == "")

					if not isExact and allowBillboard and self.Config.AutoQuestFarm then
						bbClean, bbLvl = getMobBillboardInfo(model)
						if bbLvl and not mobLvl then
							mobLvl = bbLvl
						end
						if bbClean ~= "" and nameMatchesCandidate(bbClean) then
							isExact = true
						end
					end

					if self.Config.AutoQuestFarm and strictMobLvl and mobLvl and mobLvl ~= strictMobLvl then
						isExact = false
					end

					local levelOk = (not self.Config.AutoQuestFarm) or (cleanTarget ~= "") or (mobLvl == nil) or (mobLvl <= maxAllowedLvl)
					local dist = (mRoot.Position - root.Position).Magnitude

					if levelOk and isExact then
						if self.Config.AutoQuestFarm or dist <= self.Config.MaxSearchRadius then
							table.insert(exactList, { Model = model, Root = mRoot, Dist = dist, Bucket = math.floor(dist * 0.5), Id = safeInstanceId(model) })
						end
					elseif self.Config.AutoQuestFarm and targetLvl and mobLvl == targetLvl then
						local pName = model.Parent and string.lower(model.Parent.Name) or ""
						local isBossFolder = (pName == "boss" or pName == "bosses" or pName == "mob" or string.find(pName, "boss", 1, true) ~= nil)
						local entry = { Model = model, Root = mRoot, Dist = dist, Bucket = math.floor(dist * 0.5), Id = safeInstanceId(model) }
						if (wantBoss and isBossFolder) or (not wantBoss and not isBossFolder) then
							table.insert(lvlPrimary, entry)
						else
							table.insert(lvlSecondary, entry)
						end
					end
				end
			end
		end

		if #exactList > 0 then
			return exactList
		end
		if #lvlPrimary > 0 then
			return lvlPrimary
		end
		if #lvlSecondary > 0 then
			return lvlSecondary
		end
		return {}
	end

	local models = self:CollectMonsterModels(false)
	local exactList = runMatchPass(models, false)

	-- Pass 2: if standard name/level scan returned 0, check overhead BillboardGui labels on collected models
	if #exactList == 0 and self.Config.AutoQuestFarm and #models > 0 then
		exactList = runMatchPass(models, true)
	end

	-- Pass 3: emergency workspace-wide discovery (rate-limited every 1.2s) if a mob/boss lives in an unexpected folder
	if #exactList == 0 and (forceRefresh or (now - (state.LastBroadMobScanAt or -10)) >= 1.2) then
		state.LastBroadMobScanAt = now
		local broadModels = self:CollectMonsterModels(true)
		exactList = runMatchPass(broadModels, true)
		for _, entry in ipairs(exactList) do
			local par = entry.Model and entry.Model.Parent
			if par and par ~= workspace and par:IsDescendantOf(workspace) then
				state.DiscoveredMobContainers[par] = true
			end
		end
	end

	table.sort(exactList, function(a, b)
		if a.Bucket ~= b.Bucket then
			return a.Bucket < b.Bucket
		end
		return a.Id < b.Id
	end)

	state.LastMobScan = now
	state.CachedMobQuery = queryKey
	state.CachedMobs = exactList
	return exactList
end

local SEA3_MOB_COORDS = {
	["deep diver"] = Vector3.new(1530, 36, 925),
	["fugitive"] = Vector3.new(2839, 36, 1115),
	["deep one villager"] = Vector3.new(3400, 204, 880),
	["fishman guardian"] = Vector3.new(1780, 36, 295),
	["the deep one"] = Vector3.new(2930, 36, 85),
	["fishman king's guard"] = Vector3.new(1943, 36, -251),
	["jungle gorilla"] = Vector3.new(4301, 46, 9286),
	["windclaw"] = Vector3.new(703, 749, -17526),
	["wilderness gorilla"] = Vector3.new(4785, 46, 10104),
	["jungle ape"] = Vector3.new(5527, 46, 9760),
	["cyborg gorilla"] = Vector3.new(5877, 46, 9377),
	["ocean gladiator"] = Vector3.new(-116, 45, -9150),
	["ripcurrent raider"] = Vector3.new(-727, 15, -8676),
	["gravestorm"] = Vector3.new(1103, 781, -17458),
	["tidal warrior"] = Vector3.new(-70, 86, -8251),
	["deepfire combatant"] = Vector3.new(-5075, 23, -51),
	["electro abyss warrior"] = Vector3.new(-5146, 23, 1065),
	["inferno diver"] = Vector3.new(-5906, 23, 440),
	["tempest tidebreaker"] = Vector3.new(-7406, 43, 504),
	["abyssal swordsman"] = Vector3.new(-8250, 179, 234),
	["rogue prisoner"] = Vector3.new(11006, 78, 230),
	["prisoner buccaneer"] = Vector3.new(11821, 79, 398),
	["prisoner of gravity"] = Vector3.new(12297, 79, 955),
	["obsidian seeker"] = Vector3.new(-7635, 102, 11648),
	["dark warden"] = Vector3.new(20012, 14402, 19759),
	["vaelyric"] = Vector3.new(1310, 948, -17901),
	["forgotten delver"] = Vector3.new(-8667, 99, 10623),
	["blackreach scout"] = Vector3.new(-8482, 51, 12556),
	["nightbound explorer"] = Vector3.new(-8556, 99, 11326),
	["ruinstep nomad"] = Vector3.new(-8816, 50, 13226),
	["ancient wayfarer"] = Vector3.new(-9132, 49, 11791),
	["depths voyager"] = Vector3.new(-9925, 51, 12205),
	["allosaurus"] = Vector3.new(-10549, 134, 12148),
	["spinosaurus"] = Vector3.new(-10612, 119, 10424),
}

function NavController:FindStreamedOutMobCFrame(mobName, requireAliveModel)
	local cleanTarget = string.lower(stripLevelTag(mobName))
	local noTheTarget = stripLeadingThe(cleanTarget)
	local normTarget = normalizeKey(cleanTarget)
	local targetLvl = extractLevelTag(mobName) or QuestManager.State.ActiveBoardLevel
	if cleanTarget == "" and not targetLvl then
		return nil, nil
	end

	local minPosMag = requireAliveModel and 25 or 5
	local wantBoss = QuestManager.State.ActiveIsBoss == true
	local bestLvlCf, bestLvlName, bestLvlScore = nil, nil, -1

	local function getObjCFrame(obj)
		if obj:IsA("BasePart") then
			if obj.Position.Magnitude > minPosMag then
				return CFrame.new(obj.Position)
			end
			return nil
		end
		local hrp = obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart")
		if hrp and hrp:IsA("BasePart") and hrp.Position.Magnitude > minPosMag then
			return CFrame.new(hrp.Position)
		end
		local ok, cf = pcall(obj.GetPivot, obj)
		if ok and typeof(cf) == "CFrame" and cf.Position.Magnitude > minPosMag then
			return CFrame.new(cf.Position)
		end
		return nil
	end

	local function inspectCandidate(obj)
		if not obj or obj == self.LocalPlayer.Character then
			return nil, nil
		end
		if requireAliveModel then
			if not obj:IsA("Model") then
				return nil, nil
			end
			local liveHum = obj:FindFirstChildOfClass("Humanoid") or obj:FindFirstChildWhichIsA("Humanoid", true)
			if liveHum then
				if liveHum.Health <= 0 or liveHum.MaxHealth <= 0 or liveHum.MaxHealth >= 1e12 or liveHum.Health ~= liveHum.Health then
					return nil, nil
				end
			else
				local hpAttr = obj:GetAttribute("Health") or obj:GetAttribute("HP")
				if type(hpAttr) == "number" then
					if hpAttr <= 0 or hpAttr >= 1e12 or hpAttr ~= hpAttr then
						return nil, nil
					end
				else
					return nil, nil
				end
			end
		elseif not (obj:IsA("Model") or obj:IsA("BasePart")) then
			return nil, nil
		end
		local mClean = string.lower(stripLevelTag(obj.Name))
		local noTheModel = stripLeadingThe(mClean)
		local hum = obj:IsA("Model") and obj:FindFirstChildOfClass("Humanoid") or nil
		local dClean = (hum and type(hum.DisplayName) == "string" and hum.DisplayName ~= "")
			and string.lower(stripLevelTag(hum.DisplayName))
			or ""
		local noTheDisp = stripLeadingThe(dClean)
		local mobLvl = extractLevelTag(obj.Name) or (dClean ~= "" and extractLevelTag(hum.DisplayName)) or tonumber(obj:GetAttribute("Level"))

		local strictMobLvl = extractLevelTag(mobName)
		local exactName = (cleanTarget ~= "" and (mClean == cleanTarget or dClean == cleanTarget))
			or (noTheTarget ~= "" and (noTheModel == noTheTarget or (noTheDisp ~= "" and noTheDisp == noTheTarget)))
			or (normTarget ~= "" and (normalizeKey(mClean) == normTarget or (dClean ~= "" and normalizeKey(dClean) == normTarget)))
		if strictMobLvl and mobLvl and mobLvl ~= strictMobLvl then
			exactName = false
		end

		if exactName then
			local cf = getObjCFrame(obj)
			if cf then
				return cf, obj.Name
			end
		end

		if targetLvl and mobLvl == targetLvl then
			local cf = getObjCFrame(obj)
			if cf then
				local pName = obj.Parent and string.lower(obj.Parent.Name) or ""
				local isBossFolder = (pName == "boss")
				local sc = ((wantBoss and isBossFolder) or (not wantBoss and not isBossFolder)) and 2 or 1
				if sc > bestLvlScore then
					bestLvlScore = sc
					bestLvlCf = cf
					bestLvlName = obj.Name
				end
			end
		end
		return nil, nil
	end

	-- 1. Live Workspace monsters first (even if HumanoidRootPart hasn't streamed in yet)
	for _, model in ipairs(self:CollectMonsterModels(false)) do
		local cf, nm = inspectCandidate(model)
		if cf then
			return cf, nm
		end
	end

	-- 2. Deep scan ReplicatedStorage.MOB / Monster / Monsters / Enemies (up to depth 4)
	local function scanRs(container, depth)
		if not container or not container.Parent or depth > 4 then
			return nil, nil
		end
		for _, obj in ipairs(container:GetChildren()) do
			if obj:IsA("Model") or obj:IsA("BasePart") then
				local cf, nm = inspectCandidate(obj)
				if cf then
					return cf, nm
				end
			elseif obj:IsA("Folder") then
				local cf, nm = scanRs(obj, depth + 1)
				if cf then
					return cf, nm
				end
			end
		end
		return nil, nil
	end

	for _, rName in ipairs({ "MOB", "Monster", "Monsters", "Enemies", "Boss", "Bosses", "GhostMonster", "SeaMonster" }) do
		local r = ReplicatedStorage:FindFirstChild(rName)
		if r then
			local cf, nm = scanRs(r, 1)
			if cf then
				return cf, nm
			end
		end
	end

	if bestLvlCf then
		return bestLvlCf, bestLvlName
	end
	return nil, nil
end

function NavController:FindMobWaitCFrame(mobName, questRec, playerLevel)
	local cleanTarget = string.lower(stripLevelTag(mobName))
	local normTarget = normalizeKey(cleanTarget)

	-- 1. u tin c ta  tht ca Model qui  xa (k c cha ti xong HumanoidRootPart)
	local farCf, farName = self:FindStreamedOutMobCFrame(mobName)
	if farCf then
		if cleanTarget ~= "" then
			self.State.SpawnPointCache[cleanTarget] = farCf
		end
		return farCf, farName or mobName
	end

	-- 2. Ta   lu trong phin hoc bng ta  chun Sea 3
	if cleanTarget ~= "" then
		local cached = self.State.SpawnPointCache[cleanTarget]
		if cached and typeof(cached) == "CFrame" then
			return cached, mobName
		end

		local sea3Pos = SEA3_MOB_COORDS[cleanTarget]
		if not sea3Pos and normTarget ~= "" then
			for k, v in pairs(SEA3_MOB_COORDS) do
				if normalizeKey(k) == normTarget then
					sea3Pos = v
					break
				end
			end
		end
		if sea3Pos then
			local cf = CFrame.new(sea3Pos)
			self.State.SpawnPointCache[cleanTarget] = cf
			return cf, mobName
		end
	end

	-- 3. Ta  trc tip trong QuestManager module (nu c)
	if questRec and typeof(questRec.Position) == "Vector3" and questRec.Position.Magnitude > 5 then
		return CFrame.new(questRec.Position), mobName
	end

	-- 4. Qut cc th mc im Spawn trong workspace
	if cleanTarget ~= "" then
		local spawnFolders = {}
		for _, sName in ipairs({ "MobSpawn", "MobSpawns", "Spawns", "MonsterSpawn", "MonsterSpawns", "EnemySpawns" }) do
			local sf = workspace:FindFirstChild(sName)
			if sf then table.insert(spawnFolders, sf) end
		end
		for _, folder in ipairs(spawnFolders) do
			if folder then
				for _, obj in ipairs(folder:GetChildren()) do
					local oClean = string.lower(stripLevelTag(obj.Name))
					if oClean == cleanTarget or (normTarget ~= "" and normalizeKey(oClean) == normTarget) then
						local part = obj:IsA("BasePart") and obj or (obj:IsA("Model") and (obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart")))
						if part then
							local cf = CFrame.new(part.Position)
							self.State.SpawnPointCache[cleanTarget] = cf
							return cf, obj.Name
						end
					end
				end
			end
		end
	end

	-- 5. Uu tien NPC Quest dung sat muc cap (<= 25 cap) de tranh roi nham ve dao cu
	local targetLvl = extractLevelTag(mobName)
		or (questRec and questRec.Level)
		or QuestManager.State.ActiveBoardLevel
		or playerLevel
	local npc = QuestManager.FindNpcForQuest(questRec, targetLvl)
	local npcCf = QuestManager.GetNpcCFrame(npc)
	if npc and npcCf and targetLvl and math.abs(npc.Level - targetLvl) <= 25 then
		return CFrame.new(npcCf.Position), npc.Name, true
	end

	-- 5b. Direct scan of workspace.AllNPC BaseParts/Models for exact targetLvl digits (e.g. QuestLvl3325)
	if targetLvl and targetLvl > 0 then
		local lvlTag = tostring(targetLvl)
		local allNpc = workspace:FindFirstChild("AllNPC")
		if allNpc then
			for _, obj in ipairs(allNpc:GetChildren()) do
				if string.find(obj.Name, lvlTag, 1, true) then
					local cf = nil
					if obj:IsA("BasePart") and obj.Position.Magnitude > 5 then
						cf = obj.CFrame
					elseif obj:IsA("Model") then
						local ok, piv = pcall(obj.GetPivot, obj)
						if ok and typeof(piv) == "CFrame" and piv.Position.Magnitude > 5 then
							cf = piv
						end
					end
					if cf then
						return CFrame.new(cf.Position), obj.Name, true
					end
				end
			end
		end
	end

	-- 6. Fallback theo dao cua nhiem vu cung muc cap (giai quyet moi Boss 4375+ khong co trong bang toa do)
	if targetLvl then
		local records = QuestManager.LoadFromModule()
		local bestLowerPos, bestLowerDiff, bestLowerName = nil, math.huge, nil
		local bestAnyPos, bestAnyDiff, bestAnyName = nil, math.huge, nil
		for _, rec in ipairs(records) do
			local rClean = string.lower(stripLevelTag(rec.MobName))
			local rNorm = normalizeKey(rClean)
			local rPos = nil
			local cachedRec = rClean ~= "" and self.State.SpawnPointCache[rClean] or nil
			if cachedRec and typeof(cachedRec) == "CFrame" then
				rPos = cachedRec.Position
			elseif rClean ~= "" then
				rPos = SEA3_MOB_COORDS[rClean]
				if not rPos and rNorm ~= "" then
					for k, v in pairs(SEA3_MOB_COORDS) do
						if normalizeKey(k) == rNorm then
							rPos = v
							break
						end
					end
				end
			end
			if rPos and rPos.Y <= 2000 then
				local diff = math.abs(rec.Level - targetLvl)
				if rec.Level <= targetLvl and diff <= 75 and diff < bestLowerDiff then
					bestLowerDiff = diff
					bestLowerPos = rPos
					bestLowerName = rec.MobName
				end
				if diff <= 75 and diff < bestAnyDiff then
					bestAnyDiff = diff
					bestAnyPos = rPos
					bestAnyName = rec.MobName
				end
			end
		end
		local chosenPos = bestLowerPos or bestAnyPos
		local chosenName = bestLowerName or bestAnyName
		if chosenPos then
			return CFrame.new(chosenPos), (chosenName or mobName or "Island")
		end
	end

	-- 7. Fallback cuoi cung: bay toi NPC Quest dung muc cap (chi nhan neu lech <= 75 cap)
	if npcCf then
		return CFrame.new(npcCf.Position), npc.Name, true
	end
	return nil, nil, false
end

function NavController:DoesModelMatchQuest(model, desiredMobName)
	if not self:IsValidNpc(model) then
		return false
	end
	if not self.Config.AutoQuestFarm then
		return true
	end
	local cleanTarget = string.lower(stripLevelTag(desiredMobName))
	local noTheTarget = stripLeadingThe(cleanTarget)
	local normTarget = normalizeKey(cleanTarget)
	local normNoTheTarget = normalizeKey(noTheTarget)
	local strictMobLvl = extractLevelTag(desiredMobName)
	local targetLvl = strictMobLvl or QuestManager.State.ActiveBoardLevel
	if cleanTarget == "" and not targetLvl then
		return false
	end

	local mClean = string.lower(stripLevelTag(model.Name))
	local hum = model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildWhichIsA("Humanoid", true)
	local dRaw = (hum and type(hum.DisplayName) == "string") and hum.DisplayName or ""
	local dClean = (dRaw ~= "") and string.lower(stripLevelTag(dRaw)) or ""
	local mobLvl = extractLevelTag(model.Name) or extractLevelTag(dRaw) or tonumber(model:GetAttribute("Level"))

	if strictMobLvl and mobLvl and mobLvl ~= strictMobLvl then
		return false
	end

	if cleanTarget ~= "" then
		if mClean == cleanTarget or dClean == cleanTarget then
			return true
		end
		if noTheTarget ~= "" and (stripLeadingThe(mClean) == noTheTarget or (dClean ~= "" and stripLeadingThe(dClean) == noTheTarget)) then
			return true
		end
		if normTarget ~= "" and (normalizeKey(mClean) == normTarget or (dClean ~= "" and normalizeKey(dClean) == normTarget)) then
			return true
		end
		if normNoTheTarget ~= "" and (normalizeKey(stripLeadingThe(mClean)) == normNoTheTarget or (dClean ~= "" and normalizeKey(stripLeadingThe(dClean)) == normNoTheTarget)) then
			return true
		end
	end

	if targetLvl and mobLvl == targetLvl then
		return true
	end

	local bbClean, bbLvl = getMobBillboardInfo(model)
	if strictMobLvl and bbLvl and bbLvl ~= strictMobLvl then
		return false
	end
	if cleanTarget ~= "" and bbClean ~= "" then
		if bbClean == cleanTarget
			or (noTheTarget ~= "" and stripLeadingThe(bbClean) == noTheTarget)
			or (normTarget ~= "" and normalizeKey(bbClean) == normTarget)
			or (normNoTheTarget ~= "" and normalizeKey(stripLeadingThe(bbClean)) == normNoTheTarget)
		then
			return true
		end
	end
	if targetLvl and bbLvl == targetLvl then
		return true
	end

	return false
end

function NavController:SelectHopTarget(mobName, advanceHop)
	local list = self:GetMatchingMobs(mobName)
	self.State.CandidateCount = #list
	if #list == 0 then
		return nil, 0, list
	end

	if #list == 1 then
		self.State.HopIndex = 1
		return list[1].Model, list[1].Dist, list
	end

	local anchorRoot = list[1].Root or self:GetMobRoot(list[1].Model)
	local anchorPos = anchorRoot and anchorRoot.Position or nil
	local localGroup = {}
	if anchorPos then
		for _, entry in ipairs(list) do
			local eRoot = entry.Root or self:GetMobRoot(entry.Model)
			if eRoot and (eRoot.Position - anchorPos).Magnitude <= self.Config.HopRadius then
				table.insert(localGroup, entry)
			end
		end
	end
	if #localGroup == 0 then
		localGroup = list
	end

	if advanceHop then
		self.State.HopIndex = (self.State.HopIndex % #localGroup) + 1
	elseif self.State.HopIndex > #localGroup then
		self.State.HopIndex = 1
	end

	local chosen = localGroup[self.State.HopIndex]
	return chosen.Model, chosen.Dist, list
end

function NavController:SetHoverStabilizer(root, active)
	if not active then
		local bv = self.State.HoverBV
		if bv and bv.Parent then
			pcall(bv.Destroy, bv)
		end
		self.State.HoverBV = nil
		if root then
			local stray = root:FindFirstChild("ZxT_HoverHold")
			if stray then
				pcall(stray.Destroy, stray)
			end
		end
		return
	end

	if not root or not root.Parent then
		return
	end
	local bv = self.State.HoverBV
	if not bv or bv.Parent ~= root then
		if bv and bv.Parent then
			pcall(bv.Destroy, bv)
		end
		local existing = root:FindFirstChild("ZxT_HoverHold")
		if existing and existing:IsA("BodyVelocity") then
			bv = existing
		else
			bv = Instance.new("BodyVelocity")
			bv.Name = "ZxT_HoverHold"
			bv.MaxForce = Vector3.new(100000, 100000, 100000)
			bv.P = 12500
			bv.Velocity = Vector3.zero
			bv.Parent = root
		end
		self.State.HoverBV = bv
	end
	bv.Velocity = Vector3.zero
end

function NavController:RestoreCollisions()
	self.State.CombatAnchorCf = nil
	self.State.CombatAnchorUntil = 0
	local _, root = self:GetCharacterRoot()
	self:SetHoverStabilizer(root, false)
	for part, original in pairs(self.State.CollisionCache) do
		if part and part.Parent then
			part.CanCollide = original
		end
		self.State.CollisionCache[part] = nil
	end
end

function NavController:SetAutoBoss(value)
	BossController.Config.Enabled = value
	if value then
		if RaidController.Config.Enabled then
			self:SetAutoRaid(false)
			if self.State.RefreshFns.AutoRaid then
				self.State.RefreshFns.AutoRaid()
			end
		end
		if Sea2Controller.Config.Enabled then
			self:SetAutoSea2(false)
			if self.State.RefreshFns.AutoSea2 then
				self.State.RefreshFns.AutoSea2()
			end
		end
		if Sea3Controller.Config.Enabled then
			self:SetAutoSea3(false)
			if self.State.RefreshFns.AutoSea3 then
				self.State.RefreshFns.AutoSea3()
			end
		end
		if self.Config.AutoQuestFarm then
			self:SetAutoQuestFarm(false)
			if self.State.RefreshFns.AutoQuestFarm then
				self.State.RefreshFns.AutoQuestFarm()
			end
		end
		if self.Config.Enabled then
			self:SetEnabled(false)
			if self.State.RefreshFns.Enabled then
				self.State.RefreshFns.Enabled()
			end
		end
		BossController.State.Status = "SCANNING"
		BossController.State.CurrentTarget = nil
		BossController.State.CurrentTargetName = BOSS_WAIT_TEXT
		BossController.State.CurrentTargetRoot = nil
		BossController.State.LastScanAt = -10
		BossController.State.LastBroadScanAt = -10
		BossController.State.SafeSeaHoverPos = nil
		BossController.State.SafeSeaHoverUntil = 0
		BossController.State.GateTpPending = false
		BossController.State.GateTpTargetCf = nil
		BossController.State.GateTpTargetPart = nil
		BossController.State.GateTpTargetIsChest = false
		BossController.State.GateTpHoldUntil = 0
		BossController.State.DepthChestSeekUntil = 0
		BossController.State.NoBossSince = 0
		BossController.State.MidWaitScanned = false
		BossController.State.PreHopScanned = false
		BossController.State.HoldZeroSince = 0
		BossController.State.CurrentTargetWasInWorkspace = false
		BossController.State.Hopping = false
		BossController.State.NextHopRetryAt = 0
	else
		BossController.State.Status = "IDLE"
		BossController.State.CurrentTarget = nil
		BossController.State.CurrentTargetName = "none"
		BossController.State.CurrentTargetRoot = nil
		BossController.State.SafeSeaHoverPos = nil
		BossController.State.SafeSeaHoverUntil = 0
		BossController.State.GateTpPending = false
		BossController.State.GateTpTargetCf = nil
		BossController.State.GateTpTargetPart = nil
		BossController.State.GateTpTargetIsChest = false
		BossController.State.GateTpHoldUntil = 0
		BossController.State.DepthChestSeekUntil = 0
		BossController.State.NoBossSince = 0
		BossController.State.MidWaitScanned = false
		BossController.State.PreHopScanned = false
		BossController.State.HoldZeroSince = 0
		BossController.State.CurrentTargetWasInWorkspace = false
		BossController.State.Hopping = false
		BossController.ClearHopResume()
		ActionDispatcher.ClearAimLock()
		TeleportManager.Cancel()
		HitboxExpander.RestoreAll()
		self:RestoreCollisions()
	end
end

function NavController:SetAutoRaid(value)
	RaidController.Config.Enabled = value
	if value then
		if BossController.Config.Enabled then
			self:SetAutoBoss(false)
			if self.State.RefreshFns.AutoBoss then
				self.State.RefreshFns.AutoBoss()
			end
		end
		if Sea2Controller.Config.Enabled then
			self:SetAutoSea2(false)
			if self.State.RefreshFns.AutoSea2 then
				self.State.RefreshFns.AutoSea2()
			end
		end
		if Sea3Controller.Config.Enabled then
			self:SetAutoSea3(false)
			if self.State.RefreshFns.AutoSea3 then
				self.State.RefreshFns.AutoSea3()
			end
		end
		if self.Config.AutoQuestFarm then
			self:SetAutoQuestFarm(false)
			if self.State.RefreshFns.AutoQuestFarm then
				self.State.RefreshFns.AutoQuestFarm()
			end
		end
		if self.Config.Enabled then
			self:SetEnabled(false)
			if self.State.RefreshFns.Enabled then
				self.State.RefreshFns.Enabled()
			end
		end
		RaidController.ResetRunTrackers()
		local staleClearOn, staleSigOn = RaidController.DetectDungeonClearUI(self.LocalPlayer)
		if staleClearOn and staleSigOn then
			RaidController.State.LastHandledClearSig = staleSigOn
		end
		RaidController.State.PostWinResetting = false
		RaidController.State.PostWinResetOldChar = nil
		RaidController.State.PostWinRetryStage = 0
		RaidController.State.PostWinRespawnReadyAt = 0
		RaidController.State.PortalTpStuckSince = 0
		RaidController.State.Status = "LOBBY_SEEK"
		RaidController.State.InArena = false
		RaidController.State.LowHpRetreating = false
		RaidController.State.DiedThisRun = false
		RaidController.State.SawEnemiesThisRun = false
		RaidController.State.LastArenaAnchor = nil
		RaidController.State.CachedArenaFolder = nil
		RaidController.State.CurrentTarget = nil
		RaidController.State.HitCurrentTarget = false
		RaidController.State.LobbyCooldownUntil = 0
		RaidController.State.ForcePortalUntil = 0
		RaidController.State.NextTpAt = 0
		RaidController.State.NextVoteAt = 0
		RaidController.State.Voting = false
		RaidController.State.VoteCount = 0
		RaidController.State.HopIndex = 1
		RaidController.State.HopTimer = 0
	else
		RaidController.ResetRunTrackers()
		RaidController.State.PostWinResetting = false
		RaidController.State.PostWinResetOldChar = nil
		RaidController.State.PostWinRetryStage = 0
		RaidController.State.PostWinRespawnReadyAt = 0
		RaidController.State.PortalTpStuckSince = 0
		RaidController.State.Status = "IDLE"
		RaidController.State.InArena = false
		RaidController.State.LowHpRetreating = false
		RaidController.State.LastArenaAnchor = nil
		RaidController.State.CachedArenaFolder = nil
		RaidController.State.CurrentTarget = nil
		RaidController.State.HitCurrentTarget = false
		RaidController.State.ForcePortalUntil = 0
		RaidController.State.NextVoteAt = 0
		RaidController.State.Voting = false
		RaidController.State.VoteCount = 0
		RaidController.State.NextTpAt = 0
		ActionDispatcher.ClearAimLock()
		TeleportManager.Cancel()
		HitboxExpander.RestoreAll()
		self:RestoreCollisions()
	end
end

function NavController:SetAutoSea2(value)
	Sea2Controller.Config.Enabled = value
	if value then
		if BossController.Config.Enabled then
			self:SetAutoBoss(false)
			if self.State.RefreshFns.AutoBoss then
				self.State.RefreshFns.AutoBoss()
			end
		end
		if RaidController.Config.Enabled then
			self:SetAutoRaid(false)
			if self.State.RefreshFns.AutoRaid then
				self.State.RefreshFns.AutoRaid()
			end
		end
		Sea2Controller.ResetState()
		local sea = Sea2Controller.DetectCurrentSea()
		if sea ~= 1 then
			Sea2Controller.State.Status = "DA O SEA " .. tostring(sea)
		else
			local lvl = QuestManager.GetPlayerLevel(self.LocalPlayer)
			if lvl < Sea2Controller.Config.MinLevel then
				Sea2Controller.State.Status = string.format("CHO DU Lv.%d (Lv.%d)", Sea2Controller.Config.MinLevel, lvl)
			else
				Sea2Controller.State.Status = "KHOI DONG QUA SEA 2..."
			end
		end
	else
		Sea2Controller.ResetState()
		ActionDispatcher.ClearAimLock()
		TeleportManager.Cancel()
		HitboxExpander.RestoreAll()
		if not self.Config.Enabled and not self.Config.AutoQuestFarm then
			self:RestoreCollisions()
		end
	end
end

function NavController:SetAutoSea3(value)
	Sea3Controller.Config.Enabled = value
	if value then
		if BossController.Config.Enabled then
			self:SetAutoBoss(false)
			if self.State.RefreshFns.AutoBoss then
				self.State.RefreshFns.AutoBoss()
			end
		end
		if RaidController.Config.Enabled then
			self:SetAutoRaid(false)
			if self.State.RefreshFns.AutoRaid then
				self.State.RefreshFns.AutoRaid()
			end
		end
		if Sea2Controller.Config.Enabled then
			self:SetAutoSea2(false)
			if self.State.RefreshFns.AutoSea2 then
				self.State.RefreshFns.AutoSea2()
			end
		end
		Sea3Controller.ResetState()
		local sea = Sea2Controller.DetectCurrentSea()
		if sea == 3 then
			Sea3Controller.State.Status = "DA O SEA 3"
		elseif sea ~= 2 then
			Sea3Controller.State.Status = "CAN O SEA 2 (DANG O SEA " .. tostring(sea) .. ")"
		else
			local lvl = QuestManager.GetPlayerLevel(self.LocalPlayer)
			if lvl < Sea3Controller.Config.MinLevel then
				Sea3Controller.State.Status = string.format("CHO DU Lv.%d (Lv.%d)", Sea3Controller.Config.MinLevel, lvl)
			else
				Sea3Controller.State.Status = "KHOI DONG QUA SEA 3..."
			end
		end
	else
		Sea3Controller.ResetState()
		ActionDispatcher.ClearAimLock()
		TeleportManager.Cancel()
		HitboxExpander.RestoreAll()
		if not self.Config.Enabled and not self.Config.AutoQuestFarm then
			self:RestoreCollisions()
		end
	end
end

function NavController:SetAutoQuestFarm(value)
	self.Config.AutoQuestFarm = value
	if value then
		if BossController.Config.Enabled then
			self:SetAutoBoss(false)
			if self.State.RefreshFns.AutoBoss then
				self.State.RefreshFns.AutoBoss()
			end
		end
		if RaidController.Config.Enabled then
			self:SetAutoRaid(false)
			if self.State.RefreshFns.AutoRaid then
				self.State.RefreshFns.AutoRaid()
			end
		end
		self.Config.Enabled = true
		table.clear(QuestManager.State.Blacklist)
		table.clear(QuestManager.State.BossRequireLiveCheck)
		table.clear(QuestManager.State.BossLiveProbeAt)
		table.clear(QuestManager.State.BossSkipPos)
		table.clear(QuestManager.State.RemoteFails)
		QuestManager.State.NextTakeAt = 0
		QuestManager.State.LastStepAt = -10
		self.State.Target = nil
		self.State.HitCurrentTarget = false
		self.State.LastMobPos = nil
		self.State.LastMobName = ""
		self.State.LastFarmCFrame = nil
		self.State.TravelMobKey = ""
		self.State.CachedMobs = {}
		self.State.CachedMobQuery = ""
		self.State.NoMobSince = 0
		self.State.LastNpcSeekAt = -10
		self.State.LastMobScan = -10
		TeleportManager.Cancel()
		QuestManager.LoadFromModule()
		if self.State.RefreshFns.Enabled then
			self.State.RefreshFns.Enabled()
		end
	else
		QuestManager.State.Stage = "Idle"
		self.State.Target = nil
		self.State.HitCurrentTarget = false
		self.State.LastMobPos = nil
		self.State.LastMobName = ""
		self.State.LastFarmCFrame = nil
		ActionDispatcher.ClearAimLock()
		HitboxExpander.RestoreAll()
		TeleportManager.Cancel()
	end
end

function NavController:SetEnabled(value)
	self.Config.Enabled = value
	if value then
		if BossController.Config.Enabled then
			self:SetAutoBoss(false)
			if self.State.RefreshFns.AutoBoss then
				self.State.RefreshFns.AutoBoss()
			end
		end
		if RaidController.Config.Enabled then
			self:SetAutoRaid(false)
			if self.State.RefreshFns.AutoRaid then
				self.State.RefreshFns.AutoRaid()
			end
		end

	else
		ActionDispatcher.ClearAimLock()
		TeleportManager.Cancel()
		HitboxExpander.RestoreAll()
		self:RestoreCollisions()
		self.State.Target = nil
		self.State.HitCurrentTarget = false
		self.State.Distance = 0
		self.State.LastMobPos = nil
		self.State.LastMobName = ""
		self.State.LastFarmCFrame = nil
	end
end

function NavController:UpdateStatus()
	local label = self.State.StatusLabel
	if not label then
		return
	end
	local state = self.State
	local act = ActionDispatcher.State
	ActionDispatcher.SyncActiveWeaponInfo(self.LocalPlayer, self.LocalPlayer.Character)

	local now = os.clock()
	local isLocked = act.SkillBusy or (now < act.AimLockUntil) or (now < act.LockTargetUntil)
	local lockTag = isLocked and " [AIM-LOCK]" or ""

	local busoTxt = StatusSync.GetBusoStatusText(self.LocalPlayer, self.Config)
	local kenTxt = StatusSync.GetKenStatusText(self.LocalPlayer, self.Config)

	if RaidController.Config.Enabled then
		local rState = RaidController.State
		label.Text = string.format(
			RAID_STATUS_FMT,
			RaidController.Config.Difficulty,
			rState.Status,
			lockTag,
			rState.VoteCount,
			rState.CurrentTargetName,
			rState.ArenaMobCount,
			rState.HopIndex,
			rState.CompletedCount,
			rState.FailedCount,
			act.DetectedPrefix,
			act.DetectedWeapon,
			act.LastAction,
			act.M1InFlight,
			act.SkillInFlight,
			busoTxt,
			kenTxt
		)
		return
	end

	local tInfo = BossController.ReadBossTimers(false)

	if BossController.State.RefreshPickerFn then
		BossController.State.RefreshPickerFn()
	end

	if BossController.Config.Enabled then
		local bState = BossController.State
		label.Text = string.format(
			BOSS_STATUS_FMT,
			bState.Status,
			lockTag,
			bState.KilledCount,
			bState.CurrentTargetName,
			state.Distance,
			bState.LiveCount,
			tInfo.SeaText,
			tInfo.DKText,
			tInfo.EventText,
			tInfo.RegionTag,
			act.DetectedPrefix,
			act.DetectedWeapon,
			act.LastAction,
			act.M1InFlight,
			act.SkillInFlight,
			busoTxt,
			kenTxt
		)
		return
	end

	if Sea3Controller.IsActive(self.LocalPlayer) then
		local s3 = Sea3Controller.State
		local lvl = QuestManager.GetPlayerLevel(self.LocalPlayer)
		local heartTxt = s3.UnlockedSea3 and "DA HA KRAKEN" or (s3.HasHeartOfSea and "CO HEART" or (s3.AllMaterialsReady and "DU 6/6 NL" or "CHUA DU NL"))
		label.Text = string.format(
			"AUTO SEA 3: %s%s\nLv.%d | %s | Target: %s (%.1f) | Kraken: %d\n[%s] %s | %s (M1:%d Sk:%d)\nHaki: Buso %s | Ken %s",
			s3.Status,
			lockTag,
			lvl,
			heartTxt,
			s3.CurrentTargetName,
			state.Distance,
			s3.KrakenCount,
			act.DetectedPrefix,
			act.DetectedWeapon,
			act.LastAction,
			act.M1InFlight,
			act.SkillInFlight,
			busoTxt,
			kenTxt
		)
		return
	end

	if Sea2Controller.IsActive(self.LocalPlayer) then
		local sState = Sea2Controller.State
		local lvl = QuestManager.GetPlayerLevel(self.LocalPlayer)
		label.Text = string.format(
			SEA2_STATUS_FMT,
			sState.Status,
			lockTag,
			lvl,
			sState.HasMap and SEA2_MAP_YES or SEA2_MAP_NO,
			sState.CurrentTargetName,
			state.Distance,
			sState.FishmanCount,
			act.DetectedPrefix,
			act.DetectedWeapon,
			act.LastAction,
			act.M1InFlight,
			act.SkillInFlight,
			busoTxt,
			kenTxt
		)
		return
	end

	local sea2Tag = ""
	if Sea3Controller.Config.Enabled then
		local curSea = Sea2Controller.DetectCurrentSea()
		if curSea == 3 then
			sea2Tag = " [SEA 3]"
		elseif curSea == 2 then
			sea2Tag = " [SEA3:WAIT Lv.4000]"
		else
			sea2Tag = " [SEA3:CAN SEA 2]"
		end
	elseif Sea2Controller.Config.Enabled then
		local curSea = Sea2Controller.DetectCurrentSea()
		if curSea ~= 1 then
			sea2Tag = " [SEA " .. tostring(curSea) .. "]"
		else
			sea2Tag = " [SEA2:WAIT Lv.2250]"
		end
	end

	local targetName = state.Target and state.Target.Name or "none"
	local tpPrefix = (TeleportManager.State.Phase == "GLIDE") and "GLIDE -> " or "TP -> "
	local stageText = (TeleportManager.State.Active and (tpPrefix .. TeleportManager.State.Label) or QuestManager.State.Stage) .. sea2Tag
	local qName = QuestManager.State.TargetMobName or (QuestManager.State.CurrentQuest and QuestManager.State.CurrentQuest.QuestName) or "-"
	label.Text = string.format(
		"Stage: %s%s | Target: %s (%.1f)\nWant: %s (Lv.%d) | Mobs: %d (#%d)\nTimer: Sea %s | DK %s | Evt %s%s\n[%s] %s | %s (M1:%d Sk:%d)\nHaki: Buso %s | Ken: %s",
		stageText,
		lockTag,
		targetName,
		state.Distance,
		qName,
		QuestManager.State.LastKnownLevel,
		state.CandidateCount,
		state.HopIndex,
		tInfo.SeaText,
		tInfo.DKText,
		tInfo.EventText,
		tInfo.RegionTag,
		act.DetectedPrefix,
		act.DetectedWeapon,
		act.LastAction,
		act.M1InFlight,
		act.SkillInFlight,
		busoTxt,
		kenTxt
	)
end

-- ============================================================================
-- UI HELPERS (Vietnamese NotoSans Font + Safe Truncate)
-- ============================================================================
local NotoFontCache = {}
local VN_FONT_FAMILIES = {
	"rbxasset://fonts/families/NotoSans.json",
	"rbxasset://fonts/families/Roboto.json",
	"rbxasset://fonts/families/BuilderSans.json",
}

function NavController.UI.ApplyFont(guiObj, weightName)
	if not guiObj then
		return
	end
	local wName = weightName or "Regular"
	local fontWeight = Enum.FontWeight.Regular

	if wName == "Bold" then
		fontWeight = Enum.FontWeight.Bold
		pcall(function() guiObj.Font = Enum.Font.ArialBold end)
	elseif wName == "Semibold" or wName == "Medium" then
		fontWeight = Enum.FontWeight.SemiBold
		pcall(function() guiObj.Font = Enum.Font.Roboto end)
	else
		pcall(function() guiObj.Font = Enum.Font.Roboto end)
	end

	local face = NotoFontCache[wName]
	if face == nil then
		local resolved = false
		if Font ~= nil then
			for _, fam in ipairs(VN_FONT_FAMILIES) do
				local ok, created = pcall(function()
					return Font.new(fam, fontWeight, Enum.FontStyle.Normal)
				end)
				if ok and created then
					local applied = pcall(function()
						guiObj.FontFace = created
					end)
					if applied then
						resolved = created
						break
					end
				end
			end
		end
		NotoFontCache[wName] = resolved
		face = resolved
	elseif face then
		pcall(function()
			guiObj.FontFace = face
		end)
	end
end

function NavController.UI.New(className, properties, parent)
	local instance = Instance.new(className)
	for key, value in pairs(properties) do
		instance[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function NavController.UI.Button(text, size, color, parent, weightName)
	local button = NavController.UI.New("TextButton", {
		Size = size,
		BackgroundColor3 = color or Color3.fromRGB(45, 45, 55),
		BorderSizePixel = 0,
		Text = text,
		TextColor3 = Color3.fromRGB(235, 235, 240),
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutoButtonColor = true,
	}, parent)
	NavController.UI.ApplyFont(button, weightName or "Semibold")
	NavController.UI.New("UICorner", { CornerRadius = UDim.new(0, 6) }, button)
	NavController.UI.New("UIPadding", {
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 6),
	}, button)
	return button
end

function NavController:MountGui(gui)
	local mounted = false
	if type(gethui) == "function" then
		local ok, container = pcall(gethui)
		if ok and typeof(container) == "Instance" then
			local parentOk = pcall(function()
				gui.Parent = container
			end)
			mounted = parentOk and gui.Parent == container
		end
	end
	if not mounted then
		local ok = pcall(function()
			gui.Parent = CoreGui
		end)
		mounted = ok and gui.Parent == CoreGui
	end
	if not mounted then
		gui.Parent = self.LocalPlayer:WaitForChild("PlayerGui")
	end
end

function NavController:MakeDraggable(handle, panel)
	local dragging, dragInput, dragStart, startPos = false, nil, nil, nil
	self:Connect(handle.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = panel.Position
			handle:SetAttribute("WasDragged", false)
			local endedConn
			endedConn = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					dragging = false
					if endedConn then
						endedConn:Disconnect()
					end
				end
			end)
		end
	end)
	self:Connect(handle.InputChanged, function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			dragInput = input
		end
	end)
	self:Connect(UserInputService.InputChanged, function(input)
		if dragging and input == dragInput and dragStart then
			local delta = input.Position - dragStart
			if delta.Magnitude > 6 then
				handle:SetAttribute("WasDragged", true)
			end
			panel.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end)
end

function NavController:AddToggle(parent, text, order, id, getter, setter, activeColor)
	local button = self.UI.Button(text, UDim2.new(1, 0, 0, 34), nil, parent, "Semibold")
	button.LayoutOrder = order
	local onColor = activeColor or Color3.fromRGB(40, 120, 70)
	local function refresh()
		local on = getter()
		button.Text = text .. ": " .. (on and "ON" or "OFF")
		button.BackgroundColor3 = on and onColor or Color3.fromRGB(45, 45, 55)
	end
	if id then
		self.State.RefreshFns[id] = refresh
	end
	self:Connect(button.Activated, function()
		setter(not getter())
		refresh()
		if not (id and NON_PERSIST_TOGGLES[id]) then
			SettingsManager.Save(self)
		end
	end)
	refresh()
	return button
end

function NavController:AddStepper(parent, text, order, key, step, minValue, maxValue, decimals, targetTable)
	local row = self.UI.New("Frame", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = Color3.fromRGB(32, 32, 40),
		BorderSizePixel = 0,
		LayoutOrder = order,
	}, parent)
	self.UI.New("UICorner", { CornerRadius = UDim.new(0, 6) }, row)

	local titleLbl = self.UI.New("TextLabel", {
		Size = UDim2.new(1, -142, 1, 0),
		Position = UDim2.fromOffset(8, 0),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = Color3.fromRGB(200, 200, 210),
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, row)
	self.UI.ApplyFont(titleLbl, "Regular")

	local minus = self.UI.Button("-", UDim2.fromOffset(34, 28), nil, row, "Bold")
	minus.AnchorPoint = Vector2.new(1, 0.5)
	minus.Position = UDim2.new(1, -96, 0.5, 0)

	local valueLabel = self.UI.New("TextLabel", {
		Size = UDim2.fromOffset(50, 28),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -44, 0.5, 0),
		BackgroundTransparency = 1,
		TextColor3 = Color3.fromRGB(255, 255, 255),
		TextSize = 13,
	}, row)
	self.UI.ApplyFont(valueLabel, "Bold")

	local plus = self.UI.Button("+", UDim2.fromOffset(34, 28), nil, row, "Bold")
	plus.AnchorPoint = Vector2.new(1, 0.5)
	plus.Position = UDim2.new(1, -6, 0.5, 0)

	local tbl = targetTable or self.Config
	local function refresh()
		valueLabel.Text = string.format("%." .. decimals .. "f", tbl[key])
	end
	self.State.RefreshFns["Step_" .. tostring(order) .. "_" .. tostring(key)] = refresh
	local function adjust(direction)
		local factor = 10 ^ decimals
		local value = math.clamp(tbl[key] + step * direction, minValue, maxValue)
		tbl[key] = math.floor(value * factor + 0.5) / factor
		refresh()
		SettingsManager.Save(self)
	end

	self:Connect(minus.Activated, function() adjust(-1) end)
	self:Connect(plus.Activated, function() adjust(1) end)
	refresh()
	return row
end

local function isValidImageBytes(data)
	if type(data) ~= "string" or #data < 200 then
		return false
	end
	local b1, b2, b3, b4 = string.byte(data, 1, 4)
	if not b1 or not b2 then
		return false
	end
	-- JPEG (FF D8)
	if b1 == 0xFF and b2 == 0xD8 then
		return true
	end
	-- PNG (89 50 4E 47)
	if b1 == 0x89 and b2 == 0x50 and b3 == 0x4E and b4 == 0x47 then
		return true
	end
	-- GIF (47 49 46 38) or WEBP/RIFF (52 49 46 46)
	if (b1 == 0x47 and b2 == 0x49 and b3 == 0x46 and b4 == 0x38)
		or (b1 == 0x52 and b2 == 0x49 and b3 == 0x46 and b4 == 0x46)
	then
		return true
	end
	return false
end

local function fetchIconBytes(url)
	if type(url) ~= "string" or url == "" then
		return nil
	end
	local reqFn = (type(request) == "function" and request)
		or (type(http_request) == "function" and http_request)
		or (type(http) == "table" and type(http.request) == "function" and http.request)
	if reqFn then
		local okReq, res = pcall(reqFn, { Url = url, Method = "GET" })
		if okReq and type(res) == "table" and (res.StatusCode == nil or res.StatusCode == 200) and isValidImageBytes(res.Body) then
			return res.Body
		end
	end
	local okGet, body = pcall(function()
		return game:HttpGet(url)
	end)
	if okGet and isValidImageBytes(body) then
		return body
	end
	return nil
end

function NavController:ResolveMiniIcon()
	if type(MINI_ICON_ASSET) == "string" and MINI_ICON_ASSET ~= "" then
		if string.find(MINI_ICON_ASSET, "rbxassetid://", 1, true) then
			return MINI_ICON_ASSET
		end
		local digits = string.gsub(MINI_ICON_ASSET, "%D+", "")
		return "rbxassetid://" .. digits
	end

	local getAsset = (type(getcustomasset) == "function" and getcustomasset)
		or (type(getsynasset) == "function" and getsynasset)
	if not getAsset or type(writefile) ~= "function" or type(isfile) ~= "function" then
		return nil
	end

	local ok, result = pcall(function()
		local hasValidCache = false
		if isfile(MINI_ICON_FILE) then
			if type(readfile) == "function" then
				local okR, cached = pcall(readfile, MINI_ICON_FILE)
				hasValidCache = okR and isValidImageBytes(cached)
			else
				hasValidCache = true
			end
		end
		if not hasValidCache then
			local data = fetchIconBytes(MINI_ICON_URL) or fetchIconBytes(MINI_ICON_FALLBACK_URL)
			if not data then
				return nil
			end
			writefile(MINI_ICON_FILE, data)
		end
		return getAsset(MINI_ICON_FILE)
	end)

	if ok and type(result) == "string" and result ~= "" then
		return result
	end
	return nil
end

function NavController:AttachLedBorder(target, thickness)
	if not target then
		return nil
	end
	local oldStroke = target:FindFirstChildOfClass("UIStroke")
	if oldStroke then
		oldStroke:Destroy()
	end

	local stroke = self.UI.New("UIStroke", {
		Color = Color3.fromRGB(255, 255, 255),
		Thickness = thickness or 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, target)

	local grad = self.UI.New("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 25, 45)),
			ColorSequenceKeypoint.new(0.42, Color3.fromRGB(255, 55, 75)),
			ColorSequenceKeypoint.new(0.50, Color3.fromRGB(220, 240, 255)),
			ColorSequenceKeypoint.new(0.58, Color3.fromRGB(15, 165, 255)),
			ColorSequenceKeypoint.new(1.00, Color3.fromRGB(0, 120, 255)),
		}),
		Rotation = 0,
	}, stroke)

	table.insert(self.State.LedGradients, {
		Target = target,
		Gradient = grad,
	})
	return stroke
end

function NavController:BuildUI()
	local state = self.State
	local gui = self.UI.New("ScreenGui", {
		Name = "NavControllerGui",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 999,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	state.Gui = gui

	local miniBtn = self.UI.New("ImageButton", {
		Name = "MiniBtn",
		Size = UDim2.fromOffset(50, 50),
		Position = UDim2.fromOffset(14, 140),
		BackgroundColor3 = Color3.fromRGB(12, 12, 16),
		BorderSizePixel = 0,
		ClipsDescendants = false,
		Image = "",
		ScaleType = Enum.ScaleType.Crop,
		AutoButtonColor = true,
		Visible = false,
	}, gui)
	self.UI.New("UICorner", { CornerRadius = UDim.new(0, 12) }, miniBtn)
	self:AttachLedBorder(miniBtn, 2.5)

	local fallbackText = self.UI.New("TextLabel", {
		Name = "FallbackText",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "ZxT",
		TextColor3 = Color3.fromRGB(255, 255, 255),
		TextSize = 13,
		Font = Enum.Font.SourceSansBold,
	}, miniBtn)

	task.spawn(function()
		local asset = self:ResolveMiniIcon()
		if asset and miniBtn and miniBtn.Parent then
			miniBtn.Image = asset
			fallbackText.Visible = false
		end
	end)

	local panel = self.UI.New("Frame", {
		Name = "Panel",
		Size = UDim2.fromOffset(315, 450),
		Position = UDim2.fromOffset(20, 75),
		BackgroundColor3 = Color3.fromRGB(20, 20, 26),
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, gui)
	self.UI.New("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
	self:AttachLedBorder(panel, 1.8)
	state.Panel = panel

	local titleBar = self.UI.New("Frame", {
		Name = "TitleBar",
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundColor3 = Color3.fromRGB(14, 14, 18),
		BorderSizePixel = 0,
	}, panel)

	local titleLbl = self.UI.New("TextLabel", {
		Size = UDim2.new(1, -85, 1, 0),
		Position = UDim2.fromOffset(10, 0),
		BackgroundTransparency = 1,
		Text = "ZAIBEOCUTO x TRAIANIMEIRL v6.05",
		TextColor3 = Color3.fromRGB(235, 180, 50),
		TextSize = 12,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, titleBar)
	self.UI.ApplyFont(titleLbl, "Bold")

	local minBtn = self.UI.Button("-", UDim2.fromOffset(30, 26), Color3.fromRGB(60, 60, 75), titleBar, "Bold")
	minBtn.AnchorPoint = Vector2.new(1, 0.5)
	minBtn.Position = UDim2.new(1, -40, 0.5, 0)

	local closeBtn = self.UI.Button("X", UDim2.fromOffset(30, 26), Color3.fromRGB(150, 45, 45), titleBar, "Bold")
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -6, 0.5, 0)

	state.StatusLabel = self.UI.New("TextLabel", {
		Name = "Status",
		Size = UDim2.new(1, -16, 0, 86),
		Position = UDim2.fromOffset(8, 40),
		BackgroundColor3 = Color3.fromRGB(12, 12, 16),
		BorderSizePixel = 0,
		Text = "",
		TextColor3 = Color3.fromRGB(150, 230, 170),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
	}, panel)
	self.UI.ApplyFont(state.StatusLabel, "Regular")
	self.UI.New("UICorner", { CornerRadius = UDim.new(0, 6) }, state.StatusLabel)
	self.UI.New("UIPadding", {
		PaddingTop = UDim.new(0, 5),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 8),
	}, state.StatusLabel)

	local content = self.UI.New("ScrollingFrame", {
		Name = "Content",
		Size = UDim2.new(1, 0, 1, -130),
		Position = UDim2.fromOffset(0, 130),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, panel)
	state.Content = content

	self.UI.New("UIPadding", {
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 10),
	}, content)
	self.UI.New("UIListLayout", {
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, content)

	-- KHU VUC AUTO RAID / DUNGEON (All-in-One)
	self:AddToggle(content, "AUTO RAID / DUNGEON", 1, "AutoRaid",
		function() return RaidController.Config.Enabled end,
		function(v) self:SetAutoRaid(v) end,
		Color3.fromRGB(145, 75, 35)
	)

	local diffBox = self.UI.New("Frame", {
		Size = UDim2.new(1, 0, 0, 56),
		BackgroundColor3 = Color3.fromRGB(28, 28, 36),
		BorderSizePixel = 0,
		LayoutOrder = 2,
	}, content)
	self.UI.New("UICorner", { CornerRadius = UDim.new(0, 6) }, diffBox)

	local diffTitle = self.UI.New("TextLabel", {
		Size = UDim2.new(1, -16, 0, 18),
		Position = UDim2.fromOffset(8, 3),
		BackgroundTransparency = 1,
		Text = _vn("Ch~E1~BB~8Dn ~C4~91~E1~BB~99 kh~C3~B3 Raid: ") .. RaidController.Config.Difficulty,
		TextColor3 = Color3.fromRGB(220, 220, 235),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Left,
	}, diffBox)
	self.UI.ApplyFont(diffTitle, "Semibold")

	local diffRow = self.UI.New("Frame", {
		Size = UDim2.new(1, -12, 0, 28),
		Position = UDim2.fromOffset(6, 23),
		BackgroundTransparency = 1,
	}, diffBox)
	self.UI.New("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, diffRow)

	local diffButtons = {}
	local function refreshDiffButtons()
		diffTitle.Text = _vn("Ch~E1~BB~8Dn ~C4~91~E1~BB~99 kh~C3~B3 Raid: ") .. RaidController.Config.Difficulty
		for _, entry in ipairs(diffButtons) do
			local selected = (RaidController.Config.Difficulty == entry.Diff)
			entry.Btn.BackgroundColor3 = selected and Color3.fromRGB(115, 65, 165) or Color3.fromRGB(40, 40, 52)
			entry.Btn.TextColor3 = selected and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(185, 185, 200)
		end
	end

	self.State.RefreshFns.RaidDifficulty = refreshDiffButtons
	for idx, diffName in ipairs(RAID_DIFFICULTIES) do
		local btn = self.UI.Button(diffName, UDim2.new(0.32, 0, 1, 0), Color3.fromRGB(40, 40, 52), diffRow, "Bold")
		btn.LayoutOrder = idx
		table.insert(diffButtons, { Diff = diffName, Btn = btn })
		self:Connect(btn.Activated, function()
			RaidController.Config.Difficulty = diffName
			RaidController.State.NextVoteAt = 0
			RaidController.State.Voting = false
			refreshDiffButtons()
			SettingsManager.Save(self)
		end)
	end
	refreshDiffButtons()

	self:AddToggle(content, _vn("Raid Safe Mode (Bay cao ~C4~91~C3~A1nh t~E1~BB~AB xa)"), 3, "RaidSafeMode",
		function() return RaidController.Config.SafeLeechMode end,
		function(v)
			RaidController.Config.SafeLeechMode = v
		end
	)
	self:AddStepper(content, _vn("~C4~90~E1~BB~99 cao Raid Safe"), 4, "SafeHeight", 5, 40, 200, 0, RaidController.Config)
	self:AddStepper(content, _vn("Nh~E1~BB~8Bp ~C4~91~E1~BA~A3o Raid (s)"), 5, "HopInterval", 0.05, 0.05, 1.5, 2, RaidController.Config)
	self:AddStepper(content, _vn("Ng~C6~B0~E1~BB~A1ng Y Raid"), 6, "ArenaMinY", 500, 500, 10000, 0, RaidController.Config)

	-- KHU VUC AUTO FARM BOSS (9 Boss Sea/World/Event)
	self:AddToggle(content, "AUTO FARM BOSS", 7, "AutoBoss",
		function() return BossController.Config.Enabled end,
		function(v) self:SetAutoBoss(v) end,
		Color3.fromRGB(165, 45, 65)
	)

	local bossPickerOpen = false
	local bossPickerBtn = self.UI.Button(
		_vn("Ch~E1~BB~8Dn Boss: ") .. string.format(_vn("T~E1~BA~A5t c~E1~BA~A3 (%d/%d)"), #BOSS_TARGETS, #BOSS_TARGETS) .. " [v]",
		UDim2.new(1, 0, 0, 34),
		Color3.fromRGB(70, 42, 65),
		content
	)
	bossPickerBtn.LayoutOrder = 8

	local bossListFrame = self.UI.New("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(26, 24, 34),
		BorderSizePixel = 0,
		LayoutOrder = 9,
		Visible = false,
	}, content)
	self.UI.New("UICorner", { CornerRadius = UDim.new(0, 6) }, bossListFrame)
	self.UI.New("UIPadding", {
		PaddingTop = UDim.new(0, 5),
		PaddingBottom = UDim.new(0, 5),
		PaddingLeft = UDim.new(0, 5),
		PaddingRight = UDim.new(0, 5),
	}, bossListFrame)
	self.UI.New("UIListLayout", {
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, bossListFrame)

	local bossAllBtn = self.UI.Button(_vn("B~E1~BB~8F ch~E1~BB~8Dn t~E1~BA~A5t c~E1~BA~A3"), UDim2.new(1, 0, 0, 28), Color3.fromRGB(55, 60, 88), bossListFrame, "Bold")
	bossAllBtn.LayoutOrder = 1

	local bossRowBtns = {}
	local function refreshBossPickerUI()
		local selCount = BossController.GetSelectedCount()
		local singleName = nil
		if selCount == 1 then
			for _, def in ipairs(BOSS_TARGETS) do
				if BossController.Config.Selected[def.Name] then
					singleName = def.Name
					break
				end
			end
		end
		local summary
		if selCount == #BOSS_TARGETS then
			summary = string.format(_vn("T~E1~BA~A5t c~E1~BA~A3 (%d/%d)"), #BOSS_TARGETS, #BOSS_TARGETS)
		elseif selCount == 0 then
			summary = _vn("Ch~C6~B0a ch~E1~BB~8Dn Boss")
		elseif singleName then
			summary = singleName
		else
			summary = string.format(_vn("~C4~90~C3~A3 ch~E1~BB~8Dn %d/%d"), selCount, #BOSS_TARGETS)
		end
		if not BossController.Config.Enabled then
			local now = os.clock()
			local scanGap = bossPickerOpen and 1.2 or 2.5
			if (now - (BossController.State.LastPickerAutoScan or -10)) >= scanGap then
				BossController.State.LastPickerAutoScan = now
				local _, root = self:GetCharacterRoot()
				BossController.ScanBosses(self, root, true)
			end
		end
		local liveBossNames = {}
		for _, def in ipairs(BOSS_TARGETS) do
			if BossController.State.LiveMap[def.Name] == true then
				table.insert(liveBossNames, def.Name)
			end
		end
		if BossController.State.UnknownLiveNames then
			for _, uName in ipairs(BossController.State.UnknownLiveNames) do
				table.insert(liveBossNames, uName)
			end
		end
		local liveBadge = ""
		if #liveBossNames == 1 then
			liveBadge = " | LIVE: " .. liveBossNames[1]
		elseif #liveBossNames > 1 then
			liveBadge = string.format(" | %d LIVE", #liveBossNames)
		end
		bossPickerBtn.Text = _vn("Ch~E1~BB~8Dn Boss: ") .. summary .. liveBadge .. (bossPickerOpen and " [^]" or " [v]")
		bossAllBtn.Text = (selCount == #BOSS_TARGETS) and _vn("B~E1~BB~8F ch~E1~BB~8Dn t~E1~BA~A5t c~E1~BA~A3") or string.format(_vn("Ch~E1~BB~8Dn t~E1~BA~A5t c~E1~BA~A3 %d Boss"), #BOSS_TARGETS)

		if not bossPickerOpen then
			return
		end
		local dkInfo = BossController.State.CachedTimerInfo
		for _, entry in ipairs(bossRowBtns) do
			local on = BossController.Config.Selected[entry.Name] == true
			local live = BossController.State.LiveMap[entry.Name] == true
			local liveTag = live and " [LIVE]" or ""
			if not live and entry.Name == "Depth King" and dkInfo and dkInfo.DKText and dkInfo.DKText ~= "--:--" then
				liveTag = " [" .. dkInfo.DKText .. "]"
			end
			entry.Btn.Text = (on and "[ON] " or "[OFF] ") .. entry.Name .. liveTag
			if on and live then
				entry.Btn.BackgroundColor3 = Color3.fromRGB(45, 135, 80)
			elseif live then
				entry.Btn.BackgroundColor3 = Color3.fromRGB(38, 100, 125)
			elseif on then
				entry.Btn.BackgroundColor3 = Color3.fromRGB(130, 48, 68)
			else
				entry.Btn.BackgroundColor3 = Color3.fromRGB(42, 42, 52)
			end
		end
	end
	BossController.State.RefreshPickerFn = refreshBossPickerUI

	self:Connect(bossPickerBtn.Activated, function()
		bossPickerOpen = not bossPickerOpen
		bossListFrame.Visible = bossPickerOpen
		if bossPickerOpen then
			local _, root = self:GetCharacterRoot()
			BossController.ScanBosses(self, root, true)
		end
		refreshBossPickerUI()
	end)

	self:Connect(bossAllBtn.Activated, function()
		local allOn = (BossController.GetSelectedCount() == #BOSS_TARGETS)
		for _, def in ipairs(BOSS_TARGETS) do
			BossController.Config.Selected[def.Name] = not allOn
		end
		BossController.State.LastScanAt = -10
		refreshBossPickerUI()
		SettingsManager.Save(self)
	end)

	for idx, def in ipairs(BOSS_TARGETS) do
		local rowBtn = self.UI.Button("[ON] " .. def.Name, UDim2.new(1, 0, 0, 28), Color3.fromRGB(130, 48, 68), bossListFrame, "Semibold")
		rowBtn.LayoutOrder = idx + 1
		rowBtn.TextXAlignment = Enum.TextXAlignment.Left
		table.insert(bossRowBtns, { Name = def.Name, Btn = rowBtn })
		self:Connect(rowBtn.Activated, function()
			BossController.Config.Selected[def.Name] = not BossController.Config.Selected[def.Name]
			BossController.State.LastScanAt = -10
			refreshBossPickerUI()
			SettingsManager.Save(self)
		end)
	end
	refreshBossPickerUI()

	self:AddToggle(content, _vn("S~C4~83n Boss l~E1~BA~A1 (>400k HP)"), 10, "BossHuntHighHP",
		function() return BossController.Config.HuntHighHP end,
		function(v)
			BossController.Config.HuntHighHP = v
			BossController.State.LastScanAt = -10
			refreshBossPickerUI()
		end,
		Color3.fromRGB(130, 55, 135)
	)

	self:AddToggle(content, _vn("Sau Depth King -> T~E1~BB~B1 t~C3~ACm & TP t~E1~BB~9Bi R~C6~B0~C6~A1ng"), 11, "BossTpGateAfterDepthKing",
		function() return BossController.Config.TpGateAfterDepthKing end,
		function(v)
			BossController.Config.TpGateAfterDepthKing = v
			if not v then
				BossController.State.GateTpPending = false
				BossController.State.GateTpTargetCf = nil
				BossController.State.GateTpTargetPart = nil
				BossController.State.GateTpTargetIsChest = false
				BossController.State.DepthChestSeekUntil = 0
			end
		end,
		Color3.fromRGB(45, 135, 95)
	)

	local tpChestNowBtn = self.UI.Button(_vn("TP ngay t~E1~BB~9Bi R~C6~B0~C6~A1ng / Gate (Qu~C3~A9t ~C4~91~E1~BB~99ng)"), UDim2.new(1, 0, 0, 32), Color3.fromRGB(42, 95, 120), content, "Semibold")
	tpChestNowBtn.LayoutOrder = 12
	self:Connect(tpChestNowBtn.Activated, function()
		local char, root = self:GetCharacterRoot()
		if not char or not root then
			return
		end
		local targetCf, targetLabel, targetPart, isChest = BossController.FindGateOfBehemothLanding(char, root.Position)
		if targetCf then
			TeleportManager.InstantToCFrame(root, targetCf, targetLabel or "Depth Chest")
			task.delay(0.15, function()
				if not self.State.Stopped and root and root.Parent and (targetCf.Position - root.Position).Magnitude > 8 then
					TeleportManager.InstantToCFrame(root, targetCf, targetLabel or "Depth Chest")
				end
			end)
			if isChest and targetPart and targetPart.Parent then
				BossController.TouchChestPart(root, targetPart)
			end
			BossController.State.SafeSeaHoverPos = nil
			tpChestNowBtn.Text = string.format(_vn("~C4~90ang TP t~E1~BB~9Bi: %s"), tostring(targetLabel or "Chest"))
		else
			tpChestNowBtn.Text = _vn("Ch~C6~B0a th~E1~BA~A5y R~C6~B0~C6~A1ng / Gate (Th~E1~BB~AD l~E1~BA~A1i)")
		end
		task.delay(2.5, function()
			if tpChestNowBtn and tpChestNowBtn.Parent then
				tpChestNowBtn.Text = _vn("TP ngay t~E1~BB~9Bi R~C6~B0~C6~A1ng / Gate (Qu~C3~A9t ~C4~91~E1~BB~99ng)")
			end
		end)
	end)

	self:AddStepper(content, _vn("~C4~90~E1~BB~99 cao ~C4~91~C3~A1nh Boss (Ch~E1~BB~91ng r~E1~BB~9Bt bi~E1~BB~83n)"), 13, "HoverHeight", 5, 20, 140, 0, BossController.Config)

	self:AddToggle(content, _vn("Auto Server Hop (~C4~90~E1~BB~95i SV t~C3~ACm Boss)"), 14, "BossAutoHop",
		function() return BossController.Config.AutoServerHop end,
		function(v)
			BossController.Config.AutoServerHop = v
			BossController.State.NoBossSince = 0
			BossController.State.MidWaitScanned = false
			BossController.State.PreHopScanned = false
			BossController.State.HoldZeroSince = 0
			BossController.State.NextHopRetryAt = 0
			if not v then
				BossController.State.Hopping = false
				BossController.ClearHopResume()
			end
		end,
		Color3.fromRGB(185, 110, 30)
	)
	self:AddStepper(content, _vn("Gi~E1~BB~AF SV n~E1~BA~BFu Boss s~E1~BA~AFp ra (ph~C3~BAt)"), 15, "HoldSoonMinutes", 1, 0, 20, 0, BossController.Config)

	-- KHU VUC AUTO QUEST & FARM (Sieu gon - Tich hop ngam Fast M1 + Hitbox + Keo Aggro)
	self:AddToggle(content, "AUTO QUEST + FARM", 16, "AutoQuestFarm",
		function() return self.Config.AutoQuestFarm end,
		function(v) self:SetAutoQuestFarm(v) end
	)
	self:AddToggle(content, _vn("AUTO QUA SEA 2 (~C4~90~E1~BB~A7 Lv.2250)"), 17, "AutoSea2",
		function() return Sea2Controller.Config.Enabled end,
		function(v) self:SetAutoSea2(v) end,
		Color3.fromRGB(35, 115, 175)
	)
	self:AddToggle(content, _vn("AUTO QUA SEA 3 (~C4~90~E1~BB~A7 Lv.4000)"), 18, "AutoSea3",
		function() return Sea3Controller.Config.Enabled end,
		function(v) self:SetAutoSea3(v) end,
		Color3.fromRGB(25, 135, 145)
	)
	self:AddToggle(content, "Auto Farm (Top Hover)", 18, "Enabled",
		function() return self.Config.Enabled end,
		function(v) self:SetEnabled(v) end
	)
	self:AddToggle(content, "Auto Skill (Z/X/C/V)", 19, "CycleAbilities",
		function() return self.Config.CycleAbilities end,
		function(v)
			self.Config.CycleAbilities = v
			if v then
				table.clear(ActionDispatcher.State.SkillSlotCache)
				ActionDispatcher.State.LastSkillSlotScan = -10
				ActionDispatcher.State.SkillCacheBypassUntil = 0
				ActionDispatcher.State.SkillBusy = false
				ActionDispatcher.State.M1Count = ActionDispatcher.Config.M1PerSkill
			end
		end
	)

	local weaponModeBtn = self.UI.Button(
		_vn("V~C5~A9 kh~C3~AD: ") .. self.WeaponModeLabels[ActionDispatcher.Config.WeaponMode],
		UDim2.new(1, 0, 0, 34),
		Color3.fromRGB(55, 65, 95),
		content
	)
	weaponModeBtn.LayoutOrder = 20
	self.State.RefreshFns.WeaponMode = function()
		weaponModeBtn.Text = _vn("V~C5~A9 kh~C3~AD: ") .. self.WeaponModeLabels[ActionDispatcher.Config.WeaponMode]
	end
	self:Connect(weaponModeBtn.Activated, function()
		local idx = table.find(self.WeaponModes, ActionDispatcher.Config.WeaponMode) or 1
		local nextMode = self.WeaponModes[(idx % #self.WeaponModes) + 1]
		ActionDispatcher.Config.WeaponMode = nextMode
		ActionDispatcher.InvalidateCache()
		ActionDispatcher.EnsureEquipped(self.LocalPlayer, self.LocalPlayer.Character)
		weaponModeBtn.Text = _vn("V~C5~A9 kh~C3~AD: ") .. self.WeaponModeLabels[nextMode]
		SettingsManager.Save(self)
	end)

	self:AddStepper(content, _vn("T~E1~BB~91c ~C4~91~E1~BB~99 ~C4~91~C3~A1nh (s)"), 21, "FastCooldown", 0.01, 0.05, 0.25, 2, ActionDispatcher.Config)
	self:AddStepper(content, _vn("Nh~E1~BB~8Bp ~C4~91~E1~BA~A3o qu~C3~A1i (s)"), 22, "HopInterval", 0.05, 0.05, 2.0, 2)

	-- KHU VUC HAKI, STATS & HIEU NANG
	self:AddToggle(content, "Auto Buso Haki", 23, "AutoAuraA",
		function() return self.Config.AutoAuraA end,
		function(v)
			self.Config.AutoAuraA = v
			StatusSync.ResetAuraLocks("Buso")
			if v then
				StatusSync.SyncAurasStep(self.LocalPlayer, self.Config)
			end
		end
	)
	self:AddToggle(content, "Auto Ken Haki", 24, "AutoAuraB",
		function() return self.Config.AutoAuraB end,
		function(v)
			self.Config.AutoAuraB = v
			StatusSync.AutoKenEnabled = (v == true)
			StatusSync.ResetAuraLocks("Ken")
			if v then
				StatusSync.SyncAurasStep(self.LocalPlayer, self.Config)
			end
		end
	)
	self:AddToggle(content, "Auto Stats +10", 25, "AutoAllocate",
		function() return self.Config.AutoAllocate end,
		function(v) self.Config.AutoAllocate = v end
	)

	local statBtn = self.UI.Button(_vn("Ch~E1~BB~89 s~E1~BB~91 c~E1~BB~99ng: ") .. self.Config.SelectedStat, UDim2.new(1, 0, 0, 34), nil, content)
	statBtn.LayoutOrder = 26
	self.State.RefreshFns.SelectedStat = function()
		statBtn.Text = _vn("Ch~E1~BB~89 s~E1~BB~91 c~E1~BB~99ng: ") .. self.Config.SelectedStat
	end
	self:Connect(statBtn.Activated, function()
		local idx = table.find(self.StatOptions, self.Config.SelectedStat) or 1
		self.Config.SelectedStat = self.StatOptions[(idx % #self.StatOptions) + 1]
		statBtn.Text = _vn("Ch~E1~BB~89 s~E1~BB~91 c~E1~BB~99ng: ") .. self.Config.SelectedStat
		SettingsManager.Save(self)
	end)

	self:AddToggle(content, _vn("Fast Mode (Gi~E1~BA~A3m lag / T~E1~BA~AFt hi~E1~BB~87u ~E1~BB~A9ng)"), 27, "FastMode",
		function() return FastModeController.Enabled end,
		function(v) FastModeController.SetEnabled(v, false) end,
		Color3.fromRGB(35, 115, 130)
	)

	self:Connect(minBtn.Activated, function()
		panel.Visible = false
		miniBtn.Visible = true
	end)
	self:Connect(miniBtn.Activated, function()
		if miniBtn:GetAttribute("WasDragged") == true then
			miniBtn:SetAttribute("WasDragged", false)
			return
		end
		miniBtn.Visible = false
		panel.Visible = true
	end)
	self:Connect(closeBtn.Activated, function()
		self:Stop()
	end)

	self:MakeDraggable(titleBar, panel)
	self:MakeDraggable(miniBtn, miniBtn)
	self:MountGui(gui)
end

function NavController:OnHeartbeat(dt)
	local state = self.State
	local config = self.Config
	if state.Stopped then
		return
	end

	if #state.LedGradients > 0 then
		state.LedTimer = state.LedTimer + dt
		if state.LedTimer >= LED_STEP then
			state.LedAngle = (state.LedAngle + state.LedTimer * LED_SPEED) % 360
			state.LedTimer = 0
			for _, item in ipairs(state.LedGradients) do
				if item.Target and item.Target.Parent and item.Target.Visible and item.Gradient and item.Gradient.Parent then
					item.Gradient.Rotation = state.LedAngle
				end
			end
		end
	end

	state.StatusTimer = state.StatusTimer + dt
	if state.StatusTimer >= config.StatusInterval then
		state.StatusTimer = 0
		self:UpdateStatus()
	end

	local character, root = self:GetCharacterRoot()
	if not character or not root then
		return
	end

	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		if TeleportManager.State.Active then
			TeleportManager.Cancel()
		end
		if RaidController.Config.Enabled then
			RaidController.Step(self, dt, character, root)
		elseif BossController.Config.Enabled then
			BossController.Step(self, dt, character, root)
		elseif Sea3Controller.IsActive(self.LocalPlayer) then
			Sea3Controller.Step(self, dt, character, root)
		elseif Sea2Controller.IsActive(self.LocalPlayer) then
			Sea2Controller.Step(self, dt, character, root)
		end
		return
	end

	if RaidController.Config.Enabled and RaidController.IsInDungeonArena(root) and TeleportManager.State.Active then
		TeleportManager.Cancel()
	end

	if TeleportManager.Update(dt, root) then
		if config.AutoQuestFarm and not TeleportManager.State.IsResume then
			local _, liveMobName = QuestManager.Step(self.LocalPlayer, root, true, self)
			local liveClean = string.lower(stripLevelTag(liveMobName))
			if state.TravelMobKey ~= "" and liveClean ~= "" and liveClean ~= state.TravelMobKey then
				state.TravelMobKey = ""
				TeleportManager.Cancel()
			elseif liveMobName and TeleportManager.State.Phase == "GLIDE" then
				local foundDuringTp = self:GetMatchingMobs(liveMobName)
				if #foundDuringTp > 0 and foundDuringTp[1].Dist and foundDuringTp[1].Dist <= 120 then
					state.TravelMobKey = ""
					TeleportManager.Cancel()
				else
					return
				end
			else
				return
			end
		else
			return
		end
	end

	if RaidController.Config.Enabled then
		RaidController.Step(self, dt, character, root)
		return
	end

	if BossController.Config.Enabled then
		BossController.Step(self, dt, character, root)
		return
	end

	if Sea3Controller.IsActive(self.LocalPlayer) then
		Sea3Controller.Step(self, dt, character, root)
		return
	end

	if Sea2Controller.IsActive(self.LocalPlayer) then
		Sea2Controller.Step(self, dt, character, root)
		return
	end

	local desiredMobName = nil
	if config.AutoQuestFarm then
		local blockCombat, mobName = QuestManager.Step(self.LocalPlayer, root, true, self)
		desiredMobName = mobName
		if blockCombat then
			return
		end
	end

	if not config.Enabled then
		if config.AutoQuestFarm then
			QuestManager.State.Stage = "AutoFarm:OFF"
		end
		return
	end

	local now = os.clock()
	local attackReach = math.max(config.AttackRange, config.HeightOffset + 18)
	if config.AutoQuestFarm and state.Target and not self:DoesModelMatchQuest(state.Target, desiredMobName) then
		state.Target = nil
		state.HitCurrentTarget = false
		state.Distance = 0
		ActionDispatcher.ClearAimLock()
	end

	local isCastingSkill = ActionDispatcher.State.SkillBusy
		or (now < ActionDispatcher.State.AimLockUntil)
		or (now < ActionDispatcher.State.LockTargetUntil)
	local targetLocked = isCastingSkill
		and state.Target ~= nil
		and self:IsValidNpc(state.Target)

	local allMatching = nil
	if targetLocked then
		allMatching = self:GetMatchingMobs(desiredMobName)
		state.CandidateCount = #allMatching
		local lockedRoot = self:GetMobRoot(state.Target)
		state.Distance = lockedRoot and (lockedRoot.Position - root.Position).Magnitude or 0
	else
		state.HopTimer = state.HopTimer + dt
		local canAdvance = (state.HopTimer >= config.HopInterval)
			and (state.Distance <= attackReach)
			and (state.HitCurrentTarget or state.HopTimer >= 0.35)

		local prevTarget = state.Target
		if canAdvance or not state.Target or not self:IsValidNpc(state.Target) then
			if canAdvance then
				state.HopTimer = 0
			end
			state.Target, state.Distance, allMatching = self:SelectHopTarget(desiredMobName, canAdvance)
			if state.Target ~= prevTarget then
				state.HitCurrentTarget = false
			end
		else
			allMatching = self:GetMatchingMobs(desiredMobName)
			state.CandidateCount = #allMatching
		end
	end

	local target = state.Target
	local targetRoot = (target and self:IsValidNpc(target)) and self:GetMobRoot(target) or nil
	if target and targetRoot then
		state.NoMobSince = 0
		local cleanName = string.lower(stripLevelTag(target.Name))
		state.LastMobPos = targetRoot.Position
		state.LastMobName = cleanName
		state.WaitSpotIsNpc = false
		if cleanName ~= "" then
			state.SpawnPointCache[cleanName] = CFrame.new(targetRoot.Position)
		end

		if allMatching then
			HitboxExpander.Apply(allMatching, true, config.HitboxSize)
		end

		local hoverPos = targetRoot.Position + Vector3.new(0, config.HeightOffset, 0)
		local goal
		if isCastingSkill and (targetRoot.Position - hoverPos).Magnitude > 0.05 then
			goal = safeHoverLookAt(hoverPos, targetRoot.Position)
		else
			goal = CFrame.new(hoverPos) * CFrame.Angles(math.rad(-90), 0, 0)
		end

		state.LastFarmCFrame = goal
		state.LastFarmLabel = stripLevelTag(target.Name)

		local distToGoal = (goal.Position - root.Position).Magnitude
		local wasFightingHere = state.CombatAnchorCf ~= nil
			and now < (state.CombatAnchorUntil or 0)
			and (goal.Position - state.CombatAnchorCf.Position).Magnitude <= 85

		if distToGoal > TeleportManager.Config.InstantTpMinDist and not wasFightingHere then
			state.CombatAnchorCf = nil
			state.CombatAnchorUntil = 0
			state.TravelMobKey = cleanName
			QuestManager.State.Stage = "SafeTP->Mob"
			TeleportManager.ToCFrame(goal, stripLevelTag(target.Name), false)
			return
		elseif wasFightingHere and distToGoal > 45 then
			-- Instant anti-fling snapback: skill/knockback launched us out to sea while fighting this mob!
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = goal
			state.CombatAnchorCf = goal
			state.CombatAnchorUntil = now + 0.50
		elseif distToGoal > 35 then
			TeleportManager.StepShortMove(dt, root, goal)
			state.CombatAnchorCf = goal
			state.CombatAnchorUntil = now + 0.50
		else
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			local alpha = 1 - (1 - math.clamp(config.SmoothAlpha, 0.01, 1)) ^ (dt * 60)
			root.CFrame = root.CFrame:Lerp(goal, math.clamp(alpha, 0, 1))
			state.CombatAnchorCf = goal
			state.CombatAnchorUntil = now + 0.50
		end

		state.Distance = (targetRoot.Position - root.Position).Magnitude

		if isCastingSkill then
			QuestManager.State.Stage = "SkillAimLock"
		elseif distToGoal > 35 then
			QuestManager.State.Stage = "FastFly->Mob"
		else
			QuestManager.State.Stage = "HopAttack"
		end

		if state.Distance <= attackReach then
			local fired = ActionDispatcher.StepAction(
				self.LocalPlayer,
				character,
				targetRoot.Position,
				true,
				config.CycleAbilities,
				true,
				root.Position,
				targetRoot
			)
			if fired then
				state.HitCurrentTarget = true
			end
		end
	else
		state.Distance = 0
		state.HitCurrentTarget = false
		if state.NoMobSince == 0 then
			state.NoMobSince = now
		end

		local desiredClean = string.lower(stripLevelTag(desiredMobName))
		if config.AutoQuestFarm and desiredClean ~= "" and state.LastMobName ~= desiredClean then
			state.LastMobPos = nil
			state.LastMobName = ""
			state.LastFarmCFrame = nil
			state.WaitSpotIsNpc = false
			state.LastNpcSeekAt = -10
		end

		if config.AutoQuestFarm and not state.LastMobPos then
			if (now - state.LastNpcSeekAt) >= 1.5 and not TeleportManager.State.Active then
				state.LastNpcSeekAt = now
				local waitCf, waitLabel, isNpcSpot = self:FindMobWaitCFrame(desiredMobName, QuestManager.State.CurrentQuest, QuestManager.State.LastKnownLevel)
				if waitCf then
					state.LastMobPos = waitCf.Position
					state.LastMobName = desiredClean
					state.WaitSpotIsNpc = (isNpcSpot == true)
					local hoverCf = CFrame.new(waitCf.Position + Vector3.new(0, config.SafeHoverOffset, 0)) * CFrame.Angles(math.rad(-90), 0, 0)
					state.LastFarmCFrame = hoverCf
					state.LastFarmLabel = waitLabel or "Spawn"
					if (hoverCf.Position - root.Position).Magnitude > 60 then
						state.TravelMobKey = desiredClean
						QuestManager.State.Stage = "FastFly->Island"
						TeleportManager.ToCFrame(hoverCf, waitLabel or "Spawn", false)
						return
					end
				end
			end
		elseif config.AutoQuestFarm and state.WaitSpotIsNpc and not TeleportManager.State.Active then
			-- Once arrived near the Quest NPC, re-check for newly streamed-in mob models so we glide directly onto the mob cluster!
			if (now - (state.LastWaitRefineAt or -10)) >= 2.0 then
				state.LastWaitRefineAt = now
				local mobCf, mobLabel = self:FindStreamedOutMobCFrame(desiredMobName)
				if mobCf then
					state.LastMobPos = mobCf.Position
					state.WaitSpotIsNpc = false
					if desiredClean ~= "" then
						state.SpawnPointCache[desiredClean] = mobCf
					end
					local hoverCf = CFrame.new(mobCf.Position + Vector3.new(0, config.SafeHoverOffset, 0)) * CFrame.Angles(math.rad(-90), 0, 0)
					state.LastFarmCFrame = hoverCf
					state.LastFarmLabel = mobLabel or "MobSpot"
					if (hoverCf.Position - root.Position).Magnitude > 60 then
						state.TravelMobKey = desiredClean
						QuestManager.State.Stage = "FastFly->Mob"
						TeleportManager.ToCFrame(hoverCf, mobLabel or "MobSpot", false)
						return
					end
				end
			end
		elseif config.AutoQuestFarm and state.LastMobPos and not TeleportManager.State.Active then
			-- Wide-island recovery: if stuck at 0 mob for >= 6s at an old LastMobPos, re-scan ReplicatedStorage/Workspace for mobs on the other side of the island
			local waitElapsedSeek = (state.NoMobSince > 0) and (now - state.NoMobSince) or 0
			if waitElapsedSeek >= 6.0 and (now - (state.LastReseekAt or -10)) >= 3.5 then
				state.LastReseekAt = now
				local newCf, newLabel = self:FindStreamedOutMobCFrame(desiredMobName)
				if newCf and (newCf.Position - state.LastMobPos).Magnitude > 75 then
					state.LastMobPos = newCf.Position
					if desiredClean ~= "" then
						state.SpawnPointCache[desiredClean] = newCf
					end
					local hoverCf = CFrame.new(newCf.Position + Vector3.new(0, config.SafeHoverOffset, 0)) * CFrame.Angles(math.rad(-90), 0, 0)
					state.LastFarmCFrame = hoverCf
					state.LastFarmLabel = newLabel or "MobSpot"
					if (hoverCf.Position - root.Position).Magnitude > 60 then
						state.TravelMobKey = desiredClean
						QuestManager.State.Stage = "FastFly->Mob"
						TeleportManager.ToCFrame(hoverCf, newLabel or "MobSpot", false)
						return
					end
				end
			end
		end

		if config.AutoQuestFarm then
			local waitElapsed = (state.NoMobSince > 0) and (now - state.NoMobSince) or 0
			local isBossQuest = QuestManager.State.ActiveIsBoss == true
			if isBossQuest and not TeleportManager.State.Active then
				-- Unsummoned/unfindable boss (no spawn point) -> skip after 8s; dead boss waiting respawn -> skip after 25s
				local bossTimeout = (state.LastMobPos == nil) and 8 or 25
				if waitElapsed >= bossTimeout then
					local bossRefPos = state.LastMobPos or root.Position
					local banSec = (state.LastMobPos == nil) and 180 or 75
					-- Check if the fallback quest below this Boss is on a different island (> 1200 studs away) -> use 180s ban to prevent cross-island bounce
					local curLvl = QuestManager.State.LastKnownLevel
					local recs = QuestManager.LoadFromModule()
					local fbRec = nil
					local curQName = QuestManager.State.CurrentQuest and QuestManager.State.CurrentQuest.QuestName or nil
					for _, rec in ipairs(recs) do
						if rec.Level <= curLvl and rec.QuestName ~= curQName and not rec.IsBoss then
							fbRec = rec
						end
					end
					if fbRec and bossRefPos then
						local fbCf = self:FindMobWaitCFrame(fbRec.MobName, fbRec, curLvl)
						if fbCf and (fbCf.Position - bossRefPos).Magnitude > 1200 then
							banSec = 180
						end
					end
					QuestManager.BlacklistActiveBoss(self.LocalPlayer, desiredMobName, banSec, bossRefPos)
					state.NoMobSince = 0
					state.LastMobPos = nil
					state.LastMobName = ""
					state.LastFarmCFrame = nil
					state.WaitSpotIsNpc = false
					QuestManager.State.Stage = "SkipMissingBoss"
					return
				end
			end
			QuestManager.State.Stage = "HoverWaitRespawn"
		end

		if state.LastMobPos then
			local safeGoal = CFrame.new(state.LastMobPos)
				* CFrame.new(0, config.SafeHoverOffset, 0)
				* CFrame.Angles(math.rad(-90), 0, 0)
			local distToSafe = (safeGoal.Position - root.Position).Magnitude
			if distToSafe > TeleportManager.Config.InstantTpMinDist then
				state.TravelMobKey = desiredClean
				TeleportManager.ToCFrame(safeGoal, state.LastFarmLabel or "Spawn", false)
				return
			elseif distToSafe > 35 then
				TeleportManager.StepShortMove(dt, root, safeGoal)
			else
				local alpha = 1 - (1 - math.clamp(config.SmoothAlpha, 0.01, 1)) ^ (dt * 60)
				root.CFrame = root.CFrame:Lerp(safeGoal, math.clamp(alpha, 0, 1))
			end
		end
	end
end

function NavController:BindCharacterParts(character)
	for _, conn in ipairs(self.State.CharPartConns) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(self.State.CharPartConns)
	table.clear(self.State.CharacterParts)
	if not character then
		return
	end

	for _, desc in ipairs(character:GetDescendants()) do
		if desc:IsA("BasePart") then
			table.insert(self.State.CharacterParts, desc)
		end
	end
	table.insert(self.State.CharPartConns, character.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") then
			table.insert(self.State.CharacterParts, desc)
		end
	end))
	table.insert(self.State.CharPartConns, character.DescendantRemoving:Connect(function(desc)
		if desc:IsA("BasePart") then
			local idx = table.find(self.State.CharacterParts, desc)
			if idx then
				table.remove(self.State.CharacterParts, idx)
			end
		end
	end))
end

function NavController:OnStepped()
	if self.State.Stopped then
		return
	end

	local needNoclip = self.Config.Enabled
		or self.Config.AutoQuestFarm
		or TeleportManager.State.Active
		or (RaidController.Config.Enabled and RaidController.State.InArena and not RaidController.State.PostWinResetting)
		or (BossController.Config.Enabled and BossController.NeedsHover())
		or (Sea2Controller.IsActive(self.LocalPlayer) and Sea2Controller.NeedsHover())
		or (Sea3Controller.IsActive(self.LocalPlayer) and Sea3Controller.NeedsHover())

	if not needNoclip then
		if next(self.State.CollisionCache) ~= nil or self.State.HoverBV ~= nil then
			self:RestoreCollisions()
		end
		return
	end

	local character, root = self:GetCharacterRoot()
	if not character then
		return
	end

	if #self.State.CharacterParts == 0 then
		self:BindCharacterParts(character)
	end

	local cache = self.State.CollisionCache
	for _, part in ipairs(self.State.CharacterParts) do
		if part and part.Parent then
			if cache[part] == nil then
				cache[part] = part.CanCollide
			end
			if part.CanCollide then
				part.CanCollide = false
			end
		end
	end

	if root then
		self:SetHoverStabilizer(root, true)
		-- Strip foreign skill/knockback movers (e.g. Erebus/dash BodyVelocity/LinearVelocity/BodyPosition) that fling the character 100k studs into the ocean
		for _, child in ipairs(root:GetChildren()) do
			if child.Name ~= "ZxT_HoverHold" then
				if child:IsA("BodyVelocity")
					or child:IsA("LinearVelocity")
					or child:IsA("BodyPosition")
					or child:IsA("AlignPosition")
					or child:IsA("VectorForce")
					or child:IsA("BodyForce")
					or child:IsA("BodyThrust")
				then
					pcall(child.Destroy, child)
				end
			end
		end
		local hum = character:FindFirstChildOfClass("Humanoid")
		if hum then
			if hum.Sit then hum.Sit = false end
			if hum.PlatformStand then hum.PlatformStand = false end
		end
		-- Pre-physics anti-fling clamp: if a skill or physics glitch launches us away from our active combat anchor, snap back immediately
		local anchor = self.State.CombatAnchorCf
		if anchor and os.clock() < (self.State.CombatAnchorUntil or 0) and not TeleportManager.State.Active then
			local rPos = root.Position
			local drifted = (rPos - anchor.Position).Magnitude > 50
			local outOfBounds = (rPos.X ~= rPos.X) or (math.abs(rPos.X) > 35000) or (math.abs(rPos.Z) > 35000) or (rPos.Y < -200) or (rPos.Y > 15000)
			if drifted or outOfBounds then
				root.CFrame = anchor
			end
		end
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
end

function NavController:Stop()
	local state = self.State
	if state.Stopped then
		return
	end
	state.Stopped = true

	self.Config.Enabled = false
	self.Config.AutoQuestFarm = false
	RaidController.Config.Enabled = false
	BossController.Config.Enabled = false
	BossController.Config.AutoServerHop = false
	BossController.State.Hopping = false
	BossController.State.RefreshPickerFn = nil
	self.Config.CycleAbilities = false
	self.Config.AutoAuraA = false
	self.Config.AutoAuraB = false
	self.Config.AutoAllocate = false

	ActionDispatcher.State.Destroyed = true
	ActionDispatcher.ClearAimLock()
	ActionDispatcher.ClearWatchers()
	StatusSync.Active = false
	TeleportManager.Cancel()
	HitboxExpander.RestoreAll()
	FastModeController.SetEnabled(false, true)

	for _, connection in ipairs(state.Connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(state.Connections)

	for _, conn in ipairs(state.CharPartConns) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(state.CharPartConns)
	table.clear(state.CharacterParts)
	self:RestoreCollisions()
	table.clear(self.State.LedGradients)

	if state.Gui then
		pcall(function()
			state.Gui:Destroy()
		end)
		state.Gui = nil
	end

	if env.StopNavController == self.StopFn then
		env.StopNavController = nil
	end
end

function NavController:PulseAntiAFK()
	if self.State.Stopped then
		return
	end
	self.State.LastAntiAfkPulse = os.clock()
	if VirtualUser then
		local ok = pcall(function()
			VirtualUser:CaptureController()
			VirtualUser:ClickButton2(Vector2.new())
		end)
		if ok then
			return
		end
		pcall(function()
			local cam = workspace.CurrentCamera
			local cf = cam and cam.CFrame or CFrame.new()
			VirtualUser:Button2Down(Vector2.new(0, 0), cf)
			task.wait(0.05)
			VirtualUser:Button2Up(Vector2.new(0, 0), cf)
		end)
	elseif VirtualInputManager then
		pcall(function()
			VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.RightShift, false, game)
			task.wait(0.05)
			VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.RightShift, false, game)
		end)
	end
end

function NavController:InitAntiAFK()
	local lp = self.LocalPlayer
	if not lp then
		return
	end

	if type(getconnections) == "function" then
		pcall(function()
			for _, conn in ipairs(getconnections(lp.Idled)) do
				if conn and type(conn.Disable) == "function" then
					pcall(conn.Disable, conn)
				end
			end
		end)
	end

	self:Connect(lp.Idled, function()
		if not self.State.Stopped then
			self:PulseAntiAFK()
		end
	end)

	self:PulseAntiAFK()

	task.spawn(function()
		while not self.State.Stopped do
			task.wait(60)
			if self.State.Stopped then
				break
			end
			if (os.clock() - (self.State.LastAntiAfkPulse or 0)) >= 240 then
				self:PulseAntiAFK()
			end
		end
	end)
end

function NavController:Start()
	self.StopFn = function()
		self:Stop()
	end
	env.StopNavController = self.StopFn

	self.Config.WorkspaceFolder = self:GetDefaultFolder()
	QuestManager.LoadFromModule()
	SettingsManager.Load(self)
	ActionDispatcher.InitMouseAimHook(self.LocalPlayer)
	ActionDispatcher.BindInventoryWatcher(self.LocalPlayer)
	StatusSync.AutoKenEnabled = (self.Config.AutoAuraB == true)
	StatusSync.StartLoops(self.LocalPlayer, self.Config)
	self:InitAntiAFK()
	self:BuildUI()
	if SettingsManager.PendingFastMode then
		SettingsManager.PendingFastMode = false
		FastModeController.SetEnabled(true, false)
		if self.State.RefreshFns.FastMode then
			self.State.RefreshFns.FastMode()
		end
	end
	if self.Config.AutoAuraA or self.Config.AutoAuraB then
		task.delay(1.2, function()
			if not self.State.Stopped then
				StatusSync.SyncAurasStep(self.LocalPlayer, self.Config)
			end
		end)
	end
	if self.LocalPlayer and self.LocalPlayer.Character then
		self:BindCharacterParts(self.LocalPlayer.Character)
	end

	self:Connect(RunService.Heartbeat, function(dt)
		self:OnHeartbeat(dt)
	end)
	self:Connect(RunService.Stepped, function()
		self:OnStepped()
	end)
	self:Connect(self.LocalPlayer.CharacterAdded, function(newChar)
		table.clear(self.State.CollisionCache)
		self:BindCharacterParts(newChar)
		self.State.Target = nil
		self.State.HitCurrentTarget = false
		ActionDispatcher.ClearAimLock()
		StatusSync.ResetAuraLocks()
		if self.Config.AutoAuraA or self.Config.AutoAuraB then
			task.spawn(function()
				newChar:WaitForChild("HumanoidRootPart", 5)
				task.wait(1.8)
				if not self.State.Stopped and self.LocalPlayer.Character == newChar then
					StatusSync.SyncAurasStep(self.LocalPlayer, self.Config)
				end
			end)
		end

		if RaidController.Config.Enabled then
			TeleportManager.Cancel()
			RaidController.State.LowHpRetreating = false
			RaidController.State.LastArenaAnchor = nil
			RaidController.State.CurrentTarget = nil
			RaidController.State.HitCurrentTarget = false
			if RaidController.State.PostWinResetting then
				RaidController.State.PostWinRespawnReadyAt = os.clock() + 0.03
				RaidController.State.ForcePortalUntil = os.clock() + 10
				RaidController.State.NextTpAt = 0
				RaidController.State.NextVoteAt = 0
				task.spawn(function()
					local newRoot = newChar:WaitForChild("HumanoidRootPart", 4)
					if newRoot and not self.State.Stopped and RaidController.Config.Enabled and self.LocalPlayer.Character == newChar then
						RunService.Heartbeat:Wait()
						local lobbyCf, lobbyLabel = RaidController.GetLobbyTarget()
						TeleportManager.InstantToCFrame(newRoot, lobbyCf, lobbyLabel)
						RaidController.TryVoteDifficulty()
					end
				end)
			end
			return
		end

		if BossController.Config.Enabled then
			TeleportManager.Cancel()
			BossController.State.CurrentTarget = nil
			BossController.State.CurrentTargetRoot = nil
			BossController.State.SafeSeaHoverPos = nil
			BossController.State.SafeSeaHoverUntil = 0
			BossController.State.LastScanAt = -10
			-- If we died right as Depth King died, TP straight to Gate of Behemoth on respawn!
			if BossController.Config.TpGateAfterDepthKing
				and BossController.State.LastBossName == "Depth King"
				and (os.clock() - (BossController.State.LastBossCombatAt or 0)) <= 22
			then
				BossController.TriggerGateOfBehemothTP(newChar, BossController.State.LastBossPos)
			end
			return
		end

		if Sea2Controller.IsActive(self.LocalPlayer) then
			TeleportManager.Cancel()
			Sea2Controller.State.CurrentTarget = nil
			Sea2Controller.State.HitCurrentTarget = false
			Sea2Controller.State.LastMobScan = -10
			return
		end

		if (self.Config.Enabled or self.Config.AutoQuestFarm) and self.State.LastFarmCFrame then
			task.spawn(function()
				local newRoot = newChar:WaitForChild("HumanoidRootPart", 5)
				if newRoot and not self.State.Stopped and (self.Config.Enabled or self.Config.AutoQuestFarm) and not RaidController.Config.Enabled and self.State.LastFarmCFrame then
					QuestManager.State.Stage = "ResumeFarm"
					TeleportManager.ToCFrame(self.State.LastFarmCFrame, self.State.LastFarmLabel, true)
				end
			end)
		end
	end)
	self:Connect(TeleportService.TeleportInitFailed, function(player)
		if player == self.LocalPlayer and BossController.State.Hopping then
			if BossController.State.LastHopJobId then
				BossController.MarkJobVisited(BossController.State.LastHopJobId)
			end
			BossController.State.Hopping = false
			BossController.State.NextHopRetryAt = os.clock() + 3.0
			BossController.State.Status = "HOP FAILED -> RETRY"
		end
	end)

	if self.State.Gui then
		self:Connect(self.State.Gui.Destroying, function()
			self:Stop()
		end)
	end

	BossController.TryResumeAfterHop(self)
	self:UpdateStatus()
end

local ok, err = pcall(function()
	NavController:Start()
end)
if not ok then
	warn("[NavController] Boot error:", err)
end
