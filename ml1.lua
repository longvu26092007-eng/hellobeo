-- Black Belt (P4T2) Standalone Test Script — NO Dojo RequestQuest / ClaimQuest / Belt Check
-- Luồng đã chốt:
--   Bước 0: Sea 3 -> SubmergedExit (nếu cần) -> AntiAfk -> đọc inventory
--   Bước 1: Chuẩn bị Volcanic Magnet (10 Scrap Metal + 15 Blaze Ember qua Dragon Hunter -> RF/Craft)
--   Bước 2: Cần mua tàu (xa Tiki) -> Reset nhân vật về mua PirateBrigade tại Tiki -> Board
--           -> Xoay thẳng mũi -> PivotTo (Y + 105) + noclip đi thẳng ra Danger 6 và chạy liên tục tới khi thấy PrehistoricIsland
--   Bước 3: Thấy PrehistoricIsland -> dừng & nhả thuyền -> lưu bonesBefore -> kích hoạt Ancient Fossil
--   Bước 4: Thủ Volcano (Ưu tiên 1: Lava Golem -> Ưu tiên 2: VolcanoRocks sáng Glow/Specs, Golem spawn ngắt ngay)
--   Bước 5: Nhặt Dinosaur Bones quanh đảo (xác nhận inventory tăng thật)
--   Bước 6: Đủ >= 3 xương mới -> DONE dừng báo kết quả | Lỗi/chết/mất đảo/thua/< 3 xương -> Reset character -> mua tàu đi lại

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local VirtualUser = game:GetService("VirtualUser")

local Player = Players.LocalPlayer
if not Player then return end
local PlayerGui = Player:WaitForChild("PlayerGui")

-- Dọn phiên standalone cũ nếu chạy lại file
local REGISTRY_KEY = "__DracoBlackP4T2Standalone"
do
    local env = (type(getgenv) == "function" and getgenv()) or _G
    local previous = env[REGISTRY_KEY]
    if type(previous) == "table" and type(previous.Destroy) == "function" then
        pcall(previous.Destroy)
    end
end

local CONFIG = {
    -- Magnet & Material requirements
    MagnetName = "Volcanic Magnet",
    ScrapMetalName = "Scrap Metal",
    ScrapMetalNeed = 10,
    BlazeEmberName = "Blaze Ember",
    BlazeEmberNeed = 15,
    DinoBoneName = "Dinosaur Bones",
    DinoBoneTarget = 3,

    -- Sea 3 farm anchors
    ScrapFarmPos = CFrame.new(-11778, 426, -10592), -- Floating Turtle: Jungle Pirate
    ScrapMobNames = { "Jungle Pirate", "Musketeer Pirate" },
    DragonHunterPos = CFrame.new(5813, 1208, 884),
    HydraMobFarmPos = CFrame.new(4620.61572265625, 1002.2954711914062, 399.0868835449219),

    -- Boat & Danger 6 navigation
    BoatType = "PirateBrigade",
    BoatShop = CFrame.new(-16204.0810546875, 9.0863618850708, 479.2259521484375),
    SeaTarget = Vector3.new(-32975.9921875, 0, 25963.7109375),
    NearbyBoatRadius = 4000,
    ResetBuyBoatDistance = 1000, -- Xa Tiki hơn 1000 studs khi cần mua tàu -> Reset nhân vật về mua nhanh

    -- Combat (theo BanChinhCanSua.txt + RedP4T1_Standalone.lua)
    ToolName = "Dragon Talon",
    AutoBuso = true,
    BusoGap = 3,
    AttackGap = 0.08,
    CombatRange = 70,
    HoverY = 20,
    BringMobs = true,
    BringRadius = 350,
    BringLimit = 16,
    BringInterval = 0.35,
    BringSpacing = 0,
    FreezeMobs = true,
    SimulationRadius = math.huge,
    AttackBatchSize = 2,
    MobStallSeconds = 15,

    -- Kill Aura quái biển (bật/tắt bằng nút trên UI)
    KillAuraRadius = 500,
    KillAuraInterval = 0.15,
    KillAuraTargets = { ["Shark"] = true, ["Piranha"] = true, ["Terrorshark"] = true },

    -- Volcano Event
    IslandBoneRadius = 1500,
    RelicGuardHeight = 18,
    RockHoverHeight = 3,
    RockSkillGap = 0.45,
    RockTimeoutSeconds = 15,
    ActivationTimeout = 35,
    EventMaxSeconds = 420,
    BoneDrainGrace = 8,
    BoneTouchAttempts = 8,
    BoneConfirmSeconds = 2.2,

    -- Movement / Boat PivotTo (từ BanChinhCanSua.txt)
    CharacterSpeed = 190,
    CharacterSettleSeconds = 0.65,
    CharacterReleaseSeconds = 0.35,
    FollowSeconds = 0.08,
    FollowHysteresis = 2,
    ShipSpeed = 350,
    ShipPivotYOffset = 105,
    ShipMaxSeconds = 300,
    FaceTravelDirection = true,
    ZeroOwnedAssemblyVelocity = true,
    CorrectionDistance = 35,
    ReleaseSeconds = 0.8,
    ReleaseTolerance = 20,
    SeatCharacterTolerance = 15,
    NoclipDuringTween = true,
    ShipNoclip = true,
    MaxTrackedParts = 600,
    BuyGap = 15,
    SpawnSeconds = 15,
    RemoteTimeout = 15,

    -- Lifecycle
    AntiAfk = true,
    ToggleKey = Enum.KeyCode.RightControl,
}

local SEA3_PLACES = { [7449423635] = true, [100117331123089] = true }
local SUBMERGED_CENTER = Vector3.new(11538.599609375, -2154.7021484375, 9827.3125)
local SUBMERGED_RADIUS = 3000
local SUBMERGED_EXIT_DOCK = CFrame.new(
    11427.9189, -2156.36401, 9726.24023,
    -0.929097056, -7.17796156e-34, 0.369835705,
    -7.17796156e-34, 1, 1.37611875e-34,
    -0.369835705, -1.37611875e-34, -0.929097056
)

local OUTWARD_DIR = (function()
    local delta = Vector3.new(CONFIG.SeaTarget.X - CONFIG.BoatShop.X, 0, CONFIG.SeaTarget.Z - CONFIG.BoatShop.Z)
    return delta.Magnitude > 0.01 and delta.Unit or Vector3.new(-0.55, 0, 0.835).Unit
end)()

local function inSubmergedRegion(pos)
    return pos ~= nil and (pos - SUBMERGED_CENTER).Magnitude <= SUBMERGED_RADIUS
end

local function flatDistance(a, b)
    if not a or not b then return math.huge end
    local dx, dz = a.X - b.X, a.Z - b.Z
    return math.sqrt(dx * dx + dz * dz)
end

