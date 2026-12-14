-- Draco Monitor | Một file Lua độc lập để đăng GitHub.
-- Khởi động: chờ game load -> Choose Team -> nhân vật sẵn sàng -> UI và module -> kiểm tra 6 Place ID của Sea 1/2/3.
-- Phase 1: Dragon Talon -> Mastery 500; cầm Dragon Talon, bật Buso, đứng trên đầu quái và chỉ Fast Attack (không quest/skill).
-- Orange P2T3: presence/điều phối qua server local đã cấu hình; không có setting ép Phase/Task.
-- Green P3T1: Dojo -> mua thuyền -> Danger 6 cộng dồn 06:00 -> reset hồi sinh -> Dojo Claim (dùng Movement sẵn có).
-- Purple P3T3: Progress/Quest/Dojo/Movement/Hop/Combat ghép đầy đủ từ nguồn được chỉ định.

-- Một lần nạp lại chạy lại toàn bộ file đã biên dịch; không cần URL/file API bên ngoài.
local function runDraco(restartCount)
    restartCount = restartCount or 0

-- [01] CẤU HÌNH & DỊCH VỤ ----------------------------------------------------
local function waitForGameLoaded()
    while not game:IsLoaded() do
        task.wait(0.2)
    end
end
waitForGameLoaded() -- Chờ load xong trước khi khởi tạo và gửi Choose Team.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
if not player then
    warn("[Draco] Cần chạy ở client.")
    return
end

local CONFIG = {
    team = "Marines", -- Đổi thành "Pirates" nếu cần.
    autoTravelSea3 = true, -- Sea 1 -> Sea 2 -> Sea 3; false = chỉ phát hiện.
    maxAttempts = 3,
    remoteTimeout = 8,
    travelConfirmSeconds = 7,
    teamConfirmSeconds = 2,
    startupRetrySeconds = 0.5, -- Thử lại gate khi Sea/Team/Character đã sẵn sàng.
    startupStallSeconds = 15, -- Chỉ tính khi cả ba điều kiện cơ bản đã READY.
    startupReloadMax = 1, -- Chiêu cuối: một lần reload toàn script, không lặp vô hạn.
    masteryTarget = 500,
    uzoth = CFrame.new(5661.898, 1210.877, 863.176),
    -- 1.txt/5.txt: điểm chờ AutoBone và 4 cụm quái Haunted Castle (không nhận quest).
    bonesAnchor = CFrame.new(-9515.75, 174.8521728515625, 6079.40625),
    bonesClusters = {
        { name = "Trung tâm Bones", cf = CFrame.new(-9515.75, 174.8521728515625, 6079.40625) },
        { name = "Reborn Skeleton", cf = CFrame.new(-8761.77148, 183.431747, 6168.33301) },
        { name = "Living Zombie", cf = CFrame.new(-10103.7529, 238.565979, 6179.75977) },
        { name = "Demonic Soul", cf = CFrame.new(-9712.03125, 204.69589233398, 6193.322265625) },
        { name = "Posessed Mummy", cf = CFrame.new(-9545.7763671875, 69.619895935059, 6339.5615234375) },
    },
    bonesRadius = 1200, -- Bao quanh cả bốn cụm quái trong 1.txt; đếm quái đang stream tới client.
    noclipDuringTween = true, -- Chỉ tắt va chạm nhân vật trong lúc proxy tween đang chạy.
    bringMobs = true,
    bringRadius = 350,
    bringLimit = 16, -- Đủ gom toàn bộ cụm 8+ quái quanh điểm đánh.
    bringInterval = 0.35,
    bringSpacing = 0, -- Gom chồng sát tại vị trí mục tiêu (CFrame.new(anchorPos)) để đánh trúng toàn bộ cụm.
    simulationRadius = math.huge, -- Mở rộng SimulationRadius để client nhận network ownership quái.
    combatOffset = Vector3.new(0, 12, 0), -- Đứng cao vừa đủ trên cụm quái: né đòn quái và vẫn trong tầm melee server.
    hoverTolerance = 3, -- Bằng ngưỡng dừng sớm của Movement.topos; không kẹt khi cách đích 2–3 studs.
    combatRange = 65, -- Bán kính nhận hit đồng thời toàn cụm quái (theo AutoBelt8Draco / Blox Fruits).
    attackBatchSize = 2, -- Server chỉ ăn tối đa 2 mục tiêu mỗi nhịp; đánh chết 2 con đang khóa rồi mới sang 2 con tiếp theo.
    noDamageSeconds = 8,
    busoCooldown = 3,
    fastAttackCooldown = 0.08,
    autoBuyBones = true,
    bonesBuyCooldown = 15,
    tradeEnabled = true,
    tradeBaseUrl = "http://127.0.0.1:3407",
    tradeApiToken = "VuNguyenAdmin", -- Token local; không đưa bản này lên công khai.
    tradeHttpTransport = nil, -- Callback HTTP được cấp hợp lệ từ đầu; không đổi transport sau permission/auth denied.
    tradeOfferVerification = "client_ack", -- Giống nguồn cũ: addItem trả về + hai client báo offersReady.
}

local function utf8Prefix(text, maxBytes)
    if #text <= maxBytes then return text end
    local n = maxBytes
    while n > 0 do
        local byte = text:byte(n + 1)
        if not byte or byte < 128 or byte > 191 then break end -- không cắt giữa ký tự UTF-8
        n = n - 1
    end
    return text:sub(1, n)
end

-- Nếu script được chạy trong môi trường có getgenv, vẫn nhận cấu hình Team cũ.
if type(getgenv) == "function" then
    local ok, env = pcall(getgenv)
    if ok and type(env) == "table" then
        if env.Team == "Marines" or env.Team == "Pirates" then CONFIG.team = env.Team end
        if env.AutoTravelSea3 == false then CONFIG.autoTravelSea3 = false end
    end
end

-- Bootstrap from BanMoiLamViec/Main.lua: Team RPC, current live actor, stable re-read.
-- No Draco UI, Sea detector or Phase 1 module is constructed until this returns.
local playerGui = player:WaitForChild("PlayerGui")
local function currentTeamName()
    return player.Team and player.Team.Name or nil
end

-- Fallback có sẵn trong các file Lua DRc: firesignal(Activated) nếu môi trường hỗ trợ.
-- Không dùng getgc, thread identity hoặc mô phỏng input khi không có firesignal.
local function clickRequestedTeam()
    if type(firesignal) ~= "function" then return false end
    local choose = playerGui:FindFirstChild("ChooseTeam", true)
    local container = choose and choose:FindFirstChild("Container", true)
    local teamFrame = container and container:FindFirstChild(CONFIG.team)
    if not teamFrame then return false end
    local button = teamFrame:IsA("GuiButton") and teamFrame or nil
    if not button then
        for _, object in ipairs(teamFrame:GetDescendants()) do
            if object:IsA("GuiButton") then button = object; break end
        end
    end
    if not button then return false end
    return pcall(function() firesignal(button.Activated) end)
end

local function readStartupActor()
    if currentTeamName() ~= CONFIG.team then return nil end
    local character = player.Character
    if not character or not character:IsDescendantOf(workspace) then return nil end
    local characters = workspace:FindFirstChild("Characters")
    if characters and not character:IsDescendantOf(characters) then return nil end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then return nil end
    local root = character:FindFirstChild("HumanoidRootPart")
    if not root or not root:IsA("BasePart") then return nil end
    return { character = character, humanoid = humanoid, root = root }
end

local function sameStartupActor(a, b)
    return a and b and a.character == b.character and a.humanoid == b.humanoid and a.root == b.root
end

local function chooseTeamBeforeModules()
    local environment = _G
    if type(getgenv) == "function" then
        local ok, env = pcall(getgenv)
        if not ok or type(env) ~= "table" then
            warn("[Draco] Không đọc được environment để kiểm tra CommF lease; dừng trước khi chọn team.")
            return false
        end
        environment = env
    end
    local issued, returnedAt, fallbackAttempts, nextClickAt = false, nil, 0, 0
    while currentTeamName() ~= CONFIG.team do
        if not issued then
            local shared = environment.__DracoGreenTradeRemoteLease
            local folder = ReplicatedStorage:FindFirstChild("Remotes")
            local remote = folder and folder:FindFirstChild("CommF_")
            if remote and remote:IsA("RemoteFunction") and (shared == nil or type(shared) == "table" and shared.token == nil) then
                if shared == nil then
                    shared = {}
                    environment.__DracoGreenTradeRemoteLease = shared
                end
                if shared.permissionError ~= nil then
                    warn("[Draco] CommF_ bị từ chối quyền; dừng trước khi khởi tạo module.")
                    return false
                end
                local token = {}
                shared.token = token
                issued = true
                local finished, ok, result = false, false, nil
                task.spawn(function()
                    if shared.token == token and currentTeamName() ~= CONFIG.team then
                        ok, result = pcall(function() return remote:InvokeServer("SetTeam", CONFIG.team) end)
                    else
                        ok = true
                    end
                    if shared.token == token then shared.token = nil end
                    returnedAt, finished = os.clock(), true
                end)
                while not finished do task.wait(0.2) end -- A timeout cannot release an actual pending RPC.
                if not ok then
                    local errorText = tostring(result):lower()
                    if errorText:find("permission", 1, true) or errorText:find("identity", 1, true)
                        or errorText:find("security", 1, true) or errorText:find("access denied", 1, true)
                        or errorText:find("not authorized", 1, true) or errorText:find("forbidden", 1, true)
                        or errorText:find("capability", 1, true) then
                        shared.permissionError = "PERMISSION_DENIED"
                        warn("[Draco] SetTeam bị từ chối quyền; dừng trước khi khởi tạo module.")
                        return false
                    end
                    warn("[Draco] SetTeam không trả thành công: " .. tostring(result) .. "; chờ Team xác nhận.")
                end
            elseif shared ~= nil and type(shared) ~= "table" then
                warn("[Draco] CommF lease sai dạng; không ghi đè.")
                return false
            elseif type(shared) == "table" and shared.permissionError ~= nil then
                warn("[Draco] CommF_ bị từ chối quyền; dừng trước khi khởi tạo module.")
                return false
            elseif not remote and (shared == nil or shared.token == nil)
                and fallbackAttempts < CONFIG.maxAttempts and os.clock() >= nextClickAt then
                if clickRequestedTeam() then -- ChooseTeam có thể xuất hiện trước CommF_.
                    fallbackAttempts = fallbackAttempts + 1
                    nextClickAt = os.clock() + CONFIG.teamConfirmSeconds
                end
            end
        elseif returnedAt and os.clock() - returnedAt >= CONFIG.teamConfirmSeconds
            and fallbackAttempts < CONFIG.maxAttempts and os.clock() >= nextClickAt then
            -- UI xuất hiện muộn: chưa click được thì tiếp tục thử, không chốt một lần thất bại.
            if clickRequestedTeam() then
                fallbackAttempts = fallbackAttempts + 1
                nextClickAt = os.clock() + CONFIG.teamConfirmSeconds
            end
        end
        task.wait(0.2)
    end
    return true
end

if not chooseTeamBeforeModules() then return end
local startupActor, stableSince
while true do
    if currentTeamName() ~= CONFIG.team then
        if not chooseTeamBeforeModules() then return end
        startupActor, stableSince = nil, nil
    end
    local actor = readStartupActor()
    if not sameStartupActor(actor, startupActor) then
        startupActor, stableSince = actor, actor and os.clock() or nil
    end
    if actor and stableSince and os.clock() - stableSince >= 0.8 then
        local confirmed = readStartupActor() -- Re-read after the wait; never use a captured stale body.
        if sameStartupActor(actor, confirmed) then break end
        startupActor, stableSince = nil, nil
    end
    task.wait(0.2)
end
startupActor, stableSince = nil, nil -- Không giữ reference của nhân vật cũ qua respawn.

local TweenService = game:GetService("TweenService")

local GUI_NAME = "DracoMonitorUI"
local HostDrain, HostDrainEntry
local function blockHostDrain(reason)
    HostDrain.blockedReason = HostDrain.blockedReason or reason
    return true, HostDrain.blockedReason
end
do
    local key, jobId, userId = "__DRACO_HOST_DRAIN_V1", game.JobId, player.UserId
    local previous = rawget(_G, key)
    local sameContext = type(previous) == "table" and previous.ownerGame == game
        and previous.jobId == jobId and previous.userId == userId
    local knownOtherContext = type(previous) == "table" and typeof(previous.ownerGame) == "Instance"
        and previous.ownerGame:IsA("DataModel") and type(previous.jobId) == "string"
        and type(previous.userId) == "number" and not sameContext
    local valid = sameContext and previous.version == 1 and previous.key == key and type(previous.records) == "table"
        and type(previous.serial) == "number" and previous.serial >= 0
        and previous.serial < 9007199254740991 and previous.serial == math.floor(previous.serial)
        and (previous.blockedReason == nil or type(previous.blockedReason) == "string")
    if valid then
        HostDrain = previous
    else
        HostDrain = { version = 1, key = key, ownerGame = game, jobId = jobId, userId = userId,
            serial = 0, records = {}, current = nil, blockedReason = nil }
        if previous ~= nil and not knownOtherContext then
            HostDrain.uncertifiedPrevious = previous -- Retain references; malformed state is never declared drained.
            blockHostDrain("E_HOST_DRAIN_UNCERTIFIED: registry cũ không xác minh được; cần phiên game/server mới")
        end
        rawset(_G, key, HostDrain)
    end
    local oldGui = playerGui:FindFirstChild(GUI_NAME)
    local matchedGui, foundCurrent, hadPrevious = false, false, false
    for _, record in pairs(HostDrain.records) do
        hadPrevious = true
        if type(record) ~= "table" then
            blockHostDrain("E_HOST_DRAIN_UNCERTIFIED: drain record cũ sai dạng; cần phiên game/server mới")
        else
            if type(record.retired) ~= "boolean" or type(record.closed) ~= "boolean" then
                blockHostDrain("E_HOST_DRAIN_UNCERTIFIED: lifecycle record cũ sai dạng; cần phiên game/server mới")
            end
            record.retired = true -- Fence old owners before Destroying can be deferred.
            if record == HostDrain.current then foundCurrent = true end
            if type(record.readPending) ~= "function" then
                blockHostDrain("E_HOST_DRAIN_UNCERTIFIED: host cũ chưa có live reader; cần phiên game/server mới")
            elseif oldGui and record.gui == oldGui then
                matchedGui = true
            end
        end
    end
    if (HostDrain.current ~= nil and not foundCurrent) or (hadPrevious and HostDrain.current == nil) then
        blockHostDrain("E_HOST_DRAIN_UNCERTIFIED: mất current host cũ; cần phiên game/server mới")
    end
    if oldGui and not matchedGui then
        blockHostDrain("E_LEGACY_HOST: UI Draco cũ không có drain reader đã đăng ký; cần phiên game/server mới")
    end
    HostDrain.serial = HostDrain.serial + 1
    HostDrainEntry = { id = HostDrain.serial, retired = false, closed = false,
        gui = nil, readPending = nil }
    HostDrain.records[HostDrainEntry] = HostDrainEntry -- Identity keys cannot overwrite an older live reader.
    HostDrain.current = HostDrainEntry
    if oldGui then
        local destroyed = pcall(function() oldGui:Destroy() end)
        if not destroyed then
            blockHostDrain("E_HOST_DRAIN_UNCERTIFIED: UI cũ chưa teardown được; cần phiên game/server mới")
        end
    end
end
local function currentHostDrain()
    return rawget(_G, HostDrain.key) == HostDrain and HostDrain.ownerGame == game
        and HostDrain.jobId == game.JobId and HostDrain.userId == player.UserId
        and HostDrain.current == HostDrainEntry and not HostDrainEntry.retired
end
local function retainedHostPending()
    if HostDrain.blockedReason then return true, HostDrain.blockedReason end
    if not currentHostDrain() then return true, "E_HOST_RETIRED: host không còn sở hữu phiên hiện tại" end
    for _, record in pairs(HostDrain.records) do
        if record ~= HostDrainEntry then
            if type(record) ~= "table" or record.retired ~= true or type(record.closed) ~= "boolean"
                or type(record.readPending) ~= "function" then
                return blockHostDrain("E_HOST_DRAIN_UNCERTIFIED: thiếu live reader của host cũ; cần phiên game/server mới")
            end
            local ok, pending, reason = pcall(record.readPending)
            if not ok or type(pending) ~= "boolean" or (reason ~= nil and type(reason) ~= "string") then
                return blockHostDrain("E_HOST_DRAIN_UNCERTIFIED: live reader cũ không hợp lệ; cần phiên game/server mới")
            end
            if pending then return true, reason or "Host cũ còn worker/request thật chưa kết thúc" end
        end
    end
    return false
end

local palette = {
    bg = Color3.fromRGB(15, 17, 22),
    card = Color3.fromRGB(25, 28, 35),
    border = Color3.fromRGB(49, 54, 64),
    gold = Color3.fromRGB(246, 201, 88),
    text = Color3.fromRGB(242, 244, 247),
    muted = Color3.fromRGB(164, 172, 185),
    green = Color3.fromRGB(105, 226, 156),
    red = Color3.fromRGB(255, 112, 112),
    gray = Color3.fromRGB(133, 142, 155),
}

-- [02] ĐỌC THÔNG TIN HIỆN CÓ ------------------------------------------------
local SharedInventoryService, DojoBeltProgress, WhiteService, YellowService, OrangeService, GreenService, BlueService, PurpleService, RedService -- Một snapshot inventory; worker riêng theo checkpoint.
local Inventory = {}
function Inventory.visitContainers(source, visit)
    if source.Character then visit(source.Character, true) end
    local backpack = source:FindFirstChildOfClass("Backpack")
    if backpack then visit(backpack, false) end
end

function Inventory.snapshot(source)
    local snapshot = { tools = {}, byName = {}, equippedCount = 0 }
    Inventory.visitContainers(source, function(container, equipped)
        for _, object in ipairs(container:GetChildren()) do
            if object:IsA("Tool") then
                local entry = snapshot.byName[object.Name]
                if not entry then
                    entry = { backpack = 0, equipped = 0 }
                    snapshot.byName[object.Name] = entry
                end
                if equipped then
                    entry.equipped = entry.equipped + 1
                    snapshot.equippedCount = snapshot.equippedCount + 1
                else
                    entry.backpack = entry.backpack + 1
                end
                snapshot.tools[#snapshot.tools + 1] = {
                    name = object.Name, category = object.ToolTip, equipped = equipped,
                }
            end
        end
    end)
    return snapshot
end

function Inventory.find(snapshot, itemName)
    if type(itemName) ~= "string" or itemName == "" then return nil end
    return snapshot.byName[itemName]
end

function Inventory.getMelee(snapshot)
    local storedName, ambiguous
    for _, item in ipairs(snapshot.tools) do
        if type(item.category) == "string" and item.category:lower():match("^%s*melee%s*$") then
            if item.equipped then return item.name, true end
            if storedName and storedName ~= item.name then ambiguous = true end
            storedName = item.name
        end
    end
    if ambiguous then return nil, false, "Có nhiều bộ võ trong ba lô" end
    return storedName, false
end

local function findRaceValue(source)
    local data = source:FindFirstChild("Data")
    local race = data and data:FindFirstChild("Race")
    return race and race:IsA("StringValue") and race or nil
end

local function textOr(value, fallback)
    return type(value) == "string" and value:find("%S") and value or fallback
end

local Overview = {}
function Overview.read()
    local race = findRaceValue(player)
    local inventory = Inventory.snapshot(player)
    local melee, meleeHeld, meleeNote = Inventory.getMelee(inventory)
    return {
        inventory = inventory,
        race = textOr(race and race.Value, textOr(player:GetAttribute("Race"), "Chưa có dữ liệu")),
        melee = melee,
        meleeHeld = meleeHeld,
        meleeNote = meleeNote,
    }
end

-- [03] SEA DETECTOR — ĐỌC THUẦN, KHÔNG TỰ TRAVEL -----------------------------
local SeaDetector = {}
local SEA_BY_PLACE = {
    [2753915549] = 1, [85211729168715] = 1,
    [4442272183] = 2, [79091703265657] = 2,
    [7449423635] = 3, [100117331123089] = 3,
}
local SEA_NAMES = { [1] = "Sea 1", [2] = "Sea 2", [3] = "Sea 3" }

function SeaDetector.read()
    local placeSea = SEA_BY_PLACE[game.PlaceId]
    if placeSea then return { number = placeSea, source = "PlaceId", name = SEA_NAMES[placeSea] } end
    return { number = nil, reason = "Place ID ngoài bảng 6 ID; chưa nhận diện được Sea." }
end

-- [04] REMOTE & TEAM — CHỈ GỌI REMOTE KHI CÓ BƯỚC CẦN THỰC HIỆN --------------
local alive = true
local remoteInFlight = false
local busoBusy = false -- Cùng flag cho Shared SubmergedExit và Bones, không bị shadow ở phía dưới.
-- Timeout chỉ dừng chờ ở client; request đang treo KHÔNG bị hủy. Không gửi chồng request.
local function invokeCommF(command, ...)
    local blocked, blockedReason = retainedHostPending()
    if blocked then return false, blockedReason end
    if remoteInFlight then return false, "Yêu cầu trước chưa trả lời" end
    local args = table.pack(...)
    local remotes = ReplicatedStorage:FindFirstChild("Remotes") or ReplicatedStorage:WaitForChild("Remotes", 5)
    local remote = remotes and (remotes:FindFirstChild("CommF_") or remotes:WaitForChild("CommF_", 5))
    if not remote or not remote:IsA("RemoteFunction") then return false, "Không tìm thấy CommF_" end
    blocked, blockedReason = retainedHostPending() -- WaitForChild above may have yielded across a reexecution.
    if blocked or not alive then return false, blockedReason or "Script đã đóng trước dispatch" end

    local finished, ok, result = false, false, nil
    remoteInFlight = true
    task.spawn(function()
        local pending, reason = retainedHostPending() -- Actual queued dispatch, not a synthetic cancellation.
        if alive and not pending then
            ok, result = pcall(function()
                return remote:InvokeServer(command, table.unpack(args, 1, args.n))
            end)
        else
            ok, result = false, reason or "Script đã đóng trước dispatch"
        end
        finished = true
        remoteInFlight = false
    end)
    local started = tick()
    while alive and not finished and tick() - started < CONFIG.remoteTimeout do
        task.wait(0.1)
    end
    if not finished then return false, "Remote không phản hồi trong " .. CONFIG.remoteTimeout .. " giây" end
    if not ok then return false, tostring(result) end
    return true, result -- Kết quả remote chưa phải bằng chứng; vẫn kiểm tra Sea/Team thực tế.
end

-- [05] MOVEMENT — KAITUNV4 PROXY TWEEN, GỌN CHO MỘT ĐÍCH ------------------
-- Giữ cơ chế KaitunV4: proxy TweenService 190 studs/s, PreSimulation bám proxy,
-- noclip tạm thời; tôn trọng AntiMover/Teleporting, settle/release và cleanup.
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local BeltHost = {}
function BeltHost.alive() return alive and currentHostDrain() end
function BeltHost.phase1Allowed()
    if not BeltHost.alive() then return false end
    local pending = retainedHostPending()
    return not pending and type(HostDrainEntry.readPending) == "function"
end

local SubmergedExit = {} -- Shared transit: định nghĩa sau Movement, được kiểm trước mỗi tween.
local Movement = {}
do
    local SPEED = 190
    local active, serial = nil, 0

    local function distance(target)
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        return root and (root.Position - target.Position).Magnitude or math.huge
    end

    local function velocity(root, value)
        if not root or not root.Parent then return end
        pcall(function()
            root.AssemblyLinearVelocity = value
            root.AssemblyAngularVelocity = Vector3.zero
        end)
    end

    local function locked(character)
        if not character or character:FindFirstChild("AntiMover") then return true end
        local ok, tagged = pcall(function()
            return CollectionService:HasTag(character, "Teleporting")
        end)
        return ok and tagged == true
    end

    -- Lưu trạng thái từng BasePart để không để lại noclip khi tween dừng, respawn hoặc GUI đóng.
    local function noclipPart(data, part)
        if not part:IsA("BasePart") then return end
        if data.collisionOriginal[part] == nil then
            data.collisionOriginal[part] = part.CanCollide
        end
        if part.CanCollide then part.CanCollide = false end
    end

    local function applyNoclip(data)
        if not CONFIG.noclipDuringTween then return end
        for _, part in ipairs(data.character:GetDescendants()) do
            noclipPart(data, part)
        end
    end

    local function restoreNoclip(data)
        for part, original in pairs(data.collisionOriginal) do
            if part.Parent then part.CanCollide = original end
            data.collisionOriginal[part] = nil
        end
    end

    local function cleanup(data, outcome)
        if not data or data.finished then return end
        data.finished = outcome or "cancelled"
        if data.tween then data.tween:Cancel() end
        if data.step then data.step:Disconnect() end
        if data.characterConnection then data.characterConnection:Disconnect() end
        if data.noclipConnection then data.noclipConnection:Disconnect() end
        if data.humanoid and data.humanoid.Parent then
            data.humanoid.AutoRotate = data.oldAutoRotate
        end
        if data.proxy and data.proxy.Parent then data.proxy:Destroy() end
        if data.stabilizer then data.stabilizer:Destroy() end
        velocity(data.root, Vector3.zero)
        restoreNoclip(data)
        if active == data then active = nil end
    end

    function Movement.cancel(owner)
        if owner and (not active or active.owner ~= owner) then return end
        serial = serial + 1
        cleanup(active, "cancelled")
    end

    function Movement.isMoving()
        return active ~= nil and not active.finished
    end
    function Movement.currentOwner()
        return active and active.owner, active ~= nil
    end

    function Movement.topos(target, permit, owner, holdAtTarget, speedOverride)
        if not BeltHost.phase1Allowed() or typeof(target) ~= "CFrame"
            or (permit and not permit()) then return nil end
        if YellowService and YellowService:Busy() and owner ~= "YellowP2T2" and owner ~= "SubmergedExit" then return nil end
        if OrangeService and OrangeService:Busy() and owner ~= "OrangeP2T3" and owner ~= "SubmergedExit" then return nil end
        if GreenService and GreenService:Busy() and owner ~= "GreenP3T1" and owner ~= "SubmergedExit" then return nil end
        if RedService and RedService:Busy() and owner ~= "RedP4T1" and owner ~= "SubmergedExit" then return nil end
        if not SubmergedExit:MayTween(target, owner) then return nil end -- Direct topos không tween ra khỏi đảo.
        if owner and active and active.owner ~= owner then return nil end
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if not root or not humanoid or humanoid.Health <= 0 then return nil end
        if locked(character) then return nil end
        if not holdAtTarget and distance(target) <= 3 then return true end
        Movement.cancel()
        local id = serial
        local proxy = Instance.new("Part")
        proxy.Name = "KaitunMoveProxy"
        proxy.Anchored = true
        proxy.CanCollide = false
        proxy.CanQuery = false
        proxy.CanTouch = false
        proxy.Transparency = 1
        proxy.Size = Vector3.new(1, 1, 1)
        proxy.CFrame = root.CFrame
        proxy.Parent = workspace
        local stabilizer = Instance.new("BodyVelocity")
        stabilizer.Name = "KaitunMoveStabilizer"
        stabilizer.MaxForce = Vector3.new(1e9, 1e9, 1e9)
        stabilizer.P = 1000000
        stabilizer.Velocity = Vector3.zero
        stabilizer.Parent = root
        local now = os.clock()
        local data = {
            root = root, humanoid = humanoid, character = character, proxy = proxy,
            stabilizer = stabilizer, target = target, oldAutoRotate = humanoid.AutoRotate,
            lastApplied = root.Position, phase = "travel", phaseAt = now,
            quietAt = now, best = distance(target), lastProgress = now,
            retries = 0, locked = false, collisionOriginal = {}, owner = owner,
            holdAtTarget = holdAtTarget == true,
            speed = (type(speedOverride) == "number" and speedOverride > 0) and speedOverride or SPEED,
        }
        active = data
        humanoid.AutoRotate = false
        humanoid.Sit = false
        applyNoclip(data)
        data.noclipConnection = character.DescendantAdded:Connect(function(part)
            if active == data and not data.finished and not data.locked and not locked(character)
                and CONFIG.noclipDuringTween then
                noclipPart(data, part)
            end
        end)
        task.spawn(function()
            pcall(function() player:RequestStreamAroundAsync(target.Position, 5) end)
        end)

        local function launchTween()
            local remaining = (proxy.Position - target.Position).Magnitude
            if remaining <= 1.5 then proxy.CFrame = target; return end
            if data.tween then data.tween:Cancel() end
            data.tween = TweenService:Create(proxy,
                TweenInfo.new(math.clamp(remaining / data.speed, 0.05, 600),
                    Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
                { CFrame = target })
            data.tween:Play()
        end
        if owner == "PurpleP3T3" or owner == "RedP4T1" then
            local function ownsFlight()
                return active == data and serial == id and not data.finished
                    and root.Parent ~= nil and proxy.Parent ~= nil and humanoid.Health > 0
                    and not data.locked and not locked(character) and BeltHost.phase1Allowed()
                    and (not permit or permit())
            end
            data.retarget = function(newTarget, newSpeed)
                if typeof(newTarget) ~= "CFrame" or not ownsFlight() then return false end
                local nextSpeed = (type(newSpeed) == "number" and newSpeed > 0) and newSpeed or SPEED
                local speedChanged = data.speed ~= nextSpeed
                data.speed = nextSpeed
                if data.holdAtTarget and not speedChanged and (newTarget.Position - target.Position).Magnitude <= 2 then
                    return true
                end
                target, data.target = newTarget, newTarget
                local changedAt = os.clock()
                data.phase, data.phaseAt, data.quietAt = "travel", changedAt, changedAt
                data.best, data.lastProgress = (proxy.Position - target.Position).Magnitude, changedAt
                data.retries = 0
                -- Chỉ đổi tween từ proxy hiện tại; giữ stabilizer/noclip/connection và serial.
                if data.tween then
                    data.tween:Cancel()
                    data.tween:Destroy()
                    data.tween = nil
                end
                local ok, reason = pcall(launchTween)
                if not ok then cleanup(data, "tween-error"); return false, reason end
                return true
            end
            data.arrive = function()
                if not ownsFlight() then return false end
                local tolerance = CONFIG.hoverTolerance or 3
                if (root.Position - target.Position).Magnitude > tolerance
                    or (proxy.Position - target.Position).Magnitude > tolerance then return false end
                -- P3T3 bàn giao sang hover ngay trong cùng lượt xử lý, không chờ settle/release.
                cleanup(data, "arrived")
                if data.tween then data.tween:Destroy(); data.tween = nil end
                return true
            end
        end
        local tweenOk = pcall(launchTween)
        if not tweenOk then cleanup(data, "tween-error"); return nil end
        data.characterConnection = player.CharacterAdded:Connect(function()
            if serial == id and active == data then Movement.cancel() end
        end)
        data.step = RunService.PreSimulation:Connect(function(dt)
            if serial ~= id or active ~= data or data.finished then return end
            if not SubmergedExit:MayTween(target, data.owner) then cleanup(data, "submerged-exit-required"); return end
            if not BeltHost.phase1Allowed() or (permit and not permit()) then cleanup(data, "cancelled"); return end
            if not root.Parent or not proxy.Parent or humanoid.Health <= 0 then
                cleanup(data, "character-lost")
                return
            end
            local t = os.clock()
            if locked(character) then
                if not data.locked then
                    data.locked = true
                    if data.tween then data.tween:Cancel() end
                    stabilizer.Parent = nil -- Không chống lại AntiMover/Teleporting bằng BodyVelocity.
                    restoreNoclip(data)
                end
                return
            end
            applyNoclip(data) -- Game có thể bật lại CanCollide; giữ noclip trước mỗi bước physics.
            if data.locked then
                data.locked = false
                stabilizer.Parent = root
                proxy.CFrame = CFrame.new(root.Position) * (target - target.Position)
                data.lastApplied = root.Position
                data.best = (root.Position - target.Position).Magnitude
                data.lastProgress = t
                local resumed = pcall(launchTween)
                if not resumed then cleanup(data, "tween-error"); return end
            end
            local serverPos, proxyPos = root.Position, proxy.Position
            if data.holdAtTarget and (serverPos - data.lastApplied).Magnitude > 35 then
                cleanup(data, "correction")
                return
            end
            local remaining = (proxyPos - target.Position).Magnitude
            local delta = math.clamp(dt or 0.016, 0.001, 0.1)
            local motion = (proxyPos - data.lastApplied) / delta
            if motion.Magnitude > data.speed * 1.03 then motion = motion.Unit * (data.speed * 1.03) end
            stabilizer.Velocity = data.phase == "travel" and motion or Vector3.zero
            root.CFrame = CFrame.new(proxyPos) * (target - target.Position)
            velocity(root, motion)
            data.lastApplied = proxyPos
            if data.phase == "travel" then
                if remaining <= 1.5 then
                    data.phase, data.phaseAt, data.quietAt = "settle", t, t
                    if data.tween then data.tween:Cancel() end
                    proxy.CFrame, root.CFrame = target, target
                    velocity(root, Vector3.zero)
                elseif remaining < data.best - 2 then
                    data.best, data.lastProgress = remaining, t
                elseif t - data.lastProgress > 10 then
                    cleanup(data, "stuck")
                end
            elseif data.phase == "settle" then
                proxy.CFrame, root.CFrame = target, target
                velocity(root, Vector3.zero)
                if (serverPos - target.Position).Magnitude > 4 then data.quietAt = t end
                if t - data.phaseAt >= 0.65 and t - data.quietAt >= 0.35 then
                    data.phase, data.phaseAt = data.holdAtTarget and "hold" or "release", t
                end
            elseif data.phase == "hold" then
                proxy.CFrame, root.CFrame = target, target
                velocity(root, Vector3.zero)
                if not data.holdAtTarget then
                    cleanup(data, "arrived")
                end
            elseif data.phase == "release" then
                if (serverPos - target.Position).Magnitude > 7 then
                    data.retries = data.retries + 1
                    if data.retries > 3 then
                        cleanup(data, "release-fail")
                    else
                        data.phase, data.phaseAt, data.quietAt = "settle", t, t
                    end
                elseif t - data.phaseAt >= 0.35 then
                    cleanup(data, "arrived")
                end
            end
        end)
        return data
    end

    function Movement.followStep(target, permit, owner, speedOverride)
        if typeof(target) ~= "CFrame" or not owner then return false, "INVALID_FOLLOW" end
        if active and active.owner == owner and active.holdAtTarget and not active.finished and active.retarget then
            local ok = active.retarget(target, speedOverride)
            if ok then return true, active end
            cleanup(active, "retarget-reset")
            return false, "RETARGET_RESET"
        end
        local started = Movement.topos(target, permit, owner, true, speedOverride)
        return type(started) == "table", started
    end
    function Movement.cancelHold(owner)
        if active and (not owner or active.owner == owner) then cleanup(active, "cancelled") end
    end

    function Movement.waitFor(target, timeout, tolerance, stopWhen, permit, owner)
        if typeof(target) ~= "CFrame" then return false, "invalid-target" end
        if stopWhen and stopWhen() then return false, "stopped" end
        if SubmergedExit:NeedsExit(target) then
            local outside, reason = SubmergedExit:EnsureOutside(permit, owner, stopWhen)
            if not outside then return false, reason end -- Không khởi tạo tween ngoài đảo khi exit chưa xác nhận.
        end
        if stopWhen and stopWhen() then return false, "stopped" end
        local d = distance(target) -- Recompute sau teleport; actor có thể đã thay đổi.
        local started = Movement.topos(target, permit, owner, false)
        if not started then return false, "rejected" end
        if started == true then return true, "arrived" end
        local deadline = tick() + (timeout or math.max(5, d / SPEED + 8))
        while alive and tick() < deadline and not started.finished do
            if stopWhen and stopWhen() then
                Movement.cancel(owner)
                return false, "stopped"
            end
            task.wait(0.1)
        end
        if not started.finished then Movement.cancel(owner); return false, "timeout" end
        return started.finished == "arrived" and distance(target) <= (tolerance or 6), started.finished
    end
end

-- Cổng chung: chỉ rời Submerged qua bến/remote đã cho phép; không tween xuyên vùng.
-- PlaceId vẫn phải là Sea 3; một yêu cầu teleport mơ hồ không bao giờ bị gửi lặp.
local SUBMERGED_CENTER = Vector3.new(11538.599609375, -2154.7021484375, 9827.3125)
local SUBMERGED_RADIUS = 3000
local SUBMERGED_EXIT_DOCK = CFrame.new(11427.9189, -2156.36401, 9726.24023,
    -0.929097056, -7.17796156E-34, 0.369835705,
    -7.17796156E-34, 1, 1.37611875E-34, -0.369835705, -1.37611875E-34, -0.929097056)
local function inSubmergedRegion(position)
    return position and (position - SUBMERGED_CENTER).Magnitude <= SUBMERGED_RADIUS or false
end

do
    local busy, rpcPending, destroyed = false, false, false
    local outsideActor, outsideCount, outsideAt = nil, 0, 0
    local status = table.freeze({ state = "IDLE", detail = "" })
    local record = HostDrain.submergedExit
    if record == nil then
        record = { issued = false, nextAttemptAt = 0 }
        HostDrain.submergedExit = record -- Pending thật của host cũ do live HostDrain reader quản lý, không đoán issued.
    elseif type(record) ~= "table" or type(record.issued) ~= "boolean"
        or (record.legacyUnknown ~= nil and type(record.legacyUnknown) ~= "boolean")
        or type(record.nextAttemptAt) ~= "number" or record.nextAttemptAt < 0 then
        HostDrain.blockedReason = HostDrain.blockedReason
            or "E_SUBMERGED_EXIT_UNCERTIFIED: trạng thái transport cũ không kiểm chứng được"
        record = { issued = true, nextAttemptAt = math.huge } -- Chỉ bản local để hiển thị; không sửa record lạ.
    end
    local function report(state, detail)
        status = table.freeze({ state = state, detail = tostring(detail or "") })
    end
    local function actorNow()
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if not character or not character:IsDescendantOf(workspace)
            or not root or not root:IsA("BasePart") or root.Parent ~= character
            or not humanoid or humanoid.Parent ~= character or humanoid.Health <= 0 then return nil end
        return { character = character, root = root, humanoid = humanoid }
    end
    local function sameActor(a, b)
        return a and b and a.character == b.character and a.root == b.root and a.humanoid == b.humanoid
    end
    local function allowed(permit, stopWhen)
        if destroyed or not BeltHost.phase1Allowed() or SeaDetector.read().number ~= 3
            or currentTeamName() ~= CONFIG.team then return false end
        local ok, value
        if permit then ok, value = pcall(permit); if not ok or value ~= true then return false end end
        if stopWhen then ok, value = pcall(stopWhen); if not ok or value == true then return false end end
        return true
    end
    local function fresh(actor, permit, stopWhen)
        local current = actorNow()
        if not sameActor(actor, current) or not allowed(permit, stopWhen)
            or current.character:FindFirstChild("AntiMover") then return false end
        local ok, tagged = pcall(function() return CollectionService:HasTag(current.character, "Teleporting") end)
        return ok and tagged == false
    end
    local function atDock(actor, permit, stopWhen)
        return fresh(actor, permit, stopWhen) and inSubmergedRegion(actor.root.Position)
            and (actor.root.Position - SUBMERGED_EXIT_DOCK.Position).Magnitude <= 8
    end
    local function permissionError(value)
        if type(value) == "table" then
            for _, key in ipairs({ "Error", "Message", "Code", "Status" }) do
                if type(value[key]) == "string" and permissionError(value[key]) then return true end
            end
            return false
        end
        local text = tostring(value):lower()
        for _, term in ipairs({ "permission", "identity", "security", "access denied",
            "unauthorized", "not authorized", "forbidden", "capability" }) do
            if text:find(term, 1, true) then return true end
        end
        return false
    end
    local function waitOutside(permit, stopWhen)
        local deadline, previous = os.clock() + 5, nil
        while alive and currentHostDrain() and os.clock() < deadline do
            -- Sau RPC chỉ quan sát actor mới; permit của actor cũ có thể mất vì teleport/respawn.
            -- Không gửi thêm remote hoặc tween trong nhánh này.
            if destroyed or not BeltHost.phase1Allowed() or SeaDetector.read().number ~= 3 then
                return nil, "EXIT_OBSERVATION_CLOSED"
            end
            local actor = actorNow()
            if actor and not inSubmergedRegion(actor.root.Position) then
                if sameActor(previous, actor) then
                    record.issued = false -- Hai lần thấy nhân vật thật ở ngoài; trả quyền cho chuyến mới.
                    record.legacyUnknown = nil
                    record.nextAttemptAt = 0
                    report("OUTSIDE_CONFIRMED", "Đã quan sát ngoài Submerged 2 lần; tiếp tục đích cũ.")
                    return actor
                end
                previous = actor
            else
                previous = nil
            end
            task.wait(0.2)
        end
        report("WAIT_EXIT_CONFIRM", "Đã gửi teleport nhưng chưa thấy ra ngoài; không gửi lại yêu cầu mơ hồ.")
        return nil, "EXIT_UNCONFIRMED_NO_RESEND"
    end
    local function callTransport(remote, args, actor, permit, stopWhen, stage)
        if rpcPending or remoteInFlight or busoBusy then return false, "EXIT_RPC_BUSY", false end
        if not atDock(actor, permit, stopWhen) then return false, "EXIT_DOCK_PRECONDITION_LOST", false end
        -- Không có yield giữa lần kiểm cuối cùng và InvokeServer.
        rpcPending, remoteInFlight = true, true
        report(stage, "Đang chờ SubmarineTransportation trả lời thật.")
        local ok, reply = pcall(function() return remote:InvokeServer(table.unpack(args, 1, args.n)) end)
        rpcPending, remoteInFlight = false, false -- Chỉ actual native return nhả cả hai khóa; không timeout giả hủy.
        if permissionError(reply) then
            local detail = type(reply) == "table" and (reply.Error or reply.Message or reply.Code or reply.Status) or reply
            HostDrain.blockedReason = HostDrain.blockedReason or ("E_SUBMERGED_EXIT_PERMISSION: " .. tostring(detail))
            report("BLOCKED", HostDrain.blockedReason)
            return false, HostDrain.blockedReason, true
        end
        if not ok then return false, tostring(reply), true end
        if reply == false then return false, false, true end
        return true, reply, true
    end
    function SubmergedExit:NeedsExit(target)
        if typeof(target) ~= "CFrame" or inSubmergedRegion(target.Position) then return false end
        local actor = actorNow()
        return actor ~= nil and inSubmergedRegion(actor.root.Position)
    end
    function SubmergedExit:MayTween(target, owner)
        if typeof(target) ~= "CFrame" then return false end
        if busy and owner ~= "SubmergedExit" then return false end
        return not self:NeedsExit(target) -- Direct topos không thể bay ra đảo khi chưa xác nhận exit.
    end
    function SubmergedExit:GetStatus() return status end
    function SubmergedExit:HasPending() return busy or rpcPending end
    function SubmergedExit:ObserveOutside()
        if not record.issued or destroyed or not currentHostDrain() then return end
        local actor = actorNow()
        if not actor or inSubmergedRegion(actor.root.Position) then
            outsideActor, outsideCount = nil, 0
            return
        end
        local now = os.clock()
        if sameActor(actor, outsideActor) and now - outsideAt >= 0.15 then
            outsideCount = outsideCount + 1
        else
            outsideCount = 1
        end
        outsideActor, outsideAt = actor, now
        if outsideCount >= 2 then
            record.issued, record.legacyUnknown, record.nextAttemptAt = false, nil, 0
            report("OUTSIDE_CONFIRMED", "Đã thấy actor ở ngoài Submerged hai lần; bỏ tombstone transport.")
        end
    end
    function SubmergedExit:Destroy()
        destroyed = true
        Movement.cancel("SubmergedExit")
        -- Giữ ledger và RPC thực; Destroy không xác nhận đã teleport.
    end
    function SubmergedExit:EnsureOutside(permit, owner, stopWhen)
        local actor = actorNow()
        if not actor then return nil, "EXIT_ACTOR_MISSING" end
        if not inSubmergedRegion(actor.root.Position) then
            if record.issued then return waitOutside(permit, stopWhen) end
            return actor
        end
        if busy then return nil, "EXIT_ALREADY_RUNNING" end
        if owner ~= "WhiteP2T1" and WhiteService and WhiteService:Busy() then
            return nil, "WHITE_WORKER_BUSY"
        end
        if owner ~= "YellowP2T2" and YellowService and YellowService:Busy() then
            return nil, "YELLOW_WORKER_BUSY"
        end
        if owner ~= "OrangeP2T3" and OrangeService and OrangeService:Busy() then
            return nil, "ORANGE_WORKER_BUSY"
        end
        if owner ~= "GreenP3T1" and GreenService and GreenService:Busy() then
            return nil, "GREEN_WORKER_BUSY"
        end
        if owner ~= "RedP4T1" and RedService and RedService:Busy() then
            return nil, "RED_WORKER_BUSY"
        end
        if not allowed(permit, stopWhen) then return nil, "EXIT_NOT_PERMITTED" end
        if HostDrain.blockedReason then return nil, HostDrain.blockedReason end
        if record.legacyUnknown then
            -- Di trú marker giả của bản cũ: chỉ chờ việc thật, không khóa vĩnh viễn vì thiếu ledger.
            local oldPending, oldReason = retainedHostPending()
            if oldPending or rpcPending or remoteInFlight or busoBusy then
                report("WAIT_EXIT_RPC", oldReason or "RPC thật chưa kết thúc; chờ drain trước yêu cầu thoát mới.")
                return nil, "EXIT_RPC_BUSY"
            end
            record.issued, record.legacyUnknown, record.nextAttemptAt = false, nil, 0
            report("EXIT_RPC_DRAINED", "Host cũ đã drain; tiếp tục chuỗi thoát Submerged bình thường.")
        end
        local movingOwner, moving = Movement.currentOwner()
        if moving then
            if movingOwner ~= owner then return nil, "EXIT_FOREIGN_MOVEMENT" end
            Movement.cancel(owner) -- Chỉ kết thúc tween của chính phase đang xin exit.
        end
        busy = true
        local ok, result, reason = pcall(function()
            if record.issued then return waitOutside(permit, stopWhen) end
            if os.clock() < record.nextAttemptAt then
                return nil, "EXIT_RETRY_COOLDOWN"
            end
            report("EXIT_DOCK", "Đang đi bến thoát Submerged trước khi tween tới đích ngoài đảo.")
            local same = function() return fresh(actor, permit, stopWhen) end
            -- Như ThamKhao: đã ở trong range 8 thì gọi transport, không ép tween lại tọa độ.
            if not atDock(actor, permit, stopWhen) then
                local reached = Movement.waitFor(SUBMERGED_EXIT_DOCK, nil, 8,
                    function() return not same() end, same, "SubmergedExit")
                if not reached and not atDock(actor, permit, stopWhen) then
                    report("EXIT_DOCK_WAIT", ("Chưa tới bến thoát: còn %.1f studs; chưa gửi GetAvailableLocations")
                        :format((actor.root.Position - SUBMERGED_EXIT_DOCK.Position).Magnitude))
                    return nil, "EXIT_DOCK_NOT_CONFIRMED"
                end
            end
            if not atDock(actor, permit, stopWhen) then return nil, "EXIT_DOCK_PRECONDITION_LOST" end
            report("EXIT_DOCK_READY", "Đã ở bến ra trong 8 studs; đọc GetAvailableLocations rồi InitiateTeleport Hydra Town.")
            local modules = ReplicatedStorage:FindFirstChild("Modules")
            local net = modules and modules:FindFirstChild("Net")
            local remote = net and net:FindFirstChild("RF/SubmarineTransportation")
            if not remote or not remote:IsA("RemoteFunction") then
                report("EXIT_REMOTE_MISSING", "Chưa có RF/SubmarineTransportation đúng loại.")
                return nil, "EXIT_REMOTE_MISSING"
            end
            local available, locations = callTransport(remote, table.pack("GetAvailableLocations"),
                actor, permit, stopWhen, "EXIT_LOCATIONS")
            if not available then
                record.nextAttemptAt = os.clock() + 3
                return nil, "EXIT_LOCATIONS: " .. tostring(locations)
            end
            -- Giống chuỗi tham khảo: chỉ cần RPC GetAvailableLocations đã trả bình thường.
            -- Không suy diễn quyền từ kiểu response/allowlist local; server xử lý InitiateTeleport và có thể từ chối.
            report("EXIT_LOCATIONS_READY", "GetAvailableLocations đã trả; tiếp tục InitiateTeleport Hydra Town.")
            if not atDock(actor, permit, stopWhen) then return nil, "EXIT_DOCK_PRECONDITION_LOST" end
            record.issued = true -- Tombstone trước khi phát lệnh; không double-teleport qua reexecute.
            local sent, reply, dispatched = callTransport(remote, table.pack("InitiateTeleport", "Hydra Town"),
                actor, permit, stopWhen, "EXIT_TELEPORT")
            if not sent then
                if not dispatched or reply == false then
                    record.issued = false -- Chưa dispatch hoặc server trả rõ false.
                    record.nextAttemptAt = os.clock() + 3
                end
                return nil, "EXIT_TELEPORT: " .. tostring(reply)
            end
            return waitOutside(permit, stopWhen)
        end)
        busy = false
        if not ok then
            report("EXIT_ERROR", tostring(result))
            return nil, "EXIT_ERROR: " .. tostring(result)
        end
        return result, reason
    end
end

-- [06] VIEW — MỘT TAB, KHÔNG QUYẾT ĐỊNH LOGIC -------------------------------
local View = {}
local function create(className, parent, props)
    local object = Instance.new(className)
    for key, value in pairs(props) do object[key] = value end
    object.Parent = parent
    return object
end

local function corner(parent, radius)
    create("UICorner", parent, { CornerRadius = UDim.new(0, radius or 9) })
end

local function label(parent, name, text, size, color, bold)
    return create("TextLabel", parent, {
        Name = name, Text = text, Size = size, BackgroundTransparency = 1,
        Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham,
        TextColor3 = color or palette.text, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, RichText = false,
    })
end

local function makeCard(parent, order, height)
    local card = create("Frame", parent, {
        LayoutOrder = order, Size = UDim2.new(1, -4, 0, height),
        BackgroundColor3 = palette.card, BorderSizePixel = 0,
    })
    corner(card)
    create("UIStroke", card, { Color = palette.border, Thickness = 1 })
    return card
end

local function makeStepRow(parent, order, title)
    local row = makeCard(parent, order, 225)
    local ring = create("Frame", row, {
        Name = "PulseRing", AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(24, 40), Size = UDim2.fromOffset(12, 12),
        BackgroundTransparency = 1, ZIndex = 2,
    })
    corner(ring, 100)
    local ringStroke = create("UIStroke", ring, { Color = palette.gray, Transparency = 1, Thickness = 1.5 })
    local dot = create("Frame", row, {
        Name = "StatusDot", AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(24, 40), Size = UDim2.fromOffset(10, 10),
        BackgroundColor3 = palette.gray, BorderSizePixel = 0, ZIndex = 3,
    })
    corner(dot, 100)
    local heading = label(row, "Heading", title, UDim2.new(1, -170, 0, 24), palette.text, true)
    heading.Position = UDim2.fromOffset(46, 9)
    heading.TextSize = 12
    local badge = label(row, "Badge", "WAIT", UDim2.fromOffset(108, 24), palette.gray, true)
    badge.Position = UDim2.new(1, -122, 0, 9)
    badge.TextXAlignment = Enum.TextXAlignment.Right
    badge.TextSize = 11
    local detail = label(row, "Detail", "Đang chờ...", UDim2.new(1, -66, 0, 105), palette.muted, false)
    detail.Position = UDim2.fromOffset(46, 52)
    detail.TextWrapped = true
    detail.TextTruncate = Enum.TextTruncate.None
    detail.TextYAlignment = Enum.TextYAlignment.Top
    detail.TextSize = 13
    detail.TextScaled = true
    create("UITextSizeConstraint", detail, { MinTextSize = 10, MaxTextSize = 13 })
    local hint = label(row, "NextStep", "KIỂM TRA TOOL  →  MUA TẠI UZOTH  →  MASTERY 500", UDim2.new(1, -32, 0, 34), palette.gold, true)
    hint.Position = UDim2.fromOffset(16, 178)
    hint.TextSize = 11
    hint.TextWrapped = true
    hint.TextTruncate = Enum.TextTruncate.None
    return { frame = row, heading = heading, dot = dot, ring = ring, ringStroke = ringStroke, badge = badge, detail = detail, hint = hint, tweens = {} }
end

function View.setIndicator(row, state)
    if row.state == state then return end
    for _, tween in ipairs(row.tweens) do tween:Cancel() end
    row.tweens = {}
    row.state = state
    local colors = { done = palette.green, working = palette.red, wait = palette.gray, blocked = palette.gold }
    local names = { done = "DONE", working = "WORKING", wait = "WAIT", blocked = "CẦN KIỂM TRA" }
    local color = colors[state] or palette.gray
    row.dot.BackgroundColor3 = color
    row.dot.BackgroundTransparency = 0
    row.dot.Size = UDim2.fromOffset(10, 10)
    row.ring.Size = UDim2.fromOffset(12, 12)
    row.ringStroke.Color = color
    row.ringStroke.Transparency = 1
    row.badge.Text = names[state] or "WAIT"
    row.badge.TextColor3 = color

    -- DONE xanh nhấp nháy + tỏa vòng; WORKING đỏ nhấp nháy + tỏa vòng.
    -- WAIT xám và BLOCKED vàng đứng im, không đánh lừa rằng tác vụ đang chạy.
    if state == "done" or state == "working" then
        row.ringStroke.Transparency = 0.2
        local duration = state == "working" and 1.0 or 1.4
        local blink = TweenService:Create(row.dot,
            TweenInfo.new(duration * 0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
            { BackgroundTransparency = 0.65 })
        local expand = TweenService:Create(row.ring,
            TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1, false),
            { Size = UDim2.fromOffset(36, 36) })
        local fade = TweenService:Create(row.ringStroke,
            TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1, false),
            { Transparency = 1 })
        row.tweens = { blink, expand, fade }
        for _, tween in ipairs(row.tweens) do tween:Play() end
    end
end

function View.mount(parent)
    local gui = create("ScreenGui", nil, {
        Name = GUI_NAME, ResetOnSpawn = false, DisplayOrder = 25,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    })
    local panel = create("Frame", gui, {
        Name = "MainFrame", AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(820, 525),
        BackgroundColor3 = palette.bg, BorderSizePixel = 0,
    })
    local scale = create("UIScale", panel, { Scale = 1 }) -- Fit khung hình, không scroll.
    corner(panel, 12)
    create("UIStroke", panel, { Color = palette.border, Thickness = 1 })
    local title = label(panel, "Title", "DRACO  /  CONTROL CENTER", UDim2.new(1, -92, 0, 28), palette.gold, true)
    title.Position = UDim2.fromOffset(16, 10)
    title.TextSize = 14
    local subtitle = label(panel, "Subtitle", "TỔNG QUAN   /   DRAGON TALON   /   MASTERY 500", UDim2.new(1, -32, 0, 18), palette.muted)
    subtitle.Position = UDim2.fromOffset(16, 39)
    subtitle.TextSize = 10
    subtitle.Size = UDim2.fromOffset(400, 18)
    local hide = create("TextButton", panel, {
        Name = "Minimize", Position = UDim2.new(1, -53, 0, 12), Size = UDim2.fromOffset(38, 27),
        Text = "—", BackgroundColor3 = palette.card, BorderSizePixel = 0,
        TextColor3 = palette.text, Font = Enum.Font.GothamBold, TextSize = 17,
    })
    corner(hide, 7)
    create("Frame", panel, {
        Position = UDim2.fromOffset(0, 62), Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = palette.border, BorderSizePixel = 0,
    })

    local content = create("Frame", panel, {
        Name = "OverviewTab", Position = UDim2.fromOffset(0, 0), Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
    })
    local foundationCard = makeCard(content, 0, 60)
    foundationCard.Position = UDim2.fromOffset(16, 70)
    foundationCard.Size = UDim2.fromOffset(788, 60)
    local foundation = {}
    local function foundationChip(key, x, caption)
        local captionLabel = label(foundationCard, key .. "Caption", caption, UDim2.fromOffset(245, 20), palette.muted, true)
        captionLabel.Position = UDim2.fromOffset(x, 8)
        captionLabel.TextSize = 10
        local value = label(foundationCard, key .. "Value", "CHỜ XÁC NHẬN", UDim2.fromOffset(245, 24), palette.gray, true)
        value.Position = UDim2.fromOffset(x, 28)
        value.TextSize = 12
        foundation[key] = value
    end
    foundationChip("sea", 16, "KHU VỰC")
    foundationChip("team", 272, "ĐỘI")
    foundationChip("character", 528, "NHÂN VẬT")

    local progressCard = makeCard(content, 1, 68)
    progressCard.Position = UDim2.fromOffset(16, 142)
    progressCard.Size = UDim2.fromOffset(474, 68)
    local progressTitle = label(progressCard, "ProgressTitle", "TIẾN TRÌNH / PHASE 1", UDim2.new(1, -122, 0, 21), palette.muted, true)
    progressTitle.Position = UDim2.fromOffset(13, 10)
    progressTitle.TextSize = 11
    local progressCount = label(progressCard, "ProgressCount", "0 / 4 DONE", UDim2.fromOffset(104, 21), palette.gold, true)
    progressCount.Position = UDim2.new(1, -117, 0, 10)
    progressCount.TextXAlignment = Enum.TextXAlignment.Right
    progressCount.TextSize = 11
    local progressTrack = create("Frame", progressCard, {
        Position = UDim2.fromOffset(13, 42), Size = UDim2.new(1, -26, 0, 8),
        BackgroundColor3 = palette.border, BorderSizePixel = 0,
    })
    corner(progressTrack, 6)
    local progressFill = create("Frame", progressTrack, {
        Size = UDim2.fromScale(0, 1), BackgroundColor3 = palette.gold, BorderSizePixel = 0,
    })
    corner(progressFill, 6)
    local retry = create("TextButton", content, {
        Name = "Retry", Position = UDim2.fromOffset(16, 459),
        Size = UDim2.fromOffset(474, 40), Visible = false,
        BackgroundColor3 = palette.card, BorderSizePixel = 0,
        Text = "Thử lại bước đang bị chặn", TextColor3 = palette.gold,
        Font = Enum.Font.GothamBold, TextSize = 12,
    })
    corner(retry, 7)

    local phaseRow = makeStepRow(content, 3, "PHASE 1  /  DRAGON TALON")
    phaseRow.frame.Position = UDim2.fromOffset(16, 220)
    phaseRow.frame.Size = UDim2.fromOffset(474, 225)
    local info = makeCard(content, 4, 210)
    info.Position = UDim2.fromOffset(502, 142)
    info.Size = UDim2.fromOffset(302, 210)
    local infoTitle = label(info, "InfoTitle", "THÔNG TIN NHÂN VẬT", UDim2.new(1, -26, 0, 20), palette.gold, true)
    infoTitle.Position = UDim2.fromOffset(13, 9)
    infoTitle.TextSize = 11
    local function infoLine(name, y)
        local line = label(info, name, "", UDim2.new(1, -26, 0, 22), palette.text)
        line.Position = UDim2.fromOffset(13, y)
        return line
    end
    local playerLine = infoLine("Player", 34)
    local placeLine = infoLine("Place", 58)
    local raceLine = infoLine("Race", 82)
    local meleeLine = infoLine("Melee", 106)
    local query = create("TextBox", info, {
        Name = "InventoryQuery", Position = UDim2.fromOffset(13, 138),
        Size = UDim2.new(1, -26, 0, 29), BackgroundColor3 = palette.bg, BorderSizePixel = 0,
        Text = "", PlaceholderText = "Tìm item theo đúng tên...", ClearTextOnFocus = false,
        TextColor3 = palette.text, PlaceholderColor3 = palette.muted,
        Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
    })
    corner(query, 6)
    create("UIPadding", query, { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) })
    local inventoryResult = infoLine("InventoryResult", 175)
    inventoryResult.TextSize = 12
    inventoryResult.TextScaled = true
    create("UITextSizeConstraint", inventoryResult, { MinTextSize = 10, MaxTextSize = 12 })

    local signal = makeCard(content, 5, 146)
    signal.Position = UDim2.fromOffset(502, 361)
    signal.Size = UDim2.fromOffset(302, 146)
    local signalTitle = label(signal, "SignalTitle", "PHASE / INVENTORY / HOP", UDim2.new(1, -26, 0, 20), palette.gold, true)
    signalTitle.Position = UDim2.fromOffset(13, 9)
    signalTitle.TextSize = 11
    local phase = label(signal, "Phase", "", UDim2.new(1, -26, 0, 22), palette.text)
    phase.Position = UDim2.fromOffset(13, 33)
    phase.TextScaled = true
    create("UITextSizeConstraint", phase, { MinTextSize = 10, MaxTextSize = 13 })
    local detail = label(signal, "Action", "", UDim2.new(1, -26, 0, 22), palette.muted)
    detail.Position = UDim2.fromOffset(13, 55)
    detail.Size = UDim2.new(1, -26, 0, 32)
    detail.TextWrapped = true
    detail.TextTruncate = Enum.TextTruncate.None
    detail.TextScaled = true
    create("UITextSizeConstraint", detail, { MinTextSize = 10, MaxTextSize = 12 })
    local verification = label(signal, "Verification", "", UDim2.new(1, -26, 0, 22), palette.muted)
    verification.Position = UDim2.fromOffset(13, 90)
    verification.Size = UDim2.new(1, -26, 0, 48)
    verification.TextWrapped = true
    verification.TextTruncate = Enum.TextTruncate.None
    verification.TextYAlignment = Enum.TextYAlignment.Top
    verification.TextScaled = true
    create("UITextSizeConstraint", verification, { MinTextSize = 10, MaxTextSize = 12 })

    local restore = create("TextButton", gui, {
        Name = "Restore", Position = UDim2.new(1, -105, 0.28, 0), Size = UDim2.fromOffset(90, 34),
        Text = "DRACO", BackgroundColor3 = palette.bg, BorderSizePixel = 0,
        TextColor3 = palette.gold, Font = Enum.Font.GothamBold, TextSize = 12,
        Visible = false,
    })
    corner(restore, 8)
    create("UIStroke", restore, { Color = palette.gold, Thickness = 1 })
    gui.Parent = parent
    return {
        gui = gui, panel = panel, scale = scale, hide = hide, restore = restore, retry = retry,
        foundation = foundation, phaseOne = phaseRow, subtitle = subtitle, progressTitle = progressTitle,
        progressCount = progressCount, progressFill = progressFill,
        player = playerLine, place = placeLine, race = raceLine, melee = meleeLine,
        query = query, inventoryResult = inventoryResult,
        phase = phase, detail = detail, verification = verification,
    }
end

function View.renderSteps(ui, steps)
    local row, route = ui.phaseOne, steps.dojo
    local phaseOneDone = steps.phaseOne.state == "done"
    local mode = phaseOneDone and "dojo" or "phaseOne"
    if row.mode ~= mode then row.mode, row.state = mode, nil end
    local highest = route and (route.valid and route.highest or route.lastHighest)
    local done = phaseOneDone and 1 or 0
    if phaseOneDone and highest then
        if highest >= 3 then done = done + 1 end
        if highest >= 6 then done = done + 1 end
        if highest >= 8 then done = done + 1 end
    end
    ui.progressTitle.Text = phaseOneDone and route and not route.valid
        and "TIẾN TRÌNH / CHỜ INVENTORY" or "TIẾN TRÌNH / 4 PHASE"
    ui.progressCount.Text = phaseOneDone and (not route or not route.valid)
        and "? / 4 DONE" or ("%d / 4 DONE"):format(done)
    ui.progressFill.Size = UDim2.fromScale(done / 4, 1)
    ui.progressFill.BackgroundColor3 = phaseOneDone and (not route or not route.valid) and palette.gray
        or (done == 4 and palette.green or palette.gold)

    if phaseOneDone then
        local whiteTask = route and route.valid and route.highest == 0 and route.phase == 2 and route.task == 1
        local yellowTask = route and route.valid and route.highest == 1 and route.phase == 2 and route.task == 2
        local orangeTask = route and route.valid and route.highest == 2 and route.phase == 2 and route.task == 3
        local greenTask = route and route.valid and route.highest == 3 and route.phase == 3 and route.task == 1
        local blueTask = (route and route.valid and route.highest == 4 and route.phase == 3 and route.task == 2)
            or (steps.blue and steps.blue.holdingTeam == true)
        local purpleTask = not blueTask and route and route.valid and route.highest == 5 and route.phase == 3 and route.task == 3
        local redTask = route and route.valid and route.highest == 6 and route.phase == 4 and route.task == 1
        local white = whiteTask and steps.white or nil
        local yellow = yellowTask and steps.yellow or nil
        local orange = orangeTask and steps.orange or nil
        local green = greenTask and steps.green or nil
        local blue = blueTask and steps.blue or nil
        local purple = purpleTask and steps.purple or nil
        local red = redTask and steps.red or nil
        ui.subtitle.Text = whiteTask and "DOJO WHITE   /   P2T1 · SUBMERGED"
            or (yellowTask and "DOJO YELLOW   /   P2T2 · SEA EVENTS"
                or (orangeTask and "DOJO ORANGE   /   P2T3 · LOCAL TRADE"
                    or (greenTask and "DOJO GREEN   /   P3T1 · DANGER 6 · 06:00"
                        or (blueTask and "DOJO BLUE   /   P3T2 · FRUIT DROP"
                            or (purpleTask and "DOJO PURPLE   /   P3T3 · COMBAT ĐÃ GHÉP"
                                or (redTask and "DOJO RED   /   P4T1 · TERRORSHARK + PIRATEBRIGADE"
                                    or "DOJO TRAINER BELT   /   CHỈ NHẬN DIỆN PHASE VÀ TASK"))))))
        row.heading.Text = route and route.valid
            and ("PHASE %d  /  DOJO TRAINER BELT"):format(route.phase) or "DOJO TRAINER BELT  /  CHỜ INVENTORY"
        View.setIndicator(row, white and white.state or (yellow and yellow.state or (orange and orange.state or (green and green.state or (blue and blue.state or (purple and purple.state or (red and red.state or (route and route.state or "wait"))))))))
        if route and route.valid then
            row.detail.Text = ("Belt cao nhất: %s · %d/8\n%s"):format(route.highestName, route.highest, route.detail)
            if route.complete then
                row.hint.Text = "ĐÃ ĐỦ 8 BELT · PHASE 4 HOÀN TẤT · CHƯA CẤU HÌNH PHASE SAU"
            elseif whiteTask then
                row.badge.Text = white and white.badge or "CHỜ CHECKPOINT"
                row.detail.Text = white and white.detail or "Chưa có White; chờ worker P2T1."
                row.hint.Text = "DOJO → SUBMERGED → 30 LOCAL → DOJO · ĐỦ GOAL MỚI CLAIM · INVENTORY DONE"
            elseif yellowTask then
                row.badge.Text = yellow and yellow.badge or "CHỜ CHECKPOINT"
                row.detail.Text = yellow and yellow.detail or "Đã White; chờ worker Yellow P2T2."
                row.hint.Text = "MỘT MOB LIVE · D6 DỪNG TÀU · CHẾT MUA TÀU MỚI · GOAL/INVENTORY"
            elseif orangeTask then
                row.badge.Text = orange and orange.badge or "CHỜ SERVER TRADE"
                row.detail.Text = orange and orange.detail or "Đã Yellow; chờ điều phối team Orange P2T3."
                row.hint.Text = "TEAM 2 · ≤40% · LEADER HOP / MEMBER JOIN · TTL 4 PHÚT · ORANGE THẬT"
            elseif greenTask then
                row.badge.Text = green and green.badge or "CHỜ CHECKPOINT"
                row.detail.Text = green and green.detail or "Đã Orange; chờ worker Green P3T1."
                row.hint.Text = "DOJO → MUA TÀU → DANGER 6 (06:00) → RESET HỒI SINH → DOJO CLAIM · GREEN THẬT"
            elseif blueTask then
                row.badge.Text = blue and blue.badge or "CHỜ SERVER BLUE"
                row.detail.Text = blue and blue.detail or "Đã Green; chờ điều phối team Blue P3T2."
                row.hint.Text = "TEAM 2 · LEADER HOP / MEMBER HỘI TỤ DOJO · ĐỦ 2 BLUE MỚI ĐÓNG TEAM"
            elseif purpleTask then
                row.badge.Text = purple and purple.badge or "CHỜ CHECKPOINT"
                row.detail.Text = purple and purple.detail or "Blue cao nhất; chờ Purple P3T3."
                row.hint.Text = "TASK 3/3 · PROGRESS/QUEST/TWEEN/HOP/CLAIM/COMBAT ĐÃ NỐI"
            elseif redTask then
                row.badge.Text = red and red.badge or "CHỜ CHECKPOINT"
                row.detail.Text = red and red.detail or "Đã Purple; chờ worker Red P4T1."
                row.hint.Text = "DOJO → PIRATEBRIGADE → TERRORSHARK → DOJO CLAIM · RED THẬT"
            else
                row.badge.Text = "CHỜ HƯỚNG DẪN"
                row.hint.Text = ("TASK %d/%d → %s · CHƯA THÊM HÀNH ĐỘNG LÀM NHIỆM VỤ"):format(
                    route.task, route.total, route.nextBelt.name)
            end
        else
            row.detail.Text = "Phase 1 đã xác nhận Dragon Talon + mastery 500.\nInventory: "
                .. (route and route.detail or "Chờ snapshot khởi tạo")
            row.hint.Text = "CHƯA ĐỦ DỮ LIỆU INVENTORY · KHÔNG ĐOÁN PHASE/TASK"
            if not route or route.state ~= "blocked" then row.badge.Text = "CHỜ INVENTORY" end
        end
    else
        ui.subtitle.Text = "TỔNG QUAN   /   DRAGON TALON   /   MASTERY 500"
        row.heading.Text = "PHASE 1  /  DRAGON TALON"
        View.setIndicator(row, steps.phaseOne.state)
        row.detail.Text = steps.phaseOne.detail
        if steps.phaseOne.detail:find("Không nhận nhiệm vụ", 1, true) then
            row.hint.Text = "CẦM DRAGON TALON · BUSO · ĐÁNH CỤM BONES (KHÔNG QUEST)"
        elseif steps.phaseOne.detail:find("Chưa đánh/gom/cố định", 1, true) then
            row.hint.Text = "CHUẨN BỊ BÃI BONES · COMBAT CHƯA TÍCH HỢP"
        elseif steps.phaseOne.state == "blocked" then
            row.hint.Text = "CÓ LỖI: XEM CHI TIẾT VÀ BẤM THỬ LẠI"
        elseif steps.phaseOne.state == "wait" then
            row.hint.Text = "CHỜ CÁC ĐIỀU KIỆN CƠ BẢN HOẶC DỮ LIỆU TOOL"
        else
            row.hint.Text = "KIỂM TRA TOOL  →  TỚI UZOTH  →  MASTERY 500"
        end
    end

    local seaName = steps.sea.number and ("SEA " .. steps.sea.number) or "SEA ?"
    ui.foundation.sea.Text = steps.sea.state == "done" and "SEA 3 · SẴN SÀNG"
        or (steps.sea.state == "blocked" and (seaName .. " · CẦN KIỂM TRA") or (seaName .. " · ĐANG CHUYỂN"))
    ui.foundation.team.Text = steps.team.state == "done" and (CONFIG.team:upper() .. " · SẴN SÀNG")
        or (steps.team.state == "blocked" and "TEAM · CẦN KIỂM TRA" or "TEAM · ĐANG ĐỢI")
    ui.foundation.character.Text = steps.character.state == "done" and "CHARACTER READY" or "CHỜ NHÂN VẬT"
    for _, key in ipairs({ "sea", "team", "character" }) do
        local state = steps[key].state
        ui.foundation[key].TextColor3 = state == "done" and palette.green
            or (state == "blocked" and palette.gold or palette.gray)
    end
    ui.retry.Visible = (steps.sea.state == "blocked" or steps.team.state == "blocked"
        or steps.character.state == "blocked" or steps.phaseOne.state == "blocked"
        or (phaseOneDone and route and route.valid and route.highest == 0
            and steps.white and steps.white.retryable == true)
        or (phaseOneDone and route and route.valid and route.highest == 1
            and steps.yellow and steps.yellow.retryable == true)
        or (phaseOneDone and route and route.valid and route.highest == 2
            and steps.orange and steps.orange.retryable == true)
        or (phaseOneDone and route and route.valid and route.highest == 3
            and steps.green and steps.green.retryable == true)
        or (phaseOneDone and ((route and route.valid and route.highest == 4) or (steps.blue and steps.blue.holdingTeam == true))
            and steps.blue and steps.blue.retryable == true)
        or (phaseOneDone and route and route.valid and route.highest == 6
            and steps.red and steps.red.retryable == true))
end

function View.renderInventory(ui, snapshot)
    local shared = SharedInventoryService:GetSnapshot() -- Chỉ đọc cache; không require/GetTiles trong UI.
    local query = ui.query.Text:match("^%s*(.-)%s*$")
    if query == "" then
        ui.inventoryResult.Text = shared.valid
            and ("Kho: %d loại · Tool: %d · Cầm: %d"):format(shared.total, #snapshot.tools, snapshot.equippedCount)
            or ("Tool: %d · Cầm: %d · Kho: chờ dữ liệu"):format(#snapshot.tools, snapshot.equippedCount)
        ui.inventoryResult.TextColor3 = palette.muted
        return
    end
    local tool = Inventory.find(snapshot, query)
    if tool then
        ui.inventoryResult.Text = ("Tìm thấy · Ba lô: %d · Đang cầm: %d"):format(tool.backpack, tool.equipped)
        ui.inventoryResult.TextColor3 = palette.green
    elseif not shared.valid then
        ui.inventoryResult.Text = "Kho chưa sẵn sàng; chưa kết luận thiếu item"
        ui.inventoryResult.TextColor3 = palette.gold
    elseif shared.byName[query] ~= nil then
        ui.inventoryResult.Text = ("Trong inventory: %s ×%s"):format(query, tostring(shared.byName[query]))
        ui.inventoryResult.TextColor3 = shared.byName[query] > 0 and palette.green or palette.muted
    else
        ui.inventoryResult.Text = "Không thấy item có đúng tên này"
        ui.inventoryResult.TextColor3 = palette.muted
    end
end

function View.renderOverview(ui, status)
    ui.player.Text = "Player: " .. player.Name
    ui.place.Text = ("Place ID: %.0f"):format(game.PlaceId)
    ui.race.Text = "Race: " .. status.race
    local meleeText = status.meleeNote or "Chưa thấy Melee"
    if status.melee then
        meleeText = status.melee .. (status.meleeHeld and " (đang cầm)" or " (trong ba lô)")
    end
    ui.melee.Text = "Melee: " .. meleeText
    ui.melee.TextColor3 = status.meleeHeld and palette.gold or palette.text
    View.renderInventory(ui, status.inventory)
end

function View.renderRuntimeStatus(ui, steps, hop, hopWatch)
    local route = steps.dojo
    if steps.phaseOne.state ~= "done" then
        ui.phase.Text = "Phase 1 / Dragon Talon"
    elseif not route or not route.valid then
        ui.phase.Text = "Dojo Trainer Belt / Chờ inventory"
    elseif route.complete then
        ui.phase.Text = "Phase 4 / Dojo Trainer Belt · DONE"
    else
        ui.phase.Text = ("Phase %d / Task %d / %s"):format(route.phase, route.task, route.nextBelt.color)
    end
    local whiteTask = steps.phaseOne.state == "done" and route and route.valid
        and route.highest == 0 and route.phase == 2 and route.task == 1
    local yellowTask = steps.phaseOne.state == "done" and route and route.valid
        and route.highest == 1 and route.phase == 2 and route.task == 2
    local orangeTask = steps.phaseOne.state == "done" and route and route.valid
        and route.highest == 2 and route.phase == 2 and route.task == 3
    local greenTask = steps.phaseOne.state == "done" and route and route.valid
        and route.highest == 3 and route.phase == 3 and route.task == 1
    local blueTask = steps.phaseOne.state == "done" and (
        (route and route.valid and route.highest == 4 and route.phase == 3 and route.task == 2)
        or (steps.blue and steps.blue.holdingTeam == true))
    local purpleTask = not blueTask and steps.phaseOne.state == "done" and route and route.valid
        and route.highest == 5 and route.phase == 3 and route.task == 3
    local redTask = steps.phaseOne.state == "done" and route and route.valid
        and route.highest == 6 and route.phase == 4 and route.task == 1
    if whiteTask then
        ui.detail.Text = steps.white and steps.white.runtimeDetail or "White: chờ checkpoint"
        ui.detail.TextColor3 = steps.white and steps.white.state == "blocked" and palette.gold or palette.muted
    elseif yellowTask then
        ui.detail.Text = steps.yellow and steps.yellow.runtimeDetail or "Yellow: chờ checkpoint"
        ui.detail.TextColor3 = steps.yellow and steps.yellow.state == "blocked" and palette.gold or palette.muted
    elseif orangeTask then
        ui.detail.Text = steps.orange and steps.orange.runtimeDetail or "Orange: chờ server trade local"
        ui.detail.TextColor3 = steps.orange and steps.orange.state == "blocked" and palette.gold or palette.muted
    elseif greenTask then
        ui.detail.Text = steps.green and steps.green.runtimeDetail or "Green: chờ checkpoint"
        ui.detail.TextColor3 = steps.green and steps.green.state == "blocked" and palette.gold or palette.muted
    elseif blueTask then
        ui.detail.Text = steps.blue and steps.blue.runtimeDetail or "Blue P3T2: chờ server local"
        ui.detail.TextColor3 = steps.blue and steps.blue.state == "blocked" and palette.gold or palette.muted
    elseif purpleTask then
        ui.detail.Text = steps.purple and steps.purple.runtimeDetail or "Purple: chờ checkpoint"
        ui.detail.TextColor3 = steps.purple and steps.purple.state == "blocked" and palette.gold or palette.muted
    elseif redTask then
        ui.detail.Text = steps.red and steps.red.runtimeDetail or "Red P4T1: chờ checkpoint"
        ui.detail.TextColor3 = steps.red and steps.red.state == "blocked" and palette.gold or palette.muted
    elseif route and route.valid then
        ui.detail.Text = ("Inventory: %s · %d/8 belt theo thứ tự"):format(route.highestName, route.highest)
        ui.detail.TextColor3 = palette.muted
    else
        ui.detail.Text = "Inventory: " .. utf8Prefix(route and route.detail or "Chờ khởi tạo", 110)
        ui.detail.TextColor3 = route and route.state == "blocked" and palette.gold or palette.muted
    end
    if hop.Requested or hop.Blocked then
        ui.verification.Text = "Hop [" .. (hop.RequestedBy or "Phase1") .. "]: " .. utf8Prefix(hop.Note or "Chờ cập nhật", 145)
    elseif whiteTask then
        ui.verification.Text = "White P2T1: RequestQuest đọc Progress/Goal White; đủ Goal mới ClaimQuest.\nChỉ inventory có White Belt mới qua phase."
    elseif yellowTask then
        ui.verification.Text = "Yellow: khóa 1 mob live; Talon/Buso chuẩn bị khi rời tàu.\nD6 dừng tàu; đánh xong quay lại ghế. Inventory Yellow mới DONE."
    elseif orangeTask then
        ui.verification.Text = "Orange: ghép team 10s, TTL heartbeat 4 phút; không ép Phase/Task.\nTrade → tween Dojo → Claim trực tiếp → inventory Orange mới DONE."
    elseif greenTask then
        ui.verification.Text = "Green P3T1: Danger 6 cộng dồn 06:00; chết/mất tàu giữ giờ, mua tàu mới.\nĐủ 06:00 reset hồi sinh → Dojo RequestQuest → đủ Goal mới Claim · Green thật mới DONE."
    elseif blueTask then
        ui.verification.Text = "Blue P3T2: ghép 2 nick (Leader hop / Member hội tụ Dojo) · Random → Drop → Nhặt ≤130 → Claim.\nChết đợi hồi sinh đi tiếp · đủ 2 Blue Sever mới đóng team."
    elseif purpleTask then
        ui.verification.Text = "Purple P3T3: chỉ UI Elite mở di chuyển; tổng Elite server mới tính mốc.\nCombat đã ghép; chờ HP/Progress thật xác nhận."
    elseif redTask then
        ui.verification.Text = "Red P4T1: Dojo RequestQuest đúng Red; đủ Goal Claim tối đa 3 lần rồi đứng im.\nHạ 1 Terror reset về Dojo (tắt reset 3 đảo); inventory Red thật mới DONE."
    elseif hopWatch.done then
        ui.verification.Text = "Hop: Phase 1 đã xong; riêng Purple P3T3 được yêu cầu khi UI không xác nhận Elite sau lệnh nhận."
    elseif hopWatch.lastCount then
        local remaining = math.max(0, math.ceil((hopWatch.nextCheckAt or 0) - tick()))
        ui.verification.Text = ("Hop Phase 1 · lần kiểm tra gần nhất: %d người\nKiểm tra lại sau %ds (ngưỡng ≥9)."):format(hopWatch.lastCount, remaining)
    else
        ui.verification.Text = "Hop: Phase 1 theo số người; Purple P3T3 theo kết quả nhận quest. Chưa có yêu cầu."
    end
    local transit = SubmergedExit:GetStatus() -- Cache-only; không gọi tween hoặc transport từ UI.
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not hop.Requested and not hop.Blocked and root and inSubmergedRegion(root.Position)
        and transit.state ~= "IDLE" and transit.state ~= "OUTSIDE_CONFIRMED" then
        ui.verification.Text = "Submerged [" .. transit.state .. "]: " .. utf8Prefix(transit.detail, 140)
    end
    ui.verification.TextColor3 = hop.Blocked and palette.red or (hop.Requested and palette.gold
        or (whiteTask and steps.white and steps.white.state == "blocked" and palette.gold
            or (yellowTask and steps.yellow and steps.yellow.state == "blocked" and palette.gold
                or (orangeTask and steps.orange and steps.orange.state == "blocked" and palette.gold
                    or (greenTask and steps.green and steps.green.state == "blocked" and palette.gold
                    or (blueTask and steps.blue and steps.blue.state == "blocked" and palette.gold
                    or (redTask and steps.red and steps.red.state == "blocked" and palette.gold or palette.muted)))))))
end

-- [07] DRAGON TALON — KIỂM CHỨNG TOOL/MASTERY, FARM BẰNG FAST ATTACK -----
local Talon = {}
function Talon.find()
    local character = player.Character
    local backpack = player:FindFirstChildOfClass("Backpack")
    local equipped = character and character:FindFirstChild("Dragon Talon")
    local stored = backpack and backpack:FindFirstChild("Dragon Talon")
    if equipped and equipped:IsA("Tool") then return equipped end
    if stored and stored:IsA("Tool") then return stored end
    return nil
end

function Talon.mastery(tool)
    if not tool then return nil end
    local level = tool:FindFirstChild("Level")
    if level and (level:IsA("IntValue") or level:IsA("NumberValue") or level:IsA("StringValue")) then
        return tonumber(level.Value)
    end
    return nil -- Chưa replicate Level không có nghĩa là mastery = 0.
end

function Talon.equip()
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not character or not character.Parent or not humanoid or humanoid.Health <= 0 or not root then
        return false, nil
    end
    local equipped = character:FindFirstChild("Dragon Talon")
    if equipped and equipped:IsA("Tool") then return true, equipped end
    local backpack = player:FindFirstChildOfClass("Backpack")
    local stored = backpack and backpack:FindFirstChild("Dragon Talon")
    if not stored or not stored:IsA("Tool") then return false, nil end
    pcall(function() humanoid:EquipTool(stored) end)
    local held = character:FindFirstChild("Dragon Talon")
    if held and held:IsA("Tool") then return true, held end
    return false, stored
end

local function characterReady()
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not character or not character.Parent or not humanoid or humanoid.Health <= 0
        or not root or not root.Parent then return nil end
    return character
end

-- Chỉ áp dụng nhánh response 1/3 đã thấy trong script mẫu.
-- Không mua Bones nhiều lần hoặc đoán ý nghĩa các mã trả về khác.
local function purchaseTalon(valid)
    if not valid() then return false, "Phiên mua đã thay đổi." end
    local ok, code = invokeCommF("BuyDragonTalon", true)
    if not ok then return false, "Không kiểm tra được Dragon Talon: " .. tostring(code) end
    if code == 3 then
        if not valid() then return false, "Phiên mua đã thay đổi." end
        local bonesOk, bonesResult = invokeCommF("Bones", "Buy", 1, 1)
        if not bonesOk then return false, "Không mua được Bones: " .. tostring(bonesResult) end
        task.wait(0.3)
        if not valid() then return false, "Phiên mua đã thay đổi." end
        ok, code = invokeCommF("BuyDragonTalon", true)
        if not ok then return false, "Không kiểm tra lại được Dragon Talon: " .. tostring(code) end
    end
    if code ~= 1 then
        return false, "Mã BuyDragonTalon chưa xác định (" .. tostring(code) .. "); chưa mua tiếp."
    end
    if not valid() then return false, "Phiên mua đã thay đổi." end
    local bought, response = invokeCommF("BuyDragonTalon")
    if not bought then return false, "Lệnh mua Dragon Talon lỗi: " .. tostring(response) end
    return true
end

-- [08] HOP SERVICE CHUNG — BANANA RANDOM LEAST (NGUỒN ĐÃ CHỈ ĐỊNH) ---------
-- Lõi: ServerHop_BananaRandomLeast.lua; page 1..100, 50 workers, chờ trả thật,
-- gom nhóm Count thấp nhất rồi math.random; một lần gọi ServerBrowser teleport.
-- Không còn scanner 300 trang/cursor/batch timeout/region/cooldown/reconnect cũ.
-- Chỉ giữ adapter phase/team và ledger request đang chạy; không tự bật hop.
local HopService
local PHASE_ONE_HOP_CONFIG = table.freeze({ CheckSeconds = 60, CrowdedAt = 9 })
do
    local maxPage, workerCount = 100, 50
    local cfg = table.freeze({ MaxPages = maxPage, ScanConcurrency = workerCount })
    local allowedPhases = table.freeze({ Phase1 = true, PurpleP3T3 = true })
    local TeleportService = game:GetService("TeleportService") -- Chỉ đọc sự kiện lỗi; không dùng làm transport.
    local PlaceId, JobId = game.PlaceId, game.JobId
    local currentJobId = tostring(JobId)
    local requested, workerRunning, destroyed = false, false, false
    local scanBusy, actualWorkers, teleportPending = false, 0, false
    local isTeleporting, pendingRPCs, phaseRecord = false, 0, nil
    local requestedBy, requestedReason, blockedReason
    local lastScanPage = 0
    local note, eventConnections = "Chưa có phase yêu cầu hop.", {}
    local tradeScanBusy, tradeDispatchBusy, tradeWorkers, tradeRPCPending = false, false, 0, 0
    local tradeStage, tradePagesAttempted, tradePagesValid = "IDLE", 0, 0
    local tradeBusy

    local function available()
        return not destroyed and alive and currentHostDrain() and not blockedReason
            and game.PlaceId == PlaceId and game.JobId == JobId
    end
    local function permissionError(value)
        if type(value) == "table" then
            for _, key in ipairs({ "Error", "Message", "Code", "Status" }) do
                if type(value[key]) == "string" and permissionError(value[key]) then return true end
            end
            return false
        end
        local text = tostring(value or ""):lower()
        for _, term in ipairs({ "permission", "identity", "security", "access denied",
            "not authorized", "unauthorized", "not permitted", "forbidden", "capability" }) do
            if text:find(term, 1, true) then return true end
        end
        return false
    end
    local function observeError(value)
        if permissionError(value) then
            blockedReason = blockedReason or "Quyền transport bị từ chối; không đổi API/identity hoặc gửi lại."
            note = blockedReason
            warn("[BananaLeastHop] " .. blockedReason)
        end
    end

    -- Hàm source collectPage/scanWorker nằm trong lượt quét để không giữ pool giữa các lần gọi.
    -- permit/excluded là adapter team đã có, không phải game remote/module mới.
    local function scanBananaLeast(permit, excluded, onError)
        local serverBrowser = ReplicatedStorage:FindFirstChild("__ServerBrowser")
        if not serverBrowser or not serverBrowser:IsA("RemoteFunction") then
            note = "Không tìm thấy ReplicatedStorage.__ServerBrowser"
            warn("[BananaLeastHop] " .. note)
            return nil, "HOP_SERVER_BROWSER_UNAVAILABLE"
        end
        local lowestCount, candidates, seen = math.huge, {}, {}
        local nextPage, workersDone, returnedPages, failedPages, issuedPages = 0, 0, 0, 0, 0
        local firstError
        local tradeScan = permit ~= nil
        local function canScan()
            if not available() or HostDrain.blockedReason then return false end
            return permit == nil or permit() == true
        end
        local function scanError(value)
            observeError(value)
            if onError then onError(value) end
        end
        local function collectPage(pageData)
            if type(pageData) ~= "table" then return end
            for jobId, info in next, pageData, nil do
                local jobIdText = tostring(jobId)
                if jobIdText ~= currentJobId and type(info) == "table" and not seen[jobIdText]
                    and not (excluded and excluded[jobIdText]) then
                    local count = tonumber(info.Count)
                    if count and count >= 0 and count % 1 == 0 then
                        seen[jobIdText] = true
                        -- Capacity/Region là metadata adapter đã có cho /host; không thay thuật toán chọn Count.
                        local entry = { JobId = jobIdText, Count = count,
                            Capacity = tonumber(info.MaxPlayers or info.Capacity or Players.MaxPlayers),
                            Region = tostring(info.Region or info.Regoin or "Unknown") }
                        if count < lowestCount then
                            lowestCount = count
                            candidates = { entry }
                        elseif count == lowestCount then
                            candidates[#candidates + 1] = entry
                        end
                    end
                end
            end
        end
        local function scanWorker()
            while canScan() do
                if not available() then return end
                nextPage = nextPage + 1
                local page = nextPage
                if page > maxPage then return end
                issuedPages = issuedPages + 1
                lastScanPage = page
                pendingRPCs = pendingRPCs + 1
                if tradeScan then
                    tradePagesAttempted = tradePagesAttempted + 1
                    tradeRPCPending = tradeRPCPending + 1
                end
                local ok, pageData = pcall(function() return serverBrowser:InvokeServer(page) end)
                pendingRPCs = pendingRPCs - 1 -- Chỉ RPC trả thật mới giảm.
                if tradeScan then tradeRPCPending = tradeRPCPending - 1 end
                scanError(pageData)
                if ok and type(pageData) == "table" then
                    returnedPages = returnedPages + 1
                    if tradeScan then tradePagesValid = tradePagesValid + 1 end
                    if canScan() then collectPage(pageData) end
                else
                    failedPages = failedPages + 1
                    firstError = firstError or tostring(type(pageData) == "table" and pageData.Error or pageData)
                end
            end
        end
        note = ("BananaLeastHop: quét page 1..%d bằng %d workers; chờ RPC trả thật."):format(maxPage, workerCount)
        local totalWorkers = math.min(workerCount, maxPage)
        for _ = 1, totalWorkers do
            actualWorkers = actualWorkers + 1
            if tradeScan then tradeWorkers = tradeWorkers + 1 end
            task.spawn(function()
                local ok, problem = pcall(scanWorker)
                if not ok then firstError = firstError or tostring(problem); scanError(problem) end
                workersDone = workersDone + 1
                actualWorkers = actualWorkers - 1
                if tradeScan then tradeWorkers = tradeWorkers - 1 end
            end)
        end
        while workersDone < totalWorkers do task.wait() end
        print(("[BananaLeastHop] workers=%d | pages=%d/%d | failed=%d | candidates=%d | least=%s")
            :format(totalWorkers, returnedPages, maxPage, failedPages, #candidates,
                lowestCount == math.huge and "none" or tostring(lowestCount)))
        if firstError then print("[BananaLeastHop] first fetch error: " .. firstError) end
        if not canScan() then return nil, blockedReason or "HOP_CANCELLED" end
        if #candidates == 0 then
            note = "BananaLeastHop: không có server hợp lệ để chọn."
            return nil, "HOP_NO_VALID_CANDIDATES"
        end
        local selected = candidates[math.random(1, #candidates)]
        note = ("BananaLeastHop: random trong %d server thấp nhất (%d người)."):format(#candidates, selected.Count)
        print(("[BananaLeastHop] Chọn ngẫu nhiên | Players=%d | JobId=%s"):format(selected.Count, selected.JobId))
        return selected, ("BANANA_LEAST_%d_OF_%d_PAGES"):format(returnedPages, issuedPages)
    end

    -- Transport duy nhất của source mới. Adapter chỉ kiểm quyền/owner trước khi gửi một lần.
    local function dispatchHop(jobId, permit, onDispatch)
        local serverBrowser = ReplicatedStorage:FindFirstChild("__ServerBrowser")
        if not available() then return false, blockedReason or "HOST_CLOSED" end
        if not serverBrowser or not serverBrowser:IsA("RemoteFunction") then return false, "HOP_SERVER_BROWSER_UNAVAILABLE" end
        if permit then
            local allowed, reason = permit()
            if allowed ~= true then return false, reason or "TRADE_PERMIT_CANCELLED" end
        end
        if not available() or HostDrain.blockedReason then return false, blockedReason or HostDrain.blockedReason or "HOST_CLOSED" end
        if onDispatch then onDispatch() end
        pendingRPCs = pendingRPCs + 1
        local ok, reply = pcall(function() return serverBrowser:InvokeServer("teleport", jobId) end)
        pendingRPCs = pendingRPCs - 1
        if not ok then error(reply, 0) end
        if reply == false or (type(reply) == "table" and reply.Error ~= nil) then return false, reply end
        return true, reply
    end

    -- P2T3 lease/role/epoch/command permission is supplied by the Orange host closure.
    -- No transport fallback, identity override, executor API or automatic trade Request.
    local TradeGate = HostDrain.orangeHop
    local tradeLedgerError
    local function tradeInteger(value, minimum)
        return type(value) == "number" and value == value and value < 9007199254740991
            and value >= minimum and value % 1 == 0
    end
    local function tradeId(value)
        return type(value) == "string" and #value > 0 and #value <= 160 and not value:find("[%c%s]")
    end
    if TradeGate == nil then
        TradeGate = { version = 1, commands = {}, nativeJob = nil, active = nil, permission = nil }
        HostDrain.orangeHop = TradeGate
    elseif type(TradeGate) ~= "table" or TradeGate.version ~= 1 or type(TradeGate.commands) ~= "table"
        or (TradeGate.permission ~= nil and type(TradeGate.permission) ~= "string") then
        tradeLedgerError = "E_TRADE_HOP_LEDGER_UNCERTIFIED"
    else
        local count = 0
        for commandId, record in pairs(TradeGate.commands) do
            count = count + 1
            if not tradeId(commandId) or type(record) ~= "table" or record.commandId ~= commandId
                or not tradeId(record.jobId) or record.issued ~= true or type(record.done) ~= "boolean"
                or type(record.settled) ~= "boolean" or type(record.issuedAt) ~= "number"
                or record.issuedAt ~= record.issuedAt or type(record.expiresAt) ~= "number"
                or record.expiresAt ~= record.expiresAt then
                tradeLedgerError = "E_TRADE_HOP_LEDGER_UNCERTIFIED"
                break
            end
        end
        if count > 128 then tradeLedgerError = "E_TRADE_HOP_LEDGER_UNCERTIFIED" end
        for _, key in ipairs({ "nativeJob", "active" }) do
            local record = TradeGate[key]
            if record ~= nil and (type(record) ~= "table" or not tradeId(record.commandId)
                or TradeGate.commands[record.commandId] ~= record) then
                tradeLedgerError = "E_TRADE_HOP_LEDGER_UNCERTIFIED"
            end
        end
    end
    if tradeLedgerError then
        -- Retain malformed shared state; never replace an unknown in-flight effect.
        HostDrain.blockedReason = HostDrain.blockedReason or tradeLedgerError
        TradeGate = { commands = {}, nativeJob = nil, active = nil }
        blockedReason, tradeStage = tradeLedgerError, "BLOCKED"
    elseif TradeGate.permission then
        tradeStage = "BLOCKED" -- Giữ dấu từ chối quyền đã có; không xóa hoặc gửi lại qua đường khác.
    elseif TradeGate.nativeJob and not TradeGate.nativeJob.done then
        tradeStage = "NATIVE_PENDING"
    elseif TradeGate.active then
        tradeStage = "WAIT_ARRIVAL_UNCERTAIN"
    end
    local function tradeNativePending()
        return type(TradeGate.nativeJob) == "table" and TradeGate.nativeJob.done ~= true
    end
    tradeBusy = function()
        return tradeLedgerError ~= nil or tradeScanBusy or tradeDispatchBusy or tradeWorkers > 0
            or tradeRPCPending > 0 or tradeNativePending() or TradeGate.active ~= nil
    end
    local function tradePermission(value)
        if type(value) == "table" then
            for _, key in ipairs({ "Error", "Message", "Code", "Status" }) do
                if type(value[key]) == "string" and tradePermission(value[key]) then return true end
            end
            return false
        end
        local text = tostring(value or ""):lower()
        return permissionError(value) or text:find("unauthorized", 1, true) ~= nil
            or text:find("not permitted", 1, true) ~= nil
    end
    local function observeTradeError(value)
        if not tradePermission(value) then return false end
        TradeGate.permission = TradeGate.permission or "E_TRADE_HOP_PERMISSION: transport denied; no fallback or replay"
        tradeStage = "BLOCKED" -- Keep permission local to the optional trade transport.
        return true
    end
    local function tradePermit(permit, actor)
        if not available() or TradeGate.permission or HostDrain.blockedReason or tradeLedgerError then
            return false, TradeGate.permission or HostDrain.blockedReason or blockedReason or "HOST_CLOSED"
        end
        if type(permit) ~= "function" then return false, "TRADE_PERMIT_REQUIRED" end
        if SeaDetector.read().number ~= 3 or currentTeamName() ~= CONFIG.team
            or not sameStartupActor(actor, readStartupActor()) then return false, "TRADE_ACTOR_CHANGED" end
        local pending, why = retainedHostPending()
        if pending then return false, why end
        local ok, allowed, reason = pcall(permit)
        if not ok then
            observeTradeError(allowed)
            return false, TradeGate.permission or blockedReason or "TRADE_PERMIT_ERROR"
        end
        if allowed ~= true then
            observeTradeError(reason)
            return false, TradeGate.permission or blockedReason or tostring(reason or "TRADE_PERMIT_CANCELLED")
        end
        -- The permit may have yielded: owner, natural actor triple, team and Sea are re-read.
        if not available() or TradeGate.permission or HostDrain.blockedReason or SeaDetector.read().number ~= 3
            or currentTeamName() ~= CONFIG.team or not sameStartupActor(actor, readStartupActor()) then
            return false, TradeGate.permission or HostDrain.blockedReason or "TRADE_ACTOR_CHANGED"
        end
        pending, why = retainedHostPending()
        if pending then return false, why end
        return true
    end
    local function pruneTradeCommands()
        local count, now = 0, tick()
        for commandId, record in pairs(TradeGate.commands) do
            -- An uncertain command is never forgotten merely because a timer elapsed.
            if record.done and record.settled and now >= record.expiresAt then
                TradeGate.commands[commandId] = nil
            else
                count = count + 1
            end
        end
        return count
    end
    local function scanTradeHosts(permit, excluded, actor)
        local function admittedScan() return tradePermit(permit, actor) end
        local allowed, reason = admittedScan()
        if not allowed then return nil, reason end
        tradePagesAttempted, tradePagesValid = 0, 0
        local selected, why = scanBananaLeast(admittedScan, excluded, observeTradeError)
        allowed, reason = admittedScan()
        if not allowed then return nil, reason end
        if not selected then return nil, why end
        if not tradeId(selected.JobId) or not tradeInteger(selected.Count, 0) or not tradeInteger(selected.Capacity, 2) then
            return nil, "TRADE_HOST_SCHEMA_INVALID"
        end
        return table.freeze({ jobId = selected.JobId, players = selected.Count,
            capacity = selected.Capacity, region = selected.Region }), why
    end

    -- Event đã có: nhả trạng thái khi Roblox xác nhận lỗi thật, không tạo retry/cooldown.
    eventConnections[#eventConnections + 1] = TeleportService.TeleportInitFailed:Connect(function(who, result, msg, place, options)
        if who ~= player or tonumber(place) ~= PlaceId then return end
        local record = phaseRecord
        if not record or not record.issued or record.settled then return end
        local ok, exactJob = pcall(function() return options.ServerInstanceId end)
        if ok and type(exactJob) == "string" and exactJob ~= record.jobId then return end
        record.failed, record.settled = true, true
        requested, isTeleporting = false, false
        note = "BananaLeastHop: teleport lỗi thật " .. tostring(result)
        observeError(msg)
        -- teleportPending giữ nguyên nếu InvokeServer vẫn chưa trả.
    end)
    eventConnections[#eventConnections + 1] = TeleportService.TeleportInitFailed:Connect(function(who, result, msg, place, options)
        if who ~= player or tonumber(place) ~= PlaceId then return end
        local record = TradeGate.active
        if not record or record.issued ~= true or record.settled
            or TradeGate.commands[record.commandId] ~= record then return end
        -- Chỉ nhả lệnh khi lỗi thật khớp đúng target đang giữ sole owner trong HopService.
        local ok, exactJob = pcall(function() return options.ServerInstanceId end)
        if not ok or not tradeId(exactJob) or exactJob ~= record.jobId then return end
        record.failed, record.settled, record.failure = true, true, tostring(result)
        record.expiresAt, record.stage = tick() + 240, "INIT_FAILED"
        if TradeGate.active == record then
            TradeGate.active = nil
            tradeStage = "INIT_FAILED"
            note = "Trade teleport init failed for exact bound destination/command."
        end
        observeTradeError(msg)
        -- record.done/nativeJob are deliberately untouched until the native call actually returns.
    end)

    local api = { Config = cfg }
    function api:FindTradeHost(permit, excludedJobIds)
        if not available() or TradeGate.permission or HostDrain.blockedReason then
            return nil, TradeGate.permission or HostDrain.blockedReason or blockedReason or "HOST_CLOSED"
        end
        if requested or workerRunning or scanBusy or actualWorkers > 0 or isTeleporting or teleportPending
            or tradeScanBusy or tradeDispatchBusy or tradeNativePending() then return nil, "BUSY" end
        if excludedJobIds ~= nil and type(excludedJobIds) ~= "table" then return nil, "TRADE_EXCLUSIONS_INVALID" end
        local actor = readStartupActor()
        local excluded = { [tostring(JobId)] = true }
        for key, value in pairs(excludedJobIds or {}) do
            if type(value) == "string" then excluded[value] = true
            elseif value == true and type(key) == "string" then excluded[key] = true end
        end
        -- Caller admits leader-only scanning; a member's permit must always reject this API.
        tradeScanBusy, tradeStage = true, "SCANNING"
        local ok, best, why = pcall(scanTradeHosts, permit, excluded, actor)
        tradeScanBusy = false -- Real workers/RPC counters, including timed-out ones, remain intact.
        if not ok then
            observeTradeError(best)
            tradeStage = (TradeGate.permission or blockedReason) and "BLOCKED" or "SCAN_ERROR"
            return nil, TradeGate.permission or blockedReason or "TRADE_SCAN_ERROR"
        end
        tradeStage = best and "HOST_FOUND" or ((TradeGate.permission or blockedReason) and "BLOCKED" or "SCAN_STOPPED")
        return best, why
    end
    function api:TravelTradeHost(jobId, permit, commandId)
        if not tradeId(jobId) or jobId == tostring(JobId) then return false, "TRADE_TARGET_INVALID_OR_CURRENT" end
        if not tradeId(commandId) then return false, "TRADE_COMMAND_INVALID" end
        if not available() or TradeGate.permission or HostDrain.blockedReason then
            return false, TradeGate.permission or HostDrain.blockedReason or blockedReason or "HOST_CLOSED"
        end
        local previous = TradeGate.commands[commandId]
        if previous then
            if previous.jobId ~= jobId then return false, "TRADE_COMMAND_TARGET_CHANGED" end
            if previous.done and previous.failed then return false, "TRADE_INIT_FAILED_NO_REPLAY" end
            return false, previous.done and "TRADE_COMMAND_ALREADY_ISSUED_RECONCILE" or "TRADE_NATIVE_PENDING"
        end
        if requested or workerRunning or scanBusy or actualWorkers > 0 or isTeleporting or teleportPending
            or tradeScanBusy or tradeDispatchBusy or tradeNativePending() then return false, "BUSY" end
        local actor = readStartupActor()
        tradeDispatchBusy = true
        local safe, accepted, reason = pcall(function()
            local allowed, why = tradePermit(permit, actor)
            if not allowed then return false, why end
            if pruneTradeCommands() >= 128 then return false, "TRADE_HOP_TOMBSTONE_LIMIT_RECONCILE" end
            if TradeGate.commands[commandId] then return false, "TRADE_COMMAND_ALREADY_ISSUED_RECONCILE" end
            -- A new command needs a fresh-reconciliation permit; never reuse an unresolved destination.
            for _, old in pairs(TradeGate.commands) do
                if old.issued and not old.settled and old.jobId == jobId then
                    return false, "TRADE_UNCERTAIN_DESTINATION_RECONCILE"
                end
            end
            -- No yield after these final checks and before the single sanctioned native dispatch.
            if not available() or TradeGate.permission or HostDrain.blockedReason
                or tradeNativePending() or actualWorkers > 0 or game.JobId ~= JobId
                or game.PlaceId ~= PlaceId or jobId == tostring(game.JobId) or SeaDetector.read().number ~= 3
                or currentTeamName() ~= CONFIG.team or not sameStartupActor(actor, readStartupActor()) then
                return false, TradeGate.permission or HostDrain.blockedReason or "TRADE_FINAL_DISPATCH_FENCE"
            end
            local record = { commandId = commandId, jobId = jobId, issued = false, issuedAt = tick(),
                expiresAt = tick() + 240, done = false, settled = false, stage = "NATIVE_PENDING" }
            local ok, sent, problem = pcall(dispatchHop, jobId,
                function() return tradePermit(permit, actor) end,
                function()
                    record.issued = true
                    TradeGate.commands[commandId], TradeGate.nativeJob, TradeGate.active = record, record, record
                    tradeStage, note = "NATIVE_PENDING", "BananaLeastHop: gửi đúng một teleport tới JobId team được giao."
                end)
            if record.issued then record.done = true end -- Chỉ return thật mới nhả native pending.
            if TradeGate.nativeJob == record then TradeGate.nativeJob = nil end
            if not ok then
                observeTradeError(sent)
                if not record.issued then return false, TradeGate.permission or blockedReason or "TRADE_DISPATCH_NOT_SENT" end
                if record.failed then return false, TradeGate.permission or blockedReason or "TRADE_INIT_FAILED_NO_REPLAY" end
                record.stage = "UNCERTAIN_ERROR"
                tradeStage = (TradeGate.permission or blockedReason) and "BLOCKED" or "WAIT_ARRIVAL_UNCERTAIN"
                return false, TradeGate.permission or blockedReason or "TRADE_NATIVE_ERROR_NO_REPLAY"
            end
            if sent ~= true then
                observeTradeError(problem)
                if not record.issued then return false, TradeGate.permission or problem end
                -- Server đã trả từ chối rõ, khác với RPC throw/pending chưa biết kết quả.
                record.failed, record.settled, record.stage = true, true, "INIT_FAILED"
                if TradeGate.active == record then TradeGate.active = nil end
                tradeStage = TradeGate.permission and "BLOCKED" or "INIT_FAILED"
                return false, TradeGate.permission or "TRADE_INIT_FAILED_NO_REPLAY"
            end
            if observeTradeError(problem) then return false, TradeGate.permission end
            if record.failed then return false, "TRADE_INIT_FAILED_NO_REPLAY" end
            record.stage, tradeStage = "WAIT_ARRIVAL_UNCERTAIN", "WAIT_ARRIVAL_UNCERTAIN"
            return true, "TRADE_SENT_UNCONFIRMED"
        end)
        tradeDispatchBusy = false
        if not safe then
            observeTradeError(accepted)
            return false, TradeGate.permission or blockedReason or "TRADE_DISPATCH_ERROR_NO_REPLAY"
        end
        return accepted, reason
    end
    function api:Request(phase, reason)
        if type(phase) ~= "string" or allowedPhases[phase] ~= true then return false, "PHASE_NOT_ALLOWED" end
        if not available() or TradeGate.permission then return false, blockedReason or TradeGate.permission or "HOST_CLOSED" end
        if requested or workerRunning or scanBusy or actualWorkers > 0 or pendingRPCs > 0 or tradeBusy() then return false, "BUSY" end
        local pending, why = retainedHostPending()
        if pending then return false, why end
        requestedBy, requestedReason = phase, tostring(reason or "")
        requested, workerRunning, scanBusy = true, true, true
        local scanned, selected, scanReason = pcall(scanBananaLeast, nil, nil, observeError)
        scanBusy = false
        if not scanned or not selected or not available() then
            if not scanned then observeError(selected) end
            requested, workerRunning = false, false
            return false, blockedReason or (scanned and scanReason or tostring(selected)) or "HOP_NO_VALID_CANDIDATES"
        end
        local record = { jobId = selected.JobId, issued = false, done = false, settled = false, failed = false }
        phaseRecord = record
        teleportPending = true
        local ok, sent, problem = pcall(dispatchHop, selected.JobId, nil, function()
            record.issued = true
            isTeleporting = true
            note = "BananaLeastHop: gửi đúng một teleport tới " .. selected.JobId
        end)
        teleportPending, workerRunning = false, false
        if record.issued then record.done = true end
        if not ok then
            observeError(sent)
            if not record.issued then requested, isTeleporting = false, false end
            note = blockedReason or ("BananaLeastHop: RPC lỗi; không tự gửi lại: " .. tostring(sent))
            return false, blockedReason or "HOP_NATIVE_ERROR_NO_REPLAY"
        end
        if sent ~= true then
            observeError(problem)
            record.failed, record.settled = true, true
            requested, isTeleporting = false, false
            note = blockedReason or "BananaLeastHop: ServerBrowser từ chối teleport."
            return false, blockedReason or "HOP_REQUEST_REJECTED"
        end
        observeError(problem)
        if record.failed then return false, blockedReason or "HOP_INIT_FAILED" end
        note = blockedReason or "BananaLeastHop: đã gửi một request; chưa xác nhận vào server đích."
        return true, "ACCEPTED"
    end
    function api:HasPending()
        return workerRunning or scanBusy or actualWorkers > 0 or pendingRPCs > 0 or teleportPending
            or tradeScanBusy or tradeDispatchBusy or tradeRPCPending > 0 or tradeNativePending()
            or (not destroyed and isTeleporting)
    end
    function api:GetStatus()
        return table.freeze({ Requested = requested, RequestedBy = requestedBy, Reason = requestedReason,
            Busy = self:HasPending(), Scanning = scanBusy or tradeScanBusy, Teleporting = isTeleporting, Note = note,
            NextPage = lastScanPage, PendingWorkers = actualWorkers, Blocked = blockedReason,
            TradeBlocked = TradeGate.permission,
            TradeStage = (TradeGate.permission or blockedReason) and "BLOCKED" or (tradeNativePending() and "NATIVE_PENDING"
                or (TradeGate.active and TradeGate.active.stage or tradeStage)),
            ReconciliationRequired = TradeGate.active ~= nil and not tradeNativePending(),
            TradeCommandId = TradeGate.active and TradeGate.active.commandId or nil,
            TradeJobId = TradeGate.active and TradeGate.active.jobId or nil,
            TradePendingWorkers = tradeWorkers, TradePendingRPCs = tradeRPCPending,
            TradePendingNative = type(TradeGate.nativeJob) == "table" and TradeGate.nativeJob.done ~= true,
            TradePagesAttempted = tradePagesAttempted, TradePagesValid = tradePagesValid })
    end
    function api:Destroy()
        if destroyed then return end
        destroyed = true -- Chỉ lifecycle Host được đóng; chuyển phase không gọi hàm này.
        for _, connection in ipairs(eventConnections) do connection:Disconnect() end
        eventConnections = {}
        -- Không xóa bộ đếm worker/RPC thật; HostDrain vẫn giữ reader tới lúc chúng kết thúc.
    end
    HopService = table.freeze(api)
end

-- [09] BONES — GOM QUÁI, ĐỨNG TRÊN ĐẦU QUÁI, CHỈ FAST ATTACK, KHÔNG QUEST/SKILL ---
local Bones = {}
local boneNames = {
    ["Reborn Skeleton"] = true, ["Living Zombie"] = true,
    ["Demonic Soul"] = true, ["Posessed Mummy"] = true, -- đúng spelling trong 1.txt/5.txt
}
local lastBusoAt = nil -- busoBusy được forward-declare cạnh remoteInFlight.
local lastAttackAt, lastBonesBuyAt, nextBonesBuyTryAt, bonesBuyBusy = nil, nil, 0, false
local attackCore = { sendHits = nil, combatFlags = nil, lastLoadAt = -math.huge, lastSimAt = -math.huge, lockedTargets = {} }

local function ensureSimulationRadius()
    if CONFIG.simulationRadius == false then return false end
    local now = tick()
    if now - attackCore.lastSimAt < 0.2 then return attackCore.lastSimOk == true end
    attackCore.lastSimAt = now
    local radius = type(CONFIG.simulationRadius) == "number" and CONFIG.simulationRadius or math.huge
    local claimed = false
    if type(setscriptable) == "function" then
        pcall(setscriptable, player, "SimulationRadius", true)
    end
    if type(sethiddenproperty) == "function" then
        local ok = pcall(sethiddenproperty, player, "SimulationRadius", radius)
        if ok then claimed = true end
    end
    if not claimed and type(setsimulationradius) == "function" then
        local ok = pcall(setsimulationradius, radius, radius)
        if ok then claimed = true end
    end
    attackCore.lastSimOk = claimed
    return claimed
end

local function combatNet()
    local modules = ReplicatedStorage:FindFirstChild("Modules")
    return modules and modules:FindFirstChild("Net")
end

local function loadCombatCore()
    local now = tick()
    if now - attackCore.lastLoadAt < 1 then return end
    attackCore.lastLoadAt = now
    if not attackCore.combatFlags then
        local modules = ReplicatedStorage:FindFirstChild("Modules")
        local flagsModule = modules and modules:FindFirstChild("Flags")
        if flagsModule and flagsModule:IsA("ModuleScript") then
            local ok, flags = pcall(require, flagsModule)
            if ok and type(flags) == "table" then attackCore.combatFlags = flags end
        end
    end
    if type(attackCore.sendHits) ~= "function" then
        if type(getrenv) == "function" then
            local ok, env = pcall(getrenv)
            local global = ok and type(env) == "table" and env._G
            if type(global) == "table" and type(global.SendHitsToServer) == "function" then
                attackCore.sendHits = global.SendHitsToServer
            end
        end
        if type(attackCore.sendHits) ~= "function" and type(getsenv) == "function" then
            local scripts = player:FindFirstChild("PlayerScripts")
            if scripts then
                for _, obj in ipairs(scripts:GetDescendants()) do
                    if obj:IsA("LocalScript") then
                        local ok, env = pcall(getsenv, obj)
                        local global = ok and type(env) == "table" and env._G
                        if type(global) == "table" and type(global.SendHitsToServer) == "function" then
                            attackCore.sendHits = global.SendHitsToServer
                            break
                        end
                    end
                end
            end
        end
    end
end

function Bones.prepareFastAttack()
    if not BeltHost.phase1Allowed() then return false end
    ensureSimulationRadius()
    loadCombatCore() -- Nạp Flags/SendHitsToServer nếu RE/RegisterHit không sẵn dùng.
    local net = combatNet()
    local hit = net and net:FindFirstChild("RE/RegisterHit")
    return type(attackCore.sendHits) == "function" or (hit and hit:IsA("RemoteEvent")) or false
end

local function ownsMob(mobRoot, simClaimed)
    if not mobRoot then return false end
    if type(isnetworkowner) == "function" then
        local ok, owned = pcall(isnetworkowner, mobRoot)
        return ok and owned == true
    end
    return simClaimed == true
end

local function isAliveBoneMob(mob)
    if not mob or not mob.Parent or not boneNames[mob.Name] then return nil end
    local root = mob:FindFirstChild("HumanoidRootPart")
    local humanoid = mob:FindFirstChildOfClass("Humanoid")
    if not root or not humanoid or humanoid.Health <= 0 then return nil end
    return root
end

function Bones.findMobs()
    local enemies = workspace:FindFirstChild("Enemies")
    if not enemies then return {}, 0, 0 end
    local mobs, types = {}, {}
    local anchorPos = CONFIG.bonesAnchor.Position
    local radius = CONFIG.bonesRadius or 1200
    for _, mob in ipairs(enemies:GetChildren()) do
        local root = isAliveBoneMob(mob)
        if root and (root.Position - anchorPos).Magnitude <= radius then
            mobs[#mobs + 1] = mob
            types[mob.Name] = true
        end
    end
    local unique = 0
    for _ in pairs(types) do unique = unique + 1 end
    return mobs, #mobs, unique -- Chỉ quái đang được stream tới client, không đoán server có bao nhiêu.
end

function Bones.observe()
    local _, count, unique = Bones.findMobs()
    return count, unique
end

function Bones.observeDamage(mob, lastHP, playerPosition)
    if not mob then return 0 end
    local root = isAliveBoneMob(mob)
    local near = root and playerPosition
        and (root.Position - playerPosition).Magnitude <= (CONFIG.combatRange or 65) + 3
    if not near then
        lastHP[mob] = nil
        return 0
    end
    local humanoid = mob:FindFirstChildOfClass("Humanoid")
    local hp = humanoid and humanoid.Health
    local previous = lastHP[mob]
    lastHP[mob] = hp
    return previous and hp and hp < previous - 0.5 and 1 or 0
    -- Chỉ theo dõi HP target đã khóa; không quy kết ai gây sát thương.
end

function Bones.nearestMob(mobs, originPos)
    local best, bestDist = nil, math.huge
    local origin = originPos or CONFIG.bonesAnchor.Position
    for _, mob in ipairs(mobs) do
        local root = isAliveBoneMob(mob)
        if root then
            local dist = (root.Position - origin).Magnitude
            if dist < bestDist then
                best, bestDist = mob, dist
            end
        end
    end
    return best
end

function Bones.hasBuso()
    local character = characterReady()
    return character ~= nil and character:FindFirstChild("HasBuso") ~= nil
end

function Bones.ensureBuso()
    if not BeltHost.phase1Allowed() then return false end
    if Bones.hasBuso() then return true end
    if not characterReady() then return false end
    local now = tick()
    if busoBusy or (lastBusoAt and (now - lastBusoAt) < (CONFIG.busoCooldown or 3)) then return false end
    lastBusoAt = now
    busoBusy = true
    task.spawn(function()
        if BeltHost.phase1Allowed() then pcall(invokeCommF, "Buso") end
        busoBusy = false -- An already dispatched InvokeServer keeps its real shared lock until it returns.
    end)
    return false
end

function Bones.tryBuySurprise()
    if not BeltHost.phase1Allowed() or not CONFIG.autoBuyBones or not characterReady() then return false end
    local now = tick()
    if bonesBuyBusy or now < nextBonesBuyTryAt
        or (lastBonesBuyAt and (now - lastBonesBuyAt) < (CONFIG.bonesBuyCooldown or 15)) then return false end
    bonesBuyBusy = true
    nextBonesBuyTryAt = now + 1 -- Buso và Bones dùng chung CommF_, đừng spam khi remote đang bận.
    task.spawn(function()
        if BeltHost.phase1Allowed() then
            local safe, sent = pcall(invokeCommF, "Bones", "Buy", 1, 1)
            if safe and sent then lastBonesBuyAt = tick() end
        end
        bonesBuyBusy = false
    end)
    return true
end

local groupState = {
    originals = setmetatable({}, { __mode = "k" }),
    target = nil, lastAt = -math.huge,
}

local function restoreMob(mob)
    local original = groupState.originals[mob]
    if not original then return end
    groupState.originals[mob] = nil
    if original.root and original.root.Parent then
        pcall(function() original.root.CanCollide = original.canCollide end)
    end
    if original.humanoid and original.humanoid.Parent then
        pcall(function()
            original.humanoid.WalkSpeed = original.walkSpeed
            original.humanoid.JumpPower = original.jumpPower
        end)
    end
end

function Bones.releaseMobs()
    for mob in pairs(groupState.originals) do restoreMob(mob) end
    groupState.target = nil
    groupState.lastAt = -math.huge
end

local function holdOwnedMob(mob, root, simClaimed)
    if root.Anchored or not ownsMob(root, simClaimed) then return false end
    local humanoid = mob:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then return false end
    local original = groupState.originals[mob]
    if original and (original.root ~= root or original.humanoid ~= humanoid) then
        restoreMob(mob)
        original = nil
    end
    if not original then
        groupState.originals[mob] = {
            root = root, humanoid = humanoid, canCollide = root.CanCollide,
            walkSpeed = humanoid.WalkSpeed, jumpPower = humanoid.JumpPower,
        }
    end
    local ok = pcall(function()
        root.CanCollide = false
        humanoid.WalkSpeed = 0
        humanoid.JumpPower = 0
    end)
    if not ok then restoreMob(mob) end
    return ok
end

function Bones.groupMobs(mobs, anchorMob, aliveResolver)
    aliveResolver = type(aliveResolver) == "function" and aliveResolver or isAliveBoneMob
    if not BeltHost.phase1Allowed() then Bones.releaseMobs(); return 0 end
    if not CONFIG.bringMobs or type(mobs) ~= "table" then Bones.releaseMobs(); return 0 end
    local character = characterReady()
    local playerRoot = character and character:FindFirstChild("HumanoidRootPart")
    local anchorRoot = aliveResolver(anchorMob)
    local radius = CONFIG.bringRadius or 350
    if not playerRoot or not anchorRoot or (anchorRoot.Position - playerRoot.Position).Magnitude > radius then
        Bones.releaseMobs()
        return 0
    end
    local simClaimed = ensureSimulationRadius()
    if groupState.target ~= anchorMob then Bones.releaseMobs(); groupState.target = anchorMob end
    local now = tick()
    if now - groupState.lastAt < (CONFIG.bringInterval or 0.35) then return 0 end
    groupState.lastAt = now

    local selected, candidates = {}, {}
    local anchorPos = anchorRoot.Position
    if not anchorRoot.Anchored and holdOwnedMob(anchorMob, anchorRoot, simClaimed) then
        selected[anchorMob] = true
        pcall(function()
            anchorRoot.AssemblyLinearVelocity = Vector3.zero
            anchorRoot.AssemblyAngularVelocity = Vector3.zero
        end)
    else
        restoreMob(anchorMob)
    end
    for index, mob in ipairs(mobs) do
        if mob ~= anchorMob then
            local root = aliveResolver(mob)
            if root and not root.Anchored and ownsMob(root, simClaimed)
                and (root.Position - playerRoot.Position).Magnitude <= radius
                and (root.Position - anchorPos).Magnitude <= radius then
                candidates[#candidates + 1] = {
                    mob = mob, root = root, index = index,
                    distance = (root.Position - anchorPos).Magnitude,
                }
            end
        end
    end
    table.sort(candidates, function(a, b)
        if a.distance == b.distance then return a.index < b.index end
        return a.distance < b.distance
    end)

    local grouped = selected[anchorMob] and 1 or 0
    local limit = math.max(1, math.floor(CONFIG.bringLimit or 16))
    local spacing = CONFIG.bringSpacing or 0
    for i = 1, math.min(#candidates, limit - 1) do
        local item = candidates[i]
        local mobRoot = aliveResolver(item.mob)
        if mobRoot == item.root and holdOwnedMob(item.mob, mobRoot, simClaimed) then
            selected[item.mob] = true
            local destination = CFrame.new(anchorPos)
            if spacing > 0 then
                local angle = 2 * math.pi * (i - 1) / math.max(1, limit - 1)
                destination = CFrame.new(anchorPos + Vector3.new(math.cos(angle) * spacing, 0, math.sin(angle) * spacing))
            end
            if (mobRoot.Position - destination.Position).Magnitude <= 1 then
                grouped = grouped + 1
            else
                local ok = pcall(function()
                    mobRoot.AssemblyLinearVelocity = Vector3.zero
                    mobRoot.AssemblyAngularVelocity = Vector3.zero
                    mobRoot.CFrame = destination
                end)
                if ok then grouped = grouped + 1 end
            end
        end
    end
    for mob in pairs(groupState.originals) do
        if not selected[mob] then restoreMob(mob) end
    end
    return grouped
end

local function setHoverCollision(state, character, enabled)
    if not state or not character then return end
    state.collisionOriginal = state.collisionOriginal or setmetatable({}, { __mode = "k" })
    if enabled then
        for _, part in ipairs(character:GetDescendants()) do
            if part:IsA("BasePart") then
                if state.collisionOriginal[part] == nil then
                    state.collisionOriginal[part] = part.CanCollide
                end
                if part.CanCollide then pcall(function() part.CanCollide = false end) end
            end
        end
    else
        for part, original in pairs(state.collisionOriginal) do
            if part.Parent then pcall(function() part.CanCollide = original end) end
            state.collisionOriginal[part] = nil
        end
    end
end

function Bones.releaseHover(state)
    if not state then return end
    if state.step then state.step:Disconnect(); state.step = nil end
    if state.hold and state.hold.Parent then state.hold:Destroy() end
    if state.holdHumanoid and state.holdHumanoid.Parent and state.oldAutoRotate ~= nil then
        pcall(function() state.holdHumanoid.AutoRotate = state.oldAutoRotate end)
    end
    setHoverCollision(state, state.holdCharacter, false)
    state.hold, state.holdRoot = nil, nil
    state.holdCharacter, state.holdHumanoid, state.oldAutoRotate = nil, nil, nil
    state.hoverCF = nil
    state.purplePermit = nil
end

-- Dùng lại bộ giữ hover/noclip của Bones cho một đích Elite đã xác nhận; không gom quái,
-- không đổi ownership/SimulationRadius và không phát hit ở đây.
function Bones.holdAt(state, targetCF, permit)
    if not state or typeof(targetCF) ~= "CFrame" or type(permit) ~= "function" or not permit()
        or not SubmergedExit:MayTween(targetCF, "PurpleP3T3") then
        Bones.releaseHover(state)
        return false
    end
    local character = characterReady()
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not root or not humanoid or character:FindFirstChild("AntiMover")
        or CollectionService:HasTag(character, "Teleporting") then
        Bones.releaseHover(state)
        return false
    end
    if (root.Position - targetCF.Position).Magnitude > 15 then
        Bones.releaseHover(state)
        return false -- Đi xa phải quay về Movement.waitFor, không nhảy tức thời.
    end
    if Movement.isMoving() then Movement.cancel("PurpleP3T3") end
    if state.holdRoot ~= root or not state.hold or not state.hold.Parent then
        Bones.releaseHover(state)
        state.holdCharacter, state.holdHumanoid = character, humanoid
        state.oldAutoRotate = humanoid.AutoRotate
        humanoid.AutoRotate = false
        local hold = Instance.new("BodyVelocity")
        hold.Name, hold.MaxForce, hold.P = "PurpleHoverHold", Vector3.new(1e9, 1e9, 1e9), 1000000
        hold.Velocity, hold.Parent = Vector3.zero, root
        state.hold, state.holdRoot = hold, root
        setHoverCollision(state, character, true)
        state.step = RunService.PreSimulation:Connect(function(dt)
            if not state.hold or not state.hold.Parent or not root.Parent or humanoid.Health <= 0
                or character:FindFirstChild("AntiMover") or CollectionService:HasTag(character, "Teleporting")
                or not state.purplePermit or not state.purplePermit() then
                Bones.releaseHover(state)
                return
            end
            local goal = state.hoverCF
            if not goal then return end
            setHoverCollision(state, character, true)
            local delta = goal.Position - root.Position
            local stepDistance = math.min(delta.Magnitude, 150 * math.clamp(dt or 0.016, 0.001, 0.05))
            local position = delta.Magnitude > 0.35 and (root.Position + delta.Unit * stepDistance) or goal.Position
            root.CFrame = CFrame.new(position) * (goal - goal.Position)
            root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
        end)
    end
    state.purplePermit, state.hoverCF = permit, targetCF
    return (root.Position - targetCF.Position).Magnitude <= (CONFIG.hoverTolerance or 3)
end

function Bones.holdPositions(mob, state)
    if not BeltHost.phase1Allowed() then Bones.releaseHover(state); return false end
    local character = characterReady()
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local mobRoot = isAliveBoneMob(mob)
    if not root or not humanoid or not mobRoot then Bones.releaseHover(state); return false end

    local aimPos = mobRoot.Position + (CONFIG.combatOffset or Vector3.new(0, 12, 0))
    -- Giữ nhân vật đứng thẳng (pitch = 0) để Humanoid không tự xoay dựng dậy gây rung lắc.
    local flatLook = Vector3.new(mobRoot.Position.X, aimPos.Y, mobRoot.Position.Z)
    local targetCF = (flatLook - aimPos).Magnitude > 0.05
        and CFrame.lookAt(aimPos, flatLook)
        or CFrame.new(aimPos)
    if not SubmergedExit:MayTween(targetCF) then Bones.releaseHover(state); return false end
    local distToAim = (root.Position - aimPos).Magnitude
    local tolerance = CONFIG.hoverTolerance or 3

    if distToAim > 15 then
        Bones.releaseHover(state)
        local movedFar = not state or not state.movePos or (state.movePos - aimPos).Magnitude > 10
        local ready = not state or (tick() - (state.moveAt or 0)) >= 0.3
        if not Movement.isMoving() or (movedFar and ready) then
            if state then
                state.movePos = aimPos
                state.moveAt = tick()
            end
            Movement.topos(targetCF)
        end
        return false
    end

    if Movement.isMoving() then Movement.cancel() end
    if state then
        state.movePos = nil
        if not state.hoverCF or (state.hoverCF.Position - targetCF.Position).Magnitude > 0.75 then
            state.hoverCF = targetCF
        end
        if state.holdRoot ~= root or not state.hold or not state.hold.Parent then
            Bones.releaseHover(state)
            state.hoverCF = targetCF
            state.holdCharacter = character
            state.holdHumanoid = humanoid
            state.oldAutoRotate = humanoid.AutoRotate
            pcall(function() humanoid.AutoRotate = false end)
            setHoverCollision(state, character, true)
            local hold = Instance.new("BodyVelocity")
            hold.Name = "DracoHoverHold"
            hold.MaxForce = Vector3.new(1e9, 1e9, 1e9)
            hold.P = 1000000
            hold.Velocity = Vector3.zero
            hold.Parent = root
            state.hold, state.holdRoot = hold, root
            if RunService and RunService.PreSimulation then
                state.step = RunService.PreSimulation:Connect(function(dt)
                    if not BeltHost.phase1Allowed() then Bones.releaseHover(state); return end
                    if not state.hold or not state.hold.Parent or not root.Parent or humanoid.Health <= 0 then
                        Bones.releaseHover(state)
                        return
                    end
                    local goal = state.hoverCF
                    if not goal then return end
                    setHoverCollision(state, character, true)
                    local gap = (goal.Position - root.Position).Magnitude
                    local nextCF = goal
                    if gap > 0.35 then
                        local stepDist = math.min(gap, 150 * math.clamp(dt or 0.016, 0.001, 0.05))
                        local nextPos = root.Position + (goal.Position - root.Position).Unit * stepDist
                        nextCF = CFrame.new(nextPos) * (goal - goal.Position)
                    end
                    pcall(function()
                        root.CFrame = nextCF
                        root.AssemblyLinearVelocity = Vector3.zero
                        root.AssemblyAngularVelocity = Vector3.zero
                    end)
                end)
            end
        end
    elseif distToAim <= tolerance then
        pcall(function()
            root.CFrame = targetCF
            root.AssemblyLinearVelocity = Vector3.zero
            root.AssemblyAngularVelocity = Vector3.zero
        end)
    end
    return distToAim <= tolerance and (root.Position - mobRoot.Position).Magnitude <= (CONFIG.combatRange or 65)
end

-- Ưu tiên target đã khóa; gửi RE/RegisterAttack + SendHitsToServer hoặc fallback RE/RegisterHit với {EnemyModel, Head}.
-- Chỉ xác nhận đã gửi; HP giảm và nguyên nhân damage phải quan sát riêng.
local function collectAttackHits(mobs, preferredMob, playerRoot, aliveResolver)
    aliveResolver = type(aliveResolver) == "function" and aliveResolver or isAliveBoneMob
    local hitList, firstPart = {}, nil
    local range = CONFIG.combatRange or 65
    local function add(mob)
        local mobRoot = aliveResolver(mob)
        local head = mobRoot and mob:FindFirstChild("Head")
        if head and head:IsA("BasePart")
            and (mobRoot.Position - playerRoot.Position).Magnitude <= range then
            firstPart = firstPart or head
            hitList[#hitList + 1] = { mob, head } -- {EnemyModel, Head}: đánh nhiều quái cùng lúc.
            return true
        end
        return false
    end
    if preferredMob and not add(preferredMob) then return nil, {} end
    for _, mob in ipairs(type(mobs) == "table" and mobs or {}) do
        if mob ~= preferredMob then add(mob) end
    end
    return firstPart, hitList
end

local function selectBatchTargets(hitList, batchSize, preferredMob)
    local byMob = {}
    for _, entry in ipairs(hitList) do
        byMob[entry[1]] = entry
    end
    local batch, chosen = {}, {}
    local function addEntry(entry)
        if not entry or chosen[entry[1]] or #batch >= batchSize then return end
        chosen[entry[1]] = true
        batch[#batch + 1] = entry
    end
    -- Giữ nguyên cặp 2 quái đang đánh dở tới khi chết hoặc ra khỏi tầm, sau đó mới bù con mới.
    if preferredMob and byMob[preferredMob] then
        addEntry(byMob[preferredMob])
    end
    for _, mob in ipairs(attackCore.lockedTargets) do
        addEntry(byMob[mob])
    end
    for _, entry in ipairs(hitList) do
        if #batch >= batchSize then break end
        addEntry(entry)
    end
    local nextLocked = {}
    for _, entry in ipairs(batch) do
        nextLocked[#nextLocked + 1] = entry[1]
    end
    attackCore.lockedTargets = nextLocked
    return batch[1] and batch[1][2] or nil, batch
end

function Bones.fastAttack(mobs, tool, preferredMob, aliveResolver)
    if not BeltHost.phase1Allowed() then return false, "phase1_suspended" end
    local character = characterReady()
    local playerRoot = character and character:FindFirstChild("HumanoidRootPart")
    if not playerRoot or not tool or tool.Parent ~= character then return false, "tool_not_ready" end
    local firstPart, hitList = collectAttackHits(mobs, preferredMob, playerRoot, aliveResolver)
    if not firstPart then return false, "no_close_target" end

    loadCombatCore() -- Thử lại khi remote/SendHitsToServer được nạp trễ.
    if not BeltHost.phase1Allowed() then return false, "phase1_suspended" end -- Preparation may yield.
    local net = combatNet()
    local regAttack = net and net:FindFirstChild("RE/RegisterAttack")
    local regHit = net and net:FindFirstChild("RE/RegisterHit")
    local sendHits = attackCore.sendHits
    local hasRegHit = regHit and regHit:IsA("RemoteEvent")
    local flagsAllowSend = not attackCore.combatFlags or attackCore.combatFlags.COMBAT_REMOTE_THREAD ~= false
    local hasSendHits = flagsAllowSend and type(sendHits) == "function"
    if not hasRegHit and not hasSendHits then
        return false, "combat_unavailable"
    end
    local batchSize = math.max(1, math.floor(CONFIG.attackBatchSize or 2))
    local batchFirstPart, batch = selectBatchTargets(hitList, batchSize, preferredMob)
    if not batchFirstPart or #batch == 0 then return false, "no_close_target" end

    if regAttack and regAttack:IsA("RemoteEvent") then
        local ok = pcall(function() regAttack:FireServer() end)
        if not ok then
            return false, "remote_error"
        end
    end

    local batchSent = false
    local usedPath = nil
    if hasSendHits then
        local ok, result = pcall(sendHits, batchFirstPart, batch)
        if ok and result ~= false then
            batchSent = true
            usedPath = "sendhits_unverified"
        else
            attackCore.sendHits = nil
        end
    end
    if not batchSent and hasRegHit then
        local ok = pcall(function() regHit:FireServer(batchFirstPart, batch) end)
        if ok then
            batchSent = true
            usedPath = "register_hit_unverified"
        end
    end

    if batchSent then
        return true, usedPath
    end
    return false, "remote_error"
end

function Bones.attackMobs(mob, mobs)
    if not BeltHost.phase1Allowed() then return false, "phase1_suspended" end
    local equipped, tool = Talon.equip()
    local busoReady = Bones.ensureBuso()
    local character = characterReady()
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local mobRoot = isAliveBoneMob(mob)
    if not equipped or not tool or tool.Parent ~= character or not root or not mobRoot then
        return false, "tool_or_target_not_ready"
    end
    if not busoReady then return false, "buso_pending" end
    local hoverPos = mobRoot.Position + (CONFIG.combatOffset or Vector3.new(0, 12, 0))
    if (root.Position - hoverPos).Magnitude > (CONFIG.hoverTolerance or 3) then
        return false, "hover_not_ready"
    end
    if (root.Position - mobRoot.Position).Magnitude > (CONFIG.combatRange or 65) then
        return false, "out_of_range"
    end
    local now = tick()
    if lastAttackAt and now - lastAttackAt < (CONFIG.fastAttackCooldown or 0.08) then
        return false, "cooldown"
    end
    local sent, reason = Bones.fastAttack(mobs or { mob }, tool, mob)
    if sent or reason == "remote_error" then lastAttackAt = now end
    return sent, reason -- Đã gửi không có nghĩa server chấp nhận / HP đã giảm.
end

-- [09B] SHARED INVENTORY — CHỈ ĐỌC, KHÔNG REMOTE/QUEST/HOP ------------------
-- Nguồn chính: đoạn Inventory cậu gửi. Giữ đủ 4 module, readiness, Groups/Order,
-- cộng QUANTITY theo ItemId, Checked tile, ItemConfig.match(id):unwrap(), tên và số lượng.
-- Chuyển bản in console một lần thành snapshot dùng chung; lỗi/chưa init là UNKNOWN.
-- Không nâng identity, không đổi quyền, không lấy Tool/Backpack làm bằng chứng sở hữu belt.
do
    local modules, snapshot, reason, blockedReason
    local running, reading, destroyed = false, false, false
    local sampledAt, nextReadAt = 0, 0
    local REFRESH_SECONDS, FRESH_SECONDS = 2, 5
    local Order = table.freeze({ "Sword", "Gun", "Accessory", "Material", "Blox Fruit" })
    local function available() return not destroyed and alive and currentHostDrain() end
    local function permissionError(value)
        local text = tostring(value or ""):lower()
        for _, term in ipairs({ "permission", "identity", "security", "access denied", "not authorized", "forbidden", "capability" }) do
            if text:find(term, 1, true) then return true end
        end
        return false
    end
    local function read()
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
                if not node or not node:IsA("ModuleScript") then return nil, "Chờ module " .. table.concat(spec[2], ".") end
                if not available() then return nil, "Host đã đóng" end
                loaded[spec[1]] = require(node)
                if not available() then return nil, "Host đã đóng" end
                if type(loaded[spec[1]]) ~= "table" then return nil, "Module " .. spec[1] .. " chưa trả dữ liệu hợp lệ" end
            end
            modules = loaded
        end
        local Inventory, ItemConfig, ItemService, KEYS = modules.Inventory, modules.ItemConfig, modules.ItemService, modules.KEYS
        if not Inventory:GetIfInitialized() or ItemService.IsInitialized ~= true then
            return nil, "Chờ Inventory và ItemService khởi tạo"
        end
        local at = tick() -- Tuổi snapshot tính từ lúc bắt đầu đọc, không đóng dấu mới cho dữ liệu cũ.
        local quantity = ItemService:GetItems(KEYS.QUANTITY)
        local tiles = Inventory:GetTiles() -- Chưa có bảng khác với bảng rỗng đã init.
        if not available() then return nil, "Host đã đóng" end
        if type(quantity) ~= "table" or type(tiles) ~= "table" then return nil, "QUANTITY/GetTiles chưa trả bảng; chưa kết luận kho rỗng" end
        local Groups = { ["Sword"] = {}, ["Gun"] = {}, ["Accessory"] = {}, ["Material"] = {}, ["Blox Fruit"] = {} }
        local Amounts = {}
        for _, item in pairs(quantity) do
            Amounts[item.ItemId] = (Amounts[item.ItemId] or 0) + (tonumber(item.Value) or 0)
        end
        local Checked, byName, total, tileCount, resolved = {}, {}, 0, 0, 0
        local namesById = {} -- Cache tên đã được ItemConfig resolve; Trade không cần đọc module lần hai.
        for _, tile in pairs(tiles) do
            tileCount = tileCount + 1
            local id = tile.ItemId
            if id and not Checked[id] then
                Checked[id] = true
                local success, config = pcall(function() return ItemConfig.match(id):unwrap() end)
                if not success then error(config, 0) end
                if not config or not config.Display then
                    return nil, "ItemConfig chưa resolve đủ tile; chưa kết luận thiếu belt"
                end
                if not available() then return nil, "Host đã đóng" end
                resolved = resolved + 1
                local category = config.Display.Category
                if Groups[category] then
                    local name = config.Display.Name or config.Index.StorageKey or tostring(id)
                    local amount = Amounts[id] or 1 -- Giữ số 0 thật; Lua không coi 0 là false.
                    Groups[category][name] = amount
                    namesById[id], namesById[tostring(id)] = name, name
                    byName[name] = amount
                    total = total + 1
                end
            end
        end
        if tileCount > 0 and resolved == 0 then return nil, "Tiles mới có metadata; chờ inventory tải xong" end
        if tick() - at > FRESH_SECONDS then return nil, "Snapshot đọc quá lâu; chưa dùng để xác định task" end
        for _, group in pairs(Groups) do table.freeze(group) end
        return table.freeze({ valid = true, sampledAt = at, groups = table.freeze(Groups), order = Order,
            amounts = table.freeze(Amounts), byName = table.freeze(byName), namesById = table.freeze(namesById),
            total = total, source = "QUANTITY + Inventory:GetTiles() + ItemConfig" })
    end
    local api = {}
    function api:Start()
        if running or destroyed then return end
        running = true
        task.spawn(function()
            while available() and not blockedReason do
                local pending, whyPending = retainedHostPending()
                if pending then
                    reason = whyPending
                elseif tick() >= nextReadAt then
                    reading = true
                    local ok, value, why = pcall(read)
                    reading = false
                    if not available() then break end
                    if ok and value then
                        snapshot, sampledAt, reason = value, value.sampledAt, nil
                    else
                        reason = ok and why or tostring(value)
                        if not ok and permissionError(value) then
                            blockedReason = "Inventory bị từ chối quyền; không nâng identity/đổi đường đọc."
                            reason = blockedReason
                        end
                    end
                    nextReadAt = tick() + REFRESH_SECONDS
                end
                task.wait(0.1)
            end
            running = false
        end)
    end
    function api:GetSnapshot()
        if snapshot and not reason and not destroyed and tick() - sampledAt <= FRESH_SECONDS then return snapshot end
        return table.freeze({ valid = false, reason = reason or "Chờ snapshot inventory mới",
            previous = snapshot, blocked = blockedReason ~= nil })
    end
    function api:Find(itemName, category)
        local current = self:GetSnapshot()
        if not current.valid then return nil, current.reason end
        local group = current.byName
        if category then
            group = current.groups[category]
            if not group then return nil, "Category không thuộc Groups của source" end
        end
        return group[itemName] or 0
    end
    function api:HasPending() return running or reading end
    function api:Destroy() destroyed = true end -- Không giả hủy require/call thật còn treo.
    SharedInventoryService = table.freeze(api)
end

-- Bộ định tuyến CHỈ NHẬN DIỆN; worker Purple cục bộ nằm riêng, không gọi server.
-- Có belt cao hơn => tính các task belt trước hoàn tất; không sửa snapshot inventory.
do
    local order = table.freeze({
        table.freeze({ index = 1, phase = 2, task = 1, total = 3, color = "White", name = "Dojo Belt (White)" }),
        table.freeze({ index = 2, phase = 2, task = 2, total = 3, color = "Yellow", name = "Dojo Belt (Yellow)" }),
        table.freeze({ index = 3, phase = 2, task = 3, total = 3, color = "Orange", name = "Dojo Belt (Orange)" }),
        table.freeze({ index = 4, phase = 3, task = 1, total = 3, color = "Green", name = "Dojo Belt (Green)" }),
        table.freeze({ index = 5, phase = 3, task = 2, total = 3, color = "Blue", name = "Dojo Belt (Blue)" }),
        table.freeze({ index = 6, phase = 3, task = 3, total = 3, color = "Purple", name = "Dojo Belt (Purple)" }),
        table.freeze({ index = 7, phase = 4, task = 1, total = 2, color = "Red", name = "Dojo Belt (Red)" }),
        table.freeze({ index = 8, phase = 4, task = 2, total = 2, color = "Black", name = "Dojo Belt (Black)" }),
    })
    local function highest(snapshot)
        local result = 0
        for index, belt in ipairs(order) do if (snapshot.byName[belt.name] or 0) > 0 then result = index end end
        return result
    end
    local api = { Order = order }
    function api:Resolve(snapshot)
        if not snapshot or not snapshot.valid then
            return { valid = false, state = snapshot and snapshot.blocked and "blocked" or "wait",
                detail = snapshot and snapshot.reason or "Chờ inventory khởi tạo",
                lastHighest = snapshot and snapshot.previous and highest(snapshot.previous) or nil }
        end
        local owned = highest(snapshot)
        local nextBelt = order[owned + 1]
        local activePhase = nextBelt and nextBelt.phase or 4
        local tasks = {}
        for _, belt in ipairs(order) do
            if belt.phase == activePhase then
                local status = belt.index <= owned and "DONE" or (belt == nextBelt and "CHỜ HƯỚNG DẪN" or "CHƯA TỚI")
                tasks[#tasks + 1] = ("Task %d / %s: %s"):format(belt.task, belt.color, status)
            end
        end
        return { valid = true, state = owned == 8 and "done" or "wait", highest = owned, phase = activePhase,
            task = nextBelt and nextBelt.task, total = nextBelt and nextBelt.total or 2, nextBelt = nextBelt,
            highestName = owned > 0 and order[owned].color or "Chưa có belt",
            detail = table.concat(tasks, "\n"), complete = owned == 8 }
    end
    DojoBeltProgress = table.freeze(api)
end

-- [09C] PURPLE — PHASE 3 / TASK 3 --------------------------------------------
-- Bám checkpoint thật; nguồn Elite Progress/Dojo Quest/claim chỉ lấy từ hai bản được chỉ định.
local function createPurpleLocalService(Host)
    local gui = Host.gui -- Reader demo phải loại đúng dashboard của host này.
    local BOSSES = { Diablo = 1, Deandre = 2, Urban = 3 }
    local selectedModel
    local running, ioPending, dojoPending, destroyed = false, false, false, false
    local cycleActive = false -- Phân biệt worker chờ checkpoint với action/RPC đang thật sự chạy.
    local localError
    local POLL_SECONDS, SNAPSHOT_SECONDS, HOVER_Y = 0.25, 1, 12 -- EliteBossAuto: Head.Position + 12
    local LIVE_SCAN_DISTANCE, LIVE_SCAN_SECONDS = 1000, 1.5
    local DOJO = CFrame.new(5865.6083984375, 1208.3153076171875, 875.4540405273438)
    local GOAL_FOLDER = "KaitunDraco"
    local GOAL_FILE = GOAL_FOLDER .. "/" .. player.Name .. "_Kaitun.json"
    local MAX_INTEGER = 9007199254740991
    local goalLoaded, goalValue, goalError = false, nil, nil
    local json -- HttpService chỉ dùng JSONEncode/JSONDecode cục bộ, không HTTP.
    local cached = table.freeze({ active = false, state = "wait", stage = "WAIT_CHECKPOINT",
        badge = "CHỜ CHECKPOINT", detail = "Chờ checkpoint Purple.",
        runtimeDetail = "Purple: chờ checkpoint", sampledAt = 0, canAct = false })
    local function dojoCall(command, valid, settle)
        if not valid() or dojoPending then return false, "DOJO_NOT_READY", false end
        local actor = player.Character
        local root = actor and actor:FindFirstChild("HumanoidRootPart")
        if not root or (root.Position - DOJO.Position).Magnitude > 8 then return false, "NOT_AT_DOJO", false end
        local modules = ReplicatedStorage:FindFirstChild("Modules")
        local net = modules and modules:FindFirstChild("Net")
        local remote = net and net:FindFirstChild("RF/InteractDragonQuest")
        if not remote or not remote:IsA("RemoteFunction") then return false, "DOJO_REMOTE_MISSING", false end
        if not valid() then return false, "CANCELLED", false end
        dojoPending = true -- Timeout ở client không hủy lời gọi thật và không cho gửi chồng.
        local finished, dispatched, ok, response = false, false, false, nil
        task.spawn(function()
            local checkOk, canSend = pcall(valid)
            if checkOk and canSend then
                dispatched = true
                ok, response = pcall(function()
                    return remote:InvokeServer({ NPC = "Dojo Trainer", Command = command })
                end)
            else
                response = "CANCELLED_BEFORE_SEND"
            end
            finished = true
            dojoPending = false
            if type(settle) == "function" then pcall(settle, ok, response, dispatched) end
        end)
        local began = os.clock()
        while not finished and alive and not destroyed and currentHostDrain()
            and os.clock() - began < CONFIG.remoteTimeout do
            task.wait(0.1)
        end
        if not finished then return false, "DOJO_PENDING", dispatched end
        if not valid() then return false, "CANCELLED", dispatched end
        if not ok then return false, tostring(response), dispatched end
        if response == false then return false, false, dispatched end -- Server từ chối rõ != transport lỗi.
        return true, response, dispatched
    end
    local function available()
        return not destroyed and alive and currentHostDrain() and gui.Parent == playerGui
    end
    local function finite(n)
        return type(n) == "number" and n == n and n > -math.huge and n < math.huge
    end
    local function validPosition(p)
        return typeof(p) == "Vector3" and finite(p.X) and finite(p.Y) and finite(p.Z)
    end

    local function bossName(raw)
        if type(raw) ~= "string" then return nil end
        local name = raw:match("^([%a]+)")
        if not BOSSES[name] then return nil end
        local suffix = raw:sub(#name + 1)
        while suffix ~= "" do
            suffix = suffix:match("^%s*(.*)$") or ""
            if suffix == "" then break end
            local _, rest = suffix:match("^(%b[])(.*)$")
            if not rest then return nil end
            suffix = rest
        end
        return name
    end
    local function readPosition(model)
        local root = model:FindFirstChild("HumanoidRootPart")
        if root and root:IsA("BasePart") then return root.Position end
        local primary = model.PrimaryPart
        if primary and primary:IsA("BasePart") then return primary.Position end
        return model:GetPivot().Position
    end
    local function readModel(model, folder, source)
        if not model:IsA("Model") or model.Parent ~= folder or Players:GetPlayerFromCharacter(model) then return nil end
        local name = bossName(model.Name)
        if not name then return nil end
        local humanoid = model:FindFirstChildOfClass("Humanoid")
        local hp, maxHP = humanoid and humanoid.Health, humanoid and humanoid.MaxHealth
        local position = readPosition(model)
        if not finite(hp) then hp = nil end
        if not finite(maxHP) then maxHP = nil end
        if not validPosition(position) then position = nil end
        if model.Parent ~= folder then return nil end
        return { instance = model, name = name, source = source, hp = hp, maxHP = maxHP, position = position }
    end
    local function better(a, b)
        if not b then return true end
        local aPositive, bPositive = finite(a.hp) and a.hp > 0, finite(b.hp) and b.hp > 0
        if aPositive ~= bPositive then return aPositive end
        local aComplete = a.position ~= nil and a.hp ~= nil and a.maxHP ~= nil
        local bComplete = b.position ~= nil and b.hp ~= nil and b.maxHP ~= nil
        if aComplete ~= bComplete then return aComplete end
        if a.instance == selectedModel then return true end
        if b.instance == selectedModel then return false end
        return BOSSES[a.name] < BOSSES[b.name]
    end
    local function pick(folder, source, wanted)
        if not folder then return nil end
        local best
        for _, model in ipairs(folder:GetChildren()) do
            local row = readModel(model, folder, source)
            if row and (not wanted or row.name == wanted) and better(row, best) then best = row end
        end
        return best
    end
    local function bossSnapshot(wanted)
        return pick(workspace:FindFirstChild("Enemies"), "Enemies", wanted)
            or pick(ReplicatedStorage, "ReplicatedStorage", wanted)
    end
    local function targetParts(model, name)
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies or model.Parent ~= enemies or bossName(model.Name) ~= name
            or Players:GetPlayerFromCharacter(model) then return nil end
        local humanoid = model:FindFirstChildOfClass("Humanoid")
        local root, head = model:FindFirstChild("HumanoidRootPart"), model:FindFirstChild("Head")
        if not humanoid or humanoid.Parent ~= model or not finite(humanoid.Health) or humanoid.Health <= 0
            or not root or not root:IsA("BasePart") or root.Parent ~= model
            or not head or not head:IsA("BasePart") or head.Parent ~= model
            or not validPosition(root.Position) or not validPosition(head.Position) then return nil end
        return { humanoid = humanoid, root = root, head = head }
    end
    local function liveBoss(name)
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies then return nil end
        for _, model in ipairs(enemies:GetChildren()) do
            if model:IsA("Model") and bossName(model.Name) == name and targetParts(model, name) then return model end
        end
    end
    local function collectBossHits(name, preferredModel, playerRoot)
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies then return nil, {} end
        local hitList, firstPart, seen = {}, nil, {}
        local range = CONFIG.combatRange or 65
        local function add(model)
            if not model or seen[model] then return false end
            seen[model] = true
            local parts = targetParts(model, name)
            if parts and (parts.root.Position - playerRoot.Position).Magnitude <= range then
                firstPart = firstPart or parts.head
                hitList[#hitList + 1] = { model, parts.head }
                return true
            end
            return false
        end
        if preferredModel and not add(preferredModel) then return nil, {} end
        for _, model in ipairs(enemies:GetChildren()) do
            if model ~= preferredModel and bossName(model.Name) == name then
                add(model)
            end
        end
        return firstPart, hitList
    end

    local purpleLastAttackAt = -math.huge
    local Adapters = table.freeze({
        ReadEliteCount = function() return invokeCommF("EliteHunter", "Progress") end,
        RequestEliteQuest = function()
            local ok, reply = invokeCommF("EliteHunter")
            return ok and reply ~= false, reply
        end,
        RequestHop = function(reason) return HopService:Request("PurpleP3T3", reason) end,
        ReadDojoQuest = function(valid) return dojoCall("RequestQuest", valid) end,
        ClaimPurple = function(valid, settle) return dojoCall("ClaimQuest", valid, settle) end,
        CombatStep = function(actor, live, parts, permit)
            if type(permit) ~= "function" or not permit() then return false, "CANCELLED" end
            local character = characterReady()
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if not character or not root or character ~= actor.character or root ~= actor.root then
                return false, "CANCELLED"
            end
            if character:FindFirstChild("AntiMover") or CollectionService:HasTag(character, "Teleporting") then
                return false, "BLOCKED"
            end
            local name = bossName(live and live.Name)
            if not name then return false, "TARGET_UNLOADED" end
            local currentParts = targetParts(live, name)
            if not currentParts or currentParts.humanoid ~= parts.humanoid
                or currentParts.root ~= parts.root or currentParts.head ~= parts.head then
                return false, "TARGET_UNLOADED"
            end
            local aim = currentParts.head.Position + Vector3.new(0, HOVER_Y, 0)
            local range = CONFIG.combatRange or 65
            if (root.Position - aim).Magnitude > (CONFIG.hoverTolerance or 3)
                or (root.Position - currentParts.root.Position).Magnitude > range then
                return false, "HOVER_NOT_READY"
            end
            local equipped, tool = Talon.equip()
            if not equipped or not tool or tool.Parent ~= character or not tool:IsA("Tool") then
                return false, "NOT_READY"
            end
            if not Bones.ensureBuso() then
                return false, "BUSO_NOT_READY"
            end
            if not tool.Enabled then
                return false, "NOT_READY"
            end
            local now = os.clock()
            if now - purpleLastAttackAt < (CONFIG.fastAttackCooldown or 0.08) then
                return false, "COOLDOWN"
            end
            ensureSimulationRadius()
            loadCombatCore()
            if not permit() then return false, "CANCELLED" end
            local net = combatNet()
            local regAttack = net and net:FindFirstChild("RE/RegisterAttack")
            local regHit = net and net:FindFirstChild("RE/RegisterHit")
            local sendHits = attackCore.sendHits
            local hasRegHit = regHit and regHit:IsA("RemoteEvent")
            local flagsAllowSend = not attackCore.combatFlags or attackCore.combatFlags.COMBAT_REMOTE_THREAD ~= false
            local hasSendHits = flagsAllowSend and type(sendHits) == "function"
            if not hasRegHit and not hasSendHits then
                return false, "ATTACK_REMOTES_MISSING"
            end
            local firstPart, hitList = collectBossHits(name, live, root)
            if not firstPart or #hitList == 0 then return false, "HOVER_NOT_READY" end
            local batchSize = math.max(1, math.floor(CONFIG.attackBatchSize or 2))
            local batchFirstPart, batch = selectBatchTargets(hitList, batchSize, live)
            if not batchFirstPart or #batch == 0 then return false, "HOVER_NOT_READY" end

            if regAttack and regAttack:IsA("RemoteEvent") then
                local ok, failure = pcall(function() regAttack:FireServer() end)
                if not ok then return false, failure end
            end
            if not permit() or not batchFirstPart.Parent then return false, "CANCELLED" end

            local sent = false
            if hasSendHits then
                local ok, result = pcall(sendHits, batchFirstPart, batch)
                if ok and result ~= false then
                    sent = true
                else
                    attackCore.sendHits = nil
                end
            end
            if not sent and hasRegHit then
                local ok, failure = pcall(function() regHit:FireServer(batchFirstPart, batch) end)
                if not ok then return false, failure end
                sent = true
            end
            if not sent then return false, "ATTACK_REMOTES_MISSING" end
            purpleLastAttackAt = now
            return true, "ATTACK_SENT_UNVERIFIED"
        end,
    })

    local function actorNow()
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not character or not character:IsDescendantOf(workspace) or not humanoid or humanoid.Parent ~= character
            or not finite(humanoid.Health) or humanoid.Health <= 0 or not root or not root:IsA("BasePart")
            or root.Parent ~= character then return nil end
        return { character = character, humanoid = humanoid, root = root }
    end
    local function sameActor(actor)
        local now = actorNow()
        return now and now.character == actor.character and now.root == actor.root and now.humanoid == actor.humanoid
    end

    local function visible(item)
        local cursor = item
        while cursor and cursor ~= playerGui do
            if cursor:IsA("GuiObject") and not cursor.Visible then return false end
            if cursor:IsA("ScreenGui") and not cursor.Enabled then return false end
            cursor = cursor.Parent
        end
        return cursor == playerGui
    end
    local function cleanQuestText(raw)
        return (raw:gsub("<[^>]*>", ""):gsub("\194\160", " "):gsub("&nbsp;", " ")
            :gsub("&amp;", "&"):gsub("&lt;", "<"):gsub("&gt;", ">")
            :gsub("%s+", " "):match("^%s*(.-)%s*$"))
    end
    local function objective(raw)
        if type(raw) ~= "string" or #raw > 2048 then return nil end
        local plain = raw:gsub("<[^>]*>", "")
        local candidates = { cleanQuestText(plain) }
        for line in plain:gmatch("[^\r\n]+") do candidates[#candidates + 1] = cleanQuestText(line) end
        for _, text in ipairs(candidates) do
            local subject, count, goal = text:match("^[Dd]efeat%s+(.+)%s*%(%s*(%d+)%s*/%s*(%d+)%s*%)%s*$")
            count, goal = tonumber(count), tonumber(goal)
            if subject and count and goal and goal > 0 and count <= goal then
                local mentioned, matches = nil, 0
                for name in pairs(BOSSES) do
                    if subject:find("%f[%a]" .. name .. "%f[%A]") then
                        mentioned, matches = name, matches + 1
                    end
                end
                local clean = cleanQuestText(subject)
                local exact = matches == 1 and (clean == mentioned
                    or clean:match("^" .. mentioned .. "%s+%[Lv[^%]]*%]$") ~= nil)
                if matches == 0 or exact then return text, mentioned, count == goal end
            end
        end
    end
    local function questText(widget)
        local function inspect(item)
            if (item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox")) and visible(item) then
                return objective(item.Text)
            end
        end
        local title, target, complete = inspect(widget)
        if title then return title, target, complete end
        for _, item in ipairs(widget:GetDescendants()) do
            title, target, complete = inspect(item)
            if title then return title, target, complete end
        end
    end
    local questRoutes = { at = 0, labels = {} }
    local function discoverQuestRoutes()
        if os.clock() < questRoutes.at then return questRoutes.labels end
        local labels = {}
        local descendants = playerGui:GetDescendants()
        for index, item in ipairs(descendants) do
            if index > 2000 or #labels >= 16 then break end
            if (item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox"))
                and not item:IsDescendantOf(gui) and visible(item) and objective(item.Text) then
                local cursor, depth = item.Parent, 0
                while cursor and cursor ~= playerGui and depth < 5 do
                    local namedQuest = cursor.Name:lower():find("quest", 1, true) ~= nil
                    local header
                    if not namedQuest and cursor:IsA("GuiObject") then
                        for _, child in ipairs(cursor:GetDescendants()) do
                            if child ~= item and (child:IsA("TextLabel") or child:IsA("TextButton"))
                                and visible(child) and cleanQuestText(child.Text):upper() == "QUEST" then
                                header = child; break
                            end
                        end
                    end
                    if namedQuest or header then
                        labels[#labels + 1] = { label = item, container = cursor, header = header }
                        break
                    end
                    if cursor:IsA("ScreenGui") then break end
                    cursor, depth = cursor.Parent, depth + 1
                end
            end
        end
        questRoutes = { at = os.clock() + 1, labels = labels }
        return labels
    end
    local function readQuest()
        local entries, known, malformed = {}, false, false
        local hud = playerGui:FindFirstChild("HUDRoot")
        local root = hud and hud:FindFirstChild("Root")
        local overlay = root and root:FindFirstChild("HUD")
        local safe = overlay and overlay:FindFirstChild("CoreSafeArea")
        local window = safe and safe:FindFirstChild("QuestWindow")
        local widgets = { window }
        for _, name in ipairs({ "Main", "Main (minimal)" }) do
            local main = playerGui:FindFirstChild(name)
            widgets[#widgets + 1] = main and main:FindFirstChild("Quest") or false
        end
        local tracked = playerGui:FindFirstChild("TrackedQuestFrame")
        widgets[#widgets + 1] = tracked and tracked:FindFirstChild("Frame") or false
        for _, widget in ipairs(widgets) do
            if widget and widget:IsA("GuiObject") and widget.Parent and visible(widget.Parent) then
                known = true
                if visible(widget) then
                    local text, target, complete = questText(widget)
                    if text then entries[#entries + 1] = { text = text, target = target, complete = complete }
                    else malformed = true end
                end
            end
        end
        for _, route in ipairs(discoverQuestRoutes()) do
            local item, container, header = route.label, route.container, route.header
            if item.Parent and container.Parent and item:IsDescendantOf(container)
                and container:IsDescendantOf(playerGui) and visible(item) and visible(container)
                and (not header or (header.Parent and header:IsDescendantOf(container)
                    and visible(header) and cleanQuestText(header.Text):upper() == "QUEST")) then
                local text, target, complete = objective(item.Text)
                if text then entries[#entries + 1] = { text = text, target = target, complete = complete } end
            end
        end
        if #entries == 0 then return malformed and "UNKNOWN" or (known and "NONE" or "UNKNOWN") end
        local first = entries[1]
        for _, row in ipairs(entries) do
            if row.complete ~= first.complete
                or (row.text ~= first.text and (not first.target or row.target ~= first.target)) then return "UNKNOWN" end
        end
        if first.complete then return "COMPLETE", first.target end
        return first.target and "ELITE" or "OTHER", first.target
    end

    local function integer(value, minimum, maximum)
        return finite(value) and value >= minimum and value <= (maximum or MAX_INTEGER)
            and value == math.floor(value)
    end

    -- Chỉ nhận snapshot inventory còn hiệu lực; không dùng previous/lastHighest.
    local function checkpoint()
        if not available() then return nil, "Host Purple đã đóng hoặc mất quyền sở hữu" end
        local pending, pendingReason = retainedHostPending()
        if pending then return nil, pendingReason end
        if not Host.baseReady() or not game:IsLoaded() or SeaDetector.read().number ~= 3
            or currentTeamName() ~= CONFIG.team then
            return nil, "Chờ Phase 1 xong, Sea 3, team/nhân vật và worker cũ kết thúc"
        end
        local mastery = Talon.mastery(Talon.find())
        if not finite(mastery) or mastery < CONFIG.masteryTarget then
            return nil, "Chưa xác nhận Dragon Talon + mastery 500 hiện tại"
        end
        local inventory = SharedInventoryService:GetSnapshot()
        local route = DojoBeltProgress:Resolve(inventory)
        if not route.valid then return nil, route.detail end
        if route.highest ~= 5 or route.phase ~= 3 or route.task ~= 3 then
            return nil, "Không ở Phase 3 / Task 3 (Blue cao nhất, chưa Purple)"
        end
        local actor = actorNow()
        if not actor or not validPosition(actor.root.Position) then
            return nil, "Chờ nhân vật còn sống với HumanoidRootPart hợp lệ"
        end
        return actor
    end

    local function sameCheckpoint(actor)
        local now = checkpoint()
        return now and now.character == actor.character and now.root == actor.root
            and now.humanoid == actor.humanoid
    end

    -- Không timeout giả một read/write đã kết thúc. Drain giữ ioPending cho tới
    -- khi lời gọi thật trả, kể cả Destroy/respawn/reexecute xảy ra trong lúc yield.
    local function localCall(valid, callback, ...)
        if not available() or not valid() then error("PURPLE_CONTEXT_CHANGED", 0) end
        ioPending = true
        local result = table.pack(pcall(callback, ...))
        ioPending = false
        if not available() or not valid() then error("PURPLE_CONTEXT_CHANGED", 0) end
        if not result[1] then error(result[2], 0) end
        return table.unpack(result, 2, result.n)
    end

    local function validateGoal(raw)
        if type(raw) ~= "table" then error("File mốc phải là JSON object", 0) end
        for key in pairs(raw) do
            if type(key) ~= "string" then error("File mốc có key không hợp lệ", 0) end
        end
        if raw.purplegoatcount ~= nil and not integer(raw.purplegoatcount, 1) then
            error("purplegoatcount không phải số nguyên hữu hạn hợp lệ; giữ nguyên file", 0)
        end
        local meta = raw.purplegoatmeta
        if meta ~= nil then
            if type(meta) ~= "table" or meta.version ~= 1 or meta.userId ~= player.UserId
                or meta.accountId ~= player.Name then
                error("Metadata mốc không thuộc tài khoản hiện tại hoặc sai dạng; giữ nguyên file", 0)
            end
            if raw.purplegoatcount == nil then
                error("File có metadata Purple nhưng thiếu mốc; không tự lấy baseline mới", 0)
            end
        end
        return raw
    end

    local function readGoalDisk(valid)
        if type(isfile) ~= "function" or type(readfile) ~= "function" then
            error("Thiếu isfile/readfile cục bộ; không đoán là chưa có file mốc", 0)
        end
        if not player.Name:match("^[A-Za-z0-9_]+$") then error("Tên tài khoản không hợp lệ cho file mốc", 0) end
        local present = localCall(valid, isfile, GOAL_FILE)
        if type(present) ~= "boolean" then error("isfile không trả boolean; giữ nguyên file", 0) end
        if not present then return {}, false end
        local source = localCall(valid, readfile, GOAL_FILE)
        if type(source) ~= "string" or not source:match("^%s*{") then
            error("File mốc không phải JSON object; không ghi đè", 0)
        end
        json = json or game:GetService("HttpService")
        local raw = localCall(valid, function() return json:JSONDecode(source) end)
        return validateGoal(raw), true
    end

    local function sameData(a, b)
        if type(a) ~= type(b) then return false end
        if type(a) ~= "table" then return a == b end
        for key, value in pairs(a) do if not sameData(value, b[key]) then return false end end
        for key in pairs(b) do if a[key] == nil then return false end end
        return true
    end

    -- Đọc mốc tài khoản trước; chỉ tạo tổng Elite thật +3 khi chưa có mốc.
    -- Hop/chạy lại giữ mốc đã lưu; chỉ Dojo xác nhận chưa đủ mới tăng đúng +1.
    local function ensureGoal(confirmedCount, valid)
        if goalError then return nil, goalError end
        if not goalLoaded then
            local raw = readGoalDisk(valid)
            goalValue, goalLoaded = raw.purplegoatcount, true
        end
        if goalValue ~= nil then return goalValue end
        if confirmedCount == nil then return nil, "WAIT_SERVER_COUNT" end
        if not integer(confirmedCount, 0, MAX_INTEGER - 3) then
            error("Tổng Elite chưa hợp lệ; không tạo mốc +3", 0)
        end
        if type(writefile) ~= "function" or type(isfolder) ~= "function" or type(makefolder) ~= "function" then
            error("Thiếu writefile/isfolder/makefolder cục bộ; chưa lưu mốc", 0)
        end
        local folderExists = localCall(valid, isfolder, GOAL_FOLDER)
        if type(folderExists) ~= "boolean" then error("isfolder không trả boolean", 0) end
        if not folderExists then
            localCall(valid, makefolder, GOAL_FOLDER)
            if localCall(valid, isfolder, GOAL_FOLDER) ~= true then error("Chưa xác minh tạo thư mục mốc", 0) end
        end
        -- Đọc lại sát lúc ghi, giữ mọi key không liên quan từ bản mới nhất.
        local latest = readGoalDisk(valid)
        if latest.purplegoatcount ~= nil then
            goalValue = latest.purplegoatcount
            return goalValue
        end
        latest.purplegoatcount = confirmedCount + 3
        validateGoal(latest)
        json = json or game:GetService("HttpService")
        local encoded = localCall(valid, function() return json:JSONEncode(latest) end)
        localCall(valid, writefile, GOAL_FILE, encoded)
        local verified, present = readGoalDisk(valid)
        if not present or not sameData(latest, verified) then error("Readback mốc không khớp; chưa xác nhận đã lưu", 0) end
        goalValue = verified.purplegoatcount
        return goalValue
    end

    local function advanceGoal(valid)
        if not integer(goalValue, 1, MAX_INTEGER - 1) then
            error("Mốc Elite không hợp lệ để tăng +1; giữ nguyên file", 0)
        end
        local previousGoal, nextGoal = goalValue, goalValue + 1
        local latest, present = readGoalDisk(valid)
        if not present then error("Không còn file mốc; chưa tăng +1", 0) end
        -- Lần ghi trước có thể đã xong nhưng checkpoint đổi trước readback.
        -- Nhận lại đúng mốc đó, không cộng thêm lần nữa.
        if latest.purplegoatcount == nextGoal then
            goalValue = nextGoal
            return goalValue
        end
        if latest.purplegoatcount ~= previousGoal then
            error("Mốc Elite trên đĩa đã thay đổi; không ghi đè", 0)
        end
        if type(writefile) ~= "function" then error("Thiếu writefile; chưa lưu mốc +1", 0) end
        latest.purplegoatcount = nextGoal
        validateGoal(latest)
        json = json or game:GetService("HttpService")
        local encoded = localCall(valid, function() return json:JSONEncode(latest) end)
        localCall(valid, writefile, GOAL_FILE, encoded)
        local verified, verifiedPresent = readGoalDisk(valid)
        if not verifiedPresent or not sameData(latest, verified) then
            error("Readback mốc +1 không khớp; chưa xác nhận đã lưu", 0)
        end
        goalValue = verified.purplegoatcount
        return goalValue
    end

    local function bossView(row)
        if not row then return nil end
        -- Tên/HP/XYZ cùng instance và cùng lần đọc; storage chỉ là HINT.
        return table.freeze({ name = row.name, source = row.source, hp = row.hp,
            maxHP = row.maxHP, position = row.position })
    end

    local function localPlan(q, target, row)
        local plan = { stage = "WAIT_QUEST_UI", canAct = false,
            tweenBound = type(Host.movement.waitFor) == "function", hoverY = HOVER_Y }
        if q == "COMPLETE" then
            plan.stage = "WAIT_UI_UPDATE" -- Không đổi Elite total hoặc xác nhận Purple từ UI này.
        elseif q == "ELITE" and BOSSES[target] then
            if row and row.name == target and row.position then
                plan.stage = "XYZ_HINT_READY"
                plan.travelTarget = CFrame.new(row.position)
                plan.hoverTarget = CFrame.new(row.position + Vector3.new(0, HOVER_Y, 0))
                if row.source == "Enemies" then
                    local parts = targetParts(row.instance, target)
                    if parts then
                        plan.stage = "LIVE_TARGET_READY"
                        plan.hoverTarget = CFrame.new(parts.head.Position + Vector3.new(0, HOVER_Y, 0))
                    end
                end
            else
                plan.stage = "WAIT_MATCHING_XYZ"
            end
        end
        -- Planner chỉ ghi đích; worker bên dưới gọi Movement.waitFor và Bones.holdAt.
        return table.freeze(plan)
    end

    local function waitSnapshot(reason, stage, blocked)
        return table.freeze({ active = false, state = blocked and "blocked" or "wait",
            stage = stage or "WAIT_CHECKPOINT", badge = blocked and "LỖI CỤC BỘ" or "CHỜ CHECKPOINT",
            detail = utf8Prefix(tostring(reason), 240), runtimeDetail = "Purple: " .. utf8Prefix(tostring(reason), 120),
            sampledAt = os.clock(), canAct = false })
    end

    local run = { count = nil, nextCountAt = 0, lastQuestAt = -math.huge,
        questCheckedAt = 0, questGood = false, hover = {}, nextDojoAt = 0,
        claimAttempted = false, claimReply = nil, claimRetryUsed = false, completed = false,
        hopRequested = false, flightOwned = false, lastReportAt = 0 }
    local function releaseMotion()
        Bones.releaseHover(run.hover)
        Movement.cancel("PurpleP3T3") -- Không hủy tween thuộc Phase 1.
        attackCore.lockedTargets = {}
        run.flightOwned = false
    end
    local function permissionError(value)
        local text = tostring(value):lower()
        for _, term in ipairs({ "permission", "identity", "access denied", "unauthorized", "not authorized",
            "not permitted", "forbidden", "capability", "security context", "403", "401" }) do
            if text:find(term, 1, true) then return true end
        end
        return false
    end
    local function report(stage, message, blocked)
        if not available() then return end
        local q, target = readQuest()
        local row
        if q == "ELITE" and BOSSES[target] then
            local live = liveBoss(target)
            row = live and readModel(live, workspace:FindFirstChild("Enemies"), "Enemies")
                or pick(ReplicatedStorage, "ReplicatedStorage", target)
        end
        selectedModel = row and row.instance or nil
        local p = row and row.position
        local hp = row and (tostring(row.hp or "?") .. "/" .. tostring(row.maxHP or "?")) or "—"
        local goalText = goalValue and tostring(goalValue) or "chưa có mốc"
        local countText = run.count and tostring(run.count) or "?"
        cached = table.freeze({ active = true, state = blocked and "blocked" or "working", stage = stage,
            badge = blocked and "CẦN KIỂM TRA" or "ĐANG LÀM",
            detail = ("Elite %s/%s · Quest %s%s\nBoss %s · HP %s\n%s"):format(
                countText, goalText, q, target and (" / " .. target) or "",
                row and (row.name .. (row.source == "Enemies" and " [LIVE]" or " [HINT]")) or "—", hp,
                utf8Prefix(tostring(message), 140)),
            runtimeDetail = "Purple: " .. utf8Prefix(tostring(message), 105), sampledAt = os.clock(),
            count = run.count, goal = goalValue, goalFile = GOAL_FILE, quest = q, target = target,
            boss = bossView(row), plan = localPlan(q, target, row), canAct = not blocked,
            serverConnected = true, combatConnected = type(Adapters.CombatStep) == "function",
            xyz = p })
    end
    local function validActor(actor)
        return sameCheckpoint(actor) == true
    end
    local function flightPermit(actor, name)
        if not validActor(actor) then return false end
        if os.clock() >= run.questCheckedAt then
            run.questCheckedAt = os.clock() + 0.2
            local q, target = readQuest()
            run.questGood = q == "ELITE" and target == name
        end
        return run.questGood
    end
    local function readCount(actor, force)
        if not force and run.count and os.clock() < run.nextCountAt then return run.count end
        run.nextCountAt = os.clock() + 2
        local ok, value = Adapters.ReadEliteCount()
        if not validActor(actor) then return nil, "CANCELLED" end
        if not ok then
            if permissionError(value) then localError = "Quyền đọc tổng Elite bị từ chối: " .. tostring(value) end
            return nil, tostring(value)
        end
        if not integer(value, 0) then
            localError = "Tổng Elite trả dữ liệu không hợp lệ; không thay bằng 0"
            return nil, localError
        end
        if run.count and value < run.count then
            localError = "Tổng Elite giảm bất thường; không dời mốc"
            return nil, localError
        end
        run.count = value
        return value
    end
    local function continueAfterIncompleteDojo(actor, quest)
        local function valid() return validActor(actor) end
        if not valid() or not run.count or run.count < goalValue then return false end
        local previousGoal = goalValue
        local ok, value = pcall(advanceGoal, valid)
        if not valid() then return false end
        if not ok then
            goalError = tostring(value)
            report("GOAL_ERROR", goalError, true)
            return false
        end
        run.nextCountAt, run.nextDojoAt = 0, 0
        run.claimAttempted, run.claimReply, run.claimRetryUsed = false, nil, false
        run.claimSettled, run.claimError = false, nil
        report("DOJO_MORE_ELITE", ("Dojo Purple %d/%d; đã lưu mốc %d -> %d (+1), tiếp tục săn Elite")
            :format(quest.Progress, quest.Goal, previousGoal, value))
        return true
    end

    local Preparation = table.freeze({
        Step = function(actor)
            if not validActor(actor) then return false end
            local equipped, tool = Talon.equip()
            if not equipped or not tool or tool.Name ~= "Dragon Talon" or tool.Parent ~= actor.character then
                report("TALON_WAIT", "Chờ cầm Dragon Talon trước khi tiếp tục P3T3")
                return false
            end
            -- Bones.ensureBuso tự dùng worker song song; không chờ RPC trong luồng XYZ.
            Bones.ensureBuso()
            return true
        end,
    })

    local function fly(actor, name, goal, stage, initialLive)
        local function permit() return flightPermit(actor, name) end
        if not permit() or not Preparation.Step(actor) then return false end
        local offset = Vector3.new(0, HOVER_Y, 0)
        local phase, desired = stage, goal
        local hintXYZ = stage == "XYZ" and goal or (goal - offset)
        local hintHover = stage == "XYZ" and (goal + offset) or goal
        local tracked, promoted = initialLive, initialLive ~= nil
        local usingLive = false
        local nextScanAt = initialLive and (os.clock() + LIVE_SCAN_SECONDS) or 0
        local tolerance = CONFIG.hoverTolerance or 3
        local function resolve(position)
            local now = os.clock()
            local parts = tracked and targetParts(tracked, name)
            -- Chỉ quét tìm Enemies mỗi 1,5s khi cách XYZ HINT <=1000 studs.
            -- Sau khi khóa boss thật, đọc Head của chính instance đó để bám chuyển động.
            if not parts and now >= nextScanAt
                and (promoted or (actor.root.Position - hintXYZ).Magnitude <= LIVE_SCAN_DISTANCE) then
                nextScanAt = now + LIVE_SCAN_SECONDS
                tracked = liveBoss(name)
                parts = tracked and targetParts(tracked, name)
            end
            usingLive = parts ~= nil
            if parts then
                promoted = true
                desired, phase = parts.head.Position + offset, "CHASE"
            elseif not promoted and phase == "XYZ" and (position - hintXYZ).Magnitude <= tolerance then
                desired, phase = hintHover, "RISE"
            end
        end
        resolve(actor.root.Position)
        local started = Host.movement.topos(CFrame.new(desired), permit, "PurpleP3T3")
        if not started then return false end
        if started == true then
            Bones.holdAt(run.hover, CFrame.new(desired), permit)
            return permit(), desired, usingLive
        end
        run.flightOwned = true
        local lastTarget, lastPhase, lastModel = desired, phase, tracked
        local lastRetargetAt = os.clock()
        local speed = started.speed or 190
        local deadline = os.clock() + math.max(5, (actor.root.Position - desired).Magnitude / speed + 8)
        while permit() and not started.finished do
            if not Preparation.Step(actor) then break end
            local now = os.clock()
            resolve(started.proxy.Position)
            local switched = phase ~= lastPhase or tracked ~= lastModel
            local shifted = (desired - lastTarget).Magnitude > 0.75
            if switched or (shifted and now - lastRetargetAt >= 0.3) then
                local changed, reason = started.retarget(CFrame.new(desired))
                if not changed then
                    if reason then error(reason, 0) end
                    break
                end
                lastTarget, lastPhase, lastModel, lastRetargetAt = desired, phase, tracked, now
                if switched then
                    deadline = now + math.max(5, (actor.root.Position - desired).Magnitude / speed + 8)
                    if usingLive then
                        report("LIVE_REDIRECT", "Đã thấy " .. name .. "; bỏ XYZ HINT, bám Head + " .. HOVER_Y)
                    end
                end
            end
            if phase ~= "XYZ" and (actor.root.Position - desired).Magnitude <= tolerance
                and started.arrive() then
                run.flightOwned = false
                -- Bàn giao hold trong cùng lượt xử lý, không chờ thêm một lượt tween/nâng Y.
                Bones.holdAt(run.hover, CFrame.new(desired), permit)
                return permit(), desired, usingLive
            end
            if now >= deadline then break end
            if now - run.lastReportAt >= 0.5 then
                run.lastReportAt = now
                report(phase, usingLive and ("Đang bám " .. name .. " · Head + " .. HOVER_Y)
                    or ("Đang tới " .. name .. " · " .. phase .. " · quét LIVE mỗi 1,5s khi <=1000 studs"))
            end
            task.wait(0.05)
        end
        run.flightOwned = false
        if started.finished == "arrived" and permit() then
            Bones.holdAt(run.hover, CFrame.new(desired), permit)
            return permit(), desired, usingLive
        end
        Host.movement.cancel("PurpleP3T3")
        return false
    end
    local function acquireQuest(actor)
        local q, name = readQuest()
        if q == "ELITE" and BOSSES[name] then return name end
        if q == "COMPLETE" then report("WAIT_UI_UPDATE", "Quest vừa xong; chờ UI/tổng Elite cập nhật"); return nil end
        if q == "OTHER" then
            local ok, reason = invokeCommF("AbandonQuest")
            if not validActor(actor) then return nil end
            if not ok or reason == false then
                if permissionError(reason) then localError = "Quyền bỏ quest bị từ chối: " .. tostring(reason) end
                report("ABANDON_ERROR", reason, true)
                return nil
            end
            task.wait(0.35)
            if not validActor(actor) or readQuest() ~= "NONE" then
                report("WAIT_QUEST_UI", "Chưa xác minh quest cũ đã rời UI; đứng im")
                return nil
            end
        end
        if os.clock() - run.lastQuestAt < 4 then
            report("QUEST_COOLDOWN", "Chờ lượt nhận EliteHunter kế tiếp")
            return nil
        end
        run.lastQuestAt = os.clock()
        report("REQUEST_QUEST", "Gửi EliteHunter; chỉ UI đúng Elite mới mở đường bay")
        local ok, reply = Adapters.RequestEliteQuest()
        if not validActor(actor) then return nil end
        if not ok then
            if permissionError(reply) then localError = "Quyền nhận quest bị từ chối: " .. tostring(reply) end
            report("QUEST_REMOTE_ERROR", "Request lỗi/timeout: " .. tostring(reply) .. "; không hop", true)
            return nil
        end
        local deadline = os.clock() + 2.5
        repeat
            q, name = readQuest()
            if q == "ELITE" and BOSSES[name] then return name end
            if not validActor(actor) then return nil end
            task.wait(0.15)
        until os.clock() >= deadline
        q, name = readQuest()
        if q == "ELITE" and BOSSES[name] then return name end
        if not validActor(actor) then return nil end
        local noTask = type(reply) == "string"
            and reply:lower():find("i don't have anything for you right now", 1, true) ~= nil
        local why = noTask and "NPC xác nhận chưa có nhiệm vụ" or ("UI chưa xác nhận Elite (" .. q .. ")")
        releaseMotion()
        local sent, reason = Adapters.RequestHop(why)
        if sent then
            run.hopRequested = true
            report("HOP", why .. "; HopService P3T3 đã nhận yêu cầu")
        else
            if permissionError(reason) then localError = "Hop bị từ chối quyền: " .. tostring(reason) end
            report("HOP_WAIT", why .. "; HopService: " .. tostring(reason), true)
        end
        return nil
    end

    local function reconcileClaim(actor)
        local snapshot = SharedInventoryService:GetSnapshot()
        if not snapshot.valid then
            report("INVENTORY_WAIT", "Claim đã gửi; chờ snapshot inventory mới, không kết luận thiếu Purple")
            return
        end
        if (snapshot.byName["Dojo Belt (Purple)"] or 0) > 0 then
            run.completed = true
            report("PURPLE_DONE", "Inventory đã có Purple; chuyển checkpoint ngay")
            return
        end
        if run.claimReply == false and not run.claimRetryUsed and not dojoPending
            and os.clock() >= run.nextDojoAt then
            local function valid() return validActor(actor) end
            if (actor.root.Position - DOJO.Position).Magnitude > 8 then
                local reached = Host.movement.waitFor(DOJO, nil, 8,
                    function() return not valid() end, valid, "PurpleP3T3")
                if not reached or not valid() then
                    releaseMotion()
                    run.nextDojoAt = os.clock() + 3
                    report("DOJO_WAIT", "Claim bị trả false; chưa tới Dojo để xác minh lại")
                    return
                end
            end
            local ok, reply = Adapters.ReadDojoQuest(valid)
            if not valid() then return end
            if not ok then
                if permissionError(reply) then localError = "Quyền kiểm Dojo sau Claim bị từ chối: " .. tostring(reply) end
                run.nextDojoAt = os.clock() + 3
                report("CLAIM_REVIEW_WAIT", "Chưa đọc lại được Dojo Quest sau Claim false: " .. tostring(reply))
                return
            end
            local quest = type(reply) == "table" and reply.Quest
            local count = readCount(actor, true)
            if not valid() then return end
            if type(quest) == "table" and quest.BeltName == "Purple"
                and integer(quest.Progress, 0) and integer(quest.Goal, 1)
                and count and count >= goalValue then
                if quest.Progress < quest.Goal then
                    continueAfterIncompleteDojo(actor, quest)
                    return
                end
                run.claimRetryUsed, run.claimAttempted, run.claimReply = true, false, nil
                run.nextDojoAt = os.clock() + 1
                report("CLAIM_RETRY_READY", "Server đã trả false nhưng Dojo vẫn báo đủ; cho đúng một lượt claim lại")
                return
            end
            run.nextDojoAt = os.clock() + 4
            report("CLAIM_REVIEW_WAIT", "Claim false; Dojo chưa xác nhận đủ Purple, giữ mốc và chờ", true)
            return
        end
        report("CLAIM_UNCONFIRMED", run.claimSettled
            and ("Claim đã trả nhưng inventory chưa có Purple; " .. tostring(run.claimError or "không phát lại lệnh không rõ kết quả"))
            or "Claim còn đang xử lý; tiếp tục quan sát inventory, không gửi chồng", true)
    end

    local function claimGoal(actor)
        if run.claimAttempted then reconcileClaim(actor); return end
        if run.nextDojoAt and os.clock() < run.nextDojoAt then
            report("DOJO_WAIT", "Chờ lượt kiểm Dojo/claim kế tiếp")
            return
        end
        releaseMotion()
        local function valid() return validActor(actor) end
        report("DOJO_TRAVEL", "Đủ tổng Elite thật; tween trở về Dojo")
        if not valid() then return end
        if (actor.root.Position - DOJO.Position).Magnitude > 8 then
            local reached = Host.movement.waitFor(DOJO, nil, 8, function()
                if not valid() then return true end
                if os.clock() - run.lastReportAt >= 0.5 then
                    run.lastReportAt = os.clock()
                    report("DOJO_TRAVEL", "Đang tween về Dojo để claim Purple")
                end
                return false
            end, valid, "PurpleP3T3")
            if not reached or not valid() then
                releaseMotion()
                if valid() then report("DOJO_WAIT", "Chưa tới Dojo; không gửi lệnh claim", true) end
                run.nextDojoAt = os.clock() + 2
                return
            end
        end
        if (actor.root.Position - DOJO.Position).Magnitude > 8 then
            report("DOJO_WAIT", "Vị trí Dojo chưa xác nhận; đứng chờ", true)
            return
        end
        local ok, reply = Adapters.ReadDojoQuest(valid)
        if not valid() then return end
        if not ok then
            if permissionError(reply) then localError = "Quyền đọc Dojo quest bị từ chối: " .. tostring(reply) end
            report("DOJO_QUEST_ERROR", "Chưa đọc được nhiệm vụ Dojo: " .. tostring(reply), true)
            run.nextDojoAt = os.clock() + 3
            return
        end
        local quest = type(reply) == "table" and reply.Quest
        if type(quest) ~= "table" or quest.BeltName ~= "Purple"
            or not integer(quest.Progress, 0) or not integer(quest.Goal, 1) then
            run.nextDojoAt = os.clock() + 4
            report("DOJO_QUEST_WAIT", "Dojo chưa xác nhận đúng Quest Purple/Progress/Goal; chưa claim", true)
            return
        end
        if quest.Progress < quest.Goal then
            continueAfterIncompleteDojo(actor, quest)
            return
        end
        local count, why = readCount(actor, true)
        if not count or not valid() then
            report("COUNT_WAIT", "Chưa xác nhận lại tổng Elite trước Claim: " .. tostring(why), true)
            run.nextDojoAt = os.clock() + 2
            return
        end
        if count < goalValue then return end
        local snapshot = SharedInventoryService:GetSnapshot()
        if not snapshot.valid then
            report("INVENTORY_WAIT", "Inventory chưa xác nhận trước Claim; đứng chờ", true)
            run.nextDojoAt = os.clock() + 2
            return
        end
        if (snapshot.byName["Dojo Belt (Purple)"] or 0) > 0 then
            run.completed = true
            report("PURPLE_DONE", "Inventory đã có Purple; chuyển checkpoint ngay")
            return
        end
        report("CLAIM", "Dojo đủ Progress/Goal, chuẩn bị gửi ClaimQuest Purple")
        local sent, response, dispatched = Adapters.ClaimPurple(valid, function(ok, result, issued)
            if issued then
                run.claimSettled = true
                if ok and result == false then run.claimReply = false else run.claimReply = nil end
                run.claimError = not ok and tostring(result) or nil
            elseif run.claimAttempted then
                run.claimAttempted = false -- Lượt chờ timeout nhưng callback xác nhận chưa gửi thật.
            end
        end)
        if not dispatched and response ~= "DOJO_PENDING" then
            if permissionError(response) then localError = "Quyền claim Dojo bị từ chối: " .. tostring(response) end
            run.nextDojoAt = os.clock() + 3
            report("CLAIM_NOT_SENT", "Claim chưa phát lệnh; chờ Dojo sẵn sàng: " .. tostring(response), true)
            return
        end
        run.claimAttempted = true -- Kể cả timeout chưa rõ: không gửi lặp lời gọi có thể đang treo.
        local deadline = os.clock() + 5
        repeat
            local fresh = SharedInventoryService:GetSnapshot()
            if fresh.valid and (fresh.byName["Dojo Belt (Purple)"] or 0) > 0 then
                run.completed = true
                report("PURPLE_DONE", "Inventory đã xuất hiện Purple; chuyển checkpoint ngay")
                return
            end
            if not available() then return end
            report("VERIFY_BELT", "Claim đã phát hoặc đang chờ; kiểm Purple trong inventory tối đa 5 giây")
            task.wait(0.1)
        until os.clock() >= deadline
        reconcileClaim(actor)
    end

    local function cycle()
        local actor, why = checkpoint()
        if not actor then
            releaseMotion()
            selectedModel = nil
            cached = waitSnapshot(why)
            return
        end
        if localError or goalError then
            releaseMotion()
            cached = waitSnapshot((goalError or localError) .. "; lỗi được giữ trong phiên, không tự thử lại.",
                goalError and "GOAL_ERROR" or "PURPLE_ERROR", true)
            return
        end
        if run.completed then
            report("PURPLE_DONE", "Đã có Purple; checkpoint inventory quyết định bước kế tiếp")
            return
        end
        local valid = function() return validActor(actor) end
        if inSubmergedRegion(actor.root.Position) then
            releaseMotion()
            cached = waitSnapshot("Đang rời Submerged trước nhiệm vụ Purple", "EXIT_SUBMERGED")
            local outside, exitReason = SubmergedExit:EnsureOutside(valid, "PurpleP3T3")
            if not outside then cached = waitSnapshot("Chờ thoát Submerged: " .. tostring(exitReason), "EXIT_SUBMERGED"); return end
            report("EXIT_SUBMERGED", "Đã quan sát ở ngoài; đọc lại actor/checkpoint lượt kế tiếp")
            return
        end
        if not goalLoaded then
            local ok, value = pcall(ensureGoal, nil, valid) -- Đọc file trước; mốc đã lưu không cộng lại.
            if not valid() then return end
            if not ok then goalError = tostring(value); cached = waitSnapshot(goalError, "GOAL_ERROR", true); return end
        end
        -- Không đi Dojo đầu phiên: lấy tổng Elite thật để dùng/tạo mốc tài khoản.
        local count, countReason = readCount(actor, false)
        if not valid() then return end
        if count == nil then
            report("COUNT_WAIT", "Chưa đọc được tổng Elite thật: " .. tostring(countReason), localError ~= nil)
            return
        end
        if goalValue == nil then
            local ok, value = pcall(ensureGoal, count, valid)
            if not valid() then return end
            if not ok then
                goalError = tostring(value) -- Ghi/readback lỗi: giữ nguyên file, không tạo mốc giả.
                cached = waitSnapshot(goalError, "GOAL_ERROR", true)
                return
            end
        end
        if not goalValue then report("GOAL_WAIT", "Chưa có mốc Elite +3 đã lưu", true); return end
        if count >= goalValue then claimGoal(actor); return end
        if run.claimAttempted then
            report("CLAIM_UNCONFIRMED", "Claim đã gửi nhưng Progress lại dưới mốc; chờ đối chiếu, không săn/hop", true)
            return
        end
        if run.hopRequested then
            report("HOP", "HopService đã nhận lượt tìm Elite; giữ nguyên mốc " .. goalValue)
            return
        end
        local name = acquireQuest(actor)
        if not name or not valid() then return end
        run.questGood, run.questCheckedAt = false, 0
        if not flightPermit(actor, name) then return end
        local model = liveBoss(name)
        local row = model and readModel(model, workspace:FindFirstChild("Enemies"), "Enemies")
            or pick(ReplicatedStorage, "ReplicatedStorage", name)
        if not row or not validPosition(row.position) then
            report("WAIT_MATCHING_XYZ", "Quest " .. name .. " đúng nhưng chưa đọc được XYZ; đứng chờ")
            return
        end
        selectedModel = row.instance
        local raw = row.position
        local reached, hintHover, arrivedLive = fly(actor, name, raw, "XYZ", model)
        if not reached then releaseMotion(); return end
        report(arrivedLive and "HOVER_LIVE" or "HOVER", arrivedLive
            and ("Đã bám " .. name .. " tại Head + " .. HOVER_Y .. "; chuyển sang combat")
            or ("Đã tới XYZ, nâng Y; chờ " .. name .. " xuất hiện trong Enemies"))
        local observedModel, lastHP, lastDecreaseAt, attacks = nil, nil, nil, 0
        local lastLiveAt = 0
        while flightPermit(actor, name) do
            Preparation.Step(actor)
            local live = liveBoss(name)
            local parts = live and targetParts(live, name)
            if parts then
                if observedModel ~= live then
                    observedModel, lastHP, lastDecreaseAt, attacks = live, parts.humanoid.Health, os.clock(), 0
                elseif lastHP and parts.humanoid.Health < lastHP - 0.01 then
                    lastDecreaseAt = os.clock()
                end
                lastHP = parts.humanoid.Health
                local aim = parts.head.Position + Vector3.new(0, HOVER_Y, 0)
                local gap = (actor.root.Position - aim).Magnitude
                if gap > 15 then
                    Bones.releaseHover(run.hover)
                    if not fly(actor, name, aim, "CHASE", live) then break end
                else
                    local permit = function() return flightPermit(actor, name) end
                    local ready = Bones.holdAt(run.hover, CFrame.new(aim), permit)
                    if ready and (actor.root.Position - parts.root.Position).Magnitude <= (CONFIG.combatRange or 65) then
                        local now = os.clock()
                        local sent, reason = Adapters.CombatStep(actor, live, parts, permit)
                        if sent then
                            if attacks == 0 then lastDecreaseAt = now end
                            attacks = attacks + 1
                            report("COMBAT_UNVERIFIED", "Đã gửi hit " .. name .. "; chờ HP/Progress thật")
                        elseif reason == "HOVER_NOT_READY" then
                            report("CHASE", "Đuổi theo " .. name)
                        elseif reason == "CANCELLED" or reason == "QUEST_CHANGED"
                            or reason == "TARGET_UNLOADED" or reason == "BLOCKED" then
                            break
                        elseif reason ~= "COOLDOWN" and reason ~= "BUSO_NOT_READY" and reason ~= "NOT_READY" then
                            localError = permissionError(reason) and "Combat bị từ chối quyền" or ("Combat: " .. tostring(reason))
                            report("COMBAT_ERROR", localError, true)
                            break
                        end
                        if attacks > 0 and os.clock() - lastDecreaseAt > 12 then
                            localError = "HP " .. name .. " không giảm sau 12 giây; dừng, không tính kill"
                            report("NO_DAMAGE", localError, true)
                            break
                        end
                    end
                end
            else
                observedModel, lastHP, attacks = nil, nil, 0
                local hint = pick(ReplicatedStorage, "ReplicatedStorage", name)
                if hint and validPosition(hint.position) then
                    hintHover = hint.position + Vector3.new(0, HOVER_Y, 0)
                end
                if (actor.root.Position - hintHover).Magnitude > 15 then
                    Bones.releaseHover(run.hover)
                    if not fly(actor, name, hintHover, "RISE") then break end
                else
                    Bones.holdAt(run.hover, CFrame.new(hintHover), function() return flightPermit(actor, name) end)
                end
                if os.clock() - lastLiveAt >= 0.5 then
                    lastLiveAt = os.clock()
                    report("WAIT_LIVE", "Đã tới XYZ, đang hover; chờ " .. name .. " hiện trong Enemies")
                end
            end
            task.wait(0.08)
        end
        releaseMotion()
        run.nextCountAt = 0
        if not valid() or localError then return end
        local latest, reason = readCount(actor, true)
        if latest and latest >= goalValue then
            report("GOAL_READY", "Tổng Elite thật đã đủ mốc; lượt kế về Dojo claim")
        else
            report("CHECK_PROGRESS", latest and ("Elite thật " .. latest .. "/" .. goalValue .. "; tiếp tục vòng săn")
                or ("Chưa đọc lại được tổng Elite: " .. tostring(reason)))
        end
    end

    local api = {}
    function api:Start()
        if running or destroyed then return end
        running = true
        task.spawn(function()
            while available() do
                cycleActive = true
                local ok, err = pcall(cycle)
                cycleActive = false
                if not ok and available() then
                    localError = tostring(err) -- Không đổi quyền, không thử đường đọc khác.
                    releaseMotion()
                    selectedModel = nil
                    cached = waitSnapshot(localError .. "; lỗi được giữ trong phiên, không tự thử lại.", "LOCAL_ERROR", true)
                end
                task.wait(POLL_SECONDS)
            end
            running = false -- Chỉ thả drain sau khi worker/IO thật đã trả.
        end)
    end
    function api:GetSnapshot()
        -- Getter cache-only: không đọc file/UI/module, không khởi tạo worker hoặc RPC.
        if not available() then return waitSnapshot("Purple host không còn hoạt động") end
        if os.clock() - cached.sampledAt > SNAPSHOT_SECONDS then
            if dojoPending then return waitSnapshot("Đang chờ Dojo RPC thật trả lời; không gửi chồng", "DOJO_RPC_PENDING") end
            if remoteInFlight then return waitSnapshot("Đang chờ CommF_ thật trả lời; không gửi chồng", "ELITE_RPC_PENDING") end
            return waitSnapshot("Chờ mẫu Purple mới; không giữ HP/XYZ cũ")
        end
        return cached
    end
    function api:HasPending() return running or ioPending or dojoPending end
    function api:HasPendingAction() return cycleActive or ioPending or dojoPending end
    function api:Destroy()
        destroyed = true
        releaseMotion() -- Chỉ hủy movement/hover có owner PurpleP3T3.
        selectedModel = nil
        questRoutes = { at = 0, labels = {} }
        -- Không xóa running/ioPending/dojoPending giả khi lời gọi thật chưa kết thúc.
    end
    return table.freeze(api)
end

-- [09D] WHITE P2T1 — DOJO -> SUBMERGED -> 30 LOCAL -> DOJO/CLAIM -----------
-- Dùng host/Movement/Talon/Inventory hiện có; không tạo lease hoặc GUI thứ hai.
local function createWhiteLocalService(Host)
    local OWNER, BELT = "WhiteP2T1", "Dojo Belt (White)"
    local DOJO = CFrame.new(5865.6083984375, 1208.3153076171875, 875.4540405273438)
    local ENTER = CFrame.new(-16269.4082, 23.9799957, 1371.66235,
        -0.999388933, 0, -0.0349550731, 0, 1, 0, 0.0349550731, 0, -0.999388933)
    local CENTER = SUBMERGED_CENTER -- Dùng chung một ranh giới với mọi phase.
    local HINT = CFrame.new(9557.5849609375, -1928.0404052734, 9859.1826171875)
    local running, destroyed, rpcPending, active, epoch = false, false, false, false, 0
    local rpcStartedAt, rpcStage -- UI observes elapsed time; an InvokeServer still running is never cancelled by a timer.
    local blockedReason, observedDeaths, activateCalls, trip = nil, 0, 0, 0
    local tripReadyForClaim = false -- Chỉ bật sau 30 local; phải ra đảo và về Dojo mới claim.
    local ledger, hover = {}, {}
    -- HostDrain sống qua reexecute: một Claim mỗi mốc chuyến mới, không lặp lệnh mơ hồ.
    local claimLedger = HostDrain.whiteP2T1Claim
    if claimLedger == nil then
        claimLedger = { issued = false, result = nil, falseCount = 0, sentAt = 0,
            completedTrips = 0, attemptedTrip = -1 }
        HostDrain.whiteP2T1Claim = claimLedger
    elseif type(claimLedger) ~= "table" or type(claimLedger.issued) ~= "boolean"
        or (claimLedger.result ~= nil and type(claimLedger.result) ~= "boolean")
        or type(claimLedger.falseCount) ~= "number" or claimLedger.falseCount < 0
        or claimLedger.falseCount > 1000000 or claimLedger.falseCount ~= math.floor(claimLedger.falseCount)
        or type(claimLedger.sentAt) ~= "number" or claimLedger.sentAt < 0
        or claimLedger.sentAt ~= claimLedger.sentAt then
        blockedReason = "WHITE_CLAIM_LEDGER_UNCERTIFIED: không tự gửi ClaimQuest"
    else
        -- Ledger bản cũ: một Claim đã phát chiếm chuyến 0; không claim lại sau reexecute.
        if claimLedger.completedTrips == nil and claimLedger.attemptedTrip == nil then
            claimLedger.completedTrips = 0
            claimLedger.attemptedTrip = claimLedger.issued and 0 or -1
        end
        if type(claimLedger.completedTrips) ~= "number" or claimLedger.completedTrips < 0
            or claimLedger.completedTrips > 1000000
            or claimLedger.completedTrips ~= math.floor(claimLedger.completedTrips)
            or type(claimLedger.attemptedTrip) ~= "number" or claimLedger.attemptedTrip < -1
            or claimLedger.attemptedTrip > claimLedger.completedTrips
            or claimLedger.attemptedTrip ~= math.floor(claimLedger.attemptedTrip) then
            blockedReason = "WHITE_CLAIM_LEDGER_UNCERTIFIED: không tự gửi ClaimQuest"
        end
    end
    local cached = table.freeze({ state = "wait", badge = "CHỜ CHECKPOINT", stage = "WAIT_CHECKPOINT",
        detail = "White P2T1: chờ Phase 1 và inventory.", runtimeDetail = "White: chờ checkpoint",
        observed = 0, trip = 0, sampledAt = os.clock() })
    local function retryable()
        if not blockedReason or HostDrain.blockedReason or type(claimLedger) ~= "table" then return false end
        return blockedReason:find("NO_GRAND_LIVE", 1, true) ~= nil
            or blockedReason:find("NO_DAMAGE_UNVERIFIED", 1, true) ~= nil
            or blockedReason:find("TOOL_DISABLED_TIMEOUT", 1, true) ~= nil
            or blockedReason:find("BUSO_NOT_GRANTED", 1, true) ~= nil
    end

    local function report(stage, state, detail)
        local badge = state == "done" and "DONE" or (state == "blocked" and "CẦN KIỂM TRA"
            or (state == "working" and "WORKING" or "WAIT"))
        local text = tostring(detail or "")
        cached = table.freeze({ state = state, badge = badge, stage = stage,
            detail = ("White P2T1 · chuyến %d · %d/30 chết local\n%s"):format(trip, observedDeaths, text),
            runtimeDetail = ("White %s · %d/30 local · Tool Activate %d. %s"):format(stage, observedDeaths, activateCalls, text),
            observed = observedDeaths, trip = trip, retryable = state == "blocked" and retryable(),
            sampledAt = os.clock() })
    end
    local function available()
        return not destroyed and alive and currentHostDrain() and Host.gui.Parent == playerGui
    end
    local function inventory()
        return SharedInventoryService:GetSnapshot() -- Cache-only; không IO trong UI/checkpoint.
    end
    local function whiteOwned(snapshot)
        return snapshot and snapshot.valid and (snapshot.byName[BELT] or 0) > 0
    end
    local function taskReady()
        if not available() or blockedReason or not Host.baseReady() or not BeltHost.phase1Allowed()
            or SeaDetector.read().number ~= 3 or currentTeamName() ~= CONFIG.team then return false end
        local snapshot = inventory()
        if not snapshot.valid or whiteOwned(snapshot) then return false end
        local route = DojoBeltProgress:Resolve(snapshot)
        return route.valid and route.highest == 0 and route.phase == 2 and route.task == 1
    end
    local function actorNow()
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        if not character or not character:IsDescendantOf(workspace)
            or not root or not root:IsA("BasePart") or root.Parent ~= character
            or not humanoid or humanoid.Parent ~= character or humanoid.Health <= 0 then return nil end
        return { character = character, root = root, humanoid = humanoid }
    end
    local function sameActor(a, b)
        return a and b and a.character == b.character and a.root == b.root and a.humanoid == b.humanoid
    end
    local function locked(actor)
        if not actor or actor.character:FindFirstChild("AntiMover") then return true end
        local ok, tagged = pcall(function() return CollectionService:HasTag(actor.character, "Teleporting") end)
        return not ok or tagged == true
    end
    local function validActor(actor)
        return active and taskReady() and sameActor(actor, actorNow()) and not locked(actor)
    end
    local function inside(actor)
        return inSubmergedRegion(actor.root.Position)
    end
    local function permissionError(value)
        local text = tostring(value):lower()
        for _, term in ipairs({ "permission", "identity", "security", "access denied",
            "unauthorized", "not authorized", "forbidden", "capability" }) do
            if text:find(term, 1, true) then return true end
        end
        return false
    end
    local function releaseMotion()
        Bones.releaseHover(hover)
        Bones.releaseMobs()
        attackCore.lockedTargets = {}
        Movement.cancel(OWNER) -- Chỉ hủy tween thuộc White; không chạm Purple/Phase 1.
    end
    local function disconnectLedger()
        for _, entry in pairs(ledger) do
            for _, connection in ipairs(entry.connections) do connection:Disconnect() end
        end
        ledger = {}
    end
    local function moveTo(actor, target, stage)
        if not validActor(actor) then return false, "ACTOR_OR_CHECKPOINT_LOST" end
        if (actor.root.Position - target.Position).Magnitude <= 8 then return true end
        releaseMotion()
        report(stage, "working", "Đang tween tới điểm xác nhận (≤8 studs).")
        local permit = function() return validActor(actor) end
        local ok, reached = pcall(Movement.waitFor, target, nil, 8,
            function() return not permit() end, permit, OWNER)
        if not ok then return false, "MOVEMENT_ERROR: " .. tostring(reached) end
        return reached and permit() and (actor.root.Position - target.Position).Magnitude <= 8,
            reached and "ACTOR_OR_CHECKPOINT_LOST" or "MOVE_NOT_CONFIRMED"
    end
    local function waitRegion(wantInside, seconds)
        local deadline, previous = os.clock() + seconds, nil
        while active and taskReady() and os.clock() < deadline do
            local actor = actorNow()
            if actor and not locked(actor) and inside(actor) == wantInside then
                if sameActor(actor, previous) then return actor end
                previous = actor
            else
                previous = nil
            end
            task.wait(0.2)
        end
        return nil
    end
    local function untilRegion(wantInside, stage)
        local actor = waitRegion(wantInside, 5)
        while not actor and active and taskReady() do
            report(stage, "wait", "Remote đã gửi nhưng chưa thấy vùng đổi; không gửi lại lệnh có kết quả mơ hồ.")
            actor = waitRegion(wantInside, 5)
        end
        return actor
    end
    local function remote(name, args, permit, stage, onDispatch)
        if rpcPending or remoteInFlight or busoBusy then return false, "RPC_PENDING" end
        local okGuard, allowed = pcall(permit)
        if not okGuard or allowed ~= true then return false, "PRECONDITION_LOST" end
        local modules = ReplicatedStorage:FindFirstChild("Modules")
        local net = modules and modules:FindFirstChild("Net")
        local rf = net and net:FindFirstChild(name)
        if not rf or not rf:IsA("RemoteFunction") then return false, name .. "_MISSING" end
        okGuard, allowed = pcall(permit) -- Reread ngay trước dispatch, kể cả sau lookup.
        if not okGuard or allowed ~= true then return false, "PRECONDITION_LOST" end
        if onDispatch then
            local reserved, result = pcall(onDispatch)
            if not reserved or result == false then return false, "CLAIM_RESERVE_FAILED" end
        end
        rpcPending, rpcStartedAt, rpcStage = true, os.clock(), stage
        report(stage, "working", name .. " đang chờ InvokeServer thật trả lời; không gửi chồng.")
        local ok, reply = pcall(function() return rf:InvokeServer(table.unpack(args, 1, args.n)) end)
        rpcPending, rpcStartedAt, rpcStage = false, nil, nil -- Chỉ thả khi lời gọi thật trả; timeout không hủy RPC.
        if not ok and permissionError(reply) then
            blockedReason = "ACCESS_DENIED: " .. tostring(reply)
            HostDrain.blockedReason = HostDrain.blockedReason or blockedReason
            report("BLOCKED", "blocked", blockedReason)
        end
        if not ok then return false, tostring(reply) end
        if reply == false then return false, false end -- Server từ chối rõ ràng.
        -- Transport có thể đổi actor/vùng trước khi RPC trả; caller phải xác nhận trạng thái mới.
        return true, reply
    end
    local function atDock(actor, dock, wantInside)
        return validActor(actor) and inside(actor) == wantInside
            and (actor.root.Position - dock.Position).Magnitude <= 8
    end
    local function atDojo(actor)
        return validActor(actor) and not inside(actor) and (actor.root.Position - DOJO.Position).Magnitude <= 8
    end
    local function requestQuest(actor)
        local ok, reply = remote("RF/InteractDragonQuest",
            table.pack({ NPC = "Dojo Trainer", Command = "RequestQuest" }),
            function() return atDojo(actor) end, "DOJO_REQUEST_QUEST")
        if not ok then
            if reply == false then return nil, "DOJO_REQUEST_REJECTED", true end -- Server từ chối rõ; không coi như thiếu Goal.
            return nil, "DOJO_REQUEST_ERROR: " .. tostring(reply), true
        end
        local quest = type(reply) == "table" and reply.Quest or nil
        if type(quest) == "table" and quest.BeltName ~= nil and quest.BeltName ~= "White" then
            return nil, "DOJO_OTHER_BELT: " .. tostring(quest.BeltName), true
        end
        local progress = type(quest) == "table" and tonumber(quest.Progress)
        local goal = type(quest) == "table" and tonumber(quest.Goal)
        if type(quest) ~= "table" or quest.BeltName ~= "White"
            or not progress or progress ~= progress or progress < 0 or progress > 9007199254740991
            or not goal or goal ~= goal or goal < 1 or goal > 9007199254740991 then
            return nil, "DOJO_GOAL_UNAVAILABLE", false -- Có thể farm, nhưng không Claim khi chưa có Goal White hợp lệ.
        end
        return { BeltName = "White", Progress = progress, Goal = goal }
    end
    local function exitSubmerged(actor)
        if not validActor(actor) then return nil, "ACTOR_OR_CHECKPOINT_LOST" end
        report("EXIT_DOCK", "working", "Qua cổng thoát chung: bến ra → Hydra Town → xác nhận ngoài Submerged.")
        local outside, reason = SubmergedExit:EnsureOutside(function()
            return validActor(actor)
        end, OWNER)
        if not outside then return nil, reason end
        report("EXIT_CONFIRMED", "working", "Đã quan sát ngoài Submerged; chưa suy ra vị trí Hydra Town.")
        return outside
    end
    local function enterSubmerged(actor)
        local reached, why = moveTo(actor, ENTER, "ENTER_DOCK")
        if not reached then return nil, why end
        local ok, reply = remote("RF/SubmarineWorkerSpeak", table.pack("TravelToSubmergedIsland"),
            function() return atDock(actor, ENTER, false) end, "ENTER_RPC")
        if not ok then return nil, reply end
        local submerged = untilRegion(true, "ENTER_UNCONFIRMED")
        if not submerged then return nil, "ACTOR_OR_CHECKPOINT_LOST_AFTER_ENTER" end
        report("SUBMERGED", "working", "Đã quan sát nhân vật trong vùng; tìm Grand Devotee live.")
        return submerged
    end
    local function grandParts(mob, enemies)
        if not mob or not enemies or mob.Parent ~= enemies or not mob:IsA("Model") then return nil end
        if mob.Name ~= "Grand Devotee" and not mob.Name:match("^Grand Devotee%s*%[Lv%.?%s*%d+%]$") then return nil end
        if Players:GetPlayerFromCharacter(mob) then return nil end
        local humanoid = mob:FindFirstChildOfClass("Humanoid")
        local root = mob:FindFirstChild("HumanoidRootPart")
        local head = mob:FindFirstChild("Head")
        if not humanoid or humanoid.Parent ~= mob or humanoid.Health <= 0
            or not root or not root:IsA("BasePart") or root.Parent ~= mob
            or not head or not head:IsA("BasePart") or head.Parent ~= mob then return nil end
        if (root.Position - CENTER).Magnitude > 3000 then return nil end
        return { humanoid = humanoid, root = root, head = head }
    end
    local function grandRoot(mob)
        local enemies = workspace:FindFirstChild("Enemies")
        local parts = grandParts(mob, enemies)
        return parts and parts.root
    end
    local function watchGrand(mob, parts, enemies, actor)
        if ledger[mob] then return end
        local entry = { humanoid = parts.humanoid, seenPositive = true, activatedTalon = false,
            counted = false, connections = {} }
        ledger[mob] = entry
        local function observe(hp)
            if entry.counted or not validActor(actor) or mob.Parent ~= enemies
                or entry.humanoid.Parent ~= mob then return end
            if hp > 0 then entry.seenPositive = true; return end
            if entry.seenPositive and entry.activatedTalon and entry.humanoid.Health <= 0 then
                entry.counted = true
                observedDeaths = observedDeaths + 1
                for _, connection in ipairs(entry.connections) do connection:Disconnect() end
                entry.connections = {}
                if observedDeaths >= 30 then releaseMotion() end
            end
        end
        entry.connections[1] = parts.humanoid.HealthChanged:Connect(observe)
        entry.connections[2] = parts.humanoid.Died:Connect(function() observe(parts.humanoid.Health) end)
        observe(parts.humanoid.Health)
    end
    local function grandMobs(actor, enemies)
        local mobs, nearest, distance = {}, nil, math.huge
        if not enemies then return mobs, nil end
        for _, mob in ipairs(enemies:GetChildren()) do
            local parts = grandParts(mob, enemies)
            if parts then
                watchGrand(mob, parts, enemies, actor)
                mobs[#mobs + 1] = mob
                local gap = (parts.root.Position - actor.root.Position).Magnitude
                if gap < distance then nearest, distance = mob, gap end
            end
        end
        return mobs, nearest
    end
    local function farm(actor)
        observedDeaths, activateCalls = 0, 0
        disconnectLedger()
        local hintDone, noMobSince = false, os.clock()
        local target, lastHP, damageAt, firstHitAt, cooldownAt, busoAt = nil, nil, nil, nil, nil, nil
        while validActor(actor) and inside(actor) and observedDeaths < 30 do
            local enemies = workspace:FindFirstChild("Enemies")
            local mobs, nearest = grandMobs(actor, enemies)
            local current = target and grandParts(target, enemies) and target or nearest
            if not current then
                target, lastHP, damageAt, firstHitAt, cooldownAt, busoAt = nil, nil, nil, nil, nil, nil
                releaseMotion()
                if not hintDone then
                    hintDone = true
                    report("HINT_UNVERIFIED", "working", "Không thấy Grand live; đến hint chưa xác minh.")
                    local reached = moveTo(actor, HINT, "HINT_UNVERIFIED")
                    if not reached and validActor(actor) then error("GRAND_HINT_NOT_REACHED", 0) end
                end
                local elapsed = os.clock() - noMobSince
                if elapsed >= 45 then error("NO_GRAND_LIVE: chưa xác nhận spawn/stream, dừng an toàn", 0) end
                report("WAIT_GRAND_LIVE", "wait", "Chờ Grand Devotee Model sống trong Enemies.")
                task.wait(0.25)
            else
                noMobSince = os.clock()
                local parts = grandParts(current, enemies)
                if current ~= target then
                    target, lastHP, damageAt, firstHitAt, cooldownAt, busoAt =
                        current, parts and parts.humanoid.Health or nil, os.clock(), nil, nil, nil
                elseif parts then
                    local hp = parts.humanoid.Health
                    if lastHP and hp < lastHP - 0.5 then damageAt = os.clock() end
                    lastHP = hp
                end
                if parts then Bones.groupMobs(mobs, current, grandRoot) end
                local goal = parts and (parts.root.Position + (CONFIG.combatOffset or Vector3.new(0, 12, 0)))
                if goal and (actor.root.Position - goal).Magnitude > 15 then
                    Bones.releaseHover(hover)
                    report("APPROACH", "working", "Grand live; áp sát trên đầu mục tiêu.")
                    local reached = moveTo(actor, CFrame.new(goal), "APPROACH")
                    if not reached and validActor(actor) then error("APPROACH_NOT_CONFIRMED", 0) end
                elseif parts then
                    local permit = function() return validActor(actor) and inside(actor) end
                    local hovering = Bones.holdAt(hover, CFrame.new(goal), permit)
                    if hovering then
                        local equipped, tool = Talon.equip()
                        if not equipped or not tool or tool.Parent ~= actor.character then
                            error("TALON_NOT_EQUIPPED", 0)
                        end
                        if not Bones.hasBuso() then
                            busoAt = busoAt or os.clock()
                            Bones.ensureBuso() -- Dùng CommF_ lock đang có; không đổi identity/permission.
                            if os.clock() - busoAt > 15 then error("BUSO_NOT_GRANTED", 0) end
                            report("BUSO_WAIT", "wait", "Chờ HasBuso sau yêu cầu Buso.")
                        elseif not tool.Enabled then
                            cooldownAt = cooldownAt or os.clock()
                            if os.clock() - cooldownAt > 12 then error("TOOL_DISABLED_TIMEOUT", 0) end
                        elseif os.clock() - (hover.lastAttackAt or -math.huge) >= (CONFIG.fastAttackCooldown or 0.08) then
                            cooldownAt = nil
                            if (actor.root.Position - parts.root.Position).Magnitude <= (CONFIG.combatRange or 65) then
                                local entry = ledger[current]
                                local tracked = entry and entry.humanoid == parts.humanoid
                                if tracked then entry.activatedTalon = true end
                                local sent = Bones.fastAttack(mobs, tool, current, grandRoot)
                                if not sent then
                                    if tracked then entry.activatedTalon = false end
                                else
                                    local attackAt = os.clock()
                                    lastAttackAt = attackAt
                                    hover.lastAttackAt, activateCalls = attackAt, activateCalls + 1
                                    -- Đánh dấu trước khi gửi hit để không bỏ lỡ death event cùng frame; server/HP vẫn quyết định.
                                    firstHitAt = firstHitAt or attackAt
                                    damageAt = damageAt or firstHitAt
                                end
                            end
                        end
                        if firstHitAt and os.clock() - damageAt > 12 then
                            error("NO_DAMAGE_UNVERIFIED: đã Activate nhưng HP target không giảm", 0)
                        end
                        report("FARM_LOCAL", "working", ("Grand live=%d; local death chỉ là tín hiệu về Dojo."):format(#mobs))
                    end
                    task.wait(0.08)
                end
            end
        end
        releaseMotion()
        disconnectLedger()
        if observedDeaths < 30 then return false, "ACTOR_LEFT_OR_CHECKPOINT_LOST" end
        report("LOCAL_30_UNVERIFIED", "working", "Đã quan sát 30 Model distinct HP>0→0; chưa chứng minh server credit.")
        return true
    end
    local function claimWhite(actor, quest)
        local snapshot = inventory()
        if whiteOwned(snapshot) then return true end
        if not validActor(actor) then return false, "ACTOR_OR_CHECKPOINT_LOST_DURING_CLAIM" end
        if not quest or quest.BeltName ~= "White" or quest.Progress < quest.Goal then
            return false, "WHITE_GOAL_NOT_MET" -- Không claim từ mốc chết local.
        end
        if claimLedger.issued and claimLedger.result == nil then
            report("CLAIM_UNCONFIRMED", "wait", "Claim trước còn mơ hồ; không gửi lệnh mới.")
            return "MORE_PENDING_CLAIM"
        end
        if claimLedger.attemptedTrip >= claimLedger.completedTrips then
            return "MORE" -- Lượt này đã Claim; phải hoàn thành chuyến 30 mới trước lượt kế.
        end
        report("CLAIM", "working", ("Goal White %.0f/%.0f; thử ClaimQuest một lần tại Dojo.")
            :format(quest.Progress, quest.Goal))
        local ok, reply = remote("RF/InteractDragonQuest",
            table.pack({ NPC = "Dojo Trainer", Command = "ClaimQuest" }),
            function() return atDojo(actor) end, "CLAIM_RPC", function()
                claimLedger.issued, claimLedger.result = true, nil
                claimLedger.attemptedTrip = claimLedger.completedTrips -- Tombstone trước dispatch, một lần/chuyến.
                claimLedger.sentAt = tick() -- Reexecute không tự phát lại Claim cũ.
            end)
        if reply == false then
            claimLedger.result = false -- Server từ chối rõ: chỉ thử lại sau một chuyến 30 mới.
            claimLedger.falseCount = math.min(1000000, claimLedger.falseCount + 1)
            report("CLAIM_REJECTED", "wait", "Server trả false; chưa có White Belt, làm chuyến tiếp.")
            return "MORE"
        end
        if not ok then return false, tostring(reply) end -- Kết quả mơ hồ vẫn giữ tombstone.
        claimLedger.result = true -- Reply không phải bằng chứng sở hữu belt.
        local deadline = os.clock() + 5
        while active and available() and os.clock() < deadline do
            local fresh = inventory()
            if whiteOwned(fresh) and fresh.sampledAt > claimLedger.sentAt then return true end
            if not validActor(actor) then break end
            task.wait(0.25)
        end
        report("CLAIM_UNCONFIRMED", "wait", "Claim đã trả nhưng inventory chưa có White; làm tiếp, không tự gửi Claim trùng.")
        return "MORE_PENDING_CLAIM"
    end
    local function cycle()
        local actor = actorNow()
        if not actor or not validActor(actor) then return end
        if inside(actor) then
            report("RECOVER_EXIT", "working", "Đang ở Submerged; rời đảo bằng cổng chung trước khi về Dojo.")
            local outside, why = exitSubmerged(actor)
            if not outside then error(tostring(why), 0) end
            actor = outside
        elseif HostDrain.submergedExit and HostDrain.submergedExit.issued then
            -- Kể cả teleport vừa đổi actor: xác nhận hai mẫu ở ngoài rồi mới đi chuyến mới.
            local outside, why = SubmergedExit:EnsureOutside(function() return validActor(actor) end, OWNER)
            if not outside then error(tostring(why), 0) end
            actor = outside
        end
        local reached, why = moveTo(actor, DOJO, "DOJO_TRAVEL")
        if not reached then error(tostring(why), 0) end
        local quest, goalReason, cannotProceed = requestQuest(actor)
        if not validActor(actor) then return end
        if cannotProceed then
            report("DOJO_REQUEST_WAIT", "wait", tostring(goalReason) .. "; không đoán sai belt/không đổi quyền.")
            task.wait(2)
            return
        end
        if whiteOwned(inventory()) then return end
        local canClaim = quest and quest.Progress >= quest.Goal
            and claimLedger.attemptedTrip < claimLedger.completedTrips
            and (not claimLedger.issued or claimLedger.result ~= nil)
        if canClaim then
            local claimed, claimReason = claimWhite(actor, quest)
            if claimed == false then error(tostring(claimReason), 0) end
            tripReadyForClaim = false
            if claimed == true then return end
            report("DOJO_MORE", "wait", "Chưa có White Belt; cần chuyến 30 mới trước lượt Claim kế.")
            return
        end
        if not quest and tripReadyForClaim then
            report("DOJO_GOAL_UNAVAILABLE", "wait", tostring(goalReason)
                .. "; đã làm 30 local, chờ RequestQuest trả Goal White để xét Claim.")
            task.wait(2)
            return
        end
        if quest then
            report("DOJO_GOAL", "working", ("Quest White %.0f/%.0f; chưa có belt, đi làm nhiệm vụ.")
                :format(quest.Progress, quest.Goal))
        else
            report("DOJO_GOAL_UNAVAILABLE", "wait", tostring(goalReason)
                .. "; chưa có Goal để claim; làm chuyến 30 rồi đọc lại tại Dojo.")
        end
        if claimLedger.issued and claimLedger.result == nil then
            report("CLAIM_UNCONFIRMED", "wait", "Claim trước chưa rõ kết quả; vẫn làm nhiệm vụ, không gửi lệnh mơ hồ.")
        end
        tripReadyForClaim = false
        trip = trip + 1
        local submerged, entryReason = enterSubmerged(actor)
        if not submerged then error(tostring(entryReason), 0) end
        local farmed, farmReason = farm(submerged)
        if not farmed then error(tostring(farmReason), 0) end
        tripReadyForClaim = true -- Mốc local chỉ cho phép quay Dojo; Goal server mới cho phép Claim.
        claimLedger.completedTrips = math.min(1000000, claimLedger.completedTrips + 1)
        local outside, exitReason = exitSubmerged(submerged)
        if not outside then error(tostring(exitReason), 0) end
        report("RETURN_DOJO", "working", "Đã ra ngoài Submerged; về Dojo đọc Goal White, đủ mới Claim.")
    end
    local api = {}
    function api:Start()
        if running or destroyed then return end
        running = true
        task.spawn(function()
            while available() do
                local snapshot = inventory()
                if whiteOwned(snapshot) then
                    releaseMotion()
                    disconnectLedger()
                    report("DONE", "done", "Inventory có Dojo Belt (White); P2T1 hoàn tất.")
                elseif blockedReason then
                    report("BLOCKED", "blocked", blockedReason)
                elseif not snapshot.valid then
                    report("WAIT_INVENTORY", snapshot.blocked and "blocked" or "wait",
                        tostring(snapshot.reason or "Chờ inventory mới"))
                elseif not taskReady() then
                    report("WAIT_CHECKPOINT", "wait", "Chờ Phase 1, Sea 3, team, actor và route White P2T1.")
                else
                    active = true
                    local ok, problem = pcall(cycle)
                    active = false
                    releaseMotion()
                    disconnectLedger()
                    if not ok and available() and not blockedReason then
                        local why = tostring(problem)
                        if permissionError(why) or why:find("NO_DAMAGE_UNVERIFIED", 1, true)
                            or why:find("NO_GRAND_LIVE", 1, true)
                            or why:find("TOOL_DISABLED_TIMEOUT", 1, true)
                            or why:find("BUSO_NOT_GRANTED", 1, true)
                            or why:find("CLAIM_REJECTED_TWICE", 1, true) then
                            blockedReason = why
                            report("BLOCKED", "blocked", why)
                        else
                            report("RETRY", "wait", why .. "; kiểm lại checkpoint trước lượt sau.")
                        end
                    end
                end
                task.wait(0.5)
            end
            running = false -- Worker/RPC thật mới thả HostDrain.
        end)
    end
    function api:GetSnapshot()
        if whiteOwned(inventory()) then
            return table.freeze({ state = "done", badge = "DONE", stage = "DONE", observed = observedDeaths,
                trip = trip, detail = "White Belt đã có trong inventory; P2T1 DONE.",
                runtimeDetail = "White P2T1: inventory xác nhận Dojo Belt (White).", sampledAt = os.clock() })
        end
        if rpcPending and rpcStartedAt and os.clock() - rpcStartedAt >= CONFIG.remoteTimeout then
            local seconds = math.floor(os.clock() - rpcStartedAt)
            local detail = ("%s chưa trả sau %ds; không thể hủy InvokeServer đang chạy. Chờ server trả lời; không reload hoặc gửi RPC trùng.")
                :format(rpcStage or "RPC", seconds)
            return table.freeze({ state = "wait", badge = "WAIT", stage = "RPC_STILL_PENDING",
                observed = observedDeaths, trip = trip,
                detail = ("White P2T1 · chuyến %d · %d/30 chết local\n%s"):format(trip, observedDeaths, detail),
                runtimeDetail = ("White RPC_STILL_PENDING · %d/30 local · %s"):format(observedDeaths, detail),
                sampledAt = os.clock() })
        end
        return cached
    end
    function api:HasPending() return running or rpcPending end
    function api:Busy() return active or rpcPending end -- Cho worker phase khác tránh đụng Movement/RPC.
    function api:Retry()
        if destroyed or active or rpcPending or not retryable() then return false end
        -- Retry chỉ cho lỗi môi trường tạm thời; không xóa permission/claim tombstone.
        blockedReason = nil
        report("RETRY_READY", "wait", "Đã xác nhận thử lại; kiểm Dojo từ đầu, không gửi Claim cũ.")
        return true
    end
    function api:PauseActor()
        active = false -- Respawn ngắt lượt đang làm; worker sẽ đọc lại quest ở Dojo.
        releaseMotion()
        disconnectLedger()
        if not tripReadyForClaim then observedDeaths = 0 end -- Chỉ giữ mốc 30 đã hoàn tất trước teleport.
        -- 30 local đã hoàn tất thì giữ ý định kiểm Goal tại Dojo; server vẫn quyết định claim.
    end
    function api:Destroy()
        destroyed, active, epoch = true, false, epoch + 1
        releaseMotion()
        disconnectLedger()
        -- Không xóa running/rpcPending giả khi lời gọi thật chưa trả.
    end
    return table.freeze(api)
end

-- [09E] YELLOW P2T2 — LIVE SEA EVENTS / RECOVERY / DANGER 6
-- Inline-only Yellow P2T2 service. No GUI, global registry, loader or automatic start.
-- Reviewed movement/whole-boat/combat source: Yellow_SeaEvent_Standalone_Test.lua v0.4.
-- Insertion scope: after the host's CONFIG, Movement, HostDrain, Buso, inventory and Dojo services.
local function createYellowLocalService(Host)
    local MainCONFIG = CONFIG -- Capture host aliases BEFORE the intentionally private controller names.
    local Player, PlayerGui = player, playerGui
    local OWNER, BELT = "YellowP2T2", "Dojo Belt (Yellow)"
    local DOJO = CFrame.new(5865.6083984375, 1208.3153076171875, 875.4540405273438)
    local Services = {
        Players = game:GetService("Players"), ReplicatedStorage = game:GetService("ReplicatedStorage"),
        TweenService = game:GetService("TweenService"), RunService = game:GetService("RunService"),
        CollectionService = game:GetService("CollectionService"),
    }
    local CONFIG = {
        BoatType = "PirateBrigade", BoatShop = CFrame.new(-16204.0810546875, 9.0863618850708, 479.2259521484375),
        SeaDirectionTarget = Vector3.new(-32975.9921875, 0, 25963.7109375), TestDistance = 1200,
        MaxSegments = 28, LocalGoal = 10, TargetRadius = 500, AttackRange = 26, CombatRange = 65,
        AttackGap = 0.08, ToolName = "Dragon Talon", AutoBuso = true, BusoGap = 3,
        EventSeconds = 110, ChaseSeconds = 35, NoDamageSeconds = 12, CombatWaitSeconds = 8,
        ShipSpeed = 250, FaceTravelDirection = true, ZeroOwnedAssemblyVelocity = true,
        CorrectionDistance = 35, ReleaseSeconds = 0.8, ReleaseTolerance = 20, SeatCharacterTolerance = 15,
        ShipMaxSeconds = 180, CharacterSpeed = 150, CharacterMaxSeconds = 360,
        CharacterSettleSeconds = 0.65, CharacterReleaseSeconds = 0.35,
        noclipDuringTween = true, ShipNoclip = true, TickSeconds = 0.1,
        RemoteTimeout = 15, BuyGap = 15, SpawnSeconds = 15, NearbyBoatRadius = 1600,
        MaxTrackedParts = 600, SampleSeconds = 0.4, MaxSamples = 20, MaxLogs = 50,
        FollowSeconds = 0.12, FollowHysteresis = 2,
    }
    local Movement, Boat, Combat, Event, Broker, Flow, Danger = {}, {}, {}, {}, {}, {}, {}
    local Gate = HostDrain.yellowP2T2
    local function finiteInteger(value, minimum, maximum)
        return type(value) == "number" and value == value and value >= minimum and value <= maximum and value % 1 == 0
    end
    local uncertified
    if Gate == nil then
        Gate = { version = 1, needsFresh = false, freshAfterRPC = false, obsolete = {}, lastBuyAt = -math.huge,
            localDeaths = 0, returnCheckpoint = false, trip = 0,
            claim = { issued = false, result = nil, completedTrips = 0, attemptedTrip = -1 } }
        HostDrain.yellowP2T2 = Gate
    elseif type(Gate) ~= "table" or Gate.version ~= 1 or type(Gate.needsFresh) ~= "boolean"
        or type(Gate.obsolete) ~= "table" or type(Gate.claim) ~= "table"
        or type(Gate.freshAfterRPC) ~= "boolean" or type(Gate.claim.issued) ~= "boolean"
        or (Gate.claim.result ~= nil and type(Gate.claim.result) ~= "boolean")
        or not finiteInteger(Gate.claim.completedTrips, 0, 1000000)
        or not finiteInteger(Gate.claim.attemptedTrip, -1, Gate.claim.completedTrips)
        or not finiteInteger(Gate.localDeaths, 0, 1000000) or not finiteInteger(Gate.trip, 0, 1000000)
        or (Gate.nativeJob ~= nil and (type(Gate.nativeJob) ~= "table" or type(Gate.nativeJob.done) ~= "boolean"))
        or (Gate.buy ~= nil and (type(Gate.buy) ~= "table" or type(Gate.buy.issued) ~= "boolean"
            or type(Gate.buy.before) ~= "table" or (Gate.buy.result ~= nil and type(Gate.buy.result) ~= "boolean"))) then
        uncertified = "YELLOW_LEDGER_UNCERTIFIED: do not replace unknown side-effect records"
        Gate = { version = 1, needsFresh = true, obsolete = {}, claim = {}, localDeaths = 0, trip = 0 }
    end
    if uncertified then HostDrain.blockedReason = HostDrain.blockedReason or uncertified end
    local Session = {
        generation = 0, running = false, workerAlive = false, destroyed = false, busy = false, prepCount = 0,
        born = os.clock(), logs = {}, connections = {}, actorConnections = {}, character = nil,
        movement = nil, ship = nil, target = nil, lockedTarget = nil, seen = {}, confirmations = Gate.localDeaths or 0,
        attempts = 0, attacks = 0, segments = 0, phase = "WAIT_CHECKPOINT", taskText = "Waiting for Yellow P2T2 admission",
    }
    Gate.current = Session
    local cached = table.freeze({ state = "wait", badge = "WAIT", stage = "WAIT_CHECKPOINT",
        detail = "Yellow P2T2: waiting for host checkpoint.", runtimeDetail = "Yellow: waiting checkpoint",
        observed = Gate.localDeaths or 0, trip = Gate.trip or 0, sampledAt = os.clock() })
    function Session.clean(value, limit)
        local text = tostring(value or ""):gsub("[%c]", " "):gsub("%s+", " ")
        return text:sub(1, limit or 260)
    end
    function Session.isPermission(value)
        if type(value) == "table" then
            for _, key in ipairs({ "Error", "Message", "Code", "Status" }) do
                if type(value[key]) == "string" and Session.isPermission(value[key]) then return true end
            end
            return false
        end
        local text = tostring(value or ""):lower()
        for _, word in ipairs({ "permission", "identity", "security", "access denied", "unauthorized",
            "not authorized", "not permitted", "capability", "forbidden" }) do
            if text:find(word, 1, true) then return true end
        end
        return false
    end
    function Session.log(level, code, text)
        Session.logs[#Session.logs + 1] = level .. " " .. code .. " " .. Session.clean(text)
        if #Session.logs > CONFIG.MaxLogs then table.remove(Session.logs, 1) end
    end
    local function report(stage, state, detail)
        Session.phase, Session.taskText = stage, tostring(detail or "")
        cached = table.freeze({ state = state, badge = state == "done" and "DONE" or (state == "blocked" and "BLOCKED"
            or (state == "working" and "WORKING" or "WAIT")), stage = stage,
            detail = ("Yellow P2T2 · trip %d · %d/%d local deaths\n%s"):format(Gate.trip or 0, Gate.localDeaths or 0, CONFIG.LocalGoal, tostring(detail or "")),
            runtimeDetail = ("Yellow %s · %d/%d local · %s"):format(stage, Gate.localDeaths or 0, CONFIG.LocalGoal, tostring(detail or "")),
            observed = Gate.localDeaths or 0, trip = Gate.trip or 0, attacks = Session.attacks,
            needsFreshBoat = Gate.needsFresh, retryable = false, sampledAt = os.clock() })
    end
    function Session.setPhase(stage, text) report(stage, "working", text) end
    local function available()
        return not Session.destroyed and alive and BeltHost.alive() and Host.gui and Host.gui.Parent == PlayerGui
            and Gate.current == Session
    end
    local function inventory() return SharedInventoryService:GetSnapshot() end
    local function owned(snapshot)
        return snapshot and snapshot.valid and type(snapshot.byName) == "table" and (snapshot.byName[BELT] or 0) > 0
    end
    local function taskReady()
        if not available() or Gate.permission or Gate.movementCleanupError or HostDrain.blockedReason
            or not Host.baseReady() or not BeltHost.phase1Allowed() or SeaDetector.read().number ~= 3
            or not Player.Team or Player.Team.Name ~= MainCONFIG.team then return false end
        local snapshot = inventory()
        if not snapshot.valid or owned(snapshot) then return false end
        local route = DojoBeltProgress:Resolve(snapshot)
        return route.valid and route.highest == 1 and route.phase == 2 and route.task == 2
    end
    function Session.getCharacter()
        local char = Player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not char or not char:IsDescendantOf(workspace) or not hum or hum.Parent ~= char or hum.Health <= 0
            or not root or not root:IsA("BasePart") or root.Parent ~= char then return nil, nil, nil end
        return char, hum, root
    end
    function Session.active(run)
        if not Session.running or Session.generation ~= run or not taskReady() then return false end
        local char, hum, root = Session.getCharacter()
        return char ~= nil and char == Session.character and hum == Session.humanoid and root == Session.root
    end
    function Session.sleep(run, seconds)
        local deadline = os.clock() + math.max(0, seconds)
        while Session.active(run) and os.clock() < deadline do task.wait(math.min(0.1, math.max(0, deadline - os.clock()))) end
        return Session.active(run)
    end
    function Session.motionAllowed(run, target)
        if not Session.active(run) or (Host.otherMotion and Host.otherMotion()) then return false end
        local char, _, root = Session.getCharacter()
        if not char or typeof(target) ~= "CFrame" or inSubmergedRegion(root.Position)
            or inSubmergedRegion(target.Position) then return false end
        return SubmergedExit:MayTween(target, OWNER)
        -- Deliberately NO rpcPending/remoteInFlight/busoBusy predicate here: async Buso must not cancel chase.
    end
    function Session.latchPermission(value)
        if not Session.isPermission(value) then return false end
        Gate.permission = Gate.permission or Session.clean(value)
        HostDrain.blockedReason = HostDrain.blockedReason or ("E_YELLOW_PERMISSION: " .. Gate.permission)
        Session.running, Session.busy = false, false
        Session.generation = Session.generation + 1
        if Movement.cancel then Movement.cancel() end
        if Boat.release then Boat.release("permission") end
        report("BLOCKED", "blocked", HostDrain.blockedReason)
        return true
    end
    function Session.stop(reason)
        Session.running, Session.busy = false, false
        Session.generation = Session.generation + 1
        if Movement.cancel then Movement.cancel() end
        if Boat.release then Boat.release("cancelled") end
        -- Native calls/claim and buy tombstones are never cleared by cancellation.
        report("WAIT_RECOVERY", "wait", reason or "Actor paused; waiting for a fresh checkpoint")
    end
    function Session.fail(code, text)
        if Session.latchPermission(text) then return end
        Session.stop(tostring(code) .. ": " .. Session.clean(text))
    end

    -- All Yellow RemoteFunctions share this ONE local gate and the host's true native-call lock.
    -- A timeout is presentation only. Native completion is the only writer of job.done/lock release.
    function Broker.dispatch(run, remoteKind, args, guard, stage, ledger)
        if Gate.nativeJob and not Gate.nativeJob.done then return nil, "RPC_PENDING" end
        if remoteInFlight or busoBusy then return nil, "RPC_BUSY" end
        if not Session.active(run) then return nil, "CANCELLED" end
        local job = { at = os.clock(), done = false, dispatched = false, stage = stage, actor = Session.character,
            humanoid = Session.humanoid, root = Session.root }
        Gate.nativeJob = job
        Session.prepCount = Session.prepCount + 1
        task.spawn(function()
            local prepOK, prepError = pcall(function()
                if not Session.active(run) or not guard() then job.code = "PRECONDITION_LOST"; return end
                local rf
                if remoteKind == "CommF_" then
                    local remotes = Services.ReplicatedStorage:FindFirstChild("Remotes")
                    rf = remotes and remotes:FindFirstChild("CommF_")
                else
                    local modules = Services.ReplicatedStorage:FindFirstChild("Modules")
                    local net = modules and modules:FindFirstChild("Net")
                    rf = net and net:FindFirstChild("RF/InteractDragonQuest")
                end
                if not rf or not rf:IsA("RemoteFunction") then job.code = "REMOTE_MISSING"; return end
                local guardedChar = Session.getCharacter()
                if not guardedChar or guardedChar:FindFirstChild("AntiMover") then job.code = "GAME_MOVEMENT_LOCK"; return end
                local tagOK, tagged = pcall(function() return Services.CollectionService:HasTag(guardedChar, "Teleporting") end)
                if not tagOK then Session.latchPermission(tagged); job.code = "TAG_READ_ERROR"; return end
                if tagged then job.code = "GAME_MOVEMENT_LOCK"; return end
                -- No yield between this final permission/actor/location/shared-lock check and dispatch.
                if not Session.active(run) or Gate.permission or HostDrain.blockedReason
                    or remoteInFlight or busoBusy or not guard() then job.code = "PRECONDITION_LOST"; return end
                if ledger then
                    if ledger.issued then job.code = "SIDE_EFFECT_ALREADY_ISSUED"; return end
                    ledger.issued, ledger.result, ledger.actor, ledger.sentAt = true, nil, Session.character, os.clock()
                    if stage == "CLAIM_RPC" then ledger.attemptedTrip = ledger.completedTrips end
                end
                job.dispatched, remoteInFlight = true, true
                if stage == "BUY_RPC" then Gate.lastBuyAt = os.clock() end
                local ok, result = pcall(function() return rf:InvokeServer(table.unpack(args, 1, args.n)) end)
                -- Only the actual InvokeServer return releases the shared lock, even after Destroy/timeout.
                remoteInFlight = false
                job.ok, job.result, job.returnedAt = ok, result, os.clock()
                Session.latchPermission(result)
                if ledger then
                    ledger.returnedAt = job.returnedAt
                    if ok and result == false then ledger.result = false
                    elseif ok and result ~= nil and not (type(result) == "table" and result.Error) then ledger.result = true end
                    -- nil/error is ambiguous and deliberately retains issued=true,result=nil forever.
                end
            end)
            if not prepOK then
                job.ok, job.result, job.code = false, prepError, "PREPARE_ERROR"
                Session.latchPermission(prepError)
            end
            job.done = true -- Never reached while the native call is still pending.
            Session.prepCount = math.max(0, Session.prepCount - 1)
        end)
        return job
    end
    function Broker.await(run, job)
        if not job then return false, "RPC_BUSY" end
        while Session.active(run) and not job.done do
            if os.clock() - job.at >= CONFIG.RemoteTimeout then
                report("RPC_STILL_PENDING", "wait", job.stage .. " has not returned; retaining native-call lock, no duplicate send")
            end
            task.wait(0.1)
        end
        if not job.done then return false, "RPC_PENDING" end
        if Gate.permission then return false, "E_PERMISSION" end
        if not job.dispatched then return false, job.code or "NOT_DISPATCHED" end
        if not job.ok then return false, "RPC_AMBIGUOUS: " .. Session.clean(job.result) end
        if job.result == false then return false, false end
        return true, job.result
    end

    -- Exact fresh read-only CompassDanger6 numeric source; no coordinate inference or cached six.
    function Danger.read()
        local char, hum, root = Session.getCharacter()
        if not char or not hum or not root then return nil, "CHARACTER_NOT_ALIVE" end
        local gui = Player:FindFirstChildOfClass("PlayerGui")
        local node = gui
        for _, name in ipairs({ "HUDRoot", "Root", "HUD", "CoreSafeArea", "Compass", "Dial", "Danger", "Level", "Number" }) do
            node = node and node:FindFirstChild(name)
        end
        if not node or not (node:IsA("TextLabel") or node:IsA("TextButton")) then return nil, "EXACT_NUMBER_PATH_MISSING" end
        local ancestor = node
        while ancestor and ancestor ~= gui do
            if (ancestor:IsA("GuiObject") and not ancestor.Visible) or (ancestor:IsA("ScreenGui") and not ancestor.Enabled)
                or (ancestor:IsA("CanvasGroup") and ancestor.GroupTransparency >= 1) then return nil, "NUMBER_NOT_VISIBLE" end
            ancestor = ancestor.Parent
        end
        if ancestor ~= gui or node.TextTransparency >= 1 then return nil, "NUMBER_NOT_VISIBLE" end
        local text = node.Text:gsub("<.->", ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
        local raw = text:match("^(%d+)$") or text:match("^lv[%.%s:]*(%d+)$")
            or text:match("^level[%.%s:]*(%d+)$") or text:match("^danger%s*level[%.%s:]*(%d+)$")
        local n = raw and tonumber(raw)
        if n and n % 1 == 0 and n >= 0 and n <= 6 then return n, "LIVE_HUD_NUMBER" end
        return nil, "NUMBER_TEXT_UNKNOWN"
    end

    do
        local SPEED = 150
        local active, serial = nil, 0
        local function distance(target)
            local character = Player.Character
            local root = character and character:FindFirstChild("HumanoidRootPart")
            return root and (root.Position - target.Position).Magnitude or math.huge
        end
        local function locked(character)
            if not character then return true, "character missing" end
            if character:FindFirstChild("AntiMover") then return true, "AntiMover" end
            local ok, tagged = pcall(function() return Services.CollectionService:HasTag(character, "Teleporting") end)
            if not ok then
                if Session.isPermission(tagged) then Session.latchPermission(tagged) end
                return true, "Không đọc được Teleporting tag: " .. Session.clean(tagged), true
            end
            return tagged == true, tagged == true and "Teleporting" or nil
        end
        local function velocity(root, value)
            if not root or not root.Parent then return end
            root.AssemblyLinearVelocity = value
            root.AssemblyAngularVelocity = Vector3.zero
        end
        local function noclipPart(data, part)
            if not part:IsA("BasePart") then return end
            if data.collisionOriginal[part] == nil then
                data.collisionOriginal[part] = part.CanCollide -- Preserve original false as well as true.
            end
            if part.CanCollide then part.CanCollide = false end
        end
        local function applyNoclip(data)
            if not CONFIG.noclipDuringTween then return end
            for _, part in ipairs(data.character:GetDescendants()) do noclipPart(data, part) end
        end
        local function rememberError(data, label, err)
            local text = label .. ": " .. Session.clean(err)
            data.error = data.error or text
            Session.log("WARN", "MOVEMENT_RESOURCE", text)
            if Session.isPermission(err) then Session.latchPermission(err) end
        end
        local function restorePart(data, part, original)
            local ok, err = pcall(function() part.CanCollide = original end) -- Also restore temporarily unparented parts.
            if ok then data.collisionOriginal[part] = nil else rememberError(data, "restore collision", err) end
            return ok
        end
        local function restoreNoclip(data)
            local allRestored = true
            for part, original in pairs(data.collisionOriginal) do
                if not restorePart(data, part, original) then allRestored = false end
            end
            return allRestored
        end
        local function cleanup(data, outcome)
            if not data or data.finished then return end
            data.finished = outcome or "cancelled"
            if active == data then active = nil end
            if Session.movement == data then Session.movement = nil end
            local clean = true
            local function attempt(label, callback)
                local ok, err = pcall(callback)
                if not ok then clean = false; rememberError(data, label, err) end
            end
            if data.step then attempt("disconnect physics", function() data.step:Disconnect() end) end
            if data.characterConnection then attempt("disconnect character", function() data.characterConnection:Disconnect() end) end
            if data.noclipConnection then attempt("disconnect descendant", function() data.noclipConnection:Disconnect() end) end
            if data.removingConnection then attempt("disconnect removing", function() data.removingConnection:Disconnect() end) end
            if data.tween then
                attempt("cancel tween", function() data.tween:Cancel() end)
                attempt("destroy tween", function() data.tween:Destroy() end)
            end
            if data.proxy then attempt("destroy proxy", function() data.proxy:Destroy() end) end
            if data.stabilizer then attempt("destroy stabilizer", function() data.stabilizer:Destroy() end) end
            if data.humanoid and data.oldAutoRotate ~= nil then
                attempt("restore AutoRotate", function() data.humanoid.AutoRotate = data.oldAutoRotate end)
            end
            -- Restore resources/collisions regardless, but never zero an actor now owned by foreign motion or a different life.
            local liveCharacter, liveHumanoid, liveRoot = Session.getCharacter()
            if data.root and data.root.Parent and data.humanoid and data.humanoid.Parent
                and liveCharacter == data.character and liveHumanoid == data.humanoid and liveRoot == data.root
                and not (Host.otherMotion and Host.otherMotion()) and not inSubmergedRegion(data.root.Position)
                and data.humanoid.SeatPart == nil and not data.locked and not locked(data.character) then
                attempt("release velocity", function() velocity(data.root, Vector3.zero) end)
            end
            if not restoreNoclip(data) then clean = false end
            Session.lastMovement = { outcome = data.finished, error = data.error, restored = clean }
            Session.log(clean and "INFO" or "ERROR", "MOVEMENT_END", data.finished .. "; collision/resource cleanup=" .. tostring(clean))
            if not clean then
                Gate.movementCleanupError = data.error or "Không hoàn tất cleanup movement"
                Gate.movementCleanupState = data -- Retain unfinished release records; never silently discard them.
            end
        end
        function Movement.cancel()
            serial = serial + 1
            cleanup(active, "cancelled")
        end
        function Movement.isMoving() return active ~= nil and not active.finished end
        local function sameLiveActor(data)
            local character, humanoid, root = Session.getCharacter()
            return character == data.character and humanoid == data.humanoid and root == data.root
        end
        function Movement.isHolding(run)
            return active ~= nil and not active.finished and active.run == run and active.holdAtTarget
                and active.phase == "hold" and not active.locked and Session.active(run)
                and sameLiveActor(active) and not active.root.Anchored and not locked(active.character)
                and Movement.detached(active.character, active.humanoid, active.root, active.departedSeat)
        end
        function Movement.cancelHold(run)
            if active and active.run == run and active.holdAtTarget then Movement.cancel() end
        end
        function Movement.topos(target, run, holdAtTarget, departedSeat)
            if not Session.motionAllowed(run, target) then return nil, "foreign-motion-or-region" end
            if Gate.movementCleanupError then return nil, "cleanup-error", Gate.movementCleanupError end
            local character, humanoid, root = Session.getCharacter()
            if not character or character ~= Session.character then return nil, "character-lost" end
            if not Movement.detached(character, humanoid, root, departedSeat) then return nil, "unexpected-seat" end
            if root.Anchored then return nil, "movement-locked", "HumanoidRootPart đang Anchored" end
            local isLocked, lockReason = locked(character)
            if isLocked then return nil, "movement-locked", lockReason end
            Movement.cancel()
            if Gate.movementCleanupError then return nil, "cleanup-error", Gate.movementCleanupError end
            if not Session.active(run) then return nil, "cancelled" end
            if holdAtTarget then
                local detached, reason = Movement.detached(character, humanoid, root, departedSeat)
                if not detached then return nil, "unexpected-seat", reason end
            elseif distance(target) <= 3 then return true end
            local id, now = serial, os.clock()
            local data = {
                root = root, humanoid = humanoid, character = character, target = target, run = run,
                oldAutoRotate = humanoid.AutoRotate, lastApplied = root.Position,
                phase = "travel", phaseAt = now, quietAt = now, best = distance(target),
                lastProgress = now, locked = false, collisionOriginal = {}, at = now,
                holdAtTarget = holdAtTarget == true, departedSeat = departedSeat,
                holdUntil = holdAtTarget and (now + (CONFIG.EventSeconds or 110) + (CONFIG.ChaseSeconds or 35)) or nil,
            }
            active, Session.movement = data, data -- Own every resource before construction can fail.
            local function launchTween()
                local remaining = (data.proxy.Position - target.Position).Magnitude
                if data.tween then
                    data.tween:Cancel(); data.tween:Destroy()
                    data.tween = nil
                end
                if remaining <= 1.5 then data.proxy.CFrame = target; return end
                data.tween = Services.TweenService:Create(data.proxy,
                    TweenInfo.new(math.clamp(remaining / SPEED, 0.05, 600), Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
                    { CFrame = target })
                data.tween:Play()
            end
            if data.holdAtTarget then
                data.retarget = function(goal)
                    if serial ~= id or active ~= data or data.finished or not Session.active(run)
                        or not sameLiveActor(data) or Player.Character ~= character or root.Anchored or data.locked or locked(character)
                        or not Movement.detached(character, humanoid, root, data.departedSeat) then return false end
                    if typeof(goal) ~= "CFrame" then return false end
                    if not Session.motionAllowed(run, goal) then return false end
                    if (goal.Position - target.Position).Magnitude <= CONFIG.FollowHysteresis then return true end
                    target, data.target = goal, goal
                    local now = os.clock()
                    data.phase, data.phaseAt, data.quietAt = "travel", now, now
                    data.best, data.lastProgress = (data.proxy.Position - goal.Position).Magnitude, now
                    -- Cùng proxy/BV/ledger; không cleanup giữa lần tiếp cận và lần đánh.
                    launchTween()
                    return true
                end
            end
            local function step(dt)
                if serial ~= id or active ~= data or data.finished then return end
                if not Session.active(run) or Player.Character ~= character then cleanup(data, "cancelled"); return end
                if not Session.motionAllowed(run, target) then cleanup(data, "foreign-motion-or-region"); return end
                if not root.Parent or not data.proxy.Parent or humanoid.Health <= 0 then cleanup(data, "character-lost"); return end
                if data.holdAtTarget and not sameLiveActor(data) then cleanup(data, "character-lost"); return end
                if root.Anchored then cleanup(data, "movement-locked"); return end
                if humanoid.SeatPart ~= nil then
                    -- Boarding may naturally seat local near the destination; never drag a seated vehicle.
                    cleanup(data, not data.holdAtTarget and distance(target) <= (data.tolerance or 3) and "arrived" or "unexpected-seat")
                    return
                end
                local t = os.clock()
                local isNowLocked, why, lockReadFailed = locked(character)
                if lockReadFailed then
                    rememberError(data, "movement lock read", why)
                    cleanup(data, "movement-locked"); return
                end
                if isNowLocked then
                    if not data.locked then
                        data.locked, data.lockReason = true, why
                        if data.tween then data.tween:Cancel() end
                        data.stabilizer.Parent = nil
                        if not restoreNoclip(data) then cleanup(data, "cleanup-error"); return end
                        Session.log("INFO", "MOVEMENT_PAUSE", why or "game movement lock")
                    end
                    return -- No root/velocity/collision forcing while AntiMover/Teleporting is present.
                end
                if data.locked then
                    if data.phase ~= "travel" then cleanup(data, "movement-locked"); return end
                    data.locked, data.lockReason = false, nil
                    data.stabilizer.Parent = root
                    data.proxy.CFrame = CFrame.new(root.Position) * (target - target.Position)
                    data.lastApplied, data.best, data.lastProgress = root.Position, distance(target), t
                    launchTween()
                end
                if data.holdAtTarget and data.airGuard then
                    local guardOK, airAllowed = pcall(data.airGuard)
                    if not guardOK then
                        if Session.isPermission(airAllowed) then Session.latchPermission(airAllowed) end
                        airAllowed = false
                    end
                    if airAllowed ~= true then
                        data.airGuard, data.guardLost = nil, true
                        local fallback = data.airFallback and data.airFallback()
                        if typeof(fallback) ~= "CFrame" or not data.retarget(fallback) then cleanup(data, "avoid-return-required"); return end
                        -- Loss/unknown live six changes the SAME lease to controlled descent before another ascent write.
                    end
                end
                if data.holdAtTarget then
                    if os.clock() >= data.holdUntil then cleanup(data, "timeout"); return end
                    if not Movement.detached(character, humanoid, root, data.departedSeat) then cleanup(data, "unexpected-seat"); return end
                    if (root.Position - data.lastApplied).Magnitude > CONFIG.CorrectionDistance then cleanup(data, "release-fail"); return end
                end
                if not Movement.detached(character, humanoid, root, data.departedSeat) then cleanup(data, "unexpected-seat"); return end
                if data.phase ~= "release" then applyNoclip(data) end
                local serverPos, proxyPos = root.Position, data.proxy.Position
                if not Session.motionAllowed(run, data.proxy.CFrame) then cleanup(data, "interpolated-region-fence"); return end
                -- Unlike the original's shared write prefix, release really relinquishes root writes.
                if data.phase == "release" then
                    if (serverPos - target.Position).Magnitude > 7 then cleanup(data, "release-fail")
                    elseif t - data.phaseAt >= CONFIG.CharacterReleaseSeconds then cleanup(data, "arrived") end
                    return
                end
                local remaining = (proxyPos - target.Position).Magnitude
                local delta = math.clamp(dt or 0.016, 0.001, 0.1)
                local motion = (proxyPos - data.lastApplied) / delta
                if motion.Magnitude > SPEED * 1.03 then motion = motion.Unit * (SPEED * 1.03) end
                data.stabilizer.Velocity = data.phase == "travel" and motion or Vector3.zero
                root.CFrame = CFrame.new(proxyPos) * (target - target.Position)
                velocity(root, motion)
                data.lastApplied = proxyPos
                if data.phase == "travel" then
                    if remaining <= 1.5 then
                        data.phase, data.phaseAt, data.quietAt = "settle", t, t
                        if data.tween then data.tween:Cancel() end
                        data.proxy.CFrame, root.CFrame = target, target
                        velocity(root, Vector3.zero)
                    elseif remaining < data.best - 2 then data.best, data.lastProgress = remaining, t
                    elseif t - data.lastProgress > 10 then cleanup(data, "stuck") end
                elseif data.phase == "settle" then
                    data.proxy.CFrame, root.CFrame = target, target
                    velocity(root, Vector3.zero)
                    if (serverPos - target.Position).Magnitude > 4 then data.quietAt = t end
                    if t - data.phaseAt >= CONFIG.CharacterSettleSeconds and t - data.quietAt >= 0.35 then
                        if data.holdAtTarget then
                            data.phase, data.phaseAt = "hold", t
                            Session.log("INFO", "MOVEMENT_HOLD", "Đã tới điểm Sea Event; giữ actor lease cho tới khi kết thúc lượt đánh")
                        else
                            data.phase, data.phaseAt = "release", t
                            -- Restore physical support before dropping the stabilizer; do not fall through the floor in release.
                            if not restoreNoclip(data) then cleanup(data, "cleanup-error"); return end
                            data.stabilizer.Parent = nil
                        end
                    end
                end
            end
            local ok, err = pcall(function()
                local proxy = Instance.new("Part")
                data.proxy = proxy
                proxy.Name, proxy.Anchored = "KaitunMoveProxy", true
                proxy.CanCollide, proxy.CanQuery, proxy.CanTouch = false, false, false
                proxy.Transparency, proxy.Size = 1, Vector3.new(1, 1, 1)
                proxy.CFrame, proxy.Parent = root.CFrame, workspace
                local stabilizer = Instance.new("BodyVelocity")
                data.stabilizer = stabilizer
                stabilizer.Name, stabilizer.MaxForce = "KaitunMoveStabilizer", Vector3.new(1e9, 1e9, 1e9)
                stabilizer.P, stabilizer.Velocity, stabilizer.Parent = 1000000, Vector3.zero, root
                humanoid.AutoRotate, humanoid.Sit = false, false
                applyNoclip(data)
                data.noclipConnection = character.DescendantAdded:Connect(function(part)
                    if active ~= data or data.finished or not Session.active(run) or data.locked or data.phase == "release" then return end
                    local blocked = locked(character)
                    if blocked or not CONFIG.noclipDuringTween or not Session.motionAllowed(run, target) then return end
                    local added, addError = pcall(noclipPart, data, part)
                    if not added then rememberError(data, "noclip added part", addError); cleanup(data, "callback-error") end
                end)
                data.removingConnection = character.DescendantRemoving:Connect(function(part)
                    local original = data.collisionOriginal[part]
                    if original ~= nil and not restorePart(data, part, original) then cleanup(data, "cleanup-error") end
                end)
                data.characterConnection = Player.CharacterAdded:Connect(function()
                    if serial == id and active == data then Movement.cancel() end
                end)
                launchTween()
                data.step = Services.RunService.PreSimulation:Connect(function(dt)
                    local stepped, stepError = pcall(step, dt)
                    if not stepped then rememberError(data, "physics", stepError); cleanup(data, "callback-error") end
                end)
            end)
            if not ok then rememberError(data, "construct", err); cleanup(data, "tween-error"); return nil, "tween-error", tostring(err) end
            return data
        end
        function Movement.followStep(run, target, departedSeat, options)
            if not Session.motionAllowed(run, target) then return false, "MOTION_FENCE" end
            local data = active
            if data and data.run == run and data.holdAtTarget and not data.finished then
                local ok, retargeted = pcall(data.retarget, target)
                if not ok then rememberError(data, "retarget", retargeted); cleanup(data, "tween-error"); return false, "RETARGET_ERROR" end
                if not retargeted then cleanup(data, "follow-guard"); return false, "FOLLOW_GUARD" end
            else
                local reason
                data, reason = Movement.topos(target, run, true, departedSeat)
                if type(data) ~= "table" then return false, reason or "FOLLOW_START" end
            end
            data.holdUntil = os.clock() + 10
            data.airGuard = options and options.guard or nil
            data.airFallback = options and options.fallback or nil
            return true, data -- Nonblocking; attack eligibility never waits for settle/hold phase.
        end
        -- Original first four arguments retained; fifth binds this standalone's owner/generation.
        function Movement.waitFor(target, timeout, tolerance, stopWhen, run)
            if typeof(target) ~= "CFrame" then return false, "invalid-target" end
            if stopWhen and stopWhen() then return false, "cancelled" end
            local d = distance(target)
            local started, reason, detail = Movement.topos(target, run)
            if not started then return false, reason, detail end
            if started == true then return distance(target) <= (tolerance or 6), "arrived" end
            started.tolerance = tolerance
            local deadline = os.clock() + (timeout or math.max(5, d / SPEED + 8))
            while Session.active(run) and os.clock() < deadline and not started.finished do
                if stopWhen and stopWhen() then Movement.cancel(); return false, "cancelled" end
                task.wait(0.1)
            end
            if not Session.active(run) then Movement.cancel(); return false, "cancelled" end
            if not started.finished then Movement.cancel(); return false, "timeout" end
            if Gate.movementCleanupError then return false, "cleanup-error", Gate.movementCleanupError end
            return started.finished == "arrived" and distance(target) <= (tolerance or 6), started.finished, started.error
        end
    end

    function Movement.detached(character, humanoid, root, previousSeat)
        if not character or not humanoid or not root or humanoid.Health <= 0 then return false, "Actor chưa sẵn sàng" end
        if humanoid.SeatPart ~= nil or humanoid.Sit then return false, "SeatPart/Sit chưa nhả" end
        if previousSeat and previousSeat.Parent and previousSeat.Occupant == humanoid then return false, "Ghế vẫn ghi nhận local occupant" end
        local assembly = root.AssemblyRootPart
        if not assembly or not assembly:IsDescendantOf(character) then return false, "Root vẫn nằm trong assembly ngoài nhân vật" end
        if previousSeat and previousSeat.Parent and previousSeat.AssemblyRootPart == assembly then
            return false, "Nhân vật và ghế vẫn cùng assembly"
        end
        return true
    end
    function Movement.leaveSeat(run, expectedSeat)
        if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng trước rời ghế" end
        local character, humanoid, root = Session.getCharacter()
        if character ~= Session.character or not humanoid or not root then return false, "E_CHARACTER_CHANGED", "Actor chưa sẵn sàng rời ghế" end
        if Host.otherMotion and Host.otherMotion() then return false, "E_FOREIGN_MOVEMENT", "Motion lease not available" end
        local previousSeat = humanoid.SeatPart or expectedSeat
        Boat.release()
        local deadline, previous, reason = os.clock() + 3, false, "Chờ ghế nhả tự nhiên"
        repeat
            if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng" end
            local char, hum, currentRoot = Session.getCharacter()
            if char ~= character or hum ~= humanoid or currentRoot ~= root then return false, "E_CHARACTER_CHANGED", "Actor đổi khi rời ghế" end
            local detached, why = Movement.detached(char, hum, currentRoot, previousSeat)
            if detached then
                if previous then
                    Session.log("INFO", "EVENT_UNSEATED", "Đã xác nhận SeatPart/Occupant và assembly tách khỏi ghế")
                    return true, nil, nil, previousSeat
                end
                previous = true
            else
                previous, reason = false, why
                if char:FindFirstChild("AntiMover") then return false, "E_MOVE_LOCKED", "AntiMover" end
                local tagOK, tagged = pcall(function() return Services.CollectionService:HasTag(char, "Teleporting") end)
                if not tagOK then Session.latchPermission(tagged); return false, "E_MOVE_LOCKED", tostring(tagged) end
                if tagged then return false, "E_MOVE_LOCKED", "Teleporting" end
                if Host.otherMotion and Host.otherMotion() then return false, "E_FOREIGN_MOVEMENT", "Foreign movement" end
                hum.Sit, hum.Jump = false, true -- Chỉ yêu cầu nhả ghế tự nhiên; không xóa weld hay ép boat/root.
            end
            if not Session.sleep(run, 0.1) then return false, "E_CANCELLED", "Đã dừng" end
        until os.clock() >= deadline
        return false, "E_SEAT", "Chưa rời ghế thật: " .. tostring(reason)
    end
    function Movement.moveBlocking(run, target, tolerance, progress)
        if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng" end
        if SubmergedExit:NeedsExit(target) or (HostDrain.submergedExit and HostDrain.submergedExit.issued) then
            Movement.cancel(); Boat.release("submerged-exit")
            local outside, reason = SubmergedExit:EnsureOutside(function() return Session.active(run) end, OWNER)
            if not outside then return false, "E_SUBMERGED_EXIT", tostring(reason) end
            if outside.character ~= Session.character then return false, "E_CHARACTER_CHANGED", "Transport changed actor" end
        end
        if not Session.motionAllowed(run, target) then return false, "E_MOTION_FENCE", "Foreign movement or submerged boundary" end
        local char, hum, root = Session.getCharacter()
        if not char or char ~= Session.character then return false, "E_CHARACTER_CHANGED", "Nhân vật thay đổi" end
        if hum.SeatPart or hum.Sit then
            local left, code, text = Movement.leaveSeat(run)
            if not left then return false, code, text end
            char, hum, root = Session.getCharacter()
            if not char or char ~= Session.character then return false, "E_CHARACTER_CHANGED", "Nhân vật thay đổi" end
        end
        local duration = (root.Position - target.Position).Magnitude / CONFIG.CharacterSpeed
        if duration > CONFIG.CharacterMaxSeconds then return false, "E_MOVE_TIMEOUT", "Điểm đến vượt ngân sách tween hữu hạn" end
        local ok, outcome, detail = Movement.waitFor(target, math.max(5, duration + 8), tolerance,
            function()
                if progress then progress() end
                return not Session.active(run)
            end, run)
        if ok then return true end
        if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng" end
        local codes = { ["movement-locked"] = "E_MOVE_LOCKED", ["cleanup-error"] = "E_MOVE_CLEANUP",
            ["character-lost"] = "E_CHARACTER_CHANGED", ["unexpected-seat"] = "E_SEAT",
            ["release-fail"] = "E_MOVE_CORRECTION", ["tween-error"] = "E_MOVE_START", ["callback-error"] = "E_MOVE_START" }
        return false, codes[outcome] or "E_MOVE_TIMEOUT", "BanChinhCanSua movement: " .. tostring(outcome) .. (detail and (" | " .. detail) or "")
    end

    function Boat.ownerMatches(boat)
        local owner = boat and boat:FindFirstChild("Owner")
        if not owner or not owner:IsA("ValueBase") then return false end
        return owner.Value == Player or (type(owner.Value) == "string" and owner.Value == Player.Name)
    end
    function Boat.health(boat)
        local value = boat and boat:FindFirstChild("Humanoid")
        if value and value:IsA("Humanoid") then return value.Health end
        if not value or not (value:IsA("NumberValue") or value:IsA("IntValue")) then value = boat and boat:FindFirstChild("Health") end
        if value and (value:IsA("NumberValue") or value:IsA("IntValue")) then
            local number = value.Value
            if number == number and math.abs(number) < math.huge then return number end
        end
        return nil
    end
    function Boat.seat(boat)
        local seat = boat and boat:FindFirstChild("VehicleSeat")
        if seat and seat:IsA("VehicleSeat") then return seat end
        return boat and boat:FindFirstChildWhichIsA("VehicleSeat", true) or nil
    end
    function Boat.find()
        local folder = workspace:FindFirstChild("Boats")
        if not folder then return nil, "workspace.Boats unavailable" end
        local _, hum, root = Session.getCharacter()
        local best, near = nil, math.huge
        for _, model in ipairs(folder:GetChildren()) do
            if model:IsA("Model") and not Gate.obsolete[model] and Boat.ownerMatches(model) then
                local hp, seat = Boat.health(model), Boat.seat(model)
                local waitingPurchase = Gate.buy and Gate.buy.issued and not Gate.buy.observed
                local allowedFresh = (not Gate.needsFresh and not waitingPurchase) or (Gate.buy and Gate.buy.issued
                    and Gate.buy.actor == Session.character and Gate.buy.before and not Gate.buy.before[model])
                if allowedFresh and hp and hp > 0 and seat and seat:IsDescendantOf(model)
                    and (not seat.Occupant or seat.Occupant == hum) then
                    local d = root and (root.Position - seat.Position).Magnitude or math.huge
                    if model == Session.boat or (d <= CONFIG.NearbyBoatRadius and d < near) then best, near = model, d end
                    if model == Session.boat then return model end
                end
            end
        end
        return best, "No nearby non-obsolete owned boat with live HP and free local VehicleSeat"
    end
    function Boat.board(run, boat)
        if Gate.obsolete[boat] or (Host.otherMotion and Host.otherMotion()) then return false, "E_MOTION_FENCE", "Boarding lease unavailable" end
        local function healthy(value) return type(value) == "number" and value == value and value > 0 and value < math.huge end
        if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng trước boarding" end
        if not boat or not boat.Parent or not Boat.ownerMatches(boat) then return false, "E_BOAT", "Boat/owner không hợp lệ" end
        local seat, hp = Boat.seat(boat), Boat.health(boat)
        if not seat or not seat:IsDescendantOf(boat) or not healthy(hp) then return false, "E_BOAT", "Chưa xác minh được HP/VehicleSeat" end
        local char, hum, root = Session.getCharacter()
        if char ~= Session.character or not hum or not root then return false, "E_CHARACTER_CHANGED", "Nhân vật chưa sẵn sàng để lên thuyền" end
        local boardHum, boardRoot = hum, root
        if seat.Occupant and seat.Occupant ~= hum then return false, "E_SEAT", "Ghế đang có người khác" end
        Session.setPhase("BOARD", "Lên đúng VehicleSeat của thuyền owned: " .. Session.clean(boat.Name, 60))
        if not (hum.Sit and hum.SeatPart == seat and seat.Occupant == hum) then
            local moved, code, text = Movement.moveBlocking(run, seat.CFrame * CFrame.new(0, 2, 0), 5)
            if not moved then return false, code, text end
            local deadline, nextAt = os.clock() + 10, 0
            repeat
                if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng khi boarding" end
                char, hum, root = Session.getCharacter()
                if char ~= Session.character or hum ~= boardHum or root ~= boardRoot then return false, "E_CHARACTER_CHANGED", "Nhân vật đổi khi lên thuyền" end
                hp = Boat.health(boat)
                if not boat.Parent or not seat.Parent or not seat:IsDescendantOf(boat) or Boat.seat(boat) ~= seat
                    or not Boat.ownerMatches(boat) or not healthy(hp) then return false, "E_BOAT", "Boat/owner/HP/ghế đổi khi boarding" end
                if seat.Occupant and seat.Occupant ~= hum then return false, "E_SEAT", "Ghế đã có occupant khác" end
                if hum.Sit and hum.SeatPart == seat and seat.Occupant == hum then break end
                if (root.Position - seat.Position).Magnitude > 10 then return false, "E_SEAT", "Đã lệch quá xa ghế; không teleport bù" end
                if os.clock() >= nextAt then
                    if not Session.motionAllowed(run, seat.CFrame) then return false, "E_MOTION_FENCE", "Boarding motion fence" end
                    local tagOK, tagged = pcall(function() return Services.CollectionService:HasTag(char, "Teleporting") end)
                    if not tagOK then Session.latchPermission(tagged); return false, "E_MOVE_LOCKED", tostring(tagged) end
                    if tagged or char:FindFirstChild("AntiMover") then return false, "E_MOVE_LOCKED", "Game movement lock" end
                    local ok, err = pcall(function() seat:Sit(hum) end)
                    if not ok then return false, "E_SEAT", tostring(err) end
                    nextAt = os.clock() + 0.7
                end
                if not Session.sleep(run, 0.2) then return false, "E_CANCELLED", "Đã dừng khi boarding" end
            until os.clock() >= deadline
        end
        if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng trước xác nhận ghế" end
        char, hum, root = Session.getCharacter()
        hp = Boat.health(boat)
        if char ~= Session.character or hum ~= boardHum or root ~= boardRoot then return false, "E_CHARACTER_CHANGED", "Actor đổi trước xác nhận ghế" end
        if not boat.Parent or not seat.Parent or not seat:IsDescendantOf(boat) or Boat.seat(boat) ~= seat or not Boat.ownerMatches(boat)
            or not healthy(hp) then return false, "E_BOAT", "Thuyền owned không còn hợp lệ" end
        if not hum.Sit or hum.SeatPart ~= seat or seat.Occupant ~= hum then
            return false, "E_SEAT", "Chưa xác minh đúng SeatPart + Occupant trong thời hạn"
        end
        Session.log("INFO", "BOARDED", "Đã xác minh local ở đúng ghế lái của " .. Session.clean(boat.Name, 60))
        return true
    end

    do
        local active = nil
        local function vector(v)
            return v and string.format("%.1f,%.1f,%.1f", v.X, v.Y, v.Z) or "?"
        end
        local function lockReason(instance)
            if not instance then return "instance missing" end
            if instance:FindFirstChild("AntiMover") then return "AntiMover" end
            local ok, tag = pcall(function() return Services.CollectionService:HasTag(instance, "Teleporting") end)
            if not ok then
                if Session.isPermission(tag) then Session.latchPermission(tag) end
                return "Không đọc được Teleporting tag: " .. Session.clean(tag)
            end
            return tag and "Teleporting" or nil
        end
        local function ownedAssembly(data, root)
            return root and (root:IsDescendantOf(data.boat) or root:IsDescendantOf(data.character))
        end
        local function validate(data)
            local char, hum, root = Session.getCharacter()
            if not Session.motionAllowed(data.run, data.target) or Gate.obsolete[data.boat] then return false, "Foreign motion, submerged boundary or obsolete boat" end
            if char ~= data.character or hum ~= data.hum or root ~= data.root then return false, "Nhân vật/root chết hoặc đổi" end
            if not data.boat.Parent or not data.seat.Parent or not data.seat:IsDescendantOf(data.boat) then return false, "Model/ghế bị mất" end
            if not Boat.ownerMatches(data.boat) then return false, "Owner không còn là local" end
            local hp = Boat.health(data.boat)
            if not hp or hp <= 0 then return false, "HP thuyền unknown/dead" end
            if not hum.Sit or hum.SeatPart ~= data.seat or data.seat.Occupant ~= hum then return false, "Mất đúng ghế local" end
            local reason = lockReason(char) or lockReason(data.boat)
            if reason then return false, "Game movement lock: " .. reason end
            -- Fresh references: collision restoration must not erase passenger validation.
            for _, seat in ipairs(data.boat:GetDescendants()) do
                if (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and seat.Occupant and seat.Occupant ~= hum then
                    return false, "Có occupant khác trên thuyền; không kéo người khác"
                end
            end
            return true
        end
        local function restorePart(data, part)
            local original = data.collisions[part]
            if original == nil then return true end
            local ok, err = pcall(function() part.CanCollide = original end)
            if ok then
                data.collisions[part] = nil
                if data.scope[part] == "boat" then data.boatCount = data.boatCount - 1 else data.charCount = data.charCount - 1 end
                data.scope[part] = nil
                if data.parts then data.parts[part] = nil end
                if data.seats then data.seats[part] = nil end
            else
                data.cleanupError = data.cleanupError or Session.clean(err)
                if Session.isPermission(err) then Session.latchPermission(err) end
            end
            return ok
        end
        local function restoreAll(data)
            local ok = true
            for part in pairs(data.collisions) do if not restorePart(data, part) then ok = false end end
            data.noclip = not ok
            return ok
        end
        local function track(data, part, scope)
            if not part:IsA("BasePart") or data.phase == "release" or data.finished then return end
            if data.collisions[part] == nil then
                if data.boatCount + data.charCount >= CONFIG.MaxTrackedParts then error("Part limit exceeded", 0) end
                data.collisions[part], data.scope[part] = part.CanCollide, scope
                if scope == "boat" then
                    data.boatCount = data.boatCount + 1
                    data.parts[part] = true
                    if part:IsA("Seat") or part:IsA("VehicleSeat") then data.seats[part] = true end
                else
                    data.charCount = data.charCount + 1
                end
                data.peakBoat, data.peakChar = math.max(data.peakBoat, data.boatCount), math.max(data.peakChar, data.charCount)
            end
            local noclip = (scope == "boat" and CONFIG.ShipNoclip) or (scope == "character" and CONFIG.noclipDuringTween)
            if noclip and part.CanCollide then part.CanCollide = false end
        end
        -- Green v0.1 assembly scope: only tracked owned-boat parts are zeroed;
        -- anchored decorative parts are allowed to move with Model:PivotTo.
        local function assemblies(data)
            local roots = {}
            for part in pairs(data.parts) do
                if part.Parent then
                    local root = part.AssemblyRootPart
                    if root then
                        if not ownedAssembly(data, root) then return nil, "AssemblyRootPart nằm ngoài thuyền/nhân vật local" end
                        roots[root] = true
                    end
                end
            end
            return roots
        end
        local function zero(data)
            if not CONFIG.ZeroOwnedAssemblyVelocity then return true end
            local roots, reason = assemblies(data)
            if not roots then return false, reason end
            for root in pairs(roots) do
                if root.Parent and not root.Anchored then
                    root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
                end
            end
            return true
        end
        local function snapshot(data, label, force)
            local now = os.clock()
            if not force and now < data.nextSample then return end
            data.nextSample = now + CONFIG.SampleSeconds
            local pivot = data.boat:GetPivot()
            local _, _, currentRoot = Session.getCharacter()
            local root = currentRoot == data.root and currentRoot or nil
            local delta = pivot.Position - data.startPivot.Position
            local shift = Vector3.new(delta.X, 0, delta.Z).Magnitude
            local charShift = root and (root.Position - data.startRoot).Magnitude or nil
            local seatShift = (data.seat.Position - data.startSeat).Magnitude
            local expectedSeat = (data.lastApplied * data.seatLocal).Position
            local seatError = (data.seat.Position - expectedSeat).Magnitude
            local rootSeatError = root and (root.Position - data.seat.CFrame:PointToWorldSpace(data.rootSeatOffset)).Magnitude or nil
            local primary = data.boat.PrimaryPart
            local pose = {
                at = now, label = label, pivot = pivot.Position, seat = data.seat.Position,
                root = root and root.Position or nil, primary = primary and primary.Position or nil,
                shift = shift, seatShift = seatShift, charShift = charShift, seatError = seatError,
                rootSeatError = rootSeatError, boat = data.boat.Name,
                hp = Boat.health(data.boat), boatCount = data.boatCount, charCount = data.charCount,
            }
            data.lastSnapshot = pose
            data.maxShift = math.max(data.maxShift, shift)
            data.samples[#data.samples + 1] = string.format("+%.1f %s pivotΔ=%.1f seatΔ=%.1f charΔ=%s seatErr=%.1f rootSeatErr=%s pivot=(%s) seat=(%s) root=(%s)",
                now - data.at, label, shift, seatShift, charShift and string.format("%.1f", charShift) or "?", seatError,
                rootSeatError and string.format("%.1f", rootSeatError) or "?", vector(pose.pivot), vector(pose.seat), vector(pose.root))
            if #data.samples > CONFIG.MaxSamples then table.remove(data.samples, 1) end
        end
        local function cleanup(data, outcome)
            if not data or data.finished then return end
            data.finished = outcome or "cancelled"
            if active == data then active = nil end
            if Session.ship == data then Session.ship = nil end
            local clean = true
            local function attempt(label, callback)
                local ok, err = pcall(callback)
                if not ok then
                    clean = false; data.cleanupError = data.cleanupError or (label .. ": " .. Session.clean(err))
                    if Session.isPermission(err) then Session.latchPermission(err) end
                end
            end
            local captured, captureError = pcall(snapshot, data, "before-cleanup:" .. data.finished, true)
            if not captured then
                Session.log("WARN", "SNAPSHOT_READ", captureError)
                if Session.isPermission(captureError) then Session.latchPermission(captureError) end
            end
            for _, connection in ipairs(data.connections) do attempt("disconnect", function() connection:Disconnect() end) end
            if data.tween then
                attempt("cancel tween", function() data.tween:Cancel() end)
                attempt("destroy tween", function() data.tween:Destroy() end)
            end
            if data.proxy then attempt("destroy pivot proxy", function() data.proxy:Destroy() end) end
            if not restoreAll(data) then clean = false end
            -- No nonzero input is restored. Never set controls on a different/new occupant.
            if not Gate.permission and not (Host.otherMotion and Host.otherMotion()) and data.boat.Parent and data.seat.Parent
                and Player.Character == data.character and Session.humanoid == data.hum and Session.root == data.root
                and Boat.ownerMatches(data.boat) and data.seat.Occupant == data.hum then
                attempt("neutral owned seat", function() data.seat.Throttle = 0; data.seat.Steer = 0 end)
            end
            Session.lastShip = { outcome = data.finished, cleanupOk = clean, error = data.error or data.cleanupError,
                boat = data.boatName, peakBoat = data.peakBoat, peakChar = data.peakChar, maxShift = data.maxShift,
                snapshot = data.lastSnapshot, samples = data.samples, targetDistance = data.targetDistance,
                collisionRemaining = data.boatCount + data.charCount }
            if not clean then
                Gate.movementCleanupError = data.cleanupError or "Yellow sea test: cleanup tàu chưa hoàn tất"
                Gate.shipCleanupState = data
            end
            Session.log(clean and "INFO" or "ERROR", "SHIP_END", data.finished .. "; restored=" .. tostring(clean)
                .. "; trackedBoat=" .. data.peakBoat .. "; trackedChar=" .. data.peakChar)
        end
        function Boat.release(reason) cleanup(active, reason or "cancelled") end
        function Boat.tweenShip(run, boat)
            if not Session.active(run) or Movement.isMoving() then return false, "E_MOVEMENT", "Character controller chưa nhả" end
            local char, hum, root = Session.getCharacter()
            local seat = Boat.seat(boat)
            if not char or char ~= Session.character or not seat then return false, "E_BOAT", "Thiếu character/seat" end
            if (root.Position - seat.Position).Magnitude > CONFIG.SeatCharacterTolerance then return false, "E_LEASE", "Player cách ghế quá xa trước test" end
            local start = boat:GetPivot()
            local seatLocal = start:ToObjectSpace(seat.CFrame)
            local function legTarget(from)
                -- Giữ calibration của cùng lease; không lấy pose lệch để chuẩn hóa lại ghế/nhân vật.
                local seatPose = from * seatLocal
                local flat = CONFIG.SeaDirectionTarget - Vector3.new(seatPose.Position.X, 0, seatPose.Position.Z)
                flat = Vector3.new(flat.X, 0, flat.Z)
                if flat.Magnitude < 1 then flat = Vector3.new(seatPose.LookVector.X, 0, seatPose.LookVector.Z) end
                if flat.Magnitude < 0.01 then return nil, nil, "Không xác định hướng test" end
                local rotation = from - from.Position
                if CONFIG.FaceTravelDirection then
                    local seatRotation = seatLocal - seatLocal.Position
                    rotation = CFrame.lookAt(Vector3.zero, flat.Unit) * seatRotation:Inverse()
                end
                local seconds = CONFIG.TestDistance / CONFIG.ShipSpeed
                if seconds <= 0 or seconds > CONFIG.ShipMaxSeconds then return nil, nil, "Ngân sách test không hợp lệ" end
                return CFrame.new(from.Position + flat.Unit * CONFIG.TestDistance) * rotation, seconds
            end
            local target, duration, targetError = legTarget(start)
            if not target then return false, "E_TARGET", targetError end
            local data = {
                run = run, at = os.clock(), phase = "travel", boat = boat, boatName = Session.clean(boat.Name, 70),
                seat = seat, hum = hum, character = char, root = root, startPivot = start, target = target,
                startRoot = root.Position, startSeat = seat.Position, lastApplied = start, targetDistance = CONFIG.TestDistance,
                seatLocal = seatLocal, rootSeatOffset = seat.CFrame:PointToObjectSpace(root.Position),
                connections = {}, collisions = {}, scope = {}, parts = {}, seats = {}, samples = {},
                nextSample = 0, maxShift = 0, boatCount = 0, charCount = 0, peakBoat = 0, peakChar = 0, noclip = true,
                legAt = os.clock(),
            }
            local valid, reason = validate(data)
            if not valid then return false, "E_LEASE", reason end
            local initialRoots, initialReason = assemblies(data)
            if not initialRoots then return false, "E_ASSEMBLY", initialReason end
            active, Session.ship = data, data
            local function abort(outcome, text)
                data.error = Session.clean(text)
                if Session.isPermission(text) then Session.latchPermission(text) end
                cleanup(data, outcome)
            end
            local function launchLeg(from, goal, seconds)
                if data.tween then
                    data.tween:Cancel(); data.tween:Destroy()
                    data.tween = nil -- Create lỗi cũng không giữ/tháo lại tween chặng cũ đã destroy.
                end
                target, duration = goal, seconds -- Step/release/watchdog luôn đọc đích của chặng hiện tại.
                data.target, data.legAt, data.phase = goal, os.clock(), "travel"
                data.proxy.Value = from
                data.tween = Services.TweenService:Create(data.proxy,
                    TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Value = goal })
                Session.setPhase("SAIL", "Tìm Sea Event: chặng " .. Session.segments .. "/" .. CONFIG.MaxSegments
                    .. ", local " .. Session.confirmations .. "/" .. CONFIG.LocalGoal)
                data.tween:Play()
            end
            local function step()
                if active ~= data or data.finished then return end
                if not Session.active(run) then cleanup(data, "cancelled"); return end
                local allowed, why = validate(data)
                if not allowed then abort("lease-lost", why); return end
                if Danger.read() == 6 then
                    Session.danger6Boat = boat -- Đã tới D6: không khởi chạy tuần tra tiếp trên tàu này.
                    cleanup(data, "danger6-parked")
                    return
                end
                if Event.find(data.seat.Position) then
                    cleanup(data, "event-visible")
                    return
                end
                local now = os.clock()
                local observed = boat:GetPivot()
                local safeRoots, externalReason = assemblies(data)
                if not safeRoots then abort("external-assembly", externalReason); return end
                local rootSeatError = (root.Position - seat.CFrame:PointToWorldSpace(data.rootSeatOffset)).Magnitude
                if (root.Position - seat.Position).Magnitude > CONFIG.SeatCharacterTolerance or rootSeatError > CONFIG.SeatCharacterTolerance then
                    abort("seat-weld-gap", "Nhân vật không theo ghế; không tween HRP thay cho thuyền"); return
                end
                if data.phase == "release" then
                    local expectedSeat = (target * data.seatLocal).Position
                    if (observed.Position - target.Position).Magnitude > CONFIG.ReleaseTolerance
                        or (seat.Position - expectedSeat).Magnitude > CONFIG.ReleaseTolerance then
                        abort("release-fail", "Pivot/ghế thật không giữ được vị trí sau khi nhả"); return
                    end
                    snapshot(data, "release", false)
                    if now - data.releaseAt >= CONFIG.ReleaseSeconds then cleanup(data, "arrived-local"); end
                    return -- No PivotTo, velocity or collision forcing in release.
                end
                local expectedSeat = (data.lastApplied * data.seatLocal).Position
                if (observed.Position - data.lastApplied.Position).Magnitude > CONFIG.CorrectionDistance
                    or (seat.Position - expectedSeat).Magnitude > CONFIG.CorrectionDistance then
                    abort("correction", "Pivot/ghế thật lệch khỏi pose vừa áp dụng; không pin/kéo bù"); return
                end
                for part in pairs(data.collisions) do
                    if part:IsDescendantOf(boat) or part:IsDescendantOf(char) then
                        if part.CanCollide then part.CanCollide = false end
                    elseif not restorePart(data, part) then abort("cleanup-error", "Không trả được collision part rời model"); return end
                end
                local nextPivot = data.proxy.Value
                if not Session.motionAllowed(run, nextPivot) then abort("motion-fence", "Foreign motion or submerged boundary before PivotTo"); return end
                boat:PivotTo(nextPivot) -- Whole model, not Root.CFrame and not only a selected seat.
                data.lastApplied = nextPivot
                local zeroed, zeroReason = zero(data)
                if not zeroed then abort("external-assembly", zeroReason); return end
                snapshot(data, "travel", false)
                if (nextPivot.Position - target.Position).Magnitude <= 1 then
                    if data.targetDistance < CONFIG.TestDistance * CONFIG.MaxSegments then
                        -- Mốc 1200 là checkpoint giữa đường, không phải bàn giao về physics.
                        -- Giữ cùng proxy/connections/calibration/noclip; không gọi board/cleanup ở đây.
                        local goal, seconds, reason = legTarget(nextPivot)
                        if not goal then abort("target-error", reason); return end
                        Session.segments = Session.segments + 1
                        data.targetDistance = data.targetDistance + CONFIG.TestDistance
                        launchLeg(nextPivot, goal, seconds)
                        Session.log("INFO", "SHIP_HANDOFF", "Chặng " .. Session.segments .. "/" .. CONFIG.MaxSegments
                            .. "; giữ controller và collision ledger, không nhả giữa đường")
                    else
                        if data.tween then data.tween:Cancel() end
                        data.phase, data.releaseAt = "release", now
                        if not restoreAll(data) then abort("cleanup-error", "Không trả đủ collision trước release"); return end
                    end
                elseif now - data.legAt > duration + 8 then abort("timeout", "Pivot tween không hoàn tất"); end
            end
            local ok, err = pcall(function()
                seat.Throttle, seat.Steer = 0, 0
                for _, part in ipairs(boat:GetDescendants()) do track(data, part, "boat") end
                for _, part in ipairs(char:GetDescendants()) do track(data, part, "character") end
                local roots, external = assemblies(data)
                if not roots then error(external, 0) end
                local function watch(model, scope)
                    data.connections[#data.connections + 1] = model.DescendantAdded:Connect(function(part)
                        if active ~= data or data.finished or data.phase == "release" or not Session.active(run) then return end
                        local blocked = lockReason(char) or lockReason(boat)
                        if blocked or not Session.motionAllowed(run, data.target) then abort("movement-locked", blocked or "Motion fence"); return end
                        local added, addError = pcall(track, data, part, scope)
                        if not added then abort("part-error", addError) end
                    end)
                    data.connections[#data.connections + 1] = model.DescendantRemoving:Connect(function(part)
                        if data.collisions[part] ~= nil and not restorePart(data, part) then abort("cleanup-error", "Restore removed part failed") end
                    end)
                end
                watch(boat, "boat"); watch(char, "character")
                local proxy = Instance.new("CFrameValue")
                data.proxy, proxy.Value = proxy, start
                snapshot(data, "begin", true)
                data.connections[#data.connections + 1] = Services.RunService.PreSimulation:Connect(function()
                    local stepped, stepError = pcall(step)
                    if not stepped then abort("step-error", stepError) end
                end)
                launchLeg(start, target, duration)
            end)
            if not ok then abort("start-error", err) end
            while Session.active(run) and not data.finished do
                -- Watchdog ngoài callback: PreSimulation im lặng cũng phải kết thúc hữu hạn.
                if os.clock() - data.legAt > duration + CONFIG.ReleaseSeconds + 8 then
                    abort("timeout", "Không thấy chặng tàu hoàn tất trong ngân sách; giữ kiểm tra owner/ghế/pose")
                    break
                end
                task.wait(0.1)
            end
            if not data.finished then cleanup(data, "cancelled") end
            if Gate.permission then return false, "E_PERMISSION", Gate.permission end
            if Gate.movementCleanupError then return false, "E_CLEANUP", Gate.movementCleanupError end
            if data.finished ~= "arrived-local" and data.finished ~= "event-visible" and data.finished ~= "danger6-parked" then
                return false, "E_SHIP_MOVE", data.error or data.finished
            end
            return true
        end
    end

    -- Live identity-bearing target/hazard samples. Only the three reviewed humanoids are attacked.
    function Event.read(model)
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies or not model or model.Parent ~= enemies or not model:IsA("Model")
            or Services.Players:GetPlayerFromCharacter(model) then return nil end
        local engine, hpValue = model:FindFirstChild("Engine"), model:FindFirstChild("Health")
        if engine and engine:IsA("BasePart") and hpValue and (hpValue:IsA("NumberValue") or hpValue:IsA("IntValue")) then
            local hp = hpValue.Value
            if hp == hp and math.abs(hp) < math.huge then
                return { model = model, kind = "enemy-ship", root = engine, healthRef = hpValue, hp = hp }
            end
        end
        local name = model.Name:gsub("%s*%[[^%]]+%]$", "")
        local kind = name == "Terrorshark" and "hazard-humanoid" or "humanoid"
        if name ~= "Fish Crew Member" and name ~= "Shark" and name ~= "Piranha" and name ~= "Terrorshark" then return nil end
        local hum, root = model:FindFirstChildOfClass("Humanoid"), model:FindFirstChild("HumanoidRootPart")
        if not hum or hum.Parent ~= model or not root or not root:IsA("BasePart") or root.Parent ~= model then return nil end
        local hp = hum.Health
        if hp ~= hp or math.abs(hp) == math.huge then return nil end
        return { model = model, kind = kind, root = root, healthRef = hum, hp = hp }
    end
    function Event.current(target)
        if not target then return nil end
        local now = Event.read(target.model)
        if not now or now.kind ~= target.kind or now.root ~= target.root or now.healthRef ~= target.healthRef
            or now.root.Parent ~= target.model then return nil end
        return now
    end
    function Event.find(origin)
        if not origin then return nil end
        local locked = Session.lockedTarget and Event.current(Session.lockedTarget)
        if locked and locked.kind == "humanoid" and locked.hp > 0 then return Session.lockedTarget end
        local enemies = workspace:FindFirstChild("Enemies")
        local best, gap
        if enemies then
            for _, model in ipairs(enemies:GetChildren()) do
                if not Session.seen[model] then
                    local sample = Event.read(model)
                    if sample and sample.kind == "humanoid" and sample.hp > 0 then
                        local distance = (sample.root.Position - origin).Magnitude
                        if distance <= CONFIG.TargetRadius and (not gap or distance < gap) then best, gap = sample, distance end
                    end
                end
            end
        end
        return best
    end
    function Event.equip(run)
        local char, hum = Session.getCharacter()
        if char ~= Session.character or not hum or not Session.active(run) then return nil, "ACTOR_CHANGED" end
        local tool = char:FindFirstChild(CONFIG.ToolName)
        if tool and tool:IsA("Tool") then return tool end
        local backpack = Player:FindFirstChildOfClass("Backpack")
        tool = backpack and backpack:FindFirstChild(CONFIG.ToolName)
        if not tool or not tool:IsA("Tool") then return nil, "DRAGON_TALON_MISSING" end
        local ok, err = pcall(function() hum:EquipTool(tool) end)
        if not ok then Session.latchPermission(err); return nil, tostring(err) end
        tool = char:FindFirstChild(CONFIG.ToolName)
        return tool and tool:IsA("Tool") and tool or nil, "EQUIP_NOT_CONFIRMED"
    end
    function Event.returnToBoat(run, boat, departedSeat)
        if not boat or not boat.Parent or Gate.obsolete[boat] or not Boat.ownerMatches(boat)
            or (Boat.health(boat) or 0) <= 0 then return false, "BOAT_LOST" end
        local deadline = os.clock() + CONFIG.CharacterMaxSeconds
        while Session.active(run) and os.clock() < deadline do
            local char, hum, root = Session.getCharacter()
            local seat = Boat.seat(boat)
            if char ~= Session.character or not root or not seat or not seat:IsDescendantOf(boat)
                or not Boat.ownerMatches(boat) or (Boat.health(boat) or 0) <= 0 then return false, "RETURN_BOAT_CHANGED" end
            if hum.SeatPart == seat and seat.Occupant == hum then Movement.cancelHold(run); return Boat.board(run, boat) end
            if seat.Occupant and seat.Occupant ~= hum then return false, "RETURN_SEAT_OCCUPIED" end
            if (root.Position - seat.Position).Magnitude <= 5 then
                Movement.cancelHold(run)
                return Boat.board(run, boat) -- Normal Seat:Sit, never a weld deletion or actor substitute.
            end
            local detached = Movement.detached(char, hum, root, departedSeat)
            if not detached then
                local left, code, text, previous = Movement.leaveSeat(run, seat)
                if not left then return false, tostring(code) .. ": " .. tostring(text) end
                departedSeat = previous
            end
            report("RETURN_BOAT", "working", "Quay lại ghế trên tàu đang dừng ở Danger 6.")
            local followed, why = Movement.followStep(run, seat.CFrame * CFrame.new(0, 2, 0), departedSeat)
            if not followed then return false, "RETURN_BOAT_" .. tostring(why) end
            if not Session.sleep(run, CONFIG.FollowSeconds) then return false, "CANCELLED" end
        end
        return false, "RETURN_NOT_CONFIRMED"
    end

    local combatState = { combatUtil = nil, sendHits = nil, flags = nil, lastLoadAt = -math.huge,
        lastAttackAt = -math.huge, lastBusoAt = -math.huge }
    function Combat.hasBuso()
        local character = Player.Character
        return character ~= nil and character:FindFirstChild("HasBuso") ~= nil
    end
    function Combat.ensureBuso(run)
        if not CONFIG.AutoBuso or Combat.hasBuso() then return true end
        if not Session.active(run) then return false, "CANCELLED" end
        local now = os.clock()
        if now - combatState.lastBusoAt < CONFIG.BusoGap then return false, "BUSO_PENDING" end
        local actor = Session.character
        local job = Broker.dispatch(run, "CommF_", table.pack("Buso"), function()
            local char = Session.getCharacter()
            return char == actor and Session.active(run) and not Combat.hasBuso()
        end, "BUSO_RPC")
        if job then combatState.lastBusoAt = now end
        return false, "BUSO_PENDING" -- Never await here; acquisition/chase/unseating proceed concurrently.
    end
    function Combat.try(callback, ...)
        local ok, value = pcall(callback, ...)
        if not ok then Session.latchPermission(value) end
        return ok, value
    end
    function Combat.permitted(run, target, tool)
        local current = Event.current(target)
        local char, hum, root = Session.getCharacter()
        if not Session.active(run) or not current or current.kind ~= "humanoid" or current.hp <= 0
            or char ~= Session.character or not tool or tool.Parent ~= char or tool.Enabled == false or root.Anchored
            or not Session.motionAllowed(run, root.CFrame) or char:FindFirstChild("AntiMover")
            or not Movement.detached(char, hum, root) then return false end
        local ok, tagged = pcall(function() return Services.CollectionService:HasTag(char, "Teleporting") end)
        if not ok then Session.latchPermission(tagged); return false end
        return not tagged and (root.Position - current.root.Position).Magnitude <= CONFIG.CombatRange
    end

    function Combat.load()
        local now = os.clock()
        if now - combatState.lastLoadAt < 1 then return end
        combatState.lastLoadAt = now
        local modules = Services.ReplicatedStorage:FindFirstChild("Modules")
        if modules and not combatState.combatUtil then
            local module = modules:FindFirstChild("CombatUtil")
            if module and module:IsA("ModuleScript") then
                local ok, value = Combat.try(require, module)
                if ok and type(value) == "table" then combatState.combatUtil = value end
            end
        end
        if Gate.permission then return end
        if modules and not combatState.flags then
            local module = modules:FindFirstChild("Flags")
            if module and module:IsA("ModuleScript") then
                local ok, value = Combat.try(require, module)
                if ok and type(value) == "table" then combatState.flags = value end
            end
        end
        if Gate.permission then return end
        if type(combatState.sendHits) ~= "function" and type(getrenv) == "function" then
            local ok, env = Combat.try(getrenv)
            local global = ok and type(env) == "table" and env._G
            if type(global) == "table" and type(global.SendHitsToServer) == "function" then
                combatState.sendHits = global.SendHitsToServer
            end
        end
    end
    function Combat.net()
        local modules = Services.ReplicatedStorage:FindFirstChild("Modules")
        return modules and modules:FindFirstChild("Net")
    end
    function Combat.attack(run, target, tool)
        if not Combat.permitted(run, target, tool) then return false, "COMBAT_NOT_READY" end
        local current = Event.current(target)
        local character, humanoid, root = Session.getCharacter()
        if not current or current.kind ~= "humanoid" then return false, "TARGET_LOST" end
        if character ~= Session.character or not humanoid or not root or not tool or tool.Parent ~= character then
            return false, "COMBAT_NOT_READY" end
        local distance = (root.Position - current.root.Position).Magnitude
        if distance > (CONFIG.CombatRange or 65) then return false, "OUT_OF_RANGE" end
        local busoReady, busoReason = Combat.ensureBuso(run)
        if not busoReady then return false, busoReason end
        local now = os.clock()
        if now - combatState.lastAttackAt < (CONFIG.AttackGap or 0.08) then return false, "COOLDOWN" end
        Combat.load()
        if not Combat.permitted(run, target, tool) then return false, "COMBAT_NOT_READY" end
        local net = Combat.net()
        local registerAttack = net and net:FindFirstChild("RE/RegisterAttack")
        local registerHit = net and net:FindFirstChild("RE/RegisterHit")
        local flagsAllowSend = not combatState.flags or combatState.flags.COMBAT_REMOTE_THREAD ~= false
        local sendHits = flagsAllowSend and combatState.sendHits or nil
        if (not registerHit or not registerHit:IsA("RemoteEvent")) and type(sendHits) ~= "function" then
            return false, "COMBAT_UNAVAILABLE" end
        local head = current.model:FindFirstChild("Head") or current.root
        if not head or not head:IsA("BasePart") then return false, "TARGET_PART_MISSING" end
        local firstPart, hitList = current.root, { { head, current.root } }
        if registerAttack and registerAttack:IsA("RemoteEvent") then
            local ok = Combat.try(function() registerAttack:FireServer() end)
            if not ok then return false, "REMOTE_ERROR" end
        end
        if Gate.permission then return false, "E_PERMISSION" end
        if combatState.combatUtil then
            Combat.try(function() combatState.combatUtil:AttackStart(firstPart, 1) end)
            if not Combat.permitted(run, target, tool) then return false, "COMBAT_NOT_READY" end
            Combat.try(function()
                combatState.combatUtil:RunHitDetection(firstPart.Parent or firstPart, 1, {
                    _Object = { Length = 0.2, IsPlaying = true },
                })
            end)
        end
        local sent, path = false, nil
        if not Combat.permitted(run, target, tool) then return false, "COMBAT_NOT_READY" end
        if type(sendHits) == "function" then
            local ok, result = Combat.try(sendHits, firstPart, hitList)
            if ok and result ~= false then sent, path = true, "sendhits_unverified" end
        end
        if Gate.permission then return false, "E_PERMISSION" end
        if not sent and registerHit and registerHit:IsA("RemoteEvent") and Combat.permitted(run, target, tool) then
            local ok = Combat.try(function() registerHit:FireServer(firstPart, hitList) end)
            if ok then sent, path = true, "register_hit_unverified" end
        end
        if not sent then return false, "REMOTE_ERROR" end
        combatState.lastAttackAt = now
        return true, path
    end

    local function ownedSet()
        local set, folder = {}, workspace:FindFirstChild("Boats")
        if folder then
            for _, model in ipairs(folder:GetChildren()) do
                if model:IsA("Model") and Boat.ownerMatches(model) then set[model] = true end
            end
        end
        return set
    end
    local function obsoleteAll()
        for model in pairs(ownedSet()) do Gate.obsolete[model] = true end
    end
    function Session.lifeLost(character, humanoid, root)
        if not character then return end
        if Session.character and Session.character ~= character and Gate.lastActor ~= character then return end
        if Session.character == character then
            if humanoid and Session.humanoid and humanoid ~= Session.humanoid and Gate.lastHumanoid ~= humanoid then return end
            if root and Session.root and root ~= Session.root and Gate.lastRoot ~= root then return end
        end
        humanoid = humanoid or (Session.character == character and Session.humanoid) or (Gate.lastActor == character and Gate.lastHumanoid)
        root = root or (Session.character == character and Session.root) or (Gate.lastActor == character and Gate.lastRoot)
        if Gate.lastLostCharacter == character and Gate.lastLostHumanoid == humanoid and Gate.lastLostRoot == root then return end
        Gate.lastLostCharacter, Gate.lastLostHumanoid, Gate.lastLostRoot = character, humanoid, root
        Gate.needsFresh, Gate.freshAfterRPC = true, true
        obsoleteAll() -- Every owned instance of the PREVIOUS life, not only the boat last driven.
        Gate.seaTripActive = false
        if not Gate.returnCheckpoint then Gate.encounters = 0 end -- Giữ nguyên Gate.localDeaths qua hồi sinh.
        Session.lockedTarget, Session.target, Session.boat, Session.danger6Boat = nil, nil, nil, nil
        Session.stop("Đã mất nhân vật; giữ số local death. Hồi sinh mua tàu owned mới tại bến, không về tàu cũ.")
    end
    local function bindActor(character, humanoid, root)
        root = root or character:FindFirstChild("HumanoidRootPart")
        if root and not root:IsA("BasePart") then root = nil end
        if Gate.lastActor and (Gate.lastActor ~= character or (Gate.lastHumanoid and Gate.lastHumanoid ~= humanoid)
            or (Gate.lastRoot and Gate.lastRoot ~= root)) then
            Session.lifeLost(Gate.lastActor, Gate.lastHumanoid, Gate.lastRoot)
        end
        for _, c in ipairs(Session.actorConnections) do c:Disconnect() end
        Session.actorConnections = {}
        if Gate.lastActor ~= character or Gate.lastHumanoid ~= humanoid or Gate.lastRoot ~= root then
            Gate.lastLostCharacter, Gate.lastLostHumanoid, Gate.lastLostRoot = nil, nil, nil
        end
        Session.character, Session.humanoid, Session.root = character, humanoid, root
        Gate.lastActor, Gate.lastHumanoid, Gate.lastRoot = character, humanoid, root
        Session.actorConnections[1] = humanoid.Died:Connect(function() Session.lifeLost(character, humanoid, root) end)
        Session.actorConnections[2] = character.AncestryChanged:Connect(function()
            if not character:IsDescendantOf(workspace) then Session.lifeLost(character, humanoid, root) end
        end)
        Session.actorConnections[3] = character.ChildRemoved:Connect(function(child)
            if child == humanoid or child == root then Session.lifeLost(character, humanoid, root) end
        end)
    end
    Session.connections[#Session.connections + 1] = Player.CharacterRemoving:Connect(function(character)
        if character == Session.character or character == Gate.lastActor then
            Session.lifeLost(character) -- Idle lives are tracked too; ignore stale callbacks after a new actor is bound.
        end
    end)
    local function watchActor(character)
        if not character or Session.destroyed then return end
        local hum = character:FindFirstChildOfClass("Humanoid")
        if hum then
            if hum.Health <= 0 then Session.lifeLost(character) else bindActor(character, hum) end
            return
        end
        local connection
        connection = character.ChildAdded:Connect(function(child)
            if child:IsA("Humanoid") then
                connection:Disconnect()
                if not Session.destroyed and Player.Character == character then
                    if child.Health <= 0 then Session.lifeLost(character) else bindActor(character, child) end
                end
            end
        end)
        Session.connections[#Session.connections + 1] = connection
    end
    Session.connections[#Session.connections + 1] = Player.CharacterAdded:Connect(watchActor)
    watchActor(Player.Character) -- Died is observed before CharacterRemoving, even while this worker is idle.

    function Broker.prepareFresh(run)
        if not Gate.freshAfterRPC then return true end
        if Gate.nativeJob and not Gate.nativeJob.done then
            report("WAIT_PREVIOUS_LIFE_RPC", "wait", "Actual previous-life native call must return before a new buy or obsolete-instance snapshot")
            Broker.await(run, Gate.nativeJob)
            if not Session.active(run) or not Gate.nativeJob.done then return false end
        end
        obsoleteAll() -- The decisive exclusion snapshot is AFTER the actual old RPC return.
        local old = Gate.buy
        if old and old.issued then
            local oldSpawn = old.observed
            if not oldSpawn then
                for model in pairs(ownedSet()) do
                    if old.before and not old.before[model] and Boat.seat(model) and Boat.health(model) ~= nil then
                        oldSpawn = model; old.observed = model; Gate.obsolete[model] = true; break
                    end
                end
            end
            local oldSettled = old.result == false or (old.result == true and old.returnedAt ~= nil)
            if not oldSpawn and not oldSettled then
                report("WAIT_OLD_BUY_RECONCILE", "wait", "Old dispatched BuyBoat still has no confirmed result or model; no duplicate send")
                return false
            end
            if old.returnedAt and os.clock() - old.returnedAt < CONFIG.SpawnSeconds then
                report("WAIT_OLD_BUY_SPAWN", "wait", "Observing possible late old-life boat spawn before final obsolete snapshot")
                return false
            end
        end
        obsoleteAll()
        Gate.freshAfterRPC = false
        Gate.buy = nil -- Lượt mua cũ đã có kết quả hoặc model quan sát được; đời mới có thể mua tàu riêng sau khi drain.
        return true
    end
    local function atDock(run)
        local char, hum, root = Session.getCharacter()
        if not Session.active(run) or char ~= Session.character or not root or root.Anchored
            or inSubmergedRegion(root.Position) or (root.Position - CONFIG.BoatShop.Position).Magnitude > 8
            or char:FindFirstChild("AntiMover") or (Host.otherMotion and Host.otherMotion())
            or not Movement.detached(char, hum, root) then return false end
        local tagOK, tagged = pcall(function() return Services.CollectionService:HasTag(char, "Teleporting") end)
        if not tagOK then Session.latchPermission(tagged); return false end
        return tagged == false
    end
    function Boat.retireFulfilledLoss(boat)
        if not boat then return false end
        local hp = boat.Parent and Boat.health(boat)
        if not Gate.obsolete[boat] and boat.Parent and Boat.ownerMatches(boat) and (hp == nil or hp > 0) then return false end
        Gate.obsolete[boat] = true
        if Session.boat == boat then Session.boat = nil end
        -- A real model was already observed: retiring its later definitive loss does not erase an unobserved Buy ambiguity.
        if Gate.buy and Gate.buy.observed == boat then Gate.buy = nil end
        return true
    end
    function Flow.acquireBoat(run)
        Boat.retireFulfilledLoss(Session.boat)
        if Gate.buy and Gate.buy.observed then Boat.retireFulfilledLoss(Gate.buy.observed) end
        local boat = Boat.find()
        if boat and not Gate.needsFresh then
            Session.boat = boat
            if Gate.buy and Gate.buy.issued and Gate.buy.before and not Gate.buy.before[boat] then Gate.buy.observed = boat end
            return boat
        end
        report("BOAT_DOCK", "working", Gate.needsFresh and "Respawn: travel to dock and buy a NEW owned model; never chase an old-life boat"
            or "No valid nearby owned boat; travel to dock")
        -- Đang đủ điều kiện mua ≤8 studs thì không ép root đứng trúng tọa độ/nhả 7-stud lần nữa.
        if not atDock(run) then
            local began, nextProgress = os.clock(), 0
            local moved, code, text = Movement.moveBlocking(run, CONFIG.BoatShop, 8, function()
                if os.clock() < nextProgress then return end
                nextProgress = os.clock() + 1
                local _, _, root = Session.getCharacter()
                if root then
                    local remaining = (root.Position - CONFIG.BoatShop.Position).Magnitude
                    report("BOAT_DOCK", "working", ("Đang tới bến: còn %.0f studs, đã %.0fs, ước tính %.0fs; chưa gửi BuyBoat")
                        :format(remaining, os.clock() - began, remaining / CONFIG.CharacterSpeed))
                end
            end)
            -- RPC mua chấp nhận ≤8; không bắt một actor đang đứng hợp lệ phải đạt release 7 của tween.
            if not moved and not atDock(run) then return nil, tostring(code) .. ": " .. tostring(text) end
        end
        if atDock(run) then report("BOAT_DOCK_READY", "working", "Đã ở bến trong 8 studs; kiểm tra owned boat trước BuyBoat") end
        while Session.active(run) do
            if not Broker.prepareFresh(run) then
                if not Session.sleep(run, 0.5) then return nil, "CANCELLED" end
            else
                boat = Boat.find()
                if boat then
                    local purchase = Gate.buy
                    if Gate.needsFresh and (not purchase or not purchase.issued or not purchase.before
                        or purchase.before[boat] or purchase.actor ~= Session.character) then
                        return nil, "FRESH_BOAT_IDENTITY_NOT_CONFIRMED"
                    end
                    if purchase and purchase.issued and purchase.before and not purchase.before[boat] then purchase.observed = boat end
                    if Gate.needsFresh then Session.danger6Boat = nil end -- Tàu mới không kế thừa trạng thái đỗ của tàu đời cũ.
                    Gate.needsFresh, Gate.freshAfterRPC, Session.boat = false, false, boat
                    return boat -- Real owned model identity + live HP + seat is the purchase proof, not ACK.
                end
                local purchase = Gate.buy
                if purchase and purchase.issued then
                    local job = Gate.nativeJob
                    if job and not job.done then Broker.await(run, job) end
                    if not Session.active(run) then return nil, "CANCELLED" end
                    boat = Boat.find()
                    if not boat and purchase.result == false and purchase.returnedAt
                        and os.clock() - purchase.returnedAt >= CONFIG.SpawnSeconds then
                        -- Explicit false permits a delayed dock recheck/retry; it is never completion.
                        -- Positive/nil/error replies do not take this branch and retain the issued tombstone.
                        Gate.buy = nil
                        report("BUY_REJECTED_RECHECK", "wait", "Server false, no new owned model after settlement; waiting buy cooldown before retry")
                    elseif not boat then
                        report("BUY_RECONCILE", "wait", "Dispatched BuyBoat: waiting for actual new owned Model/HP/VehicleSeat; no duplicate send")
                    end
                else
                    local gap = CONFIG.BuyGap - (os.clock() - (Gate.lastBuyAt or -math.huge))
                    if gap > 0 then
                        report("BUY_COOLDOWN", "wait", "Waiting guarded purchase cooldown")
                    elseif atDock(run) then
                        local before = ownedSet()
                        if Gate.needsFresh then for model in pairs(before) do Gate.obsolete[model] = true end end
                        purchase = { issued = false, result = nil, before = before, actor = Session.character }
                        Gate.buy = purchase
                        local job, why = Broker.dispatch(run, "CommF_", table.pack("BuyBoat", CONFIG.BoatType),
                            function() return atDock(run) and not Boat.find() end, "BUY_RPC", purchase)
                        if job then Broker.await(run, job)
                        elseif not purchase.issued then Gate.buy = nil; report("BUY_WAIT", "wait", tostring(why)) end
                    else
                        local back, why = Movement.moveBlocking(run, CONFIG.BoatShop, 8)
                        if not back then return nil, tostring(why) end
                    end
                end
                if not Session.sleep(run, 0.3) then return nil, "CANCELLED" end
            end
        end
        return nil, "CANCELLED"
    end

    function Event.finish(picked, current)
        if picked.ended then return end
        picked.ended, Session.seen[picked.model] = true, true
        Gate.encounters = (Gate.encounters or 0) + 1 -- Chỉ chẩn đoán; encounter/mất dấu không được tính kill hoặc gọi về Dojo.
        if current and current.hp <= 0 and (picked.firstHP or picked.hp or 0) > 0 and (picked.activated or 0) > 0 then
            Gate.localDeaths = (Gate.localDeaths or 0) + 1
            Session.confirmations = Gate.localDeaths
            report("LOCAL_DEATH_UNVERIFIED", "working", "Observed same Humanoid HP>0 to HP<=0 after original attack; this is NOT Yellow credit")
        else
            report("ENCOUNTER_LOST", "wait", "Target died before input or despawned/changed refs; no local kill credit")
        end
        Session.lastTarget, Session.lockedTarget, Session.target = picked, nil, nil
    end
    function Event.engage(run, picked, boat)
        if picked.kind ~= "humanoid" then return false, "NON_ATTACK_TARGET" end
        local initial = Event.current(picked)
        if not initial or initial.hp <= 0 then Event.finish(picked, initial); return true end
        if Session.lockedTarget ~= picked then
            picked.firstHP, picked.activated, picked.damageAt = initial.hp, 0, os.clock()
            Session.lockedTarget, Session.target = picked, picked
            Session.attempts = Session.attempts + 1
        end
        -- Acquisition prep is immediate BEFORE unseat/motion; Buso starts asynchronously and never blocks follow.
        Event.equip(run)
        Combat.ensureBuso(run)
        local departedSeat, lastHP, nextSample = nil, initial.hp, 0
        while Session.active(run) do
            local current = Event.current(picked)
            if not current or current.hp <= 0 then
                Event.finish(picked, current)
                Movement.cancelHold(run)
                return true
            end
            -- Once locked, acquisition radius/time budgets never switch this still-live mob.
            if current.hp < lastHP - 0.01 then picked.damageAt = os.clock() end
            lastHP, picked.hp = current.hp, current.hp
            local char, hum, root = Session.getCharacter()
            if char ~= Session.character or not root then return false, "ACTOR_CHANGED" end
            local seat = boat and Boat.seat(boat)
            do
                local tool, equipReason = Event.equip(run)
                Combat.ensureBuso(run)
                local detached = Movement.detached(char, hum, root, departedSeat)
                if not detached then
                    local left, code, text, previous = Movement.leaveSeat(run, seat)
                    if not left then
                        report("TARGET_UNSEAT_WAIT", "wait", tostring(code) .. ": " .. tostring(text))
                        if not Session.sleep(run, 0.2) then return false, "CANCELLED" end
                    else departedSeat, nextSample = previous, 0 end
                else
                    local now = os.clock()
                    if now >= nextSample then
                        nextSample = now + CONFIG.FollowSeconds
                        -- Continuously sampled live aim, same retained proxy/BV/collision ledger, 2-stud hysteresis.
                        local followed, why = Movement.followStep(run,
                            CFrame.new(current.root.Position + Vector3.new(0, 12, 0)), departedSeat)
                        if not followed then report("TARGET_FOLLOW_RECOVER", "wait", tostring(why) .. "; retain same live target") end
                    end
                    if not tool then
                        report("TALON_PREP_WAIT", "wait", tostring(equipReason) .. "; retain same live target")
                    elseif tool.Enabled == false then
                        report("TOOL_DISABLED_WAIT", "wait", "Dragon Talon is disabled; do not force Enabled, retain same live target")
                    elseif now >= (picked.cooldownUntil or 0) and (root.Position - current.root.Position).Magnitude <= CONFIG.CombatRange then
                        -- Actual live actor range + natural detachment, NOT isHolding/settle or a sampled snapshot arrival.
                        local sent, why = Combat.attack(run, picked, tool)
                        if sent then
                            picked.activated, Session.attacks = (picked.activated or 0) + 1, Session.attacks + 1
                            report("EVENT_COMBAT", "working", "Original Dragon Talon protocol on one sticky live mob: " .. picked.model.Name)
                        elseif why ~= "COOLDOWN" and why ~= "BUSO_PENDING" then
                            report("COMBAT_RECOVER", "wait", tostring(why) .. "; same target, no alternate attack protocol")
                        end
                    end
                    if (picked.activated or 0) >= 2 and now - (picked.damageAt or now) >= CONFIG.NoDamageSeconds then
                        picked.cooldownUntil, picked.damageAt = now + 2, now
                        report("NO_DAMAGE_WAIT", "wait", "No recent HP damage; cool down/recheck original protocol without abandoning the live target")
                    end
                end
            end
            if not Session.sleep(run, 0.05) then return false, "CANCELLED" end
        end
        return false, "CANCELLED"
    end

    local function questAtDojo(run)
        local char, _, root = Session.getCharacter()
        if not Session.active(run) or char ~= Session.character or not root or inSubmergedRegion(root.Position)
            or (root.Position - DOJO.Position).Magnitude > 8 or char:FindFirstChild("AntiMover")
            or (Host.otherMotion and Host.otherMotion()) then return false end
        local ok, tagged = pcall(function() return Services.CollectionService:HasTag(char, "Teleporting") end)
        if not ok then Session.latchPermission(tagged); return false end
        return not tagged
    end
    function Flow.requestQuest(run)
        local job, why = Broker.dispatch(run, "Dojo", table.pack({ NPC = "Dojo Trainer", Command = "RequestQuest" }),
            function() return questAtDojo(run) end, "DOJO_REQUEST_QUEST")
        if not job then return nil, why end
        local ok, reply = Broker.await(run, job)
        if not ok then return nil, reply == false and "DOJO_REQUEST_REJECTED" or tostring(reply) end
        Gate.lastDojoAt = os.clock()
        local q = type(reply) == "table" and reply.Quest
        local progress = type(q) == "table" and tonumber(q.Progress)
        local goal = type(q) == "table" and tonumber(q.Goal)
        if type(q) ~= "table" or q.BeltName ~= "Yellow" or not progress or progress ~= progress
            or progress < 0 or progress > 9007199254740991 or not goal or goal ~= goal or goal < 1 or goal > 9007199254740991 then
            return nil, "DOJO_YELLOW_SCHEMA_UNAVAILABLE" -- Wait at Dojo. No fake goal and no farming on a guessed quest.
        end
        return { BeltName = "Yellow", Progress = progress, Goal = goal, observedAt = os.clock(), actor = Session.character }
    end
    function Flow.claim(run, quest)
        local ledger = Gate.claim
        if not quest or quest.BeltName ~= "Yellow" or quest.Progress < quest.Goal or quest.actor ~= Session.character
            or not questAtDojo(run) then return false, "YELLOW_GOAL_NOT_VALID" end
        if ledger.issued and ledger.result == nil then
            report("CLAIM_UNCONFIRMED", "wait", "Prior Claim pending/error/nil ambiguity retains its tombstone; no resend")
            return true
        end
        if ledger.attemptedTrip >= ledger.completedTrips then return true end
        -- A settled positive/false reply allows another claim only after a fresh completed sea-work trip AND fresh valid goal.
        -- The trip marker is a scheduling anti-duplicate token, never server kill/Goal evidence.
        ledger.issued = false -- Only safe here: prior call settled and a distinct completed trip is certified above.
        local job, why = Broker.dispatch(run, "Dojo", table.pack({ NPC = "Dojo Trainer", Command = "ClaimQuest" }),
            function() return questAtDojo(run) and quest.actor == Session.character
                and quest.BeltName == "Yellow" and quest.Progress >= quest.Goal and os.clock() - quest.observedAt <= 10 end,
            "CLAIM_RPC", ledger)
        if not job then return false, why end
        local ok, reply = Broker.await(run, job)
        if not job.dispatched then return false, tostring(reply) end
        if not ok and reply ~= false then report("CLAIM_UNCONFIRMED", "wait", "Claim transport ambiguity: retain tombstone; inventory alone can prove done")
        elseif reply == false then report("CLAIM_REJECTED", "wait", "Server false is not Yellow completion; continue work before a new claim")
        else report("CLAIM_SETTLE", "wait", "Claim returned; waiting for cached real inventory, never using ACK as completion") end
        local deadline = os.clock() + 5
        while Session.active(run) and not owned(inventory()) and os.clock() < deadline do task.wait(0.25) end
        return true
    end
    local function returnAfterLocalGoal()
        if (Gate.localDeaths or 0) < CONFIG.LocalGoal then return false end
        if not Gate.returnCheckpoint then
            Gate.returnCheckpoint, Gate.seaTripActive = true, false
            Gate.claim.completedTrips = math.min(1000000, Gate.claim.completedTrips + 1)
        end
        Movement.cancel(); Boat.release("dojo-local-goal")
        report("RETURN_DOJO_LOCAL_GOAL", "working", ("Đã giết đủ %d mob biển; về Dojo đọc quest/Goal rồi xét Claim. Chỉ inventory Yellow mới DONE."):format(CONFIG.LocalGoal))
        return true
    end
    function Flow.runSea(run, boat)
        while Session.active(run) do
            if Gate.obsolete[boat] or not boat.Parent or not Boat.ownerMatches(boat) or not Boat.seat(boat)
                or (Boat.health(boat) or 0) <= 0 then
                Session.boat = nil
                Gate.obsolete[boat] = true
                if Gate.buy and Gate.buy.observed == boat then Gate.buy = nil end -- Fulfilled purchase, now definitively lost.
                return false, "BOAT_LOST_RECOVER_DOCK"
            end
            local current = Session.lockedTarget and Event.current(Session.lockedTarget)
            if Session.lockedTarget and (not current or current.hp <= 0) then Event.finish(Session.lockedTarget, current) end
            if not Session.lockedTarget and (Gate.localDeaths or 0) >= CONFIG.LocalGoal then
                returnAfterLocalGoal()
                return true
            end
            local seat = Boat.seat(boat)
            local _, hum = Session.getCharacter()
            local seated = hum and hum.Sit and hum.SeatPart == seat and seat.Occupant == hum
            if seated and Danger.read() == 6 then Session.danger6Boat = boat end
            local parked = Session.danger6Boat == boat
            if parked and not Session.lockedTarget then
                -- D6: xong mục tiêu thì về ghế trước khi chọn mục tiêu kế tiếp.
                if not seated then
                    local boarded, code, text = Event.returnToBoat(run, boat)
                    if not boarded then return false, code or "RETURN_BOAT_FAILED", text end
                    seat = Boat.seat(boat)
                    if not seat then return false, "RETURN_BOAT_CHANGED" end
                end
            end
            local picked = Session.lockedTarget or Event.find(seat.Position)
            if picked then
                local ok, why = Event.engage(run, picked, boat)
                if not ok then return false, why end
            elseif parked then
                report("WAIT_DANGER6_MOB", "wait", "Đã tới Danger 6; tàu dừng tuần tra, ngồi chờ mob biển hợp lệ.")
            else
                local boarded, code, text = Boat.board(run, boat)
                if not boarded then return false, tostring(code) .. ": " .. tostring(text) end
                Session.segments = Session.segments + 1
                local sailed, why, text = Boat.tweenShip(run, boat)
                if not sailed then return false, tostring(why) .. ": " .. tostring(text) end
                -- Số chặng chỉ chia lượt tuần tra; không được dùng để gọi về Dojo.
                if Session.segments >= CONFIG.MaxSegments then
                    Session.segments = 0
                end
            end
            if not Session.sleep(run, 0.1) then return false, "CANCELLED" end
        end
        return false, "CANCELLED"
    end
    function Flow.cycle(run)
        local outside, why = SubmergedExit:EnsureOutside(function() return Session.active(run) end, OWNER)
        if not outside then return false, "SHARED_SUBMERGED_EXIT: " .. tostring(why) end
        if outside.character ~= Session.character then return false, "TRANSPORT_CHANGED_ACTOR" end
        local sticky = Session.lockedTarget and Event.current(Session.lockedTarget)
        if not (sticky and sticky.hp > 0) and (Gate.localDeaths or 0) >= CONFIG.LocalGoal then
            -- Giữ đủ kill nếu chết ngay sau mốc; hoàn tất checkpoint cũ đúng một lần trước khi về.
            if not Gate.returnCheckpoint then returnAfterLocalGoal() end
            Movement.cancelHold(run); Boat.release("dojo-local-goal")
            report("DOJO_TRAVEL", "working", ("Đã giết đủ %d mob biển; về Dojo đọc quest/Goal và Claim khi đủ điều kiện"):format(CONFIG.LocalGoal))
            local reached, code, text = Movement.moveBlocking(run, DOJO, 8)
            if not reached then return false, tostring(code) .. ": " .. tostring(text) end
            local quest, problem = Flow.requestQuest(run)
            if not quest then
                report("DOJO_GOAL_WAIT", "wait", tostring(problem) .. "; wait/retry at Dojo, no fake Goal or claim")
                Session.sleep(run, 2)
                return true
            end
            if owned(inventory()) then return true end
            if quest.Progress >= quest.Goal then
                local ok, claimWhy = Flow.claim(run, quest)
                if not ok then return false, claimWhy end
                if owned(inventory()) then return true end
            end
            Gate.returnCheckpoint = false
            Gate.seaTripActive, Gate.localDeaths, Gate.encounters = true, 0, 0
            Gate.trip = math.min(1000000, (Gate.trip or 0) + 1)
            Session.confirmations, Session.segments = 0, 0
            report("SEA_TRIP", "working", ("Yellow Goal %.0f/%.0f; chưa có belt thì đi biển làm tiếp"):format(quest.Progress, quest.Goal))
        elseif not Gate.seaTripActive then
            -- Lượt đầu hoặc sau chết: đi mua/lên tàu, không có bước Dojo trước chuyến biển.
            Gate.returnCheckpoint, Gate.seaTripActive = false, true
            Gate.trip = math.min(1000000, (Gate.trip or 0) + 1)
            Session.confirmations, Session.segments = Gate.localDeaths or 0, 0
            report("SEA_TRIP", "working", ("Đi thuyền tìm mob biển; chỉ giết đủ %d mới về Dojo"):format(CONFIG.LocalGoal))
        end
        local boat = Session.boat
        if Gate.needsFresh or not boat or not boat.Parent or Gate.obsolete[boat] or (Boat.health(boat) or 0) <= 0 or not Boat.ownerMatches(boat) then
            boat, why = Flow.acquireBoat(run)
            if not boat then return false, why end
        end
        Session.boat = boat
        return Flow.runSea(run, boat)
    end

    local api = {}
    function api:Start()
        if Session.destroyed or Session.workerAlive then return false end
        if Gate.permission or HostDrain.blockedReason or uncertified then
            report("BLOCKED", "blocked", Gate.permission or HostDrain.blockedReason or uncertified)
            return false
        end
        Session.workerAlive = true
        task.spawn(function()
            while available() do
                local snapshot = inventory()
                if owned(snapshot) then
                    Session.stop("Actual inventory contains Dojo Belt (Yellow)")
                    report("DONE", "done", "Actual cached inventory byName['Dojo Belt (Yellow)'] > 0; Yellow P2T2 complete")
                    break
                elseif Gate.permission or HostDrain.blockedReason or Gate.movementCleanupError then
                    Movement.cancel(); Boat.release("blocked")
                    report("BLOCKED", "blocked", Gate.permission or HostDrain.blockedReason or Gate.movementCleanupError)
                    break -- Permission is an immediate latch, never a retry/bypass loop.
                elseif not snapshot.valid then
                    report("WAIT_INVENTORY", snapshot.blocked and "blocked" or "wait", snapshot.reason or "Waiting for actual inventory snapshot")
                elseif not taskReady() or (Host.otherMotion and Host.otherMotion()) then
                    report("WAIT_CHECKPOINT", "wait", "Waiting for host baseReady + exact route highest1 / Phase2 / Task2 and foreign motion release")
                else
                    local character, hum, root = Session.getCharacter()
                    if character then
                        bindActor(character, hum, root)
                        Session.generation = Session.generation + 1
                        local run = Session.generation
                        Session.running, Session.busy = true, true
                        local ok, result, problem = pcall(Flow.cycle, run)
                        Session.running, Session.busy = false, false
                        Movement.cancel(); Boat.release("cycle-end")
                        local current, currentHum, currentRoot = Session.getCharacter()
                        if current ~= character or currentHum ~= hum or currentRoot ~= root or hum.Health <= 0 then
                            Session.lifeLost(character, hum, root)
                        end
                        if Gate.permission then report("BLOCKED", "blocked", Gate.permission)
                        elseif not ok then
                            if not Session.latchPermission(result) then report("RECOVER", "wait", Session.clean(result) .. "; retain work/side-effect ledgers") end
                        elseif not result and available() then report("RECOVER", "wait", tostring(problem) .. "; waiting/rechecking, not complete") end
                    else
                        if Session.character then Session.lifeLost(Session.character) end
                        report("WAIT_ACTOR", "wait", "Waiting for live character; previous-life boat instances stay obsolete")
                    end
                end
                task.wait(0.5)
            end
            Session.running, Session.busy, Session.workerAlive = false, false, false
            Movement.cancel(); Boat.release("worker-end")
        end)
        return true
    end
    function api:GetSnapshot() return cached end -- PURE CACHE ONLY: no inventory/HUD/physics/IO readers here.
    function api:Busy()
        return Session.busy or Session.prepCount > 0 or Movement.isMoving() or Session.ship ~= nil
            or Gate.movementCleanupState ~= nil or Gate.shipCleanupState ~= nil or Gate.movementCleanupError ~= nil
            or (Gate.nativeJob ~= nil and not Gate.nativeJob.done)
    end
    function api:HasPending()
        return Session.workerAlive or Session.prepCount > 0 or Gate.movementCleanupState ~= nil
            or Gate.shipCleanupState ~= nil or Gate.movementCleanupError ~= nil
            or (Gate.nativeJob ~= nil and not Gate.nativeJob.done)
    end
    function api:PauseActor(character)
        Session.lifeLost(character or Session.character or Gate.lastActor)
    end
    function api:Retry()
        if Session.destroyed or Gate.permission or HostDrain.blockedReason or Gate.movementCleanupError
            or (Gate.nativeJob and not Gate.nativeJob.done) then return false end
        -- No permission, BuyBoat ambiguity, Claim tombstone, obsolete boat or needsFresh state is ever cleared.
        report("RETRY_READY", "wait", "Recheck checkpoints; all actual native-call and side-effect ledgers retained")
        if not Session.workerAlive then return self:Start() end
        return true
    end
    function api:Destroy()
        if Session.destroyed then return end
        Session.stop("Host teardown")
        Session.destroyed = true
        for _, c in ipairs(Session.connections) do pcall(function() c:Disconnect() end) end
        for _, c in ipairs(Session.actorConnections) do pcall(function() c:Disconnect() end) end
        -- workerAlive/prepCount/nativeJob are NOT falsified here: their real coroutine completions own them.
    end
    return table.freeze(api)
end

-- [09F] ORANGE P2T3 — CLIENT ACK / DIRECT DOJO CLAIM / SOFT USERID RESUME
-- Inline Orange P2T3 service; protocol P2T3_CONTRACT.md v1. No automatic start, GUI, file state, loader or permission fallback.
-- Source-backed game adapters: BanChinhCanLam.txt 75-84, 5892-6123 (normal RPCs, seat coordinates, Main.Trade visibility).
-- Default LEGACY client-ACK offers and direct post-trade Dojo Claim. ACK evidence is labelled honestly; incoming offer is a PLAN, not a GUI observation.
local function createOrangeLocalService(Host)
    local OWNER, BELT = "OrangeP2T3", "Dojo Belt (Orange)"
    local Player, PlayerGui, MainCONFIG = player, playerGui, CONFIG
    local HttpService = game:GetService("HttpService")
    local PlayersService = game:GetService("Players")
    local Storage = game:GetService("ReplicatedStorage")
    local Tags = game:GetService("CollectionService")
    local DOJO = CFrame.new(5862.036621, 1208.302124, 872.385437)
    local WAITING = CFrame.new(-12545.984375, 337.190063, -7546.318848)
    local SEATS = {
        CFrame.new(-12591.058594, 337.443481, -7544.756836), CFrame.new(-12602.312500, 337.442780, -7544.756836),
        CFrame.new(-12602.312500, 337.442780, -7556.756836), CFrame.new(-12591.058594, 337.443481, -7556.756836),
        CFrame.new(-12591.058594, 337.443481, -7568.756836), CFrame.new(-12602.312500, 337.442780, -7568.756836),
    }
    local TTL, HEARTBEAT, IO_TIMEOUT, MAX_INTEGER = 240, 3, 15, 9007199254740991
    local function integer(n, low, high)
        return type(n) == "number" and n == n and n >= low and n <= high and n % 1 == 0
    end
    local function number(n, low, high)
        return type(n) == "number" and n == n and n >= low and n <= high
    end
    local function stringField(value, maximum)
        return type(value) == "string" and #value > 0 and #value <= (maximum or 128) and not value:find("[%c]")
    end
    local FRUIT_ALIASES = { kilo = "rocket", chop = "blade", falcon = "eagle", revive = "ghost", barrier = "creation", door = "portal",
        string = "spider", rumble = "lightning", paw = "pain", soul = "spirit", leopard = "tiger",
        dragonclassic = "dragon (classic)", ["dragon classic"] = "dragon (classic)" }
    local CANONICAL_LABELS = {}
    for _, label in ipairs({ "Rocket", "Spin", "Blade", "Spring", "Bomb", "Smoke", "Spike", "Flame", "Ice", "Sand", "Dark", "Eagle",
        "Diamond", "Light", "Rubber", "Ghost", "Magma", "Quake", "Buddha", "Love", "Creation", "Spider", "Sound", "Phoenix", "Portal",
        "Lightning", "Pain", "Blizzard", "Gravity", "Mammoth", "T-Rex", "Dough", "Shadow", "Venom", "Gas", "Spirit", "Tiger", "Yeti",
        "Kitsune", "Control", "Dragon", "Dragon (Classic)" }) do CANONICAL_LABELS[label:lower()] = label end
    local function fruitBase(name)
        local base = name:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "):gsub(" [Ff][Rr][Uu][Ii][Tt]$", "")
        -- Source-backed engine A-A names ONLY when both halves are identical and resolve to a known physical type.
        for split = 1, #base do
            if base:sub(split, split) == "-" then
                local left, right = base:sub(1, split - 1), base:sub(split + 1)
                local key = FRUIT_ALIASES[left:lower()] or left:lower()
                if left:lower() == right:lower() and CANONICAL_LABELS[key] then base = left; break end
            end
        end
        return base
    end
    local function wireFruitName(name)
        local base = fruitBase(name)
        local key = FRUIT_ALIASES[base:lower()] or base:lower()
        return (CANONICAL_LABELS[key] or base) .. " Fruit" -- Display aliases only; unknown names remain inventory, no rarity/value allowlist.
    end
    local function fruitKey(name)
        return type(name) == "string" and wireFruitName(name):lower() or nil
    end
    local function isPermission(value)
        if type(value) == "table" then
            for _, key in ipairs({ "Error", "Message", "Code", "Status" }) do
                if type(value[key]) == "string" and isPermission(value[key]) then return true end
            end
            return false
        end
        local text = tostring(value or ""):lower()
        for _, word in ipairs({ "permission", "identity", "security", "access denied", "unauthorized", "not authorized",
            "not permitted", "capability", "forbidden" }) do if text:find(word, 1, true) then return true end end
        return false
    end
    local function cloneMap(map)
        local out = {}; for key, value in pairs(map or {}) do out[key] = value end; return out
    end
    local destroyed, started, epoch, actionActive, actor, actionThread, heartbeatThread, pumpThread = false, false, 0, false, nil, false, false, false
    local cached = table.freeze({ state = "wait", badge = "WAIT", stage = "WAIT_REGISTER", detail = "Orange: not started",
        runtimeDetail = "Orange: not started", sampledAt = os.clock() })
    local R = HostDrain.orangeP2T3
    local badRuntime
    if R ~= nil and (type(R) ~= "table" or R.version ~= 1 or R.userId ~= Player.UserId
        or not integer(R.sequence, 0, MAX_INTEGER - 1) or not stringField(R.sessionId)
        or not integer(R.localEpoch or 0, 0, MAX_INTEGER - 1) or type(R.queue) ~= "table"
        or type(R.acknowledgements) ~= "table" or type(R.claim) ~= "table" or type(R.hop) ~= "table"
        or type(R.requireReconcile) ~= "boolean" or type(R.uncertain) ~= "boolean"
        or (R.attempt ~= nil and (type(R.attempt) ~= "table" or type(R.attempt.intentReserved) ~= "boolean"
            or type(R.attempt.nativeIssued) ~= "boolean" or not number(R.attempt.expiresAt, 0, MAX_INTEGER)))
        or (R.nativeJob ~= nil and (type(R.nativeJob) ~= "table" or type(R.nativeJob.done) ~= "boolean"))
        or (R.httpJob ~= nil and (type(R.httpJob) ~= "table" or type(R.httpJob.done) ~= "boolean"))) then
        badRuntime = "ORANGE_RUNTIME_UNCERTIFIED"
    end
    if R == nil or badRuntime then
        R = { version = 1, userId = Player.UserId, sequence = 0, sessionId = "", createdAt = os.clock(),
            lastValidAt = 0, expiresAt = os.clock() + TTL, localEpoch = 0, requireReconcile = badRuntime ~= nil,
            uncertain = badRuntime ~= nil, registered = false, freshEntryEligible = badRuntime == nil,
            acknowledgements = {}, queue = {}, claim = {}, hop = {} }
        if not badRuntime then HostDrain.orangeP2T3 = R end
    end
    R.queue, R.acknowledgements, R.claim, R.hop = R.queue or {}, R.acknowledgements or {}, R.claim or {}, R.hop or {}
    R.localEpoch = (R.localEpoch or 0) + 1
    local ownerEpoch = R.localEpoch
    local function available()
        return not destroyed and alive and BeltHost.alive() and Host.gui and Host.gui.Parent == PlayerGui
            and R.localEpoch == ownerEpoch and HostDrain.orangeP2T3 == R
    end
    local function pendingNative() return R.nativeJob ~= nil and not R.nativeJob.done end
    local function pendingHttp() return R.httpJob ~= nil and not R.httpJob.done end
    local function ownPendingHttp() return R.httpJob ~= nil and not R.httpJob.done and R.httpJob.ownerEpoch == ownerEpoch end
    local function report(stage, state, detail)
        local attempt = R.attempt
        cached = table.freeze({ state = state, badge = state == "done" and "DONE" or (state == "blocked" and "BLOCKED"
            or (state == "working" and "WORKING" or "WAIT")), stage = stage,
            detail = tostring(detail or ""), runtimeDetail = "Orange " .. stage .. ": " .. tostring(detail or ""),
            teamId = R.job and R.job.teamId, role = R.job and R.job.role, round = R.job and R.job.round,
            rpcPending = pendingNative(), httpPending = pendingHttp(), registered = R.registered == true and not R.permission
                and R.lastHeartbeatAt ~= nil and os.clock() - R.lastHeartbeatAt < 15,
            uncertain = R.uncertain == true, accepted = attempt and attempt.nativeIssued == true or false,
            retryable = false, httpProvider = R.transportName, offerVerification = "client_ack", sampledAt = os.clock() })
    end
    local function releaseMotion()
        local ok, err = pcall(Movement.cancel, OWNER)
        if not ok then
            R.cleanupError = R.cleanupError or "ORANGE_MOVEMENT_CLEANUP_FAILED"
            if isPermission(err) then R.permission = R.permission or "ORANGE_CLEANUP_PERMISSION" end
        end
    end
    local function block(stage, why, permission)
        R.blocked = stage .. ": " .. tostring(why)
        if permission then
            R.permission = R.permission or stage
            -- Optional presence/native trade permission is isolated to Orange; never poison earlier phase HostDrain gates.
        end
        epoch = epoch + 1
        actionActive = false
        releaseMotion()
        report(stage, "blocked", R.blocked)
    end
    local function inventory() return SharedInventoryService:GetSnapshot() end
    local function orangeOwned(snapshot)
        return snapshot ~= nil and snapshot.valid == true and type(snapshot.byName) == "table" and (snapshot.byName[BELT] or 0) > 0
    end
    local function fruits(snapshot)
        if not snapshot or not snapshot.valid or type(snapshot.groups) ~= "table"
            or (snapshot.groups["Blox Fruit"] ~= nil and type(snapshot.groups["Blox Fruit"]) ~= "table")
            or not number(snapshot.sampledAt, 0, MAX_INTEGER) then
            return nil, "FRESH_FRUIT_SNAPSHOT_UNAVAILABLE"
        end
        local list, map, names = {}, {}, {}
        for name, quantity in pairs(snapshot.groups["Blox Fruit"] or {}) do
            if not stringField(name, 96) or not integer(quantity, 0, 1000000) then return nil, "FRUIT_QUANTITY_SCHEMA_INVALID" end
            local key = fruitKey(name)
            if map[key] ~= nil then return nil, "FRUIT_NAME_COLLISION" end
            map[key], names[key] = quantity, name
            if quantity > 0 then list[#list + 1] = { name = wireFruitName(name), quantity = quantity } end
        end
        table.sort(list, function(a, b) return a.name < b.name end)
        if #list > 64 then return nil, "FRUIT_TYPE_LIMIT_EXCEEDED" end
        return { list = list, map = map, names = names, sampledAt = snapshot.sampledAt }
    end
    local function actorNow()
        local character = Player.Character
        local hum = character and character:FindFirstChildOfClass("Humanoid")
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not character or not character:IsDescendantOf(workspace) or not hum or hum.Parent ~= character or hum.Health <= 0
            or not root or not root:IsA("BasePart") or root.Parent ~= character then return nil end
        return { character = character, humanoid = hum, root = root }
    end
    local function sameActor(a, b)
        return a and b and a.character == b.character and a.humanoid == b.humanoid and a.root == b.root
    end
    local function gameLocked(a)
        if not a or a.root.Anchored or a.character:FindFirstChild("AntiMover") then return true end
        local ok, tagged = pcall(function() return Tags:HasTag(a.character, "Teleporting") end)
        if not ok then
            if isPermission(tagged) then block("GAME_TAG_PERMISSION", "Teleporting tag access denied; no fallback", true) end
            return true
        end
        return tagged == true
    end
    local function admitted()
        if not available() or R.blocked or R.permission or R.cleanupError or MainCONFIG.tradeEnabled == false
            or not Host.baseReady() or not BeltHost.phase1Allowed() or SeaDetector.read().number ~= 3
            or not Player.Team or Player.Team.Name ~= MainCONFIG.team then return false end
        local snapshot = inventory()
        if not snapshot.valid or orangeOwned(snapshot) then return false end
        local route = DojoBeltProgress:Resolve(snapshot)
        return route.valid and route.highest == 2 and route.phase == 2 and route.task == 3
    end
    local function workPermit(run, bound)
        return run == epoch and admitted() and sameActor(bound, actorNow()) and not gameLocked(bound)
            and not (Host.otherMotion and Host.otherMotion())
        -- Native/HTTP pending are send gates only, never foreign-motion/actor predicates.
    end
    local function roundKey(job)
        return job and table.concat({ tostring(R.serverEpoch or ""), job.teamId, tostring(job.generation), tostring(job.round) }, "|") or nil
    end
    local function completedAuthorization(job)
        local saved = R.completedTrade
        if job and job.stage == "dojo" and not job.acceptUncertain and (job.tradeCompleted
            or (R.attempt and R.attempt.confirmed and R.attempt.key == roundKey(job))) then
            if not saved or saved.key ~= roundKey(job) then
                saved = { key = roundKey(job), job = cloneMap(job), at = os.clock(), expiresAt = os.clock() + TTL }
                R.completedTrade = saved
            end
        end
        if saved and saved.expiresAt > os.clock() and (not job or saved.key == roundKey(job)) then return saved end
        return nil
    end
    local function commandKey(job)
        return job and table.concat({ roundKey(job), job.commandId }, "|") or nil
    end
    local function commandIdentityValid(run, bound, job)
        local current = R.job
        return workPermit(run, bound) and current and commandKey(current) == commandKey(job)
            and R.lastHeartbeatAt and os.clock() - R.lastHeartbeatAt < 15
            and R.serverNow and R.serverSampleAt and R.serverNow + (R.serverUncertaintyMs or 0)
                + (os.clock() - R.serverSampleAt) * 1000 < job.leaseExpiresAt
            and game.PlaceId == job.placeId
    end
    local function commandPermit(run, bound, job)
        return not R.requireReconcile and commandIdentityValid(run, bound, job)
    end
    local function requireReconcile(reason, uncertain, keepFreshEntry)
        local wasRequired = R.requireReconcile
        R.requireReconcile, R.reconcileAt = true, R.reconcileAt or tick()
        R.reconcileReason = reason
        if not keepFreshEntry and reason ~= "SERVER_RECONCILIATION_REQUIRED" then R.freshEntryEligible = false end
        if uncertain then R.uncertain = true end
        if not wasRequired then epoch = epoch + 1 end
        releaseMotion()
        report("RECONCILE_REQUIRED", "wait", reason .. "; refresh actual runtime/server state, never replay an unresolved accept")
    end

    -- Select HTTP transport ONCE at startup (same executor requester lookup as BanChinhCanLam.txt).
    local function findHttpRequester()
        local env = _G
        if type(getgenv) == "function" then
            local ok, genv = pcall(getgenv)
            if ok and type(genv) == "table" then env = genv end
        end
        local okFenv, scriptEnv = pcall(getfenv, 0)
        local function lookup(name)
            local value = type(env) == "table" and env[name] or nil
            if type(value) == "function" then return value end
            if okFenv and type(scriptEnv) == "table" and type(scriptEnv[name]) == "function" then return scriptEnv[name] end
            if env ~= _G and type(_G) == "table" and type(_G[name]) == "function" then return _G[name] end
            return nil
        end
        local direct = lookup("request")
        if direct then return direct, "request" end
        direct = lookup("http_request")
        if direct then return direct, "http_request" end
        for _, name in ipairs({ "syn", "http" }) do
            local provider = type(env) == "table" and env[name] or nil
            if type(provider) ~= "table" and okFenv and type(scriptEnv) == "table" then provider = scriptEnv[name] end
            if type(provider) ~= "table" and env ~= _G and type(_G) == "table" then provider = _G[name] end
            if type(provider) == "table" and type(provider.request) == "function" then
                return provider.request, name .. ".request"
            end
        end
        return nil, nil
    end
    local baseURL = tostring(MainCONFIG.tradeBaseUrl or "http://127.0.0.1:3407"):gsub("/+$", "")
    local apiToken = MainCONFIG.tradeApiToken
    local transport, transportName = Host.httpTransport, "Host.httpTransport"
    if transport == nil then transport, transportName = MainCONFIG.tradeHttpTransport, "CONFIG.tradeHttpTransport" end
    if transport == nil then
        local reqFn, reqName = findHttpRequester()
        if reqFn then transport, transportName = reqFn, reqName end
    end
    if transport == nil and type(HttpService.RequestAsync) == "function" then
        transport, transportName = function(request) return HttpService:RequestAsync(request) end, "HttpService.RequestAsync"
    end
    local previousTransport = R.transportName
    R.transportName = transportName -- Provider label ONLY; never token, closure contents or credentials.
    if R.permission == "HTTP_TRANSPORT_UNAVAILABLE" and type(transport) == "function"
        and previousTransport ~= transportName and R.sequence == 0 and not R.attempt and not R.uncertain then
        R.blocked, R.permission, R.lastHttpError = nil, nil, nil
        if R.reconcileReason == "HTTP_MUTATION_OUTCOME_UNKNOWN" then
            R.requireReconcile, R.reconcileAt, R.reconcileReason, R.freshEntryEligible = false, nil, nil, true
        end
    end
    local function httpUnavailable(value)
        local text = tostring(value or ""):lower()
        for _, phrase in ipairs({ "http requests can only be executed by game server", "http requests are not enabled",
            "http requests are disabled", "httpservice is not enabled", "httpservice is disabled", "http requests are not allowed",
            "requestasync is not a valid member", "attempt to call a nil value" }) do
            if text:find(phrase, 1, true) then return true end
        end
        return false
    end
    local function newId()
        local ok, value = pcall(function() return HttpService:GenerateGUID(false) end)
        if not ok or not stringField(value) then
            if isPermission(value) then block("GUID_PERMISSION", "GUID unavailable; no alternate identity source", true) end
            return nil
        end
        return value
    end
    if R.sessionId == "" then R.sessionId = newId() or "" end
    if baseURL ~= "http://127.0.0.1:3407" then R.blocked = "HTTP_ORIGIN_UNSUPPORTED: expected exact local 127.0.0.1:3407" end
    if badRuntime then R.blocked = badRuntime end
    if type(transport) ~= "function" then R.blocked = "HTTP_TRANSPORT_MISSING: approved callback/RequestAsync required" end
    local POST_ROUTES = { heartbeat = true, reconcile = true, host = true, arrive = true, status = true }
    local function offerArray(raw)
        if type(raw) ~= "table" or #raw < 1 or #raw > 4 then return nil end
        local out, set = {}, {}
        for i, name in ipairs(raw) do
            if not stringField(name, 96) or set[fruitKey(name)] then return nil end
            out[i], set[fruitKey(name)] = name, true
        end
        for key in pairs(raw) do if not integer(key, 1, #raw) then return nil end end
        return out, set
    end
    local STAGES = { leader_scanning = true, leader_travel = true, member_join = true, questing = true, waiting_seats = true,
        seating = true, offering = true, accepting = true, confirming = true, dojo = true, uncertain = true }
    local function validateJob(raw)
        if raw == nil then return nil end
        if type(raw) ~= "table" or not stringField(raw.teamId) or not integer(raw.generation, 1, MAX_INTEGER)
            or not integer(raw.round, 1, MAX_INTEGER) or not stringField(raw.commandId) or not STAGES[raw.stage]
            or not integer(raw.revision, 1, MAX_INTEGER) or not number(raw.leaseExpiresAt, 0, MAX_INTEGER)
            or not integer(raw.leaderUserId, 1, MAX_INTEGER) or not integer(raw.memberUserId, 1, MAX_INTEGER)
            or raw.leaderUserId == raw.memberUserId or not integer(raw.partnerUserId, 1, MAX_INTEGER)
            or not integer(raw.placeId, 1, MAX_INTEGER) or not stringField(raw.partnerName, 64)
            or not integer(raw.seat, 1, 6) or type(raw.seatPair) ~= "table" or #raw.seatPair ~= 2 then return nil, "JOB_SCHEMA_INVALID" end
        local isLeader = raw.role == "leader" and raw.leaderUserId == Player.UserId and raw.partnerUserId == raw.memberUserId
        local isMember = raw.role == "member" and raw.memberUserId == Player.UserId and raw.partnerUserId == raw.leaderUserId
        local a, b = raw.seatPair[1], raw.seatPair[2]
        if not (isLeader or isMember) or not integer(a, 1, 5) or a % 2 ~= 1 or b ~= a + 1
            or (isLeader and raw.seat ~= a) or (isMember and raw.seat ~= b)
            or (raw.hostJobId ~= nil and not stringField(raw.hostJobId, 128))
            or (raw.stage ~= "leader_scanning" and not stringField(raw.hostJobId, 128)) then return nil, "JOB_BINDING_INVALID" end
        local give, giveSet = offerArray(raw.give)
        local receive, receiveSet = offerArray(raw.receive)
        if not give or not receive then return nil, "JOB_OFFERS_INVALID" end
        for key in pairs(giveSet) do if receiveSet[key] then return nil, "JOB_OFFER_NAMES_NOT_DISJOINT" end end
        if not number(raw.giveValue, 0.000000001, MAX_INTEGER) or not number(raw.receiveValue, 0.000000001, MAX_INTEGER)
            or not number(raw.diffPercent, 0, 40) then return nil, "JOB_PRICE_UNKNOWN" end
        local difference = math.abs(raw.giveValue - raw.receiveValue) / math.max(raw.giveValue, raw.receiveValue) * 100
        if difference > 40.0000001 or math.abs(difference - raw.diffPercent) > 0.0001 then return nil, "JOB_PRICE_DIFFERENCE_INVALID" end
        local out = {}
        for _, key in ipairs({ "teamId", "generation", "round", "role", "stage", "commandId", "leaseExpiresAt", "leaderUserId",
            "memberUserId", "partnerUserId", "partnerName", "placeId", "hostJobId", "seat", "giveValue", "receiveValue", "diffPercent", "revision" }) do out[key] = raw[key] end
        out.give, out.receive, out.seatPair = give, receive, { a, b }
        if raw.excludedJobIds ~= nil then
            if type(raw.excludedJobIds) ~= "table" or #raw.excludedJobIds > 64 then return nil, "JOB_EXCLUSION_LIST_INVALID" end
            out.excludedJobIds = {}
            for i, jobId in ipairs(raw.excludedJobIds) do
                if not stringField(jobId, 128) then return nil, "JOB_EXCLUSION_LIST_INVALID" end
                out.excludedJobIds[i] = jobId
            end
        end
        if not integer(raw.offerRevision, 1, MAX_INTEGER) or not stringField(raw.offerDigest, 256) then return nil, "JOB_ATOMIC_OFFER_VERSION_MISSING" end
        out.offerRevision, out.offerDigest = raw.offerRevision, raw.offerDigest
        if raw.handoff ~= nil then
            local h = raw.handoff
            if type(h) ~= "table" or h.userId ~= Player.UserId or h.teamId ~= raw.teamId or h.generation ~= raw.generation
                or h.commandId ~= raw.commandId or h.previousSessionId ~= R.sessionId or h.targetJobId ~= raw.hostJobId
                or not stringField(h.serverEpoch) or not stringField(h.handoffTicket, 256)
                or not number(h.expiresAt, 0, MAX_INTEGER) then return nil, "JOB_HANDOFF_SCHEMA_INVALID" end
            out.handoff = cloneMap(h)
        end
        out.offersReady, out.acceptAllowed = raw.offersReady == true, raw.acceptAllowed == true
        if raw.waitingReady ~= nil and type(raw.waitingReady) ~= "boolean" then return nil, "JOB_WAITING_READY_SCHEMA_INVALID" end
        if raw.questReady ~= nil and type(raw.questReady) ~= "boolean" then return nil, "JOB_QUEST_READY_SCHEMA_INVALID" end
        out.waitingReady, out.questReady = raw.waitingReady, raw.questReady
        out.offerVerification = raw.offerVerification or "client_ack"
        out.tradeCompleted, out.acceptUncertain = raw.tradeCompleted == true, raw.acceptUncertain == true
        out.dojoResolved, out.claimAuthorized = raw.dojoResolved == true, raw.claimAuthorized == true
        if raw.claimAuthorizedAt ~= nil and not number(raw.claimAuthorizedAt, 0, MAX_INTEGER) then return nil, "CLAIM_AUTHORIZATION_TIME_INVALID" end
        out.claimAuthorizedAt = raw.claimAuthorizedAt
        return out
    end
    local function validateEnvelope(value, request)
        if type(value) ~= "table" or value.ok ~= true or value.service ~= "draco-p2t3" or value.protocolVersion ~= 1
            or not stringField(value.serverEpoch) or not number(value.now, 0, MAX_INTEGER)
            or type(value.account) ~= "table" or value.account.userId ~= Player.UserId
            or value.account.sessionId ~= R.sessionId or value.account.sequence ~= request.body.sequence
            or type(value.reconcileRequired) ~= "boolean" then return nil, "HTTP_IDENTITY_ENVELOPE_INVALID" end
        local job, why = validateJob(value.job)
        if value.job ~= nil and not job then return nil, why end
        if job and job.leaseExpiresAt <= value.now then return nil, "JOB_LEASE_EXPIRED" end
        if job and job.handoff and (job.handoff.serverEpoch ~= value.serverEpoch or job.handoff.expiresAt <= value.now
            or job.handoff.expiresAt > math.min(value.now + TTL * 1000, job.leaseExpiresAt)) then return nil, "JOB_HANDOFF_EXPIRY_INVALID" end
        local grant = value.acceptanceGrant
        if grant ~= nil then
            if request.route ~= "status" or request.body.status ~= "accept_intent" or not job or type(grant) ~= "table"
                or not stringField(grant.grantId, 128) or grant.userId ~= Player.UserId or grant.teamId ~= job.teamId
                or grant.generation ~= job.generation or grant.round ~= job.round or grant.offerRevision ~= job.offerRevision
                or grant.offerDigest ~= job.offerDigest or not number(grant.expiresAt, value.now + 1, value.now + 5000)
                or grant.expiresAt > job.leaseExpiresAt then return nil, "ATOMIC_ACCEPTANCE_GRANT_INVALID" end
        end
        return { serverEpoch = value.serverEpoch, now = value.now, account = value.account,
            job = job, reconcileRequired = value.reconcileRequired, acceptanceGrant = grant }
    end
    local function applyEnvelope(value, request)
        if not available() or request.ownerEpoch ~= ownerEpoch or request.body.sessionId ~= R.sessionId then return false end
        if R.lastAckSequence and value.account.sequence < R.lastAckSequence then return false end
        local oldEpoch, oldJob = R.serverEpoch, R.job
        if oldEpoch and oldEpoch ~= value.serverEpoch then
            R.serverEpoch = value.serverEpoch
            R.job = nil
            requireReconcile("SERVER_EPOCH_CHANGED", R.attempt and R.attempt.intentReserved)
            return false
        end
        if oldJob and value.job and roundKey(oldJob) == roundKey(value.job) and value.job.revision < oldJob.revision then return false end
        R.serverEpoch, R.lastAckSequence, R.lastValidAt = value.serverEpoch, value.account.sequence, os.clock()
        R.serverNow, R.serverSampleAt, R.registered = value.now, os.clock(), true
        R.serverUncertaintyMs = value.transitUpperBoundMs or 0
        if request.route == "heartbeat" then R.lastHeartbeatAt, R.expiresAt = os.clock(), os.clock() + TTL end
        R.job = value.job
        if value.job and value.job.acceptUncertain then
            R.uncertain, R.freshEntryEligible = true, false -- A known server-side prior intent is NOT a first-entry waiting account.
        end
        if value.job and value.job.stage == "dojo" and value.job.tradeCompleted and not value.job.acceptUncertain then
            completedAuthorization(value.job)
            R.needsClaim = not value.job.dojoResolved
        end
        if R.completedTrade then
            local ledger = R.claim[R.completedTrade.key]
            if ledger and ledger.needsTradeReserved and (not value.job or value.job.dojoResolved
                or roundKey(value.job) ~= R.completedTrade.key) and not value.reconcileRequired then
                ledger.roundSettled, R.settledRound = true, R.completedTrade.key
                R.completedTrade, R.needsClaim, R.finalizePending, R.claimRoundKey = nil, false, false, nil
            end
        end
        if R.settledRound and (not value.job or R.settledRound ~= roundKey(value.job)) then R.settledRound = nil end
        if request.route == "heartbeat" and request.body.reconciliation and request.body.reconciliation.reason == "FRESH_P2T3_ENTRY"
            and not value.reconcileRequired and not R.uncertain and not (R.attempt and R.attempt.intentReserved) then
            R.requireReconcile, R.reconcileAt, R.freshEntryEligible = false, nil, false
        end
        if not value.reconcileRequired and request.route == "heartbeat" and request.body.resumeRequested
            and not R.claimUncertain and not (R.attempt and R.attempt.intentReserved and not R.attempt.confirmed)
            and (not value.job or not value.job.acceptUncertain) then
            R.requireReconcile, R.reconcileAt = false, nil
            if not R.acceptDrain then R.uncertain = false end
        end
        if not value.reconcileRequired and request.route == "heartbeat" and request.body.handoff then
            R.requireReconcile, R.reconcileAt, R.freshEntryEligible = false, nil, false
        end
        if not value.reconcileRequired and value.job and value.job.stage == "dojo" and R.attempt
            and R.attempt.confirmed and R.attempt.key == roundKey(value.job) then
            R.requireReconcile, R.reconcileAt, R.uncertain = false, nil, false
        end
        if value.reconcileRequired then
            local freshRejected = request.route == "heartbeat" and request.body.reconciliation
                and request.body.reconciliation.reason == "FRESH_P2T3_ENTRY"
            if freshRejected then R.freshEntryEligible = false end
            local serverReason = type(value.account) == "table" and stringField(value.account.blockedReason, 96)
                and value.account.blockedReason or nil
            local why = serverReason and ("SERVER_RECONCILIATION_REQUIRED [" .. serverReason .. "]") or "SERVER_RECONCILIATION_REQUIRED"
            requireReconcile(why, R.attempt and R.attempt.intentReserved, not freshRejected)
        end
        return true
    end
    local function enqueue(route, body, guard)
        if not available() or R.blocked or R.permission then return nil, "HTTP_BLOCKED" end
        if not POST_ROUTES[route] and route ~= "config" then return nil, "HTTP_ROUTE_UNSUPPORTED" end
        if #R.queue >= 12 then return nil, "HTTP_QUEUE_FULL" end
        local entry = { route = route, extra = body or {}, guard = guard, ownerEpoch = ownerEpoch, done = false, at = os.clock() }
        R.queue[#R.queue + 1] = entry
        return entry
    end
    local function awaitHttp(entry, run)
        if not entry then return nil, "HTTP_NOT_QUEUED" end
        while available() and not entry.done and (run == nil or run == epoch) do
            if os.clock() - entry.at >= IO_TIMEOUT then
                report("HTTP_STILL_PENDING", "wait", entry.route .. " actual approved HTTP has not settled; no overlapping request")
            end
            task.wait(0.1)
        end
        if not entry.done then return nil, "HTTP_TRUE_PENDING_OR_CANCELLED" end
        return entry.value, entry.reason
    end
    local function request(route, body, guard, run)
        return awaitHttp(enqueue(route, body, guard), run)
    end
    local function presenceBody()
        local snapshot = inventory()
        local data = fruits(snapshot)
        local route = DojoBeltProgress:Resolve(snapshot)
        local current = actorNow()
        local convergence
        if R.job and R.job.stage == "waiting_seats" and game.JobId == R.job.hostJobId then
            local distance = current and (current.root.Position - WAITING.Position).Magnitude or nil
            local ready = current ~= nil and not gameLocked(current) and number(distance, 0, 10000000)
            convergence = { available = ready == true, distance = ready and distance or nil }
        end
        local presenceStatus = cached.stage or "presence"
        if route.valid and not (route.phase == 2 and route.task == 3) then
            presenceStatus = "presence"
            if type(Host.readPresenceStatus) == "function" then
                local stage = Host.readPresenceStatus(route)
                if stringField(stage, 96) then presenceStatus = stage end
            end
        elseif R.requireReconcile then
            presenceStatus = "reconcile_required"
        end
        return { username = Player.Name, placeId = game.PlaceId, serverJobId = game.JobId,
            phase = route.valid and route.phase or 0, task = route.valid and (route.task or 0) or 0,
            inventoryValid = (data ~= nil and MainCONFIG.tradeEnabled ~= false) == true,
            inventoryReadAt = data and math.max(0, math.floor(data.sampledAt * 1000)) or 0,
            fruits = data and data.list or {}, orangeOwned = orangeOwned(snapshot),
            characterReady = (current ~= nil and not gameLocked(current) and Host.baseReady() == true
                and not (Host.otherMotion and Host.otherMotion()) and MainCONFIG.tradeEnabled ~= false) == true,
            rpcPending = (pendingNative() or remoteInFlight or busoBusy) == true,
            convergence = convergence,
            status = presenceStatus,
            resumeRequested = true,
            handoff = R.inboundHandoff,
            reconciliation = (R.freshEntryEligible and not R.inboundHandoff and not R.uncertain and not (R.attempt and R.attempt.intentReserved)
                and data and route.valid and Host.baseReady() and current and not gameLocked(current)
                and not (Host.otherMotion and Host.otherMotion()) and not pendingNative() and not remoteInFlight and not busoBusy
                and route.highest == 2 and route.phase == 2 and route.task == 3 and not orangeOwned(snapshot))
                and { outcome = "needs_trade", inventoryValid = true, orangeOwned = false, reason = "FRESH_P2T3_ENTRY" } or nil }
    end
    local function pumpOnce(entry)
        local function unusableMutationAck(reason)
            entry.reason, entry.done = reason, true
            if entry.route ~= "heartbeat" and entry.route ~= "config" and available() then
                requireReconcile("HTTP_MUTATION_ACK_UNUSABLE_" .. reason, R.attempt and R.attempt.intentReserved)
            end
        end
        if not available() or entry.ownerEpoch ~= ownerEpoch then entry.reason, entry.done = "STALE_LOCAL_OWNER", true; return end
        if entry.route ~= "config" and not stringField(apiToken, 4096) then
            entry.reason, entry.done = "LOCAL_API_TOKEN_MISSING", true
            report("WAIT_LOCAL_TOKEN", "wait", "Supply CONFIG.tradeApiToken locally; no credential is read from files or echoed")
            return
        end
        if entry.guard then
            local ok, allowed = pcall(entry.guard)
            if not ok or allowed ~= true then entry.reason, entry.done = "HTTP_PRECONDITION_LOST", true; return end
        end
        if pendingHttp() then entry.reason, entry.done = "HTTP_PREVIOUS_NATIVE_PENDING", true; return end
        if entry.route ~= "config" and not stringField(R.serverEpoch) then entry.reason, entry.done = "SERVER_EPOCH_BOOTSTRAP_REQUIRED", true; return end
        local body = entry.route == "heartbeat" and presenceBody() or cloneMap(entry.extra)
        if entry.route ~= "config" then
            if not integer(R.sequence, 0, MAX_INTEGER - 1) then block("HTTP_SEQUENCE_EXHAUSTED", "Create a fresh approved game context and reconcile, never reset sequence in place"); entry.done, entry.reason = true, "SEQUENCE_EXHAUSTED"; return end
            R.sequence = R.sequence + 1
        end
        local id = newId()
        if not id or not stringField(R.sessionId) then entry.reason, entry.done = "REQUEST_ID_UNAVAILABLE", true; return end
        body.requestId, body.userId, body.sessionId, body.sequence = id, Player.UserId, R.sessionId, R.sequence
        body.serverEpoch = R.serverEpoch
        local encodedOK, encoded = pcall(function() return HttpService:JSONEncode(body) end)
        if not encodedOK then
            if isPermission(encoded) then block("HTTP_JSON_PERMISSION", "JSON access denied; no fallback", true) end
            entry.reason, entry.done = "HTTP_JSON_ENCODE_FAILED", true; return
        end
        entry.body = body
        -- Final guard immediately before the ONE real approved HTTP dispatch.
        if not available() or R.blocked or R.permission or (entry.guard and entry.guard() ~= true) then entry.reason, entry.done = "HTTP_PRECONDITION_LOST", true; return end
        local native = { done = false, at = os.clock(), route = entry.route, requestId = id, ownerEpoch = ownerEpoch }
        R.httpJob = native
        local requestOptions = {
            Url = baseURL .. "/api/trade/" .. entry.route,
            Method = entry.route == "config" and "GET" or "POST",
            Headers = entry.route == "config"
                and { ["Accept"] = "application/json" }
                or { ["Accept"] = "application/json", ["Content-Type"] = "application/json", ["X-Draco-Token"] = apiToken },
        }
        if entry.route ~= "config" then requestOptions.Body = encoded end
        local ok, response = pcall(transport, requestOptions)
        native.done, native.returnedAt = true, os.clock() -- ONLY actual RequestAsync/callback return releases pending.
        if not ok then
            if isPermission(response) or httpUnavailable(response) then
                R.lastHttpError = "HTTP_TRANSPORT_UNAVAILABLE"
                block("HTTP_TRANSPORT_UNAVAILABLE", "HTTP transport unavailable or disabled in this context (" .. tostring(transportName) .. ")", true)
            else
                R.lastHttpError = "HTTP_UNREACHABLE"
                report("HTTP_UNREACHABLE", "wait", "Local HTTP unreachable; waiting for server at 127.0.0.1:3407")
            end
            entry.reason, entry.done = "HTTP_TRANSPORT_FAILED", true
            if entry.route ~= "heartbeat" and entry.route ~= "config" then
                requireReconcile("HTTP_MUTATION_OUTCOME_UNKNOWN", R.attempt and R.attempt.intentReserved)
            end
            return
        end
        local statusCode = type(response) == "table" and (response.StatusCode or response.Status) or nil
        local responseBody = type(response) == "table" and (response.Body ~= nil and response.Body or response.body) or nil
        if type(response) == "table" and response.Success == false and not integer(statusCode, 100, 599) then
            R.lastHttpError = "HTTP_UNREACHABLE"
            report("HTTP_UNREACHABLE", "wait", "Local HTTP unreachable; waiting for server at 127.0.0.1:3407")
            entry.reason, entry.done = "HTTP_UNREACHABLE", true
            if entry.route ~= "heartbeat" and entry.route ~= "config" then
                requireReconcile("HTTP_MUTATION_OUTCOME_UNKNOWN", R.attempt and R.attempt.intentReserved)
            end
            return
        end
        if type(response) ~= "table" or not integer(statusCode, 100, 599) then
            R.lastHttpError = "HTTP_RESPONSE_SCHEMA_INVALID"
            unusableMutationAck("HTTP_RESPONSE_SCHEMA_INVALID"); return
        end
        if statusCode == 401 or statusCode == 403 then
            local why = statusCode == 401
                and "Local HTTP 401 (sai X-Draco-Token hoac TRADE_API_TOKEN)"
                or "Local HTTP 403 (Host/Origin/Loopback bi tu choi)"
            R.lastHttpError = "HTTP_" .. tostring(statusCode)
            block("HTTP_AUTH_DENIED", why, true)
            entry.reason, entry.done = "HTTP_AUTH_DENIED", true; return
        end
        if statusCode == 409 then
            local decodeOK, errorBody = pcall(function() return HttpService:JSONDecode(responseBody) end)
            local code = decodeOK and type(errorBody) == "table" and (errorBody.code or (type(errorBody.error) == "table" and errorBody.error.code)) or nil
            if decodeOK and type(errorBody) == "table" and stringField(errorBody.serverEpoch) then
                R.serverEpoch = errorBody.serverEpoch
            elseif code == "epoch_mismatch" then
                R.serverEpoch = nil
            end
            R.lastHttpError = "HTTP_409_" .. tostring(code or "STALE")
            local seatAssignmentRefresh = entry.route == "status"
                and (entry.body.status == "seat_failed" or entry.body.status == "seated")
                and (code == "command_expired" or code == "cached_job_expired")
                and not (R.attempt and R.attempt.intentReserved)
            local inventoryRefresh = code == "inventory_unavailable" and entry.route == "status"
                and (entry.body.status == "offer_ready" or entry.body.status == "accept_intent")
            if code == "invalid_stage" or code == "claim_settling" or seatAssignmentRefresh or inventoryRefresh then
                R.forceHeartbeat = true
                report("SERVER_STAGE_REFRESH", "wait", tostring(code) .. "; refresh heartbeat/current stage, do not repeat native Claim/accept")
                entry.reason, entry.done = "HTTP_BENIGN_STAGE_REFRESH", true
                return
            end
            requireReconcile("HTTP_409_" .. tostring(code or "UNKNOWN_STALE_STATE"), R.attempt and R.attempt.intentReserved)
            entry.reason, entry.done = "HTTP_409_RECONCILE", true; return
        end
        if statusCode < 200 or statusCode >= 300 or type(responseBody) ~= "string" or #responseBody > 262144 then
            local errCode = "HTTP_" .. tostring(statusCode)
            if type(responseBody) == "string" and #responseBody <= 8192 then
                local okErr, errBody = pcall(function() return HttpService:JSONDecode(responseBody) end)
                local serverCode = okErr and type(errBody) == "table" and (errBody.code or (type(errBody.error) == "table" and errBody.error.code)) or nil
                if stringField(serverCode, 64) then errCode = errCode .. "_" .. serverCode end
            end
            R.lastHttpError = errCode
            unusableMutationAck("HTTP_STATUS_OR_BODY_INVALID"); return
        end
        local decodedOK, decoded = pcall(function() return HttpService:JSONDecode(responseBody) end)
        if not decodedOK then
            R.lastHttpError = "HTTP_JSON_DECODE_FAILED"
            unusableMutationAck("HTTP_JSON_DECODE_FAILED"); return
        end
        if entry.route == "config" then
            if type(decoded) ~= "table" or decoded.ok ~= true or decoded.service ~= "draco-p2t3" or decoded.protocolVersion ~= 1
                or not stringField(decoded.serverEpoch) or type(decoded.config) ~= "table" then
                R.lastHttpError = "CONFIG_SCHEMA_INVALID"
                entry.reason, entry.done = "CONFIG_SCHEMA_INVALID", true; return
            end
            if R.serverEpoch and R.serverEpoch ~= decoded.serverEpoch then requireReconcile("SERVER_EPOCH_CHANGED", R.attempt and R.attempt.intentReserved) end
            R.serverEpoch = decoded.serverEpoch
            R.serverConfig = { hostMaxPlayers = integer(decoded.config.hostMaxPlayers, 1, 100) and decoded.config.hostMaxPlayers or 8 }
            R.lastHttpError = nil
            entry.value, entry.done = decoded, true; return
        end
        local envelope, why = validateEnvelope(decoded, entry)
        if not envelope then
            R.lastHttpError = tostring(why or "HTTP_ENVELOPE_INVALID")
            unusableMutationAck(why); return
        end
        envelope.transitUpperBoundMs = math.max(0, (os.clock() - native.at) * 1000)
        if not applyEnvelope(envelope, entry) then
            R.lastHttpError = "STALE_HTTP_RESPONSE_FENCED"
            unusableMutationAck("STALE_HTTP_RESPONSE_FENCED"); return
        end
        R.lastHttpError = nil
        entry.value, entry.done = envelope, true
    end

    -- Legacy autotrade: Main.Trade.Visible là tín hiệu chốt lượt ngồi.
    -- Không tuyên bố đã đọc SeatPart/Occupant hoặc partner/offer thật từ Trade UI.
    local function visible(node)
        local current = node
        while current and current ~= PlayerGui do
            if current == Host.gui then return false end -- Never treat this worker's own dashboard text as game evidence.
            if current:IsA("GuiObject") and not current.Visible then return false end
            if current:IsA("ScreenGui") and not current.Enabled then return false end
            if current:IsA("CanvasGroup") and current.GroupTransparency >= 1 then return false end
            current = current.Parent
        end
        return current == PlayerGui
    end
    local function tradeGui()
        local main = PlayerGui:FindFirstChild("Main")
        local trade = main and main:FindFirstChild("Trade")
        return trade and trade:IsA("GuiObject") and trade.Visible == true and trade or nil
    end
    local function findSeat(index)
        local target, best, bestGap = SEATS[index], nil, math.huge
        if not target then return nil end
        for _, node in ipairs(workspace:GetDescendants()) do
            if node:IsA("Seat") then
                local delta = node.Position - target.Position
                local horizontal = Vector3.new(delta.X, 0, delta.Z).Magnitude
                if horizontal <= 7 and math.abs(delta.Y) <= 8 and horizontal < bestGap then best, bestGap = node, horizontal end
            end
        end
        return best
    end
    local function partnerAtPair(job, bound)
        if not sameActor(bound, actorNow()) or game.JobId ~= job.hostJobId or game.PlaceId ~= job.placeId then return false end
        local partner
        for _, candidate in ipairs(PlayersService:GetPlayers()) do
            if candidate.UserId == job.partnerUserId then partner = candidate; break end
        end
        local otherIndex = job.seat == job.seatPair[1] and job.seatPair[2] or job.seatPair[1]
        -- Giống autotrade: chốt bằng Main.Trade.Visible; không dùng SeatPart/Occupant làm gate.
        -- UserId ở đây là partner của assignment server, không tuyên bố đã đọc partner từ Trade UI.
        return partner ~= nil and tradeGui() ~= nil, nil, nil, otherIndex
    end
    local function naturalDetach(run, bound)
        local hum, root = bound.humanoid, bound.root
        if not workPermit(run, bound) then return false, "ACTOR_NOT_PERMITTED" end
        local oldSeat = hum.SeatPart
        local deadline, samples = os.clock() + 3, 0
        repeat
            if not workPermit(run, bound) then return false, "ACTOR_CHANGED_OR_LOCKED" end
            local assembly = root.AssemblyRootPart
            local detached = hum.SeatPart == nil and not hum.Sit and assembly and assembly:IsDescendantOf(bound.character)
                and (not oldSeat or not oldSeat.Parent or (oldSeat.Occupant ~= hum and oldSeat.AssemblyRootPart ~= assembly))
            if detached then samples = samples + 1; if samples >= 2 then return true end
            else samples = 0; hum.Sit, hum.Jump = false, true end -- Natural release only; no weld destruction.
            task.wait(0.1)
        until os.clock() >= deadline
        return false, "NATURAL_SEAT_DETACH_UNCONFIRMED"
    end
    local function moveTo(run, bound, target, permit, legacySeatRelease)
        if not workPermit(run, bound) or (permit and not permit()) then return false, "MOVEMENT_NOT_PERMITTED" end
        releaseMotion()
        local outside, why = SubmergedExit:EnsureOutside(function() return workPermit(run, bound) and (not permit or permit()) end, OWNER)
        if not outside or not sameActor(bound, outside) then return false, "SUBMERGED_SHARED_EXIT: " .. tostring(why) end
        if legacySeatRelease then
            local ok, reason = pcall(function()
                bound.humanoid.Sit, bound.humanoid.Jump = false, true
                bound.humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
            end)
            if not ok and isPermission(reason) then block("SEAT_PERMISSION", "Normal unseat denied", true); return false, "SEAT_PERMISSION" end
            task.wait(0.35) -- Nhịp clearSeatState của autotrade; vẫn dùng module Movement hiện có.
            if not workPermit(run, bound) or (permit and not permit()) then return false, "SEAT_ASSIGNMENT_CHANGED" end
        elseif bound.humanoid.SeatPart or bound.humanoid.Sit then
            local detached, reason = naturalDetach(run, bound)
            if not detached then return false, reason end
        end
        if (bound.root.Position - target.Position).Magnitude <= 8 then return true end
        local valid = function() return workPermit(run, bound) and (not permit or permit()) end
        local ok, reached, reason = pcall(Movement.waitFor, target, nil, 8, function() return not valid() end, valid, OWNER)
        if not ok then
            if isPermission(reached) then block("MOVEMENT_PERMISSION", "Host movement denied; no private tween fallback", true) end
            return false, "HOST_MOVEMENT_ERROR"
        end
        return reached and valid() and (bound.root.Position - target.Position).Magnitude <= 8, reason or "HOST_MOVEMENT_NOT_CONFIRMED"
    end
    local function sitAtPair(run, bound, job)
        local target = SEATS[job.seat]
        if not target then return false, "ASSIGNED_TRADE_SEAT_NOT_FOUND" end
        local permit = function() return commandPermit(run, bound, job) and game.JobId == job.hostJobId end
        local key = commandKey(job)
        local attempt = R.seatingAttempt
        if type(attempt) ~= "table" or attempt.key ~= key or not sameActor(attempt.actor, bound) then
            attempt = { key = key, actor = bound, started = false }
            R.seatingAttempt = attempt
        end
        if not attempt.started then
            -- Tọa độ đúng Chair được giao, clear/sit như autotrade; không dựng tween mới.
            local moved, why = moveTo(run, bound, target * CFrame.new(0, 3.25, 0), permit, true)
            if not moved then return false, why end
            releaseMotion()
            if not permit() then return false, "SEAT_ASSIGNMENT_CHANGED" end
            local ownSeat = findSeat(job.seat)
            if ownSeat then
                local ok, reason = pcall(function() ownSeat:Sit(bound.humanoid) end)
                if not ok and isPermission(reason) then block("SEAT_PERMISSION", "Normal Seat:Sit denied", true); return false, "SEAT_PERMISSION" end
            end
            task.wait(0.18)
            if not permit() then return false, "SEAT_ASSIGNMENT_CHANGED" end
            local ok, reason = pcall(function() bound.humanoid.Sit = true end)
            if not ok and isPermission(reason) then block("SEAT_PERMISSION", "Normal sit state denied", true); return false, "SEAT_PERMISSION" end
            attempt.started, attempt.deadline = true, os.clock() + 8
        end
        if attempt.started and permit() and tradeGui() then return true end
        while permit() and os.clock() < attempt.deadline do
            if tradeGui() then return true end -- Chốt đúng cách autotrade.lua, không kiểm SeatPart/Occupant.
            task.wait(0.25)
        end
        if not permit() then return false, "SEAT_ASSIGNMENT_CHANGED" end
        if tradeGui() then return true end
        return false, "TRADE_GUI_OR_PAIR_CONFIRM_TIMEOUT"
    end

    -- ONE shared native-RPC gate across CommF_, TradeFunction and Dojo. No synthetic timeout cancellation.
    local function nativeCall(run, bound, remoteKind, args, guard, stage, ledger)
        if pendingNative() or remoteInFlight or busoBusy then return false, "NATIVE_RPC_BUSY" end
        if not workPermit(run, bound) or not guard() then return false, "NATIVE_PRECONDITION_LOST" end
        local remote
        if remoteKind == "Dojo" then
            local modules = Storage:FindFirstChild("Modules")
            local net = modules and modules:FindFirstChild("Net")
            remote = net and net:FindFirstChild("RF/InteractDragonQuest")
        else
            local remotes = Storage:FindFirstChild("Remotes")
            remote = remotes and remotes:FindFirstChild(remoteKind)
        end
        if not remote or not remote:IsA("RemoteFunction") then return false, "NATIVE_REMOTE_MISSING_" .. remoteKind end
        -- Final exact actor/permission/game-lock/shared-lock/job/offer checks immediately before dispatch.
        if not workPermit(run, bound) or remoteInFlight or busoBusy or pendingNative() or not guard() then return false, "NATIVE_PRECONDITION_LOST" end
        if ledger and ledger.issued then return false, "NATIVE_ACTION_ALREADY_ISSUED" end
        if ledger then ledger.issued, ledger.result, ledger.sentAt, ledger.sentTick = true, nil, os.clock(), tick() end
        local job = { done = false, stage = stage, at = os.clock(), actor = bound, dispatched = true }
        R.nativeJob, remoteInFlight = job, true
        local ok, reply = pcall(function() return remote:InvokeServer(table.unpack(args, 1, args.n)) end)
        remoteInFlight, job.done, job.returnedAt = false, true, os.clock() -- ONLY actual native return.
        job.ok, job.reply = ok, reply
        if ledger then
            ledger.returnedAt, ledger.returnedTick, ledger.nativeOk = job.returnedAt, tick(), ok
            ledger.ambiguous = not ok or (type(reply) == "table" and reply.Error ~= nil)
            if ok and reply == false then ledger.result = false
            elseif ok and reply ~= nil and not (type(reply) == "table" and reply.Error) then ledger.result = true end
        end
        if isPermission(reply) then block("NATIVE_PERMISSION", "Normal " .. remoteKind .. " access denied; no bypass or alternate path", true); return false, "NATIVE_PERMISSION" end
        if not ok then return false, "NATIVE_OUTCOME_UNKNOWN" end
        if reply == false then return false, false end
        return true, reply
    end
    local function teamBody(job)
        return { teamId = job.teamId, generation = job.generation, commandId = job.commandId }
    end
    local function observationPermit(run, bound, job)
        -- Existing grant/intent outcome evidence only; NEVER used for new native actions, movement or accept.
        return commandIdentityValid(run, bound, job)
    end
    local function status(run, bound, job, name, evidence)
        local body = teamBody(job); body.status, body.evidence = name, evidence
        local observationOnly = name == "accepted" or name == "trade_completed" or name == "uncertain"
        return request("status", body, function()
            return observationOnly and observationPermit(run, bound, job) or commandPermit(run, bound, job)
        end, run)
    end
    local function statusOnce(run, bound, job, name, evidence, discriminator)
        local key = commandKey(job) .. "|" .. name .. "|" .. tostring(discriminator or "")
        if R.acknowledgements[key] then return true end
        local ack, why = status(run, bound, job, name, evidence)
        if ack then R.acknowledgements[key] = os.clock(); return true end
        return false, why
    end
    -- Cả hai đã tới cùng JobId: mỗi client RequestQuest tại Dojo, rồi server mới mở ComeTrade.
    local function requestQuestBeforeTrade(run, bound, job)
        if job.questReady == true then
            report("WAIT_PEER_REQUEST_QUEST", "wait", "RequestQuest của mình đã trả về; chờ người còn lại trước ComeTrade")
            return true
        end
        local key = commandKey(job)
        local ledger = R.questRequest
        if type(ledger) ~= "table" or ledger.key ~= key then
            ledger = { key = key, issued = false }
            R.questRequest = ledger
        end
        local guard = function()
            return commandPermit(run, bound, job) and game.JobId == job.hostJobId
                and not inSubmergedRegion(bound.root.Position) and (bound.root.Position - DOJO.Position).Magnitude <= 8
        end
        if not ledger.issued then
            report("ORANGE_QUEST_TRAVEL", "working", "Hai người đã vào đúng server; bay đến Dojo gọi RequestQuest trước ComeTrade")
            local moved, why = moveTo(run, bound, DOJO, function() return commandPermit(run, bound, job) end)
            if not moved then return false, why end
            if not guard() then return false, "REQUEST_QUEST_REQUIRES_ACTUAL_DOJO_WITHIN_8" end
            nativeCall(run, bound, "Dojo", table.pack({ NPC = "Dojo Trainer", Command = "RequestQuest" }), guard, "DOJO_ORANGE_REQUEST_QUEST", ledger)
            if not ledger.issued then return false, "DOJO_REQUEST_NOT_SENT" end
        end
        if pendingNative() or not ledger.returnedAt then return false, "DOJO_REQUEST_STILL_PENDING" end
        if ledger.nativeOk ~= true or ledger.ambiguous or ledger.result == false then
            report("ORANGE_QUEST_REQUEST_FAILED", "blocked", "RequestQuest lỗi hoặc bị từ chối; không đi trade khi chưa nhận được phản hồi thành công")
            return false, "DOJO_REQUEST_FAILED"
        end
        report("ORANGE_QUEST_RETURNED", "wait", "RequestQuest đã trả về; báo server để chờ cả hai trước ComeTrade")
        return statusOnce(run, bound, job, "quest_ready", { atDojo = guard(), requestReturned = true, nativePending = false })
    end
    local function syncIdlePresence(run, bound)
        if pendingNative() or remoteInFlight or busoBusy then return false, "NATIVE_GATE_NOT_IDLE" end
        local ack, why = request("heartbeat", {}, function() return workPermit(run, bound) and not pendingNative() end, run)
        if not ack or ack.account.rpcPending ~= false then return false, why or "WAIT_SERVER_IDLE_PRESENCE" end
        return true
    end
    -- AddFruit của autotrade: tìm đúng fruit được giao, không kiểm toàn bộ response.
    local function legacyFruitKey(value)
        local s = tostring(value or ""):lower():gsub("_", " "):gsub("%s+fruit%s*$", "")
        local a, b = s:match("^%s*(.-)%s*%-%s*(.-)%s*$")
        if a and b then
            local ca = a:gsub("%s+fruit%s*$", ""):gsub("[^%w]", "")
            local cb = b:gsub("%s+fruit%s*$", ""):gsub("[^%w]", "")
            if ca ~= "" and ca == cb then s = a end
        end
        s = s:gsub("fruit", ""):gsub("[^%w]", "")
        return FRUIT_ALIASES[s] or s
    end
    local function legacyFruitKeys(...)
        local keys = {}
        for index = 1, select("#", ...) do
            local key = legacyFruitKey(select(index, ...))
            if key ~= "" then keys[key] = true end
        end
        return keys
    end
    local function legacyAddFruit(run, bound, job, attempt, name, itemLedger)
        local guard = function() return commandPermit(run, bound, job) end
        local ok, reply = nativeCall(run, bound, "CommF_", table.pack("getTradeInventory"), guard, "READ_TRADE_INVENTORY")
        if not ok or type(reply) ~= "table" then return false, "GET_TRADE_INVENTORY_UNAVAILABLE" end
        local rows = reply.Items or reply
        if type(rows) ~= "table" then return false, "TRADE_INVENTORY_SCHEMA_UNKNOWN" end
        local targetKeys = legacyFruitKeys(name)
        for _, item in pairs(rows) do
            if type(item) == "table" and item.ItemId and (tonumber(item.Amount or item.amount or 1) or 1) > 0 then
                local cachedName
                if type(Host.resolveTradeItemName) == "function" then
                    local resolved, value = pcall(Host.resolveTradeItemName, item.ItemId)
                    if resolved then cachedName = value end -- Dùng cache inventory hiện có; không đổi reader/quyền.
                end
                local itemKeys = legacyFruitKeys(cachedName, item.ItemId, item.Name, item.name,
                    item.DisplayName, item.displayName, item.Fruit, item.fruit)
                local matched = false
                for key in pairs(targetKeys) do if itemKeys[key] then matched = true; break end end
                if matched then
                    local call = { issued = false }
                    itemLedger.lastCall = call
                    local _, result = nativeCall(run, bound, "TradeFunction", table.pack("addItem", item.ItemId, 1), guard, "TRADE_ADD_ITEM", call)
                    if R.permission or R.blocked then return false, "TRADE_ADD_ITEM_BLOCKED" end
                    if call.issued and call.nativeOk == true and result ~= false then
                        itemLedger.issued, itemLedger.returnedAt = true, call.returnedAt
                        return true, result
                    end
                    return false, result or "ADD_FRUIT_FAILED"
                end
            end
        end
        return false, "FRUIT_NOT_FOUND: " .. tostring(name)
    end

    local function disconnectNotices() end -- Luồng autotrade không dựng listener/notice baseline riêng.
    local function screenHasTradeText()
        for _, node in ipairs(PlayerGui:GetDescendants()) do
            if node:IsA("TextLabel") or node:IsA("TextButton") or node:IsA("TextBox") then
                local text = node.Text
                if type(text) == "string" and text ~= "" then
                    if string.find(text, "Trade completed", 1, true)
                        or string.find(text, "Check your Inventory", 1, true) then return true end
                end
            end
        end
        return false
    end
    local function sampleNotices(attempt)
        if not attempt or not attempt.nativeIssued or game.JobId ~= attempt.hostJobId then return end
        local now = os.clock()
        if now < (attempt.nextCompletionPoll or 0) then return end
        attempt.nextCompletionPoll = now + 0.5
        if screenHasTradeText() then attempt.noticeSeen, attempt.noticeAt = true, now end
    end
    local function newAttempt(job)
        local data, why = fruits(inventory())
        if not data then return nil, why end
        local giveSet = {}; for _, name in ipairs(job.give) do giveSet[fruitKey(name)] = true end
        for _, name in ipairs(job.give) do if (data.map[fruitKey(name)] or 0) < 1 then return nil, "PLANNED_OUTGOING_FRUIT_MISSING" end end
        for _, name in ipairs(job.receive) do
            local key = fruitKey(name)
            if (data.map[key] or 0) - (giveSet[key] and 1 or 0) > 0 then return nil, "INCOMING_TYPE_STILL_OWNED" end
        end
        local attempt = { key = roundKey(job), createdAt = os.clock(), expiresAt = os.clock() + TTL,
            hostJobId = job.hostJobId, partnerUserId = job.partnerUserId, give = cloneMap(job.give), receive = cloneMap(job.receive),
            before = cloneMap(data.map), beforeSampledAt = data.sampledAt, items = {}, intentReserved = false, nativeIssued = false,
            native = { issued = false }, confirmed = false }
        R.attempt = attempt
        return attempt
    end
    local function plannedRows(names)
        local out = {}
        for _, name in ipairs(names) do out[#out + 1] = { name = wireFruitName(name), quantity = 1 } end
        return out
    end
    local function ackOffers(job, attempt)
        if not attempt or attempt.key ~= roundKey(job) or attempt.partnerUserId ~= job.partnerUserId then return nil, "OFFER_JOB_BINDING_LOST" end
        local give = {}
        for _, name in ipairs(job.give) do
            local ledger = attempt.items[fruitKey(name)]
            if not ledger or not ledger.acknowledged or not ledger.issued or not ledger.returnedAt then return nil, "OWN_ADD_ITEM_ACK_REQUIRED" end
            give[#give + 1] = { name = wireFruitName(name), quantity = 1 }
        end
        local added = {}; for _, item in ipairs(give) do added[#added + 1] = item.name end
        return { verification = "client_ack", added = added, give = give, receive = plannedRows(job.receive), receiveObserved = false,
            partnerUserId = job.partnerUserId, seat = job.seat,
            partnerSeat = job.seat == job.seatPair[1] and job.seatPair[2] or job.seatPair[1],
            offerRevision = job.offerRevision, offerDigest = job.offerDigest }
    end
    local function addOffers(run, bound, job, attempt)
        if not commandPermit(run, bound, job) then return false, "TRADE_CONTEXT_CHANGED" end
        local waitStarted = os.clock()
        while commandPermit(run, bound, job) and not tradeGui() and os.clock() - waitStarted < 45 do
            task.wait(0.25)
        end
        if not commandPermit(run, bound, job) then return false, "TRADE_CONTEXT_CHANGED" end
        if not tradeGui() then attempt.addFailed = "timeout waiting trade gui"; return false, attempt.addFailed end
        attempt.tradeRoot = tradeGui()
        for _, name in ipairs(job.give) do
            local key = fruitKey(name)
            local ledger = attempt.items[key] or { issued = false, attempts = 0, acknowledged = false }
            attempt.items[key] = ledger
            while not ledger.acknowledged and ledger.attempts < 6 do
                if not commandPermit(run, bound, job) then return false, "TRADE_CONTEXT_CHANGED" end
                ledger.attempts = ledger.attempts + 1
                local added, reason = legacyAddFruit(run, bound, job, attempt, name, ledger)
                if R.permission or R.blocked then return false, "TRADE_ADD_ITEM_BLOCKED" end
                if added then
                    ledger.acknowledged = true
                    break
                end
                ledger.lastError = tostring(reason or "ADD_FRUIT_FAILED")
                task.wait(0.75)
            end
            if not ledger.acknowledged then
                attempt.addFailed = "cannot add " .. tostring(name) .. ": " .. tostring(ledger.lastError or "fruit not found")
                return false, attempt.addFailed
            end
            if not ledger.postWaitDone then task.wait(0.5); ledger.postWaitDone = true end
        end
        local evidence, why = ackOffers(job, attempt)
        if not evidence then return false, why end
        report("OWN_OFFERS_ACKNOWLEDGED", "wait", "Đã thêm fruit được giao theo AddFruit; chuẩn bị Accept như autotrade")
        return true, evidence
    end
    local function reportAcceptedOnce(run, bound, job, attempt)
        if attempt.acceptedAcknowledged then return true end
        if attempt.acceptedStatusReserved then return false, "ACCEPTED_STATUS_OUTCOME_UNKNOWN_RECONCILE" end
        attempt.acceptedStatusReserved = true -- Before HTTP: unusable ACK must never create a NEW logical accepted request.
        local acknowledged, why = statusOnce(run, bound, job, "accepted", { grantId = attempt.grantId })
        if acknowledged then attempt.acceptedAcknowledged = true; return true end
        requireReconcile("ACCEPTED_STATUS_ACK_UNUSABLE", true)
        return false, why
    end
    local function acceptOnce(run, bound, job, attempt)
        if attempt.acceptFinished then return true end
        local evidence, why = ackOffers(job, attempt)
        if not evidence then return false, why end
        if not attempt.acceptDelayDone then
            task.wait(1.5) -- Đúng khoảng chờ sau khi thêm hết fruit của autotrade.
            attempt.acceptDelayDone = true
        end
        if not attempt.intentAcknowledged then
            if attempt.intentReserved then return false, "ACCEPT_STATUS_OUTCOME_UNKNOWN" end
            if not commandPermit(run, bound, job) then return false, "TRADE_CONTEXT_CHANGED" end
            attempt.intentReserved, attempt.intentAt = true, os.clock()
            local ack, problem = status(run, bound, job, "accept_intent", evidence)
            if not ack then
                if problem == "HTTP_BENIGN_STAGE_REFRESH" then attempt.intentReserved = false end
                return false, problem
            end
            attempt.intentAcknowledged = true
            attempt.grantId = ack.acceptanceGrant and ack.acceptanceGrant.grantId or nil -- Chỉ liên kết status; không gate batch bằng expiry grant.
            R.acceptDrain = true
        end
        attempt.acceptCalls = attempt.acceptCalls or {}
        for index = 1, 3 do
            local call = attempt.acceptCalls[index] or { issued = false }
            attempt.acceptCalls[index] = call
            if not call.issued then
                local guard = function()
                    return commandIdentityValid(run, bound, job) and attempt.intentAcknowledged
                        and not R.permission and not R.blocked and not attempt.acceptFinished
                end
                if not guard() then return false, "TRADE_CONTEXT_CHANGED" end
                attempt.acceptAt, attempt.acceptTick = attempt.acceptAt or os.clock(), attempt.acceptTick or tick()
                nativeCall(run, bound, "TradeFunction", table.pack("accept"), guard, "TRADE_ACCEPT_" .. tostring(index), call)
                if call.issued then attempt.nativeIssued, attempt.native = true, call end
                if R.permission or R.blocked then return false, "TRADE_ACCEPT_BLOCKED" end
                if not call.issued then return false, "ACCEPT_NATIVE_NOT_SENT" end
            end
            if not call.postWaitDone then task.wait(0.45); call.postWaitDone = true end
        end
        attempt.acceptFinished, attempt.waitTradeAt = true, os.clock()
        reportAcceptedOnce(run, bound, job, attempt)
        report("TRADE_CONFIRMING", "wait", "Đã gọi Accept 3 lần; chờ text hoàn tất theo autotrade, tối đa 180 giây")
        return true
    end
    local function observeTrade(run, bound, job, attempt)
        if not attempt or not attempt.acceptFinished or pendingNative() then return false, "ACCEPT_BATCH_NOT_SETTLED" end
        local function sameWaitContext()
            return available() and run == epoch and R.attempt == attempt and not R.permission and not R.blocked
                and sameActor(bound, actorNow()) and R.job and commandKey(R.job) == commandKey(job)
        end
        while sameWaitContext() and os.clock() - (attempt.waitTradeAt or attempt.acceptAt or attempt.createdAt) < 180 do
            sampleNotices(attempt)
            if attempt.noticeSeen then break end
            task.wait(0.5) -- waitTradeCompleted của autotrade; heartbeat vẫn chạy ở worker hiện có.
        end
        if not sameWaitContext() then return false, "TRADE_CONTEXT_CHANGED" end
        if attempt.noticeSeen then
            attempt.confirmed, attempt.completedAt = true, attempt.completedAt or os.clock()
            local snapshot = inventory()
            local data = fruits(snapshot)
            local ok, why = statusOnce(run, bound, job, "trade_completed", {
                completionSource = "autotrade_text", noticeSeen = true,
                inventoryValid = data ~= nil, fruits = data and data.list or {}, orangeOwned = orangeOwned(snapshot),
            })
            if not ok then return false, why end
            R.uncertain, R.acceptDrain = false, false
            report("TRADE_COMPLETED_OBSERVED", "working", "Đã thấy text hoàn tất theo autotrade; chuyển tiếp sang luồng Claim hiện có khi server đủ báo cáo")
            return true
        end
        if os.clock() - (attempt.waitTradeAt or attempt.acceptAt or attempt.createdAt) >= 180 then
            if not attempt.failureReported then
                local ack, why = status(run, bound, job, "failed", { reason = "timeout waiting trade completed" })
                if not ack then return false, why end
                attempt.failureReported = true
            end
            attempt.tradeFailed, R.acceptDrain = true, false
            report("TRADE_TIMEOUT", "blocked", "Hết 180 giây chưa thấy text hoàn tất; đã báo failed, không coi timeout là trade thành công")
            return false, "timeout waiting trade completed"
        end
        report("TRADE_CONFIRMING", "wait", "Chờ text hoàn tất theo autotrade; kiểm tra mỗi 0.5 giây, không bắt delta inventory")
        return false, "WAIT_TRADE_COMPLETION_TEXT"
    end
    local function atDojo(run, bound)
        return workPermit(run, bound) and not inSubmergedRegion(bound.root.Position)
            and (bound.root.Position - DOJO.Position).Magnitude <= 8
    end
    local function freshInventoryAfter(run, bound, sampledAfter)
        local deadline = os.clock() + 6
        repeat
            if not workPermit(run, bound) then return nil, nil end
            local snapshot = inventory()
            local data = fruits(snapshot)
            if data and data.sampledAt > sampledAfter then return snapshot, data end
            task.wait(0.1)
        until os.clock() >= deadline
        return nil, nil
    end
    local function outcomeEvidence(snapshot, data, quest)
        return { inventoryValid = snapshot.valid == true and data ~= nil, orangeOwned = orangeOwned(snapshot), fruits = data and data.list or {},
            quest = quest and { BeltName = quest.BeltName, Progress = quest.Progress, Goal = quest.Goal } or nil }
    end
    local function legacyDojoEvidence(snapshot, data, ledger)
        return { verification = "client_ack", atDojo = true, tradeConfirmed = true,
            claimAttempted = ledger and ledger.issued == true or false,
            claimReturned = ledger and ledger.nativeOk == true and ledger.ambiguous ~= true and ledger.returnedAt ~= nil or false,
            nativePending = pendingNative(), inventoryValid = snapshot and snapshot.valid == true and data ~= nil,
            fruits = data and data.list or {}, orangeOwned = orangeOwned(snapshot), quest = nil }
    end
    local function claimOrange(run, bound, job)
        if R.claimUncertain then report("ORANGE_CLAIM_UNCERTAIN", "blocked", "Prior native Claim result is unknown; no duplicate Claim or new round"); return false end
        local proof = completedAuthorization(job)
        if not proof then return false, "COMPLETED_TRADE_REQUIRED_BEFORE_CLAIM" end
        local key, ledger = proof.key, R.claim[proof.key]
        R.claimRoundKey, R.needsClaim, R.finalizePending = key, true, true
        if ledger and ledger.issued then return true end -- One actual Claim per completed trade, including reexecution.
        if not atDojo(run, bound) then return false, "CLAIM_REQUIRES_ACTUAL_DOJO_WITHIN_8" end
        ledger = ledger or { issued = false, createdAt = os.clock(), expiresAt = os.clock() + TTL }
        R.claim[key] = ledger
        local guard = function() return atDojo(run, bound) and commandPermit(run, bound, job or proof.job)
            and completedAuthorization(job) == proof end
        local ok, reply = nativeCall(run, bound, "Dojo", table.pack({ NPC = "Dojo Trainer", Command = "ClaimQuest" }), guard, "DOJO_ORANGE_CLAIM_DIRECT", ledger)
        if ledger.issued and (ledger.nativeOk ~= true or ledger.ambiguous) then
            R.claimUncertain, R.uncertain = true, true
            report("ORANGE_CLAIM_UNCERTAIN", "blocked", "Direct Claim dispatched but native result unknown; wait/reconcile actual state, never repeat")
            return false
        end
        if not ok and not ledger.issued then return false, tostring(reply) end
        report("ORANGE_CLAIM_SETTLE", "wait", "Direct Claim returned; allow 15 seconds for actual Orange inventory before another completed-trade round")
        return true
    end
    local function finishDojo(run, bound, job)
        local proof = completedAuthorization(job)
        if not proof then return false, "COMPLETED_TRADE_PROOF_MISSING" end
        job = job or proof.job
        local key = proof.key
        if R.settledRound == key or job.dojoResolved then
            report("WAIT_PEER_DOJO_SETTLEMENT", "wait", "This completed round has already settled; wait for peer/team release, no native Claim/trade replay")
            return true
        end
        local moved, why = moveTo(run, bound, DOJO, function()
            return commandPermit(run, bound, job) and completedAuthorization(job) == proof
        end)
        if not moved then return false, why end
        if not atDojo(run, bound) then return false, "ACTUAL_DOJO_DISTANCE_EXCEEDS_8" end
        local snapshot = inventory()
        local data = fruits(snapshot)
        if not data then return false, "DOJO_FRESH_INVENTORY_UNAVAILABLE" end
        if orangeOwned(snapshot) then report("DONE", "done", "Actual inventory contains Dojo Belt (Orange)"); return true end
        local ledger = R.claim[key]
        if job.claimAuthorized and not ledger then
            R.claimUncertain, R.uncertain = true, true
            report("CLAIM_RESUME_RESULT_UNKNOWN", "blocked", "Server has a prior Claim reservation but this context has no actual returned-Claim ledger; observe Orange, never Claim again blindly")
            return false
        end
        if not ledger then ledger = { issued = false, createdAt = os.clock(), expiresAt = os.clock() + TTL }; R.claim[key] = ledger end
        R.needsClaim, R.claimRoundKey = true, key
        if ledger.needsClaimReserved and not ledger.needsClaimAcknowledged and not job.claimAuthorized then
            R.forceHeartbeat = true
            return false, "WAIT_SERVER_CLAIM_AUTHORIZATION_STATE"
        end
        if not ledger.needsClaimReserved then
            local idle, idleWhy = syncIdlePresence(run, bound)
            if not idle then return false, idleWhy end
            ledger.needsClaimReserved = true -- Metadata only; native Claim still has its own once-only ledger.
            local ack, statusWhy = statusOnce(run, bound, job, "needs_claim", legacyDojoEvidence(snapshot, data, nil))
            if not ack then
                if statusWhy == "HTTP_BENIGN_STAGE_REFRESH" then ledger.needsClaimReserved = false end
                return false, statusWhy
            end
            ledger.needsClaimAcknowledged = true
        end
        if not ledger.issued then
            local issued, claimWhy = claimOrange(run, bound, job)
            if not issued then return false, claimWhy end
        end
        if pendingNative() or not ledger.returnedAt then return false, "CLAIM_NATIVE_STILL_PENDING" end
        if ledger.nativeOk ~= true or ledger.ambiguous then R.claimUncertain = true; return false, "CLAIM_NATIVE_UNKNOWN_NO_NEW_ROUND" end
        if os.clock() - ledger.returnedAt < 15 then
            report("ORANGE_CLAIM_SETTLE", "wait", "Claim returned, waiting full 15-second inventory settlement; no second Claim or trade yet")
            return true
        end
        snapshot = inventory(); data = fruits(snapshot)
        if not data or data.sampledAt <= (ledger.returnedTick or math.huge) then return false, "CLAIM_POST_RETURN_INVENTORY_REQUIRED" end
        if orangeOwned(snapshot) then report("DONE", "done", "Actual inventory confirms Orange Belt"); return true end
        if ledger.needsTradeReserved then
            report("WAIT_ROUND_RELEASE", "wait", "Settled Claim/no Orange already reported; wait for fresh server round state, never repeat native actions")
            return true
        end
        local idle, idleWhy = syncIdlePresence(run, bound)
        if not idle then return false, idleWhy end
        ledger.needsTradeReserved = true
        local acknowledged, statusWhy = statusOnce(run, bound, job, "needs_trade", legacyDojoEvidence(snapshot, data, ledger))
        if not acknowledged then
            if statusWhy == "HTTP_BENIGN_STAGE_REFRESH" then ledger.needsTradeReserved = false end
            return false, statusWhy
        end
        ledger.roundSettled, R.settledRound = true, key
        R.completedTrade, R.attempt, R.hop, R.requireReconcile, R.uncertain = nil, nil, {}, false, false
        R.needsClaim, R.finalizePending, R.claimRoundKey = false, false, nil
        disconnectNotices()
        report("NEW_TRADE_ROUND", "wait", "Confirmed trade → direct Claim returned → 15 seconds → fresh inventory still no Orange; server may start a new round")
        return true
    end

    -- Documented Roblox transient teleport settings ONLY: one small pre-accept handoff ticket, no inventory/token/grant/checkpoint.
    -- This does not run code on arrival; the ordinary main script must start normally in the new game context.
    local TeleportService = game:GetService("TeleportService")
    local HANDOFF_KEY = "DracoOrangeP2T3HandoffV1"
    local function validHandoff(h, now)
        return type(h) == "table" and h.serverEpoch == R.serverEpoch and h.userId == Player.UserId
            and stringField(h.teamId) and integer(h.generation, 1, MAX_INTEGER) and stringField(h.commandId)
            and stringField(h.previousSessionId) and h.previousSessionId ~= R.sessionId
            and stringField(h.targetJobId, 128) and stringField(h.handoffTicket, 256)
            and number(h.expiresAt, now + 1, now + TTL * 1000)
    end
    local function clearHandoff()
        if R.handoffStored then pcall(function() TeleportService:SetTeleportSetting(HANDOFF_KEY, nil) end) end
        R.inboundHandoff, R.handoffStored = nil, nil
        return true
    end
    local function loadHandoff()
        if R.handoffLoaded then return end
        R.handoffLoaded = true
        local h = Host.handoff
        if h == nil then
            local ok, value = pcall(function() return TeleportService:GetTeleportSetting(HANDOFF_KEY) end)
            if ok then h = value end -- Optional metadata unavailable: plain UserId/server resume is still allowed.
        end
        if h == nil then return end
        R.handoffStored = true -- Clear found transient metadata on arrival/expiry, even when this context did not create it.
        local now = os.time() * 1000
        if validHandoff(h, now) and h.targetJobId == game.JobId then R.inboundHandoff = cloneMap(h)
        else clearHandoff() end
    end
    local function storeHandoff(job)
        local h = job.handoff
        local now = R.serverNow and R.serverNow + (os.clock() - R.serverSampleAt) * 1000 or os.time() * 1000
        if type(h) ~= "table" or h.serverEpoch ~= R.serverEpoch or h.userId ~= Player.UserId
            or h.teamId ~= job.teamId or h.generation ~= job.generation or h.commandId ~= job.commandId
            or h.previousSessionId ~= R.sessionId or h.targetJobId ~= job.hostJobId
            or not stringField(h.handoffTicket, 256) or not number(h.expiresAt, now + 1, math.min(now + TTL * 1000, job.leaseExpiresAt)) then return true end
        local envelope = {}
        for _, key in ipairs({ "serverEpoch", "userId", "teamId", "generation", "commandId", "previousSessionId", "targetJobId", "expiresAt", "handoffTicket" }) do envelope[key] = h[key] end
        local ok = pcall(function() TeleportService:SetTeleportSetting(HANDOFF_KEY, envelope) end)
        R.handoffStored = ok and true or nil
        return true -- No alternate provider/store is tried when this optional API is unavailable.
    end
    local function hostStage(run, bound, job)
        local key = commandKey(job)
        local permit = function() return commandPermit(run, bound, job) and not (R.attempt and R.attempt.intentReserved) end
        if job.stage == "leader_scanning" then
            if job.role ~= "leader" then report("WAIT_LEADER_SCAN", "wait", "Member never scans or chooses a destination"); return true end
            if type(Host.findHost) ~= "function" then return false, "TRADE_HOST_SCANNER_MISSING" end
            if R.hop[key] and R.hop[key].proposed then return true end
            report("LEADER_NEW_HOST_SCAN", "working", "Leader searches fewest-player candidates, excluding current host, with capacity for both arrivals")
            local ok, candidate, why = pcall(Host.findHost, run, job, permit)
            if not ok then if isPermission(candidate) then block("HOST_SCAN_PERMISSION", "Approved host scanner denied", true) end; return false, "HOST_SCAN_FAILED" end
            if not permit() then return false, "HOST_SCAN_COMMAND_EXPIRED" end
            if type(candidate) ~= "table" or not stringField(candidate.jobId or candidate.id, 128) then return false, why or "NO_NEW_HOST_CANDIDATE" end
            local jobId, players, capacity = candidate.jobId or candidate.id, candidate.players or candidate.playing, candidate.capacity or candidate.maxPlayers
            local maximum = R.serverConfig and R.serverConfig.hostMaxPlayers or 8
            if jobId == game.JobId or not integer(players, 0, 1000) or not integer(capacity, 2, 1000)
                or players + 2 > math.min(capacity, maximum) then return false, "NEW_HOST_CAPACITY_OR_ID_INVALID" end
            local body = teamBody(job); body.jobId, body.players, body.capacity = jobId, players, capacity
            local ack, problem = request("host", body, permit, run)
            if not ack then return false, problem end
            R.hop[key] = { proposed = true, target = jobId, createdAt = os.clock() }
            return true
        end
        local allowedTravel = (job.role == "leader" and job.stage == "leader_travel") or (job.role == "member" and job.stage == "member_join")
        if not allowedTravel then report("WAIT_LEADER_ARRIVAL", "wait", "Member waits for the server-published exact host AFTER actual leader arrival"); return true end
        if game.JobId == job.hostJobId then
            local body = teamBody(job); body.serverJobId, body.placeId, body.characterReady = game.JobId, game.PlaceId, sameActor(bound, actorNow()) and not gameLocked(bound)
            local ack, why = request("arrive", body, permit, run)
            if not ack then return false, why end
            clearHandoff()
            return true
        end
        if not stringField(job.hostJobId, 128) or type(Host.travelHost) ~= "function" then return false, "EXACT_HOST_TRAVEL_UNAVAILABLE" end
        local record = R.hop[key] or { createdAt = os.clock() }; R.hop[key] = record
        -- HopService tự giữ ledger lệnh thật: không chặn lần gọi kế tiếp chỉ vì cờ local.
        -- BUSY/chưa đủ guard được thử lại; lệnh đang pending/đã gửi không được phát chồng.
        local stored, handoffWhy = storeHandoff(job)
        if not stored then return false, handoffWhy end
        if not permit() then return false, "HOP_COMMAND_EXPIRED" end
        record.target, record.at = job.hostJobId, os.clock()
        report("EXACT_HOST_TRAVEL", "working", job.role .. " travelling only to the assigned exact destination; waiting actual arrival")
        local ok, sent, reason = pcall(Host.travelHost, run, job, job.hostJobId, permit)
        if not ok then
            if isPermission(sent) then block("HOST_TRAVEL_PERMISSION", "Approved exact-host teleport denied; no fallback", true) end
            return false, "TRAVEL_OUTCOME_UNCERTAIN"
        end
        if sent ~= true then
            if reason == "TRADE_INIT_FAILED_NO_REPLAY" and permit() then
                -- Only the host's exact TeleportInitFailed proof is definitive; the old command is still never replayed.
                record.definitiveFailure = true
                local ack, why = status(run, bound, job, "host_failed", { reason = "EXACT_TELEPORT_INIT_FAILED" })
                if not ack then return false, why end
                return true
            end
            if isPermission(reason) then
                block("HOST_TRAVEL_PERMISSION", "HopService denied travel; no alternate transport or permission reset", true)
                return false, "HOST_TRAVEL_PERMISSION"
            end
            if reason == "TRADE_COMMAND_ALREADY_ISSUED_RECONCILE" or reason == "TRADE_NATIVE_PENDING"
                or reason == "TRADE_NATIVE_ERROR_NO_REPLAY" then
                record.dispatched = true
                report("HOP_ARRIVAL_UNCONFIRMED", "wait", "HopService giữ lệnh đã gửi/pending; chờ JobId thật hoặc lỗi TeleportInitFailed, không phát chồng")
                return true
            end
            record.dispatched = false
            report("HOP_SERVICE_RETRY", "wait", "HopService chưa phát travel: " .. tostring(reason or "NOT_SENT") .. "; kiểm tra lại qua cùng service")
            return false, reason
        end
        record.dispatched = true -- Chỉ đánh dấu sau khi HopService xác nhận đã phát native call.
        return true
    end
    local function reconcile(run, bound)
        if pendingNative() then report("RECONCILE_NATIVE_PENDING", "wait", "Actual previous native call must return before reconciliation"); return false end
        local job = R.job
        if completedAuthorization(job) and not (job and job.acceptUncertain) and not R.claimUncertain then
            R.requireReconcile, R.reconcileAt, R.uncertain, R.acceptDrain = false, nil, false, false
            return finishDojo(run, bound, job)
        end
        local snapshot = inventory()
        local data = fruits(snapshot)
        if not data or (R.reconcileAt and data.sampledAt <= R.reconcileAt) then return false, "RECONCILE_NEW_INVENTORY_SAMPLE_REQUIRED" end
        local attempt = R.attempt
        if attempt and attempt.nativeIssued then sampleNotices(attempt) end
        local completion = attempt and attempt.acceptFinished and attempt.nativeIssued and attempt.noticeSeen
        local unknownIntent = R.uncertain or R.claimUncertain or (attempt and attempt.intentReserved) or (job and job.acceptUncertain)
        local outcome = orangeOwned(snapshot) and "complete" or (completion and "needs_claim" or (unknownIntent and "unknown" or "needs_trade"))
        local body = { verification = "client_ack", inventoryValid = true, orangeOwned = orangeOwned(snapshot), fruits = data.list,
            quest = nil, outcome = outcome, nativePending = false, resumeRequested = true,
            noticeSeen = completion and true or false, tradeConfirmed = completion and true or false,
            completionSource = completion and "autotrade_text" or nil }
        if completion and job then
            body.teamId, body.generation, body.commandId = job.teamId, job.generation, job.commandId
        end
        local ack, problem = request("reconcile", body, function() return workPermit(run, bound) and not pendingNative() end, run)
        if not ack then return false, problem end
        if ack.reconcileRequired or outcome == "unknown" then
            local serverReason = type(ack.account) == "table" and stringField(ack.account.blockedReason, 96)
                and (" [" .. ack.account.blockedReason .. "]") or ""
            report("TRADE_RESULT_RECONCILIATION_REQUIRED", "blocked", "Prior accept/Claim outcome is unknown" .. serverReason .. "; no new native accept, Claim or fabricated not_completed evidence")
            return false
        end
        R.requireReconcile, R.reconcileAt, R.uncertain, R.acceptDrain = false, nil, false, false
        if completion then
            attempt.confirmed = true
            if ack.job and ack.job.tradeCompleted then completedAuthorization(ack.job); return finishDojo(run, bound, ack.job) end
            report("WAIT_PEER_TRADE_PROOF", "wait", "Own completion evidence reconciled; wait for both clients' completed trade before direct Dojo Claim")
        elseif outcome == "needs_trade" then
            R.attempt, R.hop, R.claimRoundKey, R.needsClaim = nil, {}, nil, false
            disconnectNotices()
            report("RESUMED_PRE_ACCEPT", "wait", "Authenticated UserId/current server state resumed without repeating an unresolved native action")
        elseif outcome == "complete" then report("DONE", "done", "Actual inventory contains Dojo Belt (Orange)") end
        return true
    end
    local function perform(run, bound, job)
        if not job then report("WAIT_COMPATIBLE_PAIR", "wait", "Presence registered; waiting for a compatible two-account pair on the 10-second matching cycle"); return true end
        if not commandPermit(run, bound, job) then return false, "JOB_COMMAND_OR_LEASE_NOT_FRESH" end
        local attempt = R.attempt
        if job.acceptUncertain and not job.tradeCompleted then
            requireReconcile("SERVER_PRIOR_ACCEPT_RESULT_UNKNOWN", true)
            return false, "UNKNOWN_PRIOR_ACCEPT_NO_REPLAY"
        end
        if attempt and attempt.key ~= roundKey(job) and attempt.intentReserved and not attempt.confirmed then
            requireReconcile("DIFFERENT_ROUND_WITH_UNRESOLVED_ACCEPT", true); return false
        end
        if job.stage == "leader_scanning" or job.stage == "leader_travel" or job.stage == "member_join" then return hostStage(run, bound, job) end
        if game.JobId ~= job.hostJobId then return false, "ACTUAL_HOST_NOT_ASSIGNED_JOB_ID" end
        if job.stage == "questing" then return requestQuestBeforeTrade(run, bound, job) end
        if job.stage == "waiting_seats" then
            local moved, why = moveTo(run, bound, WAITING, function() return commandPermit(run, bound, job) end)
            if not moved then return false, why end
            local movingOwner, moving = Movement.currentOwner()
            if moving or pendingNative() or (bound.root.Position - WAITING.Position).Magnitude > 25 then return false, "WAITING_AREA_MOVEMENT_NOT_DRAINED" end
            if job.waitingReady == false then
                return status(run, bound, job, "ready", { atWaitingArea = true, movementPending = false })
            end
            return statusOnce(run, bound, job, "ready", { atWaitingArea = true, movementPending = false })
        end
        if job.stage == "seating" then
            local otherIndex = job.seat == job.seatPair[1] and job.seatPair[2] or job.seatPair[1]
            local sat, why = sitAtPair(run, bound, job)
            if not sat then
                if why ~= "TRADE_GUI_OR_PAIR_CONFIRM_TIMEOUT" or not commandPermit(run, bound, job) or pendingNative() then return false, why end
                local ack, problem = status(run, bound, job, "seat_failed", {
                    seat = job.seat, partnerSeat = otherIndex, partnerUserId = job.partnerUserId,
                    reason = stringField(why, 96) and why or "TRADE_GUI_OR_PAIR_CONFIRM_TIMEOUT" })
                if not ack then return false, problem end
                R.seatingAttempt = nil
                report("SEAT_PAIR_CHANGED", "wait", "Server đã đổi cặp ghế chung; leader lẻ, member chẵn")
                return true
            end
            return statusOnce(run, bound, job, "seated", { seat = job.seat, partnerSeat = otherIndex,
                partnerUserId = job.partnerUserId, tradeGuiOpen = true, verification = "trade_ui" })
        end
        if job.stage == "dojo" then return finishDojo(run, bound, job) end
        if job.stage == "uncertain" then
            if attempt and attempt.nativeIssued then return observeTrade(run, bound, job, attempt) end
            requireReconcile("SERVER_ROUND_UNCERTAIN", attempt and attempt.intentReserved); return false
        end
        if not attempt or attempt.key ~= roundKey(job) then
            local why; attempt, why = newAttempt(job)
            if not attempt then return false, why end
        end
        if attempt.acceptFinished then return observeTrade(run, bound, job, attempt) end
        if attempt.intentAcknowledged then return acceptOnce(run, bound, job, attempt) end
        if attempt.intentReserved then
            R.uncertain = true
            report("ACCEPT_STATUS_UNCERTAIN", "wait", "Status Accept chưa rõ kết quả; chờ đồng bộ cùng phiên, không tạo batch mới")
            return false
        end
        if job.stage == "offering" or job.stage == "accepting" or job.stage == "confirming" then
            local ready, evidence = addOffers(run, bound, job, attempt)
            if not ready then
                if attempt.addFailed and not attempt.failureReported and commandPermit(run, bound, job) then
                    local reason = utf8Prefix(tostring(attempt.addFailed):gsub("%c", " "), 96)
                    local ack, problem = status(run, bound, job, "failed", { reason = reason })
                    if not ack then return false, problem end
                    attempt.failureReported, attempt.tradeFailed = true, true
                end
                return false, evidence
            end
            local idle, idleWhy = syncIdlePresence(run, bound)
            if not idle then return false, idleWhy end
            local acked, reason = statusOnce(run, bound, job, "offer_ready", evidence, tostring(job.offerRevision))
            if not acked then return false, reason end
            return acceptOnce(run, bound, R.job or job, attempt) -- Không chờ offer_ready của nick kia.
        end
        return false, "UNSUPPORTED_SERVER_STAGE"
    end

    local function finalComplete(run, bound)
        local job, snapshot = R.job, inventory()
        if not orangeOwned(snapshot) then return false end
        if not R.finalizeDeadline then R.finalizeDeadline = os.clock() + 10 end
        if not job or job.stage ~= "dojo" or not completedAuthorization(job) then
            -- Authenticated heartbeat still reports actual Orange even without a surviving team/round.
            if os.clock() >= R.finalizeDeadline then R.finalizePending = false end
            return false
        end
        local data = fruits(snapshot)
        if not data then return false end
        local function permit()
            local current = R.job
            local live = actorNow()
            return available() and run == epoch and not R.blocked and not R.permission and sameActor(bound, live)
                and not gameLocked(bound) and orangeOwned(inventory()) and current and commandKey(current) == commandKey(job)
                and R.serverNow and R.serverNow + (R.serverUncertaintyMs or 0) + (os.clock() - R.serverSampleAt) * 1000 < current.leaseExpiresAt
        end
        local key = commandKey(job) .. "|complete"
        if R.acknowledgements[key] then R.finalizePending = false; return true end
        local body = teamBody(job); body.status, body.evidence = "complete", outcomeEvidence(snapshot, data, nil)
        local ack = request("status", body, permit, run)
        if ack then R.acknowledgements[key], R.finalizePending = os.clock(), false; return true end
        if os.clock() >= R.finalizeDeadline and not pendingHttp() then R.finalizePending = false end
        return false
    end

    local actorConnections, lifetimeConnections = {}, {}
    local function cancelActor(character)
        if character and actor and character ~= actor.character then return end
        epoch = epoch + 1
        releaseMotion()
        if R.attempt and (R.attempt.intentReserved or R.attempt.nativeIssued) and not R.attempt.confirmed then
            R.uncertain = true
            requireReconcile("ACTOR_CHANGED_WITH_PENDING_TRADE_INTENT", true)
        end
        actor = nil
    end
    local function bindActor(bound)
        if sameActor(actor, bound) then return end
        if actor then cancelActor(actor.character) end
        for _, c in ipairs(actorConnections) do pcall(function() c:Disconnect() end) end
        actorConnections = {}
        actor = bound
        actorConnections[#actorConnections + 1] = bound.humanoid.Died:Connect(function() if sameActor(actor, bound) then cancelActor(bound.character) end end)
        actorConnections[#actorConnections + 1] = bound.character.ChildRemoved:Connect(function(child)
            if (child == bound.root or child == bound.humanoid) and sameActor(actor, bound) then cancelActor(bound.character) end
        end)
    end
    local function pruneRuntime()
        local now = os.clock()
        for key, at in pairs(R.acknowledgements) do if now - at >= TTL then R.acknowledgements[key] = nil end end
        local count = 0
        for _ in pairs(R.acknowledgements) do count = count + 1 end
        if count > 64 then R.acknowledgements = {} end
        for key, ledger in pairs(R.claim) do
            if ledger.expiresAt and now >= ledger.expiresAt and not pendingNative() then
                if ledger.issued and not ledger.roundSettled and not orangeOwned(inventory()) then
                    R.claimUncertain, R.uncertain = true, true
                    requireReconcile("EXPIRED_UNRESOLVED_CLAIM", true)
                end
                R.claim[key] = nil -- Only after real native completion; uncertainty survives as a reconciliation latch, not old account data.
            end
        end
        for key, value in pairs(R.hop) do
            if value.createdAt and now - value.createdAt >= TTL then
                if value.dispatched then requireReconcile("LOCAL_HOP_RUNTIME_TTL_EXPIRED", false) end
                R.hop[key] = nil
            end
        end
        if R.completedTrade and now >= R.completedTrade.expiresAt and not pendingNative() then
            local ledger = R.claim[R.completedTrade.key]
            if not ledger or not ledger.roundSettled then
                R.claimUncertain = ledger and ledger.issued == true or false
                requireReconcile("COMPLETED_TRADE_RUNTIME_TTL_EXPIRED", R.claimUncertain)
            end
            R.completedTrade, R.needsClaim, R.finalizePending = nil, false, false
        end
        if R.attempt and now >= R.attempt.expiresAt and not pendingNative() then
            local intent = R.attempt.intentReserved
            disconnectNotices()
            R.attempt = nil
            requireReconcile("LOCAL_TRADE_RUNTIME_TTL_EXPIRED", intent)
        end
        if R.registered and R.expiresAt and now >= R.expiresAt then
            R.registered, R.job = false, nil
            requireReconcile("VALID_HEARTBEAT_TTL_EXPIRED", R.attempt and R.attempt.intentReserved)
        end
        if R.nativeJob and R.nativeJob.done and R.nativeJob.returnedAt and now - R.nativeJob.returnedAt >= TTL then R.nativeJob = nil end
        if R.httpJob and R.httpJob.done and R.httpJob.returnedAt and now - R.httpJob.returnedAt >= TTL then R.httpJob = nil end
    end
    local api = {}
    function api:Start()
        if destroyed or started then return false end
        if badRuntime then report("ORANGE_RUNTIME_UNCERTIFIED", "blocked", "Unknown runtime record not replaced; no action started"); return false end
        started = true
        lifetimeConnections[#lifetimeConnections + 1] = Player.CharacterRemoving:Connect(cancelActor)
        pumpThread = true
        task.spawn(function()
            while available() do
                if not pendingHttp() and #R.queue > 0 and not R.blocked then
                    local entry = table.remove(R.queue, 1)
                    local ok, err = pcall(pumpOnce, entry)
                    if not ok then
                        entry.reason, entry.done = "HTTP_DISPATCHER_ERROR", true
                        if isPermission(err) then block("HTTP_PERMISSION_DENIED", "Approved local HTTP denied; no fallback", true)
                        else report("HTTP_DISPATCHER_WAIT", "wait", "HTTP dispatcher failed without fabricated ACK") end
                    end
                end
                task.wait(0.05)
            end
            for _, entry in ipairs(R.queue) do if entry.ownerEpoch == ownerEpoch then entry.done, entry.reason = true, "HOST_TEARDOWN" end end
            pumpThread = false -- Any true pending approved request returns through pumpOnce before this line.
        end)
        heartbeatThread = true
        task.spawn(function()
            local nextBeat, nextConfig = 0, 0
            while available() and not R.permission do
                if not R.serverEpoch then
                    if os.clock() >= nextConfig then
                        nextConfig = os.clock() + HEARTBEAT
                        local config = request("config", {}, nil)
                        if config then
                            nextConfig = 0
                            loadHandoff()
                        end
                    end
                elseif not R.handoffLoaded then loadHandoff()
                elseif R.forceHeartbeat or os.clock() >= nextBeat then
                    R.forceHeartbeat = false
                    nextBeat = os.clock() + HEARTBEAT
                    local ack = request("heartbeat", {}, nil)
                    if ack and R.inboundHandoff and game.JobId == R.inboundHandoff.targetJobId then clearHandoff() end
                end
                pruneRuntime()
                task.wait(0.1)
            end
            heartbeatThread = false
        end)
        actionThread = true
        task.spawn(function()
            while available() do
                local snapshot = inventory()
                if orangeOwned(snapshot) then
                    releaseMotion()
                    R.claimUncertain, R.acceptDrain = false, false
                    local bound = actorNow()
                    if bound and R.finalizePending then
                        actionActive = true
                        pcall(finalComplete, epoch, bound)
                        actionActive = false
                    end
                    report("DONE", "done", "Actual inventory byName['Dojo Belt (Orange)'] > 0; no native accept/Claim ACK used as completion")
                elseif R.blocked or R.permission then
                    report("ORANGE_BLOCKED", "blocked", R.blocked or R.permission)
                elseif not admitted() or (Host.otherMotion and Host.otherMotion()) then
                    report("WAIT_P2T3_CHECKPOINT", "wait", "Presence only; no trade action until actual highest2 / Phase2 / Task3, Yellow drain and host admission")
                elseif not R.registered or not R.lastHeartbeatAt or os.clock() - R.lastHeartbeatAt >= 15 then
                    local errSuffix = R.lastHttpError and (" [" .. R.lastHttpError .. "]") or ""
                    report("WAIT_LOCAL_REGISTRATION", "wait", "Waiting for a valid fresh authenticated local heartbeat" .. errSuffix .. "; no claim of connection before ACK")
                else
                    local bound = actorNow()
                    if bound then
                        bindActor(bound)
                        local run = epoch
                        actionActive = true
                        local ok, result, why
                        if R.requireReconcile and R.freshEntryEligible and not R.uncertain then
                            ok, result = true, true
                            local reasonSuffix = R.reconcileReason and (" [" .. R.reconcileReason .. "]") or ""
                            report("WAIT_FIRST_P2T3_REGISTRATION", "wait", "First actual P2T3 entry awaits server-approved fresh-entry reconciliation" .. reasonSuffix .. "; both join the same server, then RequestQuest before ComeTrade")
                        elseif R.requireReconcile then
                            -- Preserve a narrow actual-outcome evidence path for the existing intent, never new actions.
                            if R.job and R.attempt and R.attempt.nativeIssued and not R.attempt.confirmed then
                                ok, result, why = pcall(observeTrade, run, bound, R.job, R.attempt)
                            else ok, result, why = pcall(reconcile, run, bound) end
                        elseif R.needsClaim or completedAuthorization(R.job) then
                            ok, result, why = pcall(finishDojo, run, bound, R.job)
                        else ok, result, why = pcall(perform, run, bound, R.job) end
                        actionActive = false
                        releaseMotion()
                        if not ok then
                            if isPermission(result) then block("ORANGE_ACTION_PERMISSION", "Game action access denied; no alternate path", true)
                            else report("ORANGE_RECOVERY_WAIT", "wait", "Action failed; retain true pending and side-effect uncertainty, no native replay") end
                        elseif not result and why and cached.state ~= "blocked" then report("ORANGE_ACTION_WAIT", "wait", tostring(why)) end
                    else report("WAIT_ORANGE_ACTOR", "wait", "Waiting for a live exact character/Humanoid/HRP triple") end
                end
                task.wait(0.3)
            end
            actionActive, actionThread = false, false
            releaseMotion()
        end)
        return true
    end
    function api:GetSnapshot() return cached end -- PURE CACHE ONLY: no UI/inventory/HTTP/physics readers.
    function api:Busy()
        local movementOwner, moving = Movement.currentOwner()
        return actionActive or pendingNative() or R.acceptDrain == true or R.finalizePending == true
            or R.cleanupError ~= nil or (moving and movementOwner == OWNER)
        -- All-phase presence HTTP/pump/idle workers do not own the actor and never make White/Yellow busy.
    end
    function api:HasPending()
        return actionThread or heartbeatThread or pumpThread or pendingNative() or ownPendingHttp() or R.cleanupError ~= nil
    end
    function api:PauseActor(character) cancelActor(character) end
    function api:Retry()
        if destroyed or R.permission or R.blocked or R.cleanupError or pendingNative() or pendingHttp() then return false end
        -- Never clears intent, accept/claim ambiguity, server epoch/session or TTL reconciliation requirements.
        report("ORANGE_RECHECK_READY", "wait", "Recheck current actual state; no old action or permission latch cleared")
        return true
    end
    function api:Destroy()
        if destroyed then return end
        destroyed = true; epoch = epoch + 1
        releaseMotion(); disconnectNotices()
        for _, c in ipairs(actorConnections) do if not pcall(function() c:Disconnect() end) then R.cleanupError = R.cleanupError or "ACTOR_DISCONNECT_FAILED" end end
        for _, c in ipairs(lifetimeConnections) do if not pcall(function() c:Disconnect() end) then R.cleanupError = R.cleanupError or "LIFETIME_DISCONNECT_FAILED" end end
        -- Do not falsify native/HTTP/thread pending. Real coroutine/InvokeServer/RequestAsync returns own the drain flags.
    end
    return table.freeze(api)
end

-- [09G] GREEN P3T1 — DOJO / MUA THUYỀN / DANGER 6 (06:00) / RESET / CLAIM ---
-- Giữ đúng workflow và logic createMainGreenEngine trong BanChinhCanLam.txt;
-- di chuyển nhân vật dùng thẳng module Movement (KaitunV4 + SubmergedExit) sẵn có.
local function createGreenLocalService(Host)
    local MainCONFIG, MainMovement = CONFIG, Movement
    local Player, PlayerGui = player, playerGui
    local OWNER = "GreenP3T1"
    local Services = {
        Players = game:GetService("Players"), ReplicatedStorage = game:GetService("ReplicatedStorage"),
        TweenService = game:GetService("TweenService"), RunService = game:GetService("RunService"),
        CollectionService = game:GetService("CollectionService"),
    }

    local Danger = {}
    -- Chỉ đọc Number.Text tại HUD Compass mới; không dùng nhãn Main.* hoặc Attribute làm bằng chứng.
    local COMPASS_NUMBER = { "HUDRoot", "Root", "HUD", "CoreSafeArea", "Compass", "Dial", "Danger", "Level", "Number" }
    local COMPASS_PATH = "PlayerGui." .. table.concat(COMPASS_NUMBER, ".")
    function Danger.parse(raw)
        if type(raw) ~= "string" then return nil end
        local text = raw:gsub("<.->", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if text == "" then return nil end
        local lower = text:lower()
        local digit = text:match("^(%d+)$")
            or lower:match("^lv[%.%s:]*(%d+)$")
            or lower:match("^level[%.%s:]*(%d+)$")
            or lower:match("^danger%s*level[%.%s:]*(%d+)$")
        local level = digit and tonumber(digit) or nil
        if level and level % 1 == 0 and level >= 0 and level <= 6 then return level end
        return nil
    end
    function Danger.visible(node, gui)
        local object = node
        while object and object ~= gui do
            if object:IsA("GuiObject") and not object.Visible then return false, "Visible=false @ " .. object.Name end
            if object:IsA("ScreenGui") and not object.Enabled then return false, "ScreenGui disabled" end
            if object:IsA("CanvasGroup") and object.GroupTransparency >= 1 then return false, "GroupTransparency=1" end
            object = object.Parent
        end
        return object == gui, object == gui and "visible" or "detached"
    end
    function Danger.new(targetPlayer)
        local state = { sampledAt = 0, status = "unknown", reason = "Chưa đọc Compass Number", sources = {} }
        function state.read(now)
            state.sampledAt, state.status, state.level = now, "unknown", nil
            state.raw, state.path, state.sources = "", COMPASS_PATH, {}
            local character = targetPlayer.Character
            local humanoid = character and character:FindFirstChildOfClass("Humanoid")
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if not character or character == state.removingCharacter or not character.Parent or not humanoid
                or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
                state.reason = "Compass UNKNOWN: CHARACTER_NOT_ALIVE"
                return state
            end
            -- Resolve từng lần đọc: Number cũ sau khi HUD tái tạo không còn là nguồn hợp lệ.
            local gui = targetPlayer:FindFirstChild("PlayerGui")
            local node = gui
            for _, name in ipairs(COMPASS_NUMBER) do node = node and node:FindFirstChild(name) end
            if not node or not (node:IsA("TextLabel") or node:IsA("TextButton")) then
                state.reason = "Compass UNKNOWN: EXACT_NUMBER_PATH_MISSING · " .. COMPASS_PATH
                return state
            end
            local raw = node.Text
            state.raw, state.path = utf8Prefix(tostring(raw), 100), node:GetFullName()
            local visible, reason = Danger.visible(node, gui)
            if not visible or node.TextTransparency >= 1 then
                state.reason = "Compass UNKNOWN: " .. (visible and "NUMBER_NOT_VISIBLE" or reason)
                return state
            end
            local level = Danger.parse(raw)
            state.sources[1] = { path = state.path, raw = state.raw, visible = true, reason = reason, level = level }
            if level == nil then
                state.reason = "Compass UNKNOWN: NUMBER_TEXT_UNKNOWN · " .. state.raw
                return state
            end
            state.status, state.level = "observed", level
            state.reason = "Compass Number " .. tostring(level) .. " đang hiển thị tại " .. state.path
            return state
        end
        return state
    end

    local CONFIG = {
        Version = "1.0-main-green-private",
        WhiteItem = "Dojo Belt (White)", YellowItem = "Dojo Belt (Yellow)",
        OrangeItem = "Dojo Belt (Orange)", GreenItem = "Dojo Belt (Green)",
        Trainer = CFrame.new(5868.453125, 1207.7784423828125, 870.819580078125) * CFrame.new(0, 4, -2),
        BoatShop = CFrame.new(-16204.0810546875, 9.0863618850708, 479.2259521484375), BoatType = "PirateBrigade",
        SeaTarget = Vector3.new(-32975.9921875, 0, 25963.7109375),
        GreenSeconds = 360, ShipSpeed = 250, CharacterSpeed = 200,
        ResetDeathSeconds = 8, ResetRespawnSeconds = 45, MaxResetAttempts = 2,
        TickSeconds = 0.1, PulseSeconds = 0.2,
        CharacterMaxSeconds = 900, TrainerTolerance = 8, BoardSeconds = 10,
        SailMaxSeconds = 660, BoatArrivalDistance = 40, FaceTravelDirection = true,
        ZeroOwnedAssemblyVelocity = true, CorrectionDistance = 35, ReleaseSeconds = 0.8,
        ReleaseTolerance = 20, ShipMaxSeconds = 1050, MaxTrackedParts = 600, SampleSeconds = 0.4, MaxSamples = 36,
        InteractionGapSeconds = 3, RemoteTimeoutSeconds = 15, InventoryFreshSeconds = 5,
        InventoryInitSeconds = 22, InventoryVerifySeconds = 24,
        QuestFreshSeconds = 25, BuyGapSeconds = 15, BoatSpawnSeconds = 15, MaxBuyAttempts = 2,
        MaxLogEntries = 80, RecoveryDelaySeconds = 2, MaxTransportRetries = 3,
    }

    local Gate = HostDrain.greenP3T1
    local uncertified
    if Gate ~= nil and (type(Gate) ~= "table" or Gate.version ~= 1
        or type(Gate.green) ~= "table" or type(Gate.green.elapsed) ~= "number"
        or type(Gate.green.round) ~= "number" or type(Gate.green.stage) ~= "string"
        or (Gate.job ~= nil and (type(Gate.job) ~= "table" or type(Gate.job.done) ~= "boolean"))) then
        uncertified = "E_GREEN_REGISTRY: Trạng thái Green cũ không kiểm chứng được; không ghi đè"
    end
    local sameSession = Gate ~= nil and not uncertified
    if Gate == nil or uncertified then
        Gate = { version = 1, serial = 0, jobSerial = 0, receipts = {}, ownsRoute = false, routeDraining = false,
            admitted = false, lastQuestAt = -math.huge, lastInteractAt = -math.huge, lastBuyAt = -math.huge,
            green = { elapsed = 0, round = 1, stage = "NEED_DOJO", deaths = 0, recoveries = 0 } }
        if not uncertified then HostDrain.greenP3T1 = Gate end
    end
    if uncertified then HostDrain.blockedReason = HostDrain.blockedReason or uncertified end
    Gate.serial = (Gate.serial or 0) + 1

    local Session = {
        id = Gate.serial, generation = 0, running = false, workerAlive = false, recovering = false, acquiring = false, destroyed = false,
        phase = "WAIT_CHECKPOINT", phaseAt = os.clock(), taskText = "Green P3T1: chờ checkpoint Orange cao nhất.",
        cause = sameSession and "RELOAD" or "STARTUP", entry = sameSession and "SAME_SERVER_RELOAD" or "FRESH_JOIN",
        born = os.clock(), logs = {}, connections = {}, completed = {}, character = nil, quest = nil, questSeq = 0,
        inventory = nil, inventoryValid = false, inventoryError = nil, lease = nil, movement = nil, ship = nil,
        timerArmed = false, timerLast = nil, transportRetries = 0,
        danger = nil, dangerRaw = "", dangerReason = "Chưa đọc danger đang hiển thị",
        ownedConfirmed = false, errorCode = nil, errorText = nil,
    }
    Gate.current = Session
    local Broker, Inventory, CharMove, Boat, Quest, Flow = {}, {}, {}, {}, {}, {}
    local dangerReader = Danger.new(Player)
    local monitorAlive = false
    local cached = table.freeze({ state = "wait", badge = "WAIT", stage = "WAIT_CHECKPOINT",
        detail = "Green P3T1: chờ checkpoint Orange cao nhất.", runtimeDetail = "Green: chờ checkpoint",
        elapsed = Gate.green.elapsed or 0, remaining = math.max(0, CONFIG.GreenSeconds - (Gate.green.elapsed or 0)),
        retryable = false, sampledAt = os.clock() })

    local function formatClock(seconds)
        local whole = math.max(0, math.floor(tonumber(seconds) or 0))
        return ("%02d:%02d"):format(math.floor(whole / 60), whole % 60)
    end
    local function getEnv()
        if type(getgenv) == "function" then
            local ok, env = pcall(getgenv)
            if ok and type(env) == "table" then return env end
        end
        return _G
    end
    local function sharedLease()
        local env = getEnv()
        local lease = env.__DracoGreenTradeRemoteLease
        if lease == nil then
            lease = {}
            env.__DracoGreenTradeRemoteLease = lease
        elseif type(lease) ~= "table" then
            Gate.permission = Gate.permission or "E_GREEN_LEASE_SCHEMA: Shared remote lease sai dạng"
            return { token = true }
        end
        if lease.permissionError ~= nil and (lease.permissionUserId == nil or lease.permissionUserId == Player.UserId)
            and (lease.permissionJobId == nil or lease.permissionJobId == game.JobId)
            and (lease.permissionGame == nil or lease.permissionGame == game) then
            Gate.permission = Gate.permission or Session.clean(lease.permissionError)
        end
        return lease
    end
    local function available()
        return not Session.destroyed and alive and BeltHost.alive() and Host.gui and Host.gui.Parent == PlayerGui
            and Gate.current == Session and not uncertified
    end
    local function hasGreen(snapshot)
        return type(snapshot) == "table" and snapshot.valid == true and type(snapshot.byName) == "table"
            and (snapshot.byName[CONFIG.GreenItem] or 0) > 0
    end
    local function ownsPrerequisites(snapshot)
        return type(snapshot) == "table" and snapshot.valid == true and type(snapshot.byName) == "table"
            and (snapshot.byName[CONFIG.WhiteItem] or 0) > 0
            and (snapshot.byName[CONFIG.YellowItem] or 0) > 0
            and (snapshot.byName[CONFIG.OrangeItem] or 0) > 0
    end
    local function routeMatches(snapshot)
        if not snapshot or not snapshot.valid or hasGreen(snapshot) or not ownsPrerequisites(snapshot) then return false end
        local route = DojoBeltProgress:Resolve(snapshot)
        return route.valid and route.highest == 3 and route.phase == 3 and route.task == 1
    end

    function Session.clean(value, limit)
        local text = tostring(value or ""):gsub("[%c]", " "):gsub("%s+", " ")
        for _, word in ipairs({ "[Kk][Ee][Yy]", "[Tt][Oo][Kk][Ee][Nn]", "[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]" }) do
            text = text:gsub("(" .. word .. "%s*[:=]%s*)%S+", "%1<redacted>")
        end
        text = text:gsub("[Bb][Ee][Aa][Rr][Ee][Rr]%s+[%w%._%-%+/=]+", "Bearer <redacted>")
        return utf8Prefix(text, limit or 240)
    end
    function Session.isPermission(value)
        local text = tostring(value or ""):lower()
        for _, needle in ipairs({ "permission", "identity", "security", "access denied", "not authorized",
            "not permitted", "lacking capability", "cannot require a non", "not accessible", "forbidden" }) do
            if text:find(needle, 1, true) then return true end
        end
        return false
    end
    function Session.replyPermission(value)
        if type(value) == "string" then return Session.isPermission(value) and value or nil end
        if type(value) == "table" then
            for _, key in ipairs({ "Error", "Message", "Code", "Status", "text" }) do
                local text = value[key]
                if type(text) == "string" and Session.isPermission(text) then return text end
            end
        end
        return nil
    end
    function Session.log(level, code, text)
        Session.logs[#Session.logs + 1] = string.format("+%06.1f [%s] %s | %s", os.clock() - Session.born,
            level, code, Session.clean(text, 300))
        if #Session.logs > CONFIG.MaxLogEntries then table.remove(Session.logs, 1) end
    end
    local function syncSnapshot(overrideStage, overrideState, overrideDetail)
        local g = Gate.green
        local elapsed = math.clamp(g.elapsed or 0, 0, CONFIG.GreenSeconds)
        local remaining = math.max(0, math.ceil(CONFIG.GreenSeconds - elapsed))
        local workflowStep = 0
        if Session.lease or g.sailedRound == g.round or g.stage == "COUNTING" or elapsed > 0 then workflowStep = 1 end
        if g.stage == "COUNTING" or elapsed > 0 then workflowStep = 2 end
        if elapsed >= CONFIG.GreenSeconds then workflowStep = 3 end
        if g.resetDoneRound == g.round then workflowStep = 4 end
        if Gate.greenOwned or Session.ownedConfirmed then workflowStep = 5 end
        local workflowLabels = { "Chuẩn bị Green", "Đã ra biển", "Đã bắt đầu cộng giờ", "Đủ giờ · chờ reset", "Đã hồi sinh · tới Dojo", "Đã có Green thật" }
        local label = workflowLabels[workflowStep + 1]
        local stage = overrideStage or Session.phase
        local state = overrideState
        if not state then
            if Gate.greenOwned or Session.ownedConfirmed or stage == "GREEN_OWNED" then state = "done"
            elseif Gate.permission or Gate.movementCleanupError or HostDrain.blockedReason or Session.errorCode then state = "blocked"
            elseif Session.running and not Session.recovering and not Session.acquiring
                and stage ~= "GREEN_GATE_WAIT" and stage ~= "GREEN_HOST_WAIT"
                and stage ~= "DOJO_PENDING" and stage ~= "INVENTORY_WAIT"
                and stage ~= "RESPAWN_WAIT" and stage ~= "STARTUP_WAIT" then state = "working"
            else state = "wait" end
        end
        local detailBody = overrideDetail or (Session.errorCode and ("[" .. tostring(Session.errorCode) .. "] " .. tostring(Session.errorText or Session.taskText)) or Session.taskText)
        local counting = Session.timerArmed and Session.phase == "GREEN_STRAIGHT" and not Session.recovering
            and Session.ship ~= nil and Session.ship.phase == "travel" and not Session.ship.finished
            and Session.lease ~= nil and Session.dangerMeta ~= nil and Session.dangerMeta.status == "observed"
            and Session.dangerMeta.level == 6 and os.clock() - Session.dangerMeta.sampledAt <= 1
        local dangerTag = Session.danger ~= nil and ("Danger " .. tostring(Session.danger)) or "Danger ?"
        local modeTag = counting and " · đang cộng" or ""
        local timeLine = ("Thời gian %s / 06:00 · còn %s%s · %s · %s"):format(
            formatClock(elapsed), formatClock(remaining), modeTag, label, dangerTag)
        local retryable = state == "blocked" and Gate.permission == nil and Gate.movementCleanupError == nil
            and HostDrain.blockedReason == nil and not uncertified and not Broker.pending()
        cached = table.freeze({
            state = state,
            badge = state == "done" and "DONE" or (state == "blocked" and "BLOCKED" or (state == "working" and "WORKING" or "WAIT")),
            stage = stage,
            detail = timeLine .. "\n" .. tostring(detailBody or ""),
            runtimeDetail = ("Green %s · %s/06:00 (%s) · %s"):format(stage, formatClock(elapsed), dangerTag, utf8Prefix(tostring(detailBody or ""), 85)),
            elapsed = elapsed, remaining = remaining, round = g.round,
            workflowStep = workflowStep, workflowLabel = label, timerCounting = counting,
            retryable = retryable, sampledAt = os.clock(),
        })
    end
    function Session.setPhase(phase, text, cause)
        if Session.phase ~= phase then Session.phaseAt = os.clock(); Session.log("INFO", phase, text) end
        Session.phase, Session.taskText = phase, text
        if cause then Session.cause = cause end
        syncSnapshot()
    end
    function Session.getCharacter()
        local char = Player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not char or char == dangerReader.removingCharacter or not char:IsDescendantOf(workspace)
            or not hum or hum.Parent ~= char or hum.Health <= 0
            or not root or not root:IsA("BasePart") or root.Parent ~= char then
            return nil, nil, nil
        end
        return char, hum, root
    end
    function Session.requireNewBoat()
        local oldBoat = Session.lease and Session.lease.boat or Session.selectedBoat
        if oldBoat then
            Gate.green.retiredBoats = Gate.green.retiredBoats or setmetatable({}, { __mode = "k" })
            Gate.green.retiredBoats[oldBoat] = true
        end
        Gate.green.requireFreshBoat = true
    end
    function Session.allowed()
        if not available() or Gate.permission or Gate.movementCleanupError or HostDrain.blockedReason
            or not Host.baseReady() or not BeltHost.phase1Allowed() or SeaDetector.read().number ~= 3
            or not Player.Team or Player.Team.Name ~= MainCONFIG.team then return false end
        local snapshot = SharedInventoryService:GetSnapshot()
        if snapshot and snapshot.valid then
            if hasGreen(snapshot) then return false end
            return routeMatches(snapshot)
        end
        -- Snapshot mới là điều kiện admission/verify, không cắt ngang 360s khi đang ở ngoài biển.
        return Gate.admitted == true
    end
    function Session.active(run)
        return not Session.destroyed and Gate.current == Session and Session.running and not Session.recovering and not Session.acquiring
            and Session.generation == run and Gate.permission == nil and Gate.movementCleanupError == nil
            and Session.allowed()
    end
    function Session.sleep(run, seconds)
        local untilAt = os.clock() + math.max(0, seconds)
        while Session.active(run) and os.clock() < untilAt do
            task.wait(math.min(CONFIG.TickSeconds, math.max(0, untilAt - os.clock())))
        end
        return Session.active(run)
    end
    function Session.pauseTimer()
        Session.timerArmed, Session.timerLast = false, nil
        if Gate.green.elapsed >= CONFIG.GreenSeconds and Gate.green.stage ~= "RESET_FOR_DOJO" then
            Gate.green.stage = "DOJO_CHECK"
        end
    end
    function Session.beginNextGreenRound()
        local g = Gate.green
        g.elapsed, g.stage, g.round, g.routeDirection = 0, "NEED_DOJO", g.round + 1, nil
        g.resetActor, g.resetAt, g.resetDoneRound, g.resetAttemptRound, g.resetAttempts = nil, nil, nil, nil, 0
        g.sailedRound = nil
    end
    function Session.releaseResources()
        Session.pauseTimer()
        CharMove.cancel()
        Boat.release()
    end
    local function abort(code, text)
        error({ mainGreenControl = true, code = code, text = text or code }, 0)
    end
    local function checked(run, ok, value, text)
        if not Session.active(run) then abort("E_CANCELLED", "Green owner/gate đã đổi") end
        if not ok then abort(value or "E_INTERNAL", text or tostring(value)) end
        return value
    end
    function Session.stop(reason, code)
        if Session.destroyed then return end
        Session.generation = Session.generation + 1
        Session.running, Session.recovering, Session.acquiring, Session.inventoryValid = false, false, false, false
        if Gate.ownsRoute then Gate.routeDraining = true end
        Session.releaseResources()
        Session.errorCode, Session.errorText = code, code and Session.clean(reason, 300) or nil
        Session.setPhase(code and "GREEN_HOLD" or "GREEN_STOPPED", reason or "Đã dừng Green P3T1", code and "ERROR" or "MAIN_STOP")
    end
    function Session.fail(code, text)
        if Session.isPermission(text) then
            Gate.permission = Gate.permission or Session.clean(text)
            HostDrain.blockedReason = HostDrain.blockedReason or ("E_GREEN_PERMISSION: " .. Gate.permission)
            code = "E_PERMISSION"
        end
        Session.stop(text or code, code)
    end
    function Session.requestRecovery(cause, text)
        if not Session.running or Session.destroyed or Session.recovering then return end
        -- Nếu chết đúng sau 360s trước lệnh reset, cái chết thực đã thỏa bước reset; giữ actor cũ để đối chiếu hồi sinh.
        local g = Gate.green
        if cause == "DEATH" and g.elapsed >= CONFIG.GreenSeconds and g.resetDoneRound ~= g.round
            and not g.resetActor and Session.character then
            g.resetActor, g.resetAt, g.stage = Session.character, os.clock(), "RESET_FOR_DOJO"
        end
        Session.generation = Session.generation + 1
        Session.recovering, Session.acquiring, Session.inventoryValid = true, true, false
        if cause == "DEATH" or cause == "BOAT_LOST" or cause == "REBOARD" then
            Session.requireNewBoat()
        end
        Session.releaseResources()
        Session.lastRecovery, Session.cause = cause, cause
        if cause == "DEATH" then Gate.green.deaths = Gate.green.deaths + 1; Session.transportRetries = 0
        else Gate.green.recoveries = Gate.green.recoveries + 1 end
        Session.setPhase(cause == "DEATH" and "RESPAWN_WAIT" or "TRANSPORT_RECOVERY", text, cause)
        Session.log("WARN", cause, "Giữ " .. string.format("%.1f", Gate.green.elapsed) .. "/360s và checkpoint " .. Gate.green.stage)
    end
    function Session.recoverDeath(reason)
        if not Session.running or Session.destroyed then return false, "GREEN_NOT_RUNNING" end
        if Session.recovering and Session.lastRecovery ~= "DEATH" then
            Session.generation = Session.generation + 1
            Session.acquiring, Session.inventoryValid = true, false
            Session.requireNewBoat()
            Session.releaseResources()
            Session.lastRecovery, Session.cause, Session.transportRetries = "DEATH", "DEATH", 0
            Gate.green.deaths = Gate.green.deaths + 1
            Session.setPhase("RESPAWN_WAIT", reason or "Chết trong transport recovery; giữ timer/checkpoint", "DEATH")
        else
            Session.requestRecovery("DEATH", reason or "Xác nhận chết; giữ giờ và chờ hồi sinh")
        end
        return true
    end

    function Broker.reap()
        local job = Gate.job
        if job and not job.done then return false end
        if job and job.done then Gate.job = nil end
        return true
    end
    function Broker.pending()
        return (Gate.job ~= nil and not Gate.job.done) or sharedLease().token ~= nil or remoteInFlight or busoBusy
    end
    function Broker.call(run, kind, timeout, callback)
        if not Session.active(run) then return false, "E_CANCELLED", "Owner/gate đã đổi" end
        while Session.active(run) do
            local lease = sharedLease()
            if Gate.permission then return false, "E_PERMISSION", Gate.permission end
            if Broker.reap() and lease.token == nil and not remoteInFlight and not busoBusy then break end
            Session.setPhase("DOJO_PENDING", "Đợi actual call/shared lease; không gửi chồng hoặc xóa token", "DOJO_PENDING")
            if not Session.sleep(run, 0.2) then return false, "E_CANCELLED", "Đổi owner khi chờ shared lease" end
        end
        if not Session.active(run) then return false, "E_CANCELLED", "Owner/gate đã đổi" end
        Gate.jobSerial = (Gate.jobSerial or 0) + 1
        local job = { id = Gate.jobSerial, kind = kind, at = os.clock(), owner = Session.id, run = run,
            stage = "queued", dispatched = false, done = false }
        Gate.job, Gate.receipts[kind] = job, job
        task.spawn(function()
            local lease, token, reservedRemote = nil, nil, false
            local ok, result = pcall(function()
                if not Session.active(run) then abort("E_CANCELLED", "Hủy trước dispatch") end
                lease = sharedLease()
                while lease.token ~= nil or remoteInFlight or busoBusy do
                    job.stage = "wait_shared_lease"
                    if not Session.sleep(run, 0.1) then abort("E_CANCELLED", "Hủy khi đợi actual lease") end
                    if Gate.permission then abort("E_PERMISSION", Gate.permission) end
                end
                if not Session.active(run) then abort("E_CANCELLED", "Hủy trước reserve") end
                token = { registry = "greenP3T1", session = Session.id, jobId = job.id }
                lease.token, job.leaseToken = token, token
                remoteInFlight, reservedRemote = true, true
                job.startedAt = os.clock()
                return callback(job)
            end)
            if reservedRemote then remoteInFlight = false end
            local denial = Session.replyPermission(result)
            if not ok and not denial then
                local text = type(result) == "table" and result.text or result
                if Session.isPermission(text) then denial = tostring(text) end
            end
            if denial and job.dispatched then
                Gate.permission = Gate.permission or Session.clean(denial)
                HostDrain.blockedReason = HostDrain.blockedReason or ("E_GREEN_PERMISSION: " .. Gate.permission)
                if lease then
                    lease.permissionError = lease.permissionError or Session.clean(denial)
                    lease.permissionUserId, lease.permissionJobId, lease.permissionGame = Player.UserId, game.JobId, game
                end
            end
            job.ok, job.result, job.finishedAt, job.returnedTick = ok, result, os.clock(), tick()
            if kind == "dojo:ClaimQuest" and Gate.claimGuard and Gate.claimGuard.jobId == job.id then
                Gate.claimGuard.settled, Gate.claimGuard.returnOK, Gate.claimGuard.returnedTick = true, ok, job.returnedTick
            end
            if lease and token and lease.token == token then lease.token = nil end
            job.done = true
        end)
        local warned = false
        while Session.active(run) and not job.done do
            if not warned and os.clock() - job.at >= timeout then
                warned = true
                Session.setPhase("DOJO_PENDING", kind .. " quá hạn; actual call còn giữ token/job, không retry", "DOJO_PENDING")
            end
            task.wait(CONFIG.TickSeconds)
        end
        if Gate.permission then return false, "E_PERMISSION", Gate.permission, job end
        if not Session.active(run) then return false, "E_CANCELLED", "Lượt cũ đã hủy; actual job vẫn được giữ", job end
        if Gate.job == job then Gate.job = nil end
        if not job.ok then
            local problem = job.result
            if type(problem) == "table" and problem.mainGreenControl then return false, problem.code, problem.text, job end
            return false, "E_JOB_ERROR", Session.clean(problem, 240) .. " @ " .. job.stage, job
        end
        return true, job.result, nil, job
    end
    function Broker.gap(run, since, seconds)
        return Session.sleep(run, math.max(0, seconds - (os.clock() - (since or -math.huge))))
    end

    -- Đọc inventory qua SharedInventoryService sẵn có; đảm bảo mẫu mới sau Claim/interaction.
    function Inventory.once(run, minSampledAt)
        Session.inventoryValid = false
        if not Session.active(run) then return false, "E_CANCELLED", "Đổi lượt trước inventory" end
        local snap = SharedInventoryService:GetSnapshot()
        if not snap or not snap.valid then
            if snap and snap.blocked then
                Gate.permission = Gate.permission or Session.clean(snap.reason or "Inventory bị từ chối quyền")
                return false, "E_PERMISSION", Gate.permission
            end
            Session.inventoryError = snap and snap.reason or "Chờ snapshot inventory mới"
            return false, "E_INVENTORY_NOT_READY", Session.inventoryError
        end
        if type(snap.byName) ~= "table" or type(snap.sampledAt) ~= "number" then
            Session.inventoryError = "Snapshot inventory thiếu byName/sampledAt"
            return false, "E_INVENTORY_SCHEMA", Session.inventoryError
        end
        if minSampledAt and snap.sampledAt < minSampledAt then
            Session.inventoryError = "Chờ snapshot inventory mới sau khi RPC trả về"
            return false, "E_INVENTORY_STALE", Session.inventoryError
        end
        Session.inventory, Session.inventoryValid, Session.inventoryError = snap, true, nil
        Gate.greenOwned = hasGreen(snap)
        return true, snap
    end
    function Inventory.ready(run, minSampledAt)
        local deadline, lastCode, lastText = os.clock() + CONFIG.InventoryInitSeconds, "E_INVENTORY_NOT_READY", "Chưa đọc inventory mới"
        while Session.active(run) do
            local ok, value, text = Inventory.once(run, minSampledAt)
            if ok then return true, value end
            lastCode, lastText = value, text
            if value == "E_PERMISSION" or value == "E_INVENTORY_SCHEMA" or os.clock() >= deadline then break end
            Session.setPhase("INVENTORY_WAIT", "Chờ snapshot inventory mới cho Green P3T1", "INVENTORY_WAIT")
            if not Session.sleep(run, 0.25) then break end
        end
        return false, lastCode, lastText
    end
    local function freshInventory(run, minSampledAt)
        local ok, value, text = Inventory.ready(run, minSampledAt)
        return checked(run, ok, value, text)
    end

    -- Di chuyển nhân vật dùng thẳng module Movement sẵn có của BanChinhCanSua (KaitunV4 + SubmergedExit).
    do
        local trip
        function CharMove.cancel()
            local owner, moving = MainMovement.currentOwner()
            if not trip and not (moving and owner == OWNER) then return end
            if trip then trip.cancelled = true end
            local ok, err = pcall(MainMovement.cancel, OWNER)
            local afterOwner, stillMoving = MainMovement.currentOwner()
            if not ok or (stillMoving and afterOwner == OWNER) then
                Gate.movementCleanupError = Session.clean(not ok and err or "Shared Movement chưa nhả sau cancel")
                Session.log("ERROR", "SHARED_MOVE_CLEANUP", Gate.movementCleanupError)
            end
        end
        function CharMove.isMoving()
            local owner, moving = MainMovement.currentOwner()
            return trip ~= nil or (moving and owner == OWNER)
        end
        function CharMove.waitFor(target, timeout, tolerance, stopWhen, run)
            if typeof(target) ~= "CFrame" then return false, "invalid-target" end
            if not Session.active(run) or (stopWhen and stopWhen()) then return false, "cancelled" end
            if Host.otherMotion and Host.otherMotion() then return false, "movement-locked", "Worker khác đang giữ Movement" end
            if trip then return false, "movement-locked", "Green đã có shared tween đang chờ" end
            local owned = { run = run, cancelled = false }
            trip, Session.movement = owned, owned
            local function permit()
                return not owned.cancelled and Session.active(run) and not (stopWhen and stopWhen())
            end
            local function shouldStop()
                return not permit()
            end
            local ok, arrived, moveReason = pcall(MainMovement.waitFor, target, timeout, tolerance, shouldStop, permit, OWNER)
            local afterOwner, stillMoving = MainMovement.currentOwner()
            if not ok or owned.cancelled or (stillMoving and afterOwner == OWNER) then
                local cleaned, cleanError = pcall(MainMovement.cancel, OWNER)
                local checkOwner, checkMoving = MainMovement.currentOwner()
                if not cleaned or (checkMoving and checkOwner == OWNER) then
                    Gate.movementCleanupError = Session.clean(not cleaned and cleanError or "Shared Movement chưa nhả sau wait")
                end
            end
            if trip == owned then trip = nil end
            if Session.movement == owned then Session.movement = nil end
            if Gate.movementCleanupError then return false, "cleanup-error", Gate.movementCleanupError end
            if not ok then
                if Session.isPermission(arrived) then Gate.permission = Gate.permission or Session.clean(arrived) end
                return false, "tween-error", Session.clean(arrived)
            end
            if owned.cancelled or not Session.active(run) then return false, "cancelled" end
            return arrived == true, arrived == true and "arrived" or "failed", moveReason and Session.clean(moveReason) or nil
        end
    end
    function CharMove.leaveSeat(run)
        Boat.release()
        local deadline = os.clock() + 3
        repeat
            if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng" end
            local _, hum = Session.getCharacter()
            if not hum then return false, "E_CHARACTER", "Không có nhân vật sống" end
            if hum.SeatPart == nil and not hum.Sit then return true end
            hum.Sit, hum.Jump = false, true
            if not Session.sleep(run, 0.2) then return false, "E_CANCELLED", "Đã dừng" end
        until os.clock() >= deadline
        return false, "E_SEAT", "Không rời được ghế bằng trạng thái Humanoid bình thường"
    end
    function CharMove.moveBlocking(run, target, tolerance)
        if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng" end
        local char, hum, root = Session.getCharacter()
        if not char or char ~= Session.character then return false, "E_CHARACTER_CHANGED", "Nhân vật thay đổi" end
        if hum.SeatPart or hum.Sit then
            local left, code, text = CharMove.leaveSeat(run)
            if not left then return false, code, text end
            char, hum, root = Session.getCharacter()
            if not char or char ~= Session.character then return false, "E_CHARACTER_CHANGED", "Nhân vật thay đổi" end
        end
        if not inSubmergedRegion(root.Position) and (root.Position - target.Position).Magnitude <= (tolerance or 6) then
            return true
        end
        local duration = (root.Position - target.Position).Magnitude / CONFIG.CharacterSpeed
        if duration > CONFIG.CharacterMaxSeconds then return false, "E_MOVE_TIMEOUT", "Điểm đến vượt ngân sách tween hữu hạn" end
        local ok, outcome, detail = CharMove.waitFor(target, nil, tolerance,
            function() return not Session.active(run) end, run)
        if ok then return true end
        if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng" end
        local codes = { ["movement-locked"] = "E_MOVE_LOCKED", ["cleanup-error"] = "E_MOVE_CLEANUP",
            ["character-lost"] = "E_CHARACTER_CHANGED", ["unexpected-seat"] = "E_SEAT",
            ["release-fail"] = "E_MOVE_CORRECTION", ["tween-error"] = "E_MOVE_START",
            ["callback-error"] = "E_MOVE_START", ["cancelled"] = "E_CANCELLED" }
        return false, codes[outcome] or "E_MOVE_TIMEOUT", "Shared Movement: " .. tostring(outcome) .. (detail and (" | " .. detail) or "")
    end

    function Boat.ownerMatches(boat)
        local owner = boat and boat:FindFirstChild("Owner")
        if not owner or not owner:IsA("ValueBase") then return false end
        local value = owner.Value
        return value == Player or (type(value) == "string" and value == Player.Name)
    end
    function Boat.health(boat)
        local source = boat and boat:FindFirstChild("Humanoid")
        if source and source:IsA("Humanoid") then
            local value = source.Health
            if value == value and value < math.huge then return value end
        end
        if not source or not (source:IsA("NumberValue") or source:IsA("IntValue")) then source = boat and boat:FindFirstChild("Health") end
        if source and (source:IsA("NumberValue") or source:IsA("IntValue")) then
            local value = source.Value
            if value == value and math.abs(value) < math.huge then return value end
        end
        return nil
    end
    function Boat.seat(boat)
        if not boat then return nil end
        local seat = boat:FindFirstChild("VehicleSeat")
        if seat and seat:IsA("VehicleSeat") then return seat end
        return boat:FindFirstChildWhichIsA("VehicleSeat", true)
    end
    function Boat.ownBoat(excluded)
        local folder = workspace:FindFirstChild("Boats")
        if not folder then return nil, "workspace.Boats chưa có" end
        local _, hum, root = Session.getCharacter()
        local best, bestDistance, issue = nil, math.huge, "Chưa thấy thuyền local sở hữu"
        for _, model in ipairs(folder:GetChildren()) do
            if model:IsA("Model") and Boat.ownerMatches(model) and not (excluded and excluded[model]) then
                local hp, seat = Boat.health(model), Boat.seat(model)
                if hp and hp > 0 and seat and (seat.Occupant == nil or seat.Occupant == hum) then
                    if hum and hum.SeatPart == seat then return model end
                    local distance = root and (root.Position - seat.Position).Magnitude or math.huge
                    if distance < bestDistance then best, bestDistance = model, distance end
                else issue = "Thuyền owned có HP unknown/dead, thiếu VehicleSeat hoặc ghế đang có người khác" end
            end
        end
        return best, issue
    end
    function Boat.validLease()
        local lease = Session.lease
        if not lease then return false, "Chưa có lease ghế" end
        if not lease.boat.Parent or not lease.seat.Parent or not lease.seat:IsDescendantOf(lease.boat) then return false, "Thuyền/ghế đã mất" end
        if not Boat.ownerMatches(lease.boat) then return false, "Owner không còn là local" end
        local hp = Boat.health(lease.boat)
        if not hp or hp <= 0 then return false, "HP thuyền unknown hoặc <= 0" end
        local char, hum = Session.getCharacter()
        if char ~= Session.character or hum ~= lease.hum then return false, "Nhân vật/occupant đã đổi" end
        if not hum.Sit or hum.SeatPart ~= lease.seat or lease.seat.Occupant ~= hum then return false, "Không còn đúng ghế local" end
        return true
    end
    function Boat.neutral()
        if Boat.cancelWhole then Boat.cancelWhole("paused") end
        local lease = Session.lease
        Session.driverText = "đã nhả tween thuyền"
        if not lease then return end
        if lease.seat.Parent and lease.boat.Parent and Boat.ownerMatches(lease.boat)
            and (lease.seat.Occupant == lease.hum or lease.seat.Occupant == nil) then
            local ok, err = pcall(function() lease.seat.Throttle = 0; lease.seat.Steer = 0 end)
            if not ok then
                Session.log("WARN", "CONTROL_RELEASE_ERROR", err)
                if Session.isPermission(err) then Gate.permission = Gate.permission or Session.clean(err) end
            end
        end
    end
    function Boat.release()
        if Boat.cancelWhole then Boat.cancelWhole("cancelled") end
        Boat.neutral()
        Session.lease, Session.driverDistance = nil, nil
    end
    function Boat.resetNavigation()
        if Boat.cancelWhole then Boat.cancelWhole("retargeted") end
        if Session.lease then Session.lease.nav = nil end
    end
    function Boat.board(run, boat)
        if not boat or not boat.Parent or not Boat.ownerMatches(boat) then return false, "E_BOAT", "Boat/owner không hợp lệ" end
        local seat, hp = Boat.seat(boat), Boat.health(boat)
        if not seat or not hp or hp <= 0 then return false, "E_BOAT", "Chưa xác minh được HP/VehicleSeat" end
        local _, hum = Session.getCharacter()
        if seat.Occupant and seat.Occupant ~= hum then return false, "E_SEAT", "Ghế đang có người khác" end
        if not (hum and hum.Sit and hum.SeatPart == seat and seat.Occupant == hum) then
            local moved, code, text = CharMove.moveBlocking(run, seat.CFrame * CFrame.new(0, 2, 0), 5)
            if not moved then return false, code, text end
            local deadline, nextSitAt = os.clock() + CONFIG.BoardSeconds, 0
            repeat
                if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng" end
                local char, currentHum, root = Session.getCharacter()
                hum = currentHum
                if char ~= Session.character or not hum or not root then return false, "E_CHARACTER_CHANGED", "Nhân vật đổi khi lên thuyền" end
                if not boat.Parent or not seat.Parent or not Boat.ownerMatches(boat) then return false, "E_BOAT", "Thuyền/owner đổi khi boarding" end
                if seat.Occupant and seat.Occupant ~= hum then return false, "E_SEAT", "Ghế đã có occupant khác" end
                if hum.Sit and hum.SeatPart == seat and seat.Occupant == hum then break end
                if (root.Position - seat.Position).Magnitude > 10 then return false, "E_SEAT", "Đã lệch quá xa ghế; không teleport bù" end
                if os.clock() >= nextSitAt then
                    local ok, err = pcall(function() seat:Sit(hum) end)
                    if not ok then return false, "E_SEAT", tostring(err) end
                    nextSitAt = os.clock() + 0.7
                end
                if not Session.sleep(run, 0.2) then return false, "E_CANCELLED", "Đã dừng" end
            until os.clock() >= deadline
        end
        if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng" end
        Session.lease = { boat = boat, seat = seat, hum = hum, nav = nil }
        local valid, reason = Boat.validLease()
        if not valid then Boat.release(); return false, "E_SEAT", reason end
        Session.completed.board = true
        return true
    end
    do
        local active = nil
        local function vector(v)
            return v and string.format("%.1f,%.1f,%.1f", v.X, v.Y, v.Z) or "?"
        end
        local function lockReason(instance)
            if not instance then return "instance missing" end
            if instance:FindFirstChild("AntiMover") then return "AntiMover" end
            local ok, tag = pcall(function() return Services.CollectionService:HasTag(instance, "Teleporting") end)
            if not ok then
                if Session.isPermission(tag) then Gate.permission = Gate.permission or Session.clean(tag) end
                return "Không đọc được Teleporting tag: " .. Session.clean(tag)
            end
            return tag and "Teleporting" or nil
        end
        local function ownedAssembly(data, root)
            return root and (root:IsDescendantOf(data.boat) or root:IsDescendantOf(data.character))
        end
        local function validate(data)
            local char, hum, root = Session.getCharacter()
            if char ~= data.character or hum ~= data.hum or root ~= data.root then return false, "Nhân vật/root chết hoặc đổi" end
            if not data.boat.Parent or not data.seat.Parent or not data.seat:IsDescendantOf(data.boat) then return false, "Model/ghế bị mất" end
            if not Boat.ownerMatches(data.boat) then return false, "Owner không còn là local" end
            local hp = Boat.health(data.boat)
            if not hp or hp <= 0 then return false, "HP thuyền unknown/dead" end
            if not hum.Sit or hum.SeatPart ~= data.seat or data.seat.Occupant ~= hum then return false, "Mất đúng ghế local" end
            local reason = lockReason(char) or lockReason(data.boat)
            if reason then return false, "Game movement lock: " .. reason end
            for _, seat in ipairs(data.boat:GetDescendants()) do
                if (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and seat.Occupant and seat.Occupant ~= hum then
                    return false, "Có occupant khác trên thuyền; không kéo người khác"
                end
            end
            return true
        end
        local function restorePart(data, part)
            local original = data.collisions[part]
            if original == nil then return true end
            local ok, err = pcall(function() part.CanCollide = original end)
            if ok then
                data.collisions[part] = nil
                if data.scope[part] == "boat" then data.boatCount = data.boatCount - 1 else data.charCount = data.charCount - 1 end
                data.scope[part], data.parts[part], data.seats[part] = nil, nil, nil
            else
                data.cleanupError = data.cleanupError or Session.clean(err)
                if Session.isPermission(err) then Gate.permission = Gate.permission or Session.clean(err) end
            end
            return ok
        end
        local function restoreAll(data)
            local ok = true
            for part in pairs(data.collisions) do if not restorePart(data, part) then ok = false end end
            data.noclip = not ok
            return ok
        end
        local function track(data, part, scope)
            if not part:IsA("BasePart") or data.phase == "release" or data.finished then return end
            if data.collisions[part] == nil then
                if data.boatCount + data.charCount >= CONFIG.MaxTrackedParts then error("Part limit exceeded", 0) end
                data.collisions[part], data.scope[part] = part.CanCollide, scope
                if scope == "boat" then data.boatCount = data.boatCount + 1; data.parts[part] = true else data.charCount = data.charCount + 1 end
                if scope == "boat" and (part:IsA("Seat") or part:IsA("VehicleSeat")) then data.seats[part] = true end
                data.peakBoat, data.peakChar = math.max(data.peakBoat, data.boatCount), math.max(data.peakChar, data.charCount)
            end
            if part.CanCollide then part.CanCollide = false end
        end
        local function assemblies(data)
            local roots = {}
            for part in pairs(data.parts) do
                if part.Parent then
                    local root = part.AssemblyRootPart
                    if root then
                        if not ownedAssembly(data, root) then return nil, "AssemblyRootPart nằm ngoài thuyền/nhân vật local" end
                        roots[root] = true
                    end
                end
            end
            return roots
        end
        local function zero(data)
            if not CONFIG.ZeroOwnedAssemblyVelocity then return true end
            local roots, reason = assemblies(data)
            if not roots then return false, reason end
            for root in pairs(roots) do
                if root.Parent and not root.Anchored then
                    root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
                end
            end
            return true
        end
        local function snapshot(data, label, force)
            local now = os.clock()
            if not force and now < data.nextSample then return end
            data.nextSample = now + CONFIG.SampleSeconds
            local pivot = data.boat:GetPivot()
            local _, _, root = Session.getCharacter()
            local delta = pivot.Position - data.startPivot.Position
            local shift = Vector3.new(delta.X, 0, delta.Z).Magnitude
            local charShift = root and (root.Position - data.startRoot).Magnitude or nil
            local seatShift = (data.seat.Position - data.startSeat).Magnitude
            local primary = data.boat.PrimaryPart
            local pose = {
                at = now, label = label, pivot = pivot.Position, seat = data.seat.Position,
                root = root and root.Position or nil, primary = primary and primary.Position or nil,
                shift = shift, seatShift = seatShift, charShift = charShift, boat = data.boat.Name,
                hp = Boat.health(data.boat), boatCount = data.boatCount, charCount = data.charCount,
            }
            data.lastSnapshot = pose
            data.maxShift = math.max(data.maxShift, shift)
            data.samples[#data.samples + 1] = string.format("+%.1f %s pivotΔ=%.1f seatΔ=%.1f charΔ=%s pivot=(%s) seat=(%s) root=(%s)",
                now - data.at, label, shift, seatShift, charShift and string.format("%.1f", charShift) or "?",
                vector(pose.pivot), vector(pose.seat), vector(pose.root))
            if #data.samples > CONFIG.MaxSamples then table.remove(data.samples, 1) end
        end
        local function cleanup(data, outcome)
            if not data or data.finished then return end
            data.finished = outcome or "cancelled"
            if active == data then active = nil end
            if Session.ship == data then Session.ship = nil end
            local clean = true
            local function attempt(label, callback)
                local ok, err = pcall(callback)
                if not ok then
                    clean = false; data.cleanupError = data.cleanupError or (label .. ": " .. Session.clean(err))
                    if Session.isPermission(err) then Gate.permission = Gate.permission or Session.clean(err) end
                end
            end
            local captured, captureError = pcall(snapshot, data, "before-cleanup:" .. data.finished, true)
            if not captured then
                Session.log("WARN", "SNAPSHOT_READ", captureError)
                if Session.isPermission(captureError) then Gate.permission = Gate.permission or Session.clean(captureError) end
            end
            for _, connection in ipairs(data.connections) do attempt("disconnect", function() connection:Disconnect() end) end
            if data.tween then
                attempt("cancel tween", function() data.tween:Cancel() end)
                attempt("destroy tween", function() data.tween:Destroy() end)
            end
            if data.proxy then attempt("destroy pivot proxy", function() data.proxy:Destroy() end) end
            if not restoreAll(data) then clean = false end
            if not Gate.permission and data.boat.Parent and data.seat.Parent and Boat.ownerMatches(data.boat) and data.seat.Occupant == data.hum then
                attempt("neutral owned seat", function() data.seat.Throttle = 0; data.seat.Steer = 0 end)
            end
            Session.lastShip = { outcome = data.finished, cleanupOk = clean, error = data.error or data.cleanupError,
                boat = data.boatName, peakBoat = data.peakBoat, peakChar = data.peakChar, maxShift = data.maxShift,
                snapshot = data.lastSnapshot, samples = data.samples, targetDistance = data.targetDistance,
                collisionRemaining = data.boatCount + data.charCount }
            if not clean then
                Gate.movementCleanupError = data.cleanupError or "Whole ship cleanup không hoàn tất"
                Gate.shipCleanupState = data
            end
            Session.log(clean and "INFO" or "ERROR", "SHIP_END", data.finished .. "; restored=" .. tostring(clean)
                .. "; trackedBoat=" .. data.peakBoat .. "; trackedChar=" .. data.peakChar)
        end
        function Boat.cancelWhole(reason) cleanup(active, reason or "cancelled") end
        local function beginWhole(run, boat, routeTarget)
            if not Session.active(run) or CharMove.isMoving() or (Host.otherMotion and Host.otherMotion()) then
                return nil, "E_MOVE_START", "Character controller chưa nhả"
            end
            local char, hum, root = Session.getCharacter()
            local seat = Boat.seat(boat)
            if not char or char ~= Session.character or not seat then return nil, "E_BOAT", "Thiếu character/seat" end
            local start = boat:GetPivot()
            local flat = routeTarget - Vector3.new(seat.Position.X, 0, seat.Position.Z)
            flat = Vector3.new(flat.X, 0, flat.Z)
            if flat.Magnitude < 1 then flat = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z) end
            if flat.Magnitude < 0.01 then return nil, "E_BOAT_ROUTE", "Không xác định hướng thuyền" end
            local direction = flat.Unit
            local rotation = start - start.Position
            local seatLocal = start:ToObjectSpace(seat.CFrame)
            if CONFIG.FaceTravelDirection then
                local seatRotation = seatLocal - seatLocal.Position
                rotation = CFrame.lookAt(Vector3.zero, direction) * seatRotation:Inverse()
            end
            local rotatedOffset = rotation:VectorToWorldSpace(seatLocal.Position)
            local target = CFrame.new(routeTarget.X - rotatedOffset.X, start.Position.Y,
                routeTarget.Z - rotatedOffset.Z) * rotation
            local targetDistance = (target.Position - start.Position).Magnitude
            local duration = targetDistance / CONFIG.ShipSpeed
            if duration <= 0 or duration > CONFIG.ShipMaxSeconds then return nil, "E_BOAT_ROUTE", "Ngân sách chặng thuyền không hợp lệ" end
            local data = {
                run = run, at = os.clock(), phase = "travel", boat = boat, boatName = Session.clean(boat.Name, 70),
                seat = seat, hum = hum, character = char, root = root, startPivot = start, target = target,
                startRoot = root.Position, startSeat = seat.Position, lastApplied = start, targetDistance = targetDistance,
                routeTarget = routeTarget, connections = {}, collisions = {}, scope = {}, parts = {}, seats = {}, samples = {},
                nextSample = 0, maxShift = 0, boatCount = 0, charCount = 0, peakBoat = 0, peakChar = 0, noclip = true,
            }
            for _, node in ipairs(boat:GetDescendants()) do if node:IsA("Seat") or node:IsA("VehicleSeat") then data.seats[node] = true end end
            local valid, reason = validate(data)
            if not valid then return nil, "E_BOAT", reason end
            active, Session.ship = data, data
            local function abortShip(outcome, text)
                data.error = Session.clean(text)
                if Session.isPermission(text) then Gate.permission = Gate.permission or data.error end
                cleanup(data, outcome)
            end
            local function step()
                if active ~= data or data.finished then return end
                if not Session.active(run) or (Host.otherMotion and Host.otherMotion()) then cleanup(data, "cancelled"); return end
                local allowed, why = validate(data)
                if not allowed then abortShip("lease-lost", why); return end
                local now = os.clock()
                local observed = boat:GetPivot()
                if data.phase == "release" then
                    if (observed.Position - target.Position).Magnitude > CONFIG.ReleaseTolerance then abortShip("release-fail", "Model không giữ được vị trí sau khi nhả"); return end
                    snapshot(data, "release", false)
                    if now - data.releaseAt >= CONFIG.ReleaseSeconds then cleanup(data, "arrived-local") end
                    return
                end
                if (observed.Position - data.lastApplied.Position).Magnitude > CONFIG.CorrectionDistance then
                    abortShip("correction", "Model lệch lớn khỏi pivot vừa áp dụng; không pin/kéo bù"); return
                end
                if (root.Position - seat.Position).Magnitude > 15 then abortShip("seat-weld-gap", "Nhân vật không theo ghế, không tween HRP thay cho thuyền"); return end
                for part in pairs(data.collisions) do
                    if part:IsDescendantOf(boat) or part:IsDescendantOf(char) then
                        if part.CanCollide then part.CanCollide = false end
                    elseif not restorePart(data, part) then abortShip("cleanup-error", "Không trả được collision part rời model"); return end
                end
                local safeRoots, externalReason = assemblies(data)
                if not safeRoots then abortShip("external-assembly", externalReason); return end
                local nextPivot = data.proxy.Value
                boat:PivotTo(nextPivot)
                data.lastApplied = nextPivot
                local zeroed, zeroReason = zero(data)
                if not zeroed then abortShip("external-assembly", zeroReason); return end
                snapshot(data, "travel", false)
                if (nextPivot.Position - target.Position).Magnitude <= 1 then
                    if data.tween then data.tween:Cancel() end
                    data.phase, data.releaseAt = "release", now
                    if not restoreAll(data) then abortShip("cleanup-error", "Không trả đủ collision trước release"); return end
                elseif now - data.at > duration + 8 then abortShip("timeout", "Pivot tween không hoàn tất") end
            end
            local ok, err = pcall(function()
                seat.Throttle, seat.Steer = 0, 0
                for _, part in ipairs(boat:GetDescendants()) do track(data, part, "boat") end
                for _, part in ipairs(char:GetDescendants()) do track(data, part, "character") end
                local roots, external = assemblies(data)
                if not roots then error(external, 0) end
                local function watchModel(model, scope)
                    data.connections[#data.connections + 1] = model.DescendantAdded:Connect(function(part)
                        if active ~= data or data.finished or data.phase == "release" or not Session.active(run) then return end
                        local blocked = lockReason(char) or lockReason(boat)
                        if blocked then abortShip("movement-locked", blocked); return end
                        local added, addError = pcall(track, data, part, scope)
                        if not added then abortShip("part-error", addError) end
                    end)
                    data.connections[#data.connections + 1] = model.DescendantRemoving:Connect(function(part)
                        if data.collisions[part] ~= nil and not restorePart(data, part) then abortShip("cleanup-error", "Restore removed part failed") end
                    end)
                end
                watchModel(boat, "boat"); watchModel(char, "character")
                local proxy = Instance.new("CFrameValue")
                data.proxy, proxy.Value = proxy, start
                data.tween = Services.TweenService:Create(proxy, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Value = target })
                snapshot(data, "begin", true)
                data.connections[#data.connections + 1] = Services.RunService.PreSimulation:Connect(function()
                    local stepped, stepError = pcall(step)
                    if not stepped then abortShip("step-error", stepError) end
                end)
                data.tween:Play()
            end)
            if not ok then abortShip("start-error", err) end
            return data
        end
        function Boat.drive(run, target, tolerance)
            if not Session.active(run) then return false, "E_CANCELLED", "Đã dừng" end
            local valid, reason = Boat.validLease()
            if not valid then return false, "E_BOAT", reason end
            local lease = Session.lease
            local flatTarget = Vector3.new(target.X, 0, target.Z)
            local position = Vector3.new(lease.seat.Position.X, 0, lease.seat.Position.Z)
            Session.driverDistance = (flatTarget - position).Magnitude
            local nav = lease.nav
            if nav and (nav.routeTarget - flatTarget).Magnitude > 1 then
                Boat.resetNavigation(); nav = nil
            end
            if nav and nav.finished == "paused" then lease.nav, nav = nil, nil end
            if not nav then
                if Session.driverDistance <= tolerance then Boat.neutral(); return true end
                local code, text
                nav, code, text = beginWhole(run, lease.boat, flatTarget)
                if not nav then return false, code, text end
                lease.nav = nav
            end
            if Gate.permission then return false, "E_PERMISSION", Gate.permission end
            if Gate.movementCleanupError then return false, "E_MOVE_CLEANUP", Gate.movementCleanupError end
            if nav.finished then
                Session.driverText = "model " .. nav.finished .. " · noclip OFF"
                if nav.finished == "arrived-local" then return true end
                return false, "E_SHIP_MOVE", nav.error or nav.finished
            end
            Session.driverText = "model " .. nav.phase .. (nav.noclip and " · noclip ON" or " · noclip OFF")
            return nil
        end
    end

    function Quest.remote()
        local modules = Services.ReplicatedStorage:FindFirstChild("Modules")
        local net = modules and modules:FindFirstChild("Net")
        local remote = net and net:FindFirstChild("RF/InteractDragonQuest")
        return remote and remote:IsA("RemoteFunction") and remote or nil
    end
    function Quest.parse(response, at)
        local q = type(response) == "table" and response.Quest
        if type(q) ~= "table" or q.BeltName ~= "Green" then
            return nil, "E_WRONG_BELT", "Dojo chưa trả đúng Quest.BeltName Green; không chạy belt khác"
        end
        local progress, goal = tonumber(q.Progress), tonumber(q.Goal)
        if not progress or not goal or progress ~= progress or goal ~= goal or progress < 0 or goal <= 0
            or progress >= math.huge or goal >= math.huge then return nil, "E_QUEST_SCHEMA", "Green Progress/Goal chưa hợp lệ" end
        return { belt = "Green", progress = progress, goal = goal, ready = progress >= goal, at = at }
    end
    function Quest.request(run, reconciling)
        if Gate.claimGuard and not reconciling then abort("E_CLAIM_UNPROVEN", "Claim cũ chưa khép; chỉ reconcile") end
        checked(run, Broker.gap(run, math.max(Gate.lastQuestAt, Gate.lastInteractAt), CONFIG.InteractionGapSeconds), "E_CANCELLED")
        if hasGreen(freshInventory(run)) then return { belt = "Green", owned = true, ready = false } end
        local remote = Quest.remote()
        if not remote then abort("E_REMOTE_MISSING", "Thiếu RF/InteractDragonQuest") end
        local ok, response, text, job = Broker.call(run, "dojo:RequestQuest", CONFIG.RemoteTimeoutSeconds, function(actual)
            local char, _, root = Session.getCharacter()
            if char ~= Session.character or not root or (root.Position - CONFIG.Trainer.Position).Magnitude > CONFIG.TrainerTolerance then
                abort("E_MOVE_CORRECTION", "Actor/vị trí Trainer đổi trước actual RequestQuest")
            end
            actual.dispatched, actual.stage = true, "InvokeServer:RequestQuest"
            Gate.lastQuestAt, Gate.lastInteractAt = os.clock(), os.clock()
            return remote:InvokeServer({ NPC = "Dojo Trainer", Command = "RequestQuest" })
        end)
        response = checked(run, ok, response, text)
        local sample, code, reason = Quest.parse(response, job.startedAt)
        if not sample then abort(code, reason) end
        Session.questSeq = Session.questSeq + 1
        sample.run, sample.seq = run, Session.questSeq
        Session.quest = sample
        return sample
    end
    function Quest.freshSample(run, sample)
        if not Session.active(run) or type(sample) ~= "table" or sample ~= Session.quest or sample.belt ~= "Green"
            or sample.run ~= run or sample.seq ~= Session.questSeq then return false end
        local now, at, p, g = os.clock(), sample.at, sample.progress, sample.goal
        return type(at) == "number" and at == at and at <= now and now - at <= CONFIG.QuestFreshSeconds
            and type(p) == "number" and p == p and p >= 0 and p < math.huge
            and type(g) == "number" and g == g and g > 0 and g < math.huge
            and type(sample.ready) == "boolean" and sample.ready == (p >= g)
    end
    function Flow.dojo(run, reconciling)
        Session.pauseTimer()
        if Session.lease then checked(run, CharMove.leaveSeat(run)) end
        Session.setPhase("DOJO_CHECK", "Đến Trainer, lấy mới Green sample", "DOJO_CHECK")
        checked(run, CharMove.moveBlocking(run, CONFIG.Trainer, CONFIG.TrainerTolerance))
        return Quest.request(run, reconciling)
    end
    function Flow.verify(run)
        local untilAt = os.clock() + CONFIG.InventoryVerifySeconds
        local minSampledAt = Gate.claimGuard and Gate.claimGuard.returnedTick or nil
        repeat
            if hasGreen(freshInventory(run, minSampledAt)) then Gate.claimGuard = nil; return true end
            Session.setPhase("VERIFY_GREEN", "Inventory mới chưa có Green; giữ claim guard, không Claim dồn", "DOJO_PENDING")
            if not Session.sleep(run, 1) then return false end
        until os.clock() >= untilAt
        return false
    end
    function Quest.claim(run, sample)
        if hasGreen(freshInventory(run)) then return "owned" end
        if Gate.claimGuard then return "wait" end
        if not Quest.freshSample(run, sample) then
            Session.setPhase("DOJO_CHECK", "Mẫu quest cũ; đọc mới trước Claim", "DOJO_CHECK")
            return "wait"
        end
        if not sample.ready then return "incomplete" end
        checked(run, Broker.gap(run, Gate.lastInteractAt, CONFIG.InteractionGapSeconds), "E_CANCELLED")
        local remote = Quest.remote()
        if not remote then abort("E_REMOTE_MISSING", "Thiếu quest remote trước Claim") end
        local skipped = {}
        Session.setPhase("CLAIM_GREEN", "Claim Green một lần; chỉ inventory mới quyết định owned", "DOJO_PENDING")
        local ok, response, text = Broker.call(run, "dojo:ClaimQuest", CONFIG.RemoteTimeoutSeconds, function(job)
            if Gate.claimGuard or not Quest.freshSample(run, sample) or not sample.ready then
                job.stage = "claim:skipped_stale_or_guarded"
                return skipped
            end
            local char, _, root = Session.getCharacter()
            if char ~= Session.character or not root or (root.Position - CONFIG.Trainer.Position).Magnitude > CONFIG.TrainerTolerance then
                abort("E_MOVE_CORRECTION", "Actor/vị trí Trainer đổi trước actual ClaimQuest")
            end
            Gate.claimGuard = { at = os.clock(), sampleSeq = sample.seq, jobId = job.id, settled = false }
            job.dispatched, job.stage, Gate.lastInteractAt = true, "InvokeServer:ClaimQuest", os.clock()
            return remote:InvokeServer({ NPC = "Dojo Trainer", Command = "ClaimQuest" })
        end)
        if not Session.active(run) then return "wait" end
        if ok and response == skipped then
            Session.setPhase("DOJO_CHECK", "Chưa gửi Claim: sample đổi/cũ sau chờ lease; lấy mẫu mới", "DOJO_CHECK")
            return "wait"
        end
        if not ok then
            if Gate.permission then abort("E_PERMISSION", Gate.permission) end
            Session.log("WARN", "CLAIM_RETURN", text or response)
        end
        if Flow.verify(run) then return "owned" end
        return "wait"
    end
    function Flow.reconcileClaim(run)
        local guard = Gate.claimGuard
        if not guard then return end
        if Flow.verify(run) then return "owned" end
        if not Session.active(run) then return "wait" end
        if not guard.settled then abort("E_PENDING", "Actual Claim chưa settled") end
        local sample = Flow.dojo(run, true)
        if sample.owned then Gate.claimGuard = nil; return "owned" end
        if sample.progress < sample.goal then
            Gate.claimGuard = nil
            Session.beginNextGreenRound()
            Session.log("WARN", "GREEN_NEW_ROUND", "Claim settled + inventory thiếu Green + quest mới incomplete; cho hoạt động mới, không Claim mù")
            return "check"
        end
        abort("E_CLAIM_UNPROVEN", "Quest vẫn đủ Goal nhưng inventory mới chưa có Green; giữ guard, không gửi Claim thứ hai")
    end
    function Flow.buyBoat(run)
        local freshRequired = Gate.green.requireFreshBoat == true
        local excluded = {}
        if freshRequired then
            for boat in pairs(Gate.green.retiredBoats or {}) do excluded[boat] = true end
            local folder = workspace:FindFirstChild("Boats")
            if folder then
                for _, model in ipairs(folder:GetChildren()) do
                    if model:IsA("Model") and Boat.ownerMatches(model) then excluded[model] = true end
                end
            end
        else
            local existing = Boat.ownBoat()
            if existing then return existing end
        end
        Session.setPhase("BUY_BOAT", "Đến bến mua owned " .. CONFIG.BoatType, "BOAT_BUY")
        checked(run, CharMove.moveBlocking(run, CONFIG.BoatShop, 8))
        for attempt = 1, CONFIG.MaxBuyAttempts do
            local boat
            if attempt > 1 or not freshRequired then
                boat = Boat.ownBoat(excluded)
                if boat then return boat end
            end
            checked(run, Broker.gap(run, Gate.lastBuyAt, CONFIG.BuyGapSeconds), "E_CANCELLED")
            local remotes = Services.ReplicatedStorage:FindFirstChild("Remotes")
            local remote = remotes and remotes:FindFirstChild("CommF_")
            if not remote or not remote:IsA("RemoteFunction") then abort("E_REMOTE_MISSING", "Thiếu normal BuyBoat remote") end
            local ok, reply, text = Broker.call(run, "boat:BuyBoat", CONFIG.RemoteTimeoutSeconds, function(job)
                local char, _, root = Session.getCharacter()
                if char ~= Session.character or not root or (root.Position - CONFIG.BoatShop.Position).Magnitude > 8 then
                    abort("E_MOVE_CORRECTION", "Actor/bến đổi trước actual BuyBoat")
                end
                Gate.lastBuyAt, job.dispatched, job.stage = os.clock(), true, "InvokeServer:BuyBoat"
                return remote:InvokeServer("BuyBoat", CONFIG.BoatType)
            end)
            checked(run, ok, reply, text)
            Session.setPhase("WAIT_BOAT_SPAWN", "Đợi thuyền mới owned thật " .. attempt .. "/" .. CONFIG.MaxBuyAttempts, "BOAT_BUY")
            local deadline = os.clock() + CONFIG.BoatSpawnSeconds
            repeat
                boat = Boat.ownBoat(excluded)
                if boat then return boat end
            until not Session.sleep(run, 0.3) or os.clock() >= deadline
            if not Session.active(run) then abort("E_CANCELLED", "Owner đổi khi đợi boat") end
        end
        abort("E_BOAT_BUY", "Không thấy healthy owned boat mới sau hai lượt; không spam BuyBoat")
    end
    function Flow.resetForDojo(run)
        local g = Gate.green
        if g.elapsed < CONFIG.GreenSeconds then abort("E_GREEN_TIME", "Chưa đủ 360s; không reset/Claim") end
        if g.resetDoneRound == g.round then return end
        local actor, hum = Session.getCharacter()
        if actor ~= Session.character or not hum then
            Session.requestRecovery("DEATH", "Đủ 360s nhưng actor đã mất; chờ nhân vật mới trước Dojo")
            abort("E_CANCELLED", "Chờ actor mới sau đủ 360s")
        end
        if g.resetActor and actor ~= g.resetActor then
            g.resetDoneRound, g.resetActor, g.resetAt, g.stage = g.round, nil, nil, "DOJO_CHECK"
            Session.transportRetries = 0
            Session.log("INFO", "GREEN_RESET_DONE", "Nhân vật mới đã ổn định; chỉ bây giờ bay Trainer")
            return
        end
        if g.resetAttemptRound ~= g.round then
            g.resetAttemptRound, g.resetAttempts = g.round, 0
        end
        if not g.resetActor or os.clock() - (g.resetAt or 0) >= CONFIG.ResetDeathSeconds then
            if g.resetAttempts >= CONFIG.MaxResetAttempts then
                abort("E_RESET_TIMEOUT", "Reset không làm actor cũ chết; giữ 360s, không bay/Claim trước hồi sinh")
            end
            while Session.active(run) and Broker.pending() do
                Session.setPhase("DOJO_PENDING", "Chờ remote thật trả lời trước khi reset nhân vật", "DOJO_PENDING")
                task.wait(0.2)
            end
            if not Session.active(run) then abort("E_CANCELLED", "Gate đổi trước reset") end
            g.stage = "RESET_FOR_DOJO"
            Session.setPhase("GREEN_RESET", "Đủ 06:00; rời ghế và dừng thuyền trước khi reset", "RESET_FOR_DOJO")
            if Session.lease or hum.SeatPart or hum.Sit then
                local left, code, text = CharMove.leaveSeat(run)
                checked(run, left, code, text)
            end
            Session.releaseResources()
            if not Session.active(run) then abort("E_CANCELLED", "Gate đổi khi nhả thuyền") end
            local current, currentHum = Session.getCharacter()
            if current ~= actor or currentHum ~= hum then
                Session.requestRecovery("DEATH", "Actor mất khi rời ghế; giữ mốc reset")
                abort("E_CANCELLED", "Chờ hồi sinh sau khi rời ghế")
            end
            g.resetActor, g.resetAt, g.resetAttempts = actor, os.clock(), g.resetAttempts + 1
            local ok, reason = pcall(function() hum.Health = 0 end)
            if not ok then abort("E_RESET", "Không reset được nhân vật: " .. Session.clean(reason)) end
            Session.log("INFO", "GREEN_RESET_ISSUED", "Giữ 360s, chờ death/CharacterAdded thực trước khi bay Trainer")
        end
        Session.setPhase("RESPAWN_WAIT", "Đã reset; chờ nhân vật mới, giữ đủ 06:00", "RESET_FOR_DOJO")
        local deadline = (g.resetAt or os.clock()) + CONFIG.ResetDeathSeconds
        while Session.active(run) and Player.Character == actor and actor.Parent and hum.Health > 0
            and os.clock() < deadline do task.wait(CONFIG.TickSeconds) end
        if not Session.active(run) then abort("E_CANCELLED", "Đang chờ hồi sinh sau reset") end
        if Player.Character == actor and actor.Parent and hum.Health > 0 then
            return Flow.resetForDojo(run) -- Tối đa MaxResetAttempts; không bay khi actor cũ còn sống.
        end
        Session.requestRecovery("DEATH", "Reset sau đủ 360s; chờ actor mới rồi bay Trainer")
        abort("E_CANCELLED", "Chờ actor mới sau reset")
    end
    function Flow.returnDojo(run)
        Session.pauseTimer()
        Flow.resetForDojo(run)
        Session.setPhase("RETURN_DOJO", "Hồi sinh đã xác nhận; bay thẳng tới Trainer kiểm tra Green", "DOJO_CHECK")
        return Flow.dojo(run, false)
    end
    function Flow.green(run)
        local g, sample = Gate.green
        local resumingSea = g.stage == "WAIT_DANGER6" or g.stage == "COUNTING"
        if g.elapsed >= CONFIG.GreenSeconds or g.stage == "DOJO_CHECK" or g.stage == "RESET_FOR_DOJO" then
            sample = Flow.returnDojo(run)
        elseif not resumingSea then
            sample = Flow.dojo(run, false)
        end
        -- Mất thuyền/ghế/chết trước 360s: giữ checkpoint biển, không ghé Dojo giữa chừng.
        if sample and sample.owned then return "owned" end
        if sample and sample.ready then return Quest.claim(run, sample) end
        if g.elapsed >= CONFIG.GreenSeconds then
            Session.beginNextGreenRound()
            Session.log("WARN", "GREEN_REPEAT", "Fresh incomplete tại Trainer sau 360s: bắt đầu round mới, không giả hoàn thành")
        end
        local inventory = freshInventory(run)
        if hasGreen(inventory) then return "owned" end
        if not ownsPrerequisites(inventory) then abort("E_ORANGE_REQUIRED", "Inventory mới chưa đủ White + Yellow + Orange prerequisite") end
        g.stage = "WAIT_DANGER6"
        local boat = Flow.buyBoat(run)
        Session.selectedBoat = boat
        Session.setPhase("BOARD_BOAT", "Vào đúng VehicleSeat owned; chưa cộng giờ", "BOAT_BOARD")
        checked(run, Boat.board(run, boat))
        g.sailedRound = g.round
        g.requireFreshBoat = false
        local lease = Session.lease
        local start = Vector3.new(lease.seat.Position.X, 0, lease.seat.Position.Z)
        local flat = CONFIG.SeaTarget - start
        if flat.Magnitude < 1 then flat = Vector3.new(lease.seat.CFrame.LookVector.X, 0, lease.seat.CFrame.LookVector.Z) end
        if flat.Magnitude < 0.01 then abort("E_BOAT_ROUTE", "Không xác định được hướng biển") end
        local direction = g.routeDirection
        if typeof(direction) ~= "Vector3" or direction.Magnitude ~= direction.Magnitude or direction.Magnitude < 0.01
            or direction.Magnitude >= math.huge then direction = flat.Unit end
        direction, g.routeDirection = direction.Unit, direction.Unit
        local target = start + direction * (CONFIG.ShipSpeed * (CONFIG.SailMaxSeconds + CONFIG.GreenSeconds + 15))
        g.stage, Session.timerArmed, Session.timerLast = "WAIT_DANGER6", false, nil
        Session.routeDirection = direction
        Session.setPhase("SEEK_DANGER6", "Đi thẳng 250; chờ visible danger6, giữ " .. math.floor(g.elapsed) .. "/360s", "DANGER_WAIT")
        while Session.active(run) do
            local valid, reason = Boat.validLease()
            if not valid then abort("E_BOAT", reason) end
            local arrived, code, text = Boat.drive(run, target, 4)
            if arrived == false then abort(code, text) end
            if arrived then
                -- Kéo dài cùng hướng, không quay đầu hoặc kết thúc do hết waypoint nhân tạo.
                local seatPosition = Session.lease.seat.Position
                target = Vector3.new(seatPosition.X, 0, seatPosition.Z)
                    + direction * (CONFIG.ShipSpeed * (CONFIG.SailMaxSeconds + CONFIG.GreenSeconds + 15))
                Boat.resetNavigation()
            end
            if not Session.timerArmed then
                local observed = Session.dangerMeta
                if observed and observed.status == "observed" and observed.level == 6 and os.clock() - observed.sampledAt <= 1 then
                    Session.timerArmed, Session.timerLast, g.stage = true, os.clock(), "COUNTING"
                    Session.transportRetries = 0
                    Session.setPhase("GREEN_STRAIGHT", "Visible danger6; tiếp tục cùng hướng 250 cho phần giờ còn lại", "SEA_TIMER")
                end
            end
            if g.elapsed >= CONFIG.GreenSeconds then
                g.stage = "DOJO_CHECK"
                Session.pauseTimer()
                local observed = Flow.returnDojo(run)
                if observed.owned then return "owned" end
                if observed.ready then return Quest.claim(run, observed) end
                Session.beginNextGreenRound()
                Session.setPhase("GREEN_REPEAT", "Fresh Dojo incomplete; cần round biển mới", "ROUND_RETRY")
                return "check"
            end
            if not Session.sleep(run, 0.1) then break end
        end
        return "wait"
    end
    function Flow.pass(run)
        local inventory = freshInventory(run)
        if hasGreen(inventory) then Gate.claimGuard = nil; return "owned" end
        if Gate.claimGuard then return Flow.reconcileClaim(run) end
        return Flow.green(run)
    end
    function Session.boatRecoveryCause()
        local actor, hum = Session.getCharacter()
        if Session.character and actor ~= Session.character then return "DEATH" end
        local lease = Session.lease
        if not lease or not lease.boat.Parent or not lease.seat.Parent or not Boat.ownerMatches(lease.boat) then return "BOAT_LOST" end
        local hp = Boat.health(lease.boat)
        if not hp or hp <= 0 or not lease.seat:IsDescendantOf(lease.boat) then return "BOAT_LOST" end
        if hum == lease.hum and hum and hum.Sit and hum.SeatPart == lease.seat and lease.seat.Occupant == hum then return "BOAT_MOVE_RETRY" end
        return "REBOARD"
    end
    function Session.pulse()
        sharedLease()
        if not Session.running then return end
        if not available() then Session.stop("Host đã đóng"); return end
        if not Session.allowed() then
            Session.releaseResources()
            if not Session.recovering then Session.setPhase("GREEN_GATE_WAIT", "Main gate/policy đang giữ; không movement/đếm giờ", "GATE_WAIT") end
            return
        end
        if Gate.permission then Session.fail("E_PERMISSION", Gate.permission); return end
        if Gate.movementCleanupError then Session.fail("E_MOVE_CLEANUP", Gate.movementCleanupError); return end
        local ok, observed = pcall(dangerReader.read, os.clock())
        if ok then
            Session.dangerMeta, Session.danger, Session.dangerRaw, Session.dangerReason = observed, observed.level, observed.raw or "", observed.reason
        else
            Session.dangerMeta, Session.danger, Session.dangerReason = nil, nil, Session.clean(observed)
            if Session.isPermission(observed) then Gate.permission = Gate.permission or Session.clean(observed) end
        end
        local actor, hum = Session.getCharacter()
        if not Session.recovering and Session.character and actor ~= Session.character then
            Session.requestRecovery("DEATH", "Actor cũ mất; giữ thời gian và DOJO_CHECK nếu đã 360s")
            return
        end
        if Session.recovering then return end
        if Session.lease then
            local valid, reason = Boat.validLease()
            if not valid then Session.requestRecovery(Session.boatRecoveryCause(), reason); return end
        end
        if Session.timerArmed then
            local ship, now = Session.ship, os.clock()
            local visibleSix = Session.dangerMeta and Session.dangerMeta.status == "observed"
                and Session.dangerMeta.level == 6 and now - Session.dangerMeta.sampledAt <= 1
            local moving = Session.phase == "GREEN_STRAIGHT" and ship and ship.run == Session.generation
                and ship.phase == "travel" and not ship.finished and Session.lease
                and actor == Session.character and hum and hum.Health > 0
            if not visibleSix or not moving then
                Session.timerArmed, Session.timerLast = false, nil
                if Session.phase == "GREEN_STRAIGHT" then
                    Gate.green.stage = "WAIT_DANGER6"
                    Session.setPhase("SEEK_DANGER6", visibleSix and "Thuyền tạm dừng; giữ giờ đã cộng"
                        or "Danger 6 không còn hiển thị; tạm dừng giờ, thuyền vẫn đi thẳng", "DANGER_WAIT")
                end
            else
                -- Không cộng khoảng stall không được quan sát (>0.5s) để tránh tự đủ giờ khi GUI ngừng cập nhật.
                local dt = Session.timerLast and math.min(0.5, math.max(0, now - Session.timerLast)) or 0
                Gate.green.elapsed = math.min(CONFIG.GreenSeconds, Gate.green.elapsed + dt)
                Session.timerLast = now
                if Gate.green.elapsed >= CONFIG.GreenSeconds then Gate.green.stage = "DOJO_CHECK" end
            end
        end
        syncSnapshot()
    end
    function Session.waitReady()
        local stableActor, stableAt
        Session.generation = Session.generation + 1
        Session.acquiring = true
        Session.releaseResources()
        while Session.running and not Session.destroyed and Gate.current == Session and available() do
            local g = Gate.green
            if g.resetActor and g.resetDoneRound ~= g.round and g.resetAt
                and os.clock() - g.resetAt >= CONFIG.ResetRespawnSeconds
                and (Player.Character == g.resetActor or not Session.getCharacter()) then
                Session.fail("E_RESET_RESPAWN", "Đã reset nhưng chưa có nhân vật mới sau 45s; giữ 360s, chưa bay/Claim")
                return false
            end
            sharedLease()
            if Gate.permission then Session.fail("E_PERMISSION", Gate.permission); return false end
            if Gate.movementCleanupError then Session.fail("E_MOVE_CLEANUP", Gate.movementCleanupError); return false end
            if Broker.pending() then
                Session.pauseTimer()
                Session.setPhase("DOJO_PENDING", "Đợi actual job/shared lease từ lượt cũ; không mua/Claim thêm", "DOJO_PENDING")
                stableActor, stableAt = nil, nil
                task.wait(0.2)
            else
                Broker.reap()
                if not Session.allowed() or (Host.otherMotion and Host.otherMotion()) then
                    stableActor, stableAt = nil, nil
                    Session.setPhase("GREEN_HOST_WAIT", "Chờ nền tảng Sea/Team/nhân vật và worker khác nhả quyền",
                        Session.recovering and "DEATH" or "OWNER_WAIT")
                    task.wait(0.2)
                else
                    local actor = Session.getCharacter()
                    if not actor then
                        stableActor, stableAt = nil, nil
                        Session.setPhase(Session.lastRecovery == "DEATH" and "RESPAWN_WAIT" or "STARTUP_WAIT",
                            Session.lastRecovery == "DEATH" and "Chờ hồi sinh; giữ giờ" or "Initial join: chờ load, không tính là death")
                        task.wait(0.2)
                    elseif stableActor ~= actor then stableActor, stableAt = actor, os.clock(); task.wait(0.15)
                    elseif os.clock() - stableAt >= 0.65 then
                        Session.character, Session.recovering, Session.acquiring = actor, false, false
                        Session.timerArmed, Session.timerLast = false, nil
                        Session.generation = Session.generation + 1
                        return true
                    else task.wait(0.1) end
                end
            end
        end
        Session.acquiring = false
        return false
    end
    function Session.handleError(problem, recoveryCause)
        if not Session.running or Session.recovering then return end
        local own = type(problem) == "table" and problem.mainGreenControl
        local code, text = own and problem.code or "E_INTERNAL", own and problem.text or tostring(problem)
        if Gate.permission or Session.isPermission(text) then Session.fail("E_PERMISSION", Gate.permission or text); return end
        if Gate.movementCleanupError then Session.fail("E_MOVE_CLEANUP", Gate.movementCleanupError); return end
        if not Session.allowed() then
            Session.pauseTimer()
            Session.setPhase("GREEN_GATE_WAIT", "Main gate đã đổi; chờ acquire, không coi là chết", "GATE_WAIT")
            return
        end
        local actor = Session.getCharacter()
        if not actor or actor ~= Session.character or code == "E_CHARACTER_CHANGED" or code == "E_CHARACTER" then
            Session.requestRecovery("DEATH", "Mất actor cũ: " .. Session.clean(text)); return
        end
        if code == "E_CANCELLED" then Session.setPhase("GREEN_RECHECK", "Owner/target đổi; đọc mới trước hành động", "RECHECK"); return end
        if code == "E_PENDING" or code == "E_INVENTORY_NOT_READY" or code == "E_INVENTORY_STALE"
            or code == "E_INVENTORY_BUSY" or code == "E_INVENTORY_UNKNOWN" then
            Session.setPhase(code == "E_PENDING" and "DOJO_PENDING" or "INVENTORY_WAIT", text, "INVENTORY_WAIT"); return
        end
        local transport = code == "E_BOAT" or code == "E_BOAT_BUY" or code == "E_SEAT"
            or code == "E_SHIP_MOVE" or code == "E_BOAT_ROUTE"
            or code == "E_MOVE_TIMEOUT" or code == "E_MOVE_CORRECTION" or code == "E_MOVE_LOCKED"
        if transport then
            Session.transportRetries = Session.transportRetries + 1
            if Session.transportRetries <= CONFIG.MaxTransportRetries then
                Session.requestRecovery(recoveryCause or (code == "E_SEAT" and "REBOARD" or "MOVE_RETRY"), text)
                return
            end
        end
        Session.fail(code, text)
    end
    function Session.ensureWorker()
        if not Session.running or Session.destroyed or Gate.current ~= Session or Session.workerAlive or Gate.worker then return end
        local workerToken = { session = Session.id }
        Gate.worker, Session.workerAlive = workerToken, true
        task.spawn(function()
            local okSupervisor, problemSupervisor = pcall(function()
                while Session.running and not Session.destroyed and Gate.current == Session and available() do
                    if not Session.waitReady() then break end
                    local run = Session.generation
                    local ok, result = pcall(Flow.pass, run)
                    local recoveryCause = not ok and Session.boatRecoveryCause() or nil
                    Session.releaseResources()
                    if not ok then Session.handleError(result, recoveryCause)
                    elseif result == "owned" and Session.active(run) then
                        Session.ownedConfirmed, Session.running, Session.recovering = true, false, false
                        Gate.admitted, Gate.routeDraining = false, true
                        Session.generation = Session.generation + 1
                        Session.setPhase("GREEN_OWNED", "Inventory mới xác nhận Dojo Belt (Green); hoàn tất P3T1", "GREEN_COMPLETE")
                    end
                    if Session.running then
                        local untilAt = os.clock() + CONFIG.RecoveryDelaySeconds
                        while Session.running and not Session.destroyed and Gate.current == Session and os.clock() < untilAt do task.wait(0.1) end
                    end
                end
            end)
            Session.releaseResources()
            Session.workerAlive = false
            if Gate.worker == workerToken then Gate.worker = nil end
            if not okSupervisor and not Session.destroyed then Session.fail("E_INTERNAL", problemSupervisor) end
            syncSnapshot()
        end)
    end
    function Session.start()
        if Session.destroyed then return false, "E_DESTROYED" end
        sharedLease()
        if Gate.permission then Session.fail("E_PERMISSION", Gate.permission); return false, "E_PERMISSION" end
        if Gate.movementCleanupError then Session.fail("E_MOVE_CLEANUP", Gate.movementCleanupError); return false, "E_MOVE_CLEANUP" end
        if Session.errorCode then return false, Session.errorCode, Session.errorText end
        if Session.running then Session.ensureWorker(); return true end
        Session.generation = Session.generation + 1
        Gate.ownsRoute, Gate.routeDraining = true, false
        Session.running, Session.recovering, Session.ownedConfirmed = true, false, false
        Session.errorCode, Session.errorText, Session.character = nil, nil, nil
        Session.entry = Gate.everStarted and (sameSession and "SAME_SERVER_RELOAD" or "MAIN_AUTO_RESUME") or "FRESH_JOIN"
        Gate.everStarted = true
        Session.generation = Session.generation + 1
        Session.setPhase("GREEN_STARTUP_CHECK", "Bắt đầu Green P3T1; đọc inventory mới trước mọi boat/quest", "STARTUP")
        Session.ensureWorker()
        return true
    end
    function Session.retry()
        if Session.destroyed then return false, "E_DESTROYED" end
        sharedLease()
        if Gate.permission then return false, "E_PERMISSION" end
        if Gate.movementCleanupError then return false, "E_MOVE_CLEANUP" end
        if HostDrain.blockedReason or uncertified then return false, "E_BLOCKED" end
        if Broker.pending() then return false, "E_PENDING" end
        local g = Gate.green
        if g.resetActor and g.resetDoneRound ~= g.round then
            local actor = Session.getCharacter()
            if not actor then
                -- Retry chỉ mở thêm thời gian chờ nhân vật mới; tuyệt đối không Claim khi actor cũ vẫn chết.
                g.resetAt = os.clock()
            elseif actor == g.resetActor then
                -- Nút Retry cho phép phát lại reset trên actor cũ còn sống, không kẹt bộ đếm lần thử.
                g.resetActor, g.resetAt, g.resetAttempts, g.stage = nil, nil, 0, "DOJO_CHECK"
            end
        end
        Session.errorCode, Session.errorText, Session.transportRetries = nil, nil, 0
        if Session.running then Session.ensureWorker(); return true end
        return Session.start()
    end
    function Session.shutdown(reason)
        if Session.destroyed then return end
        Session.stop(reason or "Host teardown")
        Session.destroyed = true
        for _, connection in ipairs(Session.connections) do pcall(function() connection:Disconnect() end) end
        Session.connections = {}
    end

    Session.connections[#Session.connections + 1] = Player.CharacterRemoving:Connect(function(actor)
        dangerReader.removingCharacter = actor -- CharacterRemoving có thể đến trước khi Player.Character đổi.
        Session.dangerMeta, Session.danger, Session.dangerRaw = nil, nil, ""
        Session.dangerReason = "Compass UNKNOWN: CHARACTER_NOT_ALIVE"
        if Session.running and actor == Session.character then Session.recoverDeath("CharacterRemoving: giữ cumulative timer/checkpoint") end
    end)
    Session.connections[#Session.connections + 1] = Player.CharacterAdded:Connect(function()
        dangerReader.removingCharacter = nil
    end)
    local nextPulse = 0
    Session.connections[#Session.connections + 1] = Services.RunService.Heartbeat:Connect(function()
        if Session.destroyed or Gate.current ~= Session or not Session.running then return end
        local now = os.clock()
        if now >= nextPulse then
            nextPulse = now + CONFIG.PulseSeconds
            local ok, problem = pcall(Session.pulse)
            if not ok and Session.running then Session.handleError(problem) end
            Session.ensureWorker()
        end
    end)

    local api = {}
    function api:Start()
        if Session.destroyed or monitorAlive then return false end
        if uncertified or Gate.permission or HostDrain.blockedReason then
            syncSnapshot("GREEN_HOLD", "blocked", uncertified or Gate.permission or HostDrain.blockedReason)
            return false
        end
        monitorAlive = true
        task.spawn(function()
            while available() do
                local snapshot = SharedInventoryService:GetSnapshot()
                if hasGreen(snapshot) then
                    Gate.greenOwned, Gate.admitted, Gate.claimGuard = true, false, nil
                    if Session.running then
                        Session.ownedConfirmed = true
                        Session.stop("Inventory đã xác nhận Dojo Belt (Green)")
                    end
                    syncSnapshot("DONE", "done", "Inventory đã có Dojo Belt (Green); hoàn tất Green P3T1.")
                elseif Gate.permission or Gate.movementCleanupError or HostDrain.blockedReason then
                    if Session.running then Session.stop(Gate.permission or Gate.movementCleanupError or HostDrain.blockedReason, "E_BLOCKED") end
                    syncSnapshot()
                elseif Session.errorCode then
                    syncSnapshot()
                elseif Session.running then
                    if snapshot and snapshot.valid and not routeMatches(snapshot) then
                        Gate.admitted = false
                        Session.stop("Checkpoint rời Phase 3 / Task 1 (Green)")
                    else
                        syncSnapshot()
                    end
                elseif snapshot and snapshot.valid and routeMatches(snapshot) and Host.baseReady()
                    and not (Host.otherMotion and Host.otherMotion()) and not Broker.pending() then
                    Gate.admitted = true
                    Session.start()
                elseif not snapshot or not snapshot.valid then
                    syncSnapshot("WAIT_INVENTORY", snapshot and snapshot.blocked and "blocked" or "wait",
                        snapshot and snapshot.reason or "Chờ snapshot inventory mới cho Green P3T1.")
                else
                    Gate.admitted = false
                    syncSnapshot("WAIT_CHECKPOINT", "wait", "Chờ checkpoint Orange cao nhất (Phase 3 / Task 1 / Green) và các worker khác nhả quyền.")
                end
                task.wait(0.3)
            end
            monitorAlive = false
        end)
        return true
    end
    function api:GetSnapshot() return cached end -- PURE CACHE ONLY: không đọc UI/inventory/physics.
    function api:Busy()
        local movingOwner, moving = MainMovement.currentOwner()
        return Session.running or Session.workerAlive or Gate.worker ~= nil or CharMove.isMoving()
            or (moving and movingOwner == OWNER) or Session.ship ~= nil
            or Gate.movementCleanupError ~= nil or Gate.shipCleanupState ~= nil
            or (Gate.job ~= nil and not Gate.job.done)
    end
    function api:HasPending()
        return monitorAlive or Session.workerAlive or Gate.worker ~= nil or CharMove.isMoving()
            or Session.ship ~= nil or Gate.movementCleanupError ~= nil or Gate.shipCleanupState ~= nil
            or (Gate.job ~= nil and not Gate.job.done)
    end
    function api:PauseActor(character)
        local target = character or Session.character
        if target then dangerReader.removingCharacter = target end
        Session.dangerMeta, Session.danger, Session.dangerRaw = nil, nil, ""
        Session.dangerReason = "Compass UNKNOWN: CHARACTER_NOT_ALIVE"
        if Session.running and (not character or character == Session.character) then
            Session.recoverDeath("PauseActor: giữ cumulative timer/checkpoint")
        end
    end
    function api:Retry()
        local ok = select(1, Session.retry())
        syncSnapshot()
        return ok
    end
    function api:Destroy()
        Session.shutdown("Host teardown")
    end
    return table.freeze(api)
end

-- [09B2] BLUE — PHASE 3 / TASK 2 (TEAM 2 · HOP HOST · DOJO FRUIT DROP) --------
local function createBlueLocalService(Host)
    local Host = Host or {}
    local MainMovement = Host.movement or Movement
    local OWNER = "BlueP3T2"
    local BLUE_ITEM = "Dojo Belt (Blue)"
    local DOJO = CFrame.new(5865.6083984375, 1208.3153076171875, 875.4540405273438)
    local DOJO_RADIUS = 30
    local FRUIT_SCAN_RADIUS = 130
    local STEP_DELAY = 0.5
    local HEARTBEAT_INTERVAL = 2.5

    local Player = Players.LocalPlayer
    local HttpService = game:GetService("HttpService")
    local baseURL = tostring(CONFIG.tradeBaseUrl or "http://127.0.0.1:3407"):gsub("/+$", "")
    local apiToken = CONFIG.tradeApiToken

    local function findHttpRequester()
        local env = _G
        if type(getgenv) == "function" then
            local ok, genv = pcall(getgenv)
            if ok and type(genv) == "table" then env = genv end
        end
        local okFenv, scriptEnv = pcall(getfenv, 0)
        for _, name in ipairs({ "http_request", "request" }) do
            local fn = type(env) == "table" and env[name] or nil
            if type(fn) ~= "function" and okFenv and type(scriptEnv) == "table" then fn = scriptEnv[name] end
            if type(fn) ~= "function" and env ~= _G and type(_G) == "table" then fn = _G[name] end
            if type(fn) == "function" then return fn end
        end
        for _, name in ipairs({ "syn", "http" }) do
            local provider = type(env) == "table" and env[name] or nil
            if type(provider) ~= "table" and okFenv and type(scriptEnv) == "table" then provider = scriptEnv[name] end
            if type(provider) ~= "table" and env ~= _G and type(_G) == "table" then provider = _G[name] end
            if type(provider) == "table" and type(provider.request) == "function" then return provider.request end
        end
        if type(HttpService.RequestAsync) == "function" then
            return function(req) return HttpService:RequestAsync(req) end
        end
        return nil
    end

    local transport = Host.httpTransport or CONFIG.tradeHttpTransport or findHttpRequester()
    local destroyed, running = false, false
    local heartbeatAlive, workerAlive = false, false
    local httpPending, actionActive, remoteInFlight = false, false, false
    local activeTeam, serverConfig = nil, nil
    local forceHeartbeat, nextHeartbeatAt = false, 0
    local questRequestedTeamKey = nil
    local localExcludedKey, localExcluded = nil, {}
    local blockedReason = nil
    local snapshotState = table.freeze({
        stage = "IDLE", state = "wait", badge = "CHỜ SERVER BLUE",
        detail = "Chờ kết nối server Blue cục bộ.",
        runtimeDetail = "Blue P3T2: chờ server cục bộ",
        holdingTeam = false, retryable = false,
    })

    local function isAlive()
        return not destroyed and alive and currentHostDrain()
            and (not Host.gui or Host.gui.Parent ~= nil)
    end

    local function hasBlue(snap)
        return type(snap) == "table" and snap.valid == true and type(snap.byName) == "table"
            and (snap.byName[BLUE_ITEM] or 0) > 0
    end

    local function isBlueRoute(snap)
        local route = DojoBeltProgress:Resolve(snap)
        return route and route.valid and route.highest == 4
            and route.phase == 3 and route.task == 2 and not hasBlue(snap)
    end

    local function actorAlive()
        local char = Player.Character
        if not char or not char.Parent then return nil end
        local root = char:FindFirstChild("HumanoidRootPart")
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not root or not hum or hum.Health <= 0 then return nil end
        local okState, humState = pcall(function() return hum:GetState() end)
        if okState and humState == Enum.HumanoidStateType.Dead then return nil end
        return char, root, hum
    end

    local function atDojoNow()
        local _, root = actorAlive()
        return root ~= nil and (root.Position - DOJO.Position).Magnitude <= DOJO_RADIUS
    end

    local function holdingTeamNow()
        if activeTeam == nil then return false end
        return true
    end

    local function shouldRunNow()
        if not isAlive() or not running then return false end
        if activeTeam ~= nil then return true end
        local snap = SharedInventoryService:GetSnapshot()
        return isBlueRoute(snap)
    end

    local function publish(stage, state, badge, detail)
        snapshotState = table.freeze({
            stage = stage,
            state = state,
            badge = badge,
            detail = detail,
            runtimeDetail = "Blue P3T2: " .. detail,
            holdingTeam = holdingTeamNow(),
            retryable = state == "blocked",
        })
    end

    local function cancelOwnMovement()
        local owner, moving = MainMovement.currentOwner()
        if moving and owner == OWNER then
            pcall(MainMovement.cancel)
        end
    end

    local function httpPost(route, payload)
        if not isAlive() or not running then return nil, "STOPPED" end
        if type(transport) ~= "function" then
            blockedReason = "Thiếu HTTP transport cho Blue local"
            publish("HTTP_MISSING", "blocked", "THIẾU HTTP", blockedReason)
            return nil, "HTTP_TRANSPORT_MISSING"
        end
        local token = apiToken or CONFIG.tradeApiToken
        if type(token) ~= "string" or #token == 0 then
            publish("WAIT_TOKEN", "wait", "CHỜ TOKEN", "Thiếu CONFIG.tradeApiToken cục bộ.")
            return nil, "TOKEN_MISSING"
        end
        local okEnc, encoded = pcall(function() return HttpService:JSONEncode(payload) end)
        if not okEnc then return nil, "ENCODE_FAILED" end
        httpPending = true
        local ok, resp = pcall(transport, {
            Url = baseURL .. "/api/blue/" .. route,
            Method = "POST",
            Headers = {
                ["Accept"] = "application/json",
                ["Content-Type"] = "application/json",
                ["X-Draco-Token"] = token,
            },
            Body = encoded,
        })
        httpPending = false
        if not ok or type(resp) ~= "table" then
            return nil, "HTTP_UNREACHABLE"
        end
        local statusCode = resp.StatusCode or resp.Status
        local rawBody = resp.Body ~= nil and resp.Body or resp.body
        local okDec, decoded = pcall(function() return HttpService:JSONDecode(rawBody) end)
        if statusCode == 401 or statusCode == 403 then
            blockedReason = "Local HTTP " .. tostring(statusCode) .. " (kiểm tra token)"
            publish("HTTP_AUTH", "blocked", "LỖI TOKEN", blockedReason)
            return nil, "HTTP_" .. tostring(statusCode), statusCode
        end
        if statusCode ~= 200 or not okDec or type(decoded) ~= "table" or decoded.ok ~= true then
            local errCode = okDec and type(decoded) == "table" and decoded.code or ("HTTP_" .. tostring(statusCode))
            return nil, tostring(errCode), statusCode
        end
        blockedReason = nil
        if type(decoded.config) == "table" then serverConfig = decoded.config end
        if decoded.team ~= nil then
            activeTeam = decoded.team
        else
            activeTeam = nil
        end
        return decoded, nil, statusCode
    end

    local function sendHeartbeat()
        local snap = SharedInventoryService:GetSnapshot()
        local blueOwned = hasBlue(snap)
        local aliveChar = actorAlive() ~= nil
        local ready = Host.baseReady() == true and aliveChar
        local resp, err = httpPost("heartbeat", {
            userId = Player.UserId,
            username = Player.Name,
            placeId = game.PlaceId,
            serverJobId = game.JobId,
            blueOwned = blueOwned,
            atDojo = atDojoNow(),
            ready = ready,
            status = snapshotState.stage,
        })
        if not resp then
            if err ~= "TOKEN_MISSING" and err ~= "HTTP_401" and err ~= "HTTP_403" and err ~= "HTTP_TRANSPORT_MISSING" then
                publish("WAIT_SERVER", "wait", "CHỜ SERVER", "Chờ server local 127.0.0.1:3407.")
            end
            return false
        end
        if not activeTeam then
            if blueOwned then
                cancelOwnMovement()
                publish("DONE", "done", "HOÀN TẤT", "Cả 2 đã có Blue Belt; đóng team.")
            else
                publish("QUEUED", "wait", "CHỜ GHÉP", "Đang chờ Sever ghép cặp 2 nick P3T2 (chu kỳ 10s).")
            end
        end
        return true
    end

    local function waitStep(seconds, teamId)
        local deadline = tick() + seconds
        while isAlive() and running and tick() < deadline do
            if not activeTeam or (teamId and activeTeam.teamId ~= teamId) then return false end
            if not actorAlive() then return false end
            task.wait(0.05)
        end
        return isAlive() and running and activeTeam ~= nil
            and (not teamId or activeTeam.teamId == teamId) and actorAlive() ~= nil
    end

    local function waitAliveAndReady(teamId)
        while isAlive() and running do
            if not activeTeam or (teamId and activeTeam.teamId ~= teamId) then return false end
            if actorAlive() ~= nil and Host.baseReady() == true then return true end
            if actorAlive() == nil then
                publish("RESPAWN_WAIT", "wait", "CHỜ HỒI SINH", "Chết giữa đường; đợi hồi sinh để đi tiếp.")
            end
            task.wait(0.2)
        end
        return false
    end

    local function moveToTarget(targetCFrame, tolerance, teamId, allowedStages)
        if not waitAliveAndReady(teamId) then return false end
        local function permit()
            if not isAlive() or not running or not activeTeam then return false end
            if teamId and activeTeam.teamId ~= teamId then return false end
            if allowedStages and not allowedStages[activeTeam.stage] then return false end
            return actorAlive() ~= nil and Host.baseReady() == true
        end
        local function stopWhen() return not permit() end
        local ok, reached = pcall(MainMovement.waitFor, targetCFrame, nil, tolerance or 8, stopWhen, permit, OWNER)
        return ok and reached == true
    end

    local function isFreeFruit(part)
        if not part or not part:IsA("BasePart") or not part:IsDescendantOf(workspace) then return nil end
        local parent = part.Parent
        if not parent or (not parent:FindFirstChild("Fruit") and not parent.Name:find("Fruit", 1, true)) then
            return nil
        end
        for _, who in ipairs(Players:GetPlayers()) do
            if who.Character and part:IsDescendantOf(who.Character) then return nil end
        end
        return parent
    end

    local function invokeDragonQuest(commandName)
        local modules = ReplicatedStorage:FindFirstChild("Modules")
        local net = modules and modules:FindFirstChild("Net")
        local quest = net and net:FindFirstChild("RF/InteractDragonQuest")
        if not quest then return false end
        remoteInFlight = true
        local ok, result = pcall(function()
            return quest:InvokeServer({ NPC = "Dojo Trainer", Command = commandName })
        end)
        remoteInFlight = false
        return ok, result
    end

    local function invokeRandomFruit()
        local modules = ReplicatedStorage:FindFirstChild("Modules")
        local net = modules and modules:FindFirstChild("Net")
        local gacha = net and net:FindFirstChild("RF/GachaNetworkRF")
        if not gacha then return end
        remoteInFlight = true
        pcall(function()
            gacha:InvokeServer({ Context = "Purchase", BoxName = "ZiolesGacha" })
        end)
        remoteInFlight = false
    end

    local function dropBackpackFruits(teamId)
        for _ = 1, 20 do
            if not isAlive() or not running or not activeTeam or activeTeam.teamId ~= teamId then return false end
            if activeTeam.stage ~= "working" then return false end
            local char, _, hum = actorAlive()
            if not char or not hum then return false end
            local fruit = nil
            for _, child in ipairs(char:GetChildren()) do
                if child:IsA("Tool") and child:FindFirstChild("EatRemote") then
                    fruit = child
                    break
                end
            end
            if not fruit then
                local backpack = Player:FindFirstChildOfClass("Backpack")
                if backpack then
                    for _, tool in ipairs(backpack:GetChildren()) do
                        if tool:IsA("Tool") and tool.Name:find("Fruit", 1, true) then
                            fruit = tool
                            break
                        end
                    end
                end
            end
            if not fruit then break end
            if fruit.Parent ~= char then
                pcall(function() hum:EquipTool(fruit) end)
                local deadline = tick() + 3
                while isAlive() and running and activeTeam and activeTeam.teamId == teamId
                    and actorAlive() == char and fruit.Parent ~= char and tick() < deadline do
                    task.wait(0.05)
                end
            end
            if not actorAlive() or fruit.Parent ~= char then break end
            local eatRemote = fruit:FindFirstChild("EatRemote")
            if eatRemote then
                remoteInFlight = true
                pcall(function() eatRemote:InvokeServer("Drop") end)
                remoteInFlight = false
                task.wait(0.2)
            else
                break
            end
        end
        return true
    end

    local function pickupNearbyFruits(teamId)
        local fruits, seen = {}, {}
        for _, part in ipairs(workspace:GetDescendants()) do
            local parent = isFreeFruit(part)
            if parent and not seen[parent] then
                local dist = (part.Position - DOJO.Position).Magnitude
                if dist <= FRUIT_SCAN_RADIUS then
                    seen[parent] = true
                    fruits[#fruits + 1] = { part = part, dist = dist }
                end
            end
        end
        table.sort(fruits, function(a, b) return a.dist < b.dist end)
        local workingOnly = { working = true }
        for _, item in ipairs(fruits) do
            if not isAlive() or not running or not activeTeam or activeTeam.teamId ~= teamId or activeTeam.stage ~= "working" then
                return false
            end
            if not actorAlive() then return false end
            if isFreeFruit(item.part) and (item.part.Position - DOJO.Position).Magnitude <= FRUIT_SCAN_RADIUS then
                moveToTarget(CFrame.new(item.part.Position), 8, teamId, workingOnly)
            end
        end
        return true
    end

    local function runTeamStep(team)
        local teamId = team.teamId
        local stage = team.stage
        local role = team.role
        local partnerLabel = tostring(team.partnerName or team.partnerUserId or "")

        if stage == "leader_scanning" then
            if role ~= "leader" then
                publish("WAIT_HOST", "wait", "CHỜ LEADER", "Member chờ Leader (" .. partnerLabel .. ") tìm host ít người.")
                task.wait(0.4)
                return
            end
            if not waitAliveAndReady(teamId) then return end
            if type(Host.findHost) ~= "function" then
                publish("NO_HOP", "blocked", "THIẾU HOP", "HopService:FindTradeHost chưa sẵn sàng.")
                task.wait(1)
                return
            end
            local exKey = tostring(teamId) .. ":" .. tostring(team.generation or 1)
            if localExcludedKey ~= exKey then localExcludedKey, localExcluded = exKey, {} end
            local excluded = {}
            for _, jobId in ipairs(team.excludedJobIds or {}) do excluded[jobId] = true end
            for jobId in pairs(localExcluded) do excluded[jobId] = true end
            publish("FIND_HOST", "working", "TÌM HOST", "Leader tìm server ít người bằng HopService.")
            local scanCommandId = team.commandId
            local function scanPermit()
                return isAlive() and running and activeTeam ~= nil
                    and activeTeam.teamId == teamId and activeTeam.stage == "leader_scanning"
                    and activeTeam.commandId == scanCommandId and actorAlive() ~= nil and Host.baseReady() == true
            end
            local ok, candidate = pcall(Host.findHost, scanPermit, excluded)
            if not ok or type(candidate) ~= "table" or type(candidate.jobId) ~= "string" then
                task.wait(0.5)
                return
            end
            local maxPlayers = serverConfig and serverConfig.hostMaxPlayers or 8
            local playersCount = tonumber(candidate.players) or 0
            local cap = tonumber(candidate.capacity) or 0
            if candidate.jobId == game.JobId or playersCount + 2 > math.min(cap, maxPlayers) then
                localExcluded[candidate.jobId] = true
                task.wait(0.3)
                return
            end
            local resp, err = httpPost("host", {
                userId = Player.UserId,
                teamId = teamId,
                jobId = candidate.jobId,
                players = playersCount,
                capacity = cap,
            })
            if not resp and (err == "host_reserved" or err == "host_capacity" or err == "current_host_forbidden") then
                localExcluded[candidate.jobId] = true
                task.wait(0.3)
            end
            return
        end

        if stage == "leader_travel" or stage == "member_join" then
            local myTurn = (role == "leader" and stage == "leader_travel")
                or (role == "member" and stage == "member_join")
            if not myTurn then
                publish("WAIT_LEADER", "wait", "CHỜ LEADER", "Member chờ Leader vào host mới rồi mới hội tụ.")
                task.wait(0.4)
                return
            end
            if type(team.hostJobId) ~= "string" or #team.hostJobId == 0 then
                task.wait(0.4)
                return
            end
            if game.JobId == team.hostJobId then
                publish("CONFIRM_HOST", "working", "XÁC NHẬN HOST", "Đã vào host " .. team.hostJobId:sub(1, 8) .. "; xác nhận với Sever.")
                httpPost("arrive", {
                    userId = Player.UserId,
                    teamId = teamId,
                    serverJobId = game.JobId,
                    placeId = game.PlaceId,
                    atDojo = atDojoNow(),
                    blueOwned = hasBlue(SharedInventoryService:GetSnapshot()),
                })
                task.wait(0.25)
                return
            end
            if not waitAliveAndReady(teamId) then return end
            if type(Host.travelHost) ~= "function" then
                publish("NO_HOP", "blocked", "THIẾU HOP", "HopService:TravelTradeHost chưa sẵn sàng.")
                task.wait(1)
                return
            end
            local targetJobId, cmdId = team.hostJobId, team.commandId
            publish("HOP_HOST", "working", "ĐANG HOP", (role == "leader" and "Leader" or "Member") .. " vào host " .. targetJobId:sub(1, 8) .. ".")
            local function travelPermit()
                return isAlive() and running and activeTeam ~= nil
                    and activeTeam.teamId == teamId and activeTeam.stage == stage
                    and activeTeam.commandId == cmdId and actorAlive() ~= nil and Host.baseReady() == true
            end
            local ok, sent, reason = pcall(Host.travelHost, targetJobId, travelPermit, cmdId)
            if ok and sent ~= true and reason == "TRADE_INIT_FAILED_NO_REPLAY" then
                httpPost("host-failed", {
                    userId = Player.UserId,
                    teamId = teamId,
                    jobId = targetJobId,
                    reason = reason,
                })
            end
            task.wait(0.5)
            return
        end

        if stage == "meet_dojo" then
            if not waitAliveAndReady(teamId) then return end
            if not atDojoNow() then
                publish("MEET_DOJO", "working", "LÊN DOJO", "Đang di chuyển lên Dojo hội tụ với " .. partnerLabel .. ".")
                moveToTarget(DOJO, 12, teamId, { meet_dojo = true, working = true })
                if atDojoNow() then forceHeartbeat = true end
            else
                publish("WAIT_DOJO", "wait", "CHỜ HỘI TỤ", "Đã ở Dojo; chờ " .. partnerLabel .. " hội tụ.")
                forceHeartbeat = true
                task.wait(0.4)
            end
            return
        end

        if stage == "working" then
            if not waitAliveAndReady(teamId) then return end
            local workingOnly = { working = true }
            if not atDojoNow() then
                if not moveToTarget(DOJO, 12, teamId, workingOnly) then return end
            end

            local snapNow = SharedInventoryService:GetSnapshot()
            local ownBlue = hasBlue(snapNow)
            local reqKey = tostring(teamId) .. ":" .. tostring(team.generation or 1)
            if not ownBlue and questRequestedTeamKey ~= reqKey then
                publish("WORKING", "working", "ĐANG LÀM", "Đang chạy Blue cùng " .. partnerLabel .. ".")
                local okReq = invokeDragonQuest("RequestQuest")
                if okReq then questRequestedTeamKey = reqKey end
                if not waitStep(STEP_DELAY, teamId) then return end
            else
                publish("WORKING", "working", ownBlue and "GIÚP BẠN" or "ĐANG LÀM",
                    ownBlue and ("Đã có Blue; hỗ trợ " .. partnerLabel .. " tới khi đóng team.")
                        or ("Đang chạy Blue cùng " .. partnerLabel .. "."))
            end

            -- 1) Random Fruit (0.5s) — lỗi/cooldown bỏ qua, không ngắt vòng.
            invokeRandomFruit()
            if not waitStep(STEP_DELAY, teamId) then return end

            -- 2) Drop Fruit tại Dojo (0.5s)
            if not atDojoNow() then
                if not moveToTarget(DOJO, 12, teamId, workingOnly) then return end
            end
            if not dropBackpackFruits(teamId) then return end
            if not waitStep(STEP_DELAY, teamId) then return end

            -- 3) Nhặt Fruit <= 130 stud quanh Dojo (0.5s)
            if not pickupNearbyFruits(teamId) then return end
            if not waitStep(STEP_DELAY, teamId) then return end

            -- 4) Claim & Kiểm kho (0.5s)
            snapNow = SharedInventoryService:GetSnapshot()
            if not hasBlue(snapNow) then
                if not atDojoNow() then
                    if not moveToTarget(DOJO, 12, teamId, workingOnly) then return end
                end
                if isAlive() and running and activeTeam and activeTeam.teamId == teamId and activeTeam.stage == "working" and actorAlive() then
                    invokeDragonQuest("ClaimQuest")
                end
                local afterSnap = SharedInventoryService:GetSnapshot()
                if hasBlue(afterSnap) then
                    forceHeartbeat = true
                end
            else
                forceHeartbeat = true
            end
            waitStep(STEP_DELAY, teamId)
        end
    end

    local api = {}
    function api:Start()
        if running or destroyed then return end
        running = true
        heartbeatAlive = true
        task.spawn(function()
            while isAlive() and running do
                if shouldRunNow() then
                    local now = tick()
                    if forceHeartbeat or now >= nextHeartbeatAt then
                        forceHeartbeat = false
                        nextHeartbeatAt = now + HEARTBEAT_INTERVAL
                        pcall(sendHeartbeat)
                    end
                else
                    nextHeartbeatAt = 0
                end
                task.wait(0.25)
            end
            heartbeatAlive = false
        end)
        workerAlive = true
        task.spawn(function()
            while isAlive() and running do
                local team = activeTeam
                if team and shouldRunNow() then
                    actionActive = true
                    local ok, err = pcall(runTeamStep, team)
                    actionActive = false
                    if not ok and isAlive() and running then
                        cancelOwnMovement()
                        publish("RETRY_WAIT", "wait", "THỬ LẠI", "Lỗi vòng lặp Blue: " .. utf8Prefix(tostring(err), 90))
                        task.wait(0.8)
                    end
                else
                    task.wait(0.3)
                end
            end
            cancelOwnMovement()
            actionActive = false
            workerAlive = false
        end)
    end
    function api:GetSnapshot() return snapshotState end
    function api:Busy()
        local owner, moving = MainMovement.currentOwner()
        return activeTeam ~= nil or actionActive or remoteInFlight or (moving and owner == OWNER)
    end
    function api:HasPending()
        return self:Busy() or httpPending or heartbeatAlive or workerAlive
    end
    function api:PauseActor(_character)
        questRequestedTeamKey = nil
        cancelOwnMovement()
    end
    function api:Retry()
        if destroyed then return false end
        blockedReason = nil
        forceHeartbeat = true
        nextHeartbeatAt = 0
        publish("RETRY", "wait", "THỬ LẠI", "Đang kết nối lại server Blue cục bộ.")
        return true
    end
    function api:Destroy()
        if destroyed then return end
        destroyed = true
        running = false
        activeTeam = nil
        cancelOwnMovement()
    end
    return table.freeze(api)
end

-- [09R] RED P4T1 — SCOPED SERVICE (P4T1 SEA LOGIC + DOJO ADAPTER)
local function createRedLocalService(Host)
    local Host = Host or {}
    local OWNER = "RedP4T1"
    local RED_ITEM = "Dojo Belt (Red)"
    local redAdmitted = false
    local destroyed, running, workerAlive = false, false, false
    local phase = "DOJO_CHECK"
    local enableWatchers, disableWatchers
    local function hasRed(snapshot)
        return type(snapshot) == "table" and snapshot.valid == true and type(snapshot.byName) == "table"
            and (snapshot.byName[RED_ITEM] or 0) > 0
    end
    local function redGate()
        if not redAdmitted then return false end
        if Host.routeActive then
            local ok, value = pcall(Host.routeActive)
            if not ok or value ~= true then return false end
        end
        return true
    end
    local MainMovement = Movement
    local MainSubmergedExit = SubmergedExit
    local Players = game:GetService("Players")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local RunService = game:GetService("RunService")
    local TweenService = game:GetService("TweenService")
    local CollectionService = game:GetService("CollectionService")

    local Player = player
    if not Player then return table.freeze({}) end
    local PlayerGui = playerGui

    local CONFIG = {
        -- Sea / Boat
        BoatType = "PirateBrigade",
        BoatShop = CFrame.new(-16204.0810546875, 9.0863618850708, 479.2259521484375),
        SeaTarget = Vector3.new(-32975.9921875, 0, 25963.7109375),
        RoughSeaOffset = 7000,       -- 0 <-> 7000 giống 3nnrealmain.lua
        RoughSeaRadius = 3000,       -- bán kính dò Rough Sea giống 3nnrealmain.lua
        PatrolDwellSeconds = 15,     -- đứng chờ 15s tại mỗi điểm biển trước khi đổi làn Z (0 <-> +7000)
        NearbyBoatRadius = 4000,     -- tàu owned xa hơn 4000 studs -> về Tiki mua mới
        DockSafeRadius = 700,        -- không bật sky-dodge khi tàu còn ngay bến Tiki

        -- Terrorshark & Sea Mobs (giống 3nnrealmain.lua + yêu cầu 900 studs cho Terrorshark, đánh hết Shark/Piranha/Fish Crew Member, bỏ qua thuyền địch)
        TerrorsharkRadius = 900,     -- chỉ bắt Terrorshark sống trong workspace.Enemies cách <= 900 studs
        TerrorsharkHoverY = 52,      -- vị trí đánh thường; khi player HP <= 3000 sẽ chuyển lên TerrorHealHoverY
        TerrorHealTriggerHP = 3000,
        TerrorHealResumeHP = 6000,
        TerrorHealHoverY = 2000,
        TerrorSkillNoDodgeMinHP = 6501, -- HP >= 6501: đánh liên tục, không ngắt để né skill
        TerrorSkillEffectRadius = 20,
        TerrorSkillDodgeY = 510,
        TerrorSkillDodgeSpeed = 500,
        TerrorSkillDodgeMaxSeconds = 2,
        TerrorSkillEffects = { SharkSplash = true, ChargeUp = true },
        SeaMobRadius = 500,          -- bán kính bắt Shark / Piranha / Fish Crew Member
        SeaMobHoverY = 20,           -- Y + 20 giống TeleportSeaEvents của 3nnrealmain.lua cho mob biển thường
        CombatRange = 70,            -- < 70 studs giống ClickM1(y, true) của 3nn / Banana.lua
        ToolName = "Dragon Talon",
        AutoBuso = true,
        BusoGap = 3,
        AttackGap = 0.08,
        BringMobs = true,
        BringRadius = 350,
        BringLimit = 16,
        BringInterval = 0.35,
        BringSpacing = 0,
        FreezeMobs = true,
        SimulationRadius = math.huge,
        AttackBatchSize = 2,
        NoDamageSeconds = 12,
        StopAfterKillCount = 0,      -- 0 = chạy liên tục để test; đặt 1 nếu muốn dừng sau khi hạ 1 Terrorshark

        -- Sky Dodge cho SeaBeast1 và enemy/raid ship; Shark/Piranha/Fish Crew Member vẫn đánh
        HazardDodgeRadius = 2000,    -- khoảng cách NGANG (XZ) < 2000 studs (tránh lỗi 3D Y=2500 > 2000)
        SkyDodgeHeight = 2500,       -- Y + 2500 giống BuyBoatAndTeleBoat của 3nnrealmain.lua
        SkyDodgeMinSeconds = 12,     -- giữ tối thiểu 12 giây
        SkyDodgeClearHold = 2.0,     -- phải sạch hazard liên tục 2s mới hạ xuống thuyền

        -- Movement / Boat physics (lấy từ BanChinhCanSua.txt; character tween dùng chung Movement host)
        FollowSeconds = 0.08,
        ShipSpeed = 250,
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
        BoardSeconds = 8,
        BuyGap = 15,
        SpawnSeconds = 15,
        RemoteTimeout = 15,
    }

    local SEA3_PLACES = { [7449423635] = true, [100117331123089] = true }
    local SUBMERGED_CENTER = Vector3.new(11538.599609375, -2154.7021484375, 9827.3125)
    local SUBMERGED_RADIUS = 3000
    local RAIN_IDLE_SIZE = Vector3.new(0.0010000000474974513, 0.0010000000474974513, 0.0010000000474974513)
    local SEA_MOB_TARGETS = { ["Shark"] = true, ["Piranha"] = true, ["Fish Crew Member"] = true }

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

    local function isSea3()
        if SEA3_PLACES[game.PlaceId] then return true end
        local wo = workspace:FindFirstChild("_WorldOrigin")
        local locs = wo and wo:FindFirstChild("Locations")
        return locs ~= nil and locs:FindFirstChild("Tiki Outpost") ~= nil
    end

    -- ============================================================================
    -- STATE & SHARED RPC FENCE
    -- ============================================================================
    local State = {
        destroyed = false,
        enabled = true,
        generation = 0,
        character = nil,
        humanoid = nil,
        root = nil,
        boat = nil,
        lease = nil,
        lockedTarget = nil,
        lockedTargets = {},
        terrorSkillDodge = nil,
        mobGroup = {
            originals = setmetatable({}, { __mode = "k" }),
            target = nil,
            lastAt = -math.huge,
            lastSimAt = -math.huge,
            lastSimOk = false,
        },
        seenTargets = setmetatable({}, { __mode = "k" }),
        obsoleteBoats = setmetatable({}, { __mode = "k" }),
        ignoredRoughSea = setmetatable({}, { __mode = "k" }),
        roughSeaOffset = 0,
        patrolWaitAt = nil,
        needsFreshBoat = false,
        kills = 0,
        mobKills = 0,
        dodges = 0,
        attacks = 0,
        lastBuyAt = -math.huge,
        lastBusoAt = -math.huge,
        lastAttackAt = 0,
        lastLoadAt = 0,
        buyLedger = nil,
        nativeJob = nil,
        remoteInFlight = false,
        permissionError = nil,
        cleanupError = nil,
        stage = "INIT",
        badge = "WAIT",
        detail = "Đang khởi động Red P4T1 scoped service...",
        connections = {},
        combatUtil = nil,
        flags = nil,
        sendHits = nil,
    }

    local Movement, SubmergedExit, Broker, Boat, Hazard, Event, Combat, Flow = {}, {}, {}, {}, {}, {}, {}, {}

    local function isPermissionError(value)
        if type(value) == "table" then
            for _, k in ipairs({ "Error", "Message", "Code", "Status" }) do
                if type(value[k]) == "string" and isPermissionError(value[k]) then return true end
            end
            return false
        end
        local lower = tostring(value or ""):lower()
        for _, term in ipairs({ "permission", "identity", "security", "access denied", "unauthorized", "forbidden", "capability" }) do
            if lower:find(term, 1, true) then return true end
        end
        return false
    end

    local function report(stage, badge, detail)
        State.stage = stage
        State.badge = badge
        State.detail = cleanText(detail, 180)
    end

    local function getCharacter()
        local char = Player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not char or not char:IsDescendantOf(workspace)
            or not hum or hum.Parent ~= char or hum.Health <= 0
            or not root or not root:IsA("BasePart") or root.Parent ~= char then
            return nil, nil, nil
        end
        return char, hum, root
    end

    local function isActive(run)
        if State.destroyed or not State.enabled or State.generation ~= run or not redGate()
            or State.permissionError or State.cleanupError then
            return false
        end
        local char, hum, root = getCharacter()
        return char ~= nil and char == State.character and hum == State.humanoid and root == State.root
    end

    local function sleepRun(run, seconds)
        local deadline = os.clock() + math.max(0, seconds)
        while isActive(run) and os.clock() < deadline do
            if hasRed(SharedInventoryService:GetSnapshot()) then return false end
            task.wait(math.min(0.1, math.max(0, deadline - os.clock())))
        end
        return isActive(run) and not hasRed(SharedInventoryService:GetSnapshot())
    end

    local function latchPermission(err)
        if not isPermissionError(err) then return false end
        State.permissionError = State.permissionError or cleanText(err, 120)
        State.enabled = false
        State.generation = State.generation + 1
        if disableWatchers then disableWatchers() end
        if Movement.cancel then Movement.cancel() end
        if Boat.release then Boat.release("permission") end
        State.boat = nil
        redAdmitted = false
        if Combat and type(Combat.releaseGroup) == "function" then pcall(Combat.releaseGroup) end
        report("BLOCKED", "BLOCKED", "Permission error: " .. State.permissionError)
        return true
    end

    local function isGameLocked(instance)
        if not instance then return true, "missing" end
        if instance:FindFirstChild("AntiMover") then return true, "AntiMover" end
        local ok, tagged = pcall(function() return CollectionService:HasTag(instance, "Teleporting") end)
        if not ok then
            latchPermission(tagged)
            return true, cleanText(tagged, 80)
        end
        if tagged then return true, "Teleporting" end
        return false, nil
    end

    -- ============================================================================
    -- RPC BROKER (SINGLE FLIGHT, NEVER FAKE-CANCEL REAL INVOKE)
    -- ============================================================================
    function Broker.dispatch(run, remoteKind, args, guard, stage, ledger)
        if State.nativeJob and not State.nativeJob.done then return nil, "RPC_PENDING" end
        if State.remoteInFlight or remoteInFlight or busoBusy then return nil, "RPC_BUSY" end
        local retained, retainedReason = retainedHostPending()
        if retained then return nil, retainedReason end
        if not isActive(run) then return nil, "CANCELLED" end
        local job = {
            at = os.clock(), done = false, dispatched = false, stage = stage,
            actor = State.character, ok = false, result = nil, code = nil, returnedAt = nil,
        }
        State.nativeJob = job
        task.spawn(function()
            local prepOk, prepErr = pcall(function()
                if not isActive(run) or (guard and not guard()) then job.code = "PRECONDITION_LOST"; return end
                local rf
                if remoteKind == "CommF_" then
                    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
                    rf = remotes and remotes:FindFirstChild("CommF_")
                elseif remoteKind == "Submarine" then
                    local modules = ReplicatedStorage:FindFirstChild("Modules")
                    local net = modules and modules:FindFirstChild("Net")
                    rf = net and net:FindFirstChild("RF/SubmarineTransportation")
                elseif remoteKind == "Dojo" then
                    local modules = ReplicatedStorage:FindFirstChild("Modules")
                    local net = modules and modules:FindFirstChild("Net")
                    rf = net and net:FindFirstChild("RF/InteractDragonQuest")
                end
                if not rf or not rf:IsA("RemoteFunction") then job.code = "REMOTE_MISSING"; return end
                local char = getCharacter()
                local lockedNow, whyLock = isGameLocked(char)
                if lockedNow then job.code = "LOCKED_" .. tostring(whyLock); return end
                if not isActive(run) or State.permissionError or State.remoteInFlight or remoteInFlight or busoBusy or (guard and not guard()) then
                    job.code = "PRECONDITION_LOST"; return
                end
                if ledger then
                    if ledger.issued then job.code = "ALREADY_ISSUED"; return end
                    ledger.issued, ledger.result, ledger.actor, ledger.sentAt = true, nil, State.character, os.clock()
                end
                job.dispatched = true
                State.remoteInFlight = true
                remoteInFlight = true
                if stage == "BUY_RPC" then State.lastBuyAt = os.clock() end
                local ok, result = pcall(function() return rf:InvokeServer(table.unpack(args, 1, args.n)) end)
                remoteInFlight = false
                State.remoteInFlight = false
                job.ok, job.result, job.returnedAt = ok, result, os.clock()
                latchPermission(result)
                if ledger then
                    ledger.returnedAt = job.returnedAt
                    if ok and result == false then
                        ledger.result = false
                    elseif ok and result ~= nil and not (type(result) == "table" and result.Error) then
                        ledger.result = true
                    end
                end
            end)
            if not prepOk then
                job.ok, job.result, job.code = false, prepErr, "PREPARE_ERROR"
                latchPermission(prepErr)
            end
            job.done = true
        end)
        return job
    end

    function Broker.await(run, job)
        if not job then return false, "RPC_BUSY" end
        while isActive(run) and not job.done do
            if os.clock() - job.at >= CONFIG.RemoteTimeout then
                report("RPC_WAIT", "WAIT", job.stage .. " đang chờ server phản hồi thật...")
            end
            task.wait(0.1)
        end
        if not job.done then return false, "RPC_PENDING" end
        if State.permissionError then return false, "E_PERMISSION" end
        if not job.dispatched then return false, job.code or "NOT_DISPATCHED" end
        if not job.ok then return false, "RPC_ERROR: " .. cleanText(job.result, 80) end
        if job.result == false then return false, false end
        return true, job.result
    end
    -- P4T1 character/transit adapter: retain the shared Kaitun Movement and HostDrain SubmergedExit.
    local function detached(char, hum, root, previousSeat)
        if not char or not hum or not root or hum.Health <= 0 or hum.SeatPart ~= nil or hum.Sit then
            return false, "Actor chưa nhả ghế"
        end
        if previousSeat and previousSeat.Parent and previousSeat.Occupant == hum then
            return false, "Ghế vẫn giữ Occupant"
        end
        local assembly = root.AssemblyRootPart
        if not assembly or not assembly:IsDescendantOf(char) then return false, "Root ngoài assembly" end
        if previousSeat and previousSeat.Parent and previousSeat.AssemblyRootPart == assembly then
            return false, "Nhân vật còn chung assembly với ghế"
        end
        return true
    end
    function Movement.cancel()
        local owner, moving = MainMovement.currentOwner()
        if moving and owner == OWNER then MainMovement.cancel(OWNER) end
    end
    function Movement.isMoving()
        local owner, moving = MainMovement.currentOwner()
        return moving and owner == OWNER
    end
    function Movement.cancelHold(run)
        if MainMovement.cancelHold then MainMovement.cancelHold(OWNER) else Movement.cancel() end
    end
    function Movement.detached(char, hum, root, previousSeat)
        return detached(char, hum, root, previousSeat)
    end
    function Movement.leaveSeat(run, expectedSeat)
        if not isActive(run) then return false, "CANCELLED" end
        MainMovement.cancel(OWNER)
        local char, hum, root = getCharacter()
        if not char or char ~= State.character then return false, "CHARACTER_CHANGED" end
        local previousSeat = hum.SeatPart or expectedSeat
        if Boat.release then Boat.release("leave-seat") end
        local deadline, confirmedOnce, whyLast = os.clock() + 3, false, "chờ nhả ghế"
        repeat
            if not isActive(run) then return false, "CANCELLED" end
            local c, h, r = getCharacter()
            if c ~= char or h ~= hum or r ~= root then return false, "CHARACTER_CHANGED" end
            local ok, why = detached(c, h, r, previousSeat)
            if ok then
                if confirmedOnce then return true, previousSeat end
                confirmedOnce = true
            else
                confirmedOnce, whyLast = false, why
                local lockedNow, whyLock = isGameLocked(c)
                if lockedNow then return false, "LOCKED:" .. tostring(whyLock) end
                h.Sit = false
                h.Jump = true
            end
            if not sleepRun(run, 0.08) then return false, "CANCELLED" end
        until os.clock() >= deadline
        return false, whyLast
    end
    function Movement.topos(target, run, holdAtTarget, departedSeat, allowSubmerged, speedOverride)
        if not isActive(run) or typeof(target) ~= "CFrame" then return nil, "CANCELLED" end
        local char, hum, root = getCharacter()
        if not char or char ~= State.character then return nil, "CHARACTER_CHANGED" end
        if not holdAtTarget then
            local ok, why = detached(char, hum, root, departedSeat)
            if not ok then return nil, "UNEXPECTED_SEAT:" .. tostring(why) end
        end
        local permit = function() return isActive(run) end
        local started = MainMovement.topos(target, permit, OWNER, holdAtTarget == true, speedOverride)
        if not started then return nil, "SHARED_MOVEMENT_REJECTED" end
        return started
    end
    function Movement.followStep(run, target, departedSeat, speedOverride)
        if not isActive(run) then return false, "CANCELLED" end
        local char, hum, root = getCharacter()
        if not char or char ~= State.character then return false, "CHARACTER_CHANGED" end
        local ok, why = detached(char, hum, root, departedSeat)
        if not ok then return false, why end
        if MainMovement.followStep then
            local started, data = MainMovement.followStep(target, function() return isActive(run) end, OWNER, speedOverride)
            if not started then return false, data or "FOLLOW_START" end
            return true, data
        end
        local started = MainMovement.topos(target, function() return isActive(run) end, OWNER, true, speedOverride)
        return type(started) == "table", started
    end
    function Movement.waitFor(run, target, tolerance, stopWhen, allowSubmerged)
        if typeof(target) ~= "CFrame" then return false, "invalid-target" end
        if not isActive(run) then return false, "CANCELLED" end
        local _, hum, root = getCharacter()
        if hum and hum.SeatPart ~= nil then
            local left, whyLeft = Movement.leaveSeat(run, hum.SeatPart)
            if not left then return false, "unseat:" .. tostring(whyLeft) end
            _, hum, root = getCharacter()
        end
        if root and not MainSubmergedExit:NeedsExit(target)
            and (root.Position - target.Position).Magnitude <= (tolerance or 6) then
            return true, "arrived"
        end
        local stoppedByCaller = false
        local wrappedStop = stopWhen and function()
            if stopWhen() then stoppedByCaller = true; return true end
            return false
        end or nil
        local permit = function() return isActive(run) end
        local ok, reason = MainMovement.waitFor(target, nil, tolerance, wrappedStop, permit, OWNER)
        if ok then return true, "arrived" end
        if stoppedByCaller then return false, "stopped" end
        return false, reason or "SHARED_MOVEMENT_FAILED"
    end

    function SubmergedExit.ensureOutside(run)
        return MainSubmergedExit:EnsureOutside(function() return isActive(run) end, OWNER)
    end

    -- ============================================================================
    -- BOAT OWNERSHIP, BOARDING & WHOLE-BOAT PIVOTTO SAILING (250 studs/s)
    -- ============================================================================
    function Boat.ownerMatches(boat)
        local owner = boat and boat:FindFirstChild("Owner")
        if not owner or not owner:IsA("ValueBase") then return false end
        local value = owner.Value
        return value == Player or (type(value) == "string" and value == Player.Name)
    end

    function Boat.health(boat)
        -- Giống BanChinhCanSua.txt: trên Blox Fruits, boat.Humanoid thường là NumberValue/IntValue chứ không phải Humanoid Instance.
        local source = boat and boat:FindFirstChild("Humanoid")
        if source and source:IsA("Humanoid") then
            local v = source.Health
            if v == v and v < math.huge then return v end
        end
        if not source or not (source:IsA("NumberValue") or source:IsA("IntValue")) then
            source = boat and boat:FindFirstChild("Health")
        end
        if source and (source:IsA("NumberValue") or source:IsA("IntValue")) then
            local v = source.Value
            if v == v and math.abs(v) < math.huge then return v end
        end
        return nil
    end

    function Boat.seat(boat)
        if not boat then return nil end
        local seat = boat:FindFirstChild("VehicleSeat")
        if seat and seat:IsA("VehicleSeat") then return seat end
        return boat:FindFirstChildWhichIsA("VehicleSeat", true)
    end

    function Boat.ownedSet()
        local set = {}
        local folder = workspace:FindFirstChild("Boats")
        if folder then
            for _, model in ipairs(folder:GetChildren()) do
                if model:IsA("Model") and Boat.ownerMatches(model) then set[model] = true end
            end
        end
        return set
    end

    function Boat.isAliveOwned(boat)
        if not boat or not boat.Parent or State.obsoleteBoats[boat] or not Boat.ownerMatches(boat) then return false end
        local hp, seat = Boat.health(boat), Boat.seat(boat)
        return hp ~= nil and hp > 0 and seat ~= nil and seat.Parent ~= nil and seat:IsDescendantOf(boat)
    end

    function Boat.find(maxRadius)
        local folder = workspace:FindFirstChild("Boats")
        if not folder then return nil end
        local _, hum, root = getCharacter()
        local limit = maxRadius or CONFIG.NearbyBoatRadius
        local best, bestDist = nil, math.huge
        for _, model in ipairs(folder:GetChildren()) do
            if Boat.isAliveOwned(model) then
                local seat = Boat.seat(model)
                if seat and (seat.Occupant == nil or seat.Occupant == hum) then
                    if hum and hum.SeatPart == seat then return model end
                    local d = root and flatDistance(root.Position, seat.Position) or math.huge
                    if d <= limit and d < bestDist then
                        best, bestDist = model, d
                    end
                end
            end
        end
        return best
    end

    function Boat.retireIfLost(boat)
        if not boat then return end
        if not Boat.isAliveOwned(boat) then
            State.obsoleteBoats[boat] = true
            if State.boat == boat then State.boat = nil end
            if State.buyLedger and State.buyLedger.observed == boat then State.buyLedger = nil end
        end
    end

    function Boat.validLease()
        local lease = State.lease
        if not lease then return false, "chưa có lease" end
        if not Boat.isAliveOwned(lease.boat) then return false, "thuyền mất/hỏng" end
        if not lease.seat.Parent or not lease.seat:IsDescendantOf(lease.boat) then return false, "mất ghế" end
        local char, hum = getCharacter()
        if char ~= State.character or hum ~= lease.hum then return false, "nhân vật đổi" end
        if not hum.Sit or hum.SeatPart ~= lease.seat or lease.seat.Occupant ~= hum then return false, "rời ghế" end
        return true
    end

    do
        local activeShip = nil

        local function ownedAssembly(data, root)
            return root and (root:IsDescendantOf(data.boat) or root:IsDescendantOf(data.character))
        end

        local function validateShip(data)
            local char, hum, root = getCharacter()
            if char ~= data.character or hum ~= data.hum or root ~= data.root then return false, "nhân vật đổi/chết" end
            if not Boat.isAliveOwned(data.boat) then return false, "thuyền vỡ/mất owner" end
            if not data.seat.Parent or not data.seat:IsDescendantOf(data.boat) then return false, "mất ghế" end
            if not hum.Sit or hum.SeatPart ~= data.seat or data.seat.Occupant ~= hum then return false, "mất ghế local" end
            local cLock, cWhy = isGameLocked(char)
            if cLock then return false, "lock:" .. tostring(cWhy) end
            local bLock, bWhy = isGameLocked(data.boat)
            if bLock then return false, "boat-lock:" .. tostring(bWhy) end
            for _, seat in ipairs(data.boat:GetDescendants()) do
                if (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and seat.Occupant and seat.Occupant ~= hum then
                    return false, "có người khác trên thuyền"
                end
            end
            return true
        end

        local function restorePart(data, part)
            local orig = data.collisions[part]
            if orig == nil then return true end
            local ok, err = pcall(function() part.CanCollide = orig end)
            if ok then
                data.collisions[part] = nil
                data.parts[part] = nil
            else
                data.cleanupError = data.cleanupError or cleanText(err, 80)
                latchPermission(err)
            end
            return ok
        end

        local function restoreAll(data)
            local ok = true
            for part in pairs(data.collisions) do
                if not restorePart(data, part) then ok = false end
            end
            return ok
        end

        local function trackPart(data, part, scope)
            if not part:IsA("BasePart") or data.phase == "release" or data.finished then return end
            if data.collisions[part] == nil then
                if data.tracked >= CONFIG.MaxTrackedParts then error("MaxTrackedParts", 0) end
                data.collisions[part] = part.CanCollide
                data.tracked = data.tracked + 1
                if scope == "boat" then data.parts[part] = true end
            end
            local noclip = (scope == "boat" and CONFIG.ShipNoclip) or (scope == "character" and CONFIG.NoclipDuringTween)
            if noclip and part.CanCollide then part.CanCollide = false end
        end

        local function zeroAssemblies(data)
            if not CONFIG.ZeroOwnedAssemblyVelocity then return true end
            local roots = {}
            for part in pairs(data.parts) do
                if part.Parent then
                    local r = part.AssemblyRootPart
                    if r then
                        if not ownedAssembly(data, r) then return false, "external-assembly" end
                        roots[r] = true
                    end
                end
            end
            for r in pairs(roots) do
                if r.Parent and not r.Anchored then
                    r.AssemblyLinearVelocity = Vector3.zero
                    r.AssemblyAngularVelocity = Vector3.zero
                end
            end
            return true
        end

        local function cleanupShip(data, outcome)
            if not data or data.finished then return end
            data.finished = outcome or "cancelled"
            if activeShip == data then activeShip = nil end
            local clean = true
            local function attempt(cb)
                local ok, err = pcall(cb)
                if not ok then
                    clean = false
                    data.cleanupError = data.cleanupError or cleanText(err, 80)
                    latchPermission(err)
                end
            end
            for _, conn in ipairs(data.connections) do attempt(function() conn:Disconnect() end) end
            if data.tween then
                attempt(function() data.tween:Cancel() end)
                attempt(function() data.tween:Destroy() end)
            end
            if data.proxy then attempt(function() data.proxy:Destroy() end) end
            if not restoreAll(data) then clean = false end
            if data.boat.Parent and data.seat.Parent and Boat.ownerMatches(data.boat) and data.seat.Occupant == data.hum then
                attempt(function() data.seat.Throttle = 0; data.seat.Steer = 0 end)
            end
            if not clean then
                State.cleanupError = data.cleanupError or "Whole boat cleanup failed"
            end
        end

        function Boat.cancelWhole(reason)
            cleanupShip(activeShip, reason or "cancelled")
        end

        function Boat.release(reason)
            Boat.cancelWhole(reason or "released")
            local lease = State.lease
            if lease and lease.seat.Parent and lease.boat.Parent and Boat.ownerMatches(lease.boat) then
                pcall(function() lease.seat.Throttle = 0; lease.seat.Steer = 0 end)
            end
            State.lease = nil
        end

        function Boat.resetNavigation()
            Boat.cancelWhole("retargeted")
            if State.lease then State.lease.nav = nil end
        end

        function Boat.board(run, boat, abortWhen)
            local function healthy(value) return type(value) == "number" and value == value and value > 0 and value < math.huge end
            if not isActive(run) then return false, "CANCELLED" end
            if not boat or not boat.Parent or State.obsoleteBoats[boat] or not Boat.ownerMatches(boat) then
                return false, "BOAT_INVALID"
            end
            local seat, hp = Boat.seat(boat), Boat.health(boat)
            if not seat or not seat:IsDescendantOf(boat) or not healthy(hp) then return false, "BOAT_HP_OR_SEAT" end
            local char, hum, root = getCharacter()
            if char ~= State.character or not hum or not root then return false, "CHAR_CHANGED" end
            local boardHum, boardRoot = hum, root
            if seat.Occupant and seat.Occupant ~= hum then return false, "SEAT_OCCUPIED" end
            if not (hum.Sit and hum.SeatPart == seat and seat.Occupant == hum) then
                report("BOARD_BOAT", "WORKING", "Đang lên đúng VehicleSeat của " .. cleanText(boat.Name, 50) .. "...")
                local moved, why = Movement.waitFor(run, seat.CFrame * CFrame.new(0, 2, 0), 5, abortWhen, false)
                if not moved then return false, "MOVE_SEAT:" .. tostring(why) end
                local deadline, nextSitAt = os.clock() + 10, 0
                repeat
                    if not isActive(run) then return false, "CANCELLED" end
                    if abortWhen and abortWhen() then return false, "MOVE_SEAT:stopped" end
                    char, hum, root = getCharacter()
                    if char ~= State.character or hum ~= boardHum or root ~= boardRoot then return false, "CHAR_CHANGED" end
                    hp = Boat.health(boat)
                    if not boat.Parent or not seat.Parent or not seat:IsDescendantOf(boat) or Boat.seat(boat) ~= seat
                        or not Boat.ownerMatches(boat) or not healthy(hp) then
                        return false, "BOAT_LOST"
                    end
                    if seat.Occupant and seat.Occupant ~= hum then return false, "SEAT_OCCUPIED" end
                    if hum.Sit and hum.SeatPart == seat and seat.Occupant == hum then break end
                    if (root.Position - seat.Position).Magnitude > 10 then return false, "SEAT_DRIFT" end
                    if os.clock() >= nextSitAt then
                        local lockedNow, whyLock = isGameLocked(char)
                        if lockedNow then return false, "LOCKED:" .. tostring(whyLock) end
                        local okSit, errSit = pcall(function() seat:Sit(hum) end)
                        if not okSit then return false, "SIT_ERR:" .. tostring(errSit) end
                        nextSitAt = os.clock() + 0.7
                    end
                    if not sleepRun(run, 0.2) then return false, "CANCELLED" end
                until os.clock() >= deadline
            end
            if not isActive(run) then return false, "CANCELLED" end
            char, hum, root = getCharacter()
            hp = Boat.health(boat)
            if char ~= State.character or hum ~= boardHum or root ~= boardRoot then return false, "CHAR_CHANGED" end
            if not boat.Parent or not seat.Parent or not seat:IsDescendantOf(boat) or Boat.seat(boat) ~= seat
                or not Boat.ownerMatches(boat) or not healthy(hp) then
                return false, "BOAT_INVALID"
            end
            if not hum.Sit or hum.SeatPart ~= seat or seat.Occupant ~= hum then
                return false, "SEAT_NOT_CONFIRMED"
            end
            State.lease = { boat = boat, seat = seat, hum = hum, nav = nil }
            local valid, reason = Boat.validLease()
            if not valid then Boat.release("board-fail"); return false, reason end
            return true
        end

        local function beginWhole(run, boat, routeTarget)
            if not isActive(run) or Movement.isMoving() then return nil, "MOVE_BUSY" end
            local char, hum, root = getCharacter()
            local seat = Boat.seat(boat)
            if not char or char ~= State.character or not seat then return nil, "NO_SEAT" end
            local start = boat:GetPivot()
            local flat = Vector3.new(routeTarget.X - seat.Position.X, 0, routeTarget.Z - seat.Position.Z)
            if flat.Magnitude < 1 then flat = Vector3.new(seat.CFrame.LookVector.X, 0, seat.CFrame.LookVector.Z) end
            if flat.Magnitude < 0.01 then return nil, "NO_DIR" end

            local dir = flat.Unit
            local rotation = start - start.Position
            local seatLocal = start:ToObjectSpace(seat.CFrame)
            if CONFIG.FaceTravelDirection then
                local seatRot = seatLocal - seatLocal.Position
                rotation = CFrame.lookAt(Vector3.zero, dir) * seatRot:Inverse()
            end
            local rotatedOffset = rotation:VectorToWorldSpace(seatLocal.Position)
            local target = CFrame.new(routeTarget.X - rotatedOffset.X, start.Position.Y, routeTarget.Z - rotatedOffset.Z) * rotation
            local dist = (target.Position - start.Position).Magnitude
            local duration = dist / CONFIG.ShipSpeed
            if duration <= 0 or duration > CONFIG.ShipMaxSeconds then return nil, "ROUTE_DURATION_CAP" end

            local data = {
                run = run, at = os.clock(), phase = "travel", boat = boat, seat = seat, hum = hum,
                character = char, root = root, startPivot = start, target = target, lastApplied = start,
                routeTarget = routeTarget, connections = {}, collisions = {}, parts = {}, tracked = 0,
            }
            local valid, why = validateShip(data)
            if not valid then return nil, why end
            activeShip = data

            local function abortShip(outcome, text)
                data.error = cleanText(text, 80)
                latchPermission(text)
                cleanupShip(data, outcome)
            end

            local function step()
                if activeShip ~= data or data.finished then return end
                if not isActive(run) then cleanupShip(data, "cancelled"); return end
                local okValid, whyValid = validateShip(data)
                if not okValid then abortShip("lease-lost", whyValid); return end
                local now = os.clock()
                local observed = boat:GetPivot()
                if data.phase == "release" then
                    if (observed.Position - target.Position).Magnitude > CONFIG.ReleaseTolerance then
                        abortShip("release-fail", "tàu lệch khi nhả"); return
                    end
                    if now - data.releaseAt >= CONFIG.ReleaseSeconds then cleanupShip(data, "arrived-local") end
                    return
                end
                if (observed.Position - data.lastApplied.Position).Magnitude > CONFIG.CorrectionDistance then
                    abortShip("correction", "tàu bị kéo lệch"); return
                end
                if (root.Position - seat.Position).Magnitude > CONFIG.SeatCharacterTolerance then
                    abortShip("seat-gap", "nhân vật lệch khỏi ghế"); return
                end
                for part in pairs(data.collisions) do
                    if part:IsDescendantOf(boat) or part:IsDescendantOf(char) then
                        if part.CanCollide then part.CanCollide = false end
                    elseif not restorePart(data, part) then
                        abortShip("cleanup-error", "restore part fail"); return
                    end
                end
                local nextPivot = data.proxy.Value
                boat:PivotTo(nextPivot)
                data.lastApplied = nextPivot
                local zeroOk, zeroWhy = zeroAssemblies(data)
                if not zeroOk then abortShip("external-assembly", zeroWhy); return end
                if (nextPivot.Position - target.Position).Magnitude <= 1.5 then
                    if data.tween then data.tween:Cancel() end
                    data.phase, data.releaseAt = "release", now
                    if not restoreAll(data) then abortShip("cleanup-error", "restore collision fail"); return end
                elseif now - data.at > duration + 10 then
                    abortShip("timeout", "ship tween timeout")
                end
            end

            local ok, err = pcall(function()
                seat.Throttle, seat.Steer = 0, 0
                for _, p in ipairs(boat:GetDescendants()) do trackPart(data, p, "boat") end
                for _, p in ipairs(char:GetDescendants()) do trackPart(data, p, "character") end
                local function watchModel(model, scope)
                    data.connections[#data.connections + 1] = model.DescendantAdded:Connect(function(part)
                        if activeShip ~= data or data.finished or data.phase == "release" then return end
                        local okAdd, errAdd = pcall(trackPart, data, part, scope)
                        if not okAdd then abortShip("part-error", errAdd) end
                    end)
                    data.connections[#data.connections + 1] = model.DescendantRemoving:Connect(function(part)
                        if data.collisions[part] ~= nil and not restorePart(data, part) then
                            abortShip("cleanup-error", "restore removed part fail")
                        end
                    end)
                end
                watchModel(boat, "boat")
                watchModel(char, "character")
                local proxy = Instance.new("CFrameValue")
                data.proxy, proxy.Value = proxy, start
                data.tween = TweenService:Create(proxy, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Value = target })
                data.connections[#data.connections + 1] = RunService.PreSimulation:Connect(function()
                    local stepped, stepErr = pcall(step)
                    if not stepped then abortShip("step-error", stepErr) end
                end)
                data.tween:Play()
            end)
            if not ok then abortShip("start-error", err) end
            return data
        end

        function Boat.driveStep(run, routeTarget, arriveTolerance)
            local valid, why = Boat.validLease()
            if not valid then return false, why end
            local lease = State.lease
            local flatTarget = Vector3.new(routeTarget.X, 0, routeTarget.Z)
            local dist = flatDistance(lease.seat.Position, flatTarget)
            local nav = lease.nav
            if nav and flatDistance(nav.routeTarget, flatTarget) > 5 then
                Boat.resetNavigation()
                nav = nil
            end
            if not nav then
                if dist <= (arriveTolerance or 150) then return true, "ARRIVED" end
                local errWhy
                nav, errWhy = beginWhole(run, lease.boat, flatTarget)
                if not nav then return false, errWhy end
                lease.nav = nav
            end
            if nav.finished then
                lease.nav = nil
                if nav.finished == "arrived-local" then return true, "ARRIVED" end
                return false, nav.error or nav.finished
            end
            return nil, dist
        end
    end

    -- ============================================================================
    -- ROUGH SEA DETECTION (3nnrealmain.lua: 0 <-> 7000)
    -- ============================================================================
    local function detectRoughSea()
        local _, _, root = getCharacter()
        if not root then return nil end
        local wo = workspace:FindFirstChild("_WorldOrigin")
        if not wo then return nil end
        local rain = wo:FindFirstChild("RainEmitterPart")
        if rain and rain:IsA("BasePart") and (rain.Size - RAIN_IDLE_SIZE).Magnitude <= 1e-4 then
            return nil
        end
        local locs = wo:FindFirstChild("Locations")
        if not locs then return nil end
        for _, loc in ipairs(locs:GetChildren()) do
            if loc.Name == "Rough Sea" and loc:IsA("BasePart") and not State.ignoredRoughSea[loc] then
                if flatDistance(root.Position, loc.Position) <= CONFIG.RoughSeaRadius then
                    return loc
                end
            end
        end
        return nil
    end

    -- ============================================================================
    -- HAZARD DETECTION (SEA BEAST / ENEMY SHIP / SHARK / PIRANHA — XZ < 2000)
    -- ============================================================================
    local function parseHealthBBG(model)
        local bbg = model:FindFirstChild("HealthBBG")
        local frame = bbg and bbg:FindFirstChild("Frame")
        local label = frame and frame:FindFirstChild("TextLabel")
        if label and label:IsA("TextLabel") then
            local firstNum = tostring(label.Text or ""):match("^%s*([%d,]+)")
            if firstNum then
                local n = tonumber((firstNum:gsub(",", "")))
                if n then return n end
            end
        end
        return nil
    end

    local function seaBeastAlive(model)
        if not model or not model.Parent then return false, nil end
        local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
        if not root or not root:IsA("BasePart") then return false, nil end
        local hum = model:FindFirstChildOfClass("Humanoid")
        if hum then return hum.Health > 0, root end
        local hpVal = model:FindFirstChild("Health")
        if hpVal and (hpVal:IsA("NumberValue") or hpVal:IsA("IntValue")) then return hpVal.Value > 0, root end
        local bbgHp = parseHealthBBG(model)
        if bbgHp ~= nil then return bbgHp > 0, root end
        -- Đang spawn chưa kịp tạo HealthBBG -> vẫn coi là sống để không lao xuống đầu Sea Beast.
        return true, root
    end

    function Hazard.hasSeaBeast(anchorPos)
        if not anchorPos then return nil end
        local folder = workspace:FindFirstChild("SeaBeasts")
        if not folder then return nil end
        for _, model in ipairs(folder:GetChildren()) do
            if model:IsA("Model") then
                local alive, root = seaBeastAlive(model)
                if alive and root and flatDistance(anchorPos, root.Position) < CONFIG.HazardDodgeRadius then
                    return { kind = "SeaBeast", name = model.Name, model = model, root = root, dist = flatDistance(anchorPos, root.Position) }
                end
            end
        end
        return nil
    end

    function Hazard.hasEnemyShip(anchorPos)
        if not anchorPos then return nil end
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies then return nil end
        for _, model in ipairs(enemies:GetChildren()) do
            if model:IsA("Model") then
                local engine = model:FindFirstChild("Engine")
                local hpValue = model:FindFirstChild("Health")
                if engine and engine:IsA("BasePart") and hpValue
                    and (hpValue:IsA("NumberValue") or hpValue:IsA("IntValue")) then
                    local hp = hpValue.Value
                    if hp == hp and math.abs(hp) < math.huge and hp > 0 then
                        local distance = flatDistance(anchorPos, engine.Position)
                        if distance < CONFIG.HazardDodgeRadius then
                            return {
                                kind = "EnemyShip",
                                name = model.Name,
                                model = model,
                                root = engine,
                                dist = distance,
                            }
                        end
                    end
                end
            end
        end
        return nil
    end

    function Hazard.detect(anchorPos)
        if not anchorPos then return nil end
        local seaBeast = Hazard.hasSeaBeast(anchorPos)
        if seaBeast then return seaBeast end
        return Hazard.hasEnemyShip(anchorPos)
    end

    -- ============================================================================
    -- SEA TARGETS: TERRORSHARK (<= 900, Y+52; low player HP -> Y+110) + SHARK / PIRANHA / FISH CREW (<= 500, Y+20)
    -- Bỏ qua toàn bộ thuyền địch (Engine + Health).
    -- ============================================================================
    function Event.readTarget(model)
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies or not model or model.Parent ~= enemies or not model:IsA("Model")
            or Players:GetPlayerFromCharacter(model) then
            return nil
        end
        -- Bỏ qua toàn bộ thuyền địch (có Engine)
        if model:FindFirstChild("Engine") then return nil end
        local stripped = model.Name:gsub("%s*%[[^%]]+%]$", "")
        local isTerror = (stripped == "Terrorshark")
        if not isTerror and not SEA_MOB_TARGETS[stripped] then return nil end
        local hum = model:FindFirstChildOfClass("Humanoid")
        local root = model:FindFirstChild("HumanoidRootPart")
        if not hum or hum.Parent ~= model or not root or not root:IsA("BasePart") or root.Parent ~= model then
            return nil
        end
        local hp = hum.Health
        if hp ~= hp or math.abs(hp) == math.huge then return nil end
        return { model = model, name = stripped, isTerror = isTerror, root = root, hum = hum, hp = hp }
    end

    function Event.current(target)
        if not target then return nil end
        local now = Event.readTarget(target.model)
        if not now or now.root ~= target.root or now.hum ~= target.hum then return nil end
        return now
    end

    function Event.findTerrorshark(origin)
        if not origin then return nil end
        local locked = State.lockedTarget and Event.current(State.lockedTarget)
        if locked and locked.isTerror and locked.hp > 0
            and flatDistance(origin, locked.root.Position) <= CONFIG.TerrorsharkRadius then
            return State.lockedTarget
        end
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies then return nil end
        local best, bestDist = nil, math.huge
        for _, model in ipairs(enemies:GetChildren()) do
            if not State.seenTargets[model] then
                local sample = Event.readTarget(model)
                if sample and sample.isTerror and sample.hp > 0 then
                    local d = flatDistance(origin, sample.root.Position)
                    if d <= CONFIG.TerrorsharkRadius and d < bestDist then
                        best, bestDist = sample, d
                    end
                end
            end
        end
        return best
    end

    function Event.findSeaMob(origin)
        if not origin then return nil end
        local locked = State.lockedTarget and Event.current(State.lockedTarget)
        if locked and not locked.isTerror and locked.hp > 0
            and flatDistance(origin, locked.root.Position) <= CONFIG.SeaMobRadius then
            return State.lockedTarget
        end
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies then return nil end
        local best, bestDist = nil, math.huge
        for _, model in ipairs(enemies:GetChildren()) do
            if not State.seenTargets[model] then
                local sample = Event.readTarget(model)
                if sample and not sample.isTerror and sample.hp > 0 then
                    local d = flatDistance(origin, sample.root.Position)
                    if d <= CONFIG.SeaMobRadius and d < bestDist then
                        best, bestDist = sample, d
                    end
                end
            end
        end
        return best
    end

    function Event.equip(run)
        local char, hum = getCharacter()
        if char ~= State.character or not hum or not isActive(run) then return nil, "ACTOR_CHANGED" end
        local tool = char:FindFirstChild(CONFIG.ToolName)
        if tool and tool:IsA("Tool") then return tool end
        local backpack = Player:FindFirstChildOfClass("Backpack")
        local candidate = backpack and backpack:FindFirstChild(CONFIG.ToolName)
        if candidate and candidate:IsA("Tool") then
            pcall(function() hum:EquipTool(candidate) end)
            tool = char:FindFirstChild(CONFIG.ToolName)
            if tool and tool:IsA("Tool") then return tool end
            return nil, "EQUIP_PENDING"
        end
        return nil, "MISSING_" .. CONFIG.ToolName
    end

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

    function Event.findCombatTargets(anchor)
        local anchorCurrent = Event.current(anchor)
        if not anchorCurrent or anchorCurrent.hp <= 0 then return {} end
        local enemies = workspace:FindFirstChild("Enemies")
        if not enemies then return { anchorCurrent } end

        local radius = type(CONFIG.BringRadius) == "number" and CONFIG.BringRadius or 350
        local targets = {}
        for _, model in ipairs(enemies:GetChildren()) do
            if model == anchorCurrent.model or not State.seenTargets[model] then
                local sample = Event.readTarget(model)
                if sample and sample.hp > 0 and sample.isTerror == anchorCurrent.isTerror then
                    local distance = (sample.root.Position - anchorCurrent.root.Position).Magnitude
                    if model == anchorCurrent.model or distance <= radius then
                        sample.groupDistance = distance
                        targets[#targets + 1] = sample
                    end
                end
            end
        end
        table.sort(targets, function(a, b)
            if a.model == anchorCurrent.model then return true end
            if b.model == anchorCurrent.model then return false end
            return (a.groupDistance or math.huge) < (b.groupDistance or math.huge)
        end)
        return targets
    end

    local function bringMobs(targets, anchor)
        if not CONFIG.BringMobs or type(targets) ~= "table" or not anchor then
            releaseMobs()
            return 0
        end

        local _, _, playerRoot = getCharacter()
        local anchorCurrent = Event.current(anchor)
        if not playerRoot or not anchorCurrent or anchorCurrent.hp <= 0 then
            releaseMobs()
            return 0
        end
        local radius = type(CONFIG.BringRadius) == "number" and CONFIG.BringRadius or 350
        if (anchorCurrent.root.Position - playerRoot.Position).Magnitude > radius then
            releaseMobs()
            return 0
        end

        local simulationClaimed = ensureSimulationRadius()
        local group = State.mobGroup
        if group.target ~= anchorCurrent.model then
            releaseMobs()
            group.target = anchorCurrent.model
        end
        local now = os.clock()
        local interval = type(CONFIG.BringInterval) == "number" and CONFIG.BringInterval or 0.35
        if now - group.lastAt < interval then return 0 end
        group.lastAt = now

        local anchorPos = anchorCurrent.root.Position
        local selected = {}
        local grouped = 0
        if not anchorCurrent.root.Anchored and holdOwnedMob(anchorCurrent.model, anchorCurrent.root, simulationClaimed) then
            selected[anchorCurrent.model] = true
            grouped = 1
            pcall(function()
                anchorCurrent.root.AssemblyLinearVelocity = Vector3.zero
                anchorCurrent.root.AssemblyAngularVelocity = Vector3.zero
            end)
        end

        local candidates = {}
        for index, sample in ipairs(targets) do
            local current = Event.current(sample)
            if current and current.model ~= anchorCurrent.model and current.isTerror == anchorCurrent.isTerror
                and current.hp > 0 and not current.root.Anchored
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
            local item = candidates[i]
            local target = item.target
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

    function Combat.releaseGroup()
        releaseMobs()
        table.clear(State.lockedTargets)
        State.lockedTarget = nil
        State.terrorSkillDodge = nil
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

    function Combat.attack(run, target, tool, candidates)
        local current = Event.current(target)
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
            if type(sample) ~= "table" then return end
            local live = Event.current(sample)
            if not live or live.hp <= 0 or live.isTerror ~= current.isTerror then return end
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

        local firstPart, hitList
        hitList = {}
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

    local skillConnections = {}
    local resetHeartbeatConn = nil

    disableWatchers = function()
        if resetHeartbeatConn then
            pcall(function() resetHeartbeatConn:Disconnect() end)
            resetHeartbeatConn = nil
        end
        for _, connection in ipairs(skillConnections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(skillConnections)
        State.terrorSkillDodge = nil
    end

    enableWatchers = function()
        if destroyed or State.destroyed or not running or not redAdmitted or not State.enabled or phase ~= "SEA_HUNT" then
            disableWatchers()
            return false
        end
        if #skillConnections == 0 then
            local worldOrigin = workspace:FindFirstChild("_WorldOrigin")
            if worldOrigin then
                skillConnections[#skillConnections + 1] = worldOrigin.ChildAdded:Connect(function(effect)
                    if State.destroyed or not State.enabled or not redAdmitted or phase ~= "SEA_HUNT" or not effect:IsA("Part") then return end
                    if not CONFIG.TerrorSkillEffects[effect.Name] then return end

                    local now = os.clock()
                    local existing = State.terrorSkillDodge
                    if existing then
                        local expired = existing.startedAt and (now - existing.startedAt >= CONFIG.TerrorSkillDodgeMaxSeconds)
                        if not expired and existing.effect and existing.effect.Parent == worldOrigin then
                            return
                        end
                        State.terrorSkillDodge = nil
                    end

                    local locked = State.lockedTarget and Event.current(State.lockedTarget)
                    if not locked or not locked.isTerror or locked.hp <= 0 or not locked.root or not locked.root.Parent then
                        return
                    end
                    local dist = (locked.root.Position - effect.Position).Magnitude
                    if dist >= CONFIG.TerrorSkillEffectRadius then return end
                    State.terrorSkillDodge = {
                        effect = effect,
                        origin = worldOrigin,
                        target = locked.model,
                        name = effect.Name,
                        className = effect.ClassName,
                        dist = dist,
                        startedAt = now,
                    }
                end)
                skillConnections[#skillConnections + 1] = worldOrigin.ChildRemoved:Connect(function(effect)
                    local dodge = State.terrorSkillDodge
                    if dodge and dodge.effect == effect then State.terrorSkillDodge = nil end
                end)
            end
        end
        if not resetHeartbeatConn then
            resetHeartbeatConn = RunService.Heartbeat:Connect(function()
                if destroyed or not running or not redAdmitted or not State.enabled or phase ~= "SEA_HUNT" then return end
                local run = State.generation
                local ok, err = pcall(Flow.checkResetConditions, run)
                if not ok and not isPermissionError(err) then
                    report("RESET_WAIT", "WAIT", "Chưa reset được nhân vật: " .. cleanText(err, 120))
                end
            end)
        end
        return true
    end

    -- ============================================================================
    -- WORKFLOW PHASES: BUY BOAT / SKY DODGE / ENGAGE TERRORSHARK / MAIN LOOP
    -- ============================================================================
    local RESET_ISLANDS = {
        { model = "MysticIsland", name = "Mirage Island" },
        { model = "PrehistoricIsland", name = "Prehistoric Island" },
        { model = "KitsuneIsland", name = "Kitsune Island" },
    }

    function Flow.resetForRecovery(run, reason)
        if not isActive(run) then return false end
        local _, hum = getCharacter()
        if not hum then return false end

        disableWatchers()
        Movement.cancel()
        Boat.release("reset-character")
        Combat.releaseGroup()
        for model in pairs(Boat.ownedSet()) do State.obsoleteBoats[model] = true end
        State.boat = nil
        State.needsFreshBoat = true
        State.buyLedger = nil
        State.generation = State.generation + 1
        -- Giữ nativeJob / remoteInFlight: RPC đang chạy vẫn phải chờ trả thật.
        -- Giữ nguyên phase = SEA_HUNT (B2): hồi sinh xong ra thẳng Tiki mua tàu đi tiếp, không vòng qua Dojo.
        report("RESET_CHARACTER", "WAIT", reason .. " -> reset nhân vật, hồi sinh rồi mua tàu mới đi lại")
        hum.Health = 0
        return true
    end

    function Flow.checkResetConditions(run)
        if not isActive(run) or not isSea3() or phase ~= "SEA_HUNT" then return false end
        if hasRed(SharedInventoryService:GetSnapshot()) then return false end
        local map = workspace:FindFirstChild("Map")
        local _, _, actorRoot = getCharacter()
        if map and actorRoot then
            for _, island in ipairs(RESET_ISLANDS) do
                local model = map:FindFirstChild(island.model)
                if model and model:IsA("Model") then
                    local okPivot, pivot = pcall(model.GetPivot, model)
                    if okPivot and typeof(pivot) == "CFrame" and flatDistance(pivot.Position, actorRoot.Position) <= 2000 then
                        return Flow.resetForRecovery(run, "Thấy " .. island.name .. " trong 2000 studs")
                    end
                end
            end
        end
        if State.boat and not Boat.isAliveOwned(State.boat) then
            return Flow.resetForRecovery(run, "Thuyền đã vỡ/mất")
        end
        return false
    end

    local function atTikiDock(run)
        local char, hum, root = getCharacter()
        if not isActive(run) or char ~= State.character or not root or root.Anchored
            or inSubmergedRegion(root.Position) or (root.Position - CONFIG.BoatShop.Position).Magnitude > 8
            or isGameLocked(char) or not Movement.detached(char, hum, root) then
            return false
        end
        return true
    end

    function Flow.acquireBoat(run)
        if State.boat and not Boat.isAliveOwned(State.boat) then
            Flow.resetForRecovery(run, "Thuyền đã vỡ/mất")
            return nil, "BOAT_RESET"
        end
        Boat.retireIfLost(State.boat)
        local boat = Boat.find(CONFIG.NearbyBoatRadius)
        if boat and not State.needsFreshBoat then
            State.boat = boat
            return boat
        end

        report("BOAT_DOCK", "WORKING", State.needsFreshBoat and "Cần mua tàu mới -> đang bay về bến Tiki..." or "Chưa có tàu owned -> đang bay về bến Tiki...")
        if not atTikiDock(run) then
            local moved, why = Movement.waitFor(run, CONFIG.BoatShop, 8, nil, false)
            if not moved and not atTikiDock(run) then return nil, "DOCK_MOVE:" .. tostring(why) end
        end

        while isActive(run) do
            if State.nativeJob and not State.nativeJob.done then
                Broker.await(run, State.nativeJob)
            end
            if not isActive(run) then return nil, "CANCELLED" end

            local existing = Boat.find(CONFIG.NearbyBoatRadius)
            if existing then
                local ledger = State.buyLedger
                if not State.needsFreshBoat or (ledger and ledger.issued and ledger.before and not ledger.before[existing] and ledger.actor == State.character) then
                    if ledger and ledger.issued and ledger.before and not ledger.before[existing] then ledger.observed = existing end
                    State.needsFreshBoat = false
                    State.boat = existing
                    return existing
                end
            end

            local ledger = State.buyLedger
            if ledger and ledger.issued then
                if ledger.result == false and ledger.returnedAt and os.clock() - ledger.returnedAt >= CONFIG.SpawnSeconds then
                    State.buyLedger = nil
                    report("BUY_RETRY", "WAIT", "BuyBoat trả false, chờ cooldown rồi mua lại...")
                elseif ledger.returnedAt and os.clock() - ledger.returnedAt >= CONFIG.SpawnSeconds + 5 then
                    -- Đợi quá lâu vẫn chưa spawn -> cho phép thử lại sau BuyGap
                    State.buyLedger = nil
                    report("BUY_RETRY", "WAIT", "Chưa thấy tàu mới spawn, chuẩn bị thử mua lại...")
                else
                    report("BUY_WAIT_SPAWN", "WORKING", "Đã gửi BuyBoat(PirateBrigade), đang chờ tàu owned spawn...")
                end
            else
                local gap = CONFIG.BuyGap - (os.clock() - State.lastBuyAt)
                if gap > 0 then
                    report("BUY_COOLDOWN", "WAIT", ("Chờ cooldown mua tàu: %.0fs"):format(gap))
                elseif atTikiDock(run) then
                    local before = Boat.ownedSet()
                    if State.needsFreshBoat then
                        for model in pairs(before) do State.obsoleteBoats[model] = true end
                    end
                    local purchase = { issued = false, result = nil, before = before, actor = State.character }
                    State.buyLedger = purchase
                    report("BUY_BOAT", "WORKING", "Đang gọi BuyBoat(PirateBrigade) tại Tiki...")
                    local job, why = Broker.dispatch(run, "CommF_", table.pack("BuyBoat", CONFIG.BoatType), function()
                        return atTikiDock(run) and not Boat.find(CONFIG.NearbyBoatRadius)
                    end, "BUY_RPC", purchase)
                    if job then
                        Broker.await(run, job)
                    elseif not purchase.issued then
                        State.buyLedger = nil
                        report("BUY_WAIT", "WAIT", tostring(why))
                    end
                else
                    local back, why = Movement.waitFor(run, CONFIG.BoatShop, 8, nil, false)
                    if not back then return nil, "DOCK_BACK:" .. tostring(why) end
                end
            end
            if not sleepRun(run, 0.3) then return nil, "CANCELLED" end
        end
        return nil, "CANCELLED"
    end

    function Flow.dodgeSky(run, boat, firstHazard)
        State.dodges = State.dodges + 1
        local seat = boat and Boat.seat(boat)
        local _, _, root0 = getCharacter()
        local anchorPos = (seat and seat.Parent and seat.Position) or (root0 and root0.Position)
        if not anchorPos then return false, "NO_ANCHOR" end

        local baseY = math.clamp(anchorPos.Y, 0, 80)
        local skyTarget = CFrame.new(anchorPos.X, baseY + CONFIG.SkyDodgeHeight, anchorPos.Z)

        report("SKY_DODGE", "DODGE", ("Thấy %s (%.0f studs) -> nhảy ghế bay lên Y+%d..."):format(
            firstHazard.name, firstHazard.dist or 0, CONFIG.SkyDodgeHeight))

        local left, departedSeat = Movement.leaveSeat(run, seat)
        if not left then
            Boat.release("dodge-unseat-fail")
            return false, "UNSEAT_FAIL:" .. tostring(departedSeat)
        end

        local startedAt = os.clock()
        local clearSince = nil

        while isActive(run) do
            local _, _, root = getCharacter()
            if not root then return false, "NO_ACTOR" end

            -- Tàu vỡ khi né: reset ngay, không chờ lên cao rồi tween về Tiki.
            local boatAlive = Boat.isAliveOwned(boat)
            if not boatAlive then
                Flow.resetForRecovery(run, "Thuyền vỡ/mất khi đang né trên cao")
                return false, "BOAT_RESET"
            end
            -- Cập nhật tâm XZ theo thuyền còn sống, giữ nguyên Y = baseY + 2500.
            local liveSeat = Boat.seat(boat)
            if liveSeat then
                anchorPos = liveSeat.Position
                skyTarget = CFrame.new(anchorPos.X, baseY + CONFIG.SkyDodgeHeight, anchorPos.Z)
            end

            Movement.followStep(run, skyTarget, departedSeat)

            local now = os.clock()
            local elapsed = now - startedAt

            -- Nếu Terrorshark xuất hiện trong <= 900 studs ngang VÀ không có SeaBeast ngay dưới -> xuống đánh Terrorshark
            local terror = Event.findTerrorshark(anchorPos)
            if terror and not Hazard.hasSeaBeast(anchorPos) then
                Movement.cancelHold(run)
                report("TERROR_SPOTTED", "COMBAT", "Thấy Terrorshark trong <= 900 studs khi đang né -> chuyển sang đánh!")
                return true, "TERROR"
            end

            local liveHazard = Hazard.detect(anchorPos)
            if liveHazard then
                clearSince = nil
                report("SKY_DODGE", "DODGE", ("Đang giữ Y=%.0f né %s (%.0f studs) · %.0fs (min %ds, CHỜ BIẾN MẤT)"):format(
                    root.Position.Y, liveHazard.name, liveHazard.dist or 0, elapsed, CONFIG.SkyDodgeMinSeconds))
            else
                clearSince = clearSince or now
                local clearFor = now - clearSince
                if elapsed >= CONFIG.SkyDodgeMinSeconds and clearFor >= CONFIG.SkyDodgeClearHold then
                    Movement.cancelHold(run)
                    report("SKY_CLEAR", "WORKING", ("Mob đã biến mất (đã giữ %.0fs) -> hạ xuống thuyền đi tiếp"):format(elapsed))
                    return true, "CLEAR"
                end
                report("SKY_DODGE", "DODGE", ("Mob đã sạch %.1f/%.1fs · tổng %.0f/%ds -> sắp hạ xuống thuyền"):format(
                    clearFor, CONFIG.SkyDodgeClearHold, elapsed, CONFIG.SkyDodgeMinSeconds))
            end

            if not sleepRun(run, 0.15) then
                Movement.cancelHold(run)
                return false, "CANCELLED"
            end
        end
        Movement.cancelHold(run)
        return false, "CANCELLED"
    end

    function Flow.engageTarget(run, picked, boat)
        local initial = Event.current(picked)
        if not initial or initial.hp <= 0 then
            State.seenTargets[picked.model] = true
            Combat.releaseGroup()
            return true, "ALREADY_DEAD"
        end

        if State.lockedTarget ~= picked then
            Combat.releaseGroup()
            picked.firstHP = initial.hp
            picked.activated = 0
            picked.damageAt = os.clock()
            State.lockedTarget = picked
            State.lockedTargets = { picked }
        elseif #State.lockedTargets == 0 then
            State.lockedTargets = { picked }
        end

        local hoverY = picked.isTerror and CONFIG.TerrorsharkHoverY or CONFIG.SeaMobHoverY
        local healing = false
        local prevSkillDodging = false
        local fastReturnFromDodge = false
        Event.equip(run)
        Combat.ensureBuso(run)

        local departedSeat, lastHP, nextFollow = nil, initial.hp, 0
        local seat = boat and Boat.seat(boat)

        while isActive(run) do
            local current = Event.current(picked)
            if not current or current.hp <= 0 then
                State.seenTargets[picked.model] = true
                Combat.releaseGroup()
                Movement.cancelHold(run)
                if current and current.hp <= 0 and (picked.firstHP or 0) > 0 and (picked.activated or 0) > 0 then
                    if picked.isTerror then
                        State.kills = State.kills + 1
                        report("TERROR_KILLED", "WORKING", ("HẠ XÁC NHẬN Terrorshark! Tổng Terrorshark: %d"):format(State.kills))
                    else
                        State.mobKills = State.mobKills + 1
                        report("MOB_KILLED", "WORKING", ("Đã hạ %s (SeaMob: %d)"):format(picked.name, State.mobKills))
                    end
                    return true, "KILLED"
                else
                    report("TARGET_LOST", "WAIT", picked.name .. " despawn/mất dấu trước khi hạ -> không cộng kill")
                    return true, "LOST"
                end
            end

            -- Nếu đang đánh mob thường (Shark/Piranha/Fish Crew) mà SeaBeast spawn ngay dưới -> dừng để né lên Y+2500
            if not picked.isTerror and Hazard.hasSeaBeast(current.root.Position) then
                Combat.releaseGroup()
                Movement.cancelHold(run)
                return true, "SEABEAST_INTERRUPT"
            end

            if current.hp < lastHP - 0.01 then picked.damageAt = os.clock() end
            lastHP, picked.hp = current.hp, current.hp

            local char, hum, root = getCharacter()
            if char ~= State.character or not root then
                Combat.releaseGroup()
                Movement.cancelHold(run)
                return false, "CHAR_CHANGED"
            end

            local now = os.clock()
            -- Hồi máu ưu tiên trước né skill; đã vào hồi thì giữ tới đủ 6000 HP mới xuống.
            if picked.isTerror then
                if not healing and hum.Health <= CONFIG.TerrorHealTriggerHP then
                    healing = true
                elseif healing and hum.Health >= CONFIG.TerrorHealResumeHP then
                    healing = false
                end
            end

            local skillDodge = State.terrorSkillDodge
            if skillDodge and (skillDodge.target ~= picked.model
                or not skillDodge.effect
                or skillDodge.effect.Parent ~= skillDodge.origin
                or (skillDodge.startedAt and now - skillDodge.startedAt >= CONFIG.TerrorSkillDodgeMaxSeconds)) then
                State.terrorSkillDodge = nil
                skillDodge = nil
            end
            local skillDodging = picked.isTerror and not healing
                and hum.Health < CONFIG.TerrorSkillNoDodgeMinHP and skillDodge ~= nil
            if skillDodging ~= prevSkillDodging then
                if prevSkillDodging and not skillDodging then
                    fastReturnFromDodge = true
                elseif skillDodging then
                    fastReturnFromDodge = false
                end
                prevSkillDodging = skillDodging
                nextFollow = 0
            end

            if picked.isTerror then
                if healing then
                    fastReturnFromDodge = false
                    hoverY = CONFIG.TerrorHealHoverY
                elseif skillDodging then
                    hoverY = CONFIG.TerrorSkillDodgeY
                else
                    hoverY = CONFIG.TerrorsharkHoverY
                end
            end

            local tool, equipWhy = Event.equip(run)
            Combat.ensureBuso(run)

            if not Movement.detached(char, hum, root, departedSeat) then
                local left, prev = Movement.leaveSeat(run, seat)
                if not left then
                    report("UNSEAT_WAIT", "WAIT", "Đang nhả ghế vào đánh " .. picked.name .. ": " .. tostring(prev))
                    if not sleepRun(run, 0.15) then
                        Combat.releaseGroup()
                        return false, "CANCELLED"
                    end
                else
                    departedSeat = prev
                    nextFollow = 0
                end
            else
                local groupTargets = Event.findCombatTargets(current)
                bringMobs(groupTargets, current)
                now = os.clock()
                local dist = (root.Position - current.root.Position).Magnitude
                if fastReturnFromDodge
                    and (dist <= CONFIG.CombatRange or math.abs(root.Position.Y - (current.root.Position.Y + hoverY)) <= 8) then
                    fastReturnFromDodge = false
                end
                if now >= nextFollow then
                    nextFollow = now + CONFIG.FollowSeconds
                    local hoverCF = CFrame.new(current.root.Position + Vector3.new(0, hoverY, 0))
                    local moveSpeed = (skillDodging or fastReturnFromDodge) and CONFIG.TerrorSkillDodgeSpeed or nil
                    Movement.followStep(run, hoverCF, departedSeat, moveSpeed)
                end

                if not tool then
                    report("EQUIP_WAIT", "WAIT", "Thiếu/đang rút Dragon Talon: " .. tostring(equipWhy))
                elseif tool.Enabled == false then
                    report("TOOL_DISABLED", "WAIT", ("Dragon Talon đang bị khóa, giữ hover Y+%d..."):format(hoverY))
                elseif not healing and not skillDodging
                    and now >= (picked.cooldownUntil or 0) and dist <= CONFIG.CombatRange then
                    local sent, why = Combat.attack(run, picked, tool, groupTargets)
                    if sent then
                        picked.activated = (picked.activated or 0) + 1
                        State.attacks = State.attacks + 1
                    elseif why ~= "COOLDOWN" and why ~= "BUSO_PENDING" then
                        report("COMBAT_WAIT", "COMBAT", ("%s HP %.0f · %.0f studs · %s"):format(picked.name, current.hp, dist, tostring(why)))
                    end
                end

                if not healing and not skillDodging
                    and (picked.activated or 0) >= 2 and now - (picked.damageAt or now) >= CONFIG.NoDamageSeconds then
                    picked.cooldownUntil = now + 1.5
                    picked.damageAt = now
                end

                local dodgeAge = skillDodge and skillDodge.startedAt and math.max(0, now - skillDodge.startedAt) or 0
                local action = skillDodging
                    and ("NÉ SKILL [%s/%s %.0fst %.1fs] · HP %.0f · Y+%d@%d"):format(
                        tostring(skillDodge.name), tostring(skillDodge.className), skillDodge.dist or 0, dodgeAge,
                        hum.Health, hoverY, CONFIG.TerrorSkillDodgeSpeed)
                    or healing
                    and ("HỒI MÁU · player HP %.0f · giữ Y+%d"):format(hum.Health, hoverY)
                    or ("Đánh %s (Y+%d)"):format(picked.name, hoverY)
                report("COMBAT", "COMBAT", ("%s · Terror HP %.0f · %.0f studs · hits %d"):format(
                    action, current.hp, dist, picked.activated or 0))
            end

            if not sleepRun(run, 0.05) then
                Combat.releaseGroup()
                Movement.cancelHold(run)
                return false, "CANCELLED"
            end
        end
        Combat.releaseGroup()
        Movement.cancelHold(run)
        return false, "CANCELLED"
    end

    local function mainStep(run)
        if hasRed(SharedInventoryService:GetSnapshot()) then
            return "OWNED"
        end
        if not isSea3() then
            report("WAIT_SEA3", "WAIT", "Đang không ở Sea 3 (PlaceId=" .. tostring(game.PlaceId) .. ")")
            sleepRun(run, 1)
            return
        end

        if CONFIG.StopAfterKillCount > 0 and State.kills >= CONFIG.StopAfterKillCount then
            State.enabled = false
            Boat.release("goal-done")
            Movement.cancel()
            report("DONE", "DONE", ("Đã hạ đủ %d Terrorshark!"):format(State.kills))
            return
        end

        if Flow.checkResetConditions(run) then return end

        local _, _, root = getCharacter()
        if not root then return end

        -- 1. Thoát Submerged trước nếu đang ở trong Submerged
        if inSubmergedRegion(root.Position) then
            local exited, why = SubmergedExit.ensureOutside(run)
            if not exited then
                report("SUBMERGED_WAIT", "WAIT", tostring(why))
                sleepRun(run, 0.5)
            end
            return
        end

        -- 2. Ưu tiên kiểm Terrorshark (<= 900) trước, rồi SeaBeast (né Y+2500), rồi Shark/Piranha/Fish Crew (<= 500)
        local terror = Event.findTerrorshark(root.Position)
        if terror then
            local engaged, outcome = Flow.engageTarget(run, terror, State.boat)
            if outcome == "KILLED" and engaged then return "TERROR_KILLED" end
            sleepRun(run, 0.25)
            return
        end
        local awayNow = flatDistance(root.Position, CONFIG.BoatShop.Position) > CONFIG.DockSafeRadius
        if awayNow and not Hazard.hasSeaBeast(root.Position) then
            local mob = Event.findSeaMob(root.Position)
            if mob then
                Flow.engageTarget(run, mob, State.boat)
                sleepRun(run, 0.25)
                return
            end
        end

        -- 3. Tìm hoặc mua PirateBrigade owned tại Tiki
        local boat, whyBoat = Flow.acquireBoat(run)
        if not isActive(run) then return end
        if not boat then
            report("BOAT_WAIT", "WAIT", tostring(whyBoat))
            sleepRun(run, 0.5)
            return
        end

        -- 4. Lên ghế lái (nếu ngoài biển gặp SeaBeast thì né lên trời; gặp Terrorshark/Shark/Piranha thì đánh)
        local seat = Boat.seat(boat)
        if not Boat.validLease() then
            local awayFromDock = seat and flatDistance(seat.Position, CONFIG.BoatShop.Position) > CONFIG.DockSafeRadius
            if awayFromDock then
                local preHazard = Hazard.detect(seat.Position)
                if preHazard then
                    Flow.dodgeSky(run, boat, preHazard)
                    return
                end
            end
            local boarded, whyBoard = Boat.board(run, boat, function()
                local _, _, r = getCharacter()
                if r and Event.findTerrorshark(r.Position) then return true end
                if seat and seat.Parent and flatDistance(seat.Position, CONFIG.BoatShop.Position) > CONFIG.DockSafeRadius then
                    if Hazard.detect(seat.Position) ~= nil then return true end
                    if r and Event.findSeaMob(r.Position) then return true end
                end
                return false
            end)
            if not boarded then
                if not Boat.isAliveOwned(boat) then
                    Flow.resetForRecovery(run, "Thuyền vỡ/mất khi đang lên ghế")
                    return
                end
                Boat.retireIfLost(boat)
                if whyBoard == "MOVE_SEAT:stopped" then return end
                report("BOARD_RETRY", "WAIT", "Chưa lên được ghế: " .. tostring(whyBoard))
                sleepRun(run, 0.3)
                return
            end
        end

        -- 5. Vòng lái nguyên tàu liên tục + né Rough Sea (0 <-> 7000) + né SeaBeast/ship raid + đánh Shark/Piranha
        while isActive(run) do
            if not Boat.validLease() then
                if not Boat.isAliveOwned(boat) then
                    Flow.resetForRecovery(run, "Thuyền vỡ/mất khi đang đi biển")
                    return
                end
                Boat.release("lease-lost")
                Boat.retireIfLost(boat)
                return
            end

            local liveSeat = Boat.seat(boat)
            local _, _, liveRoot = getCharacter()
            local anchor = (liveSeat and liveSeat.Position) or (liveRoot and liveRoot.Position)
            if not anchor then return end

            -- 5a. Ship/ship raid live ngoài bến -> dừng tàu, nhảy ghế né cao trước khi xét mục tiêu đánh
            local shipHazard
            if flatDistance(anchor, CONFIG.BoatShop.Position) > CONFIG.DockSafeRadius then
                shipHazard = Hazard.hasEnemyShip(anchor)
            end
            if shipHazard then
                Boat.release("ship-spotted")
                Flow.dodgeSky(run, boat, shipHazard)
                return
            end

            -- 5b. Thấy Terrorshark live <= 900 studs -> dừng tàu, nhảy ghế đánh (Y+52; player HP thấp -> Y+110)
            local liveTerror = Event.findTerrorshark(anchor)
            if liveTerror then
                Boat.release("terrorshark-spotted")
                local engaged, outcome = Flow.engageTarget(run, liveTerror, boat)
                if outcome == "KILLED" and engaged then return "TERROR_KILLED" end
                return
            end

            -- 5c. Thấy SeaBeast (< 2000 studs XZ) khi đã rời bến Tiki -> Sky Dodge Y+2500 (chờ biến mất thật)
            local away = flatDistance(anchor, CONFIG.BoatShop.Position) > CONFIG.DockSafeRadius
            if away then
                local hazard = Hazard.detect(anchor)
                if hazard then
                    Flow.dodgeSky(run, boat, hazard)
                    return
                end

                -- 5c2. Thấy Shark / Piranha / Fish Crew Member (<= 500 studs) -> dừng tàu, nhảy ghế đánh hết (Y+20); bỏ qua thuyền địch
                local liveMob = Event.findSeaMob(anchor)
                if liveMob then
                    Boat.release("seamob-spotted")
                    Flow.engageTarget(run, liveMob, boat)
                    return
                end
            end

            -- 5c. Né Rough Sea giống 3nnrealmain.lua (đổi Z 0 <-> 7000)
            local roughLoc = detectRoughSea()
            if roughLoc then
                State.ignoredRoughSea[roughLoc] = true
                State.patrolWaitAt = nil
                State.roughSeaOffset = (State.roughSeaOffset == 0) and CONFIG.RoughSeaOffset or 0
                Boat.resetNavigation()
                report("ROUGH_SEA", "WORKING", ("Phát hiện Rough Sea -> đổi lệch Z sang +%d"):format(State.roughSeaOffset))
            end

            -- 5d. Lái nguyên tàu liên tục về (-32975.99, y, 25963.71 + roughSeaOffset); tới nơi đứng chờ 15s mới đổi làn Z
            local routeTarget = Vector3.new(CONFIG.SeaTarget.X, 0, CONFIG.SeaTarget.Z + State.roughSeaOffset)
            local arrived, info = Boat.driveStep(run, routeTarget, 150)
            if arrived == true then
                local now = os.clock()
                State.patrolWaitAt = State.patrolWaitAt or now
                local waited = now - State.patrolWaitAt
                if waited >= CONFIG.PatrolDwellSeconds then
                    State.patrolWaitAt = nil
                    State.roughSeaOffset = (State.roughSeaOffset == 0) and CONFIG.RoughSeaOffset or 0
                    Boat.resetNavigation()
                    report("PATROL_FLIP", "WORKING", ("Đã đứng đủ %ds -> đổi làn Z+%d tiếp tục tìm Terrorshark"):format(
                        CONFIG.PatrolDwellSeconds, State.roughSeaOffset))
                else
                    local hp = Boat.health(boat) or 0
                    report("PATROL_WAIT", "WORKING", ("Đứng chờ tại điểm Z+%d: %.0f/%ds (HP tàu %.0f)"):format(
                        State.roughSeaOffset, waited, CONFIG.PatrolDwellSeconds, hp))
                end
            elseif arrived == false then
                State.patrolWaitAt = nil
                Boat.release("drive-fail")
                if not Boat.isAliveOwned(boat) then
                    Flow.resetForRecovery(run, "Thuyền vỡ/mất khi đang đi biển")
                    return
                end
                Boat.retireIfLost(boat)
                report("SAIL_RECOVER", "WAIT", "Dừng chặng tàu: " .. tostring(info))
                sleepRun(run, 0.4)
                return
            else
                State.patrolWaitAt = nil
                local hp = Boat.health(boat) or 0
                report("SAILING", "WORKING", ("Đang lái PirateBrigade (HP %.0f) · còn %.0f studs · Z+%d · Terror %d"):format(
                    hp, tonumber(info) or 0, State.roughSeaOffset, State.kills))
            end

            if not sleepRun(run, 0.1) then return end
        end
    end
    -- Adapter/lifecycle is added below the untouched P4T1 sea engine.
    local DOJO = CFrame.new(5868.453125, 1207.7784423828125, 870.819580078125) * CFrame.new(0, 4, -2)
    local DOJO_RETRY_SECONDS = 2
    local CLAIM_INVENTORY_WAIT_SECONDS = 5
    local MAX_CLAIM_ATTEMPTS = 3 -- 1 lần Claim chính + 2 lần thử lại; vẫn chưa có Red thì đứng im tại Dojo (B4)
    local VALID_PHASES = { DOJO_CHECK = true, SEA_HUNT = true, RETURN_DOJO = true, HALTED = true }
    local rawReg = HostDrain.redP4T1
    local redRegistry = (type(rawReg) == "table" and rawReg.version == 1) and rawReg or { version = 1 }
    if HostDrain.redP4T1 ~= redRegistry then HostDrain.redP4T1 = redRegistry end

    local completedTrips = (type(redRegistry.completedTrips) == "number" and redRegistry.completedTrips >= 0
        and redRegistry.completedTrips < math.huge) and math.floor(redRegistry.completedTrips) or 0
    local claimAttempts = (type(redRegistry.claimAttempts) == "number" and redRegistry.claimAttempts >= 0
        and redRegistry.claimAttempts < math.huge) and math.floor(redRegistry.claimAttempts) or 0
    local claimGuard = type(redRegistry.claimGuard) == "table" and type(redRegistry.claimGuard.issued) == "boolean"
        and redRegistry.claimGuard or nil
    if type(redRegistry.phase) == "string" and VALID_PHASES[redRegistry.phase] then
        phase = redRegistry.phase
    else
        phase = "DOJO_CHECK"
    end
    -- Chạy lại script mới từ trạng thái HALTED: mở lại vòng kiểm tra từ DOJO_CHECK (vẫn giữ claimGuard nếu đang pending thật).
    if phase == "HALTED" then
        phase = "DOJO_CHECK"
        claimAttempts = 0
        if claimGuard and not (claimGuard.issued and claimGuard.result == nil) then
            claimGuard = nil
        end
    end

    local quest = nil
    local questSeq = 0
    local lastLostActor = nil
    local actorConnections = {}
    local characterAddedConnection

    local function syncGate()
        redRegistry.version = 1
        redRegistry.phase = phase
        redRegistry.completedTrips = completedTrips
        redRegistry.claimAttempts = claimAttempts
        redRegistry.claimGuard = claimGuard
    end
    local function disconnectActor()
        for _, connection in ipairs(actorConnections) do pcall(function() connection:Disconnect() end) end
        table.clear(actorConnections)
    end
    local function routeMatches(snapshot)
        if not snapshot or not snapshot.valid or hasRed(snapshot) then return false end
        local route = DojoBeltProgress:Resolve(snapshot)
        return route.valid and route.highest == 6 and route.phase == 4 and route.task == 1
    end
    local function available()
        return not destroyed and not State.destroyed and alive and currentHostDrain()
            and Host.gui and Host.gui.Parent == PlayerGui and not HostDrain.blockedReason
    end
    local function atDojo(run)
        local char, hum, root = getCharacter()
        if not isActive(run) or char ~= State.character or not root or root.Anchored
            or inSubmergedRegion(root.Position) or (root.Position - DOJO.Position).Magnitude > 8 then return false end
        local locked = isGameLocked(char)
        return not locked and Movement.detached(char, hum, root)
    end
    local function waitInventoryAfter(run, beforeSampledAt, seconds)
        local deadline = os.clock() + (seconds or CLAIM_INVENTORY_WAIT_SECONDS)
        while isActive(run) and os.clock() < deadline do
            local snapshot = SharedInventoryService:GetSnapshot()
            if hasRed(snapshot) and (not beforeSampledAt or (snapshot.sampledAt or 0) > beforeSampledAt) then
                return true
            end
            if not sleepRun(run, 0.25) then break end
        end
        return hasRed(SharedInventoryService:GetSnapshot())
    end
    local function requestQuest(run)
        if State.nativeJob and not State.nativeJob.done then
            return nil, "RPC_STILL_PENDING"
        end
        if claimGuard and claimGuard.issued and claimGuard.result == nil then
            return nil, "CLAIM_RPC_STILL_PENDING"
        end
        local moved, why = Movement.waitFor(run, DOJO, 8, nil, false)
        if not moved and not atDojo(run) then return nil, "DOJO_MOVE:" .. tostring(why) end
        local job, dispatchWhy = Broker.dispatch(run, "Dojo",
            table.pack({ NPC = "Dojo Trainer", Command = "RequestQuest" }),
            function() return atDojo(run) end, "DOJO_REQUEST")
        if not job then return nil, tostring(dispatchWhy) end
        local ok, reply = Broker.await(run, job)
        if not ok then return nil, reply == false and "DOJO_REQUEST_REJECTED" or tostring(reply) end
        local q = type(reply) == "table" and reply.Quest
        local progress = type(q) == "table" and tonumber(q.Progress)
        local goal = type(q) == "table" and tonumber(q.Goal)
        if type(q) ~= "table" or q.BeltName ~= "Red" or not progress or not goal
            or progress ~= progress or goal ~= goal or progress < 0 or goal <= 0
            or progress >= math.huge or goal >= math.huge then
            return nil, "DOJO_RED_SCHEMA_UNAVAILABLE"
        end
        questSeq = questSeq + 1
        quest = { BeltName = "Red", Progress = progress, Goal = goal, observedAt = os.clock(), seq = questSeq }
        return quest
    end
    local function claimQuest(run, sample)
        local before = SharedInventoryService:GetSnapshot()
        if hasRed(before) then return "OWNED" end
        if type(sample) ~= "table" or sample.BeltName ~= "Red" or sample.Progress < sample.Goal then
            return "INCOMPLETE"
        end
        if State.nativeJob and not State.nativeJob.done then
            return "PENDING", "RPC_STILL_PENDING"
        end
        if claimGuard and claimGuard.issued and claimGuard.result == nil then
            return "PENDING", "CLAIM_RPC_STILL_PENDING"
        end
        if claimAttempts >= MAX_CLAIM_ATTEMPTS then
            return "HALTED"
        end
        claimGuard = {
            issued = false, result = nil, settled = false, counted = false,
            attempt = claimAttempts + 1, sampleSeq = sample.seq, actor = State.character,
        }
        syncGate()
        local job, dispatchWhy = Broker.dispatch(run, "Dojo",
            table.pack({ NPC = "Dojo Trainer", Command = "ClaimQuest" }),
            function() return atDojo(run) and quest == sample and sample.BeltName == "Red"
                and sample.Progress >= sample.Goal end,
            "DOJO_CLAIM", claimGuard)
        if not job then
            if not claimGuard.issued then claimGuard = nil; syncGate() end
            return "WAIT", tostring(dispatchWhy)
        end
        local ok, reply = Broker.await(run, job)
        if not job.done then
            syncGate()
            return "PENDING", "RPC_PENDING"
        end
        claimGuard.settled = true
        claimGuard.returnedAt = job.returnedAt
        if not job.dispatched then
            claimGuard = nil
            syncGate()
            return "WAIT", tostring(reply)
        end
        if reply == false then
            claimGuard = nil
            claimAttempts = 0
            phase = "SEA_HUNT"
            syncGate()
            return "REJECTED"
        end
        if not claimGuard.counted then
            claimGuard.counted = true
            claimAttempts = claimAttempts + 1
        end
        claimGuard.result = (ok and reply ~= nil) and true or "ambiguous"
        syncGate()
        local returnedSample = before.valid and before.sampledAt or nil
        if waitInventoryAfter(run, returnedSample, CLAIM_INVENTORY_WAIT_SECONDS) then
            claimGuard = nil
            claimAttempts = 0
            syncGate()
            return "OWNED"
        end
        claimGuard.unconfirmed = true
        syncGate()
        return "UNCONFIRMED", (not ok and tostring(reply)) or (reply == nil and "CLAIM_NIL") or nil
    end
    local function dojoStep(run)
        if hasRed(SharedInventoryService:GetSnapshot()) then return "OWNED" end
        if State.nativeJob and not State.nativeJob.done then
            report("CLAIM_PENDING", "WAIT", "RPC Dojo/Claim trước chưa trả lời thật; đang chờ, không gửi trùng.")
            sleepRun(run, DOJO_RETRY_SECONDS)
            return "WAIT"
        end
        -- Hòa giải Claim RPC cũ nếu trước đó bị ngắt giữa chừng khi đang chờ server trả.
        if claimGuard and claimGuard.issued and claimGuard.result == nil then
            local prevJob = State.nativeJob
            if prevJob and prevJob.stage == "DOJO_CLAIM" and prevJob.done then
                if not prevJob.dispatched then
                    claimGuard = nil
                    syncGate()
                elseif prevJob.ok and prevJob.result == false then
                    claimGuard = nil
                    claimAttempts = 0
                    phase = "SEA_HUNT"
                    syncGate()
                    report("CLAIM_REJECTED", "WORKING", "Claim Red trả false; không spam Claim, ra biển săn chuyến mới.")
                    return "NEED_TRIP"
                else
                    claimGuard.settled = true
                    claimGuard.returnedAt = prevJob.returnedAt
                    claimGuard.result = (prevJob.ok and prevJob.result ~= nil) and true or "ambiguous"
                    claimGuard.unconfirmed = true
                    if not claimGuard.counted then
                        claimGuard.counted = true
                        claimAttempts = claimAttempts + 1
                    end
                    syncGate()
                    if waitInventoryAfter(run, nil, CLAIM_INVENTORY_WAIT_SECONDS) then
                        claimGuard = nil
                        claimAttempts = 0
                        syncGate()
                        return "OWNED"
                    end
                end
            else
                -- Không còn nativeJob live (ví dụ vừa reload sau khi host cũ drain): đánh dấu đã settle để đọc lại quest.
                claimGuard.settled = true
                claimGuard.result = "ambiguous"
                claimGuard.unconfirmed = true
                if not claimGuard.counted then
                    claimGuard.counted = true
                    claimAttempts = claimAttempts + 1
                end
                syncGate()
            end
        end

        local sample, why = requestQuest(run)
        if not sample then
            report("DOJO_REQUEST_WAIT", "WAIT", tostring(why))
            sleepRun(run, DOJO_RETRY_SECONDS) -- B1: RequestQuest lỗi/chưa rõ -> chờ 2s thử lại tại Dojo.
            return "WAIT"
        end
        if hasRed(SharedInventoryService:GetSnapshot()) then return "OWNED" end

        if sample.Progress < sample.Goal then
            claimGuard = nil
            claimAttempts = 0
            phase = "SEA_HUNT"
            syncGate()
            report("DOJO_GOAL", "WORKING", ("Quest Red %.0f/%.0f; chưa đủ Goal, ra biển hạ Terrorshark."):format(sample.Progress, sample.Goal))
            return "NEED_TRIP"
        end

        if claimAttempts >= MAX_CLAIM_ATTEMPTS then
            phase = "HALTED"
            syncGate()
            return "HALTED"
        end

        local result, detail = claimQuest(run, sample)
        if result == "OWNED" then
            report("DONE", "DONE", "Inventory đã xác nhận Dojo Belt (Red).")
            return "OWNED"
        elseif result == "REJECTED" then
            report("CLAIM_REJECTED", "WORKING", "Claim Red trả false; không spam Claim, ra biển săn chuyến mới.")
            return "NEED_TRIP"
        elseif result == "HALTED" then
            phase = "HALTED"
            syncGate()
            return "HALTED"
        elseif result == "UNCONFIRMED" then
            local fresh, freshWhy = requestQuest(run)
            if hasRed(SharedInventoryService:GetSnapshot()) then
                claimGuard = nil
                claimAttempts = 0
                syncGate()
                return "OWNED"
            end
            if fresh and fresh.Progress < fresh.Goal then
                claimGuard = nil
                claimAttempts = 0
                phase = "SEA_HUNT"
                syncGate()
                report("DOJO_MORE", "WORKING", "Sau Claim kho chưa có Red và Goal mới chưa đủ -> ra biển săn chuyến mới.")
                return "NEED_TRIP"
            end
            if fresh and fresh.Progress >= fresh.Goal then
                if claimAttempts >= MAX_CLAIM_ATTEMPTS then
                    phase = "HALTED"
                    syncGate()
                    return "HALTED"
                end
                claimGuard = nil
                syncGate()
                report("CLAIM_RETRY", "WAIT", ("Chưa thấy Red sau lần Claim %d/%d; thử lại lần kế."):format(claimAttempts, MAX_CLAIM_ATTEMPTS))
            else
                report("DOJO_REQUEST_WAIT", "WAIT", tostring(freshWhy or detail or "Chờ đọc lại quest Red tại Dojo"))
            end
            sleepRun(run, DOJO_RETRY_SECONDS)
            return "WAIT"
        elseif result == "PENDING" then
            report("CLAIM_PENDING", "WAIT", "ClaimQuest Red đang chờ server trả lời thật; không gửi chồng.")
            sleepRun(run, DOJO_RETRY_SECONDS)
            return "WAIT"
        else
            report("CLAIM_WAIT", "WAIT", detail or "Đợi điều kiện Dojo trước khi Claim")
            sleepRun(run, DOJO_RETRY_SECONDS)
            return "WAIT"
        end
    end

    local function onActorLost(char)
        if char and State.character and char ~= State.character then return end
        if not redAdmitted and State.boat == nil and State.lease == nil
            and not Movement.isMoving() and not resetHeartbeatConn and #skillConnections == 0 then
            return
        end
        if char and lastLostActor == char then return end
        lastLostActor = char or State.character
        disableWatchers()
        for model in pairs(Boat.ownedSet()) do State.obsoleteBoats[model] = true end
        State.boat, State.needsFreshBoat, State.buyLedger = nil, true, nil
        Combat.releaseGroup()
        State.generation = State.generation + 1
        Movement.cancel()
        Boat.release("actor-lost")
        redAdmitted = false
        if phase == "RETURN_DOJO" then
            report("RETURN_DOJO", "WAIT", "Đang hồi sinh về đảo để lên Dojo Claim Red...")
        elseif phase ~= "HALTED" then
            report("RESPAWNING", "WAIT", "Nhân vật đổi/chết; giữ trạng thái chuyến, hồi sinh ra Tiki mua tàu đi tiếp.")
        end
    end

    local function bindActor(char)
        if not char then disconnectActor(); return end
        if char == State.character and State.humanoid and State.humanoid.Parent == char
            and State.root and State.root.Parent == char and #actorConnections > 0 then
            return
        end
        disconnectActor()
        local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 10)
        local root = char:FindFirstChild("HumanoidRootPart") or char:WaitForChild("HumanoidRootPart", 10)
        if not hum or not root or destroyed then return end
        State.character, State.humanoid, State.root = char, hum, root
        if lastLostActor == char then lastLostActor = nil end
        if not State.permissionError and not State.cleanupError then State.enabled = true end
        actorConnections[#actorConnections + 1] = hum.Died:Connect(function()
            onActorLost(char)
        end)
    end

    local function runSeaTrip(run)
        enableWatchers()
        while isActive(run) do
            if hasRed(SharedInventoryService:GetSnapshot()) then
                disableWatchers()
                Boat.release("red-owned")
                State.boat = nil
                Movement.cancel()
                Combat.releaseGroup()
                return "OWNED"
            end
            local ok, outcome = pcall(mainStep, run)
            if not ok then
                local text = cleanText(outcome, 180)
                if isPermissionError(outcome) then latchPermission(outcome) end
                disableWatchers()
                Combat.releaseGroup()
                Movement.cancel()
                Boat.release("step-error")
                State.boat = nil
                report("RECOVER", "WAIT", "Lỗi vòng Red P4T1: " .. text)
                sleepRun(run, 0.8) -- A11: lỗi tự nhả combat/tween/tàu thử lại sau 0.8s
                return nil, text
            end
            if outcome == "OWNED" then
                disableWatchers()
                Boat.release("red-owned")
                State.boat = nil
                Movement.cancel()
                Combat.releaseGroup()
                return "OWNED"
            end
            if outcome == "TERROR_KILLED" then
                -- B3: đặt RETURN_DOJO và tắt watcher TRƯỚC khi reset nhanh về đảo.
                completedTrips = math.min(1000000, completedTrips + 1)
                phase = "RETURN_DOJO"
                claimAttempts = 0
                if claimGuard and (claimGuard.settled or claimGuard.result ~= nil) then
                    claimGuard = nil
                end
                syncGate()
                disableWatchers()
                report("RETURN_DOJO", "WORKING", ("Đã hạ xác nhận Terrorshark; chuyến %d -> reset về đảo lên Dojo Claim Red."):format(completedTrips))
                Movement.cancel()
                Boat.release("terror-killed")
                Combat.releaseGroup()
                for model in pairs(Boat.ownedSet()) do State.obsoleteBoats[model] = true end
                State.boat = nil
                State.needsFreshBoat = true
                State.buyLedger = nil
                State.generation = State.generation + 1
                local _, hum = getCharacter()
                if hum and hum.Health > 0 then
                    pcall(function() hum.Health = 0 end)
                end
                return true
            end
            if not sleepRun(run, 0.05) then break end
        end
        disableWatchers()
        Boat.release("trip-exit")
        State.boat = nil
        Movement.cancel()
        Combat.releaseGroup()
        return false
    end

    local api = {}
    function api:Start()
        if destroyed or running or workerAlive then return false end
        running, workerAlive, redAdmitted = true, true, false
        State.destroyed = false
        if not State.permissionError and not State.cleanupError then State.enabled = true end
        task.spawn(function()
            local function revokeAdmission(reason)
                disableWatchers()
                if redAdmitted or State.boat ~= nil or State.lease ~= nil or Movement.isMoving() then
                    Combat.releaseGroup()
                    Movement.cancel()
                    Boat.release(reason or "red-revoked")
                    State.boat = nil
                end
                redAdmitted = false
            end
            local okLoop, errLoop = pcall(function()
                while available() and running do
                    local snapshot = SharedInventoryService:GetSnapshot()
                    if hasRed(snapshot) then
                        revokeAdmission("red-owned")
                        report("DONE", "DONE", "Inventory đã có Dojo Belt (Red); P4T1 hoàn tất.")
                        break
                    end
                    if not snapshot or not snapshot.valid then
                        revokeAdmission("wait-inventory")
                        report("WAIT_INVENTORY", "WAIT", tostring(snapshot and snapshot.reason or "Chờ inventory mới cho Red P4T1."))
                    elseif not routeMatches(snapshot) then
                        revokeAdmission("wait-checkpoint")
                        report("WAIT_CHECKPOINT", "WAIT", "Chờ đúng Phase 4 / Task 1 / Red; không reset ngoài Red.")
                    elseif Host.baseReady and not Host.baseReady() then
                        revokeAdmission("wait-owner")
                        report("WAIT_OWNER", "WAIT", "Chờ worker/Movement/RPC khác nhả quyền.")
                    elseif State.permissionError or State.cleanupError then
                        revokeAdmission("blocked-error")
                        report("BLOCKED", "BLOCKED", tostring(State.permissionError or State.cleanupError))
                    elseif phase == "HALTED" then
                        revokeAdmission("claim-halted")
                        report("HALTED", "WAIT", ("Đã Claim %d/%d lần nhưng kho chưa có Red; đứng im tại Dojo."):format(claimAttempts, MAX_CLAIM_ATTEMPTS))
                    elseif not getCharacter() then
                        revokeAdmission("wait-char")
                        report("WAIT_CHAR", "WAIT", phase == "RETURN_DOJO"
                            and "Đang chờ nhân vật hồi sinh để lên Dojo Claim Red."
                            or "Chờ nhân vật Red P4T1 sống lại.")
                    else
                        redAdmitted = true
                        local liveChar = getCharacter()
                        if liveChar and liveChar ~= State.character then bindActor(liveChar) end
                        State.generation = State.generation + 1
                        local run = State.generation
                        if phase == "SEA_HUNT" then
                            -- B2: giữ trạng thái đã nhận quest sau chết/vỡ tàu/reset đảo -> ra thẳng Tiki đi biển.
                            local tripOutcome = runSeaTrip(run)
                            if tripOutcome == "OWNED" then
                                revokeAdmission("red-owned")
                                report("DONE", "DONE", "Inventory đã có Dojo Belt (Red); P4T1 hoàn tất.")
                                break
                            end
                        else
                            -- B1 / B3 / B4: tại Dojo kiểm quest / Claim (tắt hẳn reset 3 đảo & skill watcher).
                            disableWatchers()
                            local dojo = dojoStep(run)
                            if dojo == "OWNED" then
                                revokeAdmission("red-owned")
                                report("DONE", "DONE", "Inventory đã có Dojo Belt (Red); P4T1 hoàn tất.")
                                break
                            elseif dojo == "HALTED" then
                                revokeAdmission("claim-halted")
                                report("HALTED", "WAIT", ("Đã Claim %d/%d lần nhưng kho chưa có Red; đứng im tại Dojo."):format(claimAttempts, MAX_CLAIM_ATTEMPTS))
                            elseif dojo == "NEED_TRIP" and isActive(run) then
                                local tripOutcome = runSeaTrip(run)
                                if tripOutcome == "OWNED" then
                                    revokeAdmission("red-owned")
                                    report("DONE", "DONE", "Inventory đã có Dojo Belt (Red); P4T1 hoàn tất.")
                                    break
                                end
                            end
                        end
                    end
                    syncGate()
                    task.wait(0.25)
                end
            end)
            if not okLoop and not destroyed then
                if isPermissionError(errLoop) then
                    latchPermission(errLoop)
                else
                    State.cleanupError = State.cleanupError or cleanText(errLoop, 140)
                    report("BLOCKED", "BLOCKED", "Lỗi vòng Red P4T1: " .. cleanText(errLoop, 140))
                end
            end
            disableWatchers()
            Combat.releaseGroup()
            Movement.cancel()
            Boat.release("red-worker-stop")
            State.boat = nil
            running, redAdmitted, workerAlive = false, false, false
            syncGate()
        end)
        return true
    end
    function api:Stop(reason)
        if destroyed then return end
        running, redAdmitted = false, false
        State.generation = State.generation + 1
        disableWatchers()
        Combat.releaseGroup(); Movement.cancel(); Boat.release("red-stop")
        State.boat = nil
        report("STOPPED", "WAIT", reason or "Đã dừng Red P4T1")
    end
    function api:GetSnapshot()
        local snapshot = SharedInventoryService:GetSnapshot()
        local state = hasRed(snapshot) and "done" or ((State.permissionError or State.cleanupError) and "blocked" or "wait")
        if running and redAdmitted and phase ~= "HALTED" and not State.permissionError and not State.cleanupError and State.stage ~= "DONE" then
            state = "working"
        end
        local badge = state == "done" and "DONE" or (state == "blocked" and "BLOCKED" or (state == "working" and "WORKING" or "WAIT"))
        local detail = State.detail or "Chờ Red P4T1"
        return table.freeze({ state = state, badge = badge, stage = State.stage, detail = detail,
            runtimeDetail = ("Red P4T1 · chuyến %d · Terror %d · SeaMob %d · Dodge %d\n%s"):format(
                completedTrips, State.kills, State.mobKills, State.dodges, detail),
            trip = completedTrips, kills = State.kills, mobKills = State.mobKills, dodges = State.dodges,
            retryable = state == "blocked" and not State.permissionError and not State.remoteInFlight
                and not (State.nativeJob and not State.nativeJob.done),
            sampledAt = os.clock() })
    end
    function api:Busy()
        local owner, moving = MainMovement.currentOwner()
        return (redAdmitted and phase ~= "HALTED") or (State.nativeJob and not State.nativeJob.done)
            or (moving and owner == OWNER) or State.boat ~= nil or State.remoteInFlight
    end
    function api:HasPending()
        return self:Busy() or workerAlive or (State.nativeJob and not State.nativeJob.done) or State.remoteInFlight
    end
    function api:PauseActor(character)
        onActorLost(character)
    end
    function api:Retry()
        if destroyed or State.permissionError or remoteInFlight or (State.nativeJob and not State.nativeJob.done) then
            return false
        end
        State.cleanupError = nil
        State.enabled = true
        if not running and not workerAlive then api:Start() end
        report("RETRY", "WAIT", "Đã mở lại Red P4T1; giữ claim guard thật và đọc quest từ Dojo.")
        return true
    end
    function api:Destroy()
        if destroyed then return end
        destroyed, running, redAdmitted = true, false, false
        State.destroyed, State.enabled = true, false
        State.generation = State.generation + 1
        disableWatchers()
        Combat.releaseGroup(); Movement.cancel(); Boat.release("red-destroy")
        State.boat = nil
        disconnectActor()
        if characterAddedConnection then
            pcall(function() characterAddedConnection:Disconnect() end)
            characterAddedConnection = nil
        end
        for _, connection in ipairs(State.connections) do pcall(function() connection:Disconnect() end) end
        table.clear(State.connections)
    end
    characterAddedConnection = Player.CharacterAdded:Connect(function(char)
        task.spawn(bindActor, char)
    end)
    if Player.Character then bindActor(Player.Character) end
    syncGate()
    return table.freeze(api)
end


-- [10] CONTROLLER — NỀN TẢNG -> PHASE 1 -> WHITE P2T1 / PURPLE P3T3 --------
local ui = View.mount(playerGui)
HostDrainEntry.gui = ui.gui -- Exact root identity certifies only this registered Host on reexecution.
local steps = {
    sea = { state = "working", detail = "Đang xác định Sea hiện tại..." },
    team = { state = "done", detail = "Đã xác nhận team " .. CONFIG.team .. " từ Player.Team." },
    character = { state = "done", detail = "Nhân vật còn sống và có HumanoidRootPart." },
    phaseOne = { state = "wait", detail = "Chờ khởi động cơ bản: Sea 3, team và nhân vật." },
    dojo = DojoBeltProgress:Resolve(SharedInventoryService:GetSnapshot()),
    white = nil, yellow = nil, orange = nil, green = nil, blue = nil, purple = nil, red = nil, -- Worker riêng; View chỉ chiếu snapshot cục bộ.
}
local flow = {
    seaNumber = nil, travelBusy = false, travelBlocked = nil,
    teamBusy = false, teamBlocked = nil, characterRemoving = false,
    phaseBusy = false, phaseBlocked = nil, phaseSerial = 0,
    farmBusy = false, farmSerial = 0, farm = nil,
}
PurpleService = createPurpleLocalService({
    gui = ui.gui,
    movement = Movement, -- Dùng duy nhất module tween đã có.
    baseReady = function()
        return steps.phaseOne.state == "done" and steps.sea.state == "done" and steps.team.state == "done"
            and steps.character.state == "done" and not flow.characterRemoving
            and not flow.travelBusy and not flow.teamBusy and not flow.phaseBusy and not flow.farmBusy
            -- RPC/Buso giữ khóa gửi riêng; cờ bận không hủy tween/hover Purple.
            and not bonesBuyBusy
            and not HopService:HasPending() -- Purple tự giữ owner Movement; không tự hủy checkpoint giữa tween.
            and (not WhiteService or not WhiteService:Busy()) -- Không tranh tween/Dojo với worker đang kết thúc.
            and (not YellowService or not YellowService:Busy())
            and (not OrangeService or not OrangeService:Busy())
            and (not GreenService or not GreenService:Busy())
            and (not BlueService or not BlueService:Busy())
            and (not RedService or not RedService:Busy())
    end,
})
WhiteService = createWhiteLocalService({
    gui = ui.gui,
    baseReady = function()
        return steps.phaseOne.state == "done" and steps.sea.state == "done" and steps.team.state == "done"
            and steps.character.state == "done" and not flow.characterRemoving
            and not flow.travelBusy and not flow.teamBusy and not flow.phaseBusy and not flow.farmBusy
            and not bonesBuyBusy and not HopService:HasPending()
            and (not YellowService or not YellowService:Busy())
            and (not OrangeService or not OrangeService:Busy())
            and (not GreenService or not GreenService:Busy())
            and (not BlueService or not BlueService:Busy())
            and (not RedService or not RedService:Busy())
    end,
})
YellowService = createYellowLocalService({
    gui = ui.gui,
    baseReady = function()
        return steps.phaseOne.state == "done" and steps.sea.state == "done" and steps.team.state == "done"
            and steps.character.state == "done" and not flow.characterRemoving
            and not flow.travelBusy and not flow.teamBusy and not flow.phaseBusy and not flow.farmBusy
            and not bonesBuyBusy and not HopService:HasPending()
            and not WhiteService:Busy() and not PurpleService:HasPendingAction()
            and (not OrangeService or not OrangeService:Busy())
            and (not GreenService or not GreenService:Busy())
            and (not BlueService or not BlueService:Busy())
            and (not RedService or not RedService:Busy())
    end,
    otherMotion = function()
        return Movement.isMoving() or WhiteService:Busy() or PurpleService:HasPendingAction()
            or (OrangeService and OrangeService:Busy())
            or (GreenService and GreenService:Busy())
            or (BlueService and BlueService:Busy())
            or (RedService and RedService:Busy())
    end,
})
OrangeService = createOrangeLocalService({
    gui = ui.gui,
    baseReady = function()
        return steps.phaseOne.state == "done" and steps.sea.state == "done" and steps.team.state == "done"
            and steps.character.state == "done" and not flow.characterRemoving
            and not flow.travelBusy and not flow.teamBusy and not flow.phaseBusy and not flow.farmBusy
            and not bonesBuyBusy and not WhiteService:Busy() and not YellowService:Busy()
            and (not GreenService or not GreenService:Busy())
            and (not BlueService or not BlueService:Busy())
            and (not RedService or not RedService:Busy())
            and not PurpleService:HasPendingAction()
    end,
    otherMotion = function()
        local owner, moving = Movement.currentOwner()
        return moving and owner ~= "OrangeP2T3" or WhiteService:Busy() or YellowService:Busy()
            or (GreenService and GreenService:Busy())
            or (BlueService and BlueService:Busy())
            or (RedService and RedService:Busy())
            or PurpleService:HasPendingAction()
    end,
    movement = Movement,
    httpTransport = CONFIG.tradeHttpTransport,
    readPresenceStatus = function(route)
        local service = route.phase == 2 and route.task == 1 and WhiteService
            or (route.phase == 2 and route.task == 2 and YellowService
                or (route.phase == 3 and route.task == 1 and GreenService
                    or (route.phase == 3 and route.task == 2 and BlueService)))
        local snapshot = service and service:GetSnapshot()
        return snapshot and snapshot.stage or nil
    end,
    resolveTradeItemName = function(id)
        local current = SharedInventoryService:GetSnapshot()
        return current.valid and current.namesById and (current.namesById[id] or current.namesById[tostring(id)]) or nil
    end,
    findHost = function(run, team, permit)
        return HopService:FindTradeHost(permit, team.excludedJobIds)
    end,
    travelHost = function(run, team, jobId, permit)
        return HopService:TravelTradeHost(jobId, permit, team.commandId)
    end,
})
GreenService = createGreenLocalService({
    gui = ui.gui,
    baseReady = function()
        return steps.phaseOne.state == "done" and steps.sea.state == "done" and steps.team.state == "done"
            and steps.character.state == "done" and not flow.characterRemoving
            and not flow.travelBusy and not flow.teamBusy and not flow.phaseBusy and not flow.farmBusy
            and not bonesBuyBusy and not HopService:HasPending()
            and not WhiteService:Busy() and not YellowService:Busy()
            and not OrangeService:Busy() and not PurpleService:HasPendingAction()
            and (not BlueService or not BlueService:Busy())
            and (not RedService or not RedService:Busy())
    end,
    otherMotion = function()
        local owner, moving = Movement.currentOwner()
        return (moving and owner ~= "GreenP3T1") or WhiteService:Busy() or YellowService:Busy()
            or OrangeService:Busy() or PurpleService:HasPendingAction()
            or (BlueService and BlueService:Busy())
            or (RedService and RedService:Busy())
    end,
})
BlueService = createBlueLocalService({
    gui = ui.gui,
    movement = Movement,
    httpTransport = CONFIG.tradeHttpTransport,
    baseReady = function()
        return steps.phaseOne.state == "done" and steps.sea.state == "done" and steps.team.state == "done"
            and steps.character.state == "done" and not flow.characterRemoving
            and not flow.travelBusy and not flow.teamBusy and not flow.phaseBusy and not flow.farmBusy
            and not bonesBuyBusy and not WhiteService:Busy() and not YellowService:Busy()
            and not OrangeService:Busy() and not GreenService:Busy()
            and (not RedService or not RedService:Busy())
            and not PurpleService:HasPendingAction()
    end,
    findHost = function(permit, excludedJobIds)
        return HopService:FindTradeHost(permit, excludedJobIds)
    end,
    travelHost = function(jobId, permit, commandId)
        return HopService:TravelTradeHost(jobId, permit, commandId)
    end,
})
RedService = createRedLocalService({
    gui = ui.gui,
    routeActive = function()
        local route = steps.dojo
        return steps.phaseOne.state == "done" and route and route.valid
            and route.highest == 6 and route.phase == 4 and route.task == 1
    end,
    baseReady = function()
        return steps.phaseOne.state == "done" and steps.sea.state == "done" and steps.team.state == "done"
            and steps.character.state == "done" and not flow.characterRemoving
            and not flow.travelBusy and not flow.teamBusy and not flow.phaseBusy and not flow.farmBusy
            and not bonesBuyBusy and not HopService:HasPending()
            and not WhiteService:Busy() and not YellowService:Busy() and not OrangeService:Busy()
            and not GreenService:Busy() and not BlueService:Busy() and not PurpleService:HasPendingAction()
    end,
})

local refreshSea, refreshTeam, startTravel, startTeam
local refreshCharacter, refreshPhase, startPurchase, startFarmPrep, stopFarmPrep

local function setStep(key, state, detail)
    if not alive then return end
    steps[key].state = state
    steps[key].detail = detail
    steps.dojo = DojoBeltProgress:Resolve(SharedInventoryService:GetSnapshot())
    steps.white = WhiteService:GetSnapshot() -- Cache-only, không IO/quest/tween.
    steps.yellow = YellowService:GetSnapshot()
    steps.orange = OrangeService:GetSnapshot()
    steps.green = GreenService:GetSnapshot()
    steps.blue = BlueService:GetSnapshot()
    steps.purple = PurpleService:GetSnapshot() -- Cache-only, không IO/quest/tween.
    steps.red = RedService:GetSnapshot()
    View.renderSteps(ui, steps)
end

local function waitForCondition(seconds, predicate)
    local deadline = tick() + seconds
    while alive and tick() < deadline do
        if predicate() then return true end
        task.wait(0.15)
    end
    return predicate()
end

startTravel = function()
    if flow.travelBusy or flow.travelBlocked or not alive or currentTeamName() ~= CONFIG.team then return end
    local pending, reason = retainedHostPending()
    if pending then return false, reason end
    flow.travelBusy = true
    task.spawn(function()
        local failure
        for attempt = 1, CONFIG.maxAttempts do
            local blocked, why = retainedHostPending()
            if not alive or blocked then failure = why or "Host đã đóng"; break end
            local sea = SeaDetector.read()
            if sea.number == 3 or (sea.number ~= 1 and sea.number ~= 2) then break end
            if currentTeamName() ~= CONFIG.team then break end -- Không travel khi team bị mất giữa chừng.
            local command = sea.number == 1 and "TravelDressrosa" or "TravelZou"
            setStep("sea", "working", ("%s → Sea 3 · chuyển chặng %d/%d (%s)"):format(
                sea.name, attempt, CONFIG.maxAttempts, command))
            local ok, reason = invokeCommF(command)
            if not ok then
                failure = "Không gọi được " .. command .. ": " .. tostring(reason)
                if reason:find("không phản hồi", 1, true) or reason == "Yêu cầu trước chưa trả lời" then break end
            end
            -- InvokeServer trả về không có nghĩa là đã đổi Sea: quan sát Place ID thật.
            waitForCondition(CONFIG.travelConfirmSeconds, function()
                return SeaDetector.read().number ~= sea.number
            end)
            local after = SeaDetector.read()
            if after.number == 3 or (after.number ~= 1 and after.number ~= 2) then break end
            if attempt < CONFIG.maxAttempts then
                setStep("sea", "working", "Chưa đổi Sea; chờ rồi thử lại, không gửi remote dồn dập.")
                task.wait(attempt * 2)
            end
        end
        flow.travelBusy = false
        local last = SeaDetector.read()
        if alive and (last.number == 1 or last.number == 2) and currentTeamName() == CONFIG.team then
            flow.travelBlocked = failure or "Đã hết lượt thử chuyển Sea; bấm Thử lại khi sẵn sàng."
        end
        if alive then refreshSea() end
    end)
end

startTeam = function()
    if flow.teamBusy or flow.teamBlocked or not alive then return end
    local pending, reason = retainedHostPending()
    if pending then return false, reason end
    flow.teamBusy = true
    task.spawn(function()
        local failure
        for attempt = 1, CONFIG.maxAttempts do
            local blocked, why = retainedHostPending()
            if not alive or blocked then failure = why or "Host đã đóng"; break end
            if currentTeamName() == CONFIG.team then break end
            setStep("team", "working", ("Đang chọn %s · lần %d/%d (hiện tại: %s)"):format(
                CONFIG.team, attempt, CONFIG.maxAttempts, currentTeamName() or "chưa chọn"))
            local ok, reason = invokeCommF("SetTeam", CONFIG.team)
            if not ok then failure = "SetTeam: " .. tostring(reason) end
            waitForCondition(CONFIG.teamConfirmSeconds, function()
                return currentTeamName() == CONFIG.team
            end)
            if currentTeamName() == CONFIG.team then break end
            local usedFallback = clickRequestedTeam()
            if usedFallback then
                waitForCondition(CONFIG.teamConfirmSeconds, function()
                    return currentTeamName() == CONFIG.team
                end)
            end
            if currentTeamName() == CONFIG.team then break end
            if not ok and (reason:find("không phản hồi", 1, true) or reason == "Yêu cầu trước chưa trả lời") then break end
            if attempt < CONFIG.maxAttempts then task.wait(attempt * 2) end
        end
        flow.teamBusy = false
        if not alive then return end
        local finalSea = SeaDetector.read().number
        if currentTeamName() == CONFIG.team then
            flow.teamBlocked = nil
            setStep("team", "done", "Đã xác nhận team " .. CONFIG.team .. " từ Player.Team.")
        else
            flow.teamBlocked = failure or "Không chọn được team sau các lần thử."
            setStep("team", "blocked", flow.teamBlocked .. " Bấm Thử lại để chạy lại.")
        end
        if finalSea == 1 or finalSea == 2 then refreshSea() else refreshCharacter() end
    end)
end

refreshTeam = function()
    if not alive then return end
    if currentTeamName() == CONFIG.team then
        flow.teamBlocked = nil
        setStep("team", "done", "Đã xác nhận team " .. CONFIG.team .. " từ Player.Team.")
    elseif flow.travelBusy then
        setStep("team", "wait", "Đang xác nhận chuyển Sea trước khi chọn lại team.")
    elseif flow.teamBlocked then
        setStep("team", "blocked", flow.teamBlocked .. " Bấm Thử lại để chạy lại.")
    else
        setStep("team", "working", "Team hiện tại: " .. (currentTeamName() or "chưa chọn") .. "; cần " .. CONFIG.team .. ".")
        startTeam()
    end
    refreshCharacter()
end

refreshSea = function()
    if not alive then return end
    local sea = SeaDetector.read()
    steps.sea.number = sea.number
    if flow.seaNumber ~= sea.number then
        flow.travelBlocked = nil -- Sea thực sự đã đổi: cho phép bước tiếp diễn.
        flow.teamBlocked = nil -- Sang Sea mới thì một lỗi chọn team cũ không còn hiệu lực.
    end
    flow.seaNumber = sea.number
    if sea.number == 3 then
        setStep("sea", "done", "Đã xác nhận Sea 3 qua " .. sea.source .. ".")
        refreshTeam()
    elseif sea.number == 1 or sea.number == 2 then
        refreshTeam() -- Đã detect Sea; chọn team trước để lệnh travel không bị từ chối.
        if flow.travelBlocked then
            setStep("sea", "blocked", flow.travelBlocked)
        elseif not CONFIG.autoTravelSea3 then
            setStep("sea", "blocked", "Đang ở " .. sea.name .. "; tự chuyển Sea hoặc bật autoTravelSea3.")
        elseif flow.teamBlocked then
            setStep("sea", "blocked", "Đã phát hiện " .. sea.name .. "; cần chọn team trước khi chuyển Sea.")
        elseif flow.teamBusy or currentTeamName() ~= CONFIG.team then
            setStep("sea", "working", "Đã phát hiện " .. sea.name .. "; chờ chọn " .. CONFIG.team .. " để chuyển Sea.")
        else
            setStep("sea", "working", "Đã phát hiện " .. sea.name .. "; đang chuyển sang Sea 3.")
            startTravel()
        end
    else
        setStep("sea", "blocked", sea.reason) -- Sea unknown không xoá Team đã xác nhận.
    end
    refreshCharacter()
end

startPurchase = function()
    if not BeltHost.phase1Allowed() or flow.phaseBusy or flow.phaseBlocked then return end
    flow.phaseBusy = true
    flow.phaseSerial = flow.phaseSerial + 1
    local generation = flow.phaseSerial
    task.spawn(function()
        if not BeltHost.phase1Allowed() or flow.phaseSerial ~= generation then return end
        local character = characterReady()
        local function validPurchase()
            return BeltHost.phase1Allowed() and flow.phaseSerial == generation and flow.phaseBusy
                and characterReady() == character and SeaDetector.read().number == 3 and currentTeamName() == CONFIG.team
        end
        local failure
        if character and validPurchase() and SubmergedExit:NeedsExit(CONFIG.uzoth) then
            setStep("phaseOne", "working", "Đang ở Submerged; xác nhận rời đảo trước khi đến Uzoth...")
            local outside, exitReason = SubmergedExit:EnsureOutside(validPurchase, "Phase1",
                function() return not validPurchase() end)
            if outside then
                character = outside.character -- Teleport có thể tạo Character mới; chỉ rebind sau quan sát ngoài đảo.
            else
                failure = "Chưa xác nhận rời Submerged: " .. tostring(exitReason)
            end
        end
        if not failure and character and validPurchase() then
            setStep("phaseOne", "working", "Chưa có Dragon Talon. Đang tween đến Uzoth (KaitunV4 190 studs/s)...")
            local movedOk, arrived = pcall(Movement.waitFor, CONFIG.uzoth, nil, 10, function() return not validPurchase() end)
            if not movedOk then Movement.cancel() end
            if not arrived or not movedOk then
                failure = movedOk and "Không đến được Uzoth hoặc vị trí chưa ổn định."
                    or ("Tween KaitunV4 lỗi: " .. tostring(arrived))
            elseif validPurchase() then
                if not Talon.find() then
                    setStep("phaseOne", "working", "Đã đến Uzoth; đang kiểm tra và mua Dragon Talon...")
                    local safe, ok, reason = pcall(purchaseTalon, validPurchase)
                    if not safe then failure = "Lỗi trong luồng mua: " .. tostring(ok)
                    elseif not ok then failure = reason
                    else
                        waitForCondition(4, function() return Talon.find() ~= nil end)
                        if not Talon.find() then failure = "Đã gửi lệnh mua nhưng chưa thấy Tool Dragon Talon; không báo DONE." end
                    end
                end
            end
        end
        if generation ~= flow.phaseSerial or not alive then return end
        flow.phaseBusy = false
        if failure and characterReady() and SeaDetector.read().number == 3
            and currentTeamName() == CONFIG.team and not Talon.find() then
            flow.phaseBlocked = failure
        end
        refreshPhase()
    end)
end

local function farmActive(generation)
    if not BeltHost.phase1Allowed() or not flow.farmBusy or flow.farmSerial ~= generation
        or steps.sea.state ~= "done" or steps.team.state ~= "done"
        or steps.character.state ~= "done" or flow.travelBusy or flow.teamBusy then return false end
    local tool = Talon.find()
    local mastery = Talon.mastery(tool)
    return tool ~= nil and mastery ~= nil and mastery < CONFIG.masteryTarget
end

stopFarmPrep = function()
    if not flow.farmBusy then return end
    flow.farmSerial = flow.farmSerial + 1
    Movement.cancel()
    Bones.releaseHover(flow.farm and flow.farm.combatState)
    Bones.releaseMobs()
    attackCore.lockedTargets = {}
    flow.farmBusy = false
    flow.farm = nil
end

startFarmPrep = function()
    if flow.farmBusy or not BeltHost.phase1Allowed() then return end
    flow.farmSerial = flow.farmSerial + 1
    local generation = flow.farmSerial
    local combatState = {}
    local farm = {
        note = "Đang chuẩn bị cụm Bones...", moving = false, stage = "patrol", targetName = nil, targetMob = nil,
        equipped = false, buso = false, mobs = 0, types = 0, combatState = combatState,
        hpSeen = setmetatable({}, { __mode = "k" }), firstSentAt = nil, noDamage = false,
        lastAttackPath = nil, lastCombatWarning = 0,
    }
    flow.farmBusy, flow.farm = true, farm
    Bones.prepareFastAttack() -- Lấy seed/remote nền trước khi tới cụm Bones.
    if not farmActive(generation) then
        if flow.farmSerial == generation then stopFarmPrep() end
        return
    end

    local function retireIfStopped()
        if flow.farmSerial ~= generation or not flow.farmBusy then return end
        stopFarmPrep() -- Mất Tool/Level thoáng qua vẫn phải thả BodyVelocity và cho phép chạy lại.
        if alive and characterReady() and SeaDetector.read().number == 3
            and currentTeamName() == CONFIG.team then
            task.defer(function() if alive then refreshPhase() end end)
        end
    end

    -- Không nhận nhiệm vụ (HauntedQuest1/2): tuần tra các cụm Bones khi vắng quái,
    -- dừng tuần tra ngay khi thấy quái, tự cầm Dragon Talon + bật Buso và đánh.
    task.spawn(function()
        local clusterIndex = 1
        local lastUiAt, lastStage = 0, nil
        local function syncFarmUi(force)
            local now = tick()
            if force or farm.stage ~= lastStage or (now - lastUiAt) >= 0.5 then
                lastStage = farm.stage
                lastUiAt = now
                refreshPhase()
            end
        end

        while farmActive(generation) do
                local mobs, mobCount, mobTypes = Bones.findMobs()
                farm.mobs, farm.types = mobCount, mobTypes
                local character = characterReady()
                local root = character and character:FindFirstChild("HumanoidRootPart")
                local hpDrops = Bones.observeDamage(farm.targetMob, farm.hpSeen, root and root.Position)
                if hpDrops > 0 and farm.firstSentAt then
                    farm.firstSentAt = tick()
                    farm.noDamage = false
                    farm.note = "HP mục tiêu giảm trên client; chưa xác định nguồn gây damage."
                end
                farm.equipped = select(1, Talon.equip())
                farm.buso = Bones.ensureBuso()
                Bones.tryBuySurprise()

                if mobCount > 0 then
                    -- Giữ nguyên instance mục tiêu tới khi chết/mất stream; không chọn lại giữa đám quái chồng lên nhau.
                    local target = farm.targetMob
                    local stillVisible = false
                    for _, mob in ipairs(mobs) do
                        if mob == target then stillVisible = true; break end
                    end
                    if not stillVisible then
                        target = Bones.nearestMob(mobs, root and root.Position or CONFIG.bonesAnchor.Position)
                        farm.targetMob = target
                        farm.hpSeen = setmetatable({}, { __mode = "k" })
                        farm.firstSentAt = nil
                        farm.noDamage = false
                        farm.lastAttackPath = nil
                    end
                    if target then
                        farm.moving = false
                        farm.targetName = target.Name
                        Bones.groupMobs(mobs, target)
                        local inRange = Bones.holdPositions(target, combatState)
                        if not farmActive(generation) then break end
                        if inRange then
                            local sent, reason = Bones.attackMobs(target, mobs)
                            if sent then
                                if not farm.firstSentAt then farm.firstSentAt = tick() end
                                local previousPath = farm.lastAttackPath
                                farm.lastAttackPath = reason
                                if reason == "sendhits_unverified" and previousPath ~= reason then
                                    farm.note = "Đã gửi đủ đường đánh; đang chờ HP quái giảm để xác nhận."
                                end
                            end
                            local currentPath = reason == "cooldown" and farm.lastAttackPath or reason
                            if farm.firstSentAt and tick() - farm.firstSentAt >= (CONFIG.noDamageSeconds or 8) then
                                farm.noDamage = true
                                farm.note = "Đã gửi " .. tostring(farm.lastAttackPath or "chưa rõ")
                                    .. " nhưng HP quái không giảm; kiểm tra log [DracoCombat]."
                                if tick() - farm.lastCombatWarning >= 10 then
                                    farm.lastCombatWarning = tick()
                                    warn("[DracoCombat] NO_DAMAGE: path=" .. tostring(farm.lastAttackPath or "unknown")
                                        .. "; chưa thấy HP quái giảm trên client.")
                                end
                            end
                            if farm.noDamage then
                                farm.stage = "no_damage"
                            elseif currentPath == "register_only_unverified" or currentPath == "register_only_error" then
                                farm.stage = "combat_partial"
                                farm.note = "Chỉ gửi cặp Register; đường bổ sung chưa sẵn sàng/lỗi; HP chưa xác nhận."
                                if tick() - farm.lastCombatWarning >= 10 then
                                    farm.lastCombatWarning = tick()
                                    warn("[DracoCombat] PARTIAL: " .. currentPath .. "; không xác nhận damage.")
                                end
                            elseif reason == "register_remote_missing" or reason == "tool_or_target_not_ready"
                                or reason == "tool_not_ready" or reason == "no_close_target"
                                or reason == "combat_unavailable" or reason == "buso_pending" then
                                farm.stage = "combat_setup"
                                farm.note = "Combat chưa sẵn sàng: " .. reason .. "; chưa gửi đủ đường đánh."
                                if tick() - farm.lastCombatWarning >= 10 then
                                    farm.lastCombatWarning = tick()
                                    warn("[DracoCombat] COMBAT_SETUP: " .. reason)
                                end
                            elseif reason == "remote_error" then
                                farm.stage = "combat_error"
                                farm.note = "Lỗi gửi remote; chưa xác nhận damage."
                                if tick() - farm.lastCombatWarning >= 10 then
                                    farm.lastCombatWarning = tick()
                                    warn("[DracoCombat] REMOTE_ERROR: một lời gọi combat thất bại.")
                                end
                            else
                                farm.stage = "attack"
                            end
                        else
                            farm.stage = "approach"
                        end
                        syncFarmUi(false)
                        task.wait(inRange and 0.06 or 0.12)
                    else
                        task.wait(0.2)
                    end
                else
                    Bones.releaseHover(combatState)
                    Bones.releaseMobs()
                    combatState.movePos = nil
                    farm.targetMob = nil
                    farm.firstSentAt = nil
                    farm.noDamage = false
                    farm.lastAttackPath = nil
                    local clusters = CONFIG.bonesClusters or { { name = "Trung tâm Bones", cf = CONFIG.bonesAnchor } }
                    local cluster = clusters[clusterIndex]
                    clusterIndex = (clusterIndex % #clusters) + 1
                    farm.stage = "patrol"
                    farm.targetName = cluster.name
                    farm.moving = true
                    syncFarmUi(true)
                    pcall(Movement.waitFor, cluster.cf, nil, 14, function()
                        if not farmActive(generation) then return true end
                        local _, count = Bones.findMobs()
                        return count > 0
                    end)
                    if not farmActive(generation) then break end
                    farm.moving = false
                    farm.buso = Bones.hasBuso()
                    local _, count, types = Bones.findMobs()
                    farm.mobs, farm.types = count, types
                    syncFarmUi(true)
                    if count == 0 then task.wait(0.4) end
                end
        end
        retireIfStopped()
    end)
end

-- HostDrain reader: giữ rào chắn chạy lại cho Phase 1 và worker/IO/RPC Purple.
local bootstrapState = { running = false, inventoryResolved = false, workersStarted = false }
do
    HostDrainEntry.readPending = function()
        if remoteInFlight then return true, "CommF_ cũ chưa trả" end
        if busoBusy or bonesBuyBusy then return true, "Callback Buso/Bones cũ chưa kết thúc" end
        if flow.travelBusy or flow.teamBusy then return true, "Luồng Sea/Team chưa kết thúc" end
        if HopService:HasPending() then return true, "HopService cũ còn worker/RPC thật chưa kết thúc" end
        if SharedInventoryService:HasPending() then return true, "SharedInventory cũ còn reader thật chưa kết thúc" end
        if SubmergedExit:HasPending() then return true, "Submerged exit cũ còn tween/RPC thật chưa kết thúc" end
        if WhiteService:HasPending() then return true, "White cũ còn worker/RPC thật chưa kết thúc" end
        if YellowService:HasPending() then return true, "Yellow cũ còn worker/tween/prep/RPC thật chưa kết thúc" end
        if OrangeService:HasPending() then return true, "Orange cũ còn worker/HTTP/native trade thật chưa kết thúc" end
        if GreenService:HasPending() then return true, "Green cũ còn worker/tàu/RPC thật chưa kết thúc" end
        if BlueService:HasPending() then return true, "Blue cũ còn worker/HTTP/RPC thật chưa kết thúc" end
        if RedService:HasPending() then return true, "Red cũ còn worker/tàu/RPC thật chưa kết thúc" end
        if PurpleService:HasPending() then return true, "Purple cũ còn worker/IO/RPC thật chưa kết thúc" end
        if bootstrapState.running then return true, "Luồng khởi động tuần tự cũ chưa kết thúc" end
        if HostDrainEntry.retired and not HostDrainEntry.closed then
            return true, "Host cũ chưa hoàn tất teardown UI/Movement/Combat"
        end
        return false
    end
end

-- Chỉ Phase 1 phát yêu cầu khi >=9 người; HopService không chứa chính sách của từng phase.
local phaseOneHopWatch = { running = false, done = false }
local function startPhaseOneHopWatch()
    if phaseOneHopWatch.running or phaseOneHopWatch.done then return end
    phaseOneHopWatch.running = true
    task.spawn(function()
        local nextCheckAt = 0 -- Kiểm tra ngay khi Phase 1 sẵn sàng, sau đó cách nhau 60 giây.
        while alive and currentHostDrain() and not phaseOneHopWatch.done do
            local tool = Talon.find()
            local mastery = Talon.mastery(tool)
            if tool and mastery and mastery >= CONFIG.masteryTarget then
                phaseOneHopWatch.done = true -- Tool thật + Level >=500; không suy từ response mua.
                break
            end
            if tick() >= nextCheckAt and BeltHost.phase1Allowed()
                and steps.sea.state == "done" and steps.team.state == "done" and steps.character.state == "done"
                and SeaDetector.read().number == 3 and currentTeamName() == CONFIG.team
                and not flow.travelBusy and not flow.teamBusy then
                nextCheckAt = tick() + PHASE_ONE_HOP_CONFIG.CheckSeconds
                local count = #Players:GetPlayers()
                phaseOneHopWatch.lastCount, phaseOneHopWatch.nextCheckAt = count, nextCheckAt
                phaseOneHopWatch.lastCheckAt = nextCheckAt - PHASE_ONE_HOP_CONFIG.CheckSeconds
                if count >= PHASE_ONE_HOP_CONFIG.CrowdedAt then
                    HopService:Request("Phase1", ("Server %d người (>=9); Banana quét 100 trang, random trong nhóm ít người nhất."):format(count))
                end
            end
            task.wait(0.25)
        end
        phaseOneHopWatch.running = false
    end)
end

refreshPhase = function()
    if not BeltHost.phase1Allowed() then
        if not currentHostDrain() then return end -- Host cũ đã retired, không chạm UI/worker cũ.
        local _, reason = retainedHostPending()
        if HostDrain.blockedReason then
            setStep("phaseOne", "blocked", "HostDrain: " .. HostDrain.blockedReason)
        else
            setStep("phaseOne", "wait", "Chờ khởi động cơ bản: HostDrain · "
                .. tostring(reason or "chưa đăng ký readPending"))
        end
        return
    end
    if steps.sea.state ~= "done" or steps.team.state ~= "done"
        or steps.character.state ~= "done" or flow.travelBusy or flow.teamBusy then
        stopFarmPrep()
        if flow.phaseBusy then
            flow.phaseSerial = flow.phaseSerial + 1
            flow.phaseBusy = false
            Movement.cancel()
        end
        local reason = steps.sea.state ~= "done" and steps.sea.detail
            or (steps.team.state ~= "done" and steps.team.detail
                or (steps.character.state ~= "done" and steps.character.detail
                    or "Đang chờ Sea/Team hoàn tất yêu cầu."))
        setStep("phaseOne", "wait", "Chờ khởi động cơ bản: " .. reason)
        return
    end
    startPhaseOneHopWatch() -- Arm một lần, trước khi mua/farm có thể yield; không gắn farmSerial.
    local tool = Talon.find()
    if tool then
        flow.phaseBlocked = nil
        if flow.phaseBusy then
            flow.phaseSerial = flow.phaseSerial + 1
            flow.phaseBusy = false
            Movement.cancel()
        end
        local mastery = Talon.mastery(tool)
        if mastery == nil then
            stopFarmPrep()
            setStep("phaseOne", "wait", "Đã có Dragon Talon; đang chờ dữ liệu Level để đọc mastery.")
        elseif mastery >= CONFIG.masteryTarget then
            phaseOneHopWatch.done = true -- Không phát yêu cầu mới; hop đã nhận vẫn tiếp tục.
            stopFarmPrep()
            setStep("phaseOne", "done", ("Dragon Talon ✓ · Mastery %d/%d. Đọc inventory để nhận diện Dojo Trainer Belt."):format(
                mastery, CONFIG.masteryTarget))
        else
            if not flow.farmBusy then startFarmPrep() end
            local farm = flow.farm
            if farm then
                local action = "chuẩn bị cụm Bones"
                if farm.stage == "attack" then
                    action = "đã gửi đòn tới " .. tostring(farm.targetName or "quái Bones") .. " (chưa xác nhận HP)"
                elseif farm.stage == "no_damage" then
                    action = "HP quái đứng yên; đang ghi cảnh báo để kiểm tra"
                elseif farm.stage == "combat_partial" then
                    action = "mới gửi một phần đường đánh; chưa xác nhận HP"
                elseif farm.stage == "combat_setup" then
                    action = "chờ combat sẵn sàng; không nhận là đã đánh"
                elseif farm.stage == "combat_error" then
                    action = "lỗi gửi combat; xem log [DracoCombat]"
                elseif farm.stage == "approach" then
                    action = "áp sát " .. tostring(farm.targetName or "quái Bones")
                elseif farm.stage == "patrol" then
                    action = "tuần tra " .. tostring(farm.targetName or "cụm Bones")
                end
                local working = farm.moving or farm.stage == "attack" or farm.stage == "approach"
                setStep("phaseOne", working and "working" or "wait",
                    ("Dragon Talon ✓ · Mastery %d/%d. %s\n%s · Cầm: %s · Buso: %s · Thấy %d quái (%d/4 loại). Không nhận nhiệm vụ."):format(
                        mastery, CONFIG.masteryTarget, utf8Prefix(farm.note, 95), action,
                        farm.equipped and "Có" or "Chưa", farm.buso and "Bật" or "Chờ", farm.mobs, farm.types))
            end
        end
        return
    end
    stopFarmPrep()
    if not player:FindFirstChildOfClass("Backpack") then
        setStep("phaseOne", "wait", "Đang chờ Backpack load trước khi xác nhận chưa có Dragon Talon.")
    elseif flow.phaseBlocked then
        setStep("phaseOne", "blocked", flow.phaseBlocked .. " Bấm Thử lại khi sẵn sàng.")
    elseif flow.phaseBusy then
        -- Giữ chi tiết tween/mua do luồng mua đang cập nhật; không khởi tạo thêm.
        return
    else
        setStep("phaseOne", "working", "Chưa có Dragon Talon; chuẩn bị đến Uzoth.")
        startPurchase()
    end
end

-- Retry đánh thức nền tảng Phase 1 & đọc Inventory/nhận diện Phase; quá 15s tự reload 1 lần.
local bindGear
local startupWatch = { readySince = nil, nextRetryAt = 0, restarting = false, lastError = nil }
local STARTUP_WAIT_PREFIX = "Chờ khởi động cơ bản:"
local function phaseOneStartupWaiting()
    local step = steps.phaseOne
    if step.state ~= "wait" or type(step.detail) ~= "string" then return false end
    return step.detail:sub(1, #STARTUP_WAIT_PREFIX) == STARTUP_WAIT_PREFIX
        or step.detail == "Đang chờ Backpack load trước khi xác nhận chưa có Dragon Talon."
        or step.detail == "Đã có Dragon Talon; đang chờ dữ liệu Level để đọc mastery."
end
local function inventoryStartupWaiting()
    if bootstrapState.inventoryResolved then return false end
    local snap = SharedInventoryService:GetSnapshot()
    if snap.valid then
        bootstrapState.inventoryResolved = true
        return false
    end
    return not snap.blocked
end
local function startupWaiting()
    return phaseOneStartupWaiting() or inventoryStartupWaiting()
end
local function recoverStartup()
    if not alive or not currentHostDrain() or startupWatch.restarting then return end
    if steps.sea.state ~= "done" or steps.team.state ~= "done" or steps.character.state ~= "done"
        or flow.travelBusy or flow.teamBusy or not startupWaiting() then
        startupWatch.readySince = nil
        return
    end
    local now = os.clock()
    startupWatch.readySince = startupWatch.readySince or now
    if now >= startupWatch.nextRetryAt then
        startupWatch.nextRetryAt = now + CONFIG.startupRetrySeconds
        if phaseOneStartupWaiting() and player:FindFirstChildOfClass("Backpack") then
            pcall(bindGear)
        end
        local ok, err = pcall(refreshPhase)
        if not ok then
            local message = tostring(err)
            if startupWatch.lastError ~= message then warn("[DracoStartup] Retry lỗi: " .. message) end
            startupWatch.lastError = message
        else
            startupWatch.lastError = nil
        end
        if SharedInventoryService:GetSnapshot().valid then
            bootstrapState.inventoryResolved = true
            steps.dojo = DojoBeltProgress:Resolve(SharedInventoryService:GetSnapshot())
        end
    end
    if not startupWaiting() or now - startupWatch.readySince < CONFIG.startupStallSeconds then return end

    local pending = retainedHostPending()
    if pending then return end -- Request/worker cũ chưa trả: chờ thật, không giả vờ đã drain.
    if restartCount >= CONFIG.startupReloadMax then
        local stallTarget = phaseOneStartupWaiting() and "nền tảng Phase 1" or "đọc Inventory / nhận diện Phase"
        setStep("phaseOne", "blocked", "Vẫn kẹt " .. stallTarget .. " sau một lần tự reload; xem log [DracoStartup].")
        return
    end

    startupWatch.restarting = true
    setStep("phaseOne", "working", "Khởi động kẹt 15 giây; đang reload toàn script (1/1)...")
    task.defer(function()
        if not alive or not currentHostDrain() then return end
        local closed, closeError = pcall(function() ui.gui:Destroy() end)
        if not closed then
            startupWatch.restarting = false
            setStep("phaseOne", "blocked", "Không đóng được host cũ: " .. tostring(closeError))
            return
        end
        local ok, result = pcall(runDraco, restartCount + 1)
        if not ok or not result then
            warn("[DracoStartup] Reload thất bại: " .. tostring(ok and "bootstrap dừng trước khởi tạo" or result))
        end
    end)
end

refreshCharacter = function()
    if not alive then return end
    if flow.characterRemoving or not characterReady() then
        setStep("character", "wait", "Chờ nhân vật, Humanoid và HumanoidRootPart sẵn sàng.")
    else
        setStep("character", "done", "Nhân vật còn sống và có HumanoidRootPart.")
    end
    refreshPhase()
end

-- [11] EVENTS & DỌN DẸP ----------------------------------------------------
local connections, dataConnections, gearConnections, toolConnections, characterConnections = {}, {}, {}, {}, {}
local raceConnection, cameraConnection, currentOverview
local function watch(group, signal, callback)
    group[#group + 1] = signal:Connect(callback)
end
local function clear(group)
    for i = #group, 1, -1 do
        group[i]:Disconnect()
        group[i] = nil
    end
end
local function resizeDashboard()
    if not alive then return end
    local camera = workspace.CurrentCamera
    local size = camera and camera.ViewportSize
    if not size or size.X <= 0 or size.Y <= 0 then return end
    ui.scale.Scale = math.min(1, (size.X - 36) / 820, (size.Y - 48) / 525)
end
local function bindDashboardCamera()
    if cameraConnection then cameraConnection:Disconnect(); cameraConnection = nil end
    local camera = workspace.CurrentCamera
    if camera then
        cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(resizeDashboard)
    end
    resizeDashboard()
end
local function renderOverview()
    if not alive then return end
    currentOverview = Overview.read()
    View.renderOverview(ui, currentOverview)
end
local function renderRuntimeStatus()
    if not alive or not currentHostDrain() then return end
    steps.dojo = DojoBeltProgress:Resolve(SharedInventoryService:GetSnapshot())
    steps.white = WhiteService:GetSnapshot() -- Chỉ đọc cache đã đóng dấu; không IO/RPC.
    steps.yellow = YellowService:GetSnapshot()
    steps.orange = OrangeService:GetSnapshot()
    steps.green = GreenService:GetSnapshot()
    steps.blue = BlueService:GetSnapshot()
    steps.purple = PurpleService:GetSnapshot() -- Chỉ đọc cache đã đóng dấu; không IO/RPC.
    steps.red = RedService:GetSnapshot()
    View.renderSteps(ui, steps)
    View.renderRuntimeStatus(ui, steps, HopService:GetStatus(), phaseOneHopWatch)
    if currentOverview then View.renderInventory(ui, currentOverview.inventory) end
end
local function bindRace()
    if not alive then return end
    if raceConnection then raceConnection:Disconnect(); raceConnection = nil end
    local race = findRaceValue(player)
    if race then raceConnection = race:GetPropertyChangedSignal("Value"):Connect(renderOverview) end
    renderOverview()
end
local function bindData()
    if not alive then return end
    clear(dataConnections)
    local data = player:FindFirstChild("Data")
    if data then
        local function onRaceChild(child)
            if child.Name == "Race" then bindRace() end
        end
        watch(dataConnections, data.ChildAdded, onRaceChild)
        watch(dataConnections, data.ChildRemoved, onRaceChild)
    end
    bindRace()
end
local function bindTools()
    if not alive then return end
    clear(toolConnections)
    Inventory.visitContainers(player, function(container)
        for _, tool in ipairs(container:GetChildren()) do
            if tool:IsA("Tool") then
                local function toolChanged()
                    renderOverview()
                    task.defer(refreshPhase)
                end
                watch(toolConnections, tool:GetPropertyChangedSignal("ToolTip"), toolChanged)
                watch(toolConnections, tool:GetPropertyChangedSignal("Name"), toolChanged)
                local function levelChanged(child)
                    if child.Name == "Level" then bindTools(); task.defer(refreshPhase) end
                end
                watch(toolConnections, tool.ChildAdded, levelChanged)
                watch(toolConnections, tool.ChildRemoved, levelChanged)
                local level = tool:FindFirstChild("Level")
                if level and (level:IsA("IntValue") or level:IsA("NumberValue") or level:IsA("StringValue")) then
                    watch(toolConnections, level:GetPropertyChangedSignal("Value"), toolChanged)
                end
            end
        end
    end)
    renderOverview()
end
bindGear = function()
    if not alive then return end
    clear(gearConnections)
    Inventory.visitContainers(player, function(container)
        local function onToolChild(child)
            if child:IsA("Tool") then
                bindTools()
                -- Chuyển Tool giữa Character/Backpack có một nhịp không nằm ở đâu.
                task.defer(refreshPhase)
            end
        end
        watch(gearConnections, container.ChildAdded, onToolChild)
        watch(gearConnections, container.ChildRemoved, onToolChild)
    end)
    bindTools()
end
local function bindCharacterReady()
    if not alive then return end
    clear(characterConnections)
    local character = player.Character
    if character then
        local function onCharacterChild(child)
            if child:IsA("Humanoid") or child.Name == "HumanoidRootPart" then
                bindCharacterReady()
            end
        end
        watch(characterConnections, character.ChildAdded, onCharacterChild)
        watch(characterConnections, character.ChildRemoved, onCharacterChild)
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if humanoid then
            watch(characterConnections, humanoid.HealthChanged, function(health)
                if health <= 0 then
                    YellowService:PauseActor(character)
                    OrangeService:PauseActor(character)
                    GreenService:PauseActor(character)
                    BlueService:PauseActor(character)
                    RedService:PauseActor(character)
                end
                refreshCharacter()
            end)
        end
    end
    bindGear()
    refreshCharacter()
end

watch(connections, player:GetAttributeChangedSignal("Race"), renderOverview)
local runtimeUiElapsed = 0
watch(connections, RunService.Heartbeat, function(delta)
    runtimeUiElapsed = runtimeUiElapsed + delta
    if runtimeUiElapsed < 0.25 then return end
    runtimeUiElapsed = 0
    SubmergedExit:ObserveOutside() -- Hai mẫu actor thật, không RPC/không tween.
    steps.dojo = DojoBeltProgress:Resolve(SharedInventoryService:GetSnapshot())
    steps.blue = BlueService:GetSnapshot()
    steps.red = RedService:GetSnapshot()
    renderRuntimeStatus() -- Cache/status only; không gọi module, remote hay bắt đầu task Dojo.
    recoverStartup() -- Retry gate riêng; watchdog 15s chỉ reload nếu không còn pending thật.
end)
watch(connections, workspace:GetPropertyChangedSignal("CurrentCamera"), bindDashboardCamera)
watch(connections, player:GetPropertyChangedSignal("Team"), function()
    refreshTeam()
    refreshSea() -- Sau khi team được xác nhận, tiếp tục travel nếu đang ở Sea 1/2.
end)
watch(connections, player.CharacterAdded, function()
    flow.characterRemoving = false
    bindCharacterReady()
end)
watch(connections, player.CharacterRemoving, function(character)
    flow.characterRemoving = true
    WhiteService:PauseActor()
    YellowService:PauseActor(character)
    OrangeService:PauseActor(character)
    GreenService:PauseActor(character)
    BlueService:PauseActor(character)
    RedService:PauseActor(character)
    flow.phaseSerial = flow.phaseSerial + 1
    flow.phaseBusy = false
    stopFarmPrep()
    Movement.cancel()
    refreshCharacter()
end)
watch(connections, player:GetPropertyChangedSignal("Character"), bindCharacterReady)
watch(connections, player.ChildAdded, function(child)
    if child.Name == "Data" then bindData() end
    if child:IsA("Backpack") then bindGear(); task.defer(refreshPhase) end
end)
watch(connections, player.ChildRemoved, function(child)
    if child.Name == "Data" then bindData() end
    if child:IsA("Backpack") then bindGear(); task.defer(refreshPhase) end
end)
watch(connections, playerGui.DescendantAdded, function(child)
    if child.Name == "ChooseTeam" and currentTeamName() ~= CONFIG.team and flow.teamBlocked then
        flow.teamBlocked = nil -- UI chọn team vừa xuất hiện sau khi thất bại: thử lại một đợt.
        refreshTeam()
    end
end)
watch(connections, ui.query:GetPropertyChangedSignal("Text"), function()
    if alive and currentOverview then View.renderInventory(ui, currentOverview.inventory) end
end)
watch(connections, ui.hide.Activated, function()
    ui.panel.Visible = false
    ui.restore.Visible = true
end)
watch(connections, ui.restore.Activated, function()
    ui.restore.Visible = false
    ui.panel.Visible = true
end)
watch(connections, ui.retry.Activated, function()
    if steps.sea.state == "blocked" or steps.team.state == "blocked" then
        flow.travelBlocked, flow.teamBlocked = nil, nil
        refreshSea()
    elseif steps.phaseOne.state == "blocked" then
        flow.phaseBlocked = nil
        refreshPhase()
    elseif steps.character.state == "blocked" then
        refreshCharacter()
    elseif steps.white and steps.white.state == "blocked" then
        WhiteService:Retry() -- Không bỏ permission hoặc claim mơ hồ.
        steps.white = WhiteService:GetSnapshot()
        View.renderSteps(ui, steps)
    elseif steps.yellow and steps.yellow.state == "blocked" then
        YellowService:Retry()
        steps.yellow = YellowService:GetSnapshot()
        View.renderSteps(ui, steps)
    elseif steps.orange and steps.orange.state == "blocked" then
        OrangeService:Retry()
        steps.orange = OrangeService:GetSnapshot()
        View.renderSteps(ui, steps)
    elseif steps.green and steps.green.state == "blocked" then
        GreenService:Retry()
        steps.green = GreenService:GetSnapshot()
        View.renderSteps(ui, steps)
    elseif steps.blue and steps.blue.state == "blocked" then
        BlueService:Retry()
        steps.blue = BlueService:GetSnapshot()
        View.renderSteps(ui, steps)
    elseif steps.red and steps.red.state == "blocked" then
        RedService:Retry()
        steps.red = RedService:GetSnapshot()
        View.renderSteps(ui, steps)
    end
end)
watch(connections, ui.gui.Destroying, function()
    alive = false
    bootstrapState.running = false
    HopService:Destroy() -- Lifecycle UI/Host, không phải đổi phase hay kết thúc Phase 1.
    SharedInventoryService:Destroy()
    SubmergedExit:Destroy() -- Không xóa ledger teleport mơ hồ hoặc RPC còn pending.
    WhiteService:Destroy() -- Fence White worker/Dojo/transport; giữ pending RPC thật cho HostDrain.
    YellowService:Destroy()
    OrangeService:Destroy()
    GreenService:Destroy()
    BlueService:Destroy()
    RedService:Destroy()
    PurpleService:Destroy() -- Fence local worker; giữ pending thật cho HostDrain.
    HostDrainEntry.retired = true -- Fence this owner; its live reader remains until teardown completes.
    if raceConnection then raceConnection:Disconnect(); raceConnection = nil end
    if cameraConnection then cameraConnection:Disconnect(); cameraConnection = nil end
    flow.phaseSerial = flow.phaseSerial + 1
    stopFarmPrep()
    Movement.cancel()
    for _, tween in ipairs(ui.phaseOne.tweens) do tween:Cancel() end
    clear(toolConnections)
    clear(gearConnections)
    clear(characterConnections)
    clear(dataConnections)
    clear(connections)
    HostDrainEntry.closed = true -- Only completed teardown, never a timeout, releases this lifecycle fence.
end)

-- [12] START — Tuần tự từng bước: (1) Nền tảng Sea/Team/Character/Phase 1 -> (2) Đọc túi & nhận diện Phase -> (3) Bật workers & presence.
View.renderSteps(ui, steps)
bindDashboardCamera()
bindData()
bindCharacterReady()
refreshSea()
renderRuntimeStatus()

bootstrapState.running = true
task.spawn(function()
    local function finishBootstrap()
        bootstrapState.running = false
    end
    if not alive or not currentHostDrain() then finishBootstrap(); return end

    -- Tổng cửa sổ chờ bước load đầu (10s < startupStallSeconds 15s); nếu vẫn kẹt tới 15s, recoverStartup sẽ tự reload toàn script.
    local bootstrapDeadline = os.clock() + 10
    local nextRetry = os.clock() + CONFIG.startupRetrySeconds

    -- Bước 1: Tại Sea 3, chốt xong nền tảng Sea / Team / Character / kiểm tra Dragon Talon Phase 1 trước.
    while alive and currentHostDrain() and SeaDetector.read().number == 3 and os.clock() < bootstrapDeadline do
        if steps.sea.state == "done" and steps.team.state == "done" and steps.character.state == "done"
            and not phaseOneStartupWaiting() and not remoteInFlight and not busoBusy then
            break
        end
        if os.clock() >= nextRetry then
            nextRetry = os.clock() + CONFIG.startupRetrySeconds
            if player:FindFirstChildOfClass("Backpack") then pcall(bindGear) end
            pcall(refreshCharacter)
        end
        task.wait(0.1)
    end
    if not alive or not currentHostDrain() then finishBootstrap(); return end

    -- Bước 2: Đọc snapshot túi đồ đầu tiên và nhận diện chính xác Phase / Task trước khi mở các phase worker.
    SharedInventoryService:Start()
    local invDeadline = SeaDetector.read().number == 3 and bootstrapDeadline or math.min(bootstrapDeadline, os.clock() + 2)
    while alive and currentHostDrain() and os.clock() < invDeadline do
        local snap = SharedInventoryService:GetSnapshot()
        if snap.valid then
            bootstrapState.inventoryResolved = true
            break
        end
        if snap.blocked then break end
        if SeaDetector.read().number == 3 and phaseOneStartupWaiting() and os.clock() >= nextRetry then
            nextRetry = os.clock() + CONFIG.startupRetrySeconds
            if player:FindFirstChildOfClass("Backpack") then pcall(bindGear) end
            pcall(refreshPhase)
        end
        task.wait(0.1)
    end
    if not alive or not currentHostDrain() then finishBootstrap(); return end

    if SharedInventoryService:GetSnapshot().valid then
        bootstrapState.inventoryResolved = true
    end
    steps.dojo = DojoBeltProgress:Resolve(SharedInventoryService:GetSnapshot())
    if SeaDetector.read().number == 3 and phaseOneStartupWaiting() then
        pcall(refreshPhase)
    end

    -- Bước 3: Bật tuần tự các phase worker local trước, sau cùng mới bật presence/điều phối server.
    WhiteService:Start() -- Phase 1 DONE + inventory thiếu White → tự vào P2T1.
    YellowService:Start() -- Inventory White → P2T2; chỉ inventory Yellow mới hoàn thành.
    GreenService:Start() -- Inventory White+Yellow+Orange → P3T1; chỉ inventory Green mới hoàn thành.
    BlueService:Start() -- Inventory Green cao nhất → P3T2; ghép cặp 2 nick qua Sever local, đủ 2 Blue mới đóng team.
    RedService:Start() -- Phase 4 / Task 1 / Red: P4T1 nguyên biển + Dojo Request/Claim Red.
    PurpleService:Start() -- Checkpoint Blue cao nhất mới cho phép đọc mốc/Progress/quest/di chuyển.
    OrangeService:Start() -- Presence mọi phase; chỉ actual P2T3 được điều phối ghép trade.
    bootstrapState.workersStarted = true
    renderRuntimeStatus()
    finishBootstrap()
end)
return true
end

runDraco(0)