local function cleanText(value, limit)
    local text = tostring(value or ""):gsub("[%c]+", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if limit and #text > limit then return text:sub(1, limit) end
    return text
end

local function getCharacter()
    local char = Player.Character
    if not char or not char.Parent then return nil, nil, nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    if not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then return nil, nil, nil end
    return char, hum, root
end

local function isGameLocked(char)
    if not char or not char.Parent then return true, "NO_CHAR" end
    if char:FindFirstChild("AntiMover") then return true, "ANTI_MOVER" end
    local ok, tagged = pcall(function() return CollectionService:HasTag(char, "Teleporting") end)
    if ok and tagged == true then return true, "TELEPORTING" end
    return false
end

-- ============================================================================
-- STATE & LIFECYCLE
-- ============================================================================
local State = {
    alive = true,
    enabled = true,
    runId = 0,
    phase = "BOOT",
    badge = "INIT",
    detail = "Đang khởi tạo Black Belt standalone...",
    character = nil,
    boat = nil,
    lease = nil,
    needsFreshBoat = false,
    buyLedger = nil,
    lastBuyAt = -100,
    obsoleteBoats = setmetatable({}, { __mode = "k" }),
    nativeJob = nil,
    submerged = { waiting = false, job = nil },
    retries = 0,
    killAura = false,
    bonesBefore = nil,
    bonesGained = 0,
    lastBusoAt = -math.huge,
    lastAttackAt = 0,
    lastLoadAt = 0,
    lockedTarget = nil,
    lockedTargets = {},
    mobGroup = {
        originals = setmetatable({}, { __mode = "k" }),
        target = nil,
        lastAt = -math.huge,
        lastSimAt = -math.huge,
        lastSimOk = false,
    },
    combatUtil = nil,
    flags = nil,
    sendHits = nil,
    permissionError = nil,
    cleanupError = nil,
    conns = {},
    done = false,
    hunterQuestText = nil,
    hunterAcceptedAt = 0,
    hunterEmberStart = nil,
    lastHunterRequestAt = -100,
    emberBlockedUntil = setmetatable({}, { __mode = "k" }),
    ignoredTrees = setmetatable({}, { __mode = "k" }),
    ignoredMobSpawns = setmetatable({}, { __mode = "k" }),
    ignoredScrapSpawns = setmetatable({}, { __mode = "k" }),
    dinoBoneRegistry = setmetatable({}, { __mode = "k" }),
    dinoBoneInit = false,
}

local function isActive(run)
    return State.alive and State.enabled and not State.done and (run == nil or run == State.runId)
end

local function sleepRun(run, seconds)
    local deadline = os.clock() + (seconds or 0.1)
    while os.clock() < deadline do
        if not isActive(run) then return false end
        task.wait(math.min(0.1, math.max(0.02, deadline - os.clock())))
    end
    return isActive(run)
end

local function latchPermission(err)
    local text = tostring(err or ""):lower()
    if text:find("lacking capability", 1, true) or text:find("permission", 1, true)
        or text:find("security", 1, true) or text:find("not allowed", 1, true) then
        State.permissionError = State.permissionError or cleanText(err, 90)
        return true
    end
    return false
end

-- Forward declarations
local UI = {}
local Inventory = {}
local Compass6 = {}
local Broker = {}
local Movement = {}
local Submerged = {}
local Boat = {}
local Combat = {}
local Flow = {}

local function report(phase, badge, detail)
    State.phase = phase or State.phase
    State.badge = badge or State.badge
    State.detail = cleanText(detail or State.detail, 170)
    if UI.refresh then pcall(UI.refresh) end
end

-- ============================================================================
-- COMPASS DANGER 6 (từ CompassDanger6.lua — chỉ đọc HUD số 6 khi còn sống)
-- ============================================================================
do
    local CHAIN = { "HUDRoot", "Root", "HUD", "CoreSafeArea", "Compass", "Dial", "Danger", "Level", "Number" }

    local function parseLevel(raw)
        if type(raw) ~= "string" then return nil end
        local text = raw:gsub("<.->", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if text == "" then return nil end
        local n = text:match("^(%d+)$")
            or text:lower():match("^lv[%.%s:]*(%d+)$")
            or text:lower():match("^level[%.%s:]*(%d+)$")
            or text:lower():match("^danger%s*level[%.%s:]*(%d+)$")
        local level = n and tonumber(n) or nil
        if level and level % 1 == 0 and level >= 0 and level <= 6 then
            return level
        end
        return nil
    end

    local function isVisible(node, pg)
        local obj = node
        while obj and obj ~= pg do
            if obj:IsA("GuiObject") and not obj.Visible then return false end
            if obj:IsA("ScreenGui") and not obj.Enabled then return false end
            if obj:IsA("CanvasGroup") and obj.GroupTransparency >= 1 then return false end
            obj = obj.Parent
        end
        return obj == pg
    end

    function Compass6.read()
        local char, hum, root = getCharacter()
        if not char or not hum or not root then
            return nil, false, "DEAD"
        end
        local pg = Player:FindFirstChild("PlayerGui")
        local node = pg
        for _, name in ipairs(CHAIN) do
            node = node and node:FindFirstChild(name)
        end
        if not node or not (node:IsA("TextLabel") or node:IsA("TextButton")) then
            return nil, false, "MISSING"
        end
        if not isVisible(node, pg) or node.TextTransparency >= 1 then
            return nil, false, "HIDDEN"
        end
        local level = parseLevel(node.Text)
        if level == nil then
            return nil, false, "UNKNOWN"
        end
        return level, level == 6, "LIVE"
    end

    function Compass6.isLevel6()
        local level, is6, reason = Compass6.read()
        return is6, level, reason
    end
end

-- ============================================================================
-- INVENTORY (theo SharedInventoryService của BanChinhCanSua.txt + fallback CommF_)
-- ============================================================================
do
    local modules = nil
    local lastRead = nil
    local lastReadAt = 0

    local function readFromItemService()
        if not modules then
            local specs = {
                { "Inventory", { "Controllers", "UI", "Inventory" } },
                { "ItemConfig", { "ItemConfig" } },
                { "ItemService", { "ItemReplicationService" } },
                { "KEYS", { "ItemReplicationService", "KEYS" } },
            }
            local loaded = {}
            for _, spec in ipairs(specs) do
                local node = ReplicatedStorage
                for _, name in ipairs(spec[2]) do node = node and node:FindFirstChild(name) end
                if not node or not node:IsA("ModuleScript") then return nil, "MODULE_MISSING" end
                local ok, mod = pcall(require, node)
                if not ok or type(mod) ~= "table" then return nil, "MODULE_ERR" end
                loaded[spec[1]] = mod
            end
            modules = loaded
        end

        local Inv, ItemConfig, ItemService, KEYS = modules.Inventory, modules.ItemConfig, modules.ItemService, modules.KEYS
        if not Inv:GetIfInitialized() or ItemService.IsInitialized ~= true then
            return nil, "NOT_INIT"
        end
        local quantity = ItemService:GetItems(KEYS.QUANTITY)
        local tiles = Inv:GetTiles()
        if type(quantity) ~= "table" or type(tiles) ~= "table" then
            return nil, "INVALID_TABLES"
        end

        local amounts = {}
        for _, item in pairs(quantity) do
            if type(item) == "table" and item.ItemId ~= nil then
                amounts[item.ItemId] = (amounts[item.ItemId] or 0) + (tonumber(item.Value) or 0)
            end
        end

        local byName, checked, tileCount, resolved = {}, {}, 0, 0
        for _, tile in pairs(tiles) do
            tileCount = tileCount + 1
            local id = type(tile) == "table" and tile.ItemId or nil
            if id ~= nil and not checked[id] then
                checked[id] = true
                local okCfg, cfg = pcall(function() return ItemConfig.match(id):unwrap() end)
                if okCfg and type(cfg) == "table" and type(cfg.Display) == "table" then
                    resolved = resolved + 1
                    local name = cfg.Display.Name or (cfg.Index and cfg.Index.StorageKey) or tostring(id)
                    local amt = amounts[id]
                    if amt == nil then amt = 1 end
                    byName[name] = amt
                end
            end
        end
        if tileCount > 0 and resolved == 0 then
            return nil, "TILES_LOADING"
        end
        return byName, "ITEM_SERVICE"
    end

    local function readFromCommF()
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local commF = remotes and remotes:FindFirstChild("CommF_")
        if not commF or not commF:IsA("RemoteFunction") then return nil, "NO_COMMF" end
        local ok, inv = pcall(function() return commF:InvokeServer("getInventory") end)
        if not ok or type(inv) ~= "table" then return nil, "COMMF_ERR" end
        local byName = {}
        for _, item in pairs(inv) do
            if type(item) == "table" and item.Name then
                local count = tonumber(item.Count)
                if count == nil then count = 1 end
                byName[tostring(item.Name)] = count
            end
        end
        return byName, "COMMF"
    end

    function Inventory.snapshot(force)
        if not force and lastRead and (os.clock() - lastReadAt) < 1.2 then
            return lastRead, "CACHE"
        end
        local byName, src = readFromItemService()
        if not byName then
            byName, src = readFromCommF()
        end
        if byName then
            lastRead = byName
            lastReadAt = os.clock()
            return byName, src
        end
        return nil, src
    end

    function Inventory.count(name, force)
        local snap, src = Inventory.snapshot(force)
        if not snap then return nil, src end
        return tonumber(snap[name]) or 0, src
    end
end

-- ============================================================================
-- RPC BROKER (chờ RPC thật trả về, không giả hủy)
-- ============================================================================
do
    local function findRemote(name)
        local remotes = ReplicatedStorage:FindFirstChild("Remotes")
        local direct = remotes and remotes:FindFirstChild(name)
        if direct and direct:IsA("RemoteFunction") then return direct end
        local modules = ReplicatedStorage:FindFirstChild("Modules")
        local net = modules and modules:FindFirstChild("Net")
        local netRemote = net and net:FindFirstChild(name)
        if netRemote and netRemote:IsA("RemoteFunction") then return netRemote end
        return nil
    end

    function Broker.dispatch(run, remoteName, args, gate, label, ledger)
        if not isActive(run) then return nil, "CANCELLED" end
        if State.nativeJob and not State.nativeJob.done then return nil, "RPC_BUSY" end
        local remote = findRemote(remoteName)
        if not remote then return nil, "NO_REMOTE:" .. tostring(remoteName) end
        if gate and not gate() then return nil, "GATE_BLOCKED" end
        local job = { done = false, ok = false, result = nil, label = label or remoteName, startedAt = os.clock() }
        State.nativeJob = job
        if ledger then ledger.issued = true; ledger.issuedAt = job.startedAt end
        task.spawn(function()
            local ok, res = pcall(function()
                return remote:InvokeServer(table.unpack(args, 1, args.n or #args))
            end)
            job.ok, job.result, job.done = ok, res, true
            if ledger then
                ledger.result = ok and res or false
                ledger.returnedAt = os.clock()
            end
            if not ok then latchPermission(res) end
            if remoteName == "CommF_" and args[1] == "BuyBoat" then
                State.lastBuyAt = os.clock()
            end
            if State.nativeJob == job then State.nativeJob = nil end
        end)
        return job
    end

    function Broker.await(run, job)
        if not job then return false, "NO_JOB" end
        local warnedAt = os.clock() + CONFIG.RemoteTimeout
        while not job.done do
            if not isActive(run) then return false, "CANCELLED" end
            if os.clock() >= warnedAt then
                report(State.phase, "WAIT", "Đang chờ phản hồi RPC thật: " .. tostring(job.label) .. "...")
                warnedAt = os.clock() + 5
            end
            task.wait(0.1)
        end
        return job.ok, job.result
    end
end

-- ============================================================================
-- MOVEMENT (chuẩn từ BanChinhCanSua.txt: proxy tween 190 studs/s + noclip + settle/hold/release)
-- ============================================================================
do
    local active, serial = nil, 0

    local function distanceTo(target)
        local _, _, root = getCharacter()
        return root and (root.Position - target.Position).Magnitude or math.huge
    end

    local function setVel(root, v)
        if not root or not root.Parent then return end
        pcall(function()
            root.AssemblyLinearVelocity = v
            root.AssemblyAngularVelocity = Vector3.zero
        end)
    end

    local function noclipPart(map, part)
        if not part:IsA("BasePart") then return end
        if map[part] == nil then map[part] = part.CanCollide end
        if part.CanCollide then part.CanCollide = false end
    end

    local function applyNoclip(char, map)
        if not CONFIG.NoclipDuringTween or not char or not char.Parent then return end
        for _, part in ipairs(char:GetDescendants()) do noclipPart(map, part) end
    end

    local function restorePart(map, part, orig)
        if orig == nil then return true end
        map[part] = nil
        if part and part.Parent then
            local ok, err = pcall(function() part.CanCollide = orig end)
            if not ok then latchPermission(err) end
            return ok
        end
        return true
    end

    local function restoreNoclip(map)
        local ok = true
        for part, orig in pairs(map) do
            if not restorePart(map, part, orig) then ok = false end
        end
        return ok
    end

    local function cleanup(data, outcome)
        if not data or data.finished then return end
        data.finished = outcome or "cancelled"
        if active == data then active = nil end
        if data.step then pcall(function() data.step:Disconnect() end) end
        if data.charConn then pcall(function() data.charConn:Disconnect() end) end
        if data.noclipConn then pcall(function() data.noclipConn:Disconnect() end) end
        if data.removingConn then pcall(function() data.removingConn:Disconnect() end) end
        if data.tween then pcall(function() data.tween:Cancel(); data.tween:Destroy() end) end
        if data.proxy and data.proxy.Parent then pcall(function() data.proxy:Destroy() end) end
        if data.stabilizer and data.stabilizer.Parent then pcall(function() data.stabilizer:Destroy() end) end
        if data.hum and data.hum.Parent and data.oldAutoRotate ~= nil then
            pcall(function() data.hum.AutoRotate = data.oldAutoRotate end)
        end
        local liveChar, liveHum, liveRoot = getCharacter()
        if data.root and data.root.Parent and liveChar == data.char
            and liveHum == data.hum and liveRoot == data.root
            and data.hum.SeatPart == nil and not data.locked then
            setVel(data.root, Vector3.zero)
        end
        restoreNoclip(data.collisions)
    end

    function Movement.cancel()
        serial = serial + 1
        cleanup(active, "cancelled")
    end

    function Movement.isMoving()
        return active ~= nil and not active.finished
    end

    function Movement.cancelHold()
        if active and active.holdAtTarget then
            Movement.cancel()
        end
    end

    function Movement.detached(char, hum, root)
        if not char or not hum or not root or hum.Health <= 0 then return false end
        if hum.Sit or hum.SeatPart ~= nil then return false end
        if Boat.hasActiveWhole and Boat.hasActiveWhole() then return false end
        return true
    end

    function Movement.leaveSeat(run, seat)
        Movement.cancel()
        if Boat.cancelWhole then Boat.cancelWhole("leave-seat") end
        local char, hum, root = getCharacter()
        if not char or not hum or not root then return false, "NO_CHAR" end
        local departed = seat or hum.SeatPart
        if not hum.Sit and hum.SeatPart == nil then return true, departed end
        local deadline = os.clock() + 4
        while os.clock() < deadline do
            if not isActive(run) then return false, "CANCELLED" end
            char, hum, root = getCharacter()
            if not char or not hum or not root then return false, "NO_CHAR" end
            if not hum.Sit and hum.SeatPart == nil then return true, departed end
            pcall(function()
                hum.Sit = false
                hum.Jump = true
            end)
            pcall(function()
                VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
                task.wait(0.05)
                VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
            end)
            task.wait(0.12)
        end
        char, hum = getCharacter()
        return hum ~= nil and not hum.Sit and hum.SeatPart == nil, departed
    end

    function Movement.topos(run, target, allowSubmerged, holdAtTarget)
        if typeof(target) ~= "CFrame" or not isActive(run) then return nil, "INVALID" end
        if not allowSubmerged and Submerged.mayTween and not Submerged.mayTween(target) then
            return nil, "SUBMERGED_EXIT_REQUIRED"
        end
        local char, hum, root = getCharacter()
        if not char or not hum or not root then return nil, "NO_CHAR" end
        if root.Anchored then return nil, "ANCHORED" end
        if isGameLocked(char) then return nil, "GAME_LOCKED" end
        if not Movement.detached(char, hum, root) then return nil, "UNEXPECTED_SEAT" end
        if not holdAtTarget and distanceTo(target) <= 3 then return true end

        Movement.cancel()
        if not isActive(run) then return nil, "CANCELLED" end
        local id, now = serial, os.clock()
        local speed = CONFIG.CharacterSpeed
        local data = {
            run = run, root = root, hum = hum, char = char,
            target = target, oldAutoRotate = hum.AutoRotate, lastApplied = root.Position,
            phase = "travel", phaseAt = now, quietAt = now,
            best = distanceTo(target), lastProgress = now,
            retries = 0, locked = false, collisions = {},
            holdAtTarget = holdAtTarget == true,
            allowSubmerged = allowSubmerged == true,
            holdUntil = holdAtTarget and (now + 12) or nil,
        }
        active = data

        local function launchTween()
            local remaining = (data.proxy.Position - target.Position).Magnitude
            if data.tween then
                data.tween:Cancel()
                data.tween:Destroy()
                data.tween = nil
            end
            if remaining <= 1.5 then data.proxy.CFrame = target; return end
            data.tween = TweenService:Create(
                data.proxy,
                TweenInfo.new(math.clamp(remaining / speed, 0.05, 600),
                    Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
                { CFrame = target }
            )
            data.tween:Play()
        end

        if data.holdAtTarget then
            data.retarget = function(goal)
                if serial ~= id or active ~= data or data.finished or not isActive(run) then return false end
                local c, h, r = getCharacter()
                if c ~= char or h ~= hum or r ~= root or r.Anchored or data.locked then return false end
                if isGameLocked(c) or not Movement.detached(c, h, r) then return false end
                if typeof(goal) ~= "CFrame" then return false end
                if not data.allowSubmerged and Submerged.mayTween and not Submerged.mayTween(goal) then return false end
                if (goal.Position - target.Position).Magnitude <= CONFIG.FollowHysteresis then return true end
                target, data.target = goal, goal
                local tNow = os.clock()
                data.phase, data.phaseAt, data.quietAt = "travel", tNow, tNow
                data.best, data.lastProgress = (data.proxy.Position - goal.Position).Magnitude, tNow
                launchTween()
                return true
            end
        end

        local function step(dt)
            if serial ~= id or active ~= data or data.finished then return end
            if not isActive(run) then cleanup(data, "cancelled"); return end
            local c, h, r = getCharacter()
            if c ~= char or h ~= hum or r ~= root or not data.proxy.Parent then
                cleanup(data, "character-lost"); return
            end
            if not data.allowSubmerged and Submerged.mayTween
                and (not Submerged.mayTween(target) or not Submerged.mayTween(data.proxy.CFrame)) then
                cleanup(data, "submerged-exit-required"); return
            end
            if r.Anchored then cleanup(data, "anchored"); return end
            if h.SeatPart ~= nil then
                cleanup(data, (not data.holdAtTarget and distanceTo(target) <= 8) and "arrived" or "unexpected-seat")
                return
            end
            local t = os.clock()
            if isGameLocked(c) then
                if not data.locked then
                    data.locked = true
                    if data.tween then data.tween:Cancel() end
                    data.stabilizer.Parent = nil
                    restoreNoclip(data.collisions)
                end
                return
            end
            if data.locked then
                if data.phase ~= "travel" then cleanup(data, "locked"); return end
                data.locked = false
                data.stabilizer.Parent = r
                data.proxy.CFrame = CFrame.new(r.Position) * (target - target.Position)
                data.lastApplied = r.Position
                data.best = distanceTo(target)
                data.lastProgress = t
                if not pcall(launchTween) then cleanup(data, "tween-error"); return end
            end
            if data.holdAtTarget then
                if t >= data.holdUntil then cleanup(data, "hold-timeout"); return end
                if not Movement.detached(c, h, r) then cleanup(data, "unexpected-seat"); return end
                if (r.Position - data.lastApplied).Magnitude > CONFIG.CorrectionDistance then
                    data.proxy.CFrame = CFrame.new(r.Position) * (target - target.Position)
                    data.lastApplied = r.Position
                    data.phase, data.phaseAt, data.quietAt = "travel", t, t
                    data.best, data.lastProgress = (r.Position - target.Position).Magnitude, t
                    if not pcall(launchTween) then cleanup(data, "tween-error"); return end
                end
            end
            applyNoclip(c, data.collisions)

            local serverPos, proxyPos = r.Position, data.proxy.Position
            local remaining = (proxyPos - target.Position).Magnitude
            local realRem = (serverPos - target.Position).Magnitude
            local delta = math.clamp(dt or 0.016, 0.001, 0.1)
            local motion = (proxyPos - data.lastApplied) / delta
            if motion.Magnitude > speed * 1.03 then
                motion = motion.Unit * (speed * 1.03)
            end
            data.stabilizer.Velocity = data.phase == "travel" and motion or Vector3.zero
            r.CFrame = CFrame.new(proxyPos) * (target - target.Position)
            setVel(r, motion)
            data.lastApplied = proxyPos

            if data.phase == "travel" then
                if remaining <= 1.5 then
                    if realRem <= 4 then
                        data.phase, data.phaseAt, data.quietAt = "settle", t, t
                        if data.tween then data.tween:Cancel() end
                        data.proxy.CFrame, r.CFrame = target, target
                        setVel(r, Vector3.zero)
                    else
                        -- Server kéo lệch root -> đồng bộ lại proxy từ vị trí thật và tween tiếp tới đúng tọa độ đích
                        data.proxy.CFrame = CFrame.new(serverPos) * (target - target.Position)
                        data.lastApplied = serverPos
                        data.best, data.lastProgress = realRem, t
                        if not pcall(launchTween) then cleanup(data, "tween-error"); return end
                    end
                elseif remaining < data.best - 0.5 then
                    data.best, data.lastProgress = remaining, t
                elseif t - data.lastProgress > 12 then
                    data.stuckCount = (data.stuckCount or 0) + 1
                    if data.stuckCount >= 2 then
                        cleanup(data, "stuck")
                    else
                        data.proxy.CFrame = CFrame.new(serverPos) * (target - target.Position)
                        data.lastApplied = serverPos
                        data.best, data.lastProgress = realRem, t
                        if not pcall(launchTween) then cleanup(data, "tween-error"); return end
                    end
                end
            elseif data.phase == "settle" then
                if realRem > 6 then
                    data.phase, data.phaseAt, data.quietAt = "travel", t, t
                    data.proxy.CFrame = CFrame.new(serverPos) * (target - target.Position)
                    data.lastApplied = serverPos
                    data.best, data.lastProgress = realRem, t
                    if not pcall(launchTween) then cleanup(data, "tween-error"); return end
                else
                    data.proxy.CFrame, r.CFrame = target, target
                    setVel(r, Vector3.zero)
                    if realRem > 4 then data.quietAt = t end
                    if t - data.phaseAt >= CONFIG.CharacterSettleSeconds and t - data.quietAt >= 0.25 then
                        if data.holdAtTarget then
                            data.phase, data.phaseAt = "hold", t
                        else
                            data.phase, data.phaseAt = "release", t
                        end
                    end
                end
            elseif data.phase == "hold" then
                data.proxy.CFrame, r.CFrame = target, target
                data.stabilizer.Velocity = Vector3.zero
                setVel(r, Vector3.zero)
            elseif data.phase == "release" then
                if realRem > 6 then
                    data.retries = data.retries + 1
                    if data.retries > 5 then
                        cleanup(data, "release-fail")
                    else
                        data.phase, data.phaseAt, data.quietAt = "travel", t, t
                        data.proxy.CFrame = CFrame.new(serverPos) * (target - target.Position)
                        data.lastApplied = serverPos
                        data.best, data.lastProgress = realRem, t
                        if not pcall(launchTween) then cleanup(data, "tween-error"); return end
                    end
                elseif t - data.phaseAt >= CONFIG.CharacterReleaseSeconds then
                    cleanup(data, "arrived")
                end
            end
        end

        local ok, err = pcall(function()
            local proxy = Instance.new("Part")
            data.proxy = proxy
            proxy.Name = "BlackMoveProxy"
            proxy.Anchored = true
            proxy.CanCollide = false
            proxy.CanQuery = false
            proxy.CanTouch = false
            proxy.Transparency = 1
            proxy.Size = Vector3.new(1, 1, 1)
            proxy.CFrame = root.CFrame
            proxy.Parent = workspace

            local stabilizer = Instance.new("BodyVelocity")
            data.stabilizer = stabilizer
            stabilizer.Name = "BlackMoveStabilizer"
            stabilizer.MaxForce = Vector3.new(1e9, 1e9, 1e9)
            stabilizer.P = 1000000
            stabilizer.Velocity = Vector3.zero
            stabilizer.Parent = root

            hum.AutoRotate = false
            hum.Sit = false
            applyNoclip(char, data.collisions)
            task.spawn(function()
                pcall(function() Player:RequestStreamAroundAsync(target.Position, 5) end)
            end)

            data.noclipConn = char.DescendantAdded:Connect(function(part)
                if active == data and not data.finished and not data.locked and not isGameLocked(char) then
                    pcall(noclipPart, data.collisions, part)
                end
            end)
            data.removingConn = char.DescendantRemoving:Connect(function(part)
                local orig = data.collisions[part]
                if orig ~= nil then restorePart(data.collisions, part, orig) end
            end)
            data.charConn = Player.CharacterAdded:Connect(function()
                if serial == id and active == data then Movement.cancel() end
            end)
            launchTween()
            data.step = RunService.PreSimulation:Connect(function(dt)
                local stepped, stepErr = pcall(step, dt)
                if not stepped then
                    latchPermission(stepErr)
                    cleanup(data, "step-error")
                end
            end)
        end)
        if not ok then
            latchPermission(err)
            cleanup(data, "start-error")
            return nil, "TWEEN_ERR"
        end
        return data
    end

    function Movement.waitFor(run, target, tolerance, stopWhen, allowSubmerged, timeout)
        if typeof(target) ~= "CFrame" then return false, "BAD_TARGET" end
        if not allowSubmerged and Submerged.needsExit and Submerged.needsExit(target) then
            local okOut, whyOut = Submerged.ensureOutside(run, stopWhen)
            if not okOut then return false, whyOut end
        end
        local _, hum = getCharacter()
        if hum and hum.SeatPart ~= nil then
            local left, whyLeft = Movement.leaveSeat(run, hum.SeatPart)
            if not left then return false, "UNSEAT:" .. tostring(whyLeft) end
        end
        local tol = tolerance or 5
        local _, _, r0 = getCharacter()
        local dist = r0 and (r0.Position - target.Position).Magnitude or 100
        if r0 and dist <= tol then return true, "ARRIVED" end

        -- Không bao giờ cắt ngang tween vì timeout ngắn hơn thời gian bay thật
        local travelBudget = math.max(12, dist / CONFIG.CharacterSpeed + 18)
        local deadline = os.clock() + math.max(travelBudget, tonumber(timeout) or 0)

        while isActive(run) and os.clock() < deadline do
            if stopWhen and stopWhen() then
                Movement.cancel()
                return false, "STOPPED"
            end
            local _, _, rCheck = getCharacter()
            if not rCheck then return false, "NO_CHAR" end
            if (rCheck.Position - target.Position).Magnitude <= tol then
                return true, "ARRIVED"
            end

            local started, why = Movement.topos(run, target, allowSubmerged, false)
            if not started then
                if why == "GAME_LOCKED" or why == "ANCHORED" then
                    if not sleepRun(run, 0.2) then return false, "CANCELLED" end
                else
                    return false, why
                end
            elseif started == true then
                local _, _, rSnap = getCharacter()
                if rSnap and (rSnap.Position - target.Position).Magnitude <= tol then
                    return true, "ARRIVED"
                end
                if not sleepRun(run, 0.08) then return false, "CANCELLED" end
            else
                while isActive(run) and os.clock() < deadline and not started.finished do
                    if stopWhen and stopWhen() then
                        Movement.cancel()
                        return false, "STOPPED"
                    end
                    task.wait(0.08)
                end
                if not started.finished then
                    Movement.cancel()
                    return false, "TIMEOUT"
                end
                local _, _, rEnd = getCharacter()
                if rEnd and (rEnd.Position - target.Position).Magnitude <= tol then
                    return true, "ARRIVED"
                end
                if started.finished == "cancelled" or started.finished == "character-lost"
                    or started.finished == "submerged-exit-required" then
                    return false, started.finished
                end
                -- Chưa tới đúng tọa độ đích do bị gián đoạn tạm -> tự nối tween tiếp thay vì kết thúc non
                if not sleepRun(run, 0.1) then return false, "CANCELLED" end
            end
        end

        Movement.cancel()
        local _, _, rFinal = getCharacter()
        if rFinal and (rFinal.Position - target.Position).Magnitude <= tol then
            return true, "ARRIVED"
        end
        return false, "TIMEOUT"
    end

    -- Hover / theo mục tiêu mượt mỗi khung hình PreSimulation (giống BanChinhCanSua.txt / RedP4T1_Standalone.lua)
    function Movement.followStep(run, targetCFrame)
        local data = active
        if data and data.run == run and data.holdAtTarget and not data.finished then
            local ok, retargeted = pcall(data.retarget, targetCFrame)
            if not ok or not retargeted then
                cleanup(data, "retarget-reset")
                return false, "RETARGET_RESET"
            end
        else
            local reason
            data, reason = Movement.topos(run, targetCFrame, false, true)
            if type(data) ~= "table" then return false, reason or "FOLLOW_START" end
        end
        data.holdUntil = os.clock() + 12
        return true, data
    end
end

-- ============================================================================
-- SUBMERGED EXIT (từ BanChinhCanSua.txt)
-- ============================================================================
do
    function Submerged.inRegion()
        local _, _, root = getCharacter()
        return root ~= nil and inSubmergedRegion(root.Position)
    end

    function Submerged.mayTween(target)
        if not Submerged.inRegion() then return true end
        return typeof(target) == "CFrame" and inSubmergedRegion(target.Position)
    end

    function Submerged.needsExit(target)
        return Submerged.inRegion() and (typeof(target) ~= "CFrame" or not inSubmergedRegion(target.Position))
    end

    function Submerged.ensureOutside(run, stopWhen)
        if not Submerged.inRegion() then return true end
        report("SUBMERGED_EXIT", "WORKING", "Đang ở Submerged -> bay ra bến exit rồi teleport ra ngoài...")
        local okDock, whyDock = Movement.waitFor(run, SUBMERGED_EXIT_DOCK, 10, stopWhen, true)
        if not okDock then return false, "SUBMERGED_DOCK:" .. tostring(whyDock) end

        local job, whyRpc = Broker.dispatch(run, "RF/SubmarineTransportation", table.pack("InitiateTeleport", "Tiki Outpost"), nil, "SUBMERGED_EXIT")
        if not job then
            job, whyRpc = Broker.dispatch(run, "RF/SubmarineTransportation", table.pack("InitiateTeleport", "Hydra Town"), nil, "SUBMERGED_EXIT")
        end
        if job then
            Broker.await(run, job)
        else
            return false, tostring(whyRpc)
        end
        local deadline = os.clock() + 12
        while isActive(run) and os.clock() < deadline do
            if not Submerged.inRegion() then return true end
            task.wait(0.25)
        end
        return not Submerged.inRegion(), "SUBMERGED_STILL_INSIDE"
    end
end

-- ============================================================================
-- BOAT: BUY / BOARD / PIVOTTO (XOAY THẲNG MŨI THUYỀN, Y + 105)
-- ============================================================================
do
    local activeShip = nil
    local boatBaseY = setmetatable({}, { __mode = "k" })

    function Boat.ownerMatches(boat)
        if not boat or not boat.Parent then return false end
        local owner = boat:FindFirstChild("Owner")
        if not owner then return false end
        local ok, val = pcall(function() return owner.Value end)
        if not ok then return false end
        if val == Player then return true end
        if typeof(val) == "Instance" and val == Player then return true end
        return tostring(val) == Player.Name or tostring(val) == tostring(Player.UserId)
    end

    function Boat.seat(boat)
        if not boat or not boat.Parent then return nil end
        local direct = boat:FindFirstChild("VehicleSeat")
        if direct and direct:IsA("VehicleSeat") then return direct end
        return boat:FindFirstChildWhichIsA("VehicleSeat", true)
    end

    -- Chuẩn BanChinhCanSua.txt: đọc boat.Humanoid (NumberValue/IntValue trên PirateBrigade) trước
    function Boat.health(boat)
        if not boat or not boat.Parent then return nil end
        local source = boat:FindFirstChild("Humanoid") or boat:FindFirstChild("Health")
        if source then
            if source:IsA("Humanoid") then return source.Health end
            if source:IsA("NumberValue") or source:IsA("IntValue") then return source.Value end
        end
        return nil
    end

    function Boat.isAliveOwned(boat)
        if not boat or not boat.Parent or State.obsoleteBoats[boat] then return false end
        if not Boat.ownerMatches(boat) then return false end
        local seat = Boat.seat(boat)
        local hp = Boat.health(boat)
        return seat ~= nil and seat:IsDescendantOf(boat) and type(hp) == "number" and hp > 0 and hp < math.huge
    end

    function Boat.ownedSet()
        local set = {}
        local boats = workspace:FindFirstChild("Boats")
        if not boats then return set end
        for _, model in ipairs(boats:GetChildren()) do
            if model:IsA("Model") and Boat.ownerMatches(model) then
                set[model] = true
            end
        end
        return set
    end

    function Boat.find(maxDist)
        local boats = workspace:FindFirstChild("Boats")
        if not boats then return nil end
        local _, _, root = getCharacter()
        local origin = root and root.Position or nil
        local best, bestDist = nil, math.huge
        for _, model in ipairs(boats:GetChildren()) do
            if model:IsA("Model") and Boat.isAliveOwned(model) then
                local seat = Boat.seat(model)
                local d = origin and seat and (seat.Position - origin).Magnitude or 0
                if (not maxDist or d <= maxDist) and d < bestDist then
                    best, bestDist = model, d
                end
            end
        end
        return best
    end

    function Boat.hasActiveWhole()
        return activeShip ~= nil and not activeShip.finished
    end

    local function restorePart(data, part)
        local orig = data.collisions[part]
        if orig == nil then return true end
        data.collisions[part] = nil
        if part and part.Parent then
            local ok = pcall(function() part.CanCollide = orig end)
            return ok
        end
        return true
    end

    local function restoreAll(data)
        local okAll = true
        for part in pairs(data.collisions) do
            if not restorePart(data, part) then okAll = false end
        end
        return okAll
    end

    local function trackPart(data, part, isBoatPart)
        if not part or not part:IsA("BasePart") then return end
        if isBoatPart then data.parts[part] = true end
        if not CONFIG.ShipNoclip then return end
        if data.collisions[part] ~= nil or data.tracked >= CONFIG.MaxTrackedParts then return end
        data.tracked = data.tracked + 1
        data.collisions[part] = part.CanCollide
        if part.CanCollide then part.CanCollide = false end
    end

    local function zeroBoatAssemblies(data)
        if not CONFIG.ZeroOwnedAssemblyVelocity then return end
        local roots = {}
        for part in pairs(data.parts) do
            if part.Parent then
                local r = part.AssemblyRootPart
                if r then roots[r] = true end
            else
                data.parts[part] = nil
            end
        end
        for r in pairs(roots) do
            if r.Parent and not r.Anchored then
                pcall(function()
                    r.AssemblyLinearVelocity = Vector3.zero
                    r.AssemblyAngularVelocity = Vector3.zero
                end)
            end
        end
    end

    local function cleanupShip(data, outcome)
        if not data or data.finished then return end
        data.finished = outcome or "cancelled"
        if activeShip == data then activeShip = nil end
        for _, conn in ipairs(data.connections) do pcall(function() conn:Disconnect() end) end
        if data.tween then pcall(function() data.tween:Cancel(); data.tween:Destroy() end) end
        if data.proxy then pcall(function() data.proxy:Destroy() end) end
        restoreAll(data)
        if data.seat and data.seat.Parent then
            pcall(function()
                data.seat.Throttle = 0
                data.seat.Steer = 0
            end)
        end
    end

    function Boat.cancelWhole(reason)
        cleanupShip(activeShip, reason or "cancelled")
    end

    function Boat.release(reason)
        Boat.cancelWhole(reason or "released")
        State.lease = nil
    end

    function Boat.validLease()
        local lease = State.lease
        if not lease or not Boat.isAliveOwned(lease.boat) then return false, "BOAT_LOST" end
        local char, hum, root = getCharacter()
        if not char or char ~= State.character or not hum or not root then return false, "CHAR_CHANGED" end
        if not lease.seat or not lease.seat.Parent or not lease.seat:IsDescendantOf(lease.boat) then return false, "SEAT_LOST" end
        if not hum.Sit or hum.SeatPart ~= lease.seat or lease.seat.Occupant ~= hum then return false, "UNSEATED" end
        return true
    end

    function Boat.board(run, boat, abortWhen)
        if not isActive(run) then return false, "CANCELLED" end
        if not Boat.isAliveOwned(boat) then return false, "BOAT_INVALID" end
        local seat = Boat.seat(boat)
        local char, hum, root = getCharacter()
        if not char or char ~= State.character or not hum or not root or not seat then return false, "NO_ACTOR" end
        if seat.Occupant and seat.Occupant ~= hum then return false, "SEAT_OCCUPIED" end

        if not (hum.Sit and hum.SeatPart == seat and seat.Occupant == hum) then
            report("BOARD_BOAT", "WORKING", "Đang lên ghế lái " .. cleanText(boat.Name, 40) .. "...")
            local moved, why = Movement.waitFor(run, seat.CFrame * CFrame.new(0, 2, 0), 6, abortWhen, false)
            if not moved then return false, "MOVE_SEAT:" .. tostring(why) end
            local deadline, nextSitAt = os.clock() + 10, 0
            repeat
                if not isActive(run) then return false, "CANCELLED" end
                if abortWhen and abortWhen() then return false, "ABORTED" end
                char, hum, root = getCharacter()
                if not char or char ~= State.character or not hum or not root then return false, "CHAR_CHANGED" end
                if not Boat.isAliveOwned(boat) or Boat.seat(boat) ~= seat then return false, "BOAT_LOST" end
                if seat.Occupant and seat.Occupant ~= hum then return false, "SEAT_OCCUPIED" end
                if hum.Sit and hum.SeatPart == seat and seat.Occupant == hum then break end
                if (root.Position - seat.Position).Magnitude > 12 then return false, "SEAT_DRIFT" end
                if os.clock() >= nextSitAt then
                    pcall(function() seat:Sit(hum) end)
                    nextSitAt = os.clock() + 0.65
                end
                if not sleepRun(run, 0.18) then return false, "CANCELLED" end
            until os.clock() >= deadline
        end

        char, hum, root = getCharacter()
        if not char or not hum or not hum.Sit or hum.SeatPart ~= seat or seat.Occupant ~= hum then
            return false, "SEAT_NOT_CONFIRMED"
        end
        State.lease = { boat = boat, seat = seat, hum = hum, nav = nil }
        return true
    end

    -- Xoay thẳng mũi thuyền theo hướng đi `dir` (căn quanh VehicleSeat) rồi kéo nguyên tàu bằng PivotTo (Y + 105) + noclip
    function Boat.beginWhole(run, boat, routeTarget)
        if not isActive(run) or Movement.isMoving() then return nil, "MOVE_BUSY" end
        local char, hum, root = getCharacter()
        local seat = Boat.seat(boat)
        if not char or char ~= State.character or not hum or not root or not seat then return nil, "NO_SEAT" end

        local startPivot = boat:GetPivot()
        local baseY = boatBaseY[boat]
        if baseY == nil then
            baseY = startPivot.Position.Y
            boatBaseY[boat] = baseY
        end
        local cruiseY = baseY + CONFIG.ShipPivotYOffset

        local flat = Vector3.new(routeTarget.X - seat.Position.X, 0, routeTarget.Z - seat.Position.Z)
        if flat.Magnitude < 1 then flat = OUTWARD_DIR end
        local dir = flat.Unit

        -- Tính rotation sao cho seat.CFrame.LookVector chỉ THẲNG về hướng dir ngay từ đầu
        local seatLocal = startPivot:ToObjectSpace(seat.CFrame)
        local seatRot = seatLocal - seatLocal.Position
        local rotation = CFrame.lookAt(Vector3.zero, dir) * seatRot:Inverse()
        local rotatedOffset = rotation:VectorToWorldSpace(seatLocal.Position)

        local alignedStart = CFrame.new(
            seat.Position.X - rotatedOffset.X,
            cruiseY,
            seat.Position.Z - rotatedOffset.Z
        ) * rotation
        local targetPivot = CFrame.new(
            routeTarget.X - rotatedOffset.X,
            cruiseY,
            routeTarget.Z - rotatedOffset.Z
        ) * rotation

        local dist = (targetPivot.Position - alignedStart.Position).Magnitude
        local duration = dist / CONFIG.ShipSpeed
        if duration <= 0 or duration > CONFIG.ShipMaxSeconds then return nil, "ROUTE_DURATION_CAP" end

        Boat.cancelWhole("restarted")
        local data = {
            run = run, at = os.clock(), phase = "travel", boat = boat, seat = seat, hum = hum,
            character = char, root = root, target = targetPivot, lastApplied = alignedStart,
            routeTarget = routeTarget, dir = dir, connections = {}, collisions = {}, parts = {}, tracked = 0,
        }
        activeShip = data

        local function launchShipTween(fromPivot)
            if data.tween then
                data.tween:Cancel()
                data.tween:Destroy()
                data.tween = nil
            end
            data.proxy.Value = fromPivot
            local rem = (targetPivot.Position - fromPivot.Position).Magnitude
            if rem <= 2 then
                data.proxy.Value = targetPivot
                return
            end
            local dur = math.clamp(rem / CONFIG.ShipSpeed, 0.05, CONFIG.ShipMaxSeconds)
            data.tween = TweenService:Create(
                data.proxy,
                TweenInfo.new(dur, Enum.EasingStyle.Linear),
                { Value = targetPivot }
            )
            data.tween:Play()
        end

        local ok, err = pcall(function()
            seat.Throttle, seat.Steer = 0, 0
            for _, p in ipairs(boat:GetDescendants()) do trackPart(data, p, true) end
            for _, p in ipairs(char:GetDescendants()) do trackPart(data, p, false) end
            data.connections[#data.connections + 1] = boat.DescendantAdded:Connect(function(p)
                if activeShip == data and not data.finished and data.phase ~= "release" then
                    trackPart(data, p, true)
                end
            end)

            -- Xoay mũi thuyền thẳng hướng đi ngay trước khi chạy PivotTo
            boat:PivotTo(alignedStart)
            zeroBoatAssemblies(data)

            local proxy = Instance.new("CFrameValue")
            data.proxy = proxy
            launchShipTween(alignedStart)
            data.connections[#data.connections + 1] = RunService.PreSimulation:Connect(function()
                if activeShip ~= data or data.finished then return end
                if not isActive(run) then cleanupShip(data, "cancelled"); return end
                if not Boat.isAliveOwned(boat) or not hum.Sit or hum.SeatPart ~= seat or seat.Occupant ~= hum then
                    cleanupShip(data, "lease-lost"); return
                end
                local now = os.clock()
                local observed = boat:GetPivot()
                if data.phase == "release" then
                    if now - data.releaseAt >= CONFIG.ReleaseSeconds then
                        cleanupShip(data, "arrived-local")
                    end
                    return
                end
                -- Chỉ đồng bộ lại khi server thực sự kéo giật lùi mạnh (> 150 studs), không hủy giữa chừng gây khựng
                if (observed.Position - data.lastApplied.Position).Magnitude > 150 then
                    local synced = CFrame.new(observed.Position.X, cruiseY, observed.Position.Z) * rotation
                    data.lastApplied = synced
                    launchShipTween(synced)
                end
                for part in pairs(data.collisions) do
                    if part.Parent and part.CanCollide then part.CanCollide = false end
                end
                local nextPivot = data.proxy.Value
                boat:PivotTo(nextPivot)
                data.lastApplied = nextPivot
                zeroBoatAssemblies(data)
                if (nextPivot.Position - targetPivot.Position).Magnitude <= 2 then
                    if (observed.Position - targetPivot.Position).Magnitude <= 12 then
                        if data.tween then data.tween:Cancel() end
                        boat:PivotTo(targetPivot)
                        data.phase, data.releaseAt = "release", now
                        restoreAll(data)
                    else
                        local synced = CFrame.new(observed.Position.X, cruiseY, observed.Position.Z) * rotation
                        data.lastApplied = synced
                        launchShipTween(synced)
                    end
                elseif now - data.at > duration + 25 then
                    cleanupShip(data, "timeout")
                end
            end)
        end)
        if not ok then
            cleanupShip(data, "start-error")
            return nil, tostring(err)
        end
        return data
    end
end

-- ============================================================================
-- COMBAT & GOM QUÁI (Dragon Talon + Buso + CombatUtil/SendHitsToServer + BringMobs)
-- ============================================================================
do
    local function ensureSimulationRadius()
        local group = State.mobGroup
        if CONFIG.SimulationRadius == false then
            group.lastSimOk = false
            return false
        end
        local now = os.clock()
        if now - group.lastSimAt < 0.2 then return group.lastSimOk == true end
        group.lastSimAt = now

        local radius = type(CONFIG.SimulationRadius) == "number" and CONFIG.SimulationRadius or math.huge
        local claimed = false
        if type(setscriptable) == "function" then
            pcall(setscriptable, Player, "SimulationRadius", true)
        end
        if type(sethiddenproperty) == "function" then
            local ok = pcall(sethiddenproperty, Player, "SimulationRadius", radius)
            if ok then claimed = true end
        end
        if not claimed and type(setsimulationradius) == "function" then
            local ok = pcall(setsimulationradius, radius, radius)
            if ok then claimed = true end
        end
        group.lastSimOk = claimed
        return claimed
    end

    local function ownsMob(root, simulationClaimed)
        if not root or not root.Parent then return false end
        if type(isnetworkowner) == "function" then
            local ok, owned = pcall(isnetworkowner, root)
            if ok then return owned == true end
        end
        return simulationClaimed == true
    end

    local function restoreMob(model)
        local original = State.mobGroup.originals[model]
        if not original then return end
        State.mobGroup.originals[model] = nil
        if original.root and original.root.Parent then
            pcall(function() original.root.CanCollide = original.canCollide end)
        end
        if original.humanoid and original.humanoid.Parent then
            pcall(function()
                original.humanoid.WalkSpeed = original.walkSpeed
                original.humanoid.JumpPower = original.jumpPower
                if original.autoRotate ~= nil then original.humanoid.AutoRotate = original.autoRotate end
            end)
        end
    end

    local function releaseMobs()
        local pending = {}
        for model in pairs(State.mobGroup.originals) do pending[#pending + 1] = model end
        for _, model in ipairs(pending) do restoreMob(model) end
        State.mobGroup.target = nil
        State.mobGroup.lastAt = -math.huge
    end

    local function holdOwnedMob(model, root, simulationClaimed)
        if not model or not root or root.Anchored or not ownsMob(root, simulationClaimed) then return false end
        local humanoid = model:FindFirstChildOfClass("Humanoid")
        if not humanoid or humanoid.Health <= 0 then return false end

        local original = State.mobGroup.originals[model]
        if original and (original.root ~= root or original.humanoid ~= humanoid) then
            restoreMob(model)
            original = nil
        end
        if CONFIG.FreezeMobs and not original then
            State.mobGroup.originals[model] = {
                root = root,
                humanoid = humanoid,
                canCollide = root.CanCollide,
                walkSpeed = humanoid.WalkSpeed,
                jumpPower = humanoid.JumpPower,
                autoRotate = humanoid.AutoRotate,
            }
        end

        local ok = pcall(function()
            if CONFIG.FreezeMobs then
                root.CanCollide = false
                humanoid.WalkSpeed = 0
                humanoid.JumpPower = 0
                humanoid.AutoRotate = false
            end
        end)
        if not ok then restoreMob(model) end
        return ok
    end

    function Combat.releaseGroup()
        releaseMobs()
        table.clear(State.lockedTargets)
        State.lockedTarget = nil
    end

    function Combat.equip(run)
        local char, hum = getCharacter()
        if not char or char ~= State.character or not hum or not isActive(run) then
            return nil, "ACTOR_CHANGED"
        end
        local equipped = char:FindFirstChild(CONFIG.ToolName)
        if equipped and equipped:IsA("Tool") then return equipped end
        local backpack = Player:FindFirstChildOfClass("Backpack")
        local candidate = backpack and backpack:FindFirstChild(CONFIG.ToolName)
        if not candidate then
            for _, container in ipairs({ char, backpack }) do
                if container then
                    for _, tool in ipairs(container:GetChildren()) do
                        if tool:IsA("Tool") and tostring(tool.ToolTip or "") == "Melee" then
                            candidate = tool
                            break
                        end
                    end
                end
                if candidate then break end
            end
        end
        if candidate and candidate:IsA("Tool") then
            if candidate.Parent ~= char then
                pcall(function() hum:EquipTool(candidate) end)
                task.wait(0.05)
            end
            if candidate.Parent == char then return candidate end
            return nil, "EQUIP_PENDING"
        end
        return nil, "MISSING_MELEE"
    end

    function Combat.hasBuso()
        local char = getCharacter()
        return char ~= nil and char:FindFirstChild("HasBuso") ~= nil
    end

    function Combat.ensureBuso(run)
        if not CONFIG.AutoBuso or Combat.hasBuso() then return true end
        if not isActive(run) then return false, "CANCELLED" end
        local now = os.clock()
        if now - State.lastBusoAt < CONFIG.BusoGap then return false, "BUSO_PENDING" end
        local actor = State.character
        local job = Broker.dispatch(run, "CommF_", table.pack("Buso"), function()
            local char = getCharacter()
            return char == actor and isActive(run) and not Combat.hasBuso()
        end, "BUSO_RPC")
        if job then State.lastBusoAt = now end
        return false, "BUSO_PENDING"
    end

    function Combat.load()
        local now = os.clock()
        if now - State.lastLoadAt < 1 then return end
        State.lastLoadAt = now
        local modules = ReplicatedStorage:FindFirstChild("Modules")
        if modules and not State.combatUtil then
            local m = modules:FindFirstChild("CombatUtil")
            if m and m:IsA("ModuleScript") then
                local ok, v = pcall(require, m)
                if ok and type(v) == "table" then State.combatUtil = v else latchPermission(v) end
            end
        end
        if modules and not State.flags then
            local m = modules:FindFirstChild("Flags")
            if m and m:IsA("ModuleScript") then
                local ok, v = pcall(require, m)
                if ok and type(v) == "table" then State.flags = v else latchPermission(v) end
            end
        end
        if type(State.sendHits) ~= "function" and type(getrenv) == "function" then
            local ok, env = pcall(getrenv)
            if ok and type(env) == "table" and type(env._G) == "table" and type(env._G.SendHitsToServer) == "function" then
                State.sendHits = env._G.SendHitsToServer
            end
        end
    end

    function Combat.sendKey(keyName, hold)
        local key = Enum.KeyCode[keyName]
        if not key then return end
        pcall(function()
            VirtualInputManager:SendKeyEvent(true, key, false, game)
            task.wait(hold or 0.05)
            VirtualInputManager:SendKeyEvent(false, key, false, game)
        end)
    end

    -- Giữ clickM1 cho phá cây (Tree) và bịt vết nứt (VolcanoRocks)
    function Combat.clickM1(tool)
        local now = os.clock()
        if now - State.lastAttackAt < CONFIG.AttackGap then return false end
        State.lastAttackAt = now
        if tool and tool.Parent then
            pcall(function() tool:Activate() end)
        end
        pcall(function()
            local cam = workspace.CurrentCamera
            VirtualUser:CaptureController()
            VirtualUser:Button1Down(Vector2.new(0, 0), cam and cam.CFrame or CFrame.new())
            task.wait(0.02)
            VirtualUser:Button1Up(Vector2.new(0, 0), cam and cam.CFrame or CFrame.new())
        end)
        return true
    end

    function Combat.readEnemy(model)
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies or not model or model.Parent ~= enemies or not model:IsA("Model") then return nil end
        if Players:GetPlayerFromCharacter(model) or model:FindFirstChild("Engine") then return nil end
        local hum = model:FindFirstChildOfClass("Humanoid")
        local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
        if not hum or not root or not root:IsA("BasePart") then return nil end
        local hp = hum.Health
        if hp ~= hp or math.abs(hp) == math.huge or hp <= 0 then return nil end
        local stripped = model.Name:gsub("%s*%[[^%]]+%]", ""):gsub("%s+$", "")
        return { model = model, name = stripped, hum = hum, root = root, hp = hp }
    end

    function Combat.findNearestEnemy(nameSet, maxRadius, anchorPos)
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies then return nil end
        local _, _, myRoot = getCharacter()
        local origin = anchorPos or (myRoot and myRoot.Position)
        if not origin then return nil end
        local best, bestDist = nil, math.huge
        for _, model in ipairs(enemies:GetChildren()) do
            local sample = Combat.readEnemy(model)
            if sample and nameSet[sample.name] then
                local d = (sample.root.Position - origin).Magnitude
                if (not maxRadius or d <= maxRadius) and d < bestDist then
                    best, bestDist = sample, d
                end
            end
        end
        return best, bestDist
    end

    function Combat.findGroupTargets(anchor, nameSet)
        local anchorLive = anchor and Combat.readEnemy(anchor.model)
        if not anchorLive then return {} end
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies then return { anchorLive } end

        local radius = type(CONFIG.BringRadius) == "number" and CONFIG.BringRadius or 350
        local targets = {}
        for _, model in ipairs(enemies:GetChildren()) do
            local sample = Combat.readEnemy(model)
            if sample and (model == anchorLive.model
                or (type(nameSet) == "table" and nameSet[sample.name])
                or (type(nameSet) ~= "table" and sample.name == anchorLive.name)) then
                local d = (sample.root.Position - anchorLive.root.Position).Magnitude
                if model == anchorLive.model or d <= radius then
                    sample.groupDistance = d
                    targets[#targets + 1] = sample
                end
            end
        end
        table.sort(targets, function(a, b)
            if a.model == anchorLive.model then return true end
            if b.model == anchorLive.model then return false end
            return (a.groupDistance or math.huge) < (b.groupDistance or math.huge)
        end)
        return targets
    end

    function Combat.bringMobs(targets, anchor)
        if not CONFIG.BringMobs or type(targets) ~= "table" or not anchor then
            releaseMobs()
            return 0
        end

        local _, _, playerRoot = getCharacter()
        local anchorLive = Combat.readEnemy(anchor.model)
        if not playerRoot or not anchorLive then
            releaseMobs()
            return 0
        end
        local radius = type(CONFIG.BringRadius) == "number" and CONFIG.BringRadius or 350
        if (anchorLive.root.Position - playerRoot.Position).Magnitude > radius then
            releaseMobs()
            return 0
        end

        local simulationClaimed = ensureSimulationRadius()
        local group = State.mobGroup
        if group.target ~= anchorLive.model then
            releaseMobs()
            group.target = anchorLive.model
        end
        local now = os.clock()
        local interval = type(CONFIG.BringInterval) == "number" and CONFIG.BringInterval or 0.35
        if now - group.lastAt < interval then return 0 end
        group.lastAt = now

        local anchorPos = anchorLive.root.Position
        local selected = {}
        local grouped = 0
        if not anchorLive.root.Anchored and holdOwnedMob(anchorLive.model, anchorLive.root, simulationClaimed) then
            selected[anchorLive.model] = true
            grouped = 1
            pcall(function()
                anchorLive.root.AssemblyLinearVelocity = Vector3.zero
                anchorLive.root.AssemblyAngularVelocity = Vector3.zero
            end)
        end

        local candidates = {}
        for index, sample in ipairs(targets) do
            local current = Combat.readEnemy(sample.model)
            if current and current.model ~= anchorLive.model
                and not current.root.Anchored
                and ownsMob(current.root, simulationClaimed)
                and (current.root.Position - playerRoot.Position).Magnitude <= radius
                and (current.root.Position - anchorPos).Magnitude <= radius then
                candidates[#candidates + 1] = {
                    target = current,
                    index = index,
                    distance = (current.root.Position - anchorPos).Magnitude,
                }
            end
        end
        table.sort(candidates, function(a, b)
            if a.distance == b.distance then return a.index < b.index end
            return a.distance < b.distance
        end)

        local limit = math.max(1, math.floor(tonumber(CONFIG.BringLimit) or 16))
        local spacing = math.max(0, tonumber(CONFIG.BringSpacing) or 0)
        for i = 1, math.min(#candidates, math.max(0, limit - grouped)) do
            local target = candidates[i].target
            if holdOwnedMob(target.model, target.root, simulationClaimed) then
                selected[target.model] = true
                local destination = CFrame.new(anchorPos)
                if spacing > 0 then
                    local angle = 2 * math.pi * (i - 1) / math.max(1, limit - 1)
                    destination = CFrame.new(anchorPos + Vector3.new(math.cos(angle) * spacing, 0, math.sin(angle) * spacing))
                end
                local ok = pcall(function()
                    target.root.AssemblyLinearVelocity = Vector3.zero
                    target.root.AssemblyAngularVelocity = Vector3.zero
                    target.root.CFrame = destination
                end)
                if ok then grouped = grouped + 1 else restoreMob(target.model) end
            end
        end

        local stale = {}
        for model in pairs(State.mobGroup.originals) do
            if not selected[model] then stale[#stale + 1] = model end
        end
        for _, model in ipairs(stale) do restoreMob(model) end
        return grouped
    end

    function Combat.attack(run, target, tool, candidates, nameSet)
        local current = target and Combat.readEnemy(target.model)
        local char, hum, root = getCharacter()
        if not isActive(run) or not current or current.hp <= 0
            or char ~= State.character or not tool or tool.Parent ~= char or tool.Enabled == false
            or root.Anchored or isGameLocked(char) or not Movement.detached(char, hum, root) then
            return false, "NOT_READY"
        end
        local dist = (root.Position - current.root.Position).Magnitude
        if dist > CONFIG.CombatRange then return false, "OUT_OF_RANGE" end
        local busoReady, busoWhy = Combat.ensureBuso(run)
        if not busoReady then return false, busoWhy end
        local now = os.clock()
        if now - State.lastAttackAt < CONFIG.AttackGap then return false, "COOLDOWN" end

        local ordered, byModel = {}, {}
        local function addTarget(sample)
            if type(sample) ~= "table" or not sample.model then return end
            local live = Combat.readEnemy(sample.model)
            if not live or live.hp <= 0 then return end
            if live.model ~= current.model then
                if type(nameSet) == "table" then
                    if not nameSet[live.name] then return end
                elseif live.name ~= current.name then
                    return
                end
            end
            if (root.Position - live.root.Position).Magnitude > CONFIG.CombatRange then return end
            if byModel[live.model] then return end
            local head = live.model:FindFirstChild("Head")
            if not head or not head:IsA("BasePart") then head = live.root end
            if not head or not head:IsA("BasePart") then return end
            byModel[live.model] = live
            ordered[#ordered + 1] = live
        end

        addTarget(current)
        for _, locked in ipairs(State.lockedTargets) do addTarget(locked) end
        for _, candidate in ipairs(type(candidates) == "table" and candidates or {}) do addTarget(candidate) end
        if #ordered == 0 then return false, "NO_CLOSE_TARGET" end

        local batchSize = math.min(2, math.max(1, math.floor(tonumber(CONFIG.AttackBatchSize) or 2)))
        local batch, selected = {}, {}
        for _, live in ipairs(ordered) do
            if #batch >= batchSize then break end
            if not selected[live.model] then
                selected[live.model] = true
                batch[#batch + 1] = live
            end
        end
        if #batch == 0 then return false, "NO_CLOSE_TARGET" end
        State.lockedTargets = batch

        Combat.load()
        local modules = ReplicatedStorage:FindFirstChild("Modules")
        local net = modules and modules:FindFirstChild("Net")
        local registerAttack = net and net:FindFirstChild("RE/RegisterAttack")
        local registerHit = net and net:FindFirstChild("RE/RegisterHit")
        local flagsAllow = not State.flags or State.flags.COMBAT_REMOTE_THREAD ~= false
        local sendHits = flagsAllow and State.sendHits or nil
        if (not registerHit or not registerHit:IsA("RemoteEvent")) and type(sendHits) ~= "function" then
            return false, "COMBAT_UNAVAILABLE"
        end

        local firstPart, hitList = nil, {}
        for _, live in ipairs(batch) do
            local head = live.model:FindFirstChild("Head")
            if not head or not head:IsA("BasePart") then head = live.root end
            if head and head:IsA("BasePart") then
                firstPart = firstPart or head
                hitList[#hitList + 1] = { live.model, head }
            end
        end
        if not firstPart or #hitList == 0 then return false, "NO_HIT_PART" end

        if registerAttack and registerAttack:IsA("RemoteEvent") then
            local ok, err = pcall(function() registerAttack:FireServer() end)
            if not ok then latchPermission(err); return false, "REMOTE_ERR" end
        end
        if State.combatUtil then
            pcall(function() State.combatUtil:AttackStart(firstPart, 1) end)
            pcall(function()
                State.combatUtil:RunHitDetection(firstPart.Parent or firstPart, 1, {
                    _Object = { Length = 0.2, IsPlaying = true },
                })
            end)
        end
        local sent = false
        if type(sendHits) == "function" then
            local ok, res = pcall(sendHits, firstPart, hitList)
            if ok and res ~= false then sent = true else latchPermission(res) end
        end
        if not sent and registerHit and registerHit:IsA("RemoteEvent") then
            local ok, err = pcall(function() registerHit:FireServer(firstPart, hitList) end)
            if ok then sent = true else latchPermission(err) end
        end
        if not sent then return false, "SEND_FAIL" end
        State.lastAttackAt = now
        return true
    end

    function Combat.killAuraStep()
        if not State.alive or not State.killAura then return 0 end
        local char, hum, root = getCharacter()
        if not char or not hum or not root then return 0 end
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies then return 0 end

        local radius = tonumber(CONFIG.KillAuraRadius) or 500
        local simClaimed = ensureSimulationRadius()
        local closeTargets = {}
        local affected = 0

        for _, model in ipairs(enemies:GetChildren()) do
            local sample = Combat.readEnemy(model)
            if sample and CONFIG.KillAuraTargets[sample.name] then
                local d = (sample.root.Position - root.Position).Magnitude
                if d <= radius then
                    if ownsMob(sample.root, simClaimed) then
                        local ok = pcall(function()
                            sample.root.CanCollide = false
                            sample.hum:ChangeState(Enum.HumanoidStateType.Dead)
                            sample.hum.Health = 0
                            sample.model:BreakJoints()
                        end)
                        if ok then affected = affected + 1 end
                    end
                    if d <= CONFIG.CombatRange then
                        closeTargets[#closeTargets + 1] = sample
                    end
                end
            end
        end

        if #closeTargets > 0 and not root.Anchored and not isGameLocked(char) then
            local now = os.clock()
            if now - State.lastAttackAt >= CONFIG.AttackGap then
                local tool = char:FindFirstChildOfClass("Tool")
                if tool and tool.Enabled ~= false then
                    Combat.load()
                    local modules = ReplicatedStorage:FindFirstChild("Modules")
                    local net = modules and modules:FindFirstChild("Net")
                    local registerAttack = net and net:FindFirstChild("RE/RegisterAttack")
                    local registerHit = net and net:FindFirstChild("RE/RegisterHit")
                    local flagsAllow = not State.flags or State.flags.COMBAT_REMOTE_THREAD ~= false
                    local sendHits = flagsAllow and State.sendHits or nil

                    local batchSize = math.min(2, math.max(1, math.floor(tonumber(CONFIG.AttackBatchSize) or 2)))
                    local firstPart, hitList = nil, {}
                    for i = 1, math.min(#closeTargets, batchSize) do
                        local live = closeTargets[i]
                        local head = live.model:FindFirstChild("Head")
                        if not head or not head:IsA("BasePart") then head = live.root end
                        if head and head:IsA("BasePart") then
                            firstPart = firstPart or head
                            hitList[#hitList + 1] = { live.model, head }
                        end
                    end

                    if firstPart and #hitList > 0 and ((registerHit and registerHit:IsA("RemoteEvent")) or type(sendHits) == "function") then
                        if registerAttack and registerAttack:IsA("RemoteEvent") then
                            pcall(function() registerAttack:FireServer() end)
                        end
                        if State.combatUtil then
                            pcall(function() State.combatUtil:AttackStart(firstPart, 1) end)
                            pcall(function()
                                State.combatUtil:RunHitDetection(firstPart.Parent or firstPart, 1, {
                                    _Object = { Length = 0.2, IsPlaying = true },
                                })
                            end)
                        end
                        local sent = false
                        if type(sendHits) == "function" then
                            local ok, res = pcall(sendHits, firstPart, hitList)
                            if ok and res ~= false then sent = true end
                        end
                        if not sent and registerHit and registerHit:IsA("RemoteEvent") then
                            local ok = pcall(function() registerHit:FireServer(firstPart, hitList) end)
                            if ok then sent = true end
                        end
                        if sent then
                            State.lastAttackAt = now
                            affected = affected + #hitList
                        end
                    end
                end
            end
        end

        return affected
    end

    function Combat.fightEnemy(run, target, stopWhen, labelPrefix, useSkills, nameSet)
        if not target or not target.model then return false, "NO_TARGET" end
        if State.lockedTarget ~= target then
            Combat.releaseGroup()
            State.lockedTarget = target
            State.lockedTargets = { target }
        elseif #State.lockedTargets == 0 then
            State.lockedTargets = { target }
        end

        local lastHp = target.hp
        local lastDamageAt = os.clock()
        local approachStartedAt = os.clock()
        local engagedInRange = false
        local nextFollow = 0
        local lastSkillAt = 0
        local skillKeys = { "Z", "X", "C" }
        local skillIdx = 1

        while isActive(run) do
            if stopWhen and stopWhen() then
                Combat.releaseGroup()
                Movement.cancelHold()
                return false, "STOPPED"
            end
            local live = Combat.readEnemy(target.model)
            if not live then
                Combat.releaseGroup()
                Movement.cancelHold()
                return true, "DEFEATED"
            end
            local char, hum, root = getCharacter()
            if not char or char ~= State.character or not hum or not root then
                Combat.releaseGroup()
                Movement.cancelHold()
                return false, "CHAR_CHANGED"
            end

            local now = os.clock()
            local distToMob = (root.Position - live.root.Position).Magnitude
            if distToMob <= CONFIG.CombatRange then
                if not engagedInRange then
                    engagedInRange = true
                    lastDamageAt = now
                end
            elseif not engagedInRange then
                lastDamageAt = now
                if now - approachStartedAt >= 25 then
                    Combat.releaseGroup()
                    Movement.cancelHold()
                    return false, "APPROACH_TIMEOUT"
                end
            end

            if live.hp < lastHp - 0.5 then
                lastHp = live.hp
                lastDamageAt = now
            elseif engagedInRange and (now - lastDamageAt >= CONFIG.MobStallSeconds) then
                Combat.releaseGroup()
                Movement.cancelHold()
                return false, "STALLED"
            end

            local tool = Combat.equip(run)
            Combat.ensureBuso(run)

            local groupTargets = Combat.findGroupTargets(live, nameSet)
            Combat.bringMobs(groupTargets, live)

            if now >= nextFollow then
                nextFollow = now + CONFIG.FollowSeconds
                local hoverCF = CFrame.new(live.root.Position + Vector3.new(0, CONFIG.HoverY, 0))
                Movement.followStep(run, hoverCF)
            end

            if distToMob <= CONFIG.CombatRange and tool then
                Combat.attack(run, live, tool, groupTargets, nameSet)
                if useSkills and now - lastSkillAt >= 0.65 then
                    lastSkillAt = now
                    Combat.sendKey(skillKeys[skillIdx], 0.05)
                    skillIdx = (skillIdx % #skillKeys) + 1
                end
            end

            report(State.phase, "COMBAT", string.format(
                "%s | Đánh %s (%d con) | HP: %.0f",
                labelPrefix or "COMBAT",
                live.name,
                #groupTargets,
                live.hp
            ))
            if not sleepRun(run, 0.05) then
                Combat.releaseGroup()
                Movement.cancelHold()
                return false, "CANCELLED"
            end
        end

        Combat.releaseGroup()
        Movement.cancelHold()
        return false, "CANCELLED"
    end
end

-- ============================================================================
-- BƯỚC 1: CHUẨN BỊ VOLCANIC MAGNET (DRAGON HUNTER LOGIC TỪ BANANA + TỐI ƯU)
-- ============================================================================
do
    local SCRAP_SET = {}
    for _, n in ipairs(CONFIG.ScrapMobNames) do SCRAP_SET[n] = true end
    local SCRAP_CAMP_ANCHORS = {
        ["Jungle Pirate"] = CFrame.new(-11778, 426, -10592),
        ["Musketeer Pirate"] = CFrame.new(-13282, 496, -9565),
    }

    local WATERFALL_STREAM_CF = CFrame.new(5251.900390625, 17.18115234375, 453.6025390625)
    local ALLOWED_TREE_KEYS = { Z = true, X = true, C = true, V = true }
    local WEAPON_PRIORITY = { "Melee", "Sword", "Gun", "Blox Fruit" }
    local npcManagerModule = nil
    local npcManagerTried = false

    -- Nghe sự kiện thông báo MỚI (Banana: Notifications.ChildAdded) để reset quest ngay khi xong vòng,
    -- tránh tuyệt đối lỗi quét lại thông báo cũ trên màn hình.
    local function watchNotificationItem(item)
        if not item or not State.alive then return end
        task.spawn(function()
            local deadline = os.clock() + 3.5
            while State.alive and item.Parent and os.clock() < deadline do
                local tm = item:FindFirstChild("TranslateMe", true)
                if tm and (tm:IsA("TextLabel") or tm:IsA("TextButton")) then
                    local low = string.lower(tostring(tm.Text or ""))
                    if string.find(low, "head back to the dojo to complete more tasks", 1, true) then
                        State.hunterQuestText = nil
                        return
                    end
                end
                for _, sub in ipairs(item:GetDescendants()) do
                    if sub:IsA("TextLabel") or sub:IsA("TextButton") then
                        local low = string.lower(tostring(sub.Text or ""))
                        if string.find(low, "head back to the dojo to complete more tasks", 1, true) then
                            State.hunterQuestText = nil
                            return
                        end
                    end
                end
                task.wait(0.1)
            end
        end)
    end

    local boundNotifications = nil
    local function bindNotificationsFolder(folder)
        if not folder or folder == boundNotifications then return end
        boundNotifications = folder
        State.conns[#State.conns + 1] = folder.ChildAdded:Connect(watchNotificationItem)
    end

    bindNotificationsFolder(PlayerGui:FindFirstChild("Notifications"))
    State.conns[#State.conns + 1] = PlayerGui.ChildAdded:Connect(function(child)
        if child and child.Name == "Notifications" then
            bindNotificationsFolder(child)
        end
    end)

    -- Tìm NPC Dragon Hunter chuẩn Banana (workspace.NPCs -> ReplicatedStorage.NPCs -> NPCManager an toàn -> fallback CFrame)
    local function findDragonHunterAnchor()
        for _, folder in ipairs({
            workspace:FindFirstChild("NPCs"),
            ReplicatedStorage:FindFirstChild("NPCs"),
        }) do
            local npc = folder and folder:FindFirstChild("Dragon Hunter")
            if npc then
                local hrp = npc:FindFirstChild("HumanoidRootPart") or npc.PrimaryPart
                if hrp and hrp:IsA("BasePart") then
                    return hrp.Position, hrp.CFrame * CFrame.new(0, 4, 4)
                end
                if npc:IsA("Model") then
                    local okPiv, piv = pcall(function() return npc:GetPivot() end)
                    if okPiv and typeof(piv) == "CFrame" then
                        return piv.Position, piv * CFrame.new(0, 4, 4)
                    end
                end
            end
        end

        if not npcManagerTried then
            npcManagerTried = true
            local modNode = ReplicatedStorage:FindFirstChild("NPCManager")
            if modNode and modNode:IsA("ModuleScript") then
                local okReq, mod = pcall(require, modNode)
                if okReq and type(mod) == "table" then npcManagerModule = mod end
            end
        end

        if npcManagerModule and type(npcManagerModule.getNPCsByName) == "function" then
            local okList, list = pcall(npcManagerModule.getNPCsByName, "Dragon Hunter")
            local entry = okList and type(list) == "table" and list[1] or nil
            local inst = entry and entry._modelState and entry._modelState._instance or nil
            if inst then
                local hrp = inst:FindFirstChild("HumanoidRootPart") or inst.PrimaryPart
                if hrp and hrp:IsA("BasePart") then
                    return hrp.Position, hrp.CFrame * CFrame.new(0, 4, 4)
                end
            end
        end

        return CONFIG.DragonHunterPos.Position, CONFIG.DragonHunterPos
    end

    -- DetectEmberTemplate chuẩn Banana (lọc Y > -100, bảng weak-key thay cho IntValue("Ignored"))
    local function detectEmberTemplate()
        local _, _, root = getCharacter()
        local bestObj, bestPart, bestDist = nil, nil, math.huge
        local now = os.clock()
        for _, obj in ipairs(workspace:GetChildren()) do
            local low = string.lower(tostring(obj.Name or ""))
            if (obj.Name == "EmberTemplate" or string.find(low, "blazeember", 1, true))
                and (State.emberBlockedUntil[obj] or 0) <= now then
                local part = obj:IsA("BasePart") and obj
                    or obj:FindFirstChild("Part")
                    or obj:FindFirstChildWhichIsA("BasePart", true)
                if part and part.Parent and part.Position.Y > -100 then
                    local d = root and (root.Position - part.Position).Magnitude or 0
                    if d < bestDist then
                        bestObj, bestPart, bestDist = obj, part, d
                    end
                end
            end
        end
        return bestObj, bestPart, bestDist
    end

    -- Bám đuổi liên tục EmberTemplate.Part.CFrame (Ember bay lên trời nên dùng followStep động cho tới khi mất Parent)
    local function collectEmbers(run, needCount)
        local pickedAny = false
        while isActive(run) do
            local emberObj, part = detectEmberTemplate()
            if not emberObj or not part then break end

            local cur = Inventory.count(CONFIG.BlazeEmberName, false)
            report("MAGNET_EMBER", "WORKING", string.format(
                "Đang đuổi nhặt Blaze Ember (%s/%d)...",
                tostring(cur or "?"), needCount
            ))

            local chaseEnd = os.clock() + 10
            while isActive(run) and emberObj.Parent and part.Parent and part.Position.Y > -100 and os.clock() < chaseEnd do
                if Flow.getPrehistoricIsland() then
                    Movement.cancelHold()
                    return pickedAny
                end
                Movement.followStep(run, CFrame.new(part.Position))
                if not sleepRun(run, 0.05) then break end
            end
            Movement.cancelHold()

            if not emberObj.Parent or not part.Parent then
                pickedAny = true
                State.emberBlockedUntil[emberObj] = os.clock() + 2
                local updated = Inventory.count(CONFIG.BlazeEmberName, true)
                if updated and updated >= needCount then
                    return true
                end
            else
                -- Nếu quá 10s chưa nhặt được quả này thì tạm bỏ qua 3.5s để không kẹt cứng
                State.emberBlockedUntil[emberObj] = os.clock() + 3.5
            end
        end
        return pickedAny
    end

    -- Tìm điểm spawn mob trong workspace._WorldOrigin.EnemySpawns (xoay vòng như DetectPartSpawnMob của Banana)
    local function stripSpawnName(raw)
        return tostring(raw or ""):gsub("%s*%[[^%]]+%]$", ""):gsub(" %p?Lv%.? %d+%p?", "")
    end

    local function findNextMobSpawnPart(targetNames, ignoredTable)
        local wo = workspace:FindFirstChild("_WorldOrigin")
        local spawns = wo and wo:FindFirstChild("EnemySpawns")
        if not spawns then return nil end

        local nameLookup = {}
        if type(targetNames) == "table" then
            for k, v in pairs(targetNames) do
                if type(k) == "number" then nameLookup[tostring(v)] = true
                elseif v then nameLookup[tostring(k)] = true end
            end
        else
            nameLookup[tostring(targetNames)] = true
        end

        local function scan()
            local _, _, root = getCharacter()
            local best, bestDist = nil, math.huge
            for _, part in ipairs(spawns:GetChildren()) do
                if part:IsA("BasePart") and not ignoredTable[part] then
                    local clean = stripSpawnName(part.Name)
                    if nameLookup[clean] or nameLookup[part.Name] then
                        local d = root and (root.Position - part.Position).Magnitude or 0
                        if d < bestDist then
                            best, bestDist = part, d
                        end
                    end
                end
            end
            return best
        end

        local picked = scan()
        if not picked then
            table.clear(ignoredTable)
            picked = scan()
        end
        return picked
    end

    -- DetectTree chuẩn Banana: tìm Model "Tree" trong Waterfall.IslandModel, check AlreadyDestroyedClient,
    -- bắt cả Meshes/bambootree lẫn Meshes/plant1_Icosphere, chọn cây gần nhất chưa thử.
    local function detectTreeModel()
        local map = workspace:FindFirstChild("Map")
        local waterfall = map and map:FindFirstChild("Waterfall")
        local islandModel = waterfall and waterfall:FindFirstChild("IslandModel")
        if not islandModel then return nil, false end

        local _, _, root = getCharacter()
        local origin = root and root.Position or nil

        local function scanBest()
            local best, bestDist = nil, math.huge
            local function walk(container)
                for _, child in ipairs(container:GetChildren()) do
                    if child:IsA("Model")
                        and child.Name == "Tree"
                        and not State.ignoredTrees[child]
                        and not child:GetAttribute("AlreadyDestroyedClient") then
                        local group = child:FindFirstChild("Group")
                        if group and (group:FindFirstChild("Meshes/bambootree") or group:FindFirstChild("Meshes/plant1_Icosphere")) then
                            local okPiv, piv = pcall(function() return child:GetPivot() end)
                            if okPiv and typeof(piv) == "CFrame" then
                                local d = origin and (piv.Position - origin).Magnitude or 0
                                if d < bestDist then
                                    best, bestDist = child, d
                                end
                            end
                        end
                    else
                        if #child:GetChildren() > 0 and not child:IsA("Tool") then
                            walk(child)
                        end
                    end
                end
            end
            walk(islandModel)
            return best
        end

        local tree = scanBest()
        if not tree then
            table.clear(State.ignoredTrees)
            tree = scanBest()
        end
        return tree, true
    end

    -- Xoay skill phá cây theo CD thật trên PlayerGui.Main.Skills (AutoAllSkill + CheckCDSkillTransformation đã sửa ngoặc)
    local fallbackTreeKeys = { "Z", "X", "C" }
    local fallbackTreeIdx = 1
    local lastTreeSkillAt = 0

    local function findToolByTip(tip)
        local char = getCharacter()
        local backpack = Player:FindFirstChildOfClass("Backpack")
        for _, container in ipairs({ char, backpack }) do
            if container then
                for _, tool in ipairs(container:GetChildren()) do
                    if tool:IsA("Tool") and tostring(tool.ToolTip or "") == tip then
                        return tool
                    end
                end
            end
        end
        return nil
    end

    local function equipSpecificTool(tool)
        local char, hum = getCharacter()
        if not char or not hum or not tool then return false end
        if hum.Sit then return false end
        if tool.Parent ~= char then
            pcall(function() hum:EquipTool(tool) end)
            task.wait(0.06)
        end
        return tool.Parent == char
    end

    local function findReadySkillOnHUD(tool, skillsGui)
        local weaponFrame = skillsGui and skillsGui:FindFirstChild(tool.Name)
        if not weaponFrame then return nil end
        for _, keyName in ipairs({ "Z", "X", "C", "V" }) do
            local frame = weaponFrame:FindFirstChild(keyName)
            if frame and frame:IsA("Frame") and ALLOWED_TREE_KEYS[frame.Name] then
                local title = frame:FindFirstChild("Title")
                local cooldown = frame:FindFirstChild("Cooldown")
                local titleText = title and tostring(title.Text or "") or ""
                if title
                    and not string.find(titleText, "Transformation", 1, true)
                    and not string.find(titleText, "Awakening", 1, true)
                    and title.TextColor3 == Color3.new(1, 1, 1)
                    and cooldown and cooldown:IsA("GuiObject") then
                    local sz = cooldown.Size
                    local ready = (sz == UDim2.new(0, 0, 1, -1))
                        or (sz == UDim2.new(1, 0, 1, -1))
                        or (sz.X.Scale <= 0.02 and sz.X.Offset <= 1)
                    if ready then
                        return frame.Name
                    end
                end
            end
        end
        return nil
    end

    local function fireTreeSkills(run, aimPos)
        local now = os.clock()
        local cam = workspace.CurrentCamera
        if cam and aimPos then
            pcall(function()
                local camPos = cam.CFrame.Position
                if (camPos - aimPos).Magnitude > 0.5 then
                    cam.CFrame = CFrame.lookAt(camPos, aimPos)
                end
            end)
        end

        local mainGui = PlayerGui:FindFirstChild("Main")
        local skillsGui = mainGui and mainGui:FindFirstChild("Skills")

        if skillsGui then
            -- Nếu vũ khí chưa được cache khung Skills lần đầu thì equip lướt để game tạo UI CD
            for _, tip in ipairs(WEAPON_PRIORITY) do
                local tool = findToolByTip(tip)
                if tool and not skillsGui:FindFirstChild(tool.Name) then
                    equipSpecificTool(tool)
                    Combat.ensureBuso(run)
                    Combat.clickM1(tool)
                    return
                end
            end

            if now - lastTreeSkillAt >= 0.18 then
                for _, tip in ipairs(WEAPON_PRIORITY) do
                    local tool = findToolByTip(tip)
                    if tool then
                        local readyKey = findReadySkillOnHUD(tool, skillsGui)
                        if readyKey then
                            if equipSpecificTool(tool) then
                                Combat.ensureBuso(run)
                                lastTreeSkillAt = os.clock()
                                Combat.clickM1(tool)
                                Combat.sendKey(readyKey, 0.05)
                                return
                            end
                        end
                    end
                end
            end
        end

        -- Fallback luôn giữ Dragon Talon đánh M1 + Z/X/C nếu mọi skill đang hồi hoặc HUD khác cấu trúc
        local melee = Combat.equip(run)
        Combat.ensureBuso(run)
        Combat.clickM1(melee)
        if now - lastTreeSkillAt >= 0.45 then
            lastTreeSkillAt = now
            Combat.sendKey(fallbackTreeKeys[fallbackTreeIdx], 0.05)
            fallbackTreeIdx = (fallbackTreeIdx % #fallbackTreeKeys) + 1
        end
    end

    -- Phân loại nội dung questText của Dragon Hunter
    local function classifyHunterText(rawText)
        if type(rawText) ~= "string" then return "NONE", nil end
        local trimmed = cleanText(rawText, 200)
        if trimmed == "" then return "NONE", nil end
        local low = string.lower(trimmed)
        if low == "none" or string.find(low, "no quest", 1, true) then
            return "NONE", nil
        end
        if string.find(low, "head back to the dojo", 1, true) or string.find(low, "complete more tasks", 1, true) then
            return "COMPLETE", nil
        end
        if string.find(low, "hydra enforcer", 1, true) then
            return "KILL", "Hydra Enforcer"
        end
        if string.find(low, "venomous assailant", 1, true) then
            return "KILL", "Venomous Assailant"
        end
        if string.find(low, "trees", 1, true) or string.find(low, "destroy", 1, true) then
            return "TREE", nil
        end
        return "ACTIVE_UNKNOWN", nil
    end

    local function extractHunterReplyText(res)
        if res == "Locked" then return "LOCKED", nil end
        if type(res) == "string" then
            if string.lower(res) == "locked" then return "LOCKED", nil end
            return "OK", res
        end
        if type(res) == "table" then
            if res.Locked == true then return "LOCKED", nil end
            if type(res.Text) == "string" and res.Text ~= "" then
                return "OK", res.Text
            end
        end
        return "EMPTY", nil
    end

    -- Tới sát Dragon Hunter (<= 8 studs như Banana) rồi Check -> nếu trống/xong thì RequestQuest và lưu ngay res.Text!
    local function acquireDragonHunterQuest(run, curEmber)
        local npcPos, npcCF = findDragonHunterAnchor()
        local _, _, root = getCharacter()
        if not root then return false, "NO_CHAR" end

        if (root.Position - npcPos).Magnitude > 8 then
            report("MAGNET_EMBER", "WORKING", string.format(
                "Blaze Ember %s/%d -> bay tới Dragon Hunter nhận/trả nhiệm vụ...",
                tostring(curEmber or "?"), CONFIG.BlazeEmberNeed
            ))
            local moved, whyMove = Movement.waitFor(run, npcCF, 8, function()
                return detectEmberTemplate() ~= nil or Flow.getPrehistoricIsland() ~= nil
            end, false)
            if detectEmberTemplate() ~= nil then return true, "EMBER_NEARBY" end
            if Flow.getPrehistoricIsland() then return true, "ISLAND_EXISTS" end
            if not moved then
                local _, _, rNow = getCharacter()
                if not rNow or (rNow.Position - npcPos).Magnitude > 12 then
                    return false, "NPC_MOVE:" .. tostring(whyMove)
                end
            end
        end

        local checkJob, checkWhy = Broker.dispatch(run, "RF/DragonHunter", table.pack({ Context = "Check" }), nil, "DH_CHECK")
        if not checkJob then return false, tostring(checkWhy) end
        local okCheck, checkRes = Broker.await(run, checkJob)
        if not okCheck then return false, tostring(checkRes) end

        local checkKind, checkText = extractHunterReplyText(checkRes)
        if checkKind == "LOCKED" then
            return false, "DRAGON_HUNTER_LOCKED"
        end

        local qType = "NONE"
        if checkKind == "OK" and checkText then
            qType = classifyHunterText(checkText)
        end

        if qType == "KILL" or qType == "TREE" then
            State.hunterQuestText = checkText
            State.hunterAcceptedAt = os.clock()
            State.hunterEmberStart = Inventory.count(CONFIG.BlazeEmberName, false)
            report("MAGNET_EMBER", "WORKING", "Đang giữ quest Dragon Hunter: " .. cleanText(checkText, 95))
            return true, "EXISTING_QUEST"
        end

        -- Chưa có quest hoặc quest cũ đã xong ("Head back to the Dojo...") -> gọi RequestQuest ngay tại NPC
        local reqJob, reqWhy = Broker.dispatch(run, "RF/DragonHunter", table.pack({ Context = "RequestQuest" }), nil, "DH_REQUEST")
        if not reqJob then return false, tostring(reqWhy) end
        local okReq, reqRes = Broker.await(run, reqJob)
        if not okReq then return false, tostring(reqRes) end
        State.lastHunterRequestAt = os.clock()

        local reqKind, reqText = extractHunterReplyText(reqRes)
        if reqKind == "LOCKED" then
            return false, "DRAGON_HUNTER_LOCKED"
        end

        -- Nếu RequestQuest vừa đóng vai trò trả quest cũ và chưa trả Text mới, gọi RequestQuest/Check thêm 1 nhịp ngay tại NPC
        local newType = (reqKind == "OK" and reqText) and classifyHunterText(reqText) or "NONE"
        if newType ~= "KILL" and newType ~= "TREE" then
            sleepRun(run, 0.35)
            local job2 = Broker.dispatch(run, "RF/DragonHunter", table.pack({ Context = "RequestQuest" }), nil, "DH_REQUEST_2")
            if job2 then
                local ok2, res2 = Broker.await(run, job2)
                if ok2 then
                    local k2, t2 = extractHunterReplyText(res2)
                    if k2 == "LOCKED" then return false, "DRAGON_HUNTER_LOCKED" end
                    if k2 == "OK" and t2 then
                        reqText = t2
                        newType = classifyHunterText(t2)
                    end
                end
            end
        end

        if newType ~= "KILL" and newType ~= "TREE" then
            local jobChk = Broker.dispatch(run, "RF/DragonHunter", table.pack({ Context = "Check" }), nil, "DH_VERIFY")
            if jobChk then
                local okC, resC = Broker.await(run, jobChk)
                if okC then
                    local kC, tC = extractHunterReplyText(resC)
                    if kC == "OK" and tC then
                        reqText = tC
                        newType = classifyHunterText(tC)
                    end
                end
            end
        end

        if newType == "KILL" or newType == "TREE" then
            State.hunterQuestText = reqText
            State.hunterAcceptedAt = os.clock()
            State.hunterEmberStart = Inventory.count(CONFIG.BlazeEmberName, true)
            table.clear(State.ignoredTrees)
            table.clear(State.ignoredMobSpawns)
            report("MAGNET_EMBER", "WORKING", "Đã nhận quest Dragon Hunter: " .. cleanText(reqText, 95))
            return true, "QUEST_ACCEPTED"
        end

        sleepRun(run, 0.8)
        return false, "QUEST_TEXT_EMPTY"
    end

    local function findCampSpawnPart(mobName)
        local wo = workspace:FindFirstChild("_WorldOrigin")
        local spawns = wo and wo:FindFirstChild("EnemySpawns")
        if not spawns then return nil end
        local _, _, root = getCharacter()
        local best, bestDist = nil, math.huge
        for _, part in ipairs(spawns:GetChildren()) do
            if part:IsA("BasePart") then
                local clean = stripSpawnName(part.Name)
                if clean == mobName or part.Name == mobName then
                    local d = root and (root.Position - part.Position).Magnitude or 0
                    if d < bestDist then
                        best, bestDist = part, d
                    end
                end
            end
        end
        return best
    end

    local function farmScrapMetal(run)
        local visitedCamps = {}
        while isActive(run) do
            if Flow.getPrehistoricIsland() then return true, "ISLAND_EXISTS" end
            local count = Inventory.count(CONFIG.ScrapMetalName, true)
            if count and count >= CONFIG.ScrapMetalNeed then return true, "DONE" end

            local enemy = Combat.findNearestEnemy(SCRAP_SET, 3000)
            if enemy then
                visitedCamps[enemy.name] = true
                Combat.fightEnemy(run, enemy, function()
                    return Flow.getPrehistoricIsland() ~= nil
                end, string.format("Scrap Metal %s/%d", tostring(count or "?"), CONFIG.ScrapMetalNeed), false, SCRAP_SET)
            else
                -- Chuyển bãi theo tên mob (Jungle Pirate <-> Musketeer Pirate) như 3nnrealmain, không bay lòng vòng từng cọc lẻ
                local nextMob = nil
                for _, mobName in ipairs(CONFIG.ScrapMobNames) do
                    if not visitedCamps[mobName] then
                        nextMob = mobName
                        break
                    end
                end
                if not nextMob then
                    table.clear(visitedCamps)
                    nextMob = CONFIG.ScrapMobNames[1]
                end
                visitedCamps[nextMob] = true

                local spawnPart = findCampSpawnPart(nextMob)
                local destCF = (spawnPart and (spawnPart.CFrame * CFrame.new(0, 50, 0)))
                    or SCRAP_CAMP_ANCHORS[nextMob]
                    or CONFIG.ScrapFarmPos
                report("MAGNET_SCRAP", "WORKING", string.format(
                    "Scrap Metal %s/%d -> chuyển bãi %s...",
                    tostring(count or "?"), CONFIG.ScrapMetalNeed, tostring(nextMob)
                ))
                Movement.waitFor(run, destCF, 45, function()
                    return Combat.findNearestEnemy(SCRAP_SET, 1200) ~= nil or Flow.getPrehistoricIsland() ~= nil
                end, false, 20)
                sleepRun(run, 0.4)
            end
        end
        return false, "CANCELLED"
    end

    local function farmBlazeEmber(run)
        while isActive(run) do
            if Flow.getPrehistoricIsland() then return true, "ISLAND_EXISTS" end

            -- 1. Ưu tiên cao nhất: có EmberTemplate ngoài map thì đuổi nhặt ngay (y nguyên Banana)
            if detectEmberTemplate() then
                collectEmbers(run, CONFIG.BlazeEmberNeed)
            end

            local count = Inventory.count(CONFIG.BlazeEmberName, true)
            if count and count >= CONFIG.BlazeEmberNeed then
                return true, "DONE"
            end

            -- Fallback an toàn: nếu 1 vòng quest đã nhặt đủ +3 Ember từ mốc nhận mới và không còn Ember rơi ngoài map,
            -- chủ động xóa cache quest để về Dragon Hunter nhận vòng kế (phòng trường hợp hụt thông báo UI).
            if State.hunterQuestText and State.hunterEmberStart ~= nil and count ~= nil then
                if (count - State.hunterEmberStart) >= 3 and not detectEmberTemplate() then
                    State.hunterQuestText = nil
                end
            end

            -- 2. Chưa có quest đang lưu -> về Dragon Hunter Check / RequestQuest và giữ nguyên questText (KHÔNG gọi Check lặp mỗi nhịp!)
            if not State.hunterQuestText then
                local okQ, whyQ = acquireDragonHunterQuest(run, count)
                if not okQ then
                    if whyQ == "DRAGON_HUNTER_LOCKED" then
                        report("MAGNET_LOCKED", "ERROR", "Dragon Hunter đang bị khóa -> không thể farm Blaze Ember!")
                        return false, "DRAGON_HUNTER_LOCKED"
                    end
                    report("MAGNET_EMBER", "WAIT", "Chờ nhận lại quest Dragon Hunter (" .. tostring(whyQ) .. ")...")
                    sleepRun(run, 0.8)
                end
                continue
            end

            -- 3. Giải quyết mục tiêu theo đúng State.hunterQuestText đã lưu
            local qType, qTarget = classifyHunterText(State.hunterQuestText)
            if qType == "NONE" or qType == "COMPLETE" or qType == "ACTIVE_UNKNOWN" then
                State.hunterQuestText = nil
                continue
            end

            if qType == "KILL" and qTarget then
                local targetSet = { [qTarget] = true }
                local enemy = Combat.findNearestEnemy(targetSet, 3500)
                if enemy then
                    Combat.fightEnemy(run, enemy, function()
                        return detectEmberTemplate() ~= nil
                            or State.hunterQuestText == nil
                            or Flow.getPrehistoricIsland() ~= nil
                    end, string.format("Blaze Ember %s/%d", tostring(count or "?"), CONFIG.BlazeEmberNeed), false, targetSet)
                    if detectEmberTemplate() then
                        collectEmbers(run, CONFIG.BlazeEmberNeed)
                    end
                else
                    -- Xoay vòng qua từng điểm EnemySpawns của đúng loại mob (Hydra Enforcer / Venomous Assailant) như Banana
                    local spawnPart = findNextMobSpawnPart(qTarget, State.ignoredMobSpawns)
                    local destCF = spawnPart and (spawnPart.CFrame * CFrame.new(0, 60, 0)) or CONFIG.HydraMobFarmPos
                    if spawnPart then State.ignoredMobSpawns[spawnPart] = true end

                    report("MAGNET_EMBER", "WORKING", string.format(
                        "Blaze Ember %s/%d -> tuần điểm spawn %s...",
                        tostring(count or "?"), CONFIG.BlazeEmberNeed, qTarget
                    ))
                    Movement.waitFor(run, destCF, 75, function()
                        return Combat.findNearestEnemy(targetSet, 1500) ~= nil
                            or detectEmberTemplate() ~= nil
                            or State.hunterQuestText == nil
                            or Flow.getPrehistoricIsland() ~= nil
                    end, false, 22)
                    sleepRun(run, 0.5)
                end
            elseif qType == "TREE" then
                local tree, islandLoaded = detectTreeModel()
                if not islandLoaded then
                    -- Chưa stream Waterfall.IslandModel -> bay tới tọa độ Waterfall của Banana (KHÔNG bay ngược về NPC!)
                    report("MAGNET_EMBER", "WORKING", string.format(
                        "Blaze Ember %s/%d -> bay tới Waterfall tải khu cây...",
                        tostring(count or "?"), CONFIG.BlazeEmberNeed
                    ))
                    Movement.waitFor(run, WATERFALL_STREAM_CF, 35, function()
                        local _, loadedNow = detectTreeModel()
                        return loadedNow
                            or detectEmberTemplate() ~= nil
                            or State.hunterQuestText == nil
                            or Flow.getPrehistoricIsland() ~= nil
                    end, false, 25)
                elseif tree and tree.Parent then
                    State.ignoredTrees[tree] = true
                    local isPlant = tree:FindFirstChild("Meshes/plant1_Icosphere", true) ~= nil
                    local okPiv, piv0 = pcall(function() return tree:GetPivot() end)
                    if okPiv and typeof(piv0) == "CFrame" then
                        local standPos0 = isPlant
                            and (piv0 * CFrame.new(4, 0, 0)).Position
                            or (piv0 * CFrame.new(5, -20, 0)).Position
                        local aimPos0 = isPlant
                            and piv0.Position
                            or (piv0 * CFrame.new(0, -20, 0)).Position
                        local approachCF = CFrame.lookAt(standPos0, aimPos0)

                        report("MAGNET_EMBER", "WORKING", string.format(
                            "Blaze Ember %s/%d -> tiếp cận %s...",
                            tostring(count or "?"), CONFIG.BlazeEmberNeed,
                            isPlant and "cây Plant" or "gốc Bamboo (Y-20)"
                        ))

                        Movement.waitFor(run, approachCF, 18, function()
                            return not tree.Parent
                                or tree:GetAttribute("AlreadyDestroyedClient") == true
                                or detectEmberTemplate() ~= nil
                                or State.hunterQuestText == nil
                                or Flow.getPrehistoricIsland() ~= nil
                        end, false, 16)

                        local treeStart = os.clock()
                        while isActive(run)
                            and tree.Parent
                            and not tree:GetAttribute("AlreadyDestroyedClient")
                            and State.hunterQuestText ~= nil
                            and not detectEmberTemplate()
                            and not Flow.getPrehistoricIsland()
                            and (os.clock() - treeStart) < 15 do

                            local okNow, piv = pcall(function() return tree:GetPivot() end)
                            if not okNow or typeof(piv) ~= "CFrame" then break end

                            local standPos = isPlant
                                and (piv * CFrame.new(4, 0, 0)).Position
                                or (piv * CFrame.new(5, -20, 0)).Position
                            local aimPos = isPlant
                                and piv.Position
                                or (piv * CFrame.new(0, -20, 0)).Position

                            Movement.followStep(run, CFrame.lookAt(standPos, aimPos))

                            local _, _, rNow = getCharacter()
                            if rNow and (rNow.Position - standPos).Magnitude < 50 then
                                fireTreeSkills(run, aimPos)
                            end

                            report("MAGNET_EMBER", "COMBAT", string.format(
                                "Blaze Ember %s/%d | Phá %s (%.0f/15s)...",
                                tostring(count or "?"), CONFIG.BlazeEmberNeed,
                                isPlant and "Plant" or "Bamboo",
                                os.clock() - treeStart
                            ))
                            if not sleepRun(run, 0.06) then break end
                        end
                        Movement.cancelHold()
                    end

                    if detectEmberTemplate() then
                        collectEmbers(run, CONFIG.BlazeEmberNeed)
                    end
                else
                    -- Khu Waterfall đã tải nhưng cây đang chờ hồi lại -> giữ tại Waterfall chờ cây/Ember, không quay về NPC
                    report("MAGNET_EMBER", "WAIT", "Đang chờ cây quanh Waterfall hồi lại...")
                    Movement.waitFor(run, WATERFALL_STREAM_CF, 40, function()
                        local tNow = detectTreeModel()
                        return tNow ~= nil
                            or detectEmberTemplate() ~= nil
                            or State.hunterQuestText == nil
                    end, false, 10)
                    sleepRun(run, 0.5)
                end
            end
        end
        return false, "CANCELLED"
    end

    function Flow.ensureMagnet(run)
        local magCount = Inventory.count(CONFIG.MagnetName, true)
        if magCount and magCount >= 1 then return true, "ALREADY_OWNED" end

        local okScrap, whyScrap = farmScrapMetal(run)
        if not okScrap then return false, whyScrap end
        if whyScrap == "ISLAND_EXISTS" then return true, "ISLAND_EXISTS" end

        local okEmber, whyEmber = farmBlazeEmber(run)
        if not okEmber then return false, whyEmber end
        if whyEmber == "ISLAND_EXISTS" then return true, "ISLAND_EXISTS" end

        -- Đủ 10 Scrap Metal + 15 Blaze Ember -> tới sát Dragon Hunter (<= 8 studs) và gọi RF/Craft
        for attempt = 1, 3 do
            if not isActive(run) then return false, "CANCELLED" end
            if Flow.getPrehistoricIsland() then return true, "ISLAND_EXISTS" end
            local nowMag = Inventory.count(CONFIG.MagnetName, true)
            if nowMag and nowMag >= 1 then return true, "CRAFTED" end

            report("MAGNET_CRAFT", "WORKING", "Đủ 10 Scrap + 15 Ember -> đang craft Volcanic Magnet (lần " .. tostring(attempt) .. ")...")
            local npcPos, npcCF = findDragonHunterAnchor()
            local moved = Movement.waitFor(run, npcCF, 10, nil, false)
            local _, _, rNow = getCharacter()
            if moved or (rNow and (rNow.Position - npcPos).Magnitude <= 12) then
                local job = Broker.dispatch(run, "RF/Craft", table.pack("Craft", CONFIG.MagnetName, 1, {}), nil, "CRAFT_MAGNET")
                if job then Broker.await(run, job) end
                sleepRun(run, 1.5)
                local afterMag = Inventory.count(CONFIG.MagnetName, true)
                if afterMag and afterMag >= 1 then
                    report("MAGNET_CRAFT", "WORKING", "Đã craft & xác nhận Volcanic Magnet trong kho!")
                    return true, "CRAFTED"
                end
            end
            sleepRun(run, 1.0)
        end
        return false, "CRAFT_NOT_CONFIRMED"
    end
end

-- ============================================================================
-- BƯỚC 2: MUA THUYỀN -> PIVOTTO MŨI THẲNG (Y + 105) RA DANGER 6 & TÌM ĐẢO
-- ============================================================================
do
    function Flow.getPrehistoricIsland()
        local map = workspace:FindFirstChild("Map")
        if not map then return nil end
        local direct = map:FindFirstChild("PrehistoricIsland")
        if direct and direct.Parent then return direct end
        return map:FindFirstChild("PrehistoricIsland", true)
    end

    local function syncLiveCharacter()
        local char, hum, root = getCharacter()
        if not char or not hum or not root then return nil, nil, nil end
        if State.character ~= char then
            State.character = char
            if State.buyLedger and State.buyLedger.actor ~= char then
                State.buyLedger = nil
            end
        end
        return char, hum, root
    end

    local function atTikiDock(run)
        local char, hum, root = syncLiveCharacter()
        if not isActive(run) or not char or char ~= State.character or not root or root.Anchored
            or inSubmergedRegion(root.Position) or (root.Position - CONFIG.BoatShop.Position).Magnitude > 10
            or isGameLocked(char) or not Movement.detached(char, hum, root) then
            return false
        end
        return true
    end

    local function waitForRespawn(run, oldChar)
        local waitSpawn = os.clock() + 20
        while isActive(run) and os.clock() < waitSpawn do
            local c, h, r = getCharacter()
            if c and (oldChar == nil or c ~= oldChar) and h and h.Health > 0 and r then
                State.character = c
                if State.buyLedger and State.buyLedger.actor ~= c then
                    State.buyLedger = nil
                end
                sleepRun(run, 0.8)
                return true
            end
            task.wait(0.25)
        end
        local c = syncLiveCharacter()
        return c ~= nil
    end

    local function resetCharacterForBoat(run, reason)
        Combat.releaseGroup()
        Movement.cancel()
        Boat.release("reset-buy-boat")
        if State.boat then
            State.obsoleteBoats[State.boat] = true
            State.boat = nil
        end
        State.buyLedger = nil
        report("BOAT_RESET", "WORKING", string.format(
            "Cần mua tàu (%s) -> Reset nhân vật về mua lại thuyền...",
            tostring(reason)
        ))
        local oldChar, oldHum = getCharacter()
        if oldChar and oldHum and oldHum.Health > 0 then
            pcall(function() oldHum.Health = 0 end)
            local waitDead = os.clock() + 8
            while isActive(run) and os.clock() < waitDead do
                local c = Player.Character
                if not c or c ~= oldChar then break end
                local h = c:FindFirstChildOfClass("Humanoid")
                if not h or h.Health <= 0 then break end
                task.wait(0.2)
            end
        end
        return waitForRespawn(run, oldChar)
    end

    function Flow.acquireBoat(run)
        local _, _, root0 = syncLiveCharacter()
        if not root0 then
            if not waitForRespawn(run, nil) then return nil, "NO_CHAR" end
            _, _, root0 = syncLiveCharacter()
            if not root0 then return nil, "NO_CHAR" end
        end

        if State.boat and not Boat.isAliveOwned(State.boat) then
            State.obsoleteBoats[State.boat] = true
            State.boat = nil
        end
        local existing = Boat.find(CONFIG.NearbyBoatRadius)
        if existing and not State.needsFreshBoat then
            State.boat = existing
            return existing
        end

        local distToDock = (root0.Position - CONFIG.BoatShop.Position).Magnitude
        if distToDock > CONFIG.ResetBuyBoatDistance then
            resetCharacterForBoat(run, string.format("%.0f studs tới Tiki", distToDock))
            if not isActive(run) then return nil, "CANCELLED" end
            if Flow.getPrehistoricIsland() then return nil, "ISLAND_FOUND" end
            syncLiveCharacter()
            local afterResetBoat = Boat.find(CONFIG.NearbyBoatRadius)
            if afterResetBoat and not State.needsFreshBoat then
                State.boat = afterResetBoat
                return afterResetBoat
            end
        end

        report("BOAT_DOCK", "WORKING", State.needsFreshBoat
            and "Cần mua tàu mới -> tới bến Tiki..."
            or "Chưa có tàu owned -> tới bến Tiki...")

        if not atTikiDock(run) then
            local moved, why = Movement.waitFor(run, CONFIG.BoatShop, 10, function()
                return Flow.getPrehistoricIsland() ~= nil
            end, false)
            if Flow.getPrehistoricIsland() then return nil, "ISLAND_FOUND" end
            if not moved and not atTikiDock(run) then return nil, "DOCK_MOVE:" .. tostring(why) end
        end

        while isActive(run) do
            if Flow.getPrehistoricIsland() then return nil, "ISLAND_FOUND" end
            local liveChar, liveHum = syncLiveCharacter()
            if not liveChar then
                if not waitForRespawn(run, nil) then return nil, "NO_CHAR" end
                continue
            end
            if liveHum and liveHum.SeatPart ~= nil then
                Movement.leaveSeat(run, liveHum.SeatPart)
            end
            if State.nativeJob and not State.nativeJob.done then
                Broker.await(run, State.nativeJob)
            end
            if not isActive(run) then return nil, "CANCELLED" end

            local found = Boat.find(CONFIG.NearbyBoatRadius)
            if found then
                local ledger = State.buyLedger
                if not State.needsFreshBoat
                    or (ledger and ledger.issued and ledger.before and not ledger.before[found] and ledger.actor == State.character) then
                    State.needsFreshBoat = false
                    State.buyLedger = nil
                    State.boat = found
                    return found
                end
            end

            local ledger = State.buyLedger
            if ledger and ledger.issued then
                if ledger.returnedAt and os.clock() - ledger.returnedAt >= CONFIG.SpawnSeconds + 4 then
                    State.buyLedger = nil
                    report("BUY_RETRY", "WAIT", "Chưa thấy tàu mới spawn, chuẩn bị thử mua lại...")
                else
                    report("BUY_WAIT_SPAWN", "WORKING", "Đã gửi BuyBoat(PirateBrigade), đang chờ tàu owned spawn...")
                end
            else
                local gap = CONFIG.BuyGap - (os.clock() - State.lastBuyAt)
                if gap > 0 then
                    report("BUY_COOLDOWN", "WAIT", string.format("Chờ cooldown mua tàu: %.0fs", gap))
                elseif atTikiDock(run) then
                    local before = Boat.ownedSet()
                    if State.needsFreshBoat then
                        for m in pairs(before) do State.obsoleteBoats[m] = true end
                    end
                    local purchase = { issued = false, result = nil, before = before, actor = State.character }
                    State.buyLedger = purchase
                    report("BUY_BOAT", "WORKING", "Đang gọi BuyBoat(PirateBrigade) tại Tiki...")
                    local job, why = Broker.dispatch(run, "CommF_", table.pack("BuyBoat", CONFIG.BoatType), function()
                        return atTikiDock(run) and not Boat.find(CONFIG.NearbyBoatRadius)
                    end, "BUY_BOAT", purchase)
                    if job then
                        Broker.await(run, job)
                    elseif not purchase.issued then
                        State.buyLedger = nil
                        report("BUY_WAIT", "WAIT", tostring(why))
                    end
                else
                    Movement.waitFor(run, CONFIG.BoatShop, 10, nil, false)
                end
            end
            if not sleepRun(run, 0.3) then return nil, "CANCELLED" end
        end
        return nil, "CANCELLED"
    end

    -- Chạy tìm Prehistoric Island bằng PivotTo (Y + 105) + xoay thẳng mũi + noclip hướng OUTWARD_DIR
    function Flow.searchPrehistoricIsland(run)
        while isActive(run) do
            if Flow.getPrehistoricIsland() then
                Boat.release("island-found")
                Movement.leaveSeat(run)
                return true, "ISLAND_FOUND"
            end

            local boat, whyBoat = Flow.acquireBoat(run)
            if whyBoat == "ISLAND_FOUND" or Flow.getPrehistoricIsland() then
                Boat.release("island-found")
                Movement.leaveSeat(run)
                return true, "ISLAND_FOUND"
            end
            if not boat then
                report("BOAT_WAIT", "WAIT", "Chưa lấy được tàu: " .. tostring(whyBoat))
                if not sleepRun(run, 1.0) then return false, "CANCELLED" end
                continue
            end

            local boarded, whyBoard = Boat.board(run, boat, function()
                return Flow.getPrehistoricIsland() ~= nil
            end)
            if Flow.getPrehistoricIsland() then
                Boat.release("island-found")
                Movement.leaveSeat(run)
                return true, "ISLAND_FOUND"
            end
            if not boarded then
                Boat.release("board-retry")
                report("BOARD_RETRY", "WAIT", "Chưa lên được ghế lái (" .. tostring(whyBoard) .. "), thử lại...")
                if not sleepRun(run, 0.8) then return false, "CANCELLED" end
                continue
            end

            local seat = Boat.seat(boat)
            local nav = nil

            while isActive(run) do
                if Flow.getPrehistoricIsland() then
                    Boat.release("island-found")
                    Movement.leaveSeat(run, seat)
                    return true, "ISLAND_FOUND"
                end

                local leaseOk, leaseWhy = Boat.validLease()
                if not leaseOk then
                    Boat.cancelWhole("lease-lost")
                    report("LEASE_LOST", "WAIT", "Mất trạng thái ngồi tàu (" .. tostring(leaseWhy) .. ")...")
                    break
                end

                if not nav or nav.finished then
                    local legTarget = seat.Position + OUTWARD_DIR * 60000
                    local startedNav, navErr = Boat.beginWhole(run, boat, legTarget)
                    if not startedNav then
                        report("PIVOT_RETRY", "WAIT", "Lỗi PivotTo (" .. tostring(navErr) .. ")...")
                        Boat.cancelWhole("pivot-err")
                        break
                    end
                    nav = startedNav
                end

                local distFromDock = flatDistance(seat.Position, CONFIG.BoatShop.Position)
                local isD6, dLevel = Compass6.isLevel6()
                report(isD6 and "DANGER6_PIVOT" or "SAIL_TO_D6", "WORKING", string.format(
                    "PivotTo mũi thẳng Y+%d (Danger: %s | %.0f studs từ Tiki)",
                    CONFIG.ShipPivotYOffset, tostring(dLevel or "?"), distFromDock
                ))
                if not sleepRun(run, 0.1) then break end
            end

            Boat.cancelWhole("loop-exit")
        end

        return false, "CANCELLED"
    end
end

-- ============================================================================
-- BƯỚC 3, 4, 5: KÍCH HOẠT FOSSIL -> THỦ VOLCANO -> NHẶT >= 3 DINOSAUR BONES
-- ============================================================================
do
    local function registerDinoBone(obj)
        if obj and obj.Name == "DinoBone" then
            State.dinoBoneRegistry[obj] = true
        end
    end

    local function ensureDinoBoneRegistry()
        if State.dinoBoneInit then return end
        State.dinoBoneInit = true
        for _, obj in ipairs(workspace:GetDescendants()) do
            registerDinoBone(obj)
        end
        State.conns[#State.conns + 1] = workspace.DescendantAdded:Connect(registerDinoBone)
        State.conns[#State.conns + 1] = workspace.DescendantRemoving:Connect(function(obj)
            State.dinoBoneRegistry[obj] = nil
        end)
    end

    local function getInstancePos(inst)
        if not inst or not inst.Parent then return nil end
        if inst:IsA("BasePart") then return inst.Position end
        if inst:IsA("Model") then
            local ok, piv = pcall(function() return inst:GetPivot() end)
            if ok and typeof(piv) == "CFrame" then return piv.Position end
        end
        local part = inst:FindFirstChildWhichIsA("BasePart", true)
        return part and part.Position or nil
    end

    local function getRelic(island)
        local core = island and island:FindFirstChild("Core")
        return core and core:FindFirstChild("PrehistoricRelic") or nil
    end

    local function getRelicHealthPercent(island)
        local relic = getRelic(island)
        if not relic then return nil end
        local hpObj = relic:FindFirstChild("Health")
        local maxObj = relic:FindFirstChild("MaxHealth")
        local cur = hpObj and tonumber(hpObj.Value) or nil
        local maxHp = maxObj and tonumber(maxObj.Value) or nil
        if not cur or not maxHp or maxHp <= 0 then return nil end
        return math.clamp((cur / maxHp) * 100, 0, 100), cur, maxHp
    end

    local function getActivationPrompt(island)
        local core = island and island:FindFirstChild("Core")
        local act = core and core:FindFirstChild("ActivationPrompt")
        local prompt = act and act:FindFirstChild("ProximityPrompt", true)
        return act, prompt
    end

    -- Kiểm CẢ Glow.Enabled (AutoBelt8/autovolcano2items) LẪN Specs.Enabled (3nn/Banana)
    local function isRockGlowing(rock)
        local vfx = rock and rock:FindFirstChild("VFXLayer")
        if not vfx or not vfx.Parent then return false, nil end
        local at0 = vfx:FindFirstChild("At0")
        local glow = at0 and at0:FindFirstChild("Glow")
        if glow and glow.Enabled then return true, vfx end
        local specs = vfx:FindFirstChild("Specs")
        if specs and specs.Enabled then return true, vfx end
        return false, nil
    end

    local function getGlowingRocks(island)
        local list = {}
        local core = island and island:FindFirstChild("Core")
        local rocks = core and core:FindFirstChild("VolcanoRocks")
        if not rocks then return list end
        local _, _, root = getCharacter()
        for _, rock in ipairs(rocks:GetChildren()) do
            local lit, vfx = isRockGlowing(rock)
            if lit and vfx then
                list[#list + 1] = { rock = rock, vfx = vfx }
            end
        end
        if root then
            table.sort(list, function(a, b)
                return (a.rock.WorldPivot.Position - root.Position).Magnitude
                    < (b.rock.WorldPivot.Position - root.Position).Magnitude
            end)
        end
        return list
    end

    local function getAliveLavaGolems(island)
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies then return {} end
        local list = {}
        for _, model in ipairs(enemies:GetChildren()) do
            if model.Name == "Lava Golem" then
                local sample = Combat.readEnemy(model)
                if sample then list[#list + 1] = sample end
            end
        end
        local relicPos = getInstancePos(getRelic(island))
        local _, _, root = getCharacter()
        table.sort(list, function(a, b)
            if relicPos then
                local da = (a.root.Position - relicPos).Magnitude
                local db = (b.root.Position - relicPos).Magnitude
                if math.abs(da - db) > 1 then return da < db end
            end
            if root then
                return (a.root.Position - root.Position).Magnitude < (b.root.Position - root.Position).Magnitude
            end
            return false
        end)
        return list
    end

    local function findIslandDinoBones(island)
        ensureDinoBoneRegistry()
        local islandPos = getInstancePos(getRelic(island)) or getInstancePos(island)
        local _, _, root = getCharacter()
        local list = {}
        for obj in pairs(State.dinoBoneRegistry) do
            if obj and obj.Parent and obj.Name == "DinoBone" then
                local part = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart", true)
                if part and part.Parent then
                    local nearIsland = (not islandPos) or (part.Position - islandPos).Magnitude <= CONFIG.IslandBoneRadius
                    if nearIsland then
                        list[#list + 1] = { object = obj, part = part }
                    end
                end
            else
                State.dinoBoneRegistry[obj] = nil
            end
        end
        if root then
            table.sort(list, function(a, b)
                return (a.part.Position - root.Position).Magnitude < (b.part.Position - root.Position).Magnitude
            end)
        end
        return list
    end

    local function hasVolcanoActivity(island)
        if not island or not island.Parent then return false end
        if island:GetAttribute("IsMinigameActive") == true then return true end
        if #getAliveLavaGolems(island) > 0 then return true end
        if #getGlowingRocks(island) > 0 then return true end
        if #findIslandDinoBones(island) > 0 then return true end
        return false
    end

    -- Xóa dame lava trên đảo kiểu 3nnrealmain (TouchInterest trừ TrialTeleport + con Core.InteriorLava)
    local function removePrehistoricLava(island)
        if not island or not island.Parent then return end
        pcall(function()
            for _, obj in ipairs(island:GetDescendants()) do
                if obj.Name == "TouchInterest" and obj.Parent and obj.Parent.Name ~= "TrialTeleport" then
                    obj:Destroy()
                end
            end
            local core = island:FindFirstChild("Core")
            local interior = core and core:FindFirstChild("InteriorLava")
            if interior then
                for _, child in ipairs(interior:GetChildren()) do
                    child:Destroy()
                end
            end
        end)
    end

    -- Vá pad: xóa lava + bay thẳng điểm đứng VFX; equip Talon kiểu BanChinhCanSua;
    -- bấm trực tiếp X/C; aimlock 2 lớp (AimPos __namecall + Mouse.Hit/Target) kiểu 3nnrealmain.
    local function rockStandCFrame(rock)
        local vfx = rock:FindFirstChild("VFXLayer")
        if not vfx or not vfx.Parent then return nil, "ROCK_VFX_MISSING" end
        local position = vfx.Position
        return CFrame.lookAt(position + Vector3.new(0, CONFIG.RockHoverHeight, 4), position)
    end

    local rockMouse, rockMouseTried, activeRockAim = nil, false, nil
    local rockAimCFrame = nil
    local rockAimHookInstalled, rockAimHookFailed = false, false
    local rockAimHookMt, rockAimOldNamecall, rockAimHookFn = nil, nil, nil

    local function installRockAimHook()
        if rockAimHookInstalled or rockAimHookFailed then return rockAimHookInstalled end
        if type(getrawmetatable) ~= "function" or type(getnamecallmethod) ~= "function"
            or type(setreadonly) ~= "function" then
            rockAimHookFailed = true
            return false
        end
        local ok = pcall(function()
            local mt = getrawmetatable(game)
            if type(mt) ~= "table" or type(mt.__namecall) ~= "function" then
                error("NO_NAMECALL", 0)
            end
            local oldNamecall = mt.__namecall
            local wrap = type(newcclosure) == "function" and newcclosure or function(fn) return fn end
            local hooked = wrap(function(self, ...)
                local method = getnamecallmethod()
                local aim = rockAimCFrame
                if State.alive and State.enabled and activeRockAim ~= nil and aim ~= nil
                    and method == "FireServer" and self and self.Name == "RemoteEvent" then
                    local ax = aim.Position.X
                    if ax == ax then
                        local args = { ... }
                        if #args == 1 and typeof(args[1]) == "Vector3" then
                            args[1] = aim.Position
                            return oldNamecall(self, table.unpack(args, 1, 1))
                        elseif #args == 1 and typeof(args[1]) == "CFrame" then
                            args[1] = aim
                            return oldNamecall(self, table.unpack(args, 1, 1))
                        end
                    end
                end
                return oldNamecall(self, ...)
            end)
            setreadonly(mt, false)
            mt.__namecall = hooked
            setreadonly(mt, true)
            rockAimHookMt = mt
            rockAimOldNamecall = oldNamecall
            rockAimHookFn = hooked
            rockAimHookInstalled = true
        end)
        if not ok then
            rockAimHookFailed = true
            return false
        end
        return true
    end

    function Flow.uninstallRockAimHook()
        rockAimCFrame = nil
        if not rockAimHookInstalled or not rockAimHookMt or not rockAimOldNamecall then return end
        pcall(function()
            if rockAimHookMt.__namecall == rockAimHookFn then
                setreadonly(rockAimHookMt, false)
                rockAimHookMt.__namecall = rockAimOldNamecall
                setreadonly(rockAimHookMt, true)
            end
        end)
        rockAimHookInstalled = false
        rockAimHookMt = nil
        rockAimOldNamecall = nil
        rockAimHookFn = nil
    end

    local function releaseRockKey(data)
        local key = data.heldKey
        if not key then return true end
        data.heldKey = nil -- Phiên cũ không gửi key-up lần nữa sau khi đã nhả ở cleanup.
        local ok, err = pcall(function() VirtualInputManager:SendKeyEvent(false, key, false, game) end)
        if not ok then latchPermission(err) end
        return ok, err
    end

    function Flow.cancelRockAim()
        local data = activeRockAim
        rockAimCFrame = nil
        if not data then return end
        activeRockAim = nil
        if data.connection then data.connection:Disconnect() end
        releaseRockKey(data) -- Nhả phím khi aim còn đúng pad, rồi mới phục hồi Hit/Target.
        local aimEnv = (type(getgenv) == "function" and getgenv()) or _G
        if aimEnv and aimEnv.AimPos == data.lastHit then
            aimEnv.AimPos = nil
        end
        if data.mouse then
            pcall(function()
                if data.hitWritten and data.mouse.Hit == data.lastHit
                    and (data.mouse.Target == data.rock
                        or (not data.targetWritten and data.mouse.Target == data.previousTarget)) then
                    data.mouse.Hit = data.previousHit
                    if data.targetWritten then data.mouse.Target = data.previousTarget end
                end
            end)
        end
    end

    local function refreshRockAim(data)
        if activeRockAim ~= data then return false, "ROCK_AIM_RELEASED" end
        local char = getCharacter()
        if not isActive(data.run) or char ~= data.character or not data.rock.Parent
            or not isRockGlowing(data.rock) then
            Flow.cancelRockAim()
            return false, "CANCELLED"
        end
        local aimCF = data.rock.WorldPivot
        data.lastHit = aimCF
        rockAimCFrame = aimCF
        local aimEnv = (type(getgenv) == "function" and getgenv()) or _G
        if aimEnv then aimEnv.AimPos = aimCF end
        if data.mouse then
            pcall(function()
                data.mouse.Hit = aimCF
                data.hitWritten = true
                data.mouse.Target = data.rock
                data.targetWritten = true
            end)
        end
        return true
    end

    local function beginRockAim(run, rock)
        Flow.cancelRockAim()
        local actor = getCharacter()
        if not isActive(run) or not actor or actor ~= State.character then return nil, "CANCELLED" end
        installRockAimHook()
        if not rockMouse and not rockMouseTried then
            rockMouseTried = true
            local module = ReplicatedStorage:FindFirstChild("Mouse") -- 3nnrealmain: require(ReplicatedStorage.Mouse) (best-effort, không chặn equip/skill)
            if module and module:IsA("ModuleScript") then
                local ok, result = pcall(require, module)
                if ok and type(result) == "table" then
                    rockMouse = result
                end
            end
        end
        local char = getCharacter()
        if not isActive(run) or char ~= actor or char ~= State.character or not rock.Parent then return nil, "CANCELLED" end
        local data = {
            run = run, rock = rock, character = char, mouse = rockMouse,
            previousHit = rockMouse and rockMouse.Hit or nil,
            previousTarget = rockMouse and rockMouse.Target or nil,
        }
        activeRockAim = data
        local aimed, why = refreshRockAim(data)
        if not aimed then return nil, why end
        data.connection = RunService.RenderStepped:Connect(function() refreshRockAim(data) end)
        return data
    end

    -- Equip Dragon Talon chuẩn Talon.equip từ BanChinhCanSua.txt (không bị chặn bởi module Mouse)
    local function equipRockTalon(run)
        if State.permissionError then return nil, State.permissionError end
        local char, hum, root = getCharacter()
        if not isActive(run) or not char or char ~= State.character or not hum or not root then
            return nil, "ACTOR_CHANGED"
        end
        local equipped = char:FindFirstChild(CONFIG.ToolName)
        if equipped and equipped:IsA("Tool") then return equipped end
        local backpack = Player:FindFirstChildOfClass("Backpack")
        local stored = backpack and backpack:FindFirstChild(CONFIG.ToolName)
        if not stored or not stored:IsA("Tool") then return nil, "MISSING_" .. CONFIG.ToolName end
        pcall(function() hum:EquipTool(stored) end)
        local held = char:FindFirstChild(CONFIG.ToolName)
        if held and held:IsA("Tool") then return held end
        if not sleepRun(run, 0.08) then return nil, "CANCELLED" end
        held = char:FindFirstChild(CONFIG.ToolName)
        if isActive(run) and getCharacter() == char and held and held:IsA("Tool") then return held end
        return nil, "EQUIP_PENDING"
    end

    local function castRockSkill(run, data, keyName)
        if not isActive(run) or activeRockAim ~= data then return false, "CANCELLED" end
        data.heldKey = Enum.KeyCode[keyName]
        local ok, err = pcall(function()
            VirtualInputManager:SendKeyEvent(true, data.heldKey, false, game)
            task.wait(0.05) -- 3nnrealmain / Banana: fast skill hold.
        end)
        local released, releaseErr = releaseRockKey(data)
        if not ok then latchPermission(err); return false, tostring(err) end
        if not released then return false, tostring(releaseErr) end
        return isActive(run) and activeRockAim == data, "CANCELLED"
    end

    local function rockStopReason(run, island, rock, deadline)
        if not isActive(run) then return "CANCELLED" end
        if not island.Parent then return "ISLAND_LOST" end
        if not getCharacter() then return "CHARACTER_DIED" end
        if #findIslandDinoBones(island) > 0 then return "BONES_SPAWNED" end
        if #getAliveLavaGolems(island) > 0 then return "GOLEM" end
        if not rock.Parent or not isRockGlowing(rock) then return "ROCK_OFF" end
        if os.clock() >= deadline then return "EVENT_TIMEOUT" end
    end

    local function repairRockPad(run, island, info, deadline, relicText)
        removePrehistoricLava(island)
        local stopped0 = rockStopReason(run, island, info.rock, deadline)
        if stopped0 then return nil, stopped0 end

        -- Bay thẳng tới điểm đứng VFX (đã bỏ vòng 7 điểm Fix Volcano Safe)
        local stand0, standWhy0 = rockStandCFrame(info.rock)
        if not stand0 then return nil, standWhy0 end
        report("VOLCANO_ROCK", "WORKING", "Đang bay thẳng tới pad cần vá...")
        local reached, moveWhy = Movement.waitFor(run, stand0, 8, function()
            return rockStopReason(run, island, info.rock, deadline) ~= nil
        end, false, 10)
        if not reached then return nil, rockStopReason(run, island, info.rock, deadline) or moveWhy end

        local aimed, aimWhy = beginRockAim(run, info.rock)
        if not aimed then return nil, aimWhy end

        -- Chỉ tính 15s vá SAU khi đã tới pad; bấm trực tiếp X -> C, không khóa cứng HUD Main.Skills
        local rockEnd = os.clock() + CONFIG.RockTimeoutSeconds
        local lastSkillAt = -math.huge
        local rockSkillKeys = { "X", "C" }
        local skillIdx = 1
        while isActive(run) and os.clock() < rockEnd and os.clock() < deadline do
            removePrehistoricLava(island)
            local stopped = rockStopReason(run, island, info.rock, deadline)
            if stopped then return nil, stopped end
            local stand, standWhy = rockStandCFrame(info.rock)
            if not stand then return nil, standWhy end
            local following, followWhy = Movement.followStep(run, stand)
            if not following then return nil, followWhy end
            local tool, equipWhy = equipRockTalon(run)
            stopped = rockStopReason(run, island, info.rock, deadline)
            if stopped then return nil, stopped end
            local _, _, root = getCharacter()
            if not tool then
                report("VOLCANO_ROCK_EQUIP", "WAIT", "Chờ cầm Dragon Talon: " .. tostring(equipWhy))
            elseif (root.Position - stand.Position).Magnitude > 12 then
                report("VOLCANO_ROCK", "WORKING", "Đang giữ điểm đứng VFX pad...")
            elseif (root.Position - info.rock.WorldPivot.Position).Magnitude < 100 then
                Combat.ensureBuso(run)
                if os.clock() - lastSkillAt >= CONFIG.RockSkillGap then
                    local canAim, reason = refreshRockAim(aimed)
                    if not canAim then return nil, reason end
                    local key = rockSkillKeys[skillIdx]
                    skillIdx = (skillIdx % #rockSkillKeys) + 1
                    lastSkillAt = os.clock()
                    local sent, sendWhy = castRockSkill(run, aimed, key)
                    if not sent then return nil, sendWhy end
                    report("VOLCANO_ROCK", "COMBAT", "Volcano | " .. relicText .. " | Dragon Talon " .. key .. " -> AimPos tâm pad")
                end
            end
            if not sleepRun(run, 0.08) then return nil, "CANCELLED" end
        end
    end

    -- Bước 3: Kích hoạt Ancient Fossil
    function Flow.activateVolcano(run, island)
        if not island or not island.Parent then return false, "ISLAND_MISSING" end
        removePrehistoricLava(island)
        if hasVolcanoActivity(island) then return true, "ALREADY_ACTIVE" end

        local act, prompt = getActivationPrompt(island)
        if not act or not prompt then
            report("VOLCANO_WAIT_LOAD", "WORKING", "Đang chờ ActivationPrompt trên Prehistoric Island tải...")
            local loadEnd = os.clock() + 10
            while isActive(run) and os.clock() < loadEnd do
                island = Flow.getPrehistoricIsland() or island
                if not island or not island.Parent then return false, "ISLAND_LOST" end
                if hasVolcanoActivity(island) then return true, "ALREADY_ACTIVE" end
                act, prompt = getActivationPrompt(island)
                if act and prompt then break end
                if not sleepRun(run, 0.25) then return false, "CANCELLED" end
            end
        end

        if not act or not prompt then
            return false, "NO_ACTIVATION_PROMPT"
        end

        report("VOLCANO_ACTIVATE", "WORKING", "Đang bay tới Ancient Fossil (ActivationPrompt)...")
        local moved, whyMove = Movement.waitFor(run, act.CFrame * CFrame.new(0, 2, 0), 12, function()
            return not island.Parent or hasVolcanoActivity(island)
        end, false, 25)
        if hasVolcanoActivity(island) then return true, "ACTIVE" end
        if not moved then return false, "ACTIVATE_MOVE:" .. tostring(whyMove) end

        for attempt = 1, 3 do
            if not isActive(run) then return false, "CANCELLED" end
            act, prompt = getActivationPrompt(island)
            if hasVolcanoActivity(island) then return true, "ACTIVE" end
            if not prompt then break end
            report("VOLCANO_ACTIVATE", "WORKING", "Đang kích hoạt Ancient Fossil (lần " .. tostring(attempt) .. ")...")
            if type(fireproximityprompt) == "function" then
                pcall(function() fireproximityprompt(prompt, 1) end)
            end
            Combat.sendKey("E", 0.08)
            if not sleepRun(run, 1.0) then return false, "CANCELLED" end
            if hasVolcanoActivity(island) then return true, "ACTIVE" end
        end

        local startEnd = os.clock() + CONFIG.ActivationTimeout
        while isActive(run) and os.clock() < startEnd do
            island = Flow.getPrehistoricIsland() or island
            if not island or not island.Parent then return false, "ISLAND_LOST" end
            if hasVolcanoActivity(island) then return true, "ACTIVE" end
            report("VOLCANO_WAIT_START", "WORKING", "Đang chờ xác nhận sự kiện Volcano bắt đầu...")
            if not sleepRun(run, 0.25) then return false, "CANCELLED" end
        end
        return false, "ACTIVATE_TIMEOUT"
    end

    -- Bước 4: Thủ Volcano (Ưu tiên 1: Lava Golem | Ưu tiên 2: VolcanoRocks sáng, Golem spawn ngắt ngay)
    function Flow.defendVolcano(run, island)
        local startChar = State.character
        local deadline = os.clock() + CONFIG.EventMaxSeconds
        local sawActivity = hasVolcanoActivity(island)
        local idleAfterEndSince = nil

        while isActive(run) and os.clock() < deadline do
            island = Flow.getPrehistoricIsland() or island
            if not island or not island.Parent then
                Movement.cancelHold()
                return false, "ISLAND_LOST"
            end

            local char, hum, root = getCharacter()
            if not char or char ~= startChar or not hum or not root then
                Movement.cancelHold()
                return false, "CHARACTER_DIED"
            end

            removePrehistoricLava(island)
            local relicPct = getRelicHealthPercent(island)

            local minigameActive = island:GetAttribute("IsMinigameActive") == true
            if minigameActive then sawActivity = true end

            local bonesNow = findIslandDinoBones(island)
            if #bonesNow > 0 then
                Movement.cancelHold()
                return true, "BONES_SPAWNED"
            end

            local golems = getAliveLavaGolems(island)
            local rocks = getGlowingRocks(island)

            if #golems > 0 then
                sawActivity = true
                idleAfterEndSince = nil
                local target = golems[1]
                local relicText = relicPct and string.format("Relic %.0f%%", relicPct) or "Relic ?"
                Combat.fightEnemy(run, target, function()
                    return not island.Parent or #findIslandDinoBones(island) > 0
                end, "Volcano | " .. relicText, false, { ["Lava Golem"] = true })
            elseif #rocks > 0 then
                sawActivity = true
                idleAfterEndSince = nil
                local info = rocks[1]
                local relicText = relicPct and string.format("Relic %.0f%%", relicPct) or "Relic ?"
                local ok, outcome, reason = pcall(repairRockPad, run, island, info, deadline, relicText)
                Flow.cancelRockAim()
                Movement.cancelHold()
                if not ok then error(outcome, 0) end
                if reason == "BONES_SPAWNED" then return true, reason end
                if reason == "ISLAND_LOST" or reason == "CHARACTER_DIED" then return false, reason end
                if reason == "GOLEM" then
                    report("VOLCANO_INTERRUPT", "COMBAT", "Golem mới spawn -> ngắt vá pad, quay về thủ Relic!")
                elseif reason and reason ~= "CANCELLED" and reason ~= "ROCK_OFF" then
                    report("VOLCANO_ROCK_WAIT", "WAIT", "Chờ vá pad: " .. tostring(reason))
                    if not sleepRun(run, 0.08) then break end
                end
            else
                -- Không còn Golem và không còn Rock sáng
                if sawActivity and not minigameActive then
                    idleAfterEndSince = idleAfterEndSince or os.clock()
                    if os.clock() - idleAfterEndSince >= 3.0 then
                        Movement.cancelHold()
                        return true, "EVENT_ENDED"
                    end
                else
                    idleAfterEndSince = nil
                end

                local relicPos = getInstancePos(getRelic(island))
                if relicPos then
                    Movement.followStep(run, CFrame.new(relicPos + Vector3.new(0, CONFIG.RelicGuardHeight, 0)))
                end
                local relicText = relicPct and string.format("Relic %.0f%%", relicPct) or "Relic ?"
                report("VOLCANO_GUARD", "WORKING", string.format(
                    "Volcano | %s | Đứng giữ trên Relic chờ wave kế tiếp...",
                    relicText
                ))
                if not sleepRun(run, 0.15) then break end
            end
        end

        Movement.cancelHold()
        return false, "EVENT_TIMEOUT"
    end

    -- Bước 5: Nhặt Dinosaur Bones quanh đảo + xác nhận inventory tăng thật
    function Flow.collectDinoBones(run, island)
        local emptySince = nil
        local blockedUntil = setmetatable({}, { __mode = "k" })

        while isActive(run) do
            local curTotal = Inventory.count(CONFIG.DinoBoneName, true)
            if curTotal and State.bonesBefore ~= nil then
                State.bonesGained = math.max(0, curTotal - State.bonesBefore)
                if State.bonesGained >= CONFIG.DinoBoneTarget then
                    Movement.cancelHold()
                    return true, State.bonesGained
                end
            end

            local bones = findIslandDinoBones(island)
            local picked = nil
            for _, info in ipairs(bones) do
                if (blockedUntil[info.object] or 0) <= os.clock() then
                    picked = info
                    break
                end
            end

            if picked then
                emptySince = nil
                local before = Inventory.count(CONFIG.DinoBoneName, true)
                local gainedThis = 0

                for attempt = 1, CONFIG.BoneTouchAttempts do
                    if not isActive(run) or not picked.object.Parent or not picked.part.Parent then break end
                    report("COLLECT_BONES", "WORKING", string.format(
                        "Nhặt Dinosaur Bones (+%d/%d) | thử %d/%d...",
                        State.bonesGained, CONFIG.DinoBoneTarget, attempt, CONFIG.BoneTouchAttempts
                    ))
                    Movement.waitFor(run, picked.part.CFrame, 5, function()
                        return not picked.object.Parent
                    end, false, 8)
                    if picked.part.Parent then
                        Movement.followStep(run, picked.part.CFrame)
                    end
                    local prompt = picked.object:FindFirstChildWhichIsA("ProximityPrompt", true)
                    if prompt and type(fireproximityprompt) == "function" then
                        pcall(function() fireproximityprompt(prompt, 1) end)
                    end
                    local waitEnd = os.clock() + CONFIG.BoneConfirmSeconds
                    while isActive(run) and os.clock() < waitEnd do
                        local nowCount = Inventory.count(CONFIG.DinoBoneName, true)
                        if before ~= nil and nowCount ~= nil and nowCount > before then
                            gainedThis = nowCount - before
                            break
                        end
                        if not picked.object.Parent then
                            local checkGone = Inventory.count(CONFIG.DinoBoneName, true)
                            if before ~= nil and checkGone ~= nil and checkGone > before then
                                gainedThis = checkGone - before
                            end
                            break
                        end
                        if not sleepRun(run, 0.2) then break end
                    end
                    if gainedThis > 0 or not picked.object.Parent then break end
                end

                Movement.cancelHold()
                blockedUntil[picked.object] = os.clock() + (gainedThis > 0 and 10 or 4)
            else
                emptySince = emptySince or os.clock()
                local waited = os.clock() - emptySince
                report("COLLECT_BONES", "WORKING", string.format(
                    "Đang quét thêm DinoBone quanh đảo (+%d/%d | %.1f/%.0fs)...",
                    State.bonesGained, CONFIG.DinoBoneTarget, waited, CONFIG.BoneDrainGrace
                ))
                if waited >= CONFIG.BoneDrainGrace then
                    break
                end
                if not sleepRun(run, 0.25) then break end
            end
        end

        Movement.cancelHold()
        local finalCount = Inventory.count(CONFIG.DinoBoneName, true)
        if finalCount and State.bonesBefore ~= nil then
            State.bonesGained = math.max(0, finalCount - State.bonesBefore)
        end
        return State.bonesGained >= CONFIG.DinoBoneTarget, State.bonesGained
    end

    -- Nhánh lỗi #4: Reset character -> chờ hồi sinh sạch -> mua lại thuyền đi lại
    function Flow.resetAndRecover(run, reason)
        State.retries = State.retries + 1
        Combat.releaseGroup()
        Movement.cancel()
        Movement.cancelHold()
        Boat.release("reset-recover")
        State.boat = nil
        State.needsFreshBoat = true
        State.hunterQuestText = nil

        report("RESET_RECOVER", "WAIT", string.format(
            "Lỗi [%s] -> Reset character (lần %d) rồi mua lại thuyền đi lại...",
            tostring(reason), State.retries
        ))

        local oldChar, oldHum = getCharacter()
        if oldChar and oldHum and oldHum.Health > 0 then
            pcall(function() oldHum.Health = 0 end)
            local waitDead = os.clock() + 8
            while isActive(run) and os.clock() < waitDead do
                local c = Player.Character
                if not c or c ~= oldChar then break end
                local h = c:FindFirstChildOfClass("Humanoid")
                if not h or h.Health <= 0 then break end
                task.wait(0.2)
            end
        end

        local waitSpawn = os.clock() + 20
        while isActive(run) and os.clock() < waitSpawn do
            local c, h, r = getCharacter()
            if c and c ~= oldChar and h and h.Health > 0 and r then
                State.character = c
                sleepRun(run, 1.0)
                return true
            end
            task.wait(0.25)
        end
        local c = getCharacter()
        if c then State.character = c end
        return c ~= nil
    end
end

-- ============================================================================
-- ANTI-AFK + MINIMAL STATUS UI + DESTROY
-- ============================================================================
local function destroyAll()
    if not State.alive then return end
    State.alive = false
    State.enabled = false
    State.killAura = false
    State.runId = State.runId + 1
    Combat.releaseGroup()
    Movement.cancel()
    Movement.cancelHold()
    Flow.cancelRockAim()
    Flow.uninstallRockAimHook()
    Boat.release("destroy")
    for _, conn in ipairs(State.conns) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(State.conns)
    if UI.gui and UI.gui.Parent then
        pcall(function() UI.gui:Destroy() end)
    end
    local env = (type(getgenv) == "function" and getgenv()) or _G
    if env[REGISTRY_KEY] and env[REGISTRY_KEY].Destroy == destroyAll then
        env[REGISTRY_KEY] = nil
    end
end

do
    if CONFIG.AntiAfk then
        State.conns[#State.conns + 1] = Player.Idled:Connect(function()
            if not State.alive then return end
            pcall(function()
                local cam = workspace.CurrentCamera
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new(0, 0), cam and cam.CFrame or CFrame.new())
            end)
        end)
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "BlackP4T2StandaloneUI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.Parent = PlayerGui
    UI.gui = gui

    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromOffset(390, 160)
    frame.Position = UDim2.new(0.5, -195, 0, 16)
    frame.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
    frame.BackgroundTransparency = 0.08
    frame.BorderSizePixel = 0
    frame.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = frame
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(64, 72, 92)
    stroke.Thickness = 1
    stroke.Parent = frame

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -92, 0, 22)
    title.Position = UDim2.fromOffset(12, 8)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.TextSize = 12
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.TextColor3 = Color3.fromRGB(235, 240, 250)
    title.Text = "BLACK P4T2 · STANDALONE (NO DOJO / NO BELT)"
    title.Parent = frame

    local badge = Instance.new("TextLabel")
    badge.Size = UDim2.fromOffset(74, 20)
    badge.Position = UDim2.new(1, -84, 0, 8)
    badge.BackgroundColor3 = Color3.fromRGB(45, 130, 85)
    badge.Font = Enum.Font.GothamBold
    badge.TextSize = 11
    badge.TextColor3 = Color3.fromRGB(255, 255, 255)
    badge.Text = "INIT"
    badge.Parent = frame
    local bCorner = Instance.new("UICorner")
    bCorner.CornerRadius = UDim.new(0, 6)
    bCorner.Parent = badge

    local stats = Instance.new("TextLabel")
    stats.Size = UDim2.new(1, -24, 0, 18)
    stats.Position = UDim2.fromOffset(12, 32)
    stats.BackgroundTransparency = 1
    stats.Font = Enum.Font.GothamMedium
    stats.TextSize = 11
    stats.TextXAlignment = Enum.TextXAlignment.Left
    stats.TextColor3 = Color3.fromRGB(165, 180, 205)
    stats.Text = string.format("Bones: +0/%d | Retries: 0 | Ship: %d (Y+%d)", CONFIG.DinoBoneTarget, CONFIG.ShipSpeed, CONFIG.ShipPivotYOffset)
    stats.Parent = frame

    local detail = Instance.new("TextLabel")
    detail.Size = UDim2.new(1, -24, 0, 34)
    detail.Position = UDim2.fromOffset(12, 52)
    detail.BackgroundTransparency = 1
    detail.Font = Enum.Font.Gotham
    detail.TextSize = 11
    detail.TextWrapped = true
    detail.TextXAlignment = Enum.TextXAlignment.Left
    detail.TextYAlignment = Enum.TextYAlignment.Top
    detail.TextColor3 = Color3.fromRGB(215, 222, 235)
    detail.Text = State.detail
    detail.Parent = frame

    local pauseBtn = Instance.new("TextButton")
    pauseBtn.Size = UDim2.fromOffset(178, 26)
    pauseBtn.Position = UDim2.fromOffset(12, 92)
    pauseBtn.BackgroundColor3 = Color3.fromRGB(185, 58, 58)
    pauseBtn.Font = Enum.Font.GothamBold
    pauseBtn.TextSize = 11
    pauseBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    pauseBtn.Text = "PAUSE (RightCtrl)"
    pauseBtn.Parent = frame
    Instance.new("UICorner", pauseBtn).CornerRadius = UDim.new(0, 6)

    local closeBtn = Instance.new("TextButton")
    closeBtn.Size = UDim2.fromOffset(178, 26)
    closeBtn.Position = UDim2.fromOffset(200, 92)
    closeBtn.BackgroundColor3 = Color3.fromRGB(58, 64, 78)
    closeBtn.Font = Enum.Font.GothamBold
    closeBtn.TextSize = 11
    closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    closeBtn.Text = "STOP & CLOSE"
    closeBtn.Parent = frame
    Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

    local killAuraBtn = Instance.new("TextButton")
    killAuraBtn.Size = UDim2.fromOffset(366, 26)
    killAuraBtn.Position = UDim2.fromOffset(12, 124)
    killAuraBtn.BackgroundColor3 = Color3.fromRGB(58, 64, 78)
    killAuraBtn.Font = Enum.Font.GothamBold
    killAuraBtn.TextSize = 11
    killAuraBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    killAuraBtn.Text = "KILL AURA BIỂN (Shark / Piranha / Terror): OFF"
    killAuraBtn.Parent = frame
    Instance.new("UICorner", killAuraBtn).CornerRadius = UDim.new(0, 6)

    function UI.refresh()
        if not gui.Parent then return end
        badge.Text = State.badge
        if State.badge == "DONE" then
            badge.BackgroundColor3 = Color3.fromRGB(40, 150, 90)
        elseif State.badge == "DODGE" then
            badge.BackgroundColor3 = Color3.fromRGB(205, 130, 35)
        elseif State.badge == "COMBAT" then
            badge.BackgroundColor3 = Color3.fromRGB(190, 58, 58)
        elseif State.badge == "ERROR" or State.badge == "PAUSED" then
            badge.BackgroundColor3 = Color3.fromRGB(120, 65, 65)
        else
            badge.BackgroundColor3 = Color3.fromRGB(48, 108, 178)
        end
        stats.Text = string.format(
            "Bones: +%d/%d | Retries: %d | Ship: %d (Y+%d)",
            State.bonesGained, CONFIG.DinoBoneTarget, State.retries, CONFIG.ShipSpeed, CONFIG.ShipPivotYOffset
        )
        detail.Text = string.format("[%s] %s", State.phase, State.detail)
        pauseBtn.Text = State.enabled and "PAUSE (RightCtrl)" or "RESUME (RightCtrl)"
        pauseBtn.BackgroundColor3 = State.enabled and Color3.fromRGB(185, 58, 58) or Color3.fromRGB(42, 138, 86)
        killAuraBtn.Text = State.killAura
            and "KILL AURA BIỂN (Shark / Piranha / Terror): ON"
            or "KILL AURA BIỂN (Shark / Piranha / Terror): OFF"
        killAuraBtn.BackgroundColor3 = State.killAura
            and Color3.fromRGB(196, 92, 34)
            or Color3.fromRGB(58, 64, 78)
    end

    local function toggleKillAura()
        if not State.alive then return end
        State.killAura = not State.killAura
        if UI.refresh then pcall(UI.refresh) end
    end

    local function togglePause()
        if not State.alive or State.done then return end
        State.enabled = not State.enabled
        if not State.enabled then
            State.runId = State.runId + 1
            Combat.releaseGroup()
            Movement.cancel()
            Movement.cancelHold()
            Flow.cancelRockAim()
            Boat.release("paused")
            report("PAUSED", "PAUSED", "Đã tạm dừng. Bấm RESUME hoặc RightCtrl để chạy tiếp.")
        else
            State.runId = State.runId + 1
            report("RESUME", "WORKING", "Tiếp tục chạy Black Belt standalone...")
        end
    end

    State.conns[#State.conns + 1] = pauseBtn.MouseButton1Click:Connect(togglePause)
    State.conns[#State.conns + 1] = closeBtn.MouseButton1Click:Connect(destroyAll)
    State.conns[#State.conns + 1] = killAuraBtn.MouseButton1Click:Connect(toggleKillAura)
    State.conns[#State.conns + 1] = Player.CharacterAdded:Connect(function(newChar)
        if not State.alive then return end
        Combat.releaseGroup()
        Flow.cancelRockAim()
        State.character = newChar
        if State.buyLedger and State.buyLedger.actor ~= newChar then
            State.buyLedger = nil
        end
    end)
    State.conns[#State.conns + 1] = UserInputService.InputBegan:Connect(function(input, gp)
        if not gp and input.KeyCode == CONFIG.ToggleKey then togglePause() end
    end)
end

-- ============================================================================
-- KILL AURA LOOP (chạy độc lập theo nút bật/tắt trên UI)
-- ============================================================================
task.spawn(function()
    while State.alive do
        if State.killAura then
            pcall(Combat.killAuraStep)
            task.wait(CONFIG.KillAuraInterval)
        else
            task.wait(0.2)
        end
    end
end)

-- ============================================================================
-- MAIN LOOP
-- ============================================================================
local env = (type(getgenv) == "function" and getgenv()) or _G
env[REGISTRY_KEY] = { Destroy = destroyAll, State = State, Config = CONFIG }

task.spawn(function()
    if not SEA3_PLACES[game.PlaceId] then
        report("WRONG_SEA", "ERROR", "Không phải Sea 3 (PlaceId=" .. tostring(game.PlaceId) .. "). Dừng.")
        return
    end

    while State.alive and not State.done do
        if not State.enabled then
            task.wait(0.25)
            continue
        end

        local run = State.runId
        local char, hum, root = getCharacter()
        if not char or not hum or not root then
            report("WAIT_CHAR", "WAIT", "Đang chờ nhân vật hồi sinh...")
            task.wait(0.4)
            continue
        end
        State.character = char

        -- Bước 0: Thoát Submerged nếu đang ở trong
        if Submerged.inRegion() then
            local okOut, whyOut = Submerged.ensureOutside(run)
            if not okOut then
                report("SUBMERGED_WAIT", "WAIT", "Chưa thoát được Submerged: " .. tostring(whyOut))
                sleepRun(run, 1.5)
                continue
            end
        end

        -- Kiểm tra nhanh xem ngoài map đã có sẵn PrehistoricIsland chưa
        local island = Flow.getPrehistoricIsland()

        -- Bước 1: Nếu chưa có đảo thì đảm bảo có Volcanic Magnet (10 Scrap + 15 Ember -> Craft)
        if not island then
            local okMag, whyMag = Flow.ensureMagnet(run)
            if not isActive(run) then continue end
            if not okMag then
                if whyMag == "DRAGON_HUNTER_LOCKED" then
                    report("LOCKED", "ERROR", "Dragon Hunter đang bị khóa -> dừng.")
                    break
                end
                Flow.resetAndRecover(run, "MAGNET:" .. tostring(whyMag))
                continue
            end
            island = Flow.getPrehistoricIsland()
        end

        -- Bước 2: Chưa có đảo -> Mua tàu -> PivotTo mũi thẳng (Y + 105) ra Danger 6 & tìm đảo
        if not island then
            local okFind, whyFind = Flow.searchPrehistoricIsland(run)
            if not isActive(run) then continue end
            if not okFind then
                Flow.resetAndRecover(run, "SEARCH:" .. tostring(whyFind))
                continue
            end
            island = Flow.getPrehistoricIsland()
        end

        if not island or not island.Parent then
            Flow.resetAndRecover(run, "ISLAND_GONE_BEFORE_STEP3")
            continue
        end

        -- Nhả hoàn toàn thuyền trước khi lên đảo
        Boat.release("entering-island")
        Movement.leaveSeat(run)

        -- Bước 3: Lưu mốc xương cũ trước event & kích hoạt Ancient Fossil
        local beforeBones = Inventory.count(CONFIG.DinoBoneName, true)
        if beforeBones == nil then
            report("INV_WAIT", "WAIT", "Chưa đọc được inventory Dinosaur Bones, chờ thử lại...")
            sleepRun(run, 1.0)
            continue
        end
        State.bonesBefore = beforeBones
        State.bonesGained = 0

        local okAct, whyAct = Flow.activateVolcano(run, island)
        if not isActive(run) then continue end
        if not okAct then
            Flow.resetAndRecover(run, "ACTIVATE:" .. tostring(whyAct))
            continue
        end

        -- Bước 4: Thủ Volcano (Lava Golem ưu tiên 1 -> VolcanoRocks Glow/Specs ưu tiên 2)
        local okDef, whyDef = Flow.defendVolcano(run, island)
        if not isActive(run) then continue end
        if not okDef then
            Flow.resetAndRecover(run, "DEFEND:" .. tostring(whyDef))
            continue
        end

        -- Bước 5: Nhặt Dinosaur Bones & xác nhận tăng kho thật
        local okBones, gained = Flow.collectDinoBones(run, island)
        if not isActive(run) then continue end

        -- Bước 6: Đủ >= 3 xương mới -> DONE; thiếu -> Reset character mua tàu đi lại
        if okBones and gained >= CONFIG.DinoBoneTarget then
            Movement.cancel()
            Movement.cancelHold()
            Boat.release("done")
            State.done = true
            report("DONE", "DONE", string.format(
                "Hoàn tất bản test Black/Volcano: +%d %s (xác nhận kho thật). Chưa về Dojo Claim.",
                gained, CONFIG.DinoBoneName
            ))
            break
        else
            Flow.resetAndRecover(run, string.format("BONES_%d_OF_%d", tonumber(gained) or 0, CONFIG.DinoBoneTarget))
        end
    end
end)
