-- Obsidian : fichier unique client + serveur. La branche serveur se place dans ServerScriptService.
--[[
    TIAGO / Control Space V3 — dock et interface repensee
    LocalScript -> à mettre dans StarterPlayer > StarterPlayerScripts

- Touche par défaut menu : RightShift (modifiable dans l'onglet Menu)
- Touche par défaut Freecam : C (modifiable dans l'onglet Main)

FICHIER UNIQUE : ce même code contient la partie serveur (invisibilité pour tout le monde)
et la partie client (menu). Il détecte tout seul où il tourne.
Colle-le dans :
  1) StarterPlayer > StarterPlayerScripts  (en LocalScript)  -> le menu
  2) ServerScriptService                   (en Script)       -> l'invisibilité pour tous
]]

----------------------------------------------------------------
-- PARTIE SERVEUR (ne s'exécute que dans le Script de ServerScriptService)
----------------------------------------------------------------
if game:GetService("RunService"):IsServer() then
	local PlayersS = game:GetService("Players")
	local RepStorage = game:GetService("ReplicatedStorage")

	local event = RepStorage:FindFirstChild("TiagoInvisEvent")
	if not event then
		event = Instance.new("RemoteEvent")
		event.Name = "TiagoInvisEvent"
		event.Parent = RepStorage
	end

	event:SetAttribute("TiagoInvisibilitySupported",true)
	local wanted,saved,addedConn,lastFire,savedCharacter,queued={},{},{},{},{},{}

	local function shouldHide(inst)
		return (inst:IsA("BasePart") or inst:IsA("Decal")) and inst.Name ~= "HumanoidRootPart"
	end

	local function hide(plr, inst)
		if not shouldHide(inst) then return end
		saved[plr] = saved[plr] or {}
		if saved[plr][inst] == nil then
			saved[plr][inst] = inst.Transparency
		end
		inst:SetAttribute("TiagoInvisOriginal",saved[plr][inst])
		inst.Transparency = 1
	end

	local function apply(plr, on)
		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")

		if addedConn[plr] then
			addedConn[plr]:Disconnect()
			addedConn[plr] = nil
		end

		if on then
			if not char then return end
			saved[plr] = {};savedCharacter[plr]=char
			for _, d in ipairs(char:GetDescendants()) do
				hide(plr, d)
			end
			addedConn[plr] = char.DescendantAdded:Connect(function(d)
				if wanted[plr] then
					task.defer(hide, plr, d)
				end
			end)
			if hum then
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			end
		else
			local s = saved[plr]
			if s then
				for inst, original in pairs(s) do
					if inst.Parent then
						inst.Transparency = original;inst:SetAttribute("TiagoInvisOriginal",nil)
					end
				end
			end
			saved[plr] = nil;savedCharacter[plr]=nil
			if hum then
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
			end
		end
	end

	event.OnServerEvent:Connect(function(plr,state)
        if typeof(state)~="boolean" then return end
        if wanted[plr]==state and (not state or savedCharacter[plr]==plr.Character) then return end
        wanted[plr]=state
        local now=os.clock()
        if lastFire[plr] and now-lastFire[plr]<.15 then
            if not queued[plr] then
                queued[plr]=true
                task.delay(.15,function()
                    queued[plr]=nil
                    if plr.Parent==PlayersS then lastFire[plr]=os.clock();apply(plr,wanted[plr]==true) end
                end)
            end
            return
        end
        lastFire[plr]=now;apply(plr,state)
    end)

	PlayersS.PlayerRemoving:Connect(function(plr)
		if addedConn[plr] then addedConn[plr]:Disconnect() end
		addedConn[plr],wanted[plr],saved[plr],lastFire[plr],savedCharacter[plr],queued[plr]=nil,nil,nil,nil,nil,nil
	end)

    -- OBSIDIAN_SERVER_BEGIN
    do
        -- Install as a Script in ServerScriptService of your own experience.
        -- Uses normal server authority; no executor API or hidden property access.
        local Players=game:GetService("Players")
        local ReplicatedStorage=game:GetService("ReplicatedStorage")
        local RunService=game:GetService("RunService")
        local TeleportService=game:GetService("TeleportService")
        local ADMIN_USER_IDS={} -- Optional additional developers, configured on the server.
        local function allowed(player)
            return RunService:IsStudio() or ADMIN_USER_IDS[player.UserId]==true
                or game.CreatorType==Enum.CreatorType.User and player.UserId==game.CreatorId
        end
        local old=ReplicatedStorage:FindFirstChild("TiagoObsidianService")
        if old then old:Destroy() end
        local folder=Instance.new("Folder");folder.Name="TiagoObsidianService"
        folder:SetAttribute("Version",1);folder.Parent=ReplicatedStorage
        local rpc=Instance.new("RemoteFunction");rpc.Name="Request";rpc.Parent=folder
        local states,lastRequest={},{}
        local function finite(value,low,high)
            return type(value)=="number" and value==value and value>=low and value<=high
        end
        local function restore(state)
            if state.humanoid and state.humanoid.Parent and state.savedRotate~=nil then state.humanoid.AutoRotate=state.savedRotate end
            state.humanoid=nil;state.savedRotate=nil
        end
        local function reset(player)
            local state=states[player]
            if state then restore(state) end
            states[player]=nil
        end
        rpc.OnServerInvoke=function(player,action,data)
            if not allowed(player) then return {ok=false,code="forbidden"} end
            if type(action)~="string" then return {ok=false,code="invalid"} end
            local now=os.clock()
            if now-(lastRequest[player] or -math.huge)<.08 then return {ok=false,code="rate_limited"} end
            lastRequest[player]=now
            if action=="hello" then return {ok=true,code="ready",version=1} end
            if action=="stop" then reset(player);return {ok=true,code="stopped"} end
            if action=="movement" then
                if type(data)~="table" or type(data.climb)~="boolean" or type(data.spin)~="boolean"
                    or not finite(data.climbSpeed,5,60) or not finite(data.spinSpeed,10,100)
                    or typeof(data.direction)~="Vector3" or not finite(data.direction.X,-1,1)
                    or not finite(data.direction.Y,-1,1) or not finite(data.direction.Z,-1,1)
                    or data.direction.Magnitude>1.05 then return {ok=false,code="invalid"} end
                local state=states[player] or {}
                state.climb,state.spin=data.climb,data.spin
                state.climbSpeed,state.spinSpeed=data.climbSpeed,data.spinSpeed
                state.direction=Vector3.new(data.direction.X,0,data.direction.Z)
                state.expires=now+3
                states[player]=state
                return {ok=true,code="updated"}
            end
            if action=="join" then
                if type(data)~="table" or type(data.username)~="string" or #data.username<3 or #data.username>20 or not data.username:match("^[%w_]+$") then return {ok=false,code="invalid_username"} end
                local success,userId=pcall(Players.GetUserIdFromNameAsync,Players,data.username)
                if not success then return {ok=false,code="unknown_user"} end
                if Players:GetPlayerByUserId(userId) then return {ok=true,code="already_here"} end
                local ok,current,message,placeId,jobId=pcall(TeleportService.GetPlayerPlaceInstanceAsync,TeleportService,userId)
                if not ok or not finite(placeId,1,1e16) or type(jobId)~="string" or jobId=="" then
                    return {ok=false,code="unavailable"}
                end
                if current or jobId==game.JobId then return {ok=true,code="already_here"} end
                local options=Instance.new("TeleportOptions");options.ServerInstanceId=jobId
                local moved=pcall(TeleportService.TeleportAsync,TeleportService,placeId,{player},options)
                options:Destroy()
                return {ok=moved,code=moved and "started" or "teleport_failed"}
            end
            return {ok=false,code="invalid"}
        end
        local heartbeat=RunService.Heartbeat:Connect(function(dt)
            for player,state in pairs(states) do
                if not player.Parent or os.clock()>state.expires then reset(player);continue end
                local character=player.Character
                local humanoid=character and character:FindFirstChildOfClass("Humanoid")
                local root=character and character:FindFirstChild("HumanoidRootPart")
                if not humanoid or not root or humanoid.Health<=0 or humanoid.Sit or root.Anchored then restore(state);continue end
                if state.humanoid~=humanoid then restore(state);state.humanoid=humanoid;state.savedRotate=humanoid.AutoRotate end
                if state.spin then humanoid.AutoRotate=false else humanoid.AutoRotate=state.savedRotate end
                if state.spin then root.CFrame=root.CFrame*CFrame.Angles(0,math.rad(state.spinSpeed*10)*math.min(dt,.1),0) end
                if state.climb and state.direction.Magnitude>.1 then
                    local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Exclude;params.FilterDescendantsInstances={character};params.RespectCanCollide=true
                    local direction=state.direction.Unit
                    local hit=workspace:Raycast(root.Position,direction*2.7,params)
                    if hit and math.abs(hit.Normal.Y)<.25 and direction:Dot(-hit.Normal)>.5 then
                        local velocity=root.AssemblyLinearVelocity
                        local y=velocity.Y+(state.climbSpeed-velocity.Y)*(1-math.exp(-14*math.min(dt,.1)))
                        root.AssemblyLinearVelocity=Vector3.new(velocity.X,y,velocity.Z)
                    end
                end
            end
        end)
        Players.PlayerRemoving:Connect(function(player) reset(player);lastRequest[player]=nil end)
        local function added(player) player.CharacterAdded:Connect(function() reset(player) end) end
        Players.PlayerAdded:Connect(added)
        for _,player in ipairs(Players:GetPlayers()) do added(player) end
        game:BindToClose(function()
            heartbeat:Disconnect()
            for player in pairs(states) do reset(player) end
        end)
    end
    -- OBSIDIAN_SERVER_END

	return
end

-- Current Obsidian client. Stored once for autoload.
local TIAGO_CLIENT_SOURCE=[========[


local HOVER_SOUND_ID = "rbxassetid://6895079853"
local HOVER_VOLUME = 0.25

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
do
	local environment=type(getgenv)=="function" and getgenv() or _G
	local previous=environment.TiagoUIUnload
	if type(previous)=="function" then pcall(previous,true) end
end

local old = playerGui:FindFirstChild("Tiago")
if old then old:Destroy() end

----------------------------------------------------------------
-- Thème & helpers
----------------------------------------------------------------
-- Typed preference registry. Configurations contain JSON data only.
local Config={bindings={},profiles={},path="TiagoUI-configs-v1.json"}
Config.normalizePreviewAvatar=assert(loadstring([=====[
return function(model)
    local root=model:FindFirstChild("HumanoidRootPart") or model:FindFirstChildWhichIsA("BasePart",true)
    assert(root,"Avatar sans racine")
    local originalRoot=root.CFrame
    local offsets,joints,parts={},{},{}
    local humanoid=model:FindFirstChildOfClass("Humanoid")
    for _,item in ipairs(model:GetDescendants()) do
        if item:IsA("LuaSourceContainer") or item:IsA("Animator") or item:IsA("AnimationController") or item:IsA("BodyMover") or item:IsA("Tool") or item:IsA("BillboardGui") or item:IsA("Highlight") or item:IsA("Sound") or item:IsA("ParticleEmitter") or item:IsA("Trail") then
            item:Destroy()
        elseif item:IsA("Constraint") then
            local ok,a,b=pcall(function() return item.Attachment0,item.Attachment1 end)
            if ok and a and b and a.Parent and b.Parent and a.Parent:IsA("BasePart") and b.Parent:IsA("BasePart") then
                joints[#joints+1]={Part0=a.Parent,Part1=b.Parent,C0=a.CFrame,C1=b.CFrame}
            end
            item:Destroy()
        elseif item:IsA("BasePart") then
            offsets[item]=originalRoot:ToObjectSpace(item.CFrame);parts[#parts+1]=item
            item.Anchored=true;item.CanCollide=false;item.CanTouch=false;item.CanQuery=false;item.Massless=true
            item.AssemblyLinearVelocity=Vector3.zero;item.AssemblyAngularVelocity=Vector3.zero
        elseif item:IsA("JointInstance") then
            if item:IsA("Motor6D") then item.Transform=CFrame.identity end
            joints[#joints+1]=item
        end
    end
    root.CFrame=CFrame.new(Vector3.zero,Vector3.new(0,0,-1));model.PrimaryPart=root
    local known={[root]=true}
    for _=1,math.min(64,#joints+1) do
        local changed=false
        for _,joint in ipairs(joints) do
            local a,b=joint.Part0,joint.Part1
            if a and b and a.Parent and b.Parent then
                if known[a] and not known[b] then b.CFrame=a.CFrame*joint.C0*joint.C1:Inverse();known[b]=true;changed=true
                elseif known[b] and not known[a] then a.CFrame=b.CFrame*joint.C1*joint.C0:Inverse();known[a]=true;changed=true end
            end
        end
        if not changed then break end
    end
    for _,part in ipairs(parts) do if part.Parent and not known[part] then part.CFrame=root.CFrame*offsets[part] end end
    if humanoid then humanoid.AutoRotate=false;humanoid.BreakJointsOnDeath=false;humanoid.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None end
    local bounds,size=model:GetBoundingBox()
    local ground=root.Position.Y-(humanoid and humanoid.HipHeight or 2)-root.Size.Y/2
    local centerY=math.clamp(ground+size.Y/2,bounds.Position.Y-size.Y/4,bounds.Position.Y+size.Y/4)
    return {jointCount=#joints,root=root,size=size,focus=Vector3.new(root.Position.X,centerY,root.Position.Z),bounds=bounds}
end

]=====],"@PreviewAvatar.lua"))()
Config.source=(type(getgenv)=="function" and getgenv().TiagoUISource) or _G.TiagoUISource
Config.actions={}
Config.windowDimensions={}
Config.motionSpeed=1
Config.localStore={path="TiagoUI-last-config-v1.json",ready=false,closing=false,last=nil,status="Initialisation de la sauvegarde locale..."}
Config.storageChanged=function() end
function Config.setStorageStatus(message)
	Config.localStore.status=message;Config.storageChanged(message)
end
function Config.bind(key,get,set,priority)
	assert(not Config.bindings[key],"Duplicate preference: "..key)
	Config.bindings[key]={get=get,set=function(value)
		if Config.checkKeyAssignment then local ok,message=Config.checkKeyAssignment(key,value);assert(ok,message) end
		return set(value)
	end,priority=priority or 10}
end
function Config.boolean(value) assert(type(value)=="boolean","Boolean expected");return value end
function Config.number(value,low,high)
	assert(type(value)=="number" and value==value and value>-math.huge and value<math.huge,"Finite number expected")
	return math.clamp(value,low,high)
end
function Config.choice(value,values) assert(table.find(values,value),"Unknown choice");return value end
function Config.rgb(color) return {r=color.R,g=color.G,b=color.B} end
function Config.color(value)
	assert(type(value)=="table","Color expected")
	return Color3.new(Config.number(value.r,0,1),Config.number(value.g,0,1),Config.number(value.b,0,1))
end
function Config.capture()
	local values={}
	for key,binding in pairs(Config.bindings) do values[key]=binding.get() end
	return {version=1,values=values}
end
function Config.apply(data)
	assert(type(data)=="table" and data.version==1 and type(data.values)=="table","Invalid configuration version")
	if Config.validateKeySnapshot then local ok,message=Config.validateKeySnapshot(data.values);assert(ok,message) end
	local previousPlan=Config.keyPlan;Config.keyPlan=data.values
	local ordered={}
	for key in pairs(data.values) do
		local binding=Config.bindings[key]
		if binding then table.insert(ordered,{key=key,binding=binding}) end
	end
	table.sort(ordered,function(a,b)
		if a.binding.priority==b.binding.priority then return a.key<b.key end
		return a.binding.priority<b.binding.priority
	end)
	local applied,ignored=0,0
	for _,entry in ipairs(ordered) do
		local ok=pcall(entry.binding.set,data.values[entry.key])
		if ok then applied+=1 else ignored+=1 end
	end
	Config.keyPlan=previousPlan
	return applied,ignored
end
function Config.persist()
	if type(writefile)~="function" then return false end
	local ok=pcall(function()
		local encoded=game:GetService("HttpService"):JSONEncode({version=1,profiles=Config.profiles})
		assert(#encoded<=1048576,"Configuration database too large")
		writefile(Config.path,encoded)
	end)
	return ok
end
function Config.read()
	if type(readfile)~="function" then return end
	pcall(function()
		local raw=readfile(Config.path)
		assert(type(raw)=="string" and #raw<=1048576,"Invalid database")
		local database=game:GetService("HttpService"):JSONDecode(raw)
		assert(database.version==1 and type(database.profiles)=="table","Invalid database")
		local count=0
		for name,profile in pairs(database.profiles) do
			if type(name)=="string" and #name<=128 and type(profile)=="table" and profile.version==1 and type(profile.values)=="table" then
				Config.profiles[name]=profile;count+=1
				if count>=40 then break end
			end
		end
	end)
end
Config.read()

function Config.encodeLocal(snapshot)
	local http=game:GetService("HttpService")
	local function encode(value)
		if type(value)~="table" then return http:JSONEncode(value) end
		local keys,count,array={},0,true
		for key in pairs(value) do count=count+1;if type(key)~="number" or key%1~=0 or key<1 then array=false end;keys[#keys+1]=key end
		array=array and count>0 and #value==count
		local pieces={}
		if array then for index=1,count do pieces[index]=encode(value[index]) end;return "["..table.concat(pieces,",").."]" end
		table.sort(keys,function(a,b) return tostring(a)<tostring(b) end)
		for _,key in ipairs(keys) do pieces[#pieces+1]=http:JSONEncode(tostring(key))..":"..encode(value[key]) end
		return "{"..table.concat(pieces,",").."}"
	end
	return encode(snapshot)
end
function Config.flushLocal(force)
	local store=Config.localStore
	if not store.ready or store.closing then return false end
	if type(writefile)~="function" or type(readfile)~="function" then
		Config.setStorageStatus("Sauvegarde locale indisponible : lecture/ecriture de fichiers non autorisee.");return false
	end
	local ok,result=pcall(function()
		local encoded=Config.encodeLocal(Config.capture())
		assert(#encoded<=1048576,"Configuration trop volumineuse")
		if force or encoded~=store.last then
			writefile(store.path,encoded);store.last=encoded
			Config.setStorageStatus("Reglages sauvegardes sur cet appareil.")
		end
		return true
	end)
	if not ok then Config.setStorageStatus("Echec de la sauvegarde locale : "..tostring(result));return false end
	return result
end
function Config.restoreLocal()
	if type(readfile)~="function" then return false end
	local ok,data=pcall(function()
		local raw=readfile(Config.localStore.path)
		assert(type(raw)=="string" and #raw<=1048576,"Fichier local invalide")
		return game:GetService("HttpService"):JSONDecode(raw)
	end)
	if not ok or type(data)~="table" or data.version~=1 or type(data.values)~="table" then return false end
	local appliedOk,applied,ignored=pcall(Config.apply,data)
	if not appliedOk then Config.setStorageStatus("Configuration locale refusee : "..tostring(applied));return false end
	Config.setStorageStatus(string.format("Configuration locale restauree : %d options, %d ignorees.",applied,ignored))
	return true
end
-- Reset keeps named profiles and supports a one-step undo during this session.
function Config.resetDefaults()
	if not Config.defaults then return false,"Reglages initiaux indisponibles." end
	local snapshot=game:GetService("HttpService"):JSONDecode(Config.encodeLocal(Config.capture()))
	if type(writefile)=="function" and type(readfile)=="function" then
		local ok=pcall(function() writefile("TiagoUI-before-reset-v1.json",Config.encodeLocal(snapshot)) end)
		if not ok then return false,"Sauvegarde de secours impossible : reinitialisation annulee." end
	end
	Config.beforeReset=snapshot
	local applied,ignored=Config.apply(Config.defaults)
	local saved=Config.flushLocal(true)
	return true,string.format("%d reglages reinitialises, %d ignores. %s",applied,ignored,saved and "Sauvegarde locale mise a jour." or "Sauvegarde locale indisponible.")
end
function Config.undoReset()
	if not Config.beforeReset then return false,"Aucune reinitialisation a annuler." end
	local applied,ignored=Config.apply(Config.beforeReset)
	Config.beforeReset=nil
	Config.flushLocal(true)
	return true,string.format("Reglages precedents retablis : %d options, %d ignorees.",applied,ignored)
end
function Config.capabilities()
	local hooks=type(hookmetamethod)=="function" and type(getnamecallmethod)=="function" and type(checkcaller)=="function"
	local requestApi=(syn and syn.request) or (http and http.request) or http_request or request
	local queueApi=queue_on_teleport or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
	local lines={"DIAGNOSTIC LOCAL / API detectees"}
	for _,entry in ipairs({
		{"Lecture des fichiers",type(readfile)=="function"},
		{"Ecriture des fichiers",type(writefile)=="function"},
		{"Hooks de rayons",hooks},
		{"Requetes HTTP",type(requestApi)=="function"},
		{"Presse-papiers",type(setclipboard)=="function"},
		{"Rechargement apres teleportation",type(queueApi)=="function"},
		{"Images locales",type(getcustomasset or getsynasset)=="function"},
	}) do lines[#lines+1]=entry[1].." : "..(entry[2] and "disponible" or "indisponible") end
	lines[#lines+1]="Presence des API uniquement ; compatibilite en jeu non garantie."
	return table.concat(lines,"\n")
end
function Config.startLocalPersistence(gui,player,runService)
	local store=Config.localStore
	if store.ready then return end
	Config.defaults=game:GetService("HttpService"):JSONDecode(Config.encodeLocal(Config.capture()))
	local restored=Config.restoreLocal()
	if not restored and Config.restoreAutoload then Config.restoreAutoload() end
	if Config.hubMigration then Config.hubMigration() end
	store.ready=true
	Config.flushLocal(true)
	local teleportConnection=player.OnTeleport:Connect(function(state) if state==Enum.TeleportState.Started then Config.flushLocal(true) end end)
	gui.Destroying:Connect(function()
		Config.flushLocal(true);store.closing=true;teleportConnection:Disconnect()
	end)
	task.spawn(function()
		while gui.Parent and not store.closing do
			task.wait(2)
			if gui.Parent and not store.closing and not gui:GetAttribute("InterfaceDragging") then Config.flushLocal(false) end
		end
	end)
end

local Theme = {
    Background = Color3.fromRGB(10,10,11),
    Element = Color3.fromRGB(21,21,23),
    Button = Color3.fromRGB(21,21,23),
    ButtonHi = Color3.fromRGB(31,31,34),
    Border = Color3.fromRGB(40,40,45),
    BorderHi = Color3.fromRGB(228,228,231),
    Pill = Color3.fromRGB(31,31,34),
    Text = Color3.fromRGB(244,244,245),
    SubText = Color3.fromRGB(196,196,202),
    Muted = Color3.fromRGB(124,124,134),
    BorderSubtle = Color3.fromRGB(27,27,31),
    Accent = Color3.fromRGB(228,228,231),
}

local WIDTH, HEIGHT = 380, 400
local refreshInterfaceLayout = function() end
local refreshWindowFit = function() end
local BANNER_H = 126

-- Rayons des bords (plus arrondis)
local R_MAIN   = 14
local R_BAR    = 10
local R_PILL   = 8
local R_ROW    = 9
local R_BTN    = 7
local R_CARD   = 10
local R_MINI   = 14

Config.positionTweens=setmetatable({},{__mode="k"})
function Config.cancelPositionTween(obj)
	local active=Config.positionTweens[obj]
	if active then Config.positionTweens[obj]=nil;active:Cancel() end
end
local function tween(obj, time, props, style, dir)
	if props.Position and Config.draggingRoot==obj then return nil end
	if props.Position then Config.cancelPositionTween(obj) end
	time=time/math.max(.5,Config.motionSpeed or 1)
	local t = TweenService:Create(
		obj,
		TweenInfo.new(time, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out),
		props
	)
	if props.Position then
		Config.positionTweens[obj]=t
		t.Completed:Once(function() if Config.positionTweens[obj]==t then Config.positionTweens[obj]=nil end end)
	end
	t:Play()
	return t
end

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c:SetAttribute("ClassicRadius",radius)
	c.Parent = parent
	return c
end

local function stroke(parent, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local connections = {}
local function connect(signal, fn)
	local c = signal:Connect(fn)
	table.insert(connections, c)
	return c
end

local unloaded = false
local minimized = false
local stopSpectate = function() end
local stopFollow = function() end
local setInvisible = function(_) end
local setFreecam = function(_) end
local espCleanup = function() end
local aimCleanup = function() end
local personalCleanup = function() end
local personalControls = {
	stopMovement=function() end, flyKey=Enum.KeyCode.F,
	toggleFly=function() end, finishFlyBind=function() end, restoreModifiers=function() end,
	cleanupUtilities=function() end, dispatchKey=function() end,
	worldLightingChanged=function() end,
	resetAvatar=function() end, stopEffects=function() end, cleanupTools=function() end,
}
local worldCleanup = function() end

local listeningTarget = nil -- "menu" | "freecam" | "fly" | nil

local gui = Instance.new("ScreenGui")
gui.Name = "Tiago"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local hoverSound = Instance.new("Sound")
hoverSound.Name = "HoverSound"
hoverSound.SoundId = HOVER_SOUND_ID
hoverSound.Volume = HOVER_VOLUME
hoverSound.Parent = gui

local lastHover = 0
local function playHover()
	if unloaded then return end
	local now = os.clock()
	if now - lastHover < 0.05 then return end
	lastHover = now
	hoverSound.TimePosition = 0
	hoverSound:Play()
end

-- Petite lueur noire autour du menu (créée AVANT main pour être derrière)
local glowLayers = {}
do
	local bases = { 0.88, 0.91, 0.94, 0.96 }
	for i = 1, 4 do
		local g = Instance.new("Frame")
		g.Name = "Glow" .. i
		g.AnchorPoint = Vector2.new(0.5, 0.5)
		g.BackgroundColor3 = Color3.new(0, 0, 0)
		g.BackgroundTransparency = bases[i]
		g.BorderSizePixel = 0
		g.Visible = false
		g.Parent = gui
		corner(g, R_MAIN + i * 3)
		glowLayers[i] = { frame = g, pad = i * 3, base = bases[i] }
	end
end

local main = Instance.new("CanvasGroup")
main.Name = "Main"
main.Size = UDim2.fromOffset(WIDTH, HEIGHT)
main.Position = UDim2.new(0, 16, 0.5, 0)
main.AnchorPoint = Vector2.new(0, 0.5)
main.BackgroundColor3 = Theme.Background
main.BackgroundTransparency = 0.1
main.BorderSizePixel = 0
main.GroupTransparency = 1
main.Parent = gui
corner(main, R_MAIN)

local scale = Instance.new("UIScale")
scale.Scale = 0.85
scale.Parent = main

local mainStroke = stroke(main, Color3.new(1, 1, 1), 1.2)
local mainStrokeGradient = Instance.new("UIGradient")
mainStrokeGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(30, 30, 38)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(130, 130, 150)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(30, 30, 38)),
})
mainStrokeGradient.Parent = mainStroke

tween(main, 0.5, { GroupTransparency = 0 })
tween(scale, 0.6, { Scale = gui:GetAttribute("WindowFitScale") or 1 }, Enum.EasingStyle.Back)

----------------------------------------------------------------
-- Bannière
----------------------------------------------------------------
local banner = Instance.new("Frame")
banner.Name = "Banner"
banner.Size = UDim2.new(1, 0, 0, BANNER_H)
banner.BackgroundColor3 = Color3.fromRGB(5, 5, 7)
banner.BorderSizePixel = 0
banner.ClipsDescendants = true
banner.Parent = main

local logo = Instance.new("TextLabel")
logo.Name = "Logo"
logo.Size = UDim2.new(1, 0, 0, 44)
logo.Position = UDim2.new(0, 0, 0.5, -34)
logo.BackgroundTransparency = 1
logo.Text = "4VUP"
logo.Font = Enum.Font.GothamBlack
logo.TextSize = 38
logo.TextColor3 = Color3.new(1, 1, 1)
logo.Parent = banner

local sub = Instance.new("TextLabel")
sub.Name = "Sub"
sub.Size = UDim2.new(1, 0, 0, 16)
sub.Position = UDim2.new(0, 0, 0.5, 8)
sub.BackgroundTransparency = 1
sub.Text = "O N   T O P"
sub.Font = Enum.Font.GothamMedium
sub.TextSize = 11
sub.TextColor3 = Theme.SubText
sub.Parent = banner

local minBtn = Instance.new("TextButton")
minBtn.Name = "Minimize"
minBtn.Size = UDim2.fromOffset(26, 26)
minBtn.Position = UDim2.new(1, -38, 0, 10)
minBtn.BackgroundColor3 = Color3.new(0, 0, 0)
minBtn.BackgroundTransparency = 0.45
minBtn.Text = "–"
minBtn.Font = Enum.Font.GothamBold
minBtn.TextSize = 16
minBtn.TextColor3 = Theme.Text
minBtn.AutoButtonColor = false
minBtn.ZIndex = 5
minBtn.Parent = banner
corner(minBtn, 13)
local minStroke = stroke(minBtn, Color3.new(1, 1, 1), 1)
minStroke.Transparency = 0.85

connect(minBtn.MouseEnter, function()
	playHover()
	tween(minBtn, 0.2, { BackgroundTransparency = 0.15 })
	tween(minStroke, 0.2, { Transparency = 0.5 })
end)
connect(minBtn.MouseLeave, function()
	tween(minBtn, 0.2, { BackgroundTransparency = 0.45 })
	tween(minStroke, 0.2, { Transparency = 0.85 })
end)

----------------------------------------------------------------
-- Drag de la fenêtre
----------------------------------------------------------------
do
	local dragging, dragStart, startPos
	connect(banner.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = main.Position
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			main.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
			)
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

----------------------------------------------------------------
-- Barre d'onglets
----------------------------------------------------------------
local tabNames = { "Main", "ESP", "Aim", "Jeux", "World", "Server", "Player", "Utility", "Tools", "Effects", "Keys", "Profil", "Menu" }
local tabCount = #tabNames
local TAB_Y = BANNER_H + 10
local TAB_H = 32

local tabBar = Instance.new("Frame")
tabBar.Name = "TabBar"
tabBar.Size = UDim2.new(1, -32, 0, TAB_H)
tabBar.Position = UDim2.fromOffset(16, TAB_Y)
tabBar.BackgroundColor3 = Theme.Element
tabBar.BorderSizePixel = 0
tabBar.Parent = main
corner(tabBar, R_BAR)
stroke(tabBar, Theme.Border, 1)

local pill = Instance.new("Frame")
pill.Name = "Pill"
pill.Size = UDim2.new(1 / tabCount, -8, 1, -8)
pill.Position = UDim2.new(0, 4, 0, 4)
pill.BackgroundColor3 = Color3.new(1, 1, 1)
pill.BorderSizePixel = 0
pill.ZIndex = 1
pill.Parent = tabBar
corner(pill, R_PILL)

local pillGradient = Instance.new("UIGradient")
pillGradient.Color = ColorSequence.new(Color3.fromRGB(38, 38, 50), Color3.fromRGB(16, 16, 22))
pillGradient.Rotation = 90
pillGradient.Parent = pill
local pillStroke = stroke(pill, Color3.fromRGB(110, 110, 132), 1)
pillStroke.Transparency = 0.5

----------------------------------------------------------------
-- Pages
----------------------------------------------------------------
local pages = {}
local rows = {}
local PAGE_Y = TAB_Y + TAB_H + 10

local pageHolder = Instance.new("Frame")
pageHolder.Name = "Pages"
pageHolder.Size = UDim2.new(1, -32, 1, -(PAGE_Y + 12))
pageHolder.Position = UDim2.fromOffset(16, PAGE_Y)
pageHolder.BackgroundTransparency = 1
pageHolder.ClipsDescendants = true
pageHolder.Parent = main

for _, tabName in ipairs(tabNames) do
	local page = Instance.new("CanvasGroup")
	page.Name = tabName
	page.Size = UDim2.fromScale(1, 1)
	page.BackgroundTransparency = 1
	page.GroupTransparency = 1
	page.Visible = false
	page.Parent = pageHolder

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 3)
	pad.PaddingRight = UDim.new(0, 3)
	pad.PaddingTop = UDim.new(0, 3)
	pad.PaddingBottom = UDim.new(0, 3)
	pad.Parent = page

	pages[tabName] = page
	rows[tabName] = {}
end

local function addRow(tabName, obj, base)
	obj.Position = base
	obj.Parent = pages[tabName]
	table.insert(rows[tabName], { obj = obj, base = base })
end

do
	local empty = Instance.new("TextLabel")
	empty.Size = UDim2.new(1, 0, 0, 30)
	empty.BackgroundTransparency = 1
	empty.Text = "Rien ici pour l'instant"
	empty.Font = Enum.Font.Gotham
	empty.TextSize = 13
	empty.TextColor3 = Theme.SubText
	addRow("Jeux", empty, UDim2.fromOffset(0, 20))
end

----------------------------------------------------------------
-- Logique des onglets
----------------------------------------------------------------
----------------------------------------------------------------
-- Barre du bas (visible dans Main) : Self / 3$p / 41mb07
----------------------------------------------------------------
local FOOT_H = 28
local footNames = { "Self", "3$p", "41mb07" }
local footButtons = {}

local footer = Instance.new("Frame")
footer.Name = "Footer"
footer.Size = UDim2.new(1, -32, 0, FOOT_H)
footer.Position = UDim2.fromOffset(16, TAB_Y + TAB_H + 8) -- juste sous la barre d'onglets
footer.Visible = false -- n'apparaît que dans Main
footer.BackgroundColor3 = Theme.Element
footer.BorderSizePixel = 0
footer.ZIndex = 5
footer.Parent = main
corner(footer, R_BAR)
stroke(footer, Theme.Border, 1)

local footLine = Instance.new("Frame")
footLine.Name = "Line"
footLine.Size = UDim2.new(1 / #footNames, -24, 0, 2)
footLine.Position = UDim2.new(0, 12, 1, -4)
footLine.BackgroundColor3 = Color3.new(1, 1, 1)
footLine.BorderSizePixel = 0
footLine.ZIndex = 7
footLine.Parent = footer
corner(footLine, 1)

-- Sous-pages vides de Main (Self = les lignes déjà dans Main)
local subPages = {}
for _, n in ipairs({ "3$p", "41mb07" }) do
	local f = Instance.new("Frame")
	f.Name = "Sub_" .. n
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundTransparency = 1
	f.Visible = false
	f.Parent = pages.Main

	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 0, 30)
	l.Position = UDim2.fromOffset(0, 20)
	l.BackgroundTransparency = 1
	l.Text = "Rien ici pour l'instant"
	l.Font = Enum.Font.Gotham
	l.TextSize = 13
	l.TextColor3 = Theme.SubText
	l.Parent = f

	subPages[n] = f
end

local function setMainSub(name, index)
	for _, r in ipairs(rows.Main) do
		r.obj.Visible = (name == "Self")
	end
	for n, f in pairs(subPages) do
		f.Visible = (n == name)
	end
	for n, b in pairs(footButtons) do
		tween(b, 0.2, { TextColor3 = (n == name) and Color3.new(1, 1, 1) or Theme.SubText })
	end
	tween(footLine, 0.35, {
		Position = UDim2.new((index - 1) / #footNames, 12, 1, -4),
	}, Enum.EasingStyle.Back)
end

for i, n in ipairs(footNames) do
	local b = Instance.new("TextButton")
	b.Name = n
	b.Size = UDim2.new(1 / #footNames, 0, 1, 0)
	b.Position = UDim2.new((i - 1) / #footNames, 0, 0, 0)
	b.BackgroundTransparency = 1
	b.Text = n
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 12
	b.TextColor3 = (i == 1) and Color3.new(1, 1, 1) or Theme.SubText
	b.AutoButtonColor = false
	b.ZIndex = 6
	b.Parent = footer
	footButtons[n] = b

	connect(b.MouseEnter, function()
		playHover()
	end)
	connect(b.MouseButton1Click, function()
		setMainSub(n, i)
	end)
end

local currentTab
local tabButtons = {}

local function staggerIn(tabName)
	for i, row in ipairs(rows[tabName]) do
		row.obj.Position = row.base + UDim2.fromOffset(0, 12)
		task.delay(0.05 * (i - 1), function()
			if row.obj.Parent then
				tween(row.obj, 0.5, { Position = row.base })
			end
		end)
	end
end

local function selectTab(tabName, index)
	if currentTab == tabName then return end
	local previousName = currentTab
	currentTab = tabName

	-- La barre Self / 3$p / 41mb07 n'apparaît que dans Main (sous la barre d'onglets)
	local isMain = (tabName == "Main")
	local extra = isMain and (FOOT_H + 8) or 0
	footer.Visible = isMain
	if gui:GetAttribute("NavigationRail") or gui:GetAttribute("Theme") == 2 then
		refreshInterfaceLayout()
	else
	tween(pageHolder, 0.35, {
		Position = UDim2.fromOffset(16, PAGE_Y + extra),
		Size = UDim2.new(1, -32, 1, -(PAGE_Y + 12 + extra)),
	})
	end

	tween(pill, 0.5, {
		Position = UDim2.new((index - 1) / tabCount, 4, 0, 4),
	}, Enum.EasingStyle.Back)

	for n, btn in pairs(tabButtons) do
		tween(btn, 0.25, {
			TextColor3 = (n == tabName) and Color3.new(1, 1, 1) or Theme.SubText,
		})
	end

	if previousName then
		local prev = pages[previousName]
		tween(prev, 0.15, { GroupTransparency = 1 })
		task.delay(0.15/math.max(.5,Config.motionSpeed or 1), function()
			if currentTab ~= previousName then prev.Visible = false end
		end)
	end

	local page = pages[tabName]
	page.GroupTransparency = 1
	page.Position=UDim2.fromOffset(18,0)
	page.Visible = true
	tween(page, 0.35, { GroupTransparency = 0,Position=UDim2.new() })
	staggerIn(tabName)
	refreshInterfaceLayout()
end

for i, tabName in ipairs(tabNames) do
	local hl = Instance.new("Frame")
	hl.Name = tabName .. "Hover"
	hl.Size = UDim2.new(1 / tabCount, -8, 1, -8)
	hl.Position = UDim2.new((i - 1) / tabCount, 4, 0, 4)
	hl.BackgroundColor3 = Theme.ButtonHi
	hl.BackgroundTransparency = 1
	hl.BorderSizePixel = 0
	hl.ZIndex = 2
	hl.Parent = tabBar
	corner(hl, R_PILL)

	local btn = Instance.new("TextButton")
	btn.Name = tabName
	btn.Size = UDim2.new(1 / tabCount, 0, 1, 0)
	btn.Position = UDim2.new((i - 1) / tabCount, 0, 0, 0)
	btn.BackgroundTransparency = 1
	btn.Text = tabName
	btn.Font = Enum.Font.GothamMedium
	btn.TextSize = 14
	btn.TextColor3 = Theme.SubText
	btn.AutoButtonColor = false
	btn.ZIndex = 3
	btn.Parent = tabBar
	tabButtons[tabName] = btn

	connect(btn.MouseEnter, function()
		playHover()
		if currentTab ~= tabName then
			tween(btn, 0.2, { TextColor3 = Theme.Text })
			tween(hl, 0.25, { BackgroundTransparency = 0.2 })
		end
	end)
	connect(btn.MouseLeave, function()
		tween(btn, 0.2, { TextSize = gui:GetAttribute("NavFontSize") or 14 })
		tween(hl, 0.25, { BackgroundTransparency = 1 })
		if currentTab ~= tabName then
			tween(btn, 0.2, { TextColor3 = Theme.SubText })
		end
	end)
	connect(btn.MouseButton1Down, function()
		tween(btn, 0.1, { TextSize = (gui:GetAttribute("NavFontSize") or 14)-1 })
	end)
	connect(btn.MouseButton1Up, function()
		tween(btn, 0.2, { TextSize = gui:GetAttribute("NavFontSize") or 14 }, Enum.EasingStyle.Back)
	end)
	connect(btn.MouseButton1Click, function()
		tween(hl, 0.2, { BackgroundTransparency = 1 })
		selectTab(tabName, i)
	end)
end

----------------------------------------------------------------
-- Page Main : Option Invisibilité
----------------------------------------------------------------
-- Slider (interrupteur) à la place du texte Activé/Désactivé
local function makeKnob(btn)
	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0, 0.5)
	knob.Size = UDim2.fromOffset(16, 16)
	knob.Position = UDim2.new(0, 3, 0.5, 0)
	knob.BackgroundColor3 = Theme.SubText
	knob.BorderSizePixel = 0
	knob.Parent = btn
	corner(knob, 8)
	return knob
end

local function setSwitch(btn, knob, strokeObj, on)
	btn:SetAttribute("SwitchControl",true);btn:SetAttribute("Checked",on==true)
	tween(btn, 0.2, { BackgroundColor3 = on and Color3.fromRGB(228,228,231) or Theme.Pill })
	tween(knob, 0.25, {
		Position = on and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
		BackgroundColor3 = on and Color3.new(1, 1, 1) or Theme.SubText,
	}, Enum.EasingStyle.Back)
	tween(strokeObj, 0.2, { Transparency = on and 0 or 0.55 })
end

do
	local INVISIBILITY_POSITION = Vector3.new(-25.95, 84, 3537.55)
	local invisible = false
	local invisGeneration = 0
	local savedTransparencies = {}

	local function clearInvisChair()
		for _, obj in ipairs(workspace:GetChildren()) do
			if obj.Name == "invischair" and obj:IsA("Seat") then
				obj:Destroy()
			end
		end
	end

	local function restoreTransparency()
		for object, original in pairs(savedTransparencies) do
			if object.Parent then
				object.Transparency = original
			end
		end
		table.clear(savedTransparencies)
	end

	local function setCharacterTransparency(character, transparency)
		if not character then return end
		for _, descendant in ipairs(character:GetDescendants()) do
			if (descendant:IsA("BasePart") or descendant:IsA("Decal")) and descendant.Name ~= "HumanoidRootPart" then
				if savedTransparencies[descendant] == nil then
					savedTransparencies[descendant] = descendant.Transparency
				end
				descendant.Transparency = transparency
			end
		end
	end

	local function applyInvisibility(char, state)
		invisGeneration += 1
		local generation = invisGeneration
		clearInvisChair()
		restoreTransparency()
		if not state or not char or not char.Parent then
			return
		end

		task.spawn(function()
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if not hrp then return end
			local torso = char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso")
			if not torso then return end

			local savedPosition = hrp.CFrame
			char:MoveTo(INVISIBILITY_POSITION)
			task.wait(0.15)
			if generation ~= invisGeneration or not invisible or unloaded or not char.Parent or not torso.Parent then
				return
			end

			local seat = Instance.new("Seat")
			seat.Name = "invischair"
			seat.Anchored = false
			seat.CanCollide = false
			seat.Transparency = 1
			seat.Position = INVISIBILITY_POSITION
			seat.Parent = workspace

			local weld = Instance.new("Weld")
			weld.Part0 = seat
			weld.Part1 = torso
			weld.Parent = seat

			task.wait()
			if generation ~= invisGeneration or not invisible or unloaded or not char.Parent then
				if seat.Parent then seat:Destroy() end
				return
			end
			if seat.Parent then
				seat.CFrame = savedPosition
			end
			setCharacterTransparency(char, 0.5)
		end)
	end

	local row = Instance.new("Frame")
	row.Name = "InvisRow"
	row.Size = UDim2.new(1, 0, 0, 32)
	row.BackgroundColor3 = Theme.Button
	row.BorderSizePixel = 0
	corner(row, R_ROW)
	local rowStroke = stroke(row, Theme.Border, 1)
	addRow("Main", row, UDim2.fromOffset(0, 0))

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -110, 1, 0)
	label.Position = UDim2.fromOffset(14, 0)
	label.BackgroundTransparency = 1
	label.Text = "Invisibilité"
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 12
	label.TextColor3 = Theme.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = row

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Name = "InvisToggle"
	toggleBtn.AnchorPoint = Vector2.new(1, 0.5)
	toggleBtn.Size = UDim2.fromOffset(44, 22)
	toggleBtn.Position = UDim2.new(1, -8, 0.5, 0)
	toggleBtn.BackgroundColor3 = Theme.Pill
	toggleBtn.Text = ""
	toggleBtn.AutoButtonColor = false
	toggleBtn.Parent = row
	corner(toggleBtn, 11)
	local toggleStroke = stroke(toggleBtn, Theme.BorderHi, 1)
	toggleStroke.Transparency = 0.55
	local toggleKnob = makeKnob(toggleBtn)

	local toggleScale = Instance.new("UIScale")
	toggleScale.Parent = toggleBtn

	setInvisible = function(state)
		invisible = Config.boolean(state)
		applyInvisibility(player.Character, invisible)
		setSwitch(toggleBtn, toggleKnob, toggleStroke, invisible)
	end

	connect(gui.Destroying, function()
		invisGeneration += 1
		clearInvisChair()
		restoreTransparency()
	end)

	Config.bind("personal.invisibility", function() return invisible end, function(value)
		value = Config.boolean(value)
		if value ~= invisible then setInvisible(value) end
	end, 80)

	connect(player.CharacterAdded, function(char)
		clearInvisChair()
		table.clear(savedTransparencies)
		if invisible then
			local hrp = char:WaitForChild("HumanoidRootPart", 5)
			if hrp and invisible and not unloaded and char.Parent then
				task.wait(0.15)
				if invisible and not unloaded and char.Parent then
					applyInvisibility(char, true)
				end
			end
		end
	end)

	connect(row.MouseEnter, function()
		tween(row, 0.25, { BackgroundColor3 = Theme.ButtonHi })
		tween(rowStroke, 0.25, { Color = Theme.BorderHi })
	end)
	connect(row.MouseLeave, function()
		tween(row, 0.25, { BackgroundColor3 = Theme.Button })
		tween(rowStroke, 0.25, { Color = Theme.Border })
	end)

	connect(toggleBtn.MouseEnter, function()
		playHover()
		tween(toggleScale, 0.25, { Scale = 1.04 }, Enum.EasingStyle.Back)
	end)
	connect(toggleBtn.MouseLeave, function()
		tween(toggleScale, 0.25, { Scale = 1 })
	end)
	connect(toggleBtn.MouseButton1Down, function()
		tween(toggleScale, 0.1, { Scale = 0.94 })
	end)
	connect(toggleBtn.MouseButton1Click, function()
		tween(toggleScale, 0.15, { Scale = 1.04 }, Enum.EasingStyle.Back)
		setInvisible(not invisible)
	end)
end

----------------------------------------------------------------
-- Page Main : Freecam (Touche C par défaut + Bind + Crosshair + Barre TP)
----------------------------------------------------------------
local freecamKey = Enum.KeyCode.C
local freecamActive = false
local freecamKeyBtn
local refreshFreecamKeyBtn = function() end
local FREECAM_STEP_NAME = "TiagoFreecamStep"

do
	local camPos = Vector3.zero
	local camYaw = 0
	local camPitch = 0
	local savedWalkSpeed = 16
	local savedJumpPower = 50
	local savedUseJumpPower = true
	local savedCameraType = Enum.CameraType.Custom
	local savedMouseBehavior = Enum.MouseBehavior.Default
	local savedMouseIcon = true

	local tpModes = {
		{ name = "TP à l'endroit", desc = "Clic gauche : TP le perso (garde la Freecam)" },
		{ name = "TP + Quitter Freecam", desc = "Clic gauche : TP le perso et quitte la Freecam" },
	}
	local currentTpMode = 1

	-- Crosshair au milieu de l'écran
	local crosshair = Instance.new("Frame")
	crosshair.Name = "FreecamCrosshair"
	crosshair.AnchorPoint = Vector2.new(0.5, 0.5)
	crosshair.Position = UDim2.fromScale(0.5, 0.5)
	crosshair.Size = UDim2.fromOffset(18, 18)
	crosshair.BackgroundTransparency = 1
	crosshair.Visible = false
	crosshair.ZIndex = 90
	crosshair.Parent = gui

	local chHoriz = Instance.new("Frame")
	chHoriz.AnchorPoint = Vector2.new(0.5, 0.5)
	chHoriz.Position = UDim2.fromScale(0.5, 0.5)
	chHoriz.Size = UDim2.fromOffset(14, 2)
	chHoriz.BackgroundColor3 = Color3.new(1, 1, 1)
	chHoriz.BorderSizePixel = 0
	chHoriz.Parent = crosshair
	stroke(chHoriz, Color3.new(0, 0, 0), 1)

	local chVert = Instance.new("Frame")
	chVert.AnchorPoint = Vector2.new(0.5, 0.5)
	chVert.Position = UDim2.fromScale(0.5, 0.5)
	chVert.Size = UDim2.fromOffset(2, 14)
	chVert.BackgroundColor3 = Color3.new(1, 1, 1)
	chVert.BorderSizePixel = 0
	chVert.Parent = crosshair
	stroke(chVert, Color3.new(0, 0, 0), 1)

	-- Barre d'action en bas de l'écran
	local bottomBar = Instance.new("Frame")
	bottomBar.Name = "FreecamBar"
	bottomBar.AnchorPoint = Vector2.new(0.5, 1)
	bottomBar.Position = UDim2.new(0.5, 0, 1, -24)
	bottomBar.Size = UDim2.fromOffset(320, 44)
	bottomBar.BackgroundColor3 = Theme.Background
	bottomBar.BackgroundTransparency = 0.1
	bottomBar.BorderSizePixel = 0
	bottomBar.Visible = false
	bottomBar.ZIndex = 90
	bottomBar.Parent = gui
	corner(bottomBar, R_BAR)
	local barStroke = stroke(bottomBar, Theme.BorderHi, 1)

	local modeTitle = Instance.new("TextLabel")
	modeTitle.Name = "ModeTitle"
	modeTitle.Size = UDim2.new(1, -16, 0, 20)
	modeTitle.Position = UDim2.fromOffset(8, 4)
	modeTitle.BackgroundTransparency = 1
	modeTitle.Font = Enum.Font.GothamBold
	modeTitle.TextSize = 13
	modeTitle.TextColor3 = Color3.new(1, 1, 1)
	modeTitle.Text = tpModes[1].name
	modeTitle.ZIndex = 91
	modeTitle.Parent = bottomBar

	local modeHint = Instance.new("TextLabel")
	modeHint.Name = "ModeHint"
	modeHint.Size = UDim2.new(1, -16, 0, 16)
	modeHint.Position = UDim2.fromOffset(8, 23)
	modeHint.BackgroundTransparency = 1
	modeHint.Font = Enum.Font.Gotham
	modeHint.TextSize = 10
	modeHint.TextColor3 = Theme.SubText
	modeHint.Text = "Molette : changer  •  " .. tpModes[1].desc
	modeHint.ZIndex = 91
	modeHint.Parent = bottomBar

	local function updateBottomBar()
		local m = tpModes[currentTpMode]
		modeTitle.Text = m.name .. "  [" .. currentTpMode .. "/2]"
		modeHint.Text = "Molette : changer  •  " .. m.desc
		tween(barStroke, 0.15, { Color = Color3.new(1, 1, 1) })
		task.delay(0.15, function()
			if barStroke.Parent then
				tween(barStroke, 0.25, { Color = Theme.BorderHi })
			end
		end)
	end

	local function getCrosshairWorldPosition()
		local cam = workspace.CurrentCamera
		if not cam then return nil end

		local origin = cam.CFrame.Position
		local direction = cam.CFrame.LookVector * 2000

		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		if player.Character then
			params.FilterDescendantsInstances = { player.Character }
		end

		local result = workspace:Raycast(origin, direction, params)
		if result then
			return result.Position + Vector3.new(0, 3, 0)
		end
		return origin + cam.CFrame.LookVector * 60
	end

	-- Ligne UI dans Main pour Freecam + Bind de touche
	local row = Instance.new("Frame")
	row.Name = "FreecamRow"
	row.Size = UDim2.new(1, 0, 0, 32)
	row.BackgroundColor3 = Theme.Button
	row.BorderSizePixel = 0
	corner(row, R_ROW)
	local rowStroke = stroke(row, Theme.Border, 1)
	addRow("Main", row, UDim2.fromOffset(0, 40))

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -175, 1, 0)
	label.Position = UDim2.fromOffset(14, 0)
	label.BackgroundTransparency = 1
	label.Text = "Freecam"
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 12
	label.TextColor3 = Theme.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = row

	freecamKeyBtn = Instance.new("TextButton")
	freecamKeyBtn.Name = "FreecamKeyBtn"
	freecamKeyBtn.AnchorPoint = Vector2.new(1, 0.5)
	freecamKeyBtn.Size = UDim2.fromOffset(66, 22)
	freecamKeyBtn.Position = UDim2.new(1, -60, 0.5, 0)
	freecamKeyBtn.BackgroundColor3 = Theme.Pill
	freecamKeyBtn.Text = freecamKey.Name
	freecamKeyBtn.Font = Enum.Font.GothamBold
	freecamKeyBtn.TextSize = 10
	freecamKeyBtn.TextColor3 = Theme.Text
	freecamKeyBtn.AutoButtonColor = false
	freecamKeyBtn.Parent = row
	corner(freecamKeyBtn, R_BTN)
	local fkStroke = stroke(freecamKeyBtn, Theme.BorderHi, 1)
	fkStroke.Transparency = 0.55

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Name = "FreecamToggle"
	toggleBtn.AnchorPoint = Vector2.new(1, 0.5)
	toggleBtn.Size = UDim2.fromOffset(44, 22)
	toggleBtn.Position = UDim2.new(1, -8, 0.5, 0)
	toggleBtn.BackgroundColor3 = Theme.Pill
	toggleBtn.Text = ""
	toggleBtn.AutoButtonColor = false
	toggleBtn.Parent = row
	corner(toggleBtn, 11)
	local toggleStroke = stroke(toggleBtn, Theme.BorderHi, 1)
	toggleStroke.Transparency = 0.55
	local toggleKnob = makeKnob(toggleBtn)

	local toggleScale = Instance.new("UIScale")
	toggleScale.Parent = toggleBtn

	refreshFreecamKeyBtn = function()
		freecamKeyBtn.Text = freecamKey.Name
		tween(fkStroke, 0.2, { Transparency = 0.55, Color = Theme.BorderHi })
		tween(freecamKeyBtn, 0.2, { BackgroundColor3 = Theme.Pill })
		tween(rowStroke, 0.2, { Color = Theme.Border })
	end

	setFreecam = function(state)
		if freecamActive == state then return end
		if state then personalControls.stopMovement() end
		freecamActive = state

		local cam = workspace.CurrentCamera
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")

		setSwitch(toggleBtn, toggleKnob, toggleStroke, freecamActive)

		if freecamActive then
			if cam then
				savedCameraType = cam.CameraType
				camPos = cam.CFrame.Position
				local rx, ry, _ = cam.CFrame:ToEulerAnglesYXZ()
				camPitch = rx
				camYaw = ry
				cam.CameraType = Enum.CameraType.Scriptable
			end

			if hum then
				savedWalkSpeed = hum.WalkSpeed
				savedUseJumpPower = hum.UseJumpPower
				savedJumpPower = hum.JumpPower
				hum.WalkSpeed = 0
				hum.UseJumpPower = true
				hum.JumpPower = 0
			end
			if root then
				root.Anchored = true
			end

			savedMouseBehavior = UserInputService.MouseBehavior
			savedMouseIcon = UserInputService.MouseIconEnabled

			crosshair.Visible = true
			bottomBar.Visible = true
			updateBottomBar()

			pcall(function() RunService:UnbindFromRenderStep(FREECAM_STEP_NAME) end)
			RunService:BindToRenderStep(FREECAM_STEP_NAME, Enum.RenderPriority.Camera.Value + 10, function(dt)
				if not freecamActive or unloaded then return end
				local c = workspace.CurrentCamera
				if not c then return end

				c.CameraType = Enum.CameraType.Scriptable

				-- Gestion de la souris :
				--  * menu réduit : souris verrouillée au centre (rotation directe)
				--  * menu ouvert : souris libre, rotation en maintenant le clic droit
				local rotating = false
				if minimized then
					UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
					UserInputService.MouseIconEnabled = false
					rotating = true
				elseif UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
					UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
					rotating = true
				else
					UserInputService.MouseBehavior = Enum.MouseBehavior.Default
					UserInputService.MouseIconEnabled = true
				end

				if rotating then
					local delta = UserInputService:GetMouseDelta()
					camYaw -= delta.X * 0.003
					camPitch = math.clamp(camPitch - delta.Y * 0.003, -math.rad(89), math.rad(89))
				end

				local rot = CFrame.fromEulerAnglesYXZ(camPitch, camYaw, 0)
				local forward = rot.LookVector
				local right = rot.RightVector
				local move = Vector3.zero

				if not UserInputService:GetFocusedTextBox() then
					if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Z) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
						move += forward
					end
					if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
						move -= forward
					end
					if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
						move += right
					end
					if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Q) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
						move -= right
					end
					if UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsKeyDown(Enum.KeyCode.E) then
						move += Vector3.new(0, 1, 0)
					end
					if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl) then
						move -= Vector3.new(0, 1, 0)
					end
				end

				local speed = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) and 140 or 48
				if move.Magnitude > 0 then
					camPos += move.Unit * speed * math.min(dt, 0.1)
				end

				c.CFrame = CFrame.new(camPos) * rot
			end)
		else
			pcall(function() RunService:UnbindFromRenderStep(FREECAM_STEP_NAME) end)

			crosshair.Visible = false
			bottomBar.Visible = false

			UserInputService.MouseBehavior = savedMouseBehavior
			UserInputService.MouseIconEnabled = savedMouseIcon

			if root then
				root.Anchored = false
			end
			if hum then
				hum.WalkSpeed = savedWalkSpeed
				hum.UseJumpPower = savedUseJumpPower
				hum.JumpPower = savedJumpPower
			end
			-- Retour à la caméra normale (forcé en Custom, et réappliqué après 1-2 frames
			-- au cas où un autre script remettrait la caméra en Scriptable)
			local function restoreCamera()
				local c = workspace.CurrentCamera
				if not c then return end
				local char2 = player.Character
				local hum2 = char2 and char2:FindFirstChildOfClass("Humanoid")
				c.CameraType = Enum.CameraType.Custom
				if hum2 then
					c.CameraSubject = hum2
				end
			end
			restoreCamera()
			task.spawn(function()
				for _ = 1, 2 do
					RunService.RenderStepped:Wait()
					if freecamActive or unloaded then return end
					restoreCamera()
				end
			end)
		end
	end

	Config.bind("personal.freecam",function() return freecamActive end,function(value) value=Config.boolean(value);if value~=freecamActive then setFreecam(value) end end,80)

	-- Molette de la souris : changer de mode TP en bas de l'écran
	connect(UserInputService.InputChanged, function(input)
		if not freecamActive or unloaded then return end
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			if not minimized then
				local mPos = UserInputService:GetMouseLocation()
				local p = main.AbsolutePosition
				local s = main.AbsoluteSize
				if mPos.X >= p.X and mPos.X <= p.X + s.X and mPos.Y >= p.Y and mPos.Y <= p.Y + s.Y then
					return
				end
			end

			if input.Position.Z ~= 0 then
				currentTpMode = (currentTpMode == 1) and 2 or 1
				updateBottomBar()
			end
		end
	end)

	-- Clic gauche en Freecam : TP selon le mode sélectionné en bas
	connect(UserInputService.InputBegan, function(input, processed)
    if Config.shortcutCapturing or os.clock()<(Config.shortcutCaptureUntil or 0) then return end
		if not freecamActive or unloaded or processed then return end
		if listeningTarget ~= nil then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if not minimized then
				local mPos = UserInputService:GetMouseLocation()
				local p = main.AbsolutePosition
				local s = main.AbsoluteSize
				if mPos.X >= p.X and mPos.X <= p.X + s.X and mPos.Y >= p.Y and mPos.Y <= p.Y + s.Y then
					return
				end
			end

			local targetPos = getCrosshairWorldPosition()
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")

			if targetPos and root then
				local wasAnchored = root.Anchored
				root.Anchored = false
				root.AssemblyLinearVelocity = Vector3.zero
				root.CFrame = CFrame.new(targetPos)

				if currentTpMode == 1 then
					root.Anchored = wasAnchored
				else
					setFreecam(false)
				end
			end
		end
	end)

	-- Interactions boutons UI Freecam
	connect(row.MouseEnter, function()
		tween(row, 0.25, { BackgroundColor3 = Theme.ButtonHi })
		tween(rowStroke, 0.25, { Color = Theme.BorderHi })
	end)
	connect(row.MouseLeave, function()
		if listeningTarget ~= "freecam" then
			tween(row, 0.25, { BackgroundColor3 = Theme.Button })
			tween(rowStroke, 0.25, { Color = Theme.Border })
		end
	end)

	connect(freecamKeyBtn.MouseEnter, function()
		playHover()
		tween(freecamKeyBtn, 0.2, { BackgroundColor3 = Color3.fromRGB(28, 28, 38) })
	end)
	connect(freecamKeyBtn.MouseLeave, function()
		if listeningTarget ~= "freecam" then
			tween(freecamKeyBtn, 0.2, { BackgroundColor3 = Theme.Pill })
		end
	end)
	connect(freecamKeyBtn.MouseButton1Click, function()
		if listeningTarget ~= nil then return end
		freecamKeyBtn.Text = "Appuie…"
		tween(fkStroke, 0.2, { Color = Color3.new(1, 1, 1), Transparency = 0 })
		tween(rowStroke, 0.2, { Color = Color3.new(1, 1, 1) })
		task.defer(function()
			listeningTarget = "freecam"
		end)
	end)

	connect(toggleBtn.MouseEnter, function()
		playHover()
		tween(toggleScale, 0.25, { Scale = 1.04 }, Enum.EasingStyle.Back)
	end)
	connect(toggleBtn.MouseLeave, function()
		tween(toggleScale, 0.25, { Scale = 1 })
	end)
	connect(toggleBtn.MouseButton1Down, function()
		tween(toggleScale, 0.1, { Scale = 0.94 })
	end)
	connect(toggleBtn.MouseButton1Click, function()
		tween(toggleScale, 0.15, { Scale = 1.04 }, Enum.EasingStyle.Back)
		setFreecam(not freecamActive)
	end)
end

----------------------------------------------------------------
-- Palette de couleur à la souris (carré saturation/luminosité + barre de teinte)
----------------------------------------------------------------
local function makeColorPicker(parent, y, startColor, onChange, height)
	local H = height or 84
	local h, s, v = startColor:ToHSV()

	-- Carré S/V
	local svBox = Instance.new("Frame")
	svBox.Name = "SV"
	svBox:SetAttribute("UserColor",true)
	svBox.Position = UDim2.fromOffset(8, y)
	svBox.Size = UDim2.new(1, -44, 0, H)
	svBox.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
	svBox.BorderSizePixel = 0
	svBox.Parent = parent
	corner(svBox, R_BTN)

	local white = Instance.new("Frame")
	white.Size = UDim2.fromScale(1, 1)
	white.BackgroundColor3 = Color3.new(1, 1, 1)
	white.BorderSizePixel = 0
	white.Parent = svBox
	corner(white, R_BTN)
	local wg = Instance.new("UIGradient")
	wg.Transparency = NumberSequence.new(0, 1) -- gauche opaque -> droite transparent
	wg.Parent = white

	local black = Instance.new("Frame")
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BorderSizePixel = 0
	black.Parent = svBox
	corner(black, R_BTN)
	local bg = Instance.new("UIGradient")
	bg.Rotation = 90
	bg.Transparency = NumberSequence.new(1, 0) -- haut transparent -> bas noir
	bg.Parent = black

	local svCursor = Instance.new("Frame")
	svCursor.AnchorPoint = Vector2.new(0.5, 0.5)
	svCursor.Size = UDim2.fromOffset(12, 12)
	svCursor.BackgroundTransparency = 1
	svCursor.ZIndex = 3
	svCursor.Parent = svBox
	corner(svCursor, 6)
	stroke(svCursor, Color3.new(0, 0, 0), 3)
	local svInner = Instance.new("Frame")
	svInner.AnchorPoint = Vector2.new(0.5, 0.5)
	svInner.Position = UDim2.fromScale(0.5, 0.5)
	svInner.Size = UDim2.fromScale(1, 1)
	svInner.BackgroundTransparency = 1
	svInner.ZIndex = 4
	svInner.Parent = svCursor
	corner(svInner, 6)
	stroke(svInner, Color3.new(1, 1, 1), 1.5)

	local svHit = Instance.new("TextButton")
	svHit.Size = UDim2.fromScale(1, 1)
	svHit.BackgroundTransparency = 1
	svHit.Text = ""
	svHit.AutoButtonColor = false
	svHit.ZIndex = 6
	svHit.Parent = svBox

	-- Barre de teinte
	local hueBar = Instance.new("Frame")
	hueBar.Name = "Hue"
	hueBar:SetAttribute("UserColor",true)
	hueBar.AnchorPoint = Vector2.new(1, 0)
	hueBar.Position = UDim2.new(1, -8, 0, y)
	hueBar.Size = UDim2.fromOffset(20, H)
	hueBar.BackgroundColor3 = Color3.new(1, 1, 1)
	hueBar.BorderSizePixel = 0
	hueBar.Parent = parent
	corner(hueBar, R_BTN)
	local hg = Instance.new("UIGradient")
	hg.Rotation = 90
	hg.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
		ColorSequenceKeypoint.new(1 / 6, Color3.fromRGB(255, 255, 0)),
		ColorSequenceKeypoint.new(2 / 6, Color3.fromRGB(0, 255, 0)),
		ColorSequenceKeypoint.new(3 / 6, Color3.fromRGB(0, 255, 255)),
		ColorSequenceKeypoint.new(4 / 6, Color3.fromRGB(0, 0, 255)),
		ColorSequenceKeypoint.new(5 / 6, Color3.fromRGB(255, 0, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 0, 0)),
	})
	hg.Parent = hueBar

	local hueCursor = Instance.new("Frame")
	hueCursor.AnchorPoint = Vector2.new(0.5, 0.5)
	hueCursor.Size = UDim2.new(1, 4, 0, 5)
	hueCursor.BackgroundColor3 = Color3.new(1, 1, 1)
	hueCursor.BorderSizePixel = 0
	hueCursor.ZIndex = 3
	hueCursor.Parent = hueBar
	corner(hueCursor, 2)
	stroke(hueCursor, Color3.new(0, 0, 0), 1.5)

	local hueHit = Instance.new("TextButton")
	hueHit.Size = UDim2.fromScale(1, 1)
	hueHit.BackgroundTransparency = 1
	hueHit.Text = ""
	hueHit.AutoButtonColor = false
	hueHit.ZIndex = 6
	hueHit.Parent = hueBar

	local function refresh()
		svBox.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
		svCursor.Position = UDim2.fromScale(s, 1 - v)
		hueCursor.Position = UDim2.fromScale(0.5, h)
	end
	refresh()

	local function emit()
		onChange(Color3.fromHSV(h, s, v))
	end

	local function pointer(input)
		-- InputObject.Position and AbsolutePosition share GUI coordinates.
		return Vector2.new(input.Position.X, input.Position.Y)
	end

	local function setSV(p)
		local pos, size = svBox.AbsolutePosition, svBox.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then return end
		s = math.clamp((p.X - pos.X) / size.X, 0, 1)
		v = 1 - math.clamp((p.Y - pos.Y) / size.Y, 0, 1)
		refresh()
		emit()
	end

	local function setHue(p)
		local pos, size = hueBar.AbsolutePosition, hueBar.AbsoluteSize
		if size.Y <= 0 then return end
		h = math.clamp((p.Y - pos.Y) / size.Y, 0, 0.999)
		refresh()
		emit()
	end

	local mode = nil
	local activePointer, scrollWasEnabled
	local parentScroll = parent:FindFirstAncestorWhichIsA("ScrollingFrame")
	local function beginDrag(input, selectedMode)
		activePointer, mode = input, selectedMode
		if parentScroll then
			scrollWasEnabled = parentScroll.ScrollingEnabled
			parentScroll.ScrollingEnabled = false
		end
	end
	local function finishDrag()
		if mode and parentScroll then parentScroll.ScrollingEnabled = scrollWasEnabled end
		mode, activePointer = nil, nil
	end
	local function isPress(input)
		return input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
	end

	connect(svHit.InputBegan, function(input)
		if isPress(input) and not mode then
			beginDrag(input, "sv")
			setSV(pointer(input))
		end
	end)
	connect(hueHit.InputBegan, function(input)
		if isPress(input) and not mode then
			beginDrag(input, "hue")
			setHue(pointer(input))
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if not mode then return end
		if (activePointer.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement) or input == activePointer then
			if mode == "sv" then
				setSV(pointer(input))
			else
				setHue(pointer(input))
			end
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if input == activePointer then finishDrag() end
	end)
	connect(UserInputService.WindowFocusReleased, finishDrag)
	return function(color)
		h,s,v=color:ToHSV();refresh();emit()
	end
end

----------------------------------------------------------------
-- Catégorie 3$p : rendu 3D (box, skeleton, chams, nom/distance, vie)
-- Chaque option a sa propre couleur (palette à la souris) en cliquant dessus.
-- La vie est une barre visuelle : côté OU dessus (choix dans le panneau).
----------------------------------------------------------------
local resolveCharacter
do
	local indexed, cache, names, ids = {}, {}, {}, {}
	local function refreshPlayers()
		names, ids = {}, {}
		for _, p in ipairs(Players:GetPlayers()) do names[p.Name] = p; ids[p.UserId] = p end
	end
	refreshPlayers()
	local function indexModel(model)
		if unloaded or not model:IsA("Model") or not model:IsDescendantOf(workspace) then return end
		local id = model:GetAttribute("OwnerUserId") or model:GetAttribute("UserId") or model:GetAttribute("PlayerUserId")
		local owner = ids[tonumber(id)] or names[model:GetAttribute("PlayerName")] or names[model.Name]
		for _, key in ipairs({"Player", "Owner"}) do
			local ref = model:FindFirstChild(key)
			if ref and ref:IsA("ObjectValue") and ref.Value and ref.Value:IsA("Player") then owner = ref.Value end
		end
		if owner then
			indexed[owner] = indexed[owner] or {}
			indexed[owner][model] = true
			cache[owner] = nil
		end
	end
	local function indexWorld()
		for _, item in ipairs(workspace:GetDescendants()) do
			if item:IsA("Model") then indexModel(item) end
		end
	end
	task.defer(indexWorld)
	connect(workspace.DescendantAdded, function(item)
		local model = item:IsA("Model") and item or item:IsA("ObjectValue") and item:FindFirstAncestorWhichIsA("Model")
		if model then
			task.defer(indexModel, model)
			task.delay(0.5, indexModel, model)
		end
	end)
	connect(Players.PlayerAdded, function() refreshPlayers(); task.defer(indexWorld) end)
	connect(Players.PlayerRemoving, function(plr)
		indexed[plr], cache[plr] = nil, nil
		refreshPlayers()
	end)
	local function bodyScore(model)
		if not model or not model:IsA("Model") or not model:IsDescendantOf(workspace) then return -1 end
		local hum = model:FindFirstChildWhichIsA("Humanoid", true)
		if hum and hum.Health <= 0 then return -1 end
		local visible, geometry = 0, 0
		for _, part in ipairs(model:GetDescendants()) do
			if part:IsA("BasePart") and not part:FindFirstAncestorWhichIsA("Accessory")
				and not part:FindFirstAncestorWhichIsA("Tool") then
				geometry += 1
				if part.Transparency < 0.95 then visible += 1 end
			end
			if visible >= 3 then break end
		end
		if geometry == 0 then return -1 end
		-- Replicated enemy rigs can be hidden locally while still containing valid geometry.
		return visible * 10 + (hum and 20 or 0) + (model:FindFirstChild("Head", true) and 10 or 0)
	end
	resolveCharacter = function(plr)
		if plr == player and plr.Character and plr.Character:IsDescendantOf(workspace) then return plr.Character end
		local entry = cache[plr]
		if entry and os.clock() < entry.expires and entry.standard == plr.Character then
			local model = entry.model
			local hum = model and model:FindFirstChildWhichIsA("Humanoid", true)
			if not model then return nil end
			if model:IsDescendantOf(workspace) and (not hum or hum.Health > 0) then return model end
		end
		local standard = plr.Character
		local score = bodyScore(standard)
		local best = score >= 0 and standard or nil
		for model in pairs(indexed[plr] or {}) do
			if not model:IsDescendantOf(workspace) then indexed[plr][model] = nil
			else
				local value = bodyScore(model)
				if value > score then best, score = model, value end
			end
		end
		cache[plr] = {model = best, standard = standard, expires = os.clock() + 0.3}
		return best
	end
end

do
	local sub = subPages["3$p"]
	for _, c in ipairs(sub:GetChildren()) do
		c:Destroy()
	end

	local oldFolder = playerGui:FindFirstChild("TiagoESP")
	if oldFolder then oldFolder:Destroy() end
	local oldWorldFolder = workspace:FindFirstChild("TiagoESP")
	if oldWorldFolder then oldWorldFolder:Destroy() end
	local espFolder = Instance.new("Folder")
	espFolder.Name = "TiagoESP"
	espFolder.Parent = workspace

	local oldGui2D = playerGui:FindFirstChild("TiagoESP2D")
	if oldGui2D then oldGui2D:Destroy() end
	local espGui = Instance.new("ScreenGui")
	espGui.Name = "TiagoESP2D"
	espGui.ResetOnSpawn = false
	espGui.IgnoreGuiInset = true
	gui.DisplayOrder = math.max(gui.DisplayOrder, 100)
	espGui.DisplayOrder = gui.DisplayOrder - 1
	espGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	espGui.Parent = playerGui

	local esp = {
		enabled = false,
		self = false,
		showTeammates = true,
		useTeamColor = true,
		preview = true,
		visibilityCheck = false,
		radar = false,
		radarRange = 200,
		radarSize = 180,
		box = false,
		skeleton = true,
		chams = false,
		name = false,
		health = false,
		healthPos = "side", -- "side" (côté) | "top" (dessus)
		healthAuto = false, -- couleur auto vert -> rouge selon la vie
		colors = {
			team = Color3.fromRGB(96, 165, 250),
			visible = Color3.fromRGB(74, 222, 128),
			occluded = Color3.fromRGB(251, 146, 60),
			box = Color3.fromRGB(255, 255, 255),
			skeleton = Color3.fromRGB(255, 255, 255),
			chams = Color3.fromRGB(255, 255, 255),
			name = Color3.fromRGB(255, 255, 255),
			health = Color3.fromRGB(80, 220, 120),
		},
	}
	local objs = {}
	local refreshHealth=function() end
	Config.bind("esp.healthPosition",function() return esp.healthPos end,function(value) esp.healthPos=Config.choice(value,{"side","top"});refreshHealth() end)
	Config.bind("esp.healthAuto",function() return esp.healthAuto end,function(value) esp.healthAuto=Config.boolean(value);refreshHealth() end)

	local R15 = {
		{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
		{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
		{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
		{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
		{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
	}
	local R6 = {
		{ "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
		{ "Torso", "Left Leg" }, { "Torso", "Right Leg" },
	}

	local function destroyObjs(plr)
		local o = objs[plr]
		if not o then return end
		if o.overlay then o.overlay:Destroy() end
		if o.box then o.box:Destroy() end
		if o.hl then o.hl:Destroy() end
		if o.bb then o.bb:Destroy() end
		if o.hb then o.hb:Destroy() end
		for _, l in pairs(o.lines) do
			l:Destroy()
		end
		objs[plr] = nil
	end

	local function clearAll()
		for plr in pairs(objs) do
			destroyObjs(plr)
		end
	end

	-- Crée une barre de vie 2D (fond + remplissage), épaisseur fixe en pixels
	local function makeBar(parent, name, vertical)
		local bg = Instance.new("Frame")
		bg.Name = name
		bg.BackgroundColor3 = Color3.new(0, 0, 0)
		bg.BackgroundTransparency = 0.25
		bg.BorderSizePixel = 0
		bg.Visible = false
		bg.Parent = parent

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 1)
		pad.PaddingRight = UDim.new(0, 1)
		pad.PaddingTop = UDim.new(0, 1)
		pad.PaddingBottom = UDim.new(0, 1)
		pad.Parent = bg

		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.BorderSizePixel = 0
		if vertical then
			fill.AnchorPoint = Vector2.new(0, 1)
			fill.Position = UDim2.fromScale(0, 1)
		end
		fill.Size = UDim2.fromScale(1, 1)
		fill.Parent = bg
		return bg, fill
	end

	-- Cache body geometry; tolerate nested/custom rigs without fixed part names.
	local diagnostic = { detected = 0, drawn = 0, missing = 0, errors = 0 }
	local function partOf(model, name)
		local value = model and model:FindFirstChild(name, true)
		return value and value:IsA("BasePart") and value or nil
	end
	local function rootOf(char)
		return partOf(char, "HumanoidRootPart") or char.PrimaryPart
			or partOf(char, "UpperTorso") or partOf(char, "Torso")
			or char:FindFirstChildWhichIsA("BasePart", true)
	end
	local function characterOf(plr) return resolveCharacter(plr) end
	local function scanRig(o)
		o.parts, o.links = {}, {}
		for _, item in ipairs(o.char:GetDescendants()) do
			if item:IsA("BasePart") and not item:FindFirstAncestorWhichIsA("Accessory")
				and not item:FindFirstAncestorWhichIsA("Tool") and (item.Transparency < 0.95 or item.Name ~= "HumanoidRootPart") then
				table.insert(o.parts, item)
			elseif item:IsA("Motor6D") and item.Part0 and item.Part1
				and item.Part0:IsDescendantOf(o.char) and item.Part1:IsDescendantOf(o.char) then
				table.insert(o.links, { item.Part0, item.Part1 })
			end
		end
		if #o.parts == 0 then
			local fallback = rootOf(o.char)
			if fallback then table.insert(o.parts, fallback) end
		end
		if #o.links == 0 then
			for _, pair in ipairs(partOf(o.char, "UpperTorso") and R15 or R6) do
				local a, b = partOf(o.char, pair[1]), partOf(o.char, pair[2])
				if a and b then table.insert(o.links, { a, b }) end
			end
		end
		o.scanAt = os.clock() + 1
	end
	local function screenBounds(o, camera)
		local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
		local count = 0
		for _, part in ipairs(o.parts) do
			if part:IsDescendantOf(o.char) then
				local half = part.Size / 2
				for x = -1, 1, 2 do for y = -1, 1, 2 do for z = -1, 1, 2 do
					local p = camera:WorldToViewportPoint(part.CFrame:PointToWorldSpace(half * Vector3.new(x, y, z)))
					-- Hide near-plane intersections rather than drawing enormous rectangles.
					if p.Z <= 0.1 then return end
					minX, minY = math.min(minX, p.X), math.min(minY, p.Y)
					maxX, maxY = math.max(maxX, p.X), math.max(maxY, p.Y)
					count += 1
				end end end
			end
		end
		local view = camera.ViewportSize
		if count == 0 or maxX < 0 or maxY < 0 or minX > view.X or minY > view.Y then return end
		if maxY - minY < 3 then return end
		return minX, minY, maxX - minX, maxY - minY
	end
	local function line2D(parent)
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.BorderSizePixel = 0
		frame.Parent = parent
		return frame
	end
	local function placeLine(frame, a, b, color)
		local delta = b - a
		frame.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
		frame.Size = UDim2.fromOffset(delta.Magnitude, 2)
		frame.Rotation = math.deg(math.atan2(delta.Y, delta.X))
		frame.BackgroundColor3 = color
		frame.Visible = delta.Magnitude > 0.5
	end
	local function healthOf(char, hum)
		if hum then return hum.Health, hum.MaxHealth end
		local hp, maximum = char:GetAttribute("Health"), char:GetAttribute("MaxHealth")
		if typeof(hp) ~= "number" then
			local value = char:FindFirstChild("Health", true)
			if value and (value:IsA("NumberValue") or value:IsA("IntValue")) then hp = value.Value end
		end
		if typeof(maximum) ~= "number" then
			local value = char:FindFirstChild("MaxHealth", true)
			if value and (value:IsA("NumberValue") or value:IsA("IntValue")) then maximum = value.Value end
		end
		return typeof(hp) == "number" and hp or nil, typeof(maximum) == "number" and maximum or nil
	end

	-- Shared visibility policy for ESP and radar; bounded ray work per frame.
	local sightCache={}
	local sightBudget=12
	local sightParams=RaycastParams.new()
	sightParams.FilterType=Enum.RaycastFilterType.Exclude
	sightParams.IgnoreWater=true
	local function isTeammate(subject)
		return subject~=player and player.Team~=nil and subject.Team==player.Team
	end
	local function allowed(subject)
		return not isTeammate(subject) or esp.showTeammates
	end
	local function visibleTarget(subject,character,part)
		local camera=workspace.CurrentCamera
		if not camera or not character or not part or not part:IsA("BasePart") then return nil end
		local now=os.clock()
		local record=sightCache[subject]
		local eye,point=camera.CFrame.Position,part.Position
		if record and record.character==character and record.part==part and record.camera==camera
			and now<record.expires then return record.visible end
		if sightBudget<=0 then
			if record and record.character==character and record.part==part and record.camera==camera then return record.visible end
			return nil
		end
		sightBudget=sightBudget-1
		local direction=point-eye
		local visible
		if direction.Magnitude<.01 then visible=true
		else
			local ignore={character}
			if player.Character then ignore[#ignore+1]=player.Character end
			sightParams.FilterDescendantsInstances=ignore
			local ok,hit=pcall(function() return workspace:Raycast(eye,direction,sightParams) end)
			if ok then visible=hit==nil end
		end
		sightCache[subject]={character=character,part=part,camera=camera,eye=eye,point=point,visible=visible,expires=now+.15}
		return visible
	end
	local function visualTint(subject,character,part,fallback)
		if isTeammate(subject) and esp.useTeamColor then return esp.colors.team end
		if esp.visibilityCheck then
			local visible=visibleTarget(subject,character,part)
			if visible~=nil then return visible and esp.colors.visible or esp.colors.occluded end
		end
		return fallback
	end
	connect(RunService.Heartbeat,function() sightBudget=12 end)
	connect(Players.PlayerRemoving,function(subject) sightCache[subject]=nil end)
	connect(player.CharacterRemoving,function() table.clear(sightCache) end)
	local function updatePlayer(plr)
		if not allowed(plr) then destroyObjs(plr);return end
		local char = characterOf(plr)
		if not char or not char:IsA("Model") or not char:IsDescendantOf(workspace) then
			diagnostic.missing += 1
			destroyObjs(plr)
			return
		end
		local hum = char:FindFirstChildWhichIsA("Humanoid", true)
		local root = rootOf(char)
		local hp, maximum = healthOf(char, hum)
		if not root then diagnostic.missing += 1; destroyObjs(plr); return end
		if hp and hp <= 0 then destroyObjs(plr); return end
		diagnostic.detected += 1
		local camera = workspace.CurrentCamera
		if not camera then return end
		local tint=visualTint(plr,char,char:FindFirstChild("Head") or root,nil)
		local o = objs[plr]
		if not o or o.char ~= char then
			destroyObjs(plr)
			o = { char = char, lines = {}, scanAt = 0 }
			objs[plr] = o
			o.overlay = Instance.new("Frame")
			o.overlay.Name = "ESP_" .. plr.UserId
			o.overlay.Size = UDim2.fromScale(1, 1)
			o.overlay.BackgroundTransparency = 1
			o.overlay.Parent = espGui
			o.box2D = Instance.new("Frame")
			o.box2D.BackgroundTransparency = 1
			o.box2D.BorderSizePixel = 0
			o.box2D.Parent = o.overlay
			o.outline = stroke(o.box2D, esp.colors.box, 1.5)
			o.lbl = Instance.new("TextLabel")
			o.lbl.BackgroundTransparency = 1
			o.lbl.Font = Enum.Font.GothamMedium
			o.lbl.TextSize = 12
			o.lbl.TextStrokeTransparency = 0.25
			o.lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
			o.lbl.Parent = o.overlay
			o.sideBg, o.sideFill = makeBar(o.overlay, "Side", true)
			o.topBg, o.topFill = makeBar(o.overlay, "Top", false)
		end
		if os.clock() >= o.scanAt then scanRig(o) end
		local x, y, width, height = screenBounds(o, camera)
		o.overlay.Visible = x ~= nil
		if x then
			diagnostic.drawn += 1
			o.box2D.Visible = esp.box
			o.box2D.Position = UDim2.fromOffset(x, y)
			o.box2D.Size = UDim2.fromOffset(width, height)
			o.outline.Color = tint or esp.colors.box
			o.lbl.Visible = esp.name
			o.lbl.Position = UDim2.fromOffset(x + width / 2 - 120, y - 21)
			o.lbl.Size = UDim2.fromOffset(240, 18)
			o.lbl.TextColor3 = tint or esp.colors.name
			o.lbl.Text = plr.DisplayName .. " [" .. math.round((camera.CFrame.Position - root.Position).Magnitude) .. " studs]"
			local knownHealth = hp ~= nil and maximum ~= nil and maximum > 0
			local frac = knownHealth and math.clamp(hp / maximum, 0, 1) or 0
			local color = tint or (esp.healthAuto and Color3.fromHSV(frac * 0.33, 0.85, 1) or esp.colors.health)
			o.sideBg.Visible = esp.health and knownHealth and esp.healthPos == "side"
			o.topBg.Visible = esp.health and knownHealth and esp.healthPos == "top"
			o.sideBg.Position, o.sideBg.Size = UDim2.fromOffset(x - 8, y), UDim2.fromOffset(4, height)
			o.topBg.Position, o.topBg.Size = UDim2.fromOffset(x, y - 6), UDim2.fromOffset(width, 4)
			o.sideFill.Size, o.topFill.Size = UDim2.fromScale(1, frac), UDim2.fromScale(frac, 1)
			o.sideFill.BackgroundColor3, o.topFill.BackgroundColor3 = color, color
		end
		for _, ln in pairs(o.lines) do ln.Visible = false end
		if x and esp.skeleton then
			for i, pair in ipairs(o.links) do
				local a, b = pair[1], pair[2]
				if a:IsDescendantOf(char) and b:IsDescendantOf(char) then
					local pa = camera:WorldToViewportPoint(a.Position)
					local pb = camera:WorldToViewportPoint(b.Position)
					if pa.Z > 0.1 and pb.Z > 0.1 then
						if not o.lines[i] then o.lines[i] = line2D(o.overlay) end
						placeLine(o.lines[i], Vector2.new(pa.X, pa.Y), Vector2.new(pb.X, pb.Y), tint or esp.colors.skeleton)
					end
				end
			end
		end
		if esp.chams then
			if not o.hl then
				o.hl = Instance.new("Highlight")
				o.hl.Adornee = char
				o.hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				o.hl.FillTransparency = 0.6
				o.hl.OutlineTransparency = 0
				o.hl.Parent = espFolder
			end
			o.hl.FillColor, o.hl.OutlineColor = tint or esp.colors.chams, tint or esp.colors.chams
		elseif o.hl then o.hl:Destroy(); o.hl = nil end
	end

	local active = false
	RunService:BindToRenderStep("TiagoESPStep", Enum.RenderPriority.Last.Value + 2, function()
		if unloaded then return end
		diagnostic.detected, diagnostic.drawn, diagnostic.missing, diagnostic.errors = 0, 0, 0, 0
		if not esp.enabled then
			if active then
				clearAll()
				active = false
			end
			return
		end
		active = true
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player or esp.self then
				local ok, message = pcall(updatePlayer, plr)
				if not ok then
					diagnostic.errors += 1
					local previous = objs[plr]
					if not previous or not previous.warned then
						warn("Tiago ESP / " .. plr.Name .. ": " .. tostring(message))
						if previous then previous.warned = true end
					end
					if previous and previous.overlay then previous.overlay.Visible = false end
				end
			else
				destroyObjs(plr)
			end
		end
	end)
	connect(Players.PlayerRemoving, destroyObjs)

	espCleanup = function()
		esp.enabled = false
		RunService:UnbindFromRenderStep("TiagoESPStep")
		table.clear(sightCache)
		clearAll()
		if espFolder then espFolder:Destroy() end
		if espGui then espGui:Destroy() end
	end
	connect(gui.Destroying, espCleanup)

	----------------------------------------------------------------
	-- Interface : liste défilante, chaque option se déplie pour régler sa couleur
	----------------------------------------------------------------
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ESPList"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 3
	scroll.ScrollBarImageColor3 = Theme.BorderHi
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = sub

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

	-- Detached avatar preview, visible only alongside the ESP page.
	local preview = Instance.new("CanvasGroup")
	preview.Name = "ESPPreview"
	preview.AnchorPoint = Vector2.new(0, 0.5)
	preview.Size = UDim2.fromOffset(260, 610)
	preview.BackgroundColor3 = Color3.fromRGB(4, 4, 6)
	preview.BorderSizePixel = 0
	preview.Visible = false
	preview.Parent = gui
	corner(preview, 8)
	stroke(preview, Color3.new(1,1,1), 1).Transparency=.88
	local previewScale = Instance.new("UIScale")
	previewScale.Parent = preview
	local function previewLabel(value, y, height)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.new(0, 12, 0, y)
		label.Size = UDim2.new(1, -24, 0, height)
		label.Font = Enum.Font.GothamMedium
		label.TextSize = 12
		label.TextColor3 = Theme.Text
		label.Text = value
		label.TextWrapped = true
		label.Parent = preview
		return label
	end
	previewLabel("APERCU / TON PERSONNAGE", 12, 22)
	local previewName = previewLabel(player.DisplayName, 36, 20)
	local viewport = Instance.new("ViewportFrame")
	viewport.Position = UDim2.fromOffset(12, 64)
	viewport.Size = UDim2.new(1, -24, 1, -174)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(190,190,190)
	viewport.LightColor = Color3.new(1,1,1)
	viewport.LightDirection = Vector3.new(-1, -1, -2)
	viewport.Name="AvatarViewport";viewport.ClipsDescendants=true
	viewport.Parent = preview
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local previewCamera = Instance.new("Camera")
	local orbit={yaw=0,pitch=0,zoom=1,pointer=nil,last=nil,auto=false}
	previewCamera.FieldOfView = 35
	previewCamera.Parent = viewport
	viewport.CurrentCamera = previewCamera
	local overlay = Instance.new("Frame")
	overlay.Position, overlay.Size = viewport.Position, viewport.Size
	overlay.BackgroundTransparency = 1
	overlay.ZIndex = 5
	overlay.ClipsDescendants = true
	overlay.Parent = preview
	do
		local hit=Instance.new("TextButton")
		hit.Name,hit.Position,hit.Size="PreviewOrbitInput",viewport.Position,viewport.Size
		hit.Text,hit.BackgroundTransparency,hit.AutoButtonColor,hit.ZIndex,hit.Parent="",1,false,10,preview
		local function release() orbit.pointer,orbit.last=nil,nil end
		connect(hit.InputBegan,function(input)
			if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
				orbit.pointer,orbit.last=input,input.Position
			end
		end)
		connect(UserInputService.InputChanged,function(input)
			if not orbit.pointer or not preview.Visible then return end
			if input==orbit.pointer or (orbit.pointer.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement) then
				local delta=input.Position-orbit.last;orbit.last=input.Position
				orbit.yaw=orbit.yaw-delta.X*.012;orbit.pitch=math.clamp(orbit.pitch+delta.Y*.009,-.65,.65)
			end
		end)
		connect(hit.InputChanged,function(input)
			if input.UserInputType==Enum.UserInputType.MouseWheel then orbit.zoom=math.clamp(orbit.zoom-input.Position.Z*.12,.65,1.8) end
		end)
		connect(UserInputService.InputEnded,function(input) if input==orbit.pointer then release() end end)
		connect(UserInputService.WindowFocusReleased,release)
		connect(preview:GetPropertyChangedSignal("Visible"),function() if not preview.Visible then release() end end)
		local reset=Instance.new("TextButton")
		reset.Name,reset.Text,reset.Size,reset.Position="ResetPreviewOrbit","Recentrer",UDim2.fromOffset(90,22),UDim2.new(1,-102,0,37)
		reset.BackgroundColor3,reset.TextColor3,reset.BorderSizePixel=Theme.Button,Theme.Text,0
		reset.Font,reset.TextSize,reset.Parent=Enum.Font.GothamMedium,10,preview;corner(reset,6)
		connect(reset.Activated,function() orbit.yaw,orbit.pitch,orbit.zoom=0,0,1 end)
		local auto=Instance.new("TextButton")
		auto.Name,auto.Size,auto.Position="PreviewAutoRotate",UDim2.fromOffset(100,22),UDim2.fromOffset(12,37)
		auto.BackgroundColor3,auto.TextColor3,auto.BorderSizePixel=Theme.Button,Theme.Text,0
		auto.Font,auto.TextSize,auto.Parent=Enum.Font.GothamMedium,10,preview;corner(auto,6)
		local function setAuto(value) orbit.auto=Config.boolean(value);auto.Text=orbit.auto and "Rotation : ON" or "Rotation : OFF" end
		connect(auto.Activated,function() setAuto(not orbit.auto) end)
		Config.bind("esp.previewAutoRotate",function() return orbit.auto end,setAuto)
		setAuto(false)
	end
	previewName.Parent = overlay
	previewName.TextStrokeColor3 = Color3.new(0, 0, 0)
	previewName.TextStrokeTransparency = 0.25
	previewName.ZIndex = 7
	local previewBox = Instance.new("Frame")
	previewBox.BackgroundTransparency = 1
	previewBox.Parent = overlay
	local previewOutline = stroke(previewBox, esp.colors.box, 1.5)
	local previewSide, previewSideFill = makeBar(overlay, "Side", true)
	local previewTop, previewTopFill = makeBar(overlay, "Top", false)
	local previewNote = previewLabel("Chargement du personnage...", 0, 36)
	previewNote.Position = UDim2.new(0, 12, 1, -104)
	local diagnosticsLabel = previewLabel("", 0, 52)
	diagnosticsLabel.Name = "ESPDiagnostics"
	diagnosticsLabel.Position = UDim2.new(0, 12, 1, -62)
	diagnosticsLabel.TextSize = 11
	local avatar, avatarParts, avatarLinks, previewLines = nil, {}, {}, {}
	local avatarChams, chamsParts = nil, {}
	local revision = 0
	local previewConnection
	local function rebuildPreview()
		revision += 1
		local current = revision
		task.spawn(function()
			local source = player.Character
			local ok, clone = pcall(function()
				if source and source:FindFirstChildWhichIsA("BasePart", true) then
					local archivable = source.Archivable
					source.Archivable = true
					local success, result = pcall(function() return source:Clone() end)
					source.Archivable = archivable
					if success and result then return result end
				end
				return Players:CreateHumanoidModelFromUserId(player.UserId)
			end)
			if not ok or not clone then previewNote.Text = "Personnage indisponible"; return end
			if unloaded or current ~= revision or not preview.Parent then clone:Destroy(); return end
			if avatar then avatar:Destroy() end
			if avatarChams then avatarChams:Destroy() end
			for _, line in ipairs(previewLines) do line:Destroy() end
			avatarParts, avatarLinks, previewLines = {}, {}, {}
			chamsParts = {}
            local previewInfo=Config.normalizePreviewAvatar(clone)
            orbit.focus=previewInfo.focus
			for _, item in ipairs(clone:GetDescendants()) do
				if item:IsA("LuaSourceContainer") or item:IsA("Highlight")
					or item:IsA("BillboardGui") or item:IsA("Tool") then item:Destroy()
				elseif item:IsA("BasePart") then
					item.Anchored, item.CanCollide, item.CanTouch, item.CanQuery = true, false, false, false
					item.LocalTransparencyModifier = item:GetAttribute("TiagoCostumeHidden") and 1 or 0
					table.insert(avatarParts, {part = item, color = item.Color})
				end
			end
			clone.Parent = world
			previewInfo.root.CFrame=CFrame.new(Vector3.zero,Vector3.new(0,0,-1))
			avatar = clone
			-- Separate translucent geometry makes Chams visible over clothes and textures.
			avatarChams = clone:Clone()
			avatarChams.Name = "PreviewChams"
			for _, item in ipairs(avatarChams:GetDescendants()) do
				if item:IsA("Clothing") or item:IsA("ShirtGraphic") or item:IsA("Decal")
					or item:IsA("Texture") or item:IsA("SurfaceAppearance") then
					item:Destroy()
				elseif item:IsA("BasePart") then
					item.Material = Enum.Material.SmoothPlastic
					item.Transparency = not item:GetAttribute("TiagoCostumeHidden") and item.Transparency < 0.95 and 0.6 or 1
					item.CastShadow = false
					item.Size *= 1.015
					if item:IsA("MeshPart") then item.TextureID = "" end
					table.insert(chamsParts, item)
				elseif item:IsA("SpecialMesh") then item.TextureId = "" end
			end
			for _, joint in ipairs(clone:GetDescendants()) do
				if joint:IsA("Motor6D") and joint.Part0 and joint.Part1 then
					table.insert(avatarLinks, {joint.Part0, joint.Part1})
					table.insert(previewLines, line2D(overlay))
				end
			end
			if #avatarLinks == 0 then
				for _, pair in ipairs(partOf(clone, "UpperTorso") and R15 or R6) do
					local first, second = partOf(clone, pair[1]), partOf(clone, pair[2])
					if first and second then
						table.insert(avatarLinks, {first, second})
						table.insert(previewLines, line2D(overlay))
					end
				end
			end
			local cf, size = clone:GetBoundingBox()
			local aspect = 236 / 436
			local fit = math.max(size.Y, size.X / aspect) / (2 * math.tan(math.rad(35 / 2))) * 1.2
			orbit.distance=math.max(5.5,fit+size.Z/2)
            previewCamera.CFrame=CFrame.lookAt(orbit.focus+Vector3.new(0,.3,-orbit.distance),orbit.focus)
		end)
	end
	rebuildPreview()
	connect(player.CharacterAdded, function() task.delay(0.5, rebuildPreview) end)
	connect(player.CharacterAppearanceLoaded, rebuildPreview)
	connect(gui:GetAttributeChangedSignal("AvatarSkinRevision"),rebuildPreview)
	connect(gui.Destroying, function()
		revision += 1
		if avatarChams then avatarChams:Destroy() end
		if previewConnection then previewConnection:Disconnect() end
	end)
	local function project(point, width, height)
		local p = previewCamera.CFrame:PointToObjectSpace(point)
		local focal = height / (2 * math.tan(math.rad(previewCamera.FieldOfView / 2)))
		return Vector2.new(width / 2 + p.X * focal / -p.Z, height / 2 - p.Y * focal / -p.Z)
	end
	previewConnection = connect(RunService.RenderStepped, function(dt)
		if unloaded then return end
		local shown = esp.preview and sub.Visible and pages.ESP.Visible and main.Visible and not minimized
		preview.Visible = shown
		local reserve = shown and 272 or 0
		if main:GetAttribute("ESPPreviewWidth") ~= reserve then main:SetAttribute("ESPPreviewWidth", reserve) end
		if not shown then return end
		previewScale.Scale = scale.Scale
		local right=Config.view and Config.view.state().dockRight~=false
        local pos=main.AbsolutePosition-gui.AbsolutePosition;local size=main.AbsoluteSize
        preview.AnchorPoint=Vector2.new(right and 1 or 0,.5)
        preview.Position=UDim2.fromOffset(right and pos.X-12 or pos.X+size.X+12,pos.Y+size.Y/2)
		preview.Size = UDim2.fromOffset(260, main.AbsoluteSize.Y / math.max(scale.Scale, 0.001))
		preview.GroupTransparency = main.GroupTransparency
		preview.BackgroundColor3=Theme.Background
		preview.BackgroundTransparency=.14
		previewName.Visible, previewName.TextColor3 = esp.name, esp.colors.name
		if avatar then
			local width, height = overlay.AbsoluteSize.X / scale.Scale, overlay.AbsoluteSize.Y / scale.Scale
			local cf, size = avatar:GetBoundingBox()
			if orbit.auto and not orbit.pointer then orbit.yaw=orbit.yaw+dt*.35 end
			local aspect=math.max(width,1)/math.max(height,1)
			local fit=math.max(size.Y,size.X/aspect)/(2*math.tan(math.rad(previewCamera.FieldOfView/2)))*1.2+size.Z/2
			local direction=Vector3.new(math.sin(orbit.yaw)*math.cos(orbit.pitch),math.sin(orbit.pitch),-math.cos(orbit.yaw)*math.cos(orbit.pitch))
            local focus=orbit.focus or cf.Position
			previewCamera.CFrame=CFrame.lookAt(focus+direction*math.max(5.5,fit)*orbit.zoom,focus)
			local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
			for x = -1, 1, 2 do for y = -1, 1, 2 do for z = -1, 1, 2 do
				local p = project(cf:PointToWorldSpace(size / 2 * Vector3.new(x, y, z)), width, height)
				minX, minY, maxX, maxY = math.min(minX, p.X), math.min(minY, p.Y), math.max(maxX, p.X), math.max(maxY, p.Y)
			end end end
			previewBox.Visible, previewOutline.Color = esp.box, esp.colors.box
			previewBox.Position, previewBox.Size = UDim2.fromOffset(minX, minY), UDim2.fromOffset(maxX-minX, maxY-minY)
			previewName.Position = UDim2.fromOffset(minX - 30, minY - 23)
			previewName.Size = UDim2.fromOffset(maxX - minX + 60, 20)
			previewName.Text = player.DisplayName .. " [25 studs]"
			local hum = player.Character and player.Character:FindFirstChildWhichIsA("Humanoid", true)
			local fraction = hum and hum.MaxHealth > 0 and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 1
			local color = esp.healthAuto and Color3.fromHSV(fraction * 0.33, 0.85, 1) or esp.colors.health
			previewSide.Visible, previewTop.Visible = esp.health and esp.healthPos == "side", esp.health and esp.healthPos == "top"
			previewSide.Position, previewSide.Size = UDim2.fromOffset(minX-8,minY), UDim2.fromOffset(4,maxY-minY)
			previewTop.Position, previewTop.Size = UDim2.fromOffset(minX,minY-7), UDim2.fromOffset(maxX-minX,4)
			previewSideFill.Size, previewTopFill.Size = UDim2.fromScale(1,fraction), UDim2.fromScale(fraction,1)
			previewSideFill.BackgroundColor3, previewTopFill.BackgroundColor3 = color, color
			if avatarChams then avatarChams.Parent = esp.chams and world or nil end
			for _, part in ipairs(chamsParts) do
				if part.Parent then part.Color = esp.colors.chams end
			end
			for i, pair in ipairs(avatarLinks) do
				local ln = previewLines[i]
				ln.ZIndex = 6
				ln.Visible = false
				if esp.skeleton and pair[1].Parent and pair[2].Parent then
					placeLine(ln, project(pair[1].Position,width,height), project(pair[2].Position,width,height), esp.colors.skeleton)
				end
			end
			previewNote.Text = "Glisse pour tourner / molette pour zoomer"
		end
		if not esp.enabled then diagnosticsLabel.Text = "ESP desactive / apercu actif"
		else diagnosticsLabel.Text = string.format("%d joueurs / %d personnages\n%d visibles / %d absents / %d erreurs", #Players:GetPlayers(), diagnostic.detected, diagnostic.drawn, diagnostic.missing, diagnostic.errors) end
	end)

	-- Options spécifiques à la vie : position de la barre + couleur auto
	local function buildHealthExtra(panel, y)
		local holder = Instance.new("Frame")
		holder.Position = UDim2.fromOffset(8, y)
		holder.Size = UDim2.new(1, -16, 0, 22)
		holder.BackgroundTransparency = 1
		holder.Parent = panel

		local ll = Instance.new("UIListLayout")
		ll.FillDirection = Enum.FillDirection.Horizontal
		ll.Padding = UDim.new(0, 4)
		ll.SortOrder = Enum.SortOrder.LayoutOrder
		ll.Parent = holder

		local chips = {}
		local function refreshChips()
			local states = {
				side = esp.healthPos == "side",
				top = esp.healthPos == "top",
				auto = esp.healthAuto,
			}
			for id, info in pairs(chips) do
				local on = states[id]
				tween(info.btn, 0.2, { BackgroundColor3 = on and Color3.fromRGB(34, 34, 46) or Theme.Pill })
				tween(info.st, 0.2, { Transparency = on and 0 or 0.55 })
			end
		end

		local function chip(id, text, idx, onClick)
			local b = Instance.new("TextButton")
			b.Size = UDim2.new(1 / 3, -3, 1, 0)
			b.LayoutOrder = idx
			b.BackgroundColor3 = Theme.Pill
			b.Text = text
			b.Font = Enum.Font.GothamMedium
			b.TextSize = 10
			b.TextColor3 = Theme.Text
			b.AutoButtonColor = false
			b.Parent = holder
			corner(b, R_BTN)
			local st = stroke(b, Theme.BorderHi, 1)
			st.Transparency = 0.55
			chips[id] = { btn = b, st = st }

			connect(b.MouseEnter, function()
				playHover()
			end)
			connect(b.MouseButton1Click, function()
				onClick()
				refreshChips()
			end)
		end

		refreshHealth=refreshChips
		chip("side", "Barre côté", 1, function() esp.healthPos = "side" end)
		chip("top", "Barre dessus", 2, function() esp.healthPos = "top" end)
		chip("auto", "Couleur auto", 3, function() esp.healthAuto = not esp.healthAuto end)
		refreshChips()
	end

	local order = 0
	-- text : nom affiché | key : booléen dans esp | colorKey : clé de couleur (nil = pas de panneau)
	local function addFeature(text, key, colorKey, buildExtra, extraH)
		order += 1
		local hasPanel = colorKey ~= nil
		local panelH = 100 + (extraH or 0)
		local openH = 36 + panelH + 2

		local holder = Instance.new("Frame")
		holder.Name = text
		holder:SetAttribute("ConfigKey",key or ("color."..tostring(colorKey)))
		holder.Size = UDim2.new(1, -8, 0, 32)
		holder.BackgroundTransparency = 1
		holder.ClipsDescendants = true
		holder.LayoutOrder = order
		holder.Parent = scroll

		local header = Instance.new("TextButton")
		header.Name = "Header"
		header.Size = UDim2.new(1, -2, 0, 30)
		header.Position = UDim2.fromOffset(1, 1)
		header.BackgroundColor3 = Theme.Button
		header.BorderSizePixel = 0
		header.Text = ""
		header.AutoButtonColor = false
		header.Parent = holder
		corner(header, R_ROW)
		local hs = stroke(header, Theme.Border, 1)

		local l = Instance.new("TextLabel")
		l.Size = UDim2.new(1, -130, 1, 0)
		l.Position = UDim2.fromOffset(14, 0)
		l.BackgroundTransparency = 1
		l.Text = text
		l.Font = Enum.Font.GothamMedium
		l.TextSize = 12
		l.TextColor3 = Theme.Text
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Parent = header

		-- Interrupteur on/off
		local btn = Instance.new("TextButton")
		btn.AnchorPoint = Vector2.new(1, 0.5)
		btn.Size = UDim2.fromOffset(44, 22)
		btn.Position = UDim2.new(1, -8, 0.5, 0)
		btn.BackgroundColor3 = Theme.Pill
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.Parent = header
		corner(btn, 11)
		local st = stroke(btn, Theme.BorderHi, 1)
		st.Transparency = 0.55
		local knob = makeKnob(btn)
		local sc = Instance.new("UIScale")
		sc.Parent = btn

		btn.Visible=key~=nil
		if key then
		local function set(val)
			esp[key] = val
			setSwitch(btn, knob, st, val)
		end
		set(esp[key])
		Config.bind("esp."..key,function() return esp[key] end,function(value) set(Config.boolean(value)) end,key=="enabled" and 80 or 10)

		connect(btn.MouseEnter, function()
			playHover()
			tween(sc, 0.25, { Scale = 1.04 }, Enum.EasingStyle.Back)
		end)
		connect(btn.MouseLeave, function()
			tween(sc, 0.25, { Scale = 1 })
		end)
		connect(btn.MouseButton1Click, function()
			set(not esp[key])
		end)
		end

		connect(header.MouseEnter, function()
			tween(header, 0.25, { BackgroundColor3 = Theme.ButtonHi })
			tween(hs, 0.25, { Color = Theme.BorderHi })
		end)
		connect(header.MouseLeave, function()
			tween(header, 0.25, { BackgroundColor3 = Theme.Button })
			tween(hs, 0.25, { Color = Theme.Border })
		end)

		if not hasPanel then return end

		-- Pastille de couleur + flèche
		local dot = Instance.new("Frame")
		dot:SetAttribute("UserColor",true)
		dot.AnchorPoint = Vector2.new(1, 0.5)
		dot.Size = UDim2.fromOffset(14, 14)
		dot.Position = UDim2.new(1, key and -62 or -18, 0.5, 0)
		dot.BackgroundColor3 = esp.colors[colorKey]
		dot.BorderSizePixel = 0
		dot.Parent = header
		corner(dot, 7)
		local ds = stroke(dot, Theme.BorderHi, 1)
		ds.Transparency = 0.3

		local arrow = Instance.new("TextLabel")
		arrow.AnchorPoint = Vector2.new(0.5, 0.5)
		arrow.Size = UDim2.fromOffset(14, 14)
		arrow.Position = UDim2.new(1, key and -86 or -44, 0.5, 0)
		arrow.BackgroundTransparency = 1
		arrow.Text = ">"
		arrow.Font = Enum.Font.SourceSansBold
		arrow.TextSize = 10
		arrow.TextColor3 = Theme.SubText
		arrow.Parent = header

		-- Panneau déplié
		local panel = Instance.new("Frame")
		panel.Name = "Panel"
		panel.Position = UDim2.fromOffset(1, 36)
		panel.Size = UDim2.new(1, -2, 0, panelH)
		panel.BackgroundColor3 = Theme.Element
		panel.BorderSizePixel = 0
		panel.Parent = holder
		corner(panel, R_ROW)
		stroke(panel, Theme.Border, 1)

		local updatePicker=makeColorPicker(panel, 8, esp.colors[colorKey], function(c)
			esp.colors[colorKey] = c
			dot.BackgroundColor3 = c
		end)

		Config.bind("esp.color."..colorKey,function() return Config.rgb(esp.colors[colorKey]) end,function(value) updatePicker(Config.color(value)) end)
		if buildExtra then
			buildExtra(panel, 100)
		end

		local open = false
		connect(header.MouseButton1Click, function()
			open = not open
			tween(holder, 0.35, {
				Size = UDim2.new(1, -8, 0, open and openH or 32),
			})
			tween(arrow, 0.3, {
				Rotation = open and 90 or 0,
				TextColor3 = open and Theme.Text or Theme.SubText,
			}, Enum.EasingStyle.Back)
		end)
	end

	local function espSection(value)
		order+=1
		local title=Instance.new("TextLabel")
		title.Name,title.LayoutOrder,title.Size="Section",order,UDim2.new(1,-8,0,20)
		title.BackgroundTransparency,title.Text,title.TextSize,title.Font=1,value,10,Enum.Font.GothamBold
		title.TextColor3,title.TextXAlignment,title.Parent=Theme.SubText,Enum.TextXAlignment.Left,scroll
	end
	espSection("GENERAL")
	addFeature("Activer", "enabled")
	addFeature("Afficher l'apercu", "preview")
	addFeature("Self (sur soi-meme)", "self")
	espSection("EQUIPE")
	addFeature("Afficher les alliés", "showTeammates")
	addFeature("Couleur Alliés", "useTeamColor", "team")
	espSection("VISIBILITE")
	addFeature("Visibility Check", "visibilityCheck")
	addFeature("Couleur Visible", nil, "visible")
	addFeature("Couleur Derrière un mur", nil, "occluded")
	espSection("RENDU")
	addFeature("Skeleton", "skeleton", "skeleton")
	addFeature("Box 2D", "box", "box")
	addFeature("Chams", "chams", "chams")
	espSection("INFORMATIONS")
	addFeature("Nom + distance", "name", "name")
	addFeature("Vie", "health", "health", buildHealthExtra, 30)

	Config.espVisuals={State=esp,List=scroll,Character=characterOf,Root=rootOf,
		Allowed=allowed,Tint=visualTint,Visible=visibleTarget,AddFeature=addFeature,Section=espSection,
		Order=function() return order end,SectionOrder=function(amount) order=order+amount end}
end

----------------------------------------------------------------
-- Pseudo personnalisé au-dessus de la tête
----------------------------------------------------------------
-- Camera lock and optional local Raycast redirection; no server damage changes.
do
	local page = subPages["41mb07"]
	for _, child in ipairs(page:GetChildren()) do child:Destroy() end
	local cfg = {
		enabled = false, showFov = true, teamCheck = false, wallCheck = true,
		sticky = true, radius = 140, distance = 5000, smooth = 35,
		silent = false, silentMethod = "Raycast",
		part = "Auto", mode = "Maintenir",
		binding = Enum.UserInputType.MouseButton2,
	}
	local held, toggled, capturing = false, false, false
	local windowFocused = true
	local locked, bindButton
	local aimRotation, lastLock, lostAt
	local aimModel
	local cameraBridge={camera=nil,applied=nil,active=false,settle=0,module=nil}
	local silentState=nil
	local aimStatus=nil
	local function syncNativeCamera(camera)
		local module=cameraBridge.module
		if not module then return end
		pcall(function()
			local controller=type(module.GetActiveCameraController)=="function" and module:GetActiveCameraController() or module.activeCamera
			if type(controller)=="table" then
				controller.lastCameraTransform=camera.CFrame
				if controller.panBeginLook then controller.panBeginLook=camera.CFrame.LookVector end
			end
		end)
	end
	local function releaseCamera()
		if cameraBridge.active then cameraBridge.active=false;cameraBridge.settle=2 end
	end
	local function appliedCamera(camera)
		cameraBridge.camera,cameraBridge.applied,cameraBridge.active,cameraBridge.settle=camera,camera.CFrame,true,0
		syncNativeCamera(camera)
	end
	task.spawn(function()
		pcall(function()
			local scripts=player:FindFirstChild("PlayerScripts")
			local module=scripts and scripts:FindFirstChild("PlayerModule")
			if module then cameraBridge.module=require(module):GetCameras() end
		end)
	end)
	local function ensureSilentHook()
		if silentState then return true end
		if type(hookmetamethod)~="function" or type(getnamecallmethod)~="function" or type(checkcaller)~="function" then
			return false,"API Raycast de l'executeur indisponible"
		end
		local environment=type(getgenv)=="function" and getgenv() or _G
		local existing=environment.TiagoSilentRaycastState
		if type(existing)=="table" and existing.version==2 and existing.installed then
			silentState=existing;silentState.active=false;return true
		end
		if type(existing)=="table" then existing.active=false end
		local runtime={version=2,installed=false,active=false,part=nil,camera=nil,root=nil,method="Raycast",redirects=0,lastMethod=nil}
		local original
		local callback=function(self,...)
			local method=getnamecallmethod()
			local legacy=method=="FindPartOnRay" or method=="FindPartOnRayWithIgnoreList" or method=="FindPartOnRayWithWhitelist"
			local selected=runtime.method or "Raycast"
			local supported=method=="Raycast" or legacy
			local selectedMethod=selected=="Auto" or selected==method or (selected=="Legacy" and legacy)
			if runtime.active and self==workspace and supported and selectedMethod and not checkcaller() then
				local args=table.pack(...)
				local ray=legacy and args[1]
				local origin,direction
				if legacy then
					if typeof(ray)=="Ray" then origin,direction=ray.Origin,ray.Direction end
				else origin,direction=args[1],args[2] end
				local part,camera=runtime.part,runtime.camera
				if typeof(origin)=="Vector3" and typeof(direction)=="Vector3" and part and part.Parent and camera then
					local length=direction.Magnitude
					local delta=part.Position-origin
					local nearCamera=(origin-camera.CFrame.Position).Magnitude<=18
					local nearCharacter=runtime.root and runtime.root.Parent and (origin-runtime.root.Position).Magnitude<=12
					if length>.01 and delta.Magnitude>.01 and delta.Magnitude<=length and (nearCamera or nearCharacter)
						and direction.Unit:Dot(camera.CFrame.LookVector)>.85 then
						if legacy then args[1]=Ray.new(origin,delta.Unit*length) else args[2]=delta.Unit*length end
						runtime.redirects=runtime.redirects+1;runtime.lastMethod=method
						return original(self,table.unpack(args,1,args.n))
					end
				end
			end
			return original(self,...)
		end
		local ok,message=pcall(function()
			original=hookmetamethod(game,"__namecall",type(newcclosure)=="function" and newcclosure(callback) or callback)
			assert(type(original)=="function","Backend Raycast invalide")
		end)
		if not ok then return false,tostring(message) end
		runtime.installed=true;silentState=runtime;environment.TiagoSilentRaycastState=runtime
		return true
	end
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "AimbotList"
	scroll.Position=UDim2.fromOffset(0,42)
	scroll.Size = UDim2.new(1,0,1,-42)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.Parent = page
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll
	local order = 0
	local function row(labelText)
		order += 1
		local frame = Instance.new("Frame")
		frame.Name = labelText
		frame.Size = UDim2.new(1, -8, 0, 32)
		frame.LayoutOrder = order
		frame.BackgroundColor3 = Theme.Button
		frame.BorderSizePixel = 0
		frame.Parent = scroll
		corner(frame, 8)
		stroke(frame, Theme.Border, 1)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(12, 0)
		label.Size = UDim2.new(0.56, -12, 1, 0)
		label.Text = labelText
		label.Font = Enum.Font.GothamMedium
		label.TextSize = 12
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextColor3 = Theme.Text
		label.Parent = frame
		return frame
	end
	local function control(frame, class)
		local button = Instance.new(class or "TextButton")
		button.Size = UDim2.new(0.42, -8, 0, 26)
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -8, 0.5, 0)
		button.BackgroundColor3 = Theme.Pill
		button.BorderSizePixel = 0
		button.TextColor3 = Theme.Text
		button.Font = Enum.Font.GothamMedium
		button.TextSize = 11
		button.Parent = frame
		if button:IsA("TextButton") then
			button.AutoButtonColor = false
			connect(button.MouseEnter, function()
				if not button:GetAttribute("SwitchControl") then tween(button, 0.12, { BackgroundColor3 = Theme.ButtonHi }) end
			end)
			connect(button.MouseLeave, function()
				if not button:GetAttribute("SwitchControl") then tween(button, 0.12, { BackgroundColor3 = Theme.Pill }) end
			end)
		end
		corner(button, 6)
		return button
	end
	local function toggle(label, key)
		local frame=row(label)
		frame:SetAttribute("ConfigKey",key)
		local button = control(frame)
		button:SetAttribute("SwitchControl", true)
		button.Size = UDim2.fromOffset(44, 22)
		button.Text = ""
		local border = stroke(button, Theme.BorderHi, 1)
		local knob = makeKnob(button)
		setSwitch(button, knob, border, cfg[key])
		local function set(value)
			value=Config.boolean(value)
			if key=="silent" and value then
				local ok,message=ensureSilentHook()
				if not ok then
					if aimStatus then aimStatus.Text="Silent Aim indisponible : "..tostring(message) end
					cfg.silent=false;setSwitch(button,knob,border,false);return
				end
			end
			cfg[key]=value
			releaseCamera()
			if silentState then silentState.active=false end
			locked,aimRotation,lastLock,lostAt,aimModel=nil,nil,nil,nil,nil
			if key=="enabled" then held,toggled=false,false end
			setSwitch(button,knob,border,cfg[key])
		end
		Config.bind("aim."..key,function() return cfg[key] end,set,key=="enabled" and 80 or 10)
		connect(button.Activated,function() set(not cfg[key]) end)
		connect(button.MouseLeave, function() setSwitch(button, knob, border, cfg[key]) end)
	end
	local function choice(label, key, values)
		local frame=row(label)
		frame:SetAttribute("ConfigKey",key)
		local button=control(frame)
		local names={FindPartOnRay="Ray simple",FindPartOnRayWithIgnoreList="Ray / IgnoreList",FindPartOnRayWithWhitelist="Ray / Whitelist"}
		local function caption() return key=="silentMethod" and (names[cfg[key]] or cfg[key]) or cfg[key] end
		local function set(value)
			cfg[key]=Config.choice(value,values);button.Text=caption()
			locked,held,toggled=nil,false,false
			releaseCamera();if silentState then silentState.active=false;silentState.method=cfg.silentMethod end
		end
		button.Text=caption()
		Config.bind("aim."..key,function() return cfg[key] end,set)
		connect(button.Activated,function()
			local index=table.find(values,cfg[key]) or 1
			set(values[index % #values+1])
		end)
	end
	local function slider(label, key, low, high, decimals, unit)
		local frame = row(label)
		frame:SetAttribute("ConfigKey",key)
		frame:SetAttribute("SliderRow",true);frame:SetAttribute("DenseCard",true)
		frame.Size = UDim2.new(1, -8, 0, 64)
		local caption = frame:FindFirstChildOfClass("TextLabel")
		caption.Position = UDim2.fromOffset(12, 4)
		caption.Size = UDim2.new(0.7, -12, 0, 22)
		local value = Instance.new("TextLabel")
		value.BackgroundTransparency = 1
		value.Position = UDim2.new(0.7, 0, 0, 4)
		value.Size = UDim2.new(0.3, -12, 0, 22)
		value.TextXAlignment = Enum.TextXAlignment.Right
		value.Font, value.TextSize, value.TextColor3 = Enum.Font.GothamMedium, 12, Theme.Text
		value.Parent = frame
		local hit = Instance.new("TextButton")
		hit.Position = UDim2.fromOffset(12, 26)
		hit.Size = UDim2.new(1, -24, 0, 22)
		hit.BackgroundTransparency, hit.Text, hit.AutoButtonColor = 1, "", false
		hit.Parent = frame
		local rail = Instance.new("Frame")
		rail.Position, rail.Size = UDim2.new(0,0,0.5,-3), UDim2.new(1,0,0,6)
		rail.BorderSizePixel, rail.BackgroundColor3 = 0, Color3.fromRGB(37,43,55)
		rail.Parent = hit
		corner(rail, 3)
		local fill = Instance.new("Frame")
		fill.Size, fill.BorderSizePixel = UDim2.fromScale(0,1), 0
		fill.BackgroundColor3 = Color3.fromRGB(228,228,231)
		fill.Parent = rail
		corner(fill, 3)
		local knob = Instance.new("Frame")
		knob.AnchorPoint, knob.Size = Vector2.new(0.5,0.5), UDim2.fromOffset(16,16)
		knob.BorderSizePixel, knob.BackgroundColor3 = 0, Theme.Text
		knob.Parent = rail
		corner(knob, 8)
		local dragging, pointer = false, nil
		local function refresh()
			local ratio = math.clamp((cfg[key]-low)/(high-low),0,1)
			fill.Size, knob.Position = UDim2.fromScale(ratio,1), UDim2.fromScale(ratio,0.5)
			value.Text = string.format("%." .. decimals .. "f",cfg[key]) .. (unit or "")
		end
		Config.bind("aim."..key,function() return cfg[key] end,function(value)
			local factor=10^decimals
			cfg[key]=math.round(Config.number(value,low,high)*factor)/factor;refresh()
		end)
		local function move(x)
			if hit.AbsoluteSize.X <= 0 then return end
			local ratio = math.clamp((x-hit.AbsolutePosition.X)/hit.AbsoluteSize.X,0,1)
			local factor = 10 ^ decimals
			cfg[key] = math.clamp(math.round((low+(high-low)*ratio)*factor)/factor,low,high)
			refresh()
		end
		connect(hit.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging, pointer = true, input
				scroll.ScrollingEnabled = false
				move(input.Position.X)
			end
		end)
		connect(UserInputService.InputChanged, function(input)
			if dragging and (input == pointer or input.UserInputType == Enum.UserInputType.MouseMovement) then move(input.Position.X) end
		end)
		local function finish()
			if not dragging then return end
			dragging, pointer = false, nil
			scroll.ScrollingEnabled = true
		end
		connect(UserInputService.InputEnded, function(input)
			if input == pointer or input.UserInputType == Enum.UserInputType.MouseButton1 then finish() end
		end)
		connect(UserInputService.WindowFocusReleased, finish)
		refresh()
	end

	toggle("Activer le ciblage", "enabled")
	toggle("Utiliser le Silent Aim", "silent")
	choice("Methode de tir", "silentMethod", {"Raycast","Auto","Legacy","FindPartOnRay","FindPartOnRayWithIgnoreList","FindPartOnRayWithWhitelist"})
	aimStatus=Instance.new("TextLabel")
	aimStatus.Name,aimStatus.Size,aimStatus.BackgroundTransparency="AimBackendStatus",UDim2.new(1,-8,0,46),1
	aimStatus.Font,aimStatus.TextSize,aimStatus.TextColor3=Enum.Font.GothamMedium,10,Theme.SubText
	aimStatus.TextWrapped,aimStatus.TextXAlignment,aimStatus.Parent=true,Enum.TextXAlignment.Left,scroll
	aimStatus:SetAttribute("UserText",true)
	aimStatus.Text="Camera : vise normalement. Silent : rayons d'armes compatibles, sans bouger la camera."
	slider("Champ de visee", "radius", 20, 600, 0, " px")
	slider("Smooth", "smooth", 0, 100, 0, " %")
	toggle("Ignorer les allies", "teamCheck")
	toggle("Afficher le cercle", "showFov")
	choice("Activation", "mode", { "Maintenir", "Basculer", "Toujours" })
	bindButton = control(row("Touche d'activation"))
	local function bindingName()
		return cfg.binding == Enum.UserInputType.MouseButton2 and "Clic droit" or cfg.binding.Name
	end
	bindButton.Text = bindingName()
	bindButton.Parent:SetAttribute("ConfigKey","binding")
	Config.bind("aim.binding",function() return {kind=cfg.binding.EnumType==Enum.KeyCode and "KeyCode" or "UserInputType",name=cfg.binding.Name} end,function(value)
		assert(type(value)=="table" and type(value.name)=="string","Invalid binding")
		if value.kind=="KeyCode" then
			local key=Enum.KeyCode[value.name];assert(key and key~=Enum.KeyCode.Unknown and key~=Enum.KeyCode.Escape,"Invalid key");cfg.binding=key
		else
			assert(value.kind=="UserInputType","Invalid binding type")
			cfg.binding=Enum.UserInputType[Config.choice(value.name,{"MouseButton2","MouseButton3"})]
		end
		held,toggled,locked=false,false,nil;bindButton.Text=bindingName()
	end)
	connect(bindButton.Activated, function()
		capturing = true
		held, toggled, locked = false, false, nil
		bindButton.Text = "Touche / Echap"
	end)
	choice("Zone cible", "part", { "Auto", "Head", "Torso" })
	slider("Distance maximale", "distance", 50, 5000, 0, " studs")
	toggle("Verifier les obstacles", "wallCheck")

	local ranks={enabled=2,silent=42,silentMethod=43,mode=4,binding=5,part=12,radius=13,distance=14,teamCheck=15,wallCheck=16,smooth=22,showFov=32}
	for _,row in ipairs(scroll:GetChildren()) do
		if row:IsA("GuiObject") then row.LayoutOrder=ranks[row:GetAttribute("ConfigKey")] or row.LayoutOrder end
	end
	aimStatus.LayoutOrder=44
	for _,entry in ipairs({{1,"ACTIVATION COMMUNE"},{11,"CIBLAGE"},{21,"CAMERA"},{31,"AFFICHAGE"},{41,"SILENT AIM"}}) do
		local title=Instance.new("TextLabel")
		title.LayoutOrder,title.Size,title.BackgroundTransparency=entry[1],UDim2.new(1,-8,0,20),1
		title.Text,title.Font,title.TextSize,title.TextColor3=entry[2],Enum.Font.GothamBold,10,Theme.SubText
		title.TextXAlignment,title.Parent=Enum.TextXAlignment.Left,scroll
	end


	local backendHelp=Instance.new("TextLabel")
	backendHelp.Name,backendHelp.LayoutOrder="SilentMethodHelp",45
	backendHelp.Size,backendHelp.BackgroundTransparency=UDim2.new(1,-8,0,128),1
	backendHelp.Text="Silent actif : la camera reste libre. Auto : Raycast + anciennes API Ray. Legacy : anciennes API uniquement. Les listes ignorees/autorisees et la portee sont conservees.\nLe compteur indique des rayons rediriges, pas des tirs touches. Aucun support universel : projectiles, tirs serveur et systemes personnalises demandent une integration propre au jeu."
	backendHelp.TextWrapped,backendHelp.TextSize,backendHelp.Font=true,10,Enum.Font.GothamMedium
	backendHelp.TextColor3,backendHelp.Parent=Theme.SubText,scroll
	backendHelp:SetAttribute("UserText",true)
	local categories=Instance.new("Frame")
	categories.Name,categories.Size,categories.BackgroundTransparency,categories.Parent="AimCategories",UDim2.new(1,-8,0,34),1,page
	local categoryButtons={}
	local function showCategory(name)
		for _,item in ipairs(scroll:GetChildren()) do
			if item:IsA("GuiObject") then
				local rank=item.LayoutOrder
				item.Visible=item:GetAttribute("CombatCommon")==true or rank<10 or (name=="Camera" and rank>=20 and rank<30)
					or (name=="Silent Aim" and rank>=40) or (name=="Ciblage" and rank>=10 and rank<20)
					or (name=="Ciblage" and rank>=30 and rank<40)
			end
		end
		for key,button in pairs(categoryButtons) do
			tween(button,.2,{BackgroundColor3=key==name and Theme.ButtonHi or Theme.Button,TextColor3=key==name and Theme.Text or Theme.SubText})
		end
		scroll.CanvasPosition=Vector2.zero
	end
	for index,name in ipairs({"Camera","Silent Aim","Ciblage"}) do
		local button=Instance.new("TextButton")
		button.Name,button.Text=name,name
		button.Size,button.Position=UDim2.new(1/3,-4,1,0),UDim2.new((index-1)/3,0,0,0)
		button.Font,button.TextSize,button.AutoButtonColor=Enum.Font.GothamMedium,11,false
		button.BorderSizePixel,button.Parent=0,categories;corner(button,8)
		categoryButtons[name]=button
		connect(button.Activated,function() showCategory(name) end)
	end
	Config.openAimCategory=showCategory
	showCategory("Camera")

	local circle = Instance.new("Frame")
	circle.Name = "AimFOV"
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.BackgroundTransparency = 1
	circle.Visible = false
	circle.Parent = gui
	corner(circle, 1000)
	local ring = stroke(circle, Color3.fromRGB(228,228,231), 1)
	ring.Transparency = 0.35
	local function matches(input)
		return input.KeyCode == cfg.binding or input.UserInputType == cfg.binding
	end
	connect(UserInputService.InputBegan, function(input, processed)
    if Config.shortcutCapturing or os.clock()<(Config.shortcutCaptureUntil or 0) then return end
		if capturing then
			if input.KeyCode == Enum.KeyCode.Escape then
				capturing = false
			elseif input.UserInputType == Enum.UserInputType.Keyboard then
				if Config.tryKey then Config.tryKey("aim.binding",{kind="KeyCode",name=input.KeyCode.Name}) else cfg.binding=input.KeyCode end
				capturing = false
			elseif input.UserInputType == Enum.UserInputType.MouseButton2
				or input.UserInputType == Enum.UserInputType.MouseButton3 then
				cfg.binding = input.UserInputType
				capturing = false
			end
			if not capturing then bindButton.Text = bindingName() end
			return
		end
		if listeningTarget or UserInputService:GetFocusedTextBox() then return end
		if processed and input.UserInputType == Enum.UserInputType.Keyboard then return end
		local mouse = UserInputService:GetMouseLocation()
		for _, object in ipairs(playerGui:GetGuiObjectsAtPosition(mouse.X, mouse.Y)) do
			if object:IsDescendantOf(main) and main.Visible and not minimized then return end
		end
		if matches(input) and cfg.enabled then
			held = true
			toggled = not toggled
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if matches(input) then held = false;if cfg.mode=="Maintenir" then releaseCamera();if silentState then silentState.active=false end end end
	end)
	connect(UserInputService.WindowFocusReleased, function()
		windowFocused = false
		releaseCamera();if silentState then silentState.active=false end
		held, toggled, locked = false, false, nil
	end)
	connect(UserInputService.WindowFocused, function() windowFocused = true end)
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.RespectCanCollide = true
	local function candidate(other, camera, center, retained)
		if other == player then return end
		if cfg.teamCheck and player.Team ~= nil and other.Team ~= nil
			and not player.Neutral and not other.Neutral and player.Team == other.Team then return end
		local char = resolveCharacter(other)
		local hum = char and char:FindFirstChildWhichIsA("Humanoid", true)
		if not char or (hum and hum.Health <= 0) then return end
		local parts, seen = {}, {}
		local function add(name)
			local part = char:FindFirstChild(name, true)
			if part and part:IsA("BasePart") and not seen[part] then
				seen[part] = true
				table.insert(parts, part)
			end
		end
		if cfg.part == "Head" then add("Head")
		elseif cfg.part == "Torso" then add("UpperTorso"); add("Torso"); add("LowerTorso")
		else add("Head"); add("UpperTorso"); add("Torso"); add("LowerTorso") end
		if #parts == 0 then
			add("HumanoidRootPart")
			local primary = char.PrimaryPart or char:FindFirstChildWhichIsA("BasePart", true)
			if primary and not seen[primary] then table.insert(parts,primary) end
		end
		local selected
		for _, part in ipairs(parts) do
			local delta = part.Position - camera.CFrame.Position
			local distance = delta.Magnitude
			local projected, onScreen = camera:WorldToViewportPoint(part.Position)
			local offset = (Vector2.new(projected.X,projected.Y)-center).Magnitude
			if distance <= cfg.distance and distance > 0.01 and onScreen and projected.Z > 0
				and offset <= cfg.radius * (retained and 1.15 or 1) then
				local visible = true
				if cfg.wallCheck then
					local hit = workspace:Raycast(camera.CFrame.Position,delta,rayParams)
					visible = not hit or hit.Instance:IsDescendantOf(char)
				end
				if visible then
					-- Prefer head while available; fall back to visible torso instead of rejecting the player.
					selected = { player = other, model = char, part=part, position = part.Position, score = offset }
					break
				end
			end
		end
		return selected
	end

	local stepName = "TiagoAimStep"
	RunService:BindToRenderStep(stepName.."Seed",Enum.RenderPriority.Camera.Value-1,function()
		local camera=workspace.CurrentCamera
		if unloaded or freecamActive or camera~=cameraBridge.camera then cameraBridge.active,cameraBridge.settle,cameraBridge.applied=false,0,nil;return end
		if cameraBridge.applied and (cameraBridge.active or cameraBridge.settle>0) then
			camera.CFrame=CFrame.new(camera.CFrame.Position)*cameraBridge.applied.Rotation
			syncNativeCamera(camera)
			if not cameraBridge.active then cameraBridge.settle=cameraBridge.settle-1 end
		end
	end)
	local function update(dt)
		if unloaded then return end
		local camera = workspace.CurrentCamera
		if not camera then circle.Visible = false;releaseCamera();if silentState then silentState.active=false end;return end
		local center = camera.ViewportSize / 2
		circle.Position = UDim2.fromOffset(center.X, center.Y)
		circle.Size = UDim2.fromOffset(cfg.radius * 2, cfg.radius * 2)
		circle.Visible = windowFocused and cfg.enabled and cfg.showFov and not freecamActive
		local ownCharacter = resolveCharacter(player)
		local hum = ownCharacter and ownCharacter:FindFirstChildWhichIsA("Humanoid", true)
		local active = windowFocused and cfg.enabled and not capturing and not listeningTarget and not freecamActive
			and ownCharacter and (not hum or hum.Health > 0) and not UserInputService:GetFocusedTextBox()
			and (cfg.mode == "Toujours" or (cfg.mode == "Maintenir" and held) or (cfg.mode == "Basculer" and toggled))
		if not active then
			releaseCamera();if silentState then silentState.active=false end
			if cfg.silent and aimStatus then aimStatus.Text=cfg.enabled and "Silent pret : vise une cible et utilise la touche d'activation." or "Silent pret : active le ciblage commun pour utiliser le verrouillage." end
			locked, aimRotation, lastLock, lostAt, aimModel = nil, nil, nil, nil, nil
			return
		end
		local ignored = { camera }
		if ownCharacter then table.insert(ignored, ownCharacter) end
		rayParams.FilterDescendantsInstances = ignored
		local best = cfg.sticky and locked and candidate(locked, camera, center, true) or nil
		if cfg.sticky and locked and not best then
			lostAt = lostAt or os.clock()
			if os.clock() - lostAt < 0.12 then
				-- Preserve the corrected rotation during a brief missed sample.
				if aimRotation and not cfg.silent then camera.CFrame = CFrame.new(camera.CFrame.Position) * aimRotation;appliedCamera(camera) end
				if silentState then silentState.active=false end
				return
			end
		else lostAt = nil end
		if not best then
			releaseCamera();if silentState then silentState.active=false end
			for _, other in ipairs(Players:GetPlayers()) do
				local value = candidate(other, camera, center)
				if value and (not best or value.score < best.score) then best = value end
			end
		end
		locked = best and best.player or nil
		if not best then
			releaseCamera();if silentState then silentState.active=false end
			aimRotation, lastLock, lostAt, aimModel = nil, nil, nil, nil
			return
		end
		if cfg.silent then
			releaseCamera()
			if silentState then
				silentState.part,silentState.camera,silentState.root=best.part,camera,ownCharacter:FindFirstChild("HumanoidRootPart")
				silentState.method=cfg.silentMethod
				silentState.active=true
			end
			if aimStatus then aimStatus.Text=string.format("%s / Derniere API : %s / Rayons rediriges : %d",cfg.silentMethod,silentState and silentState.lastMethod or "aucune",silentState and silentState.redirects or 0) end
			return
		end
		if silentState then silentState.active=false end
		if best and (best.position - camera.CFrame.Position).Magnitude > 0.01 then
			local step = math.clamp(dt, 0, 0.1)
			if lastLock ~= locked or aimModel ~= best.model or not aimRotation then
				aimRotation = camera.CFrame.Rotation
			end
			local goal = CFrame.lookAt(camera.CFrame.Position, best.position)
			-- Smooth is a response duration, not a multiplier approaching zero.
			-- 0% snaps immediately; increasing it softens the motion.
			local duration = 0.02 + (cfg.smooth / 100) * 0.28
			local alpha = cfg.smooth == 0 and 1 or 1 - math.exp(-step / duration)
			aimRotation = aimRotation:Lerp(goal.Rotation, alpha)
			camera.CFrame = CFrame.new(camera.CFrame.Position) * aimRotation
			appliedCamera(camera)
			lastLock, aimModel = locked, best.model
		end
	end
	RunService:BindToRenderStep(stepName, Enum.RenderPriority.Last.Value + 1, update)
	aimCleanup = function()
		releaseCamera();local camera=workspace.CurrentCamera;if camera then syncNativeCamera(camera) end
		if silentState then silentState.active=false;silentState.part,silentState.camera,silentState.root=nil,nil,nil end
		cfg.enabled = false
		held, toggled, locked = false, false, nil
		RunService:UnbindFromRenderStep(stepName)
		RunService:UnbindFromRenderStep(stepName.."Seed")
		circle:Destroy()
	end
	connect(gui.Destroying, aimCleanup)
end

local customNick = ""
Config.originalChatName=player.Name
Config.originalChatDisplayName=player.DisplayName
local customColor = Color3.new(1, 1, 1)

local function clearNick(char)
	if not char then return end
	local head = char:FindFirstChild("Head")
	local bb = head and head:FindFirstChild("TiagoNick")
	if bb then bb:Destroy() end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	end
end

local syncLocalNickname
do
local originalDisplayName=player.DisplayName
local originalUserName=player.Name
local nicknameLabels=setmetatable({},{__mode="k"})
local nicknameWatchers=setmetatable({},{__mode="k"})
local nicknameRoots={}
local nicknamePainting=false
local nicknameApplied=""
local nicknameElapsed=0
pcall(function() nicknameRoots[#nicknameRoots+1]=game:GetService("CoreGui") end)
local nicknamePlayerGui=player:FindFirstChildOfClass("PlayerGui")
if nicknamePlayerGui then nicknameRoots[#nicknameRoots+1]=nicknamePlayerGui end
local function nicknameScope(item)
	local node=item.Parent
	for _=1,40 do
		if not node or node:IsA("PlayerGui") or node:IsA("CoreGui") then break end
		local name=node.Name:lower()
		if name:find("playerlist",1,true) or name:find("leaderboard",1,true) or name:find("scoreboard",1,true) then return "tab" end
		if name:find("settingsshield",1,true) or name=="peoplepage" or name=="people" then return "escape" end
		node=node.Parent
	end
end
local function nicknameOwnHandle(item)
	if not (item:IsA("TextLabel") or item:IsA("TextButton")) then return false end
	local value=item.Text:lower()
	local field=item.Name:lower()
	local handle=field=="handle" or field=="username" or field=="user_name" or field=="usernamelabel" or value:sub(1,1)=="@"
	if handle and (value==originalUserName:lower() or value=="@"..originalUserName:lower()) then return true end
	local state=nicknameLabels[item]
	return state and state.kind=="username" and item.Text==state.replacement or false
end
local function nicknameOwnRow(item)
	local node=item.Parent
	for _=1,9 do
		if not node or node:IsA("PlayerGui") or node:IsA("CoreGui") then break end
		local name=node.Name:lower()
		local id=node:GetAttribute("UserId") or node:GetAttribute("PlayerUserId")
		if tonumber(id)==player.UserId or node.Name==originalUserName or node.Name==tostring(player.UserId) or node.Name=="p_"..player.UserId or node.Name=="Player_"..player.UserId or node.Name=="PlayerEntry_"..player.UserId then return true end
		if name=="namecontainer" or name:find("playerrow",1,true) or name:find("playerentry",1,true) or name:find("virtualizeditem_",1,true) then
			local children=node:GetDescendants()
			if #children<=100 then for _,child in ipairs(children) do if nicknameOwnHandle(child) then return true end end end
		end
		node=node.Parent
	end
	return false
end
local function nicknameKind(item)
	local name=item.Name:lower()
	if name=="handle" or name=="username" or name=="user_name" or name=="usernamelabel" then return "username" end
	if name=="name" or name=="displayname" or name=="displaynamelabel" or name=="playername" or name=="playernamelabel" or name=="playerlabel" then return "display" end
	if nicknameOwnHandle(item) then return "username" end
	if originalDisplayName~="" and item.Text==originalDisplayName then return "display" end
end
local function paintNicknameLabel(item)
	if nicknamePainting or unloaded or customNick=="" or not item.Parent then return end
	local scope=nicknameScope(item)
	if not scope or not nicknameOwnRow(item) then return end
	local kind=nicknameKind(item)
	if not kind then return end
	local previous=nicknameLabels[item]
	local base=previous and item.Text==previous.replacement and previous.original or item.Text
	if kind=="display" and base~="" and base~=customNick then originalDisplayName=base end
	local replacement=kind=="username" and (base:sub(1,1)=="@" and "@"..customNick or customNick) or customNick
	nicknameLabels[item]={original=base,replacement=replacement,kind=kind,scope=scope}
	if item.Text~=replacement then nicknamePainting=true;item.Text=replacement;nicknamePainting=false end
end
local function watchNicknameLabel(item)
	if not (item:IsA("TextLabel") or item:IsA("TextButton")) or not nicknameScope(item) then return end
	if not nicknameWatchers[item] then
		nicknameWatchers[item]=connect(item:GetPropertyChangedSignal("Text"),function()
			if nicknamePainting then return end
			pcall(paintNicknameLabel,item)
			if item.Parent and item.Parent.Name=="NameContainer" then
				for _,sibling in ipairs(item.Parent:GetChildren()) do if sibling:IsA("TextLabel") or sibling:IsA("TextButton") then pcall(paintNicknameLabel,sibling) end end
			end
		end)
	end
	paintNicknameLabel(item)
end
local function restoreNicknameLabels()
	nicknamePainting=true
	for item,state in pairs(nicknameLabels) do
		if item.Parent and item.Text==state.replacement then pcall(function() item.Text=state.original end) end
	end
	nicknamePainting=false;table.clear(nicknameLabels)
end
local function scanNicknameMenus()
	for _,root in ipairs(nicknameRoots) do pcall(function()
		for _,item in ipairs(root:GetDescendants()) do watchNicknameLabel(item) end
	end) end
	local state={escape=0,tab=0}
	for item,data in pairs(nicknameLabels) do if item.Parent and item.Text==data.replacement then state[data.scope]=state[data.scope]+1 end end
	Config.nicknameStatus=state
end
syncLocalNickname=function()
	if customNick~=nicknameApplied or customNick=="" then restoreNicknameLabels() end
	nicknameApplied=customNick
	if customNick~="" then scanNicknameMenus() end
	pcall(function() player.DisplayName=customNick~="" and customNick or originalDisplayName end)
	if Config.refreshIdentity then Config.refreshIdentity() end
	if Config.refreshChatNickname then Config.refreshChatNickname() end
end
for _,root in ipairs(nicknameRoots) do pcall(function()
	connect(root.DescendantAdded,function(item)
		if customNick~="" and (item:IsA("TextLabel") or item:IsA("TextButton")) then
			task.defer(function() if not unloaded and item.Parent then pcall(watchNicknameLabel,item) end end)
		end
	end)
end) end
connect(UserInputService.InputBegan,function(input)
    if Config.shortcutCapturing or os.clock()<(Config.shortcutCaptureUntil or 0) then return end
	if customNick~="" and (input.KeyCode==Enum.KeyCode.Escape or input.KeyCode==Enum.KeyCode.Tab) then
		for _,delay in ipairs({.05,.3,.9}) do task.delay(delay,function() if not unloaded then scanNicknameMenus() end end) end
	end
end)
connect(RunService.Heartbeat,function(dt)
	if customNick=="" or unloaded or gui:GetAttribute("InterfaceDragging") then return end
	nicknameElapsed+=dt
	if nicknameElapsed>=1 then nicknameElapsed=0;scanNicknameMenus() end
end)
connect(gui.Destroying,function()
	restoreNicknameLabels()
	pcall(function() player.DisplayName=originalDisplayName end)
end)
end

local function applyNick(char)
	syncLocalNickname()
	if not char then return end
	clearNick(char)
	if customNick == "" then return end

	local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 5)
	local head = char:FindFirstChild("Head") or char:WaitForChild("Head", 5)
	if not hum or not head or unloaded or customNick == "" then return end

	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

	local bb = Instance.new("BillboardGui")
	bb.Name = "TiagoNick"
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(220, 30)
	bb.StudsOffset = Vector3.new(0, 2.3, 0)
	bb.AlwaysOnTop = false
	bb.ResetOnSpawn = false
	bb.Parent = head

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = customNick
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextColor3 = customColor
	label.TextStrokeTransparency = 0.5
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.Parent = bb
end

connect(player.CharacterAdded, function(char)
	task.spawn(applyNick, char)
end)

----------------------------------------------------------------
-- Page Profil
----------------------------------------------------------------
do
	local card = Instance.new("Frame")
	card.Name = "ProfileCard"
	card.Size = UDim2.new(1, 0, 0, 44)
	card.BackgroundColor3 = Theme.Button
	card.BorderSizePixel = 0
	corner(card, R_CARD)
	local cardStroke = stroke(card, Theme.Border, 1)
	addRow("Profil", card, UDim2.fromOffset(0, 0))

	local avatarBox = Instance.new("Frame")
	avatarBox.Name = "AvatarBox"
	avatarBox.Size = UDim2.fromOffset(30, 30)
	avatarBox.Position = UDim2.fromOffset(7, 7)
	avatarBox.BackgroundColor3 = Color3.new(1, 1, 1)
	avatarBox.BorderSizePixel = 0
	avatarBox.ClipsDescendants = true
	avatarBox.Parent = card
	corner(avatarBox, 12)
	local avatarStroke = stroke(avatarBox, Theme.BorderHi, 1)
	avatarStroke.Transparency = 0.45

	local avatarBg = Instance.new("UIGradient")
	avatarBg.Color = ColorSequence.new(Color3.fromRGB(20, 20, 27), Color3.fromRGB(5, 5, 7))
	avatarBg.Rotation = 90
	avatarBg.Parent = avatarBox

	local avatar = Instance.new("ImageLabel")
	avatar.Name = "Avatar"
	avatar.Size = UDim2.fromScale(1, 1)
	avatar.BackgroundTransparency = 1
	avatar.ImageTransparency = 1
	avatar.ScaleType = Enum.ScaleType.Crop
	avatar.Parent = avatarBox

	task.spawn(function()
		local ok, content = pcall(function()
			return Players:GetUserThumbnailAsync(
				player.UserId,
				Enum.ThumbnailType.AvatarBust,
				Enum.ThumbnailSize.Size150x150
			)
		end)
		if ok and content and avatar.Parent then
			avatar.Image = content
			tween(avatar, 0.6, { ImageTransparency = 0 })
		end
	end)

	local displayName = Instance.new("TextLabel")
	displayName.Name = "DisplayName"
	displayName.Size = UDim2.new(1, -150, 0, 16)
	displayName.Position = UDim2.fromOffset(46, 6)
	displayName.BackgroundTransparency = 1
	displayName.Text = player.DisplayName
	displayName.Font = Enum.Font.GothamBold
	displayName.TextSize = 12
	displayName.TextColor3 = Theme.Text
	displayName.TextXAlignment = Enum.TextXAlignment.Left
	displayName.TextTruncate = Enum.TextTruncate.AtEnd
	displayName.Parent = card

	local userName = Instance.new("TextLabel")
	userName.Name = "UserName"
	userName.Size = UDim2.new(1, -150, 0, 12)
	userName.Position = UDim2.fromOffset(46, 23)
	userName.BackgroundTransparency = 1
	userName.Text = "@" .. player.Name
	userName.Font = Enum.Font.Gotham
	userName.TextSize = 10
	userName.TextColor3 = Theme.SubText
	userName.TextXAlignment = Enum.TextXAlignment.Left
	userName.TextTruncate = Enum.TextTruncate.AtEnd
	userName.Parent = card

	local chip = Instance.new("Frame")
	chip.Name = "IdChip"
	chip.AnchorPoint = Vector2.new(1, 0.5)
	chip.Size = UDim2.fromOffset(88, 18)
	chip.Position = UDim2.new(1, -8, 0.5, 0)
	chip.BackgroundColor3 = Theme.Pill
	chip.BorderSizePixel = 0
	chip.Parent = card
	corner(chip, 9)
	stroke(chip, Theme.Border, 1)

	local chipLabel = Instance.new("TextLabel")
	chipLabel.Size = UDim2.fromScale(1, 1)
	chipLabel.BackgroundTransparency = 1
	chipLabel.Text = tostring(player.UserId)
	chipLabel.Font = Enum.Font.GothamMedium
	chipLabel.TextSize = 10
	chipLabel.TextColor3 = Theme.Text
	chipLabel.TextTruncate = Enum.TextTruncate.AtEnd
	chipLabel.Parent = chip

	connect(card.MouseEnter, function()
		tween(card, 0.25, { BackgroundColor3 = Theme.ButtonHi })
		tween(cardStroke, 0.25, { Color = Theme.BorderHi })
		tween(avatarStroke, 0.25, { Transparency = 0 })
	end)
	connect(card.MouseLeave, function()
		tween(card, 0.25, { BackgroundColor3 = Theme.Button })
		tween(cardStroke, 0.25, { Color = Theme.Border })
		tween(avatarStroke, 0.25, { Transparency = 0.45 })
	end)

	local nickRow = Instance.new("Frame")
	nickRow.Name = "NickRow"
	nickRow.Size = UDim2.new(1, 0, 0, 28)
	nickRow.BackgroundColor3 = Theme.Button
	nickRow.BorderSizePixel = 0
	corner(nickRow, R_ROW)
	local nickStroke = stroke(nickRow, Theme.Border, 1)
	addRow("Profil", nickRow, UDim2.fromOffset(0, 52))

	local box = Instance.new("TextBox")
	box.Name = "NickBox"
	box.Size = UDim2.new(1, -100, 1, 0)
	box.Position = UDim2.fromOffset(12, 0)
	box.BackgroundTransparency = 1
	box.Text = ""
	box.PlaceholderText = "Pseudo personnalisé (vide = normal)"
	box.PlaceholderColor3 = Theme.SubText
	box.TextColor3 = Theme.Text
	box.Font = Enum.Font.GothamMedium
	box.TextSize = 11
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.ClearTextOnFocus = false
	box.TextTruncate = Enum.TextTruncate.AtEnd
	box.Parent = nickRow

	local applyBtn = Instance.new("TextButton")
	applyBtn.Name = "Apply"
	applyBtn.AnchorPoint = Vector2.new(1, 0.5)
	applyBtn.Size = UDim2.fromOffset(78, 20)
	applyBtn.Position = UDim2.new(1, -5, 0.5, 0)
	applyBtn.BackgroundColor3 = Theme.Pill
	applyBtn.Text = "Appliquer"
	applyBtn.Font = Enum.Font.GothamBold
	applyBtn.TextSize = 10
	applyBtn.TextColor3 = Theme.Text
	applyBtn.AutoButtonColor = false
	applyBtn.Parent = nickRow
	corner(applyBtn, R_BTN)
	local applyStroke = stroke(applyBtn, Theme.BorderHi, 1)
	applyStroke.Transparency = 0.55

	local applyScale = Instance.new("UIScale")
	applyScale.Parent = applyBtn

	connect(box:GetPropertyChangedSignal("Text"), function()
		local length = utf8.len(box.Text)
		if length and length > 24 then
			local boundary = utf8.offset(box.Text, 25)
			box.Text = box.Text:sub(1, boundary - 1)
		end
	end)

	connect(box.Focused, function()
		tween(nickStroke, 0.2, { Color = Color3.fromRGB(200, 200, 215) })
	end)

	local token = 0
	local function applyFromBox()
		local t = box.Text:match("^%s*(.-)%s*$") or ""
		customNick = t
		box.Text = t
		applyNick(player.Character)

		token += 1
		local my = token
		applyBtn.Text = (t == "") and "Réinitialisé" or "Appliqué"
		task.delay(1.2, function()
			if my == token and applyBtn.Parent then
				applyBtn.Text = "Appliquer"
			end
		end)
	end

	connect(box.FocusLost, function(enterPressed)
		tween(nickStroke, 0.2, { Color = Theme.Border })
		if enterPressed then
			applyFromBox()
		end
	end)

	connect(nickRow.MouseEnter, function()
		tween(nickRow, 0.25, { BackgroundColor3 = Theme.ButtonHi })
	end)
	connect(nickRow.MouseLeave, function()
		tween(nickRow, 0.25, { BackgroundColor3 = Theme.Button })
	end)

	connect(applyBtn.MouseEnter, function()
		playHover()
		tween(applyBtn, 0.2, { BackgroundColor3 = Color3.fromRGB(28, 28, 38) })
		tween(applyStroke, 0.2, { Transparency = 0.2 })
		tween(applyScale, 0.25, { Scale = 1.04 }, Enum.EasingStyle.Back)
	end)
	connect(applyBtn.MouseLeave, function()
		tween(applyBtn, 0.2, { BackgroundColor3 = Theme.Pill })
		tween(applyStroke, 0.2, { Transparency = 0.55 })
		tween(applyScale, 0.25, { Scale = 1 })
	end)
	connect(applyBtn.MouseButton1Down, function()
		tween(applyScale, 0.1, { Scale = 0.95 })
	end)
	connect(applyBtn.MouseButton1Click, function()
		tween(applyScale, 0.15, { Scale = 1.04 }, Enum.EasingStyle.Back)
		applyFromBox()
	end)

	-- Ligne "Changer la couleur" dépliable (même palette que dans 3$p)
	local colorHolder = Instance.new("Frame")
	colorHolder.Name = "ColorRow"
	colorHolder.Size = UDim2.new(1, 0, 0, 32)
	colorHolder.BackgroundTransparency = 1
	colorHolder.ClipsDescendants = true
	addRow("Profil", colorHolder, UDim2.fromOffset(0, 88))

	local colorHeader = Instance.new("TextButton")
	colorHeader.Name = "Header"
	colorHeader.Size = UDim2.new(1, -2, 0, 30)
	colorHeader.Position = UDim2.fromOffset(1, 1)
	colorHeader.BackgroundColor3 = Theme.Button
	colorHeader.BorderSizePixel = 0
	colorHeader.Text = ""
	colorHeader.AutoButtonColor = false
	colorHeader.Parent = colorHolder
	corner(colorHeader, R_ROW)
	local colorStroke = stroke(colorHeader, Theme.Border, 1)

	local colorLabel = Instance.new("TextLabel")
	colorLabel.Size = UDim2.new(1, -70, 1, 0)
	colorLabel.Position = UDim2.fromOffset(14, 0)
	colorLabel.BackgroundTransparency = 1
	colorLabel.Text = "Changer la couleur"
	colorLabel.Font = Enum.Font.GothamMedium
	colorLabel.TextSize = 12
	colorLabel.TextColor3 = Theme.Text
	colorLabel.TextXAlignment = Enum.TextXAlignment.Left
	colorLabel.Parent = colorHeader

	local colorDot = Instance.new("Frame")
	colorDot:SetAttribute("UserColor",true)
	colorDot.AnchorPoint = Vector2.new(1, 0.5)
	colorDot.Size = UDim2.fromOffset(14, 14)
	colorDot.Position = UDim2.new(1, -32, 0.5, 0)
	colorDot.BackgroundColor3 = customColor
	colorDot.BorderSizePixel = 0
	colorDot.Parent = colorHeader
	corner(colorDot, 7)
	local colorDotStroke = stroke(colorDot, Theme.BorderHi, 1)
	colorDotStroke.Transparency = 0.3

	local colorArrow = Instance.new("TextLabel")
	colorArrow.AnchorPoint = Vector2.new(0.5, 0.5)
	colorArrow.Size = UDim2.fromOffset(14, 14)
	colorArrow.Position = UDim2.new(1, -16, 0.5, 0)
	colorArrow.BackgroundTransparency = 1
	colorArrow.Text = ">"
	colorArrow.Font = Enum.Font.SourceSansBold
	colorArrow.TextSize = 10
	colorArrow.TextColor3 = Theme.SubText
	colorArrow.Parent = colorHeader

	local colorPanel = Instance.new("Frame")
	colorPanel.Name = "Panel"
	colorPanel.Position = UDim2.fromOffset(1, 36)
	colorPanel.Size = UDim2.new(1, -2, 0, 72)
	colorPanel.BackgroundColor3 = Theme.Element
	colorPanel.BorderSizePixel = 0
	colorPanel.Parent = colorHolder
	corner(colorPanel, R_ROW)
	stroke(colorPanel, Theme.Border, 1)

	local updateNicknameColor=makeColorPicker(colorPanel, 8, customColor, function(c)
		customColor = c
		colorDot.BackgroundColor3 = c
		local char = player.Character
		local head = char and char:FindFirstChild("Head")
		local bb = head and head:FindFirstChild("TiagoNick")
		local l = bb and bb:FindFirstChildOfClass("TextLabel")
		if l then l.TextColor3 = c end
	end, 56)

	Config.bind("profile.nickname",function() return customNick end,function(value)
		assert(type(value)=="string" and utf8.len(value) and utf8.len(value)<=24,"Invalid nickname")
		box.Text=value;applyFromBox()
	end)
	Config.bind("profile.color",function() return Config.rgb(customColor) end,function(value) updateNicknameColor(Config.color(value)) end)
	local colorOpen = false
	connect(colorHeader.MouseButton1Click, function()
		colorOpen = not colorOpen
		tween(colorHolder, 0.35, {
			Size = UDim2.new(1, 0, 0, colorOpen and 110 or 32),
		})
		tween(colorArrow, 0.3, {
			Rotation = colorOpen and 90 or 0,
			TextColor3 = colorOpen and Theme.Text or Theme.SubText,
		}, Enum.EasingStyle.Back)
	end)
	connect(colorHeader.MouseEnter, function()
		playHover()
		tween(colorHeader, 0.25, { BackgroundColor3 = Theme.ButtonHi })
		tween(colorStroke, 0.25, { Color = Theme.BorderHi })
	end)
	connect(colorHeader.MouseLeave, function()
		tween(colorHeader, 0.25, { BackgroundColor3 = Theme.Button })
		tween(colorStroke, 0.25, { Color = Theme.Border })
	end)
end

----------------------------------------------------------------
-- Page Player : liste de tous les joueurs du serveur
----------------------------------------------------------------
do
	local countLabel = Instance.new("TextLabel")
	countLabel.Name = "Count"
	countLabel.Size = UDim2.new(1, 0, 0, 14)
	countLabel.BackgroundTransparency = 1
	countLabel.Font = Enum.Font.GothamMedium
	countLabel.TextSize = 11
	countLabel.TextColor3 = Theme.SubText
	countLabel.TextXAlignment = Enum.TextXAlignment.Left
	addRow("Player", countLabel, UDim2.fromOffset(2, 0))

	local list = Instance.new("ScrollingFrame")
	list.Name = "PlayerList"
	list.Size = UDim2.new(1, 0, 1, -20)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 3
	list.ScrollBarImageColor3 = Theme.BorderHi
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	addRow("Player", list, UDim2.fromOffset(0, 20))

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local playerRows = {}
	local distLabels = {}
	local statusLabels = {}
	local lastPos, lastMove = {}, {}
	local order = 0

	local GREEN = Color3.fromRGB(80, 220, 120)
	local ORANGE = Color3.fromRGB(255, 150, 50)
	local RED = Color3.fromRGB(235, 70, 80)

	-- Statut : En_jeu / AFK (immobile depuis 30 s) / Mort
	local function statusOf(plr)
		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not (hum and root) or hum.Health <= 0 then
			return "Mort", RED
		end
		local now = os.clock()
		if not lastPos[plr] or (root.Position - lastPos[plr]).Magnitude > 0.5 then
			lastPos[plr] = root.Position
			lastMove[plr] = now
		end
		if now - (lastMove[plr] or now) > 30 then
			return "AFK", ORANGE
		end
		return "En_jeu", GREEN
	end

	-- Mise à jour de la distance et du statut toutes les 0.2s
	task.spawn(function()
		while not unloaded and gui.Parent do
			local myChar = player.Character
			local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
			for plr, lbl in pairs(distLabels) do
				if lbl.Parent then
					local tChar = plr.Character
					local tRoot = tChar and tChar:FindFirstChild("HumanoidRootPart")
					if myRoot and tRoot then
						lbl.Text = math.floor((myRoot.Position - tRoot.Position).Magnitude + 0.5) .. "m"
					else
						lbl.Text = "--"
					end
				end
			end
			for plr, lbl in pairs(statusLabels) do
				if lbl.Parent then
					local txt, col = statusOf(plr)
					lbl.Text = txt
					lbl.TextColor3 = col
				end
			end
			task.wait(0.2)
		end
	end)

	local function refreshCount()
		local n = #Players:GetPlayers()
		countLabel.Text = n .. (n > 1 and " joueurs" or " joueur") .. " sur le serveur"
	end

	local ROW_H, GAP, PANEL_H = 40, 4, 30
	local spectating
	local following
	local followConn
	local spectateButtons = {}

	local function refreshSpectateButtons()
		for _, info in pairs(spectateButtons) do
			info.update()
		end
	end

	stopSpectate = function()
		spectating = nil
		local cam = workspace.CurrentCamera
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if cam and hum then
			cam.CameraSubject = hum
		end
		refreshSpectateButtons()
	end

	stopFollow = function()
		following = nil
		if followConn then
			followConn:Disconnect()
			followConn = nil
		end
		refreshSpectateButtons()
	end

	local function startFollow(plr)
		stopFollow()
		following = plr
		followConn = RunService.Heartbeat:Connect(function()
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local tRoot = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
			if not (hum and root and tRoot) or hum.Health <= 0 then return end

			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = tRoot.CFrame * CFrame.new(0, 0, 3)
		end)
		refreshSpectateButtons()
	end

	local function startSpectate(plr)
		local cam = workspace.CurrentCamera
		local char = plr.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if cam and hum then
			cam.CameraSubject = hum
			spectating = plr
			refreshSpectateButtons()
		end
	end

	local function teleportTo(plr)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local tRoot = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if root and tRoot then
			root.CFrame = tRoot.CFrame * CFrame.new(0, 0, 3)
			return true
		end
		return false
	end

	Config.playerActions={spectate=startSpectate,teleport=teleportTo,follow=startFollow}
	local function makeActionButton(parent, index, total, text)
		local w = -((8 + 4 * (total - 1)) / total)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1 / total, w, 1, -8)
		b.Position = UDim2.new((index - 1) / total, 4 + (index - 1) * (4 + w), 0, 4)
		b.BackgroundColor3 = Theme.Pill
		b.Text = text
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 11
		b.TextColor3 = Theme.Text
		b.AutoButtonColor = false
		b.Parent = parent
		corner(b, R_BTN)
		local st = stroke(b, Theme.BorderHi, 1)
		st.Transparency = 0.55
		local sc = Instance.new("UIScale")
		sc.Parent = b

		local active = false
		local function setActive(v)
			active = v
			tween(b, 0.2, { BackgroundColor3 = v and Color3.fromRGB(34, 34, 46) or Theme.Pill })
			tween(st, 0.2, { Transparency = v and 0 or 0.55 })
		end

		connect(b.MouseEnter, function()
			playHover()
			tween(b, 0.2, { BackgroundColor3 = Color3.fromRGB(28, 28, 38) })
			tween(sc, 0.25, { Scale = 1.02 }, Enum.EasingStyle.Back)
		end)
		connect(b.MouseLeave, function()
			tween(sc, 0.25, { Scale = 1 })
			setActive(active)
		end)
		connect(b.MouseButton1Down, function()
			tween(sc, 0.1, { Scale = 0.96 })
		end)
		connect(b.MouseButton1Click, function()
			tween(sc, 0.15, { Scale = 1.02 }, Enum.EasingStyle.Back)
		end)
		return b, setActive
	end

	connect(player.CharacterAdded, function()
		spectating = nil
		refreshSpectateButtons()
	end)

	local function addPlayerRow(plr)
		if playerRows[plr] then return end
		order += 1
		local isMe = (plr == player)

		local holder = Instance.new("Frame")
		holder.Name = plr.Name
		holder.Size = UDim2.new(1, -8, 0, ROW_H)
		holder.BackgroundTransparency = 1
		holder.ClipsDescendants = true
		holder.LayoutOrder = isMe and 0 or order
		holder.Parent = list
		playerRows[plr] = holder

		local row = Instance.new("TextButton")
		row.Name = "Header"
		row.Size = UDim2.new(1, -2, 0, ROW_H - 2)
		row.Position = UDim2.fromOffset(1, 1)
		row.BackgroundColor3 = Theme.Button
		row.BorderSizePixel = 0
		row.Text = ""
		row.AutoButtonColor = false
		row.Parent = holder
		corner(row, R_ROW)
		local rowStroke = stroke(row, isMe and Theme.BorderHi or Theme.Border, 1)

		local avatarBox = Instance.new("Frame")
		avatarBox.Size = UDim2.fromOffset(28, 28)
		avatarBox.Position = UDim2.fromOffset(6, 4)
		avatarBox.BackgroundColor3 = Color3.fromRGB(14, 14, 19)
		avatarBox.BorderSizePixel = 0
		avatarBox.ClipsDescendants = true
		avatarBox.Parent = row
		corner(avatarBox, 14)

		local face = Instance.new("ImageLabel")
		face.Size = UDim2.fromScale(1, 1)
		face.BackgroundTransparency = 1
		face.ImageTransparency = 1
		face.ScaleType = Enum.ScaleType.Crop
		face.Parent = avatarBox

		task.spawn(function()
			local ok, content = pcall(function()
				return Players:GetUserThumbnailAsync(
					plr.UserId,
					Enum.ThumbnailType.HeadShot,
					Enum.ThumbnailSize.Size48x48
				)
			end)
			if ok and content and face.Parent then
				face.Image = content
				tween(face, 0.5, { ImageTransparency = 0 })
			end
		end)

		-- Nom (gras) puis statut en dessous (vert = En_jeu, orange = AFK)
		local nameLabel = Instance.new("TextLabel")
		nameLabel.Size = UDim2.new(1, -120, 0, 16)
		nameLabel.Position = UDim2.fromOffset(42, 5)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Text = plr.DisplayName
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextSize = 12
		nameLabel.TextColor3 = Color3.new(1, 1, 1)
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.Parent = row

		local statusLabel = Instance.new("TextLabel")
		statusLabel.Name = "Status"
		statusLabel.Size = UDim2.new(1, -120, 0, 12)
		statusLabel.Position = UDim2.fromOffset(42, 21)
		statusLabel.BackgroundTransparency = 1
		statusLabel.Text = "En_jeu"
		statusLabel.Font = Enum.Font.Gotham
		statusLabel.TextSize = 10
		statusLabel.TextColor3 = GREEN
		statusLabel.TextXAlignment = Enum.TextXAlignment.Left
		statusLabel.Parent = row
		statusLabels[plr] = statusLabel

		-- Distance à droite + petite flèche
		local distLabel = Instance.new("TextLabel")
		distLabel.Name = "Distance"
		distLabel.AnchorPoint = Vector2.new(1, 0.5)
		distLabel.Size = UDim2.fromOffset(54, 16)
		distLabel.Position = UDim2.new(1, -26, 0.5, 0)
		distLabel.BackgroundTransparency = 1
		distLabel.Text = ""
		distLabel.Font = Enum.Font.GothamMedium
		distLabel.TextSize = 11
		distLabel.TextColor3 = Theme.SubText
		distLabel.TextXAlignment = Enum.TextXAlignment.Right
		distLabel.Parent = row
		if not isMe then
			distLabels[plr] = distLabel
		end

		local arrow = Instance.new("TextLabel")
		arrow.Name = "Arrow"
		arrow.AnchorPoint = Vector2.new(0.5, 0.5)
		arrow.Size = UDim2.fromOffset(16, 16)
		arrow.Position = UDim2.new(1, -13, 0.5, 0)
		arrow.BackgroundTransparency = 1
		arrow.Text = "<"
		arrow.Font = Enum.Font.SourceSansBold
		arrow.TextSize = 10
		arrow.TextXAlignment = Enum.TextXAlignment.Center
		arrow.TextYAlignment = Enum.TextYAlignment.Center
		arrow.TextColor3 = Theme.SubText
		arrow.Parent = row

		local panel = Instance.new("Frame")
		panel.Name = "Panel"
		panel.Position = UDim2.fromOffset(1, ROW_H + GAP)
		panel.Size = UDim2.new(1, -2, 0, PANEL_H - 2)
		panel.BackgroundColor3 = Theme.Element
		panel.BorderSizePixel = 0
		panel.Parent = holder
		corner(panel, R_ROW)
		stroke(panel, Theme.Border, 1)

		local update = function() end

		if isMe then
			local camBtn = makeActionButton(panel, 1, 1, "Revenir sur ma caméra")
			connect(camBtn.MouseButton1Click, function()
				stopSpectate()
			end)
		else
			local specBtn, setSpec = makeActionButton(panel, 1, 3, "Spectate")
			local tpBtn = makeActionButton(panel, 2, 3, "Téléporter")
			local followBtn, setFollow = makeActionButton(panel, 3, 3, "Suivre (TP)")

			update = function()
				local spec = (spectating == plr)
				specBtn.Text = spec and "Arrêter" or "Spectate"
				setSpec(spec)
				local fol = (following == plr)
				followBtn.Text = fol and "Arrêter suivi" or "Suivre (TP)"
				setFollow(fol)
			end

			connect(specBtn.MouseButton1Click, function()
				if spectating == plr then
					stopSpectate()
				else
					startSpectate(plr)
				end
			end)

			local tpToken = 0
			connect(tpBtn.MouseButton1Click, function()
				local ok = teleportTo(plr)
				tpToken += 1
				local my = tpToken
				tpBtn.Text = ok and "Téléporté !" or "Impossible"
				task.delay(1.2, function()
					if my == tpToken and tpBtn.Parent then
						tpBtn.Text = "Téléporter"
					end
				end)
			end)

			connect(followBtn.MouseButton1Click, function()
				if following == plr then
					stopFollow()
				else
					startFollow(plr)
				end
			end)
		end

		spectateButtons[plr] = { update = update }
		update()

		connect(plr.CharacterAdded, function(char)
			if spectating == plr then
				local hum = char:WaitForChild("Humanoid", 5)
				if hum and spectating == plr and workspace.CurrentCamera then
					workspace.CurrentCamera.CameraSubject = hum
				end
			end
		end)

		local open = false
		connect(row.MouseButton1Click, function()
			open = not open
			tween(holder, 0.35, {
				Size = UDim2.new(1, -8, 0, open and (ROW_H + GAP + PANEL_H) or ROW_H),
			})
			tween(arrow, 0.3, {
				Rotation = open and -90 or 0,
				TextColor3 = open and Theme.Text or Theme.SubText,
			}, Enum.EasingStyle.Back)
		end)

		connect(row.MouseEnter, function()
			playHover()
			tween(row, 0.2, { BackgroundColor3 = Theme.ButtonHi })
			tween(rowStroke, 0.2, { Color = Theme.BorderHi })
		end)
		connect(row.MouseLeave, function()
			tween(row, 0.2, { BackgroundColor3 = Theme.Button })
			tween(rowStroke, 0.2, { Color = isMe and Theme.BorderHi or Theme.Border })
		end)

		refreshCount()
	end

	local function removePlayerRow(plr)
		local row = playerRows[plr]
		if spectating == plr then
			stopSpectate()
		end
		if following == plr then
			stopFollow()
		end
		spectateButtons[plr] = nil
		distLabels[plr] = nil
		statusLabels[plr] = nil
		lastPos[plr] = nil
		lastMove[plr] = nil
		if row then
			playerRows[plr] = nil
			row:Destroy()
		end
		task.defer(refreshCount)
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		addPlayerRow(plr)
	end
	refreshCount()

	connect(Players.PlayerAdded, addPlayerRow)
	connect(Players.PlayerRemoving, removePlayerRow)
end

----------------------------------------------------------------
-- Réduire / ouvrir + capsule de session
----------------------------------------------------------------
local toggleKey = Enum.KeyCode.RightShift
local lastMainPos = main.Position
local miniPos

local mini = Instance.new("TextButton")
mini.Name = "Mini"
mini.AnchorPoint = Vector2.new(0.5, 0.5)
mini.Size = UDim2.fromOffset(236, 44)
mini.BackgroundColor3 = Theme.Background
mini.Text = ""
mini.Font = Enum.Font.GothamBlack
mini.TextSize = 22
mini.TextColor3 = Color3.new(1, 1, 1)
mini.AutoButtonColor = false
mini.Visible = false
mini.ZIndex = 100
mini.Parent = gui
corner(mini, 22)

local miniScale = Instance.new("UIScale")
miniScale.Scale = 0
miniScale.Parent = mini

local miniImage = Instance.new("ImageLabel")
miniImage.Name = "MiniImage"
miniImage.Size = UDim2.fromOffset(30,30)
miniImage.Position = UDim2.fromOffset(7,7)
miniImage.BackgroundTransparency = 1
miniImage.ImageTransparency = 0
miniImage.Image = "rbxthumb://type=AvatarHeadShot&id="..player.UserId.."&w=150&h=150"
miniImage.ScaleType = Enum.ScaleType.Crop
miniImage.Interactable = false
miniImage.ZIndex = 101
miniImage.Parent = mini
corner(miniImage, 15)

do
	local name=Instance.new("TextLabel")
	name.Name,name.Text="MiniName",player.DisplayName
	name.Position,name.Size=UDim2.fromOffset(45,0),UDim2.new(1,-142,1,0)
	name.BackgroundTransparency,name.Font,name.TextSize=1,Enum.Font.GothamMedium,12
	name.TextColor3,name.TextXAlignment,name.TextTruncate=Theme.Text,Enum.TextXAlignment.Left,Enum.TextTruncate.AtEnd
	name.ZIndex,name.Parent=102,mini;name:SetAttribute("UserText",true)
	local stat=Instance.new("TextLabel")
	stat.Name,stat.Position,stat.Size="MiniMetric",UDim2.new(1,-79,0,0),UDim2.fromOffset(68,44)
	stat.BackgroundTransparency,stat.Font,stat.TextSize=1,Enum.Font.GothamBold,11
	stat.TextColor3,stat.TextXAlignment,stat.ZIndex,stat.Parent=Color3.fromRGB(178,223,73),Enum.TextXAlignment.Right,102,mini
	stat:SetAttribute("UserText",true)
	for index=1,3 do
		local bar=Instance.new("Frame")
		bar.Size,bar.Position=UDim2.fromOffset(2,4+index*3),UDim2.new(1,-96+index*4,.5,4-index*3)
		bar.BackgroundColor3,bar.BorderSizePixel,bar.ZIndex,bar.Parent=stat.TextColor3,0,102,mini
	end
	gui:SetAttribute("MiniMetric","Ping")
	local frames,elapsed=0,0
	connect(RunService.RenderStepped,function(dt)
		frames,elapsed=frames+1,elapsed+dt
		if elapsed<.75 then return end
		if gui:GetAttribute("MiniMetric")=="FPS" then stat.Text=tostring(math.round(frames/elapsed)).." FPS"
		else
			local ok,ping=pcall(function() return player:GetNetworkPing()*1000 end)
			stat.Text=ok and string.format("%d ms",math.round(ping)) or "-- ms"
		end
		frames,elapsed=0,0
	end)
end

local miniStroke = stroke(mini, Color3.new(1, 1, 1), 1.5)
local miniStrokeGradient = Instance.new("UIGradient")
miniStrokeGradient.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(45, 45, 55)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(190, 190, 205)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(45, 45, 55)),
})
miniStrokeGradient.Parent = miniStroke

local function minimize()
	if Config.shellToggle then Config.shellToggle(false);return end
	if minimized or unloaded then return end
	minimized = true
	lastMainPos = main.Position

	local center = main.AbsolutePosition + main.AbsoluteSize / 2
	if not miniPos then
		miniPos = UDim2.fromOffset(center.X, center.Y)
	end

	mini.Position = miniPos
	mini.Visible = true
	miniScale.Scale = 0

	tween(main, 0.5, { Position = miniPos, GroupTransparency = 1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
	tween(scale, 0.5, { Scale = 0.12 }, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
	task.delay(0.5/math.max(.5,Config.motionSpeed or 1), function()
		if minimized then main.Visible = false end
	end)
	task.delay(0.2/math.max(.5,Config.motionSpeed or 1), function()
		if minimized then tween(miniScale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back) end
	end)
end

local function restore()
	if Config.shellToggle then Config.shellToggle(true);return end
	if not minimized or unloaded then return end
	minimized = false

	main.Position = miniPos or lastMainPos
	scale.Scale = 0.12
	main.GroupTransparency = 1
	main.Visible = true

	tween(miniScale, 0.25, { Scale = 0 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
	task.delay(0.25/math.max(.5,Config.motionSpeed or 1), function()
		if not minimized then mini.Visible = false end
	end)

	tween(main, 0.55, { Position = lastMainPos, GroupTransparency = 0 })
	tween(scale, 0.6, { Scale = 1 }, Enum.EasingStyle.Back)
end

local function toggle()
	if minimized then restore() else minimize() end
end

connect(minBtn.MouseButton1Click, minimize)

do
	local down, moved, startInput, startPos
	connect(mini.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			down, moved = true, false
			startInput = input.Position
			startPos = Vector2.new(mini.Position.X.Offset, mini.Position.Y.Offset)
		end
	end)
	connect(UserInputService.InputChanged, function(input)
		if down and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - startInput
			if d.Magnitude > 5 then moved = true end
			if moved then
				local vs = gui.AbsoluteSize
				local halfX,halfY=mini.AbsoluteSize.X/2+6,mini.AbsoluteSize.Y/2+6
				local x = vs.X>halfX*2 and math.clamp(startPos.X + d.X,halfX,vs.X-halfX) or vs.X/2
				local y = vs.Y>halfY*2 and math.clamp(startPos.Y + d.Y,halfY,vs.Y-halfY) or vs.Y/2
				miniPos = UDim2.fromOffset(x, y)
				mini.Position = miniPos
			end
		end
	end)
	connect(UserInputService.InputEnded, function(input)
		if down and (input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch) then
			down = false
			if not moved then restore() end
		end
	end)
	connect(mini.MouseEnter, function()
		if minimized and not down then
			playHover()
			tween(miniScale, 0.25, { Scale = 1.1 }, Enum.EasingStyle.Back)
		end
	end)
	connect(mini.MouseLeave, function()
		if minimized then
			tween(miniScale, 0.25, { Scale = 1 })
		end
	end)
end

----------------------------------------------------------------
-- Page Menu : Touche du menu + Unload
----------------------------------------------------------------
local keyBtn
local menuKeyDone = function() end

do
	local row = Instance.new("Frame")
	row.Name = "KeybindRow"
	row.Size = UDim2.new(1, 0, 0, 32)
	row.BackgroundColor3 = Theme.Button
	row.BorderSizePixel = 0
	corner(row, R_ROW)
	local rowStroke = stroke(row, Theme.Border, 1)
	addRow("Menu", row, UDim2.fromOffset(0, 0)) -- (corrigé : UDim2 et pas UDim)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -120, 1, 0)
	label.Position = UDim2.fromOffset(14, 0)
	label.BackgroundTransparency = 1
	label.Text = "Touche du menu"
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 12
	label.TextColor3 = Theme.Text
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = row

	keyBtn = Instance.new("TextButton")
	keyBtn.Name = "KeyButton"
	keyBtn.AnchorPoint = Vector2.new(1, 0.5)
	keyBtn.Size = UDim2.fromOffset(88, 22)
	keyBtn.Position = UDim2.new(1, -5, 0.5, 0)
	keyBtn.BackgroundColor3 = Theme.Pill
	keyBtn.Text = toggleKey.Name
	keyBtn.Font = Enum.Font.GothamBold
	keyBtn.TextSize = 10
	keyBtn.TextColor3 = Theme.Text
	keyBtn.AutoButtonColor = false
	keyBtn.Parent = row
	corner(keyBtn, R_BTN)
	local keyStroke = stroke(keyBtn, Theme.BorderHi, 1)
	keyStroke.Transparency = 0.55

	local keyScale = Instance.new("UIScale")
	keyScale.Parent = keyBtn

	local function setIdle()
		tween(rowStroke, 0.25, { Color = Theme.Border })
		tween(row, 0.25, { BackgroundColor3 = Theme.Button })
		tween(keyBtn, 0.2, { BackgroundColor3 = Theme.Pill })
		tween(keyStroke, 0.25, { Transparency = 0.55, Color = Theme.BorderHi })
		tween(keyScale, 0.25, { Scale = 1 })
	end

	connect(row.MouseEnter, function()
		tween(row, 0.25, { BackgroundColor3 = Theme.ButtonHi })
		tween(rowStroke, 0.25, { Color = Theme.BorderHi })
	end)
	connect(row.MouseLeave, function()
		if listeningTarget ~= "menu" then
			tween(row, 0.25, { BackgroundColor3 = Theme.Button })
			tween(rowStroke, 0.25, { Color = Theme.Border })
		end
	end)
	connect(keyBtn.MouseEnter, function()
		playHover()
		tween(keyBtn, 0.2, { BackgroundColor3 = Color3.fromRGB(28, 28, 38) })
		tween(keyStroke, 0.2, { Transparency = 0.2 })
		tween(keyScale, 0.25, { Scale = 1.05 }, Enum.EasingStyle.Back)
	end)
	connect(keyBtn.MouseLeave, function()
		if listeningTarget ~= "menu" then
			tween(keyBtn, 0.2, { BackgroundColor3 = Theme.Pill })
			tween(keyStroke, 0.2, { Transparency = 0.55 })
			tween(keyScale, 0.25, { Scale = 1 })
		end
	end)
	connect(keyBtn.MouseButton1Down, function()
		tween(keyScale, 0.1, { Scale = 0.94 })
	end)
	connect(keyBtn.MouseButton1Click, function()
		if listeningTarget ~= nil then return end
		keyBtn.Text = "Appuie…"
		tween(rowStroke, 0.2, { Color = Color3.new(1, 1, 1) })
		tween(keyStroke, 0.2, { Transparency = 0, Color = Color3.new(1, 1, 1) })
		tween(keyScale, 0.25, { Scale = 1.05 }, Enum.EasingStyle.Back)
		task.defer(function()
			listeningTarget = "menu"
		end)
	end)

	menuKeyDone = function()
		keyBtn.Text = toggleKey.Name
		setIdle()
	end
end

local function unload(keepSource)
	local viewEnvironment=type(getgenv)=="function" and getgenv() or _G
	viewEnvironment.TiagoUI=nil
	if unloaded then return end
	pcall(Config.flushLocal,true)
	Config.localStore.closing=true
	unloaded = true
	pcall(stopSpectate)
	pcall(stopFollow)
	pcall(setInvisible, false)
	pcall(setFreecam, false)
	pcall(espCleanup)
	pcall(aimCleanup)
	pcall(personalCleanup)
	pcall(personalControls.cleanupUtilities)
	pcall(personalControls.resetAvatar)
	pcall(personalControls.stopEffects)
	pcall(personalControls.cleanupTools)
	pcall(worldCleanup)
	pcall(function() RunService:UnbindFromRenderStep(FREECAM_STEP_NAME) end)

	customNick = ""
	pcall(clearNick, player.Character)

	tween(main, 0.35, { GroupTransparency = 1 })
	tween(scale, 0.35, { Scale = 0.85 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	tween(mini, 0.2, { BackgroundTransparency = 1 })
	task.wait(0.4/math.max(.5,Config.motionSpeed or 1))

	for _, c in ipairs(connections) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(connections)

	gui:Destroy()
    if viewEnvironment.TiagoUIUnload==unload then viewEnvironment.TiagoUIUnload=nil end
    if keepSource~=true and viewEnvironment.TiagoUISource==Config.source then viewEnvironment.TiagoUISource=nil end
	if _G.TiagoUnload==unload then _G.TiagoUnload=nil end
end
_G.TiagoUnload = unload

do
	local btn = Instance.new("TextButton")
	btn.Name = "Unload"
	btn.Size = UDim2.new(1, 0, 0, 32)
	btn.BackgroundColor3 = Theme.Button
	btn.Text = "Unload"
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.TextColor3 = Theme.Text
	btn.AutoButtonColor = false
	corner(btn, R_ROW)
	local btnStroke = stroke(btn, Theme.Border, 1)
	addRow("Menu", btn, UDim2.fromOffset(0, 40)) -- (corrigé : UDim2 et pas UDim)

	local btnScale = Instance.new("UIScale")
	btnScale.Parent = btn

	connect(btn.MouseEnter, function()
		playHover()
		tween(btn, 0.25, { BackgroundColor3 = Color3.fromRGB(26, 26, 33) })
		tween(btnStroke, 0.25, { Color = Color3.fromRGB(110, 110, 130) })
		tween(btnScale, 0.25, { Scale = 1.02 }, Enum.EasingStyle.Back)
	end)
	connect(btn.MouseLeave, function()
		tween(btn, 0.25, { BackgroundColor3 = Theme.Button })
		tween(btnStroke, 0.25, { Color = Theme.Border })
		tween(btnScale, 0.25, { Scale = 1 })
	end)
	connect(btn.MouseButton1Down, function()
		tween(btnScale, 0.1, { Scale = 0.96 })
	end)
	connect(btn.MouseButton1Up, function()
		tween(btnScale, 0.15, { Scale = 1.02 }, Enum.EasingStyle.Back)
	end)
	connect(btn.MouseButton1Click, unload)
end

do
	local environment=type(getgenv)=="function" and getgenv() or _G
	environment.TiagoUIUnload=unload
end

----------------------------------------------------------------
-- Clavier : capture des touches (Menu & Freecam) + raccourcis
----------------------------------------------------------------
connect(UserInputService.InputBegan, function(input, processed)
	if unloaded then return end

	if listeningTarget ~= nil then
		if input.UserInputType == Enum.UserInputType.Keyboard then
			local target = listeningTarget
			listeningTarget = nil
			if input.KeyCode ~= Enum.KeyCode.Escape and input.KeyCode ~= Enum.KeyCode.Unknown then
				if target == "menu" then
					if Config.tryKey then Config.tryKey("keys.menu",input.KeyCode.Name) else toggleKey = input.KeyCode end
				elseif target == "freecam" then
					if Config.tryKey then Config.tryKey("keys.freecam",input.KeyCode.Name) else freecamKey = input.KeyCode end
				elseif target == "fly" then
					if Config.tryKey then Config.tryKey("personal.movement.bind",input.KeyCode.Name) elseif input.KeyCode~=toggleKey and input.KeyCode~=freecamKey then personalControls.flyKey=input.KeyCode end
				end
			end
			if target == "menu" then
				menuKeyDone()
			elseif target == "freecam" then
				refreshFreecamKeyBtn()
			elseif target == "fly" then
				personalControls.finishFlyBind()
			end
		end
		return
	end

	if Config.shortcutInput then Config.shortcutInput(input,processed);return end
	if processed then return end
	if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	if input.KeyCode == toggleKey then
		toggle()
	elseif input.KeyCode == freecamKey then
		setFreecam(not freecamActive)
	elseif input.KeyCode == personalControls.flyKey and not UserInputService:GetFocusedTextBox() then
		personalControls.toggleFly()
	elseif not UserInputService:GetFocusedTextBox() then
		personalControls.dispatchKey(input.KeyCode)
	end
end)

----------------------------------------------------------------
-- Dégradés de bordure animés + lueur noire synchronisée
----------------------------------------------------------------
connect(RunService.RenderStepped,function()
    if gui:GetAttribute("ShadowEnabled") and Config.paintShadow then Config.paintShadow() end
end)

----------------------------------------------------------------
-- Démarrage (après ajout de toutes les lignes dans Main)
----------------------------------------------------------------
-- Tiago : finition de l'interface, sans modification des commandes.
-- Insere ce bloc dans ton script existant, juste AVANT :
-- selectTab("Main", 1)
-- Compatible avec le bloc client fourni ; ne pas executer seul.

-- Profile and settings: responsive, scrolling layouts with existing actions preserved.
;(function()
	local ACCENT = Color3.fromRGB(228,228,231)
	local function label(parent, text, size, color)
		local item = Instance.new("TextLabel")
		item.BackgroundTransparency = 1
		item.Font, item.TextSize = Enum.Font.GothamMedium, size or 12
		item.TextColor3, item.Text = color or Theme.Text, text
		item.TextXAlignment = Enum.TextXAlignment.Left
		item.TextTruncate = Enum.TextTruncate.AtEnd
		item.Parent = parent
		return item
	end
	local function listFor(pageName, parentOverride)
		local list = Instance.new("ScrollingFrame")
		list.Name = pageName .. "Options"
		list.Size = UDim2.fromScale(1, 1)
		list.BackgroundTransparency, list.BorderSizePixel = 1, 0
		list.ScrollBarThickness, list.ScrollBarImageColor3 = 3, ACCENT
		list.CanvasSize, list.AutomaticCanvasSize = UDim2.new(), Enum.AutomaticSize.Y
		list.ScrollingDirection = Enum.ScrollingDirection.Y
		list.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
		list.Parent = parentOverride or pages[pageName]
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0,2), UDim.new(0,8)
		pad.PaddingTop, pad.PaddingBottom = UDim.new(0,2), UDim.new(0,12)
		pad.Parent = list
		local layout = Instance.new("UIListLayout")
		layout.Padding, layout.SortOrder = UDim.new(0,10), Enum.SortOrder.LayoutOrder
		layout.Parent = list
		-- Layout owns positions; disable the older row stagger for these pages.
		rows[pageName] = {}
		return list
	end
	local function section(list, text, order)
		local title = label(list, text, 10, ACCENT)
		title.Size, title.LayoutOrder = UDim2.new(1,0,0,22), order
	end
	local function card(list, name, height, order)
		local frame = Instance.new("Frame")
		frame.Name, frame.Size = name, UDim2.new(1,0,0,height)
		frame.BackgroundColor3, frame.BorderSizePixel = Theme.Button, 0
		frame:SetAttribute("GlassSurface",true)
		frame.BackgroundTransparency=gui:GetAttribute("GlassEnabled")==false and 0 or (gui:GetAttribute("GlassAmount") or .16)
		frame.LayoutOrder, frame.Parent = order, list
		corner(frame, 10)
		stroke(frame, Theme.Border, 1)
		return frame
	end
	local function button(frame, text)
		local b = Instance.new("TextButton")
		b.Size, b.BackgroundTransparency = UDim2.fromScale(1,1), 1
		b.Text, b.TextColor3 = text, Theme.Text
		b.Font, b.TextSize, b.AutoButtonColor = Enum.Font.GothamMedium, 12, false
		b.Parent = frame
		b.AnchorPoint,b.Position=Vector2.new(.5,.5),UDim2.fromScale(.5,.5)
		b.ClipsDescendants=true
		local spring=Instance.new("UIScale");spring.Name="InteractionScale";spring.Parent=b
		connect(b.MouseEnter,function()
			tween(frame,.15,{BackgroundColor3=Theme.ButtonHi})
			tween(spring,.22,{Scale=1.012},Enum.EasingStyle.Back)
			local outline=frame:FindFirstChildOfClass("UIStroke")
			if outline then tween(outline,.15,{Color=Theme.BorderHi}) end
		end)
		connect(b.MouseLeave,function()
			tween(frame,.15,{BackgroundColor3=Theme.Button})
			tween(spring,.22,{Scale=1})
			local outline=frame:FindFirstChildOfClass("UIStroke")
			if outline then tween(outline,.15,{Color=Theme.Border}) end
		end)
		connect(b.MouseButton1Down,function() tween(spring,.10,{Scale=.982}) end)
		connect(b.MouseButton1Up,function() tween(spring,.24,{Scale=1},Enum.EasingStyle.Back) end)
		connect(b.Activated,function()
			local ripple=Instance.new("Frame")
			ripple.Name,ripple.AnchorPoint,ripple.Position="ClickRipple",Vector2.new(.5,.5),UDim2.fromScale(.5,.5)
			ripple.Size,ripple.BackgroundColor3,ripple.BackgroundTransparency=UDim2.fromScale(0,0),Theme.Text,.9
			ripple.BorderSizePixel,ripple.ZIndex,ripple.Parent=0,b.ZIndex+1,b
			corner(ripple,1000)
			tween(ripple,.48,{Size=UDim2.fromScale(2.4,4),BackgroundTransparency=1})
			task.delay(.55/math.max(.5,Config.motionSpeed or 1),function() ripple:Destroy() end)
		end)
		return b
	end
	local function heading(list, title, description)
		local frame = Instance.new("Frame")
		frame.LayoutOrder, frame.BackgroundTransparency = 0, 1
		frame.Size, frame.Parent = UDim2.new(1,0,0,54), list
		local name = label(frame,title,19)
		name.Size = UDim2.new(1,0,0,26)
		local hint = label(frame,description,11,Theme.SubText)
		hint.Position, hint.Size = UDim2.fromOffset(0,30), UDim2.new(1,0,0,18)
	end
	local function slider(list,name,title,low,high,initial,order,onChange)
		local row=card(list,name,64,order);row:SetAttribute("SliderRow",true);row:SetAttribute("DenseCard",true)
		local caption=label(row,title,11)
		caption.Position,caption.Size=UDim2.fromOffset(14,7),UDim2.new(1,-88,0,20)
		local number=label(row,"",11,Theme.SubText)
		number.Position,number.Size,number.TextXAlignment=UDim2.new(1,-70,0,7),UDim2.fromOffset(56,20),Enum.TextXAlignment.Right
		number:SetAttribute("UserText",true)
		local hit=Instance.new("TextButton")
		hit.Name,hit.Position,hit.Size="SliderInput",UDim2.fromOffset(14,29),UDim2.new(1,-28,0,28)
		hit.BackgroundTransparency,hit.Text,hit.AutoButtonColor,hit.Parent=1,"",false,row
		local rail=Instance.new("Frame")
        rail.Name="Track";rail:SetAttribute("SliderTrack",true);rail.ClipsDescendants=false
		rail.Position,rail.Size,rail.BackgroundColor3,rail.BorderSizePixel=UDim2.new(0,0,.5,-3),UDim2.new(1,0,0,6),Color3.fromRGB(40,40,45),0
		rail.Parent=hit;corner(rail,3)
		local fill=Instance.new("Frame")
		fill.Name,fill.BackgroundColor3,fill.BorderSizePixel,fill.Parent="Fill",Color3.fromRGB(228,228,231),0,rail;corner(fill,3)
		local knob=Instance.new("Frame")
		knob.Name,knob.Size,knob.AnchorPoint="SliderKnob",UDim2.fromOffset(14,14),Vector2.new(.5,.5)
		knob.BackgroundColor3,knob.BorderSizePixel,knob.Parent=Theme.Text,0,rail;corner(knob,7)
		local value,pointer,scroll,wasScrolling=initial,nil,nil,nil
		local function set(nextValue,fire)
			value=math.round(Config.number(nextValue,low,high))
			local ratio=(value-low)/(high-low)
			fill.Size,knob.Position=UDim2.fromScale(ratio,1),UDim2.fromScale(ratio,.5)
			number.Text=tostring(value).." %"
			if fire then onChange(value) end
		end
		local function move(input)
			if row:GetAttribute("Disabled") then return end
			if hit.AbsoluteSize.X>0 then set(low+(high-low)*math.clamp((input.Position.X-hit.AbsolutePosition.X)/hit.AbsoluteSize.X,0,1),true) end
		end
		local function finish()
			pointer=nil
			if scroll and scroll.Parent then scroll.ScrollingEnabled=wasScrolling end
			scroll=nil
		end
		connect(hit.InputBegan,function(input)
			if row:GetAttribute("Disabled") then return end
			if input.UserInputType~=Enum.UserInputType.MouseButton1 and input.UserInputType~=Enum.UserInputType.Touch then return end
			finish();pointer=input
			local ancestor=row.Parent
			while ancestor and ancestor~=gui do
				if ancestor:IsA("ScrollingFrame") then scroll=ancestor;wasScrolling=ancestor.ScrollingEnabled;ancestor.ScrollingEnabled=false;break end
				ancestor=ancestor.Parent
			end
			move(input)
		end)
		connect(UserInputService.InputChanged,function(input)
			if pointer and (input==pointer or (pointer.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement)) then move(input) end
		end)
		connect(UserInputService.InputEnded,function(input) if input==pointer then finish() end end)
		connect(UserInputService.WindowFocusReleased,finish)
		connect(gui.Destroying,finish)
		set(initial,false)
		return {set=set,get=function() return value end,row=row,setEnabled=function(enabled)
			enabled=enabled==true
			row:SetAttribute("Disabled",not enabled)
			hit.Active,hit.Interactable=enabled,enabled
			if not enabled then finish() end
			caption.TextTransparency,number.TextTransparency=enabled and 0 or .55,enabled and 0 or .55
			fill.BackgroundTransparency,knob.BackgroundTransparency=enabled and 0 or .65,enabled and 0 or .65
		end}
	end

	local profilePage, settingsPage = pages.Profil, pages.Menu
	local identity = profilePage:FindFirstChild("ProfileCard")
	local nickRow = profilePage:FindFirstChild("NickRow")
	local colorRow = profilePage:FindFirstChild("ColorRow")
	local keyRow = settingsPage:FindFirstChild("KeybindRow")
	local closeButton = settingsPage:FindFirstChild("Unload")
	local profile, settings = listFor("Profil"), listFor("Menu")
	heading(profile,"Ton profil","Ton compte et ton pseudo personnalise.")
	heading(settings,"Reglages","Apparence, raccourcis, audio et sauvegarde.")
	if identity then
		identity.Parent, identity.LayoutOrder = profile, 1
		identity.Size = UDim2.new(1,0,0,80)
		local avatar = identity:FindFirstChild("AvatarBox")
		if avatar then avatar.Position, avatar.Size = UDim2.fromOffset(14,14), UDim2.fromOffset(52,52) end
		local name, username = identity:FindFirstChild("DisplayName"), identity:FindFirstChild("UserName")
		if name then name.Position, name.Size, name.TextSize = UDim2.fromOffset(80,12), UDim2.new(1,-108,0,22), 17 end
		if username then username.Position, username.Size, username.TextSize = UDim2.fromOffset(80,36), UDim2.new(1,-108,0,17), 12 end
		local id = identity:FindFirstChild("IdChip")
		if id then id.Visible = false end
		local info = label(identity,"ID " .. player.UserId,10,Theme.SubText)
		info.Position, info.Size = UDim2.fromOffset(80,57), UDim2.new(1,-108,0,16)
	end
	section(profile,"PERSONNALISATION",2)
	local box, apply
	if nickRow then
		nickRow.Parent, nickRow.LayoutOrder = profile, 3
		nickRow.Size = UDim2.new(1,0,0,40)
		box, apply = nickRow:FindFirstChild("NickBox"), nickRow:FindFirstChild("Apply")
		if box then box.PlaceholderText, box.TextSize = "Ton pseudo (24 caracteres max.)", 12; box.Size = UDim2.new(1,-116,1,0) end
		if apply then apply.Size, apply.Position, apply.TextSize = UDim2.fromOffset(94,30), UDim2.new(1,-9,.5,0), 11 end
	end
	if colorRow then
		colorRow.Parent, colorRow.LayoutOrder = profile, 4
		local header = colorRow:FindFirstChild("Header")
		if header then
			local text = header:FindFirstChildOfClass("TextLabel")
			if text then text.Text = "Couleur du pseudo" end
			for _, child in ipairs(header:GetChildren()) do
				if child:IsA("TextLabel") and child.Font == Enum.Font.SourceSansBold then child.Text = ">" end
			end
		end
	end
	local live = card(profile,"NicknamePreview",88,5)
	local liveTitle = label(live,"APERCU DU PSEUDO",10,ACCENT)
	liveTitle.Position, liveTitle.Size = UDim2.fromOffset(14,10), UDim2.new(1,-28,0,16)
	local liveName = label(live,player.DisplayName,18)
	liveName.Position, liveName.Size = UDim2.fromOffset(14,32), UDim2.new(1,-28,0,25)
	local feedback = label(live,"",10,Theme.SubText)
	feedback.Position, feedback.Size = UDim2.fromOffset(14,62), UDim2.new(1,-28,0,16)
	local function updateProfile()
		local draft = box and box.Text or ""
		local trimmed = draft:match("^%s*(.-)%s*$") or ""
		liveName.Text, liveName.TextColor3 = trimmed ~= "" and trimmed or player.DisplayName, customColor
		local count = utf8.len(draft) or #draft
		local pending = trimmed ~= customNick
		feedback.Text = string.format("%d / 24 caracteres  /  %s",count,pending and "Modifications a appliquer" or customNick == "" and "Pseudo Roblox" or "Pseudo applique")
	end
	if box then connect(box:GetPropertyChangedSignal("Text"),updateProfile) end
	local reset = button(card(profile,"ResetNickname",40,6),"Revenir au pseudo Roblox")
	connect(reset.Activated,function()
		customNick = ""
		if box then box.Text = "" end
		applyNick(player.Character)
		updateProfile()
	end)
	local timer = 0
	local profileConnection = connect(RunService.Heartbeat,function(dt)
		if unloaded or not profilePage.Visible or not main.Visible then return end
		timer += dt
		if timer >= .1 then timer = 0; updateProfile() end
	end)
	connect(gui.Destroying,function() profileConnection:Disconnect() end)
	updateProfile()

	section(settings,"RACCOURCI",1)
	if keyRow then
		keyRow.Parent, keyRow.LayoutOrder = settings, 2
		keyRow.Size = UDim2.new(1,0,0,52)
		local title = keyRow:FindFirstChildOfClass("TextLabel")
		if title then title.Size, title.Position = UDim2.new(1,-138,0,20), UDim2.fromOffset(14,10) end
		local hint = label(keyRow,"Clique sur la touche pour la changer.",10,Theme.SubText)
		hint.Position, hint.Size = UDim2.fromOffset(14,29), UDim2.new(1,-140,0,18)
		keyBtn.Size, keyBtn.Position, keyBtn.TextSize = UDim2.fromOffset(110,30), UDim2.new(1,-10,.5,0), 11
	end
	section(settings,"AUDIO",3)
	local soundCard = card(settings,"InterfaceSound",40,4)
	local soundLabel = label(soundCard,"Sons de l'interface",12)
	soundLabel.Position, soundLabel.Size = UDim2.fromOffset(14,0), UDim2.new(1,-84,1,0)
	local soundToggle = Instance.new("TextButton")
	soundToggle.Size, soundToggle.Position, soundToggle.AnchorPoint = UDim2.fromOffset(44,22),UDim2.new(1,-12,.5,0),Vector2.new(1,.5)
	soundToggle.Text, soundToggle.AutoButtonColor, soundToggle.Parent = "", false, soundCard
	corner(soundToggle,11)
	local soundBorder = stroke(soundToggle,Theme.BorderHi,1)
	local soundKnob = makeKnob(soundToggle)
	local soundOn, volume = true, HOVER_VOLUME
	local volumeCard = card(settings,"InterfaceVolume",64,5);volumeCard:SetAttribute("SliderRow",true);volumeCard:SetAttribute("DenseCard",true)
	local volumeLabel = label(volumeCard,"Volume",12)
	volumeLabel.Position, volumeLabel.Size = UDim2.fromOffset(14,5),UDim2.new(1,-90,0,22)
	local volumeText = label(volumeCard,"25 %",11,ACCENT)
	volumeText.Position, volumeText.Size = UDim2.new(1,-76,0,5),UDim2.fromOffset(62,22)
	volumeText.TextXAlignment = Enum.TextXAlignment.Right
	local volumeHit = Instance.new("TextButton")
	volumeHit.Size, volumeHit.Position = UDim2.new(1,-28,0,22),UDim2.fromOffset(14,25)
	volumeHit.Text, volumeHit.BackgroundTransparency, volumeHit.AutoButtonColor, volumeHit.Parent = "",1,false,volumeCard
	local rail = Instance.new("Frame")
	rail.Size,rail.Position,rail.BackgroundColor3,rail.BorderSizePixel,rail.Parent = UDim2.new(1,0,0,5),UDim2.new(0,0,.5,-2),Theme.Border,0,volumeHit
	corner(rail,3)
	local fill = Instance.new("Frame")
	fill.Size,fill.BackgroundColor3,fill.BorderSizePixel,fill.Parent = UDim2.fromScale(volume,1),ACCENT,0,rail
	corner(fill,3)
	local knob = Instance.new("Frame")
	knob.Size,knob.AnchorPoint,knob.BackgroundColor3,knob.BorderSizePixel,knob.Parent = UDim2.fromOffset(14,14),Vector2.new(.5,.5),Theme.Text,0,rail
	corner(knob,7)
	local function refreshSound()
		hoverSound.Volume = soundOn and volume or 0
		if not soundOn then hoverSound:Stop() end
		setSwitch(soundToggle,soundKnob,soundBorder,soundOn)
		volumeText.Text = math.round(volume*100) .. " %"
		fill.Size,knob.Position = UDim2.fromScale(volume,1),UDim2.fromScale(volume,.5)
	end
	connect(soundToggle.Activated,function() soundOn = not soundOn; refreshSound() end)
	local pointer
	local function moveVolume(input)
		if volumeHit.AbsoluteSize.X <= 0 then return end
		volume = math.round(math.clamp((input.Position.X-volumeHit.AbsolutePosition.X)/volumeHit.AbsoluteSize.X,0,1)*100)/100
		refreshSound()
	end
	connect(volumeHit.InputBegan,function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			pointer = input; settings.ScrollingEnabled = false; moveVolume(input)
		end
	end)
	connect(UserInputService.InputChanged,function(input)
		if pointer and (input == pointer or (pointer.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)) then moveVolume(input) end
	end)
	local function finishVolume() pointer = nil; settings.ScrollingEnabled = true end
	connect(UserInputService.InputEnded,function(input) if input == pointer then finishVolume() end end)
	connect(UserInputService.WindowFocusReleased,finishVolume)
	refreshSound()
	Config.bind("audio.enabled",function() return soundOn end,function(value) soundOn=Config.boolean(value);refreshSound() end)
	Config.bind("audio.volume",function() return volume end,function(value) volume=Config.number(value,0,1);refreshSound() end)
	section(settings,"FENETRE",6)
	local center = button(card(settings,"CenterWindow",34,7),"Recentrer la fenetre")
	connect(center.Activated,function()
		local reserve = main:GetAttribute("ESPPreviewWidth") or 0
		main.Position = UDim2.new(.5,-reserve*scale.Scale/2,.5,0)
		lastMainPos = main.Position
	end)
	if closeButton then
		closeButton.Parent, closeButton.LayoutOrder = settings, 8
		closeButton.Size, closeButton.Text = UDim2.new(1,0,0,34),"Fermer le menu et arreter les effets"
		closeButton.TextColor3, closeButton.TextSize = Color3.fromRGB(224,160,166),12
	end
	do
	-- Dedicated nickname page with an explicit back action.
	local nicknamePage = Instance.new("CanvasGroup")
	nicknamePage.Name = "NicknameEditor"
	nicknamePage.Size = UDim2.fromScale(1,1)
	nicknamePage.BackgroundTransparency, nicknamePage.Visible = 1, false
	nicknamePage.Parent = profilePage
	local nicknameList = listFor("Nickname", nicknamePage)
	local back = button(card(nicknameList,"BackToProfile",38,-1),"< Retour au profil")
	heading(nicknameList,"Personnaliser le pseudo","Modifie le texte et sa couleur, puis applique.")
	if nickRow then nickRow.Parent, nickRow.LayoutOrder = nicknameList, 1 end
	if colorRow then colorRow.Parent, colorRow.LayoutOrder = nicknameList, 2 end
	live.Parent, live.LayoutOrder = nicknameList, 3
	reset.Parent.Parent, reset.Parent.LayoutOrder = nicknameList, 4
	liveName:SetAttribute("UserText",true)
	if identity then
		for _, name in ipairs({"DisplayName","UserName"}) do
			local field = identity:FindFirstChild(name)
			if field then field:SetAttribute("UserText",true) end
		end
	end
	local nicknameEntry = button(card(profile,"OpenNicknameEditor",40,3),"Personnaliser le pseudo  >")
	local function showNickname(open)
		profile.Visible, nicknamePage.Visible = not open, open
		local target = open and nicknamePage or profile
		target.Position = UDim2.fromOffset(12,0)
		if target:IsA("CanvasGroup") then target.GroupTransparency = 1; tween(target,.22,{GroupTransparency=0}) end
		tween(target,.24,{Position=UDim2.new()})
	end
	connect(nicknameEntry.Activated,function() showNickname(true) end)
	connect(back.Activated,function() showNickname(false) end)
	connect(profilePage:GetPropertyChangedSignal("Visible"),function()
		if not profilePage.Visible then profile.Visible, nicknamePage.Visible = true, false end
	end)

	end

	do
	-- Detailed procedural costumes: geometry, not image planes or remote scripts.
	local origins={Torso=CFrame.new(),Head=CFrame.new(0,1.5,0),LeftArm=CFrame.new(-1.5,0,0),RightArm=CFrame.new(1.5,0,0),LeftLeg=CFrame.new(-.5,-2,0),RightLeg=CFrame.new(.5,-2,0)}
	local function buildSkin(id)
		local model=Instance.new("Model");model.Name="TiagoAvatarSkin"
		local function part(group,name,size,cf,color,shape,material)
			local p=Instance.new("Part")
			p.Name,p.Size,p.CFrame,p.Color=name,size,cf,color
			p.Material,p.Shape=material or Enum.Material.SmoothPlastic,shape or Enum.PartType.Block
			p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery,p.Massless=true,false,false,false,true
			p.TopSurface,p.BottomSurface=Enum.SurfaceType.Smooth,Enum.SurfaceType.Smooth
			p:SetAttribute("SkinGroup",group);p.Parent=model;return p
		end
		local function ball(group,name,position,size,color)
			return part(group,name,size,CFrame.new(position),color,Enum.PartType.Ball)
		end
		local function link(group,name,a,b,radius,color,material)
			local direction=(b-a).Unit
			local up=math.abs(direction.Y)>.98 and Vector3.new(1,0,0) or Vector3.yAxis
			return part(group,name,Vector3.new((b-a).Magnitude,radius*2,radius*2),CFrame.lookAt((a+b)/2,b,up)*CFrame.Angles(0,math.pi/2,0),color,Enum.PartType.Cylinder,material)
		end
		local black,white=Color3.fromRGB(15,16,20),Color3.fromRGB(229,231,222)
		local skin=id=="Sahur" and Color3.fromRGB(140,88,44) or (id=="Alien" and Color3.fromRGB(121,151,127) or (id=="Robot" and Color3.fromRGB(77,88,102) or black))
		if id=="Sahur" then
			local dark=Color3.fromRGB(73,42,22)
			part("Torso","CarvedWoodBody",Vector3.new(4.05,2.12,2.12),CFrame.new(0,.7,0)*CFrame.Angles(0,0,math.pi/2),skin,Enum.PartType.Cylinder,Enum.Material.Wood)
			for ring=0,6 do
				local d=2.13-ring*.27
				part("Torso","EndGrain",Vector3.new(.028+ring*.003,d,d),CFrame.new(0,2.74+ring*.003,0)*CFrame.Angles(0,0,math.pi/2),ring%2==0 and Color3.fromRGB(191,145,87) or Color3.fromRGB(113,73,36),Enum.PartType.Cylinder,Enum.Material.Wood)
			end
			for strand=1,26 do
				local angle=strand*2*math.pi/26
				for segment=1,3 do
					local y=-.82+(segment-1)*1.14
					local bent=angle+.015*math.sin(strand)
					link("Torso","RaisedWoodGrain",Vector3.new(math.sin(angle)*1.066,y,math.cos(angle)*1.066),Vector3.new(math.sin(bent)*1.067,y+.8+(strand%3)*.08,math.cos(bent)*1.067),.012,Color3.fromRGB(108+strand%4*5,65,31),Enum.Material.Wood)
				end
			end
			for _,side in ipairs({-1,1}) do
				ball("Torso","EyeSocket",Vector3.new(side*.43,1.65,-1.005),Vector3.new(.7,.8,.24),dark)
				ball("Torso","EyeWhite",Vector3.new(side*.43,1.64,-1.14),Vector3.new(.57,.67,.23),white)
				ball("Torso","Pupil",Vector3.new(side*.40,1.62,-1.27),Vector3.new(.24,.31,.09),black)
				ball("Torso","EyeGlint",Vector3.new(side*.40-.04,1.70,-1.317),Vector3.new(.055,.07,.025),Color3.new(1,1,1))
				part("Torso","Eyebrow",Vector3.new(.65,.12,.12),CFrame.new(side*.43,2.10,-1.0)*CFrame.Angles(0,0,side*.12),dark)
			end
			ball("Torso","Nose",Vector3.new(0,1.15,-1.11),Vector3.new(.27,.42,.37),Color3.fromRGB(165,105,53))
			ball("Torso","Mouth",Vector3.new(0,.64,-1.04),Vector3.new(.74,.34,.12),dark)
			for tooth=1,5 do part("Torso","Tooth",Vector3.new(.10,.10,.04),CFrame.new((tooth-3)*.115,.71,-1.108),white) end
			link("RightArm","BatGrip",Vector3.new(1.85,-1.22,-.16),Vector3.new(2.15,-.72,-.17),.11,dark,Enum.Material.Wood)
			link("RightArm","WoodenBat",Vector3.new(2.15,-.72,-.17),Vector3.new(3.05,.82,-.17),.23,Color3.fromRGB(177,121,64),Enum.Material.Wood)
			ball("RightArm","BatCap",Vector3.new(3.05,.82,-.17),Vector3.new(.46,.46,.46),skin)
		elseif id=="Slenderman" then
			part("Torso","TailoredJacket",Vector3.new(1.48,2.6,.68),CFrame.new(0,.35,0),black)
			part("Torso","WhiteShirt",Vector3.new(.58,1.65,.045),CFrame.new(0,.77,-.365),white)
			for _,side in ipairs({-1,1}) do
				part("Torso","SuitLapel",Vector3.new(.29,1.5,.07),CFrame.new(side*.38,.78,-.40)*CFrame.Angles(0,0,side*-.22),Color3.fromRGB(34,35,39))
				ball("Torso","Shoulder",Vector3.new(side*.75,1.23,0),Vector3.new(.52,.5,.65),black)
				for tentacle=1,3 do
					local last=Vector3.new(side*.55,.55+(tentacle-1)*.3,.42)
					for segment=1,6 do
						local t=segment/6
						local nextPoint=Vector3.new(side*(.55+t*(1.5+tentacle*.26)),.6+(tentacle-2)*.8+math.sin(t*3.5+tentacle*.6),.42+t*.65)
						link("Torso","CurvedTentacle",last,nextPoint,.105*(1-t*.65),black)
						ball("Torso","TentacleJoint",nextPoint,Vector3.new(1,1,1)*(.20*(1-t*.65)),black);last=nextPoint
					end
				end
			end
			link("Head","Neck",Vector3.new(0,1.60,0),Vector3.new(0,2.04,0),.16,white)
			ball("Head","FacelessHead",Vector3.new(0,2.43,0),Vector3.new(.79,1.18,.82),white)
			part("Torso","TieKnot",Vector3.new(.22,.22,.07),CFrame.new(0,1.35,-.42)*CFrame.Angles(0,0,math.pi/4),Color3.fromRGB(115,24,32))
			part("Torso","RedTie",Vector3.new(.18,1.15,.06),CFrame.new(0,.69,-.42),Color3.fromRGB(130,25,32))
			for index=1,3 do ball("Torso","JacketButton",Vector3.new(.4,.3-index*.28,-.36),Vector3.new(.065,.065,.035),Color3.fromRGB(71,72,76)) end
		elseif id=="Alien" then
			ball("Torso","AlienBody",Vector3.new(0,0,0),Vector3.new(1.03,1.9,.72),skin)
			ball("Torso","AlienPelvis",Vector3.new(0,-.8,0),Vector3.new(.72,.5,.54),skin)
			ball("Head","LargeCranium",Vector3.new(0,1.73,0),Vector3.new(1.85,1.57,1.24),skin)
			for _,side in ipairs({-1,1}) do
				local eye=ball("Head","ObsidianEye",Vector3.new(side*.45,1.82,-.53),Vector3.new(.62,.83,.15),Color3.fromRGB(5,10,12))
				eye.CFrame=eye.CFrame*CFrame.Angles(0,0,side*-.27);eye.Reflectance=.16
				ball("Head","EyeReflection",Vector3.new(side*.46-.1,2.02,-.61),Vector3.new(.10,.16,.03),Color3.fromRGB(159,192,185))
			end
			part("Head","SmallMouth",Vector3.new(.35,.035,.05),CFrame.new(0,1.24,-.54),Color3.fromRGB(44,64,52))
		elseif id=="Robot" then
			part("Torso","ArmoredTorso",Vector3.new(1.7,2,.9),CFrame.new(0,.15,0),skin,Enum.PartType.Block,Enum.Material.Metal)
			part("Torso","ChestPanel",Vector3.new(1.27,.9,.13),CFrame.new(0,.34,-.51),Color3.fromRGB(25,31,42),nil,Enum.Material.Metal)
			ball("Torso","PowerCore",Vector3.new(0,.36,-.61),Vector3.new(.38,.38,.12),Color3.fromRGB(91,211,255)).Material=Enum.Material.Neon
			part("Head","RobotHead",Vector3.new(1.25,1.05,1.02),CFrame.new(0,1.69,0),Color3.fromRGB(106,120,138),nil,Enum.Material.Metal)
			part("Head","DarkVisor",Vector3.new(1.08,.38,.10),CFrame.new(0,1.8,-.55),Color3.fromRGB(15,24,33))
			part("Head","VisorGlow",Vector3.new(.88,.09,.04),CFrame.new(0,1.82,-.62),Color3.fromRGB(73,196,255),nil,Enum.Material.Neon)
			for index=1,4 do part("Head","Vent",Vector3.new(.075,.14,.035),CFrame.new((index-2.5)*.17,1.39,-.54),black) end
			for _,side in ipairs({-1,1}) do
				local arm=side<0 and "LeftArm" or "RightArm"
				part(arm,"ShoulderArmor",Vector3.new(.70,.64,.85),CFrame.new(side*1.2,.77,0),Color3.fromRGB(110,126,148),nil,Enum.Material.Metal)
				link("Torso","Jetpack",Vector3.new(side*.53,-.35,.66),Vector3.new(side*.53,.85,.66),.26,skin,Enum.Material.Metal)
				ball("Torso","ThrusterGlow",Vector3.new(side*.53,-.44,.66),Vector3.new(.31,.14,.31),Color3.fromRGB(80,182,255)).Material=Enum.Material.Neon
			end
		elseif id=="Spectre" then
			ball("Torso","ShadowCloak",Vector3.new(0,0,.05),Vector3.new(1.8,3.6,1.02),Color3.fromRGB(24,25,35))
			ball("Head","DeepHood",Vector3.new(0,1.7,.08),Vector3.new(1.45,1.6,1.36),Color3.fromRGB(20,22,30))
			ball("Head","HoodOpening",Vector3.new(0,1.65,-.53),Vector3.new(1.02,1.22,.13),Color3.fromRGB(4,7,12))
			ball("Head","PorcelainMask",Vector3.new(0,1.64,-.61),Vector3.new(.77,.98,.15),Color3.fromRGB(209,222,230))
			for _,side in ipairs({-1,1}) do ball("Head","ShadowEye",Vector3.new(side*.19,1.80,-.69),Vector3.new(.15,.26,.04),black) end
			ball("Head","MaskMouth",Vector3.new(0,1.36,-.70),Vector3.new(.17,.27,.03),black)
			for fold=1,7 do
				local x=(fold-4)*.20
				link("Torso","CloakFold",Vector3.new(x*.6,.9,-.43),Vector3.new(x,-1.5,-.48),.022,Color3.fromRGB(48,51,64))
			end
		end
		for _,side in ipairs({-1,1}) do
			local slender=id=="Slenderman"
			local arm=side<0 and "LeftArm" or "RightArm"
			local material=id=="Sahur" and Enum.Material.Wood or Enum.Material.SmoothPlastic
			local a=Vector3.new(side*(slender and .91 or (id=="Alien" and .52 or 1.0)),slender and 1.18 or .5,0)
			local elbow=Vector3.new(side*(slender and 1.3 or (id=="Alien" and 1.0 or 1.65)),-.4,0)
			local hand=Vector3.new(side*(slender and 1.5 or (id=="Alien" and 1.17 or 1.78)),slender and -1.82 or -1.1,-.12)
			link(arm,"UpperArm",a,elbow,slender and .17 or .14,skin,material)
			ball(arm,"Elbow",elbow,Vector3.new(.30,.30,.30),skin)
			link(arm,"Forearm",elbow,hand,.12,skin,material)
			ball(arm,"Palm",hand,Vector3.new(.30,.35,.22),slender and white or skin)
			if slender then part(arm,"ShirtCuff",Vector3.new(.29,.13,.30),CFrame.new(hand+Vector3.new(0,.20,0)),white) end
			for finger=1,(id=="Alien" and 3 or 4) do
				link(arm,"Finger",hand+Vector3.new((finger-2.5)*.065,-.09,-.06),hand+Vector3.new((finger-2.5)*.095,-(slender and .47 or .34),-.1),slender and .027 or .037,slender and white or skin)
			end
			local leg=side<0 and "LeftLeg" or "RightLeg"
			link(leg,"Leg",Vector3.new(side*.43,-1,0),Vector3.new(side*.43,-2.66,0),slender and .19 or .15,skin,material)
			local shoe=ball(leg,"Foot",Vector3.new(side*.43,-2.82,-.24),Vector3.new(.50,.28,.83),skin)
			if slender then shoe.Reflectance=.12 end
		end
		return model
	end
	local catalogBundles={CatalogSahur=103217246772354,CatalogSlender=944295}
	local catalogSources={}
	local catalogGeneration=0
	local selectSkin
	local chosen,costume="Default",nil
	local selectionStatus=nil
	local hidden=setmetatable({}, {__mode="k"})
	local added=nil
	local function clearVisual()
		RunService:UnbindFromRenderStep("TiagoCostumeTransparency")
		if added then added:Disconnect();added=nil end
		if costume then costume:Destroy();costume=nil end
		for part,saved in pairs(hidden) do
			if part.Parent then part.LocalTransparencyModifier=saved.transparency;part:SetAttribute("TiagoCostumeHidden",saved.attribute) end
		end
		table.clear(hidden)
	end
	local function hideOriginal(part)
		if not part:IsA("BasePart") or (costume and part:IsDescendantOf(costume)) then return end
		if not hidden[part] then hidden[part]={transparency=part.LocalTransparencyModifier,attribute=part:GetAttribute("TiagoCostumeHidden")} end
		part.LocalTransparencyModifier=1;part:SetAttribute("TiagoCostumeHidden",true)
	end
	local function notify()
		gui:SetAttribute("AvatarSkin",chosen)
		gui:SetAttribute("AvatarSkinRevision",(gui:GetAttribute("AvatarSkinRevision") or 0)+1)
		if selectionStatus then selectionStatus.Text="Apparence locale : "..(chosen=="Default" and "Avatar Roblox" or chosen)..". Glisse sur l'apercu ESP pour la voir sous tous les angles." end
	end
	local function applySkin(id)
		Config.choice(id,{"Default","Sahur","Slenderman","Alien","Robot","Spectre","CatalogSahur","CatalogSlender","PublicAvatar"})
		clearVisual();chosen=id
		if id=="Default" then notify();return end
		local character=player.Character
		local root=character and character:FindFirstChild("HumanoidRootPart")
		if not root then notify();return end
		local function bone(a,b) return character:FindFirstChild(a) or character:FindFirstChild(b) or root end
		local anchors={Torso=bone("UpperTorso","Torso"),Head=bone("Head","Head"),LeftArm=bone("LeftUpperArm","Left Arm"),RightArm=bone("RightUpperArm","Right Arm"),LeftLeg=bone("LeftUpperLeg","Left Leg"),RightLeg=bone("RightUpperLeg","Right Leg")}
		local attachmentOrigins=origins
		if catalogBundles[id] or id=="PublicAvatar" then
			assert(catalogSources[id],"Modele catalogue non charge")
			costume=catalogSources[id]:Clone();costume:PivotTo(CFrame.new())
			costume.Name="TiagoAvatarSkin"
			attachmentOrigins={}
			local groupNames={UpperTorso="Torso",LowerTorso="Torso",LeftUpperArm="LeftArm",LeftLowerArm="LeftArm",LeftHand="LeftArm",RightUpperArm="RightArm",RightLowerArm="RightArm",RightHand="RightArm",LeftUpperLeg="LeftLeg",LeftLowerLeg="LeftLeg",LeftFoot="LeftLeg",RightUpperLeg="RightLeg",RightLowerLeg="RightLeg",RightFoot="RightLeg",Head="Head",HumanoidRootPart="Torso"}
			local boneParts={}
			for _,part in ipairs(costume:GetChildren()) do
				if part:IsA("BasePart") then
					local target=character:FindFirstChild(part.Name)
					local group=target and part.Name or (groupNames[part.Name] or "Torso")
					anchors[group]=target or anchors[group] or root
					if not attachmentOrigins[group] or part.Name=="UpperTorso" then attachmentOrigins[group]=part.CFrame end
					boneParts[part]=group
				end
			end
			for _,part in ipairs(costume:GetDescendants()) do
				if part:IsA("BasePart") then
					local group=boneParts[part] or part:GetAttribute("SkinGroup")
					if not group then
						local weld=part:FindFirstChild("AccessoryWeld")
						local bone=weld and (weld.Part0==part and weld.Part1 or weld.Part0)
						group=(bone and boneParts[bone]) or "Head"
					end
					part:SetAttribute("SkinGroup",group)
					part.CanCollide,part.CanTouch,part.CanQuery,part.Massless=false,false,false,true
					part.LocalTransparencyModifier=0
				end
			end
			for _,item in ipairs(costume:GetDescendants()) do
				if item:IsA("JointInstance") or item:IsA("Constraint") or item:IsA("WeldConstraint") or item:IsA("LuaSourceContainer") or item:IsA("Humanoid") or item:IsA("Animator") then item:Destroy() end
			end
		else costume=buildSkin(id) end
		for _,part in ipairs(costume:GetDescendants()) do
			if part:IsA("BasePart") then
				local group=part:GetAttribute("SkinGroup")
				part.CFrame=(anchors[group] or root).CFrame*(attachmentOrigins[group] or CFrame.new()):Inverse()*part.CFrame
				part.Anchored=false
				local weld=Instance.new("WeldConstraint");weld.Part0,weld.Part1,weld.Parent=anchors[group] or root,part,part
			end
		end
		for _,part in ipairs(character:GetDescendants()) do hideOriginal(part) end
		costume.Parent=character
		added=character.DescendantAdded:Connect(hideOriginal)
		RunService:BindToRenderStep("TiagoCostumeTransparency",Enum.RenderPriority.Camera.Value+2,function()
			for part in pairs(hidden) do if part.Parent then part.LocalTransparencyModifier=1 end end
		end)
		notify()
	end
    Config.applyPublicAvatarModel=function(model)
        assert(typeof(model)=="Instance" and model:IsA("Model"),"Modèle d’avatar invalide")
        catalogGeneration=catalogGeneration+1
        local copy=model:Clone()
        local previous=catalogSources.PublicAvatar
        catalogSources.PublicAvatar=copy
        local ok,err=pcall(applySkin,"PublicAvatar")
        if previous then previous:Destroy() end
        if not ok then clearVisual();chosen="Default";notify();error(err) end
    end
	selectSkin=function(id)
		Config.choice(id,{"Default","Sahur","Slenderman","Alien","Robot","Spectre","CatalogSahur","CatalogSlender"})
		catalogGeneration=catalogGeneration+1
		local ticket=catalogGeneration
		if not catalogBundles[id] or catalogSources[id] then applySkin(id);return end
		if selectionStatus then selectionStatus.Text="Chargement du modele 3D du catalogue Roblox..." end
		task.spawn(function()
			local ok,model=pcall(function()
				local details=game:GetService("AssetService"):GetBundleDetailsAsync(catalogBundles[id])
				local outfit=nil
				for _,item in ipairs(details.Items or {}) do if item.Type=="UserOutfit" then outfit=item.Id;break end end
				assert(outfit,"Ce bundle ne fournit pas d'avatar utilisable")
				local description=Players:GetHumanoidDescriptionFromOutfitIdAsync(outfit)
				local result=Players:CreateHumanoidModelFromDescriptionAsync(description,Enum.HumanoidRigType.R15)
				description:Destroy()
				for _,item in ipairs(result:GetDescendants()) do if item:IsA("LuaSourceContainer") then item:Destroy() end end
				result:SetAttribute("ImportedBundle",catalogBundles[id])
				return result
			end)
			if unloaded or not gui.Parent or ticket~=catalogGeneration then if ok then model:Destroy() end;return end
			if not ok then if selectionStatus then selectionStatus.Text="Modele indisponible : "..tostring(model) end;return end
			catalogSources[id]=model
			local applied,message=pcall(applySkin,id)
			if not applied then clearVisual();chosen="Default";notify();if selectionStatus then selectionStatus.Text="Impossible d'appliquer ce modele : "..tostring(message) end end
		end)
	end
	personalControls.resetAvatar=function() selectSkin("Default") end
	connect(player.CharacterRemoving,function() catalogGeneration=catalogGeneration+1;clearVisual() end)
	local function reapply(character)
		task.spawn(function()
			character:WaitForChild("HumanoidRootPart",10)
			if not unloaded and player.Character==character then selectSkin(chosen) end
		end)
	end
	connect(player.CharacterAdded,reapply)
	connect(player.CharacterAppearanceLoaded,function(character) if character==player.Character then reapply(character) end end)
	connect(gui.Destroying,function()
		catalogGeneration=catalogGeneration+1;clearVisual()
		for _,model in pairs(catalogSources) do model:Destroy() end;table.clear(catalogSources)
	end)
	Config.bind("profile.avatarSkin",function() return chosen=="PublicAvatar" and "Default" or chosen end,selectSkin,85)
	local editor=Instance.new("CanvasGroup")
	editor.Name,editor.Size,editor.BackgroundTransparency,editor.Visible,editor.Parent="AvatarStudio",UDim2.fromScale(1,1),1,false,profilePage
	local list=listFor("AvatarStudio",editor)
	heading(list,"Avatar Studio","Modeles 3D locaux : ton personnage reste controle normalement.")
	local back=button(card(list,"BackFromAvatarStudio",34,-1),"< Retour au profil")
	local entry=button(card(profile,"OpenAvatarStudio",40,7),"Personnages 3D / Avatar Studio  >")
	local reset=button(card(list,"RestoreAvatar",34,1),"Restaurer mon avatar Roblox")
	local info=label(list,"Choisis une apparence. Les autres joueurs conservent ton avatar habituel.",10,Theme.SubText)
	info.Size,info.LayoutOrder,info.TextWrapped=UDim2.new(1,0,0,38),2,true
	selectionStatus=info;info:SetAttribute("UserText",true)
	local grid=Instance.new("Frame")
	local skinDefinitions={{"Sahur","Tung Tung Sahur"},{"Slenderman","Slenderman"},{"Alien","Alien"},{"Robot","Robot / Neon"},{"Spectre","Spectre"}}
	grid.Name,grid.Size,grid.BackgroundTransparency,grid.LayoutOrder,grid.Parent="AvatarSkinGrid",UDim2.new(1,0,0,math.ceil(#skinDefinitions/2)*217-10),1,3,list
	local layout=Instance.new("UIGridLayout")
	layout.CellSize,layout.CellPadding,layout.Parent=UDim2.new(.5,-5,0,207),UDim2.fromOffset(10,10),grid
	local previews={}
	for index,data in ipairs(skinDefinitions) do
		local id,title=data[1],data[2]
		local tile=Instance.new("TextButton")
		tile.Name,tile.Text,tile.LayoutOrder,tile.BackgroundColor3,tile.BorderSizePixel,tile.Parent="Avatar_"..id,"",index,Theme.Button,0,grid
		tile:SetAttribute("GlassSurface",true);corner(tile,12)
		local border=stroke(tile,Theme.Border,1)
		local viewport=Instance.new("ViewportFrame")
		viewport.Position,viewport.Size,viewport.BackgroundTransparency=UDim2.fromOffset(6,6),UDim2.new(1,-12,0,163),1
		viewport.Ambient,viewport.LightColor,viewport.LightDirection=Color3.fromRGB(170,178,190),Color3.fromRGB(244,236,220),Vector3.new(-1,-1,-2)
		viewport.Parent=tile
		local world=Instance.new("WorldModel");world.Parent=viewport
		local model=buildSkin(id);model.Parent=world
		local camera=Instance.new("Camera");camera.FieldOfView=35;camera.Parent=viewport;viewport.CurrentCamera=camera
		local caption=label(tile,title,12)
		caption.Position,caption.Size,caption.TextXAlignment=UDim2.fromOffset(8,172),UDim2.new(1,-16,0,25),Enum.TextXAlignment.Center
		local cf,size=model:GetBoundingBox()
		table.insert(previews,{camera=camera,viewport=viewport,center=cf.Position,size=size,border=border,id=id})
		connect(tile.Activated,function() selectSkin(id) end)
		do
			local spring=Instance.new("UIScale");spring.Parent=tile
			connect(tile.MouseEnter,function() tween(spring,.25,{Scale=1.018},Enum.EasingStyle.Back);tween(border,.18,{Color=Theme.BorderHi}) end)
			connect(tile.MouseLeave,function() tween(spring,.25,{Scale=1}) end)
			connect(tile.MouseButton1Down,function() tween(spring,.1,{Scale=.98}) end)
			connect(tile.MouseButton1Up,function() tween(spring,.25,{Scale=1},Enum.EasingStyle.Back) end)
		end
	end
	local yaw=.15
	connect(RunService.RenderStepped,function(dt)
		if not editor.Visible or not profilePage.Visible or minimized or not main.Visible or unloaded then return end
		yaw=yaw+dt*.28
		for _,preview in ipairs(previews) do
			local aspect=math.max(preview.viewport.AbsoluteSize.X,1)/math.max(preview.viewport.AbsoluteSize.Y,1)
			local radius=math.max(preview.size.Y,preview.size.X/aspect)/(2*math.tan(math.rad(17.5)))*1.12+preview.size.Z/2
			preview.camera.CFrame=CFrame.lookAt(preview.center+Vector3.new(math.sin(yaw),.08,-math.cos(yaw))*radius,preview.center)
			preview.border.Color=chosen==preview.id and Theme.BorderHi or Theme.Border
		end
	end)
	section(list,"MODELES DU CATALOGUE ROBLOX",4)
	for index,entry in ipairs({{"CatalogSahur","Sahur / bundle Roblox"},{"CatalogSlender","Slenderman / bundle Roblox"}}) do
		local id,title=entry[1],entry[2]
		local b=button(card(list,"Load_"..id,36,4+index),title)
		connect(b.Activated,function() selectSkin(id) end)
	end
	local function show(open) profile.Visible,editor.Visible=not open,open end
	connect(entry.Activated,function() show(true) end)
	connect(back.Activated,function() show(false) end)
	connect(reset.Activated,function() selectSkin("Default") end)
	connect(profilePage:GetPropertyChangedSignal("Visible"),function() if not profilePage.Visible then show(false) end end)
	end


	do
	-- Personal controls stay under Self; ESP and Aimbot remain separate pages.
	local oldPersonalRows = rows.Main
	local personal = listFor("Main")
	personal.Name = "PersonalOptions"
	rows.Main = {{obj=personal,base=UDim2.new()}}
	heading(personal,"Personnel","Ta camera, ton affichage et ton personnage.")
	section(personal,"PERSONNAGE",1)
	for _, record in ipairs(oldPersonalRows) do
		if record.obj.Name == "InvisRow" then
			record.obj.Parent, record.obj.LayoutOrder = personal, 2
			record.obj.Size = UDim2.new(1,0,0,36)
		end
	end
	section(personal,"CAMERA",3)
	for _, record in ipairs(oldPersonalRows) do
		if record.obj.Name == "FreecamRow" then
			record.obj.Parent, record.obj.LayoutOrder = personal, 4
			record.obj.Size = UDim2.new(1,0,0,46)
		end
	end
	local initialCamera = workspace.CurrentCamera
	local initialFov = initialCamera and initialCamera.FieldOfView or 70
	local cameraChanged = false
	local preferredFov=initialFov
	local fovCard = card(personal,"CameraFov",64,5)
    fovCard:SetAttribute("SliderRow",true)
	local fovTitle = label(fovCard,"Champ de vision de la camera",12)
	fovTitle.Position, fovTitle.Size = UDim2.fromOffset(14,6),UDim2.new(1,-90,0,20)
	local fovValue = label(fovCard,math.round(initialFov) .. " deg",11,ACCENT)
	fovValue.Position, fovValue.Size = UDim2.new(1,-76,0,6),UDim2.fromOffset(62,20)
	fovValue.TextXAlignment = Enum.TextXAlignment.Right
	local fovHit = Instance.new("TextButton")
	fovHit.Name="SliderInput"
	fovHit.Position,fovHit.Size = UDim2.fromOffset(14,29),UDim2.new(1,-28,0,28)
	fovHit.Text,fovHit.BackgroundTransparency,fovHit.AutoButtonColor,fovHit.Parent = "",1,false,fovCard
	local fovRail = Instance.new("Frame")
	fovRail.Name="Track";fovRail:SetAttribute("SliderTrack",true);fovRail.ClipsDescendants=false
	fovRail.Size,fovRail.Position,fovRail.BorderSizePixel,fovRail.BackgroundColor3,fovRail.Parent = UDim2.new(1,0,0,6),UDim2.new(0,0,.5,-3),0,Color3.fromRGB(40,40,45),fovHit
	corner(fovRail,3)
	local fovFill = Instance.new("Frame")
	fovFill.Name="Fill"
	fovFill.BorderSizePixel,fovFill.BackgroundColor3,fovFill.Parent = 0,Color3.fromRGB(228,228,231),fovRail
	corner(fovFill,3)
	local fovKnob = Instance.new("Frame")
    fovKnob.Name="SliderKnob"
	fovKnob.Size,fovKnob.AnchorPoint,fovKnob.BorderSizePixel,fovKnob.BackgroundColor3,fovKnob.Parent = UDim2.fromOffset(14,14),Vector2.new(.5,.5),0,Theme.Text,fovRail
	corner(fovKnob,7)
	local function refreshFov()
		local camera = workspace.CurrentCamera
		local value = camera and camera.FieldOfView or initialFov
		local ratio = math.clamp((value-50)/70,0,1)
		fovValue.Text = math.round(value) .. " deg"
		fovFill.Size,fovKnob.Position = UDim2.fromScale(ratio,1),UDim2.fromScale(ratio,.5)
	end
	local fovPointer
	local function moveFov(input)
		local camera = workspace.CurrentCamera
		if not camera or fovHit.AbsoluteSize.X<=0 then return end
		if not cameraChanged or camera ~= initialCamera then initialCamera,initialFov = camera,camera.FieldOfView end
		cameraChanged = true
		camera.FieldOfView = math.round(50+70*math.clamp((input.Position.X-fovHit.AbsolutePosition.X)/fovHit.AbsoluteSize.X,0,1))
		preferredFov=camera.FieldOfView
		refreshFov()
	end
	connect(fovHit.InputBegan,function(input)
		if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
			fovPointer=input;personal.ScrollingEnabled=false;moveFov(input)
		end
	end)
	connect(UserInputService.InputChanged,function(input)
		if fovPointer and (input==fovPointer or (fovPointer.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement)) then moveFov(input) end
	end)
	local function endFov() fovPointer=nil;personal.ScrollingEnabled=true end
	connect(UserInputService.InputEnded,function(input) if input==fovPointer then endFov() end end)
	connect(UserInputService.WindowFocusReleased,endFov)
	connect(workspace:GetPropertyChangedSignal("CurrentCamera"),refreshFov)
	local restoreCamera = button(card(personal,"RestoreCamera",32,6),"Restaurer le champ de vision")
	connect(restoreCamera.Activated,function()
		if cameraChanged and initialCamera then initialCamera.FieldOfView=initialFov end
		cameraChanged=false;preferredFov=initialFov;refreshFov()
	end)
	refreshFov()
	Config.bind("personal.fov",function() return math.clamp(preferredFov,50,120) end,function(value)
		local camera=workspace.CurrentCamera;assert(camera,"Camera unavailable")
		if not cameraChanged or camera~=initialCamera then initialCamera,initialFov=camera,camera.FieldOfView end
		camera.FieldOfView=Config.number(value,50,120);preferredFov=camera.FieldOfView;cameraChanged=true;refreshFov()
	end)
	section(personal,"AFFICHAGE",7)
	local crossCard = card(personal,"CenterCrosshair",36,8)
	local crossLabel = label(crossCard,"Reticule central",12)
	crossLabel.Position,crossLabel.Size = UDim2.fromOffset(14,0),UDim2.new(1,-80,1,0)
	local crossToggle = Instance.new("TextButton")
	crossToggle.Size,crossToggle.AnchorPoint,crossToggle.Position = UDim2.fromOffset(44,22),Vector2.new(1,.5),UDim2.new(1,-12,.5,0)
	crossToggle.Text,crossToggle.AutoButtonColor,crossToggle.Parent = "",false,crossCard
	corner(crossToggle,11)
	local crossBorder,crossKnob = stroke(crossToggle,Theme.BorderHi,1),makeKnob(crossToggle)
	local crosshair = Instance.new("Frame")
	crosshair.Name,crosshair.Size,crosshair.AnchorPoint,crosshair.Position = "PersonalCrosshair",UDim2.fromOffset(18,18),Vector2.new(.5,.5),UDim2.fromScale(.5,.5)
	crosshair.BackgroundTransparency,crosshair.Visible,crosshair.Parent = 1,false,gui
	-- Shared renderer for the screen reticle and the settings preview.
	local crossSettings = {length=9,thickness=2,gap=0,opacity=100,style="Cross",color=ACCENT}
	local function makeReticle(parent)
		local parts = {}
		for _, name in ipairs({"Left","Right","Top","Bottom","Dot"}) do
			local part = Instance.new("Frame")
			part.Name,part.BorderSizePixel = name,0
			part.AnchorPoint = Vector2.new(.5,.5)
			part:SetAttribute("UserColor",true)
			part.Parent = parent
			if name=="Dot" then corner(part,100) end
			parts[name] = part
		end
		return parts
	end
	local screenParts = makeReticle(crosshair)
	local customize = button(card(personal,"CustomizeCrosshair",36,9),"Personnaliser le reticule  >")
	local editor = card(personal,"CrosshairEditor",460,10)
	editor.Visible = false
	local preview = Instance.new("Frame")
	preview.Name,preview.Size,preview.Position = "CrosshairPreview",UDim2.new(1,-24,0,72),UDim2.fromOffset(12,10)
	preview.BackgroundColor3,preview.BorderSizePixel,preview.Parent = Theme.Background,0,editor
	corner(preview,8)
	local previewLabel = label(preview,"Apercu",10,Theme.SubText)
	previewLabel.Position,previewLabel.Size = UDim2.fromOffset(8,5),UDim2.fromOffset(64,16)
	local previewParts = makeReticle(preview)
	local controls = {}
	local styleButton,updateCrossColor
	local function refreshCrosshair()
		local length,thickness,gap = crossSettings.length,crossSettings.thickness,crossSettings.gap
		local offset = gap + length/2
		for _, parts in ipairs({screenParts,previewParts}) do
			for name,part in pairs(parts) do
				local dot = name=="Dot"
				local horizontal = name=="Left" or name=="Right"
				part.Size = dot and UDim2.fromOffset(thickness,thickness)
					or (horizontal and UDim2.fromOffset(length,thickness) or UDim2.fromOffset(thickness,length))
				local x = name=="Left" and -offset or (name=="Right" and offset or 0)
				local y = name=="Top" and -offset or (name=="Bottom" and offset or 0)
				part.Position = UDim2.new(.5,x,.5,y)
				part.BackgroundColor3 = crossSettings.color
				part.BackgroundTransparency = 1-crossSettings.opacity/100
				part.Visible = dot == (crossSettings.style=="Dot")
			end
		end
		for key,field in pairs(controls) do field.Text=tostring(crossSettings[key]) end
		if styleButton then styleButton.Text=crossSettings.style=="Dot" and "Point" or "Croix" end
	end
	local function numericCrossControl(key,title,y,low,high,step)
		local row = Instance.new("Frame")
		row.Name,row.Position,row.Size = "Crosshair_"..key,UDim2.fromOffset(12,y),UDim2.new(1,-24,0,32)
		row.BackgroundTransparency,row.Parent = 1,editor
		local caption = label(row,title,11)
		caption.Size = UDim2.new(1,-130,1,0)
		local field = Instance.new("TextBox")
		field.Name,field.Size,field.Position = "Value",UDim2.fromOffset(52,28),UDim2.new(1,-88,0,2)
		field.BackgroundColor3,field.BorderSizePixel = Theme.Background,0
		field.Font,field.TextSize,field.TextColor3 = Enum.Font.GothamMedium,12,Theme.Text
		field.ClearTextOnFocus,field.Parent = false,row
		field:SetAttribute("UserText",true)
		corner(field,6)
		controls[key] = field
		local function setValue(value)
			crossSettings[key] = math.round(Config.number(value,low,high))
			refreshCrosshair()
		end
		for _, delta in ipairs({-step,step}) do
			local change = Instance.new("TextButton")
			change.Name = delta<0 and "Decrease" or "Increase"
			change.Size,change.Position = UDim2.fromOffset(28,28),UDim2.new(1,delta<0 and -120 or -28,0,2)
			change.Text,change.Font,change.TextSize = delta<0 and "-" or "+",Enum.Font.GothamMedium,16
			change.BackgroundColor3,change.TextColor3,change.BorderSizePixel = Theme.ButtonHi,Theme.Text,0
			change.Parent = row
			corner(change,6)
			connect(change.Activated,function() setValue(crossSettings[key]+delta) end)
		end
		connect(field.FocusLost,function()
			local value = tonumber(field.Text)
			if value and value==value and math.abs(value)<math.huge then setValue(value) else refreshCrosshair() end
		end)
		Config.bind("personal.crosshair."..key,function() return crossSettings[key] end,setValue)
	end
	numericCrossControl("length","Longueur des branches (px)",92,2,30,1)
	numericCrossControl("thickness","Epaisseur / taille du point (px)",132,1,8,1)
	numericCrossControl("gap","Ecart au centre (px)",172,0,20,1)
	numericCrossControl("opacity","Opacite (%)",212,10,100,5)
	local styleLabel = label(editor,"Forme du reticule",11)
	styleLabel.Position,styleLabel.Size = UDim2.fromOffset(12,254),UDim2.new(1,-124,0,28)
	styleButton = Instance.new("TextButton")
	styleButton.Name,styleButton.Position,styleButton.Size = "CrosshairStyle",UDim2.new(1,-112,0,254),UDim2.fromOffset(100,28)
	styleButton.BackgroundColor3,styleButton.TextColor3,styleButton.BorderSizePixel = Theme.Background,Theme.Text,0
	styleButton.Font,styleButton.TextSize,styleButton.Parent = Enum.Font.GothamMedium,12,editor
	corner(styleButton,6)
	connect(styleButton.Activated,function()
		crossSettings.style=crossSettings.style=="Cross" and "Dot" or "Cross"
		refreshCrosshair()
	end)
	Config.bind("personal.crosshair.style",function() return crossSettings.style end,function(value)
		crossSettings.style=Config.choice(value,{"Cross","Dot"});refreshCrosshair()
	end)
	local colorLabel = label(editor,"Couleur du reticule",11)
	colorLabel.Position,colorLabel.Size = UDim2.fromOffset(12,294),UDim2.new(1,-24,0,20)
	updateCrossColor = makeColorPicker(editor,320,crossSettings.color,function(color)
		crossSettings.color=color;refreshCrosshair()
	end,80)
	Config.bind("personal.crosshair.color",function() return Config.rgb(crossSettings.color) end,function(value)
		updateCrossColor(Config.color(value))
	end)
	local resetCross = Instance.new("TextButton")
	resetCross.Name,resetCross.Position,resetCross.Size = "ResetCrosshair",UDim2.fromOffset(12,418),UDim2.new(1,-24,0,30)
	resetCross.Text,resetCross.Font,resetCross.TextSize = "Reinitialiser le reticule",Enum.Font.GothamMedium,11
	resetCross.BackgroundColor3,resetCross.TextColor3,resetCross.BorderSizePixel = Theme.Background,Theme.Text,0
	resetCross.Parent = editor
	corner(resetCross,6)
	connect(resetCross.Activated,function()
		crossSettings.length,crossSettings.thickness,crossSettings.gap,crossSettings.opacity = 9,2,0,100
		crossSettings.style="Cross"
		updateCrossColor(ACCENT)
		refreshCrosshair()
	end)
	connect(customize.Activated,function() editor.Visible=not editor.Visible end)
	refreshCrosshair()
	setSwitch(crossToggle,crossKnob,crossBorder,false)
	connect(crossToggle.Activated,function()
		crosshair.Visible=not crosshair.Visible
		setSwitch(crossToggle,crossKnob,crossBorder,crosshair.Visible)
	end)
	Config.bind("personal.crosshair",function() return crosshair.Visible end,function(value) crosshair.Visible=Config.boolean(value);setSwitch(crossToggle,crossKnob,crossBorder,crosshair.Visible) end)
	do
		-- One movement controller owns its constraints and restores the humanoid.
		local mode,speed = "Off",50
		local flight = nil
		local toggles = {}
		local upHeld,downHeld = false,false
		section(personal,"DEPLACEMENT",11)
		local function movementToggle(name,title,order)
			local row = card(personal,name,36,order)
			local caption = label(row,title,12)
			caption.Position,caption.Size = UDim2.fromOffset(14,0),UDim2.new(1,-80,1,0)
			local toggle = Instance.new("TextButton")
			toggle.Size,toggle.AnchorPoint,toggle.Position = UDim2.fromOffset(44,22),Vector2.new(1,.5),UDim2.new(1,-12,.5,0)
			toggle.Text,toggle.AutoButtonColor,toggle.Parent = "",false,row
			corner(toggle,11)
			local border,knob = stroke(toggle,Theme.BorderHi,1),makeKnob(toggle)
			toggles[name] = {button=toggle,border=border,knob=knob}
			return toggle
		end
		local flyToggle = movementToggle("Fly","Fly - Voler",12)
		local floatToggle = movementToggle("Float","Float - Rester suspendu",13)
		local speedRow = card(personal,"FlySpeed",38,14)
		local speedLabel = label(speedRow,"Vitesse de vol (10 - 150)",11)
		speedLabel.Position,speedLabel.Size = UDim2.fromOffset(14,0),UDim2.new(1,-90,1,0)
		local speedBox = Instance.new("TextBox")
		speedBox.Name,speedBox.Position,speedBox.Size = "FlightSpeedValue",UDim2.new(1,-72,0,5),UDim2.fromOffset(60,28)
		speedBox.BackgroundColor3,speedBox.TextColor3,speedBox.BorderSizePixel = Theme.Background,Theme.Text,0
		speedBox.Font,speedBox.TextSize,speedBox.ClearTextOnFocus = Enum.Font.GothamMedium,12,false
		speedBox.Text,speedBox.Parent = tostring(speed),speedRow
		speedBox:SetAttribute("UserText",true)
		corner(speedBox,6)
		local hint = label(personal,"Vol : ZQSD / WASD, Espace = monter, Ctrl = descendre.",10,Theme.SubText)
		hint.Size,hint.LayoutOrder,hint.TextWrapped = UDim2.new(1,0,0,34),15,true
		local verticalRow = card(personal,"FlyVerticalControls",34,16)
		local function verticalButton(text,x)
			local b = Instance.new("TextButton")
			b.Text,b.Position,b.Size = text,UDim2.new(x,4,0,3),UDim2.new(.5,-8,1,-6)
			b.BackgroundColor3,b.TextColor3,b.BorderSizePixel = Theme.Background,Theme.Text,0
			b.Font,b.TextSize,b.Parent = Enum.Font.GothamMedium,11,verticalRow
			corner(b,6)
			return b
		end
		local upButton,downButton = verticalButton("Monter",0),verticalButton("Descendre",.5)
		local heldInputs = {}
		local function refreshMovement()
			for name,entry in pairs(toggles) do
				setSwitch(entry.button,entry.knob,entry.border,mode==name)
			end
			verticalRow.Visible = mode=="Fly"
		end
		local function releaseInputs()
			upHeld,downHeld = false,false
			table.clear(heldInputs)
		end
		local function stopMovement()
			local old = flight
			flight,mode = nil,"Off"
			releaseInputs()
			if old then
				for _,item in ipairs(old.objects) do item:Destroy() end
				if old.humanoid.Parent then
					old.humanoid.AutoRotate = old.autoRotate
					old.humanoid.PlatformStand = old.platformStand
				end
				if old.root.Parent then
					old.root.AssemblyLinearVelocity = Vector3.zero
					old.root.AssemblyAngularVelocity = Vector3.zero
				end
			end
			refreshMovement()
		end
		personalControls.stopMovement = stopMovement
		local function setMovement(nextMode)
			Config.choice(nextMode,{"Off","Fly","Float"})
			if nextMode==mode then return end
			stopMovement()
			if nextMode=="Off" or unloaded then return end
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not humanoid or humanoid.Health<=0 or not root then return end
			if freecamActive then setFreecam(false) end
			if root.Anchored then return end
			local state = {root=root,humanoid=humanoid,objects={},autoRotate=humanoid.AutoRotate,platformStand=humanoid.PlatformStand}
			local function own(class,name)
				local item = Instance.new(class)
				item.Name = name
				table.insert(state.objects,item)
				return item
			end
			flight,mode = state,nextMode
			local ok = pcall(function()
				local attachment = own("Attachment","TiagoMovementAttachment")
				attachment.Parent = root
				if nextMode=="Fly" then
					local facing = own("AlignOrientation","TiagoFlightOrientation")
					facing.Mode,facing.Attachment0 = Enum.OrientationAlignmentMode.OneAttachment,attachment
					facing.MaxTorque,facing.Responsiveness = math.huge,25
					facing.CFrame,facing.Parent = root.CFrame,root
					state.facing = facing
					local velocity = own("LinearVelocity","TiagoFlightVelocity")
					velocity.Attachment0,velocity.RelativeTo = attachment,Enum.ActuatorRelativeTo.World
					velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
					velocity.MaxForce,velocity.VectorVelocity = math.huge,Vector3.zero
					velocity.Parent,state.velocity = root,velocity
				else
					-- Cancel vertical velocity without pulling toward a position.
					-- Horizontal movement and the normal character posture remain free.
					local hover = own("LinearVelocity","TiagoFloatVelocity")
					hover.Attachment0,hover.RelativeTo = attachment,Enum.ActuatorRelativeTo.World
					hover.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
					hover.LineDirection,hover.LineVelocity,hover.MaxForce = Vector3.yAxis,0,math.huge
					hover.Parent = root
				end
				if nextMode=="Fly" then humanoid.AutoRotate,humanoid.PlatformStand = false,true end
				root.AssemblyLinearVelocity,root.AssemblyAngularVelocity = Vector3.zero,Vector3.zero
			end)
			if not ok then stopMovement() else refreshMovement() end
		end
		connect(flyToggle.Activated,function() setMovement(mode=="Fly" and "Off" or "Fly") end)
		connect(floatToggle.Activated,function() setMovement(mode=="Float" and "Off" or "Float") end)
		personalControls.toggleFly=function() setMovement(mode=="Fly" and "Off" or "Fly") end
		local bindRow=card(personal,"FlyKeybind",38,17)
		local bindLabel=label(bindRow,"Raccourci Fly",11)
		bindLabel.Position,bindLabel.Size=UDim2.fromOffset(14,0),UDim2.new(1,-130,1,0)
		local bindButton=Instance.new("TextButton")
		bindButton.Size,bindButton.Position=UDim2.fromOffset(108,28),UDim2.new(1,-120,0,5)
		bindButton.BackgroundColor3,bindButton.TextColor3,bindButton.BorderSizePixel=Theme.Background,Theme.Text,0
		bindButton.Font,bindButton.TextSize,bindButton.Parent=Enum.Font.GothamMedium,11,bindRow
		bindButton:SetAttribute("UserText",true);corner(bindButton,6)
		personalControls.finishFlyBind=function() bindButton.Text=personalControls.flyKey.Name end
		connect(bindButton.Activated,function()
			if listeningTarget then return end
			listeningTarget="fly";bindButton.Text="Touche / Echap"
		end)
		Config.bind("personal.movement.bind",function() return personalControls.flyKey.Name end,function(value)
			assert(type(value)=="string","Key expected")
			local key=Enum.KeyCode[value]
			assert(key and key~=Enum.KeyCode.Unknown and key~=Enum.KeyCode.Escape and key~=toggleKey and key~=freecamKey,"Invalid or conflicting key")
			personalControls.flyKey=key;personalControls.finishFlyBind()
		end)
		personalControls.finishFlyBind()
		local function bindVertical(b,direction)
			connect(b.InputBegan,function(input)
				if mode~="Fly" then return end
				if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
					heldInputs[input]=direction
					if direction==1 then upHeld=true else downHeld=true end
				end
			end)
		end
		bindVertical(upButton,1);bindVertical(downButton,-1)
		connect(UserInputService.InputEnded,function(input)
			heldInputs[input]=nil
			upHeld,downHeld = false,false
			for _,direction in pairs(heldInputs) do
				if direction==1 then upHeld=true else downHeld=true end
			end
		end)
		connect(UserInputService.WindowFocusReleased,stopMovement)
		connect(player.CharacterRemoving,stopMovement)
		connect(RunService.Heartbeat,function()
			local state = flight
			if not state then return end
			if unloaded or freecamActive or not state.root.Parent or not state.humanoid.Parent
				or state.humanoid.Health<=0 or state.root.Anchored then stopMovement();return end
			if mode~="Fly" then return end
			local camera = workspace.CurrentCamera
			local direction = Vector3.zero
			if camera and not listeningTarget and not UserInputService:GetFocusedTextBox() then
				local function key(code) return UserInputService:IsKeyDown(code) end
				local forward = (key(Enum.KeyCode.W) or key(Enum.KeyCode.Z)) and 1 or 0
				local backward = key(Enum.KeyCode.S) and 1 or 0
				local right = key(Enum.KeyCode.D) and 1 or 0
				local left = (key(Enum.KeyCode.A) or key(Enum.KeyCode.Q)) and 1 or 0
				local up = (key(Enum.KeyCode.Space) or upHeld) and 1 or 0
				local down = (key(Enum.KeyCode.LeftControl) or key(Enum.KeyCode.RightControl) or downHeld) and 1 or 0
				direction = camera.CFrame.LookVector*(forward-backward)+camera.CFrame.RightVector*(right-left)+Vector3.yAxis*(up-down)
				if UserInputService.TouchEnabled and forward==0 and backward==0 and right==0 and left==0 then
					direction = state.humanoid.MoveDirection+Vector3.yAxis*(up-down)
				end
				state.facing.CFrame = camera.CFrame.Rotation
			end
			if direction.Magnitude>1 then direction=direction.Unit end
			state.velocity.VectorVelocity = direction*speed
		end)
		local function setSpeed(value)
			speed=math.round(Config.number(value,10,150));speedBox.Text=tostring(speed)
		end
		connect(speedBox.FocusLost,function()
			local value=tonumber(speedBox.Text)
			if value and value==value and math.abs(value)<math.huge then setSpeed(value) else speedBox.Text=tostring(speed) end
		end)
		Config.bind("personal.movement.speed",function() return speed end,setSpeed)
		Config.bind("personal.movement.mode",function() return mode end,setMovement,20)
		connect(gui.Destroying,stopMovement)
		refreshMovement()
	end
	do
		local settings={walk=16,height=7.2,walkOn=false,jumpOn=false,infinite=false}
		local saved=nil
		local fields,buttons={},{}
		section(personal,"VITESSE ET SAUT",18)
		local function restoreSaved()
			if saved and saved.humanoid.Parent then
				local h=saved.humanoid
				if saved.walkApplied then h.WalkSpeed=saved.walk end
				if saved.jumpApplied then h.UseJumpPower=saved.powerMode;h.JumpPower=saved.power;h.JumpHeight=saved.height end
			end
			saved=nil
		end
		local function applyModifiers()
			if unloaded then return end
			local character=player.Character
			local h=character and character:FindFirstChildOfClass("Humanoid")
			if saved and saved.humanoid~=h then restoreSaved() end
			if h and h.Health>0 and not freecamActive then
				if not saved then saved={humanoid=h,walk=h.WalkSpeed,powerMode=h.UseJumpPower,power=h.JumpPower,height=h.JumpHeight} end
				if settings.walkOn then
					if not saved.walkApplied then saved.walk=h.WalkSpeed end
					h.WalkSpeed=settings.walk;saved.walkApplied=true
				elseif saved.walkApplied then h.WalkSpeed=saved.walk;saved.walkApplied=false end
				if settings.jumpOn then
					if not saved.jumpApplied then saved.powerMode=h.UseJumpPower;saved.power=h.JumpPower;saved.height=h.JumpHeight end
					h.UseJumpPower=false;h.JumpHeight=settings.height;saved.jumpApplied=true
				elseif saved.jumpApplied then
					h.UseJumpPower=saved.powerMode;h.JumpPower=saved.power;h.JumpHeight=saved.height;saved.jumpApplied=false
				end
			end
			for key,field in pairs(fields) do field.Text=tostring(settings[key]) end
			for key,b in pairs(buttons) do b.Text=settings[key] and "ON" or "OFF" end
			if Config.refreshCharacterSliders then Config.refreshCharacterSliders() end
		end
		local function optionToggle(key,title,order)
			local row=card(personal,"Character_"..key,36,order)
			local caption=label(row,title,11)
			caption.Position,caption.Size=UDim2.fromOffset(14,0),UDim2.new(1,-92,1,0)
			local b=Instance.new("TextButton")
			b.Size,b.Position=UDim2.fromOffset(60,26),UDim2.new(1,-72,0,5)
			b.BackgroundColor3,b.TextColor3,b.BorderSizePixel=Theme.Background,Theme.Text,0
			b.Font,b.TextSize,b.Parent=Enum.Font.GothamMedium,11,row
			b:SetAttribute("UserText",true);corner(b,6);buttons[key]=b
			connect(b.Activated,function() settings[key]=not settings[key];applyModifiers() end)
			Config.bind("personal.character."..key,function() return settings[key] end,function(value) settings[key]=Config.boolean(value);applyModifiers() end,15)
		end
		local function numberOption(key,title,low,high,order)
			local row=card(personal,"Character_"..key,38,order)
			local caption=label(row,title,11)
			caption.Position,caption.Size=UDim2.fromOffset(14,0),UDim2.new(1,-100,1,0)
			local field=Instance.new("TextBox")
			field.Position,field.Size=UDim2.new(1,-84,0,5),UDim2.fromOffset(72,28)
			field.BackgroundColor3,field.TextColor3,field.BorderSizePixel=Theme.Background,Theme.Text,0
			field.Font,field.TextSize,field.ClearTextOnFocus=Enum.Font.GothamMedium,12,false
			field.Parent=row;field:SetAttribute("UserText",true);corner(field,6);fields[key]=field
			local function set(value) settings[key]=math.round(Config.number(value,low,high)*10)/10;applyModifiers() end
			connect(field.FocusLost,function()
				local value=tonumber(field.Text)
				if value and value==value and math.abs(value)<math.huge then set(value) else applyModifiers() end
			end)
			Config.bind("personal.character."..key,function() return settings[key] end,set)
		end
		optionToggle("walkOn","Modifier la vitesse de marche",19)
		numberOption("walk","Vitesse de marche (0 - 150)",0,150,20)
		optionToggle("jumpOn","Modifier la hauteur du saut",21)
		numberOption("height","Hauteur du saut (1 - 100)",1,100,22)
		optionToggle("infinite","Infinite Jump",23)
		local reset=button(card(personal,"ResetCharacterMovement",34,24),"Restaurer vitesse et saut")
		personalControls.restoreModifiers=function()
			settings.walkOn,settings.jumpOn,settings.infinite=false,false,false
			restoreSaved();applyModifiers()
		end
		connect(reset.Activated,personalControls.restoreModifiers)
		connect(player.CharacterRemoving,restoreSaved)
		connect(player.CharacterAdded,function(character)
			task.spawn(function()
				character:WaitForChild("Humanoid",10)
				if not unloaded and player.Character==character then applyModifiers() end
			end)
		end)
		local wasFreecam=freecamActive
		connect(RunService.Heartbeat,function()
			if wasFreecam~=freecamActive then wasFreecam=freecamActive;if not freecamActive then applyModifiers() end end
		end)
		local lastJump=-math.huge
		connect(UserInputService.JumpRequest,function()
			if not settings.infinite or unloaded or freecamActive or listeningTarget or UserInputService:GetFocusedTextBox() then return end
			if os.clock()-lastJump<.15 then return end
			local character=player.Character
			local h=character and character:FindFirstChildOfClass("Humanoid")
			local root=character and character:FindFirstChild("HumanoidRootPart")
			if not h or h.Health<=0 or h.Sit or h.PlatformStand or not root or root.Anchored then return end
			lastJump=os.clock()
			local launch=h.UseJumpPower and h.JumpPower or math.sqrt(2*math.max(workspace.Gravity,0)*h.JumpHeight)
			h:ChangeState(Enum.HumanoidStateType.Jumping)
			local velocity=root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity=Vector3.new(velocity.X,math.max(velocity.Y,launch),velocity.Z)
		end)
		connect(gui.Destroying,restoreSaved)
		applyModifiers()
	end
	do
		-- Filter the long personal page without losing per-control visibility.
		local records,painting={},false
		local selected="Personnage"
		for _,row in ipairs(personal:GetChildren()) do
			if row:IsA("GuiObject") and row.LayoutOrder>0 then
				local order=row.LayoutOrder
				local category=row:GetAttribute("PersonalCategory") or ((row.Name:find("^Character_") or row.Name=="ResetCharacterMovement" or order==18) and "Mouvement" or order<=2 and "Personnage" or (order<=6 and "Camera" or (order<=10 and "Affichage" or "Mouvement")))
				records[row]={visible=row.Visible,category=category};row:SetAttribute("PersonalCategory",category);row.LayoutOrder=order+2
			end
		end
		local filters=card(personal,"PersonalFilters",36,1)
		local buttons={}
		local function matches(record) return selected==record.category end
		local function apply()
			painting=true
			for row,record in pairs(records) do row.Visible=matches(record) and record.visible end
			painting=false
			for name,b in pairs(buttons) do b.TextColor3=name==selected and Theme.Text or Theme.SubText end
		end
		for row,record in pairs(records) do
			connect(row:GetPropertyChangedSignal("Visible"),function()
				if painting or row.Visible==(matches(record) and record.visible) then return end
				record.visible=row.Visible
				if not matches(record) and row.Visible then painting=true;row.Visible=false;painting=false end
			end)
		end
		for index,name in ipairs({"Personnage","Mouvement","Camera","Affichage"}) do
			local b=Instance.new("TextButton")
			b.Text,b.Size,b.Position=name=="Camera" and "Caméra" or name,UDim2.new(.25,0,1,0),UDim2.new((index-1)*.25,0,0,0)
			b.BackgroundTransparency,b.Font,b.TextSize,b.Parent=1,Enum.Font.GothamMedium,10,filters
			buttons[name]=b
			connect(b.Activated,function() selected=name;personal.CanvasPosition=Vector2.zero;apply() end)
		end
		Config.showAllPersonal=function() selected="Personnage";apply() end
		Config.revealPersonalRow=function(row)
			local member=row
			while member and not records[member] do member=member.Parent end
			local record=member and records[member]
			if record then selected=record.category;personal.CanvasPosition=Vector2.zero;apply() end
		end
		Config.setPersonalSection=function(category) selected=buttons[category] and category or "Personnage";personal.CanvasPosition=Vector2.zero;apply() end
		Config.setPersonalRowVisible=function(row,visible)
			local record=records[row]
			if record then record.visible=visible;apply() else row.Visible=visible end
		end
		Config.registerPersonalRow=function(row,category)
			row:SetAttribute("PersonalCategory",category)
			local record={visible=true,category=category};records[row]=record
			connect(row:GetPropertyChangedSignal("Visible"),function()
				if painting or row.Visible==(matches(record) and record.visible) then return end
				record.visible=row.Visible
				if not matches(record) and row.Visible then painting=true;row.Visible=false;painting=false end
			end)
			apply()
		end
		apply()
	end
	personalCleanup=function()
		personalControls.stopMovement()
		personalControls.restoreModifiers()
		crosshair.Visible=false
		if cameraChanged and initialCamera then initialCamera.FieldOfView=initialFov end
		cameraChanged=false
	end
	connect(gui.Destroying,personalCleanup)

	end

	do
	-- Sky presets from the supplied selector, integrated with reversible lighting changes.
	local Lighting=game:GetService("Lighting")
	local presets={
		{Name="Montagne Jap",ClockTime=14,Brightness=2,Ambient=Color3.fromRGB(150,150,160),OutdoorAmbient=Color3.fromRGB(200,200,210),Preview="rbxassetid://139156344241065",Textures={"rbxassetid://122076196453002","rbxassetid://129469057577973","rbxassetid://139156344241065","rbxassetid://122849389458893","rbxassetid://92579064446840","rbxassetid://96364407339806"}},
		{Name="Ciel de la foret runique",ClockTime=16,Brightness=2,Ambient=Color3.fromRGB(100,150,180),OutdoorAmbient=Color3.fromRGB(150,180,200),Preview="rbxassetid://93852950520084",Textures={"rbxassetid://73287257796967","rbxassetid://95571517151564","rbxassetid://93852950520084","rbxassetid://73675662307776","rbxassetid://111303043418465","rbxassetid://84372379620971"}},
		{Name="Ciel Rose",ClockTime=14.5,Brightness=2,Ambient=Color3.fromRGB(200,100,150),OutdoorAmbient=Color3.fromRGB(240,150,200),Preview="rbxassetid://12635312870",Textures={"rbxassetid://12635309703","rbxassetid://12635311686","rbxassetid://12635312870","rbxassetid://12635313718","rbxassetid://12635315817","rbxassetid://12635316856"}},
	}
	local worldList=listFor("World")
	heading(worldList,"Monde","Choisis un ciel et son ambiance.")
	local status=label(worldList,"Ciel d'origine",11,Theme.SubText)
	status.Size,status.LayoutOrder=UDim2.new(1,0,0,22),1
	local grid=Instance.new("Frame")
	grid.Size,grid.BackgroundTransparency,grid.LayoutOrder,grid.Parent=UDim2.new(1,0,0,math.ceil(#presets/2)*90-8),1,2,worldList
	local layout=Instance.new("UIGridLayout")
	layout.CellSize,layout.CellPadding=UDim2.new(.5,-4,0,82),UDim2.fromOffset(8,8)
	layout.SortOrder,layout.Parent=Enum.SortOrder.LayoutOrder,grid
	local selected,currentSky,originalLighting=nil,nil,nil
	local savedSkies,savedEffects,cards={},{},{}
	local properties={"ClockTime","Brightness","Ambient","OutdoorAmbient","FogStart","FogEnd"}
	local faces={"SkyboxBk","SkyboxDn","SkyboxFt","SkyboxLf","SkyboxRt","SkyboxUp"}
	local function stash(item)
		if item==currentSky then return end
		if item:IsA("Sky") then
			if not savedSkies[item] then savedSkies[item]=item.Parent end
			item.Parent=nil
		elseif item:IsA("ColorCorrectionEffect") or item:IsA("SunRaysEffect") then
			if savedEffects[item]==nil then savedEffects[item]=item.Enabled end
			item.Enabled=false
		end
	end
	local function updateSelection()
		for index,entry in ipairs(cards) do
			tween(entry.border,.15,{Color=index==selected and ACCENT or Theme.Border,Thickness=index==selected and 2 or 1})
		end
		status.Text=selected and presets[selected].Name or "Ciel d'origine"
	end
	local function apply(index)
		local data=presets[index]
		if not data then return end
		if not originalLighting then
			originalLighting={}
			for _,key in ipairs(properties) do originalLighting[key]=Lighting[key] end
		end
		selected=index
		for _,item in ipairs(Lighting:GetChildren()) do stash(item) end
		if not currentSky or currentSky.Parent~=Lighting then
			if currentSky then currentSky:Destroy() end
			currentSky=Instance.new("Sky")
			currentSky.Name="TiagoSelectedSky"
			currentSky.StarCount,currentSky.CelestialBodiesShown,currentSky.SunAngularSize=3000,true,0
			currentSky.Parent=Lighting
		end
		for face,key in ipairs(faces) do currentSky[key]=data.Textures[face] end
		Lighting.ClockTime,Lighting.Brightness=data.ClockTime,data.Brightness
		Lighting.Ambient,Lighting.OutdoorAmbient=data.Ambient,data.OutdoorAmbient
		Lighting.FogStart,Lighting.FogEnd=0,100000
		personalControls.worldLightingChanged()
	end
	local function restoreWorld()
		selected=nil
		if currentSky then currentSky:Destroy();currentSky=nil end
		for item,parent in pairs(savedSkies) do pcall(function() item.Parent=parent end) end
		for item,enabled in pairs(savedEffects) do pcall(function() item.Enabled=enabled end) end
		if originalLighting then
			for _,key in ipairs(properties) do Lighting[key]=originalLighting[key] end
		end
		originalLighting=nil
		table.clear(savedSkies);table.clear(savedEffects)
		personalControls.worldLightingChanged()
		if status.Parent then updateSelection() end
	end
	for index,data in ipairs(presets) do
		local tile=Instance.new("TextButton")
		tile.Name,tile.Text,tile.AutoButtonColor,tile.BackgroundColor3,tile.BorderSizePixel=data.Name,"",false,Theme.Button,0
		tile.LayoutOrder,tile.ClipsDescendants,tile.Parent=index,true,grid
		corner(tile,8)
		local border=stroke(tile,Theme.Border,1)
		local image=Instance.new("ImageLabel")
		image.Size,image.BackgroundTransparency,image.Image,image.ScaleType,image.Parent=UDim2.new(1,0,0,58),1,data.Preview,Enum.ScaleType.Crop,tile
		local name=label(tile,data.Name,10)
		name.Position,name.Size=UDim2.fromOffset(8,59),UDim2.new(1,-16,0,21)
		cards[index]={border=border}
		connect(tile.MouseEnter,function() tween(tile,.12,{BackgroundColor3=Theme.ButtonHi}) end)
		connect(tile.MouseLeave,function() tween(tile,.12,{BackgroundColor3=Theme.Button}) end)
		connect(tile.Activated,function()
			local ok=pcall(apply,index)
			if ok then updateSelection() else status.Text="Impossible d'appliquer ce ciel" end
		end)
	end
	local resetSky=button(card(worldList,"RestoreSky",34,3),"Restaurer le ciel d'origine")
	connect(resetSky.Activated,restoreWorld)
	connect(Lighting.ChildAdded,function(item)
		if selected and item~=currentSky then task.defer(function() if selected and item.Parent==Lighting then stash(item) end end) end
	end)
	local elapsed=0
	connect(RunService.Heartbeat,function(dt)
		if unloaded or not selected then return end
		elapsed+=dt
		if elapsed>=.5 then elapsed=0;pcall(apply,selected) end
	end)
	Config.bind("world.sky",function() return selected and presets[selected].Name or "" end,function(value)
		assert(type(value)=="string","Invalid sky")
		if value=="" then restoreWorld();return end
		for index,data in ipairs(presets) do if data.Name==value then apply(index);updateSelection();return end end
		error("Sky preset unavailable")
	end)
	worldCleanup=restoreWorld
	connect(gui.Destroying,worldCleanup)
	end

	do
	-- Utilities own only the collision and lighting state they change.
	local utilities=listFor("Utility")
	heading(utilities,"Utilitaires","Session, collisions et eclairage.")
	local state={antiAfk=false,noclip=false,fullbright=false}
	local switches={}
	local status=label(utilities,"",10,Theme.SubText)
	status.Name="UtilityStatus"
	status.Size,status.LayoutOrder,status.TextWrapped=UDim2.new(1,0,0,34),8,true
	status:SetAttribute("UserText",true)
	local collisionState=setmetatable({}, {__mode="k"})
	local descendantConnection=nil
	local lighting=game:GetService("Lighting")
	local lightProperties={"Brightness","ClockTime","Ambient","OutdoorAmbient","GlobalShadows","FogStart","FogEnd"}
	local lightSnapshot=nil
	local function refresh()
		for key,entry in pairs(switches) do setSwitch(entry.button,entry.knob,entry.border,state[key]) end
	end
	local function restoreCollisions()
		if descendantConnection then descendantConnection:Disconnect();descendantConnection=nil end
		for part,original in pairs(collisionState) do if part.Parent then part.CanCollide=original end end
		table.clear(collisionState)
	end
	local function track(part)
		if not part:IsA("BasePart") then return end
		if collisionState[part]==nil then collisionState[part]=part.CanCollide end
		part.CanCollide=false
	end
	local function attachCharacter(character)
		restoreCollisions()
		if not state.noclip or not character then return end
		for _,part in ipairs(character:GetDescendants()) do track(part) end
		descendantConnection=character.DescendantAdded:Connect(track)
	end
	local function applyLight()
		lighting.Brightness,lighting.ClockTime=2.5,14
		lighting.Ambient,lighting.OutdoorAmbient=Color3.fromRGB(210,210,210),Color3.fromRGB(210,210,210)
		lighting.GlobalShadows,lighting.FogStart,lighting.FogEnd=false,0,100000
	end
	local function captureLight()
		lightSnapshot={};for _,key in ipairs(lightProperties) do lightSnapshot[key]=lighting[key] end
	end
	personalControls.worldLightingChanged=function()
		if state.fullbright then
			for _,key in ipairs(lightProperties) do
				if key~="GlobalShadows" then lightSnapshot[key]=lighting[key] end
			end
			applyLight()
		end
	end
	local function setOption(key,value)
		value=Config.boolean(value)
		if state[key]==value then return end
		state[key]=value
		if key=="noclip" then attachCharacter(player.Character)
		elseif key=="fullbright" then
			if value then captureLight();applyLight()
			elseif lightSnapshot then
				for _,property in ipairs(lightProperties) do lighting[property]=lightSnapshot[property] end
				lightSnapshot=nil
			end
		end
		refresh()
	end
	for index,entry in ipairs({{"antiAfk","Anti-AFK"},{"noclip","Noclip"},{"fullbright","Fullbright"}}) do
		local key,title=entry[1],entry[2]
		local row=card(utilities,"Utility_"..key,42,index)
		local caption=label(row,title,12)
		caption.Position,caption.Size=UDim2.fromOffset(14,0),UDim2.new(1,-82,1,0)
		local b=Instance.new("TextButton")
		b.Size,b.Position,b.AnchorPoint=UDim2.fromOffset(44,22),UDim2.new(1,-12,.5,0),Vector2.new(1,.5)
		b.Text,b.AutoButtonColor,b.Parent="",false,row;corner(b,11)
		local border,knob=stroke(b,Theme.BorderHi,1),makeKnob(b)
		switches[key]={button=b,border=border,knob=knob}
		connect(b.Activated,function() setOption(key,not state[key]) end)
		Config.bind("utility."..key,function() return state[key] end,function(value) setOption(key,value) end,80)
	end
	connect(player.CharacterAdded,attachCharacter)
	connect(player.CharacterRemoving,restoreCollisions)
	connect(RunService.Stepped,function()
		if state.noclip and not unloaded then
			for part in pairs(collisionState) do if part.Parent and part.CanCollide then part.CanCollide=false end end
		end
	end)
	connect(player.Idled,function()
		if not state.antiAfk or unloaded then return end
		local ok=pcall(function()
			local virtual=game:GetService("VirtualUser")
			local camera=workspace.CurrentCamera
			virtual:CaptureController()
			virtual:Button2Down(Vector2.zero,camera and camera.CFrame or CFrame.new())
			task.delay(.1,function() pcall(function() virtual:Button2Up(Vector2.zero,camera and camera.CFrame or CFrame.new()) end) end)
		end)
		if not ok then state.antiAfk=false;refresh();status.Text="Anti-AFK indisponible dans cet environnement." end
	end)
	personalControls.cleanupUtilities=function()
		setOption("antiAfk",false);setOption("noclip",false);setOption("fullbright",false)
		restoreCollisions()
	end
	connect(gui.Destroying,personalControls.cleanupUtilities)
	refresh()
	end

	do
	-- Compact widget preferences and translucent surfaces.
	section(settings,"APPARENCE ET WIDGET",11)
	local metric=button(card(settings,"WidgetMetric",36,12),"Widget : Ping")
	local function setMetric(value)
		value=Config.choice(value,{"Ping","FPS"});gui:SetAttribute("MiniMetric",value)
		metric.Text="Widget : "..value
	end
	connect(metric.Activated,function() setMetric(gui:GetAttribute("MiniMetric")=="FPS" and "Ping" or "FPS") end)
	Config.bind("interface.widgetMetric",function() return gui:GetAttribute("MiniMetric") or "Ping" end,setMetric)
	gui:SetAttribute("GlassEnabled",true);gui:SetAttribute("GlassAmount",.16)
	local glassButton=button(card(settings,"GlassEnabled",36,13),"Style glassy : ON")
	local transparencySlider
	local function paint(object)
		local active=gui:GetAttribute("GlassEnabled")
		local value=active and (gui:GetAttribute("GlassAmount") or .16) or 0
		if object==main or object==mini or object:GetAttribute("GlassSurface") then object.BackgroundTransparency=value end
	end
	local function applyGlass()
		paint(main);paint(mini)
		for _,object in ipairs(main:GetDescendants()) do paint(object) end
		glassButton.Text=gui:GetAttribute("GlassEnabled") and "Style glassy : ON" or "Style glassy : OFF"
		if transparencySlider then transparencySlider.set((gui:GetAttribute("GlassAmount") or .16)*100,false) end
	end
	connect(glassButton.Activated,function() gui:SetAttribute("GlassEnabled",not gui:GetAttribute("GlassEnabled"));applyGlass() end)
	transparencySlider=slider(settings,"GlassAmount","Transparence du verre",0,40,16,14,function(value)
		gui:SetAttribute("GlassAmount",value/100);applyGlass()
	end)
	local motionSlider=slider(settings,"MotionSpeed","Vitesse des animations",50,150,100,19,function(value) Config.motionSpeed=value/100 end)
	Config.bind("interface.motionSpeed",function() return Config.motionSpeed end,function(value) Config.motionSpeed=Config.number(value,.5,1.5);motionSlider.set(Config.motionSpeed*100,false) end)
	Config.bind("interface.glass",function() return gui:GetAttribute("GlassEnabled") end,function(value) gui:SetAttribute("GlassEnabled",Config.boolean(value));applyGlass() end)
	Config.bind("interface.glassAmount",function() return gui:GetAttribute("GlassAmount") end,function(value) gui:SetAttribute("GlassAmount",Config.number(value,0,.4));applyGlass() end)
	local resetStyle=button(card(settings,"ResetInterfaceStyle",34,18),"Restaurer l'apparence du menu")
	connect(resetStyle.Activated,function()
		for key,value in pairs({["interface.theme"]=1,["interface.glass"]=true,["interface.glassAmount"]=.16,["interface.widgetMetric"]="Ping"}) do
			local binding=Config.bindings[key];if binding then binding.set(value) end
		end
	end)
	connect(main.DescendantAdded,function(object) task.defer(function() if object.Parent then paint(object) end end) end)
	connect(gui:GetAttributeChangedSignal("Theme"),function() task.defer(applyGlass) end)
	applyGlass()
	end

	do
	-- Local character VFX: reversible attachments, particles, beams and trails.
	local effects=listFor("Effects")
	heading(effects,"Effets du personnage","Effets locaux en jeu. Reduis le menu pour les voir.")
	local state={mode="Off",last="Aura",intensity=45,color=Color3.fromRGB(137,173,255),rainbow=false}
	local objects,beams,attachments,emitters,orbs,orbWelds={},{},{},{},{},{}
	local rootPart,outline,light,trail,carrier,fire,sparkles=nil,nil,nil,nil,nil,nil,nil
	local function clear()
		for _,object in ipairs(objects) do object:Destroy() end
		table.clear(objects);table.clear(beams);table.clear(attachments);table.clear(emitters);table.clear(orbs);table.clear(orbWelds)
		rootPart,outline,light,trail,carrier,fire,sparkles=nil,nil,nil,nil,nil,nil,nil
	end
	local function own(class,parent,name)
		local object=Instance.new(class);object.Name=name or "TiagoVisualEffect"
		if object:IsA("BasePart") then
			object.CanCollide,object.CanTouch,object.CanQuery,object.Massless=false,false,false,true
			object.Anchored=false
			object.Transparency=1;object:SetAttribute("TiagoFXCarrier",true)
		end
		object.Parent=parent
		table.insert(objects,object);return object
	end
	local tiles={}
	local status=label(effects,"",10,Theme.SubText)
	status.Size,status.LayoutOrder,status.TextWrapped=UDim2.new(1,0,0,34),2,true
	status:SetAttribute("UserText",true)
	local function refreshColor(color)
		for _,emitter in ipairs(emitters) do emitter.Color=ColorSequence.new(color) end
		for _,beam in ipairs(beams) do beam.Color=ColorSequence.new(color) end
		if trail then trail.Color=ColorSequence.new(color) end
		if outline then outline.FillColor,outline.OutlineColor=color,color end
		if light then light.Color=color end
		for _,orb in ipairs(orbs) do orb.Color=color end
		if fire then fire.Color,fire.SecondaryColor=color,color:Lerp(Color3.new(1,1,1),.35) end
		if sparkles then sparkles.SparkleColor=color end
	end
	local function refreshIntensity()
		local ratio=state.intensity/100
		for _,emitter in ipairs(emitters) do
			emitter.Enabled=ratio>0;emitter.Rate=math.round(55*ratio)
			emitter.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,.18+.40*ratio),NumberSequenceKeypoint.new(1,0)})
		end
		for _,beam in ipairs(beams) do beam.Enabled=ratio>0;beam.Width0=.025+.055*ratio;beam.Width1=beam.Width0 end
		if trail then trail.Enabled=ratio>0 end
		if light then light.Brightness=ratio*.7 end
		if outline then outline.Enabled=ratio>0;outline.FillTransparency=1-.18*ratio;outline.OutlineTransparency=1-.7*ratio end
		for _,orb in ipairs(orbs) do orb.Transparency=ratio==0 and 1 or .12;orb.Size=Vector3.new(1,1,1)*(.10+.10*ratio) end
		if fire then fire.Enabled=ratio>0;fire.Size=2+ratio*3;fire.Heat=2 end
		if sparkles then sparkles.Enabled=ratio>0 end
	end
	local function refreshTiles()
		for name,b in pairs(tiles) do b.TextColor3=state.mode==name and Theme.Text or Theme.SubText end
		status.Text=state.mode=="Off" and "Aucun effet actif." or (not rootPart and "Effet en attente du personnage." or (state.intensity==0 and "Intensite a 0 % : augmente le curseur pour voir l'effet." or ("Effet local : "..state.mode.."  /  "..state.intensity.." %")))
	end
	local function rebuild()
		clear()
		if state.mode=="Off" or unloaded then refreshTiles();return end
		local character=player.Character
		rootPart=character and character:FindFirstChild("HumanoidRootPart")
		if not rootPart then refreshTiles();return end
		local folder=own("Folder",workspace,"TiagoCharacterEffects_"..player.UserId)
		carrier=own("Part",folder,"TiagoFXCarrier")
		carrier.Size,carrier.CFrame,carrier.LocalTransparencyModifier=Vector3.new(3.8,4.4,3.8),rootPart.CFrame,0
		local carrierWeld=own("WeldConstraint",carrier)
		carrierWeld.Part0,carrierWeld.Part1=rootPart,carrier
		local center=own("Attachment",carrier,"TiagoFXCenter")
		outline=own("Highlight",folder)
		outline.Adornee,outline.DepthMode=character,Enum.HighlightDepthMode.Occluded
		light=own("PointLight",center);light.Range=8;light.Shadows=false
		local emitter=own("ParticleEmitter",carrier)
		emitter.Texture="rbxasset://textures/particles/sparkles_main.dds"
		emitter.Lifetime=NumberRange.new(.7,1.4);emitter.Speed=NumberRange.new(.4,1.8)
		emitter.SpreadAngle=Vector2.new(180,180);emitter.Rotation=NumberRange.new(0,360)
		emitter.RotSpeed=NumberRange.new(-35,35);emitter.LightEmission=.7
		emitter.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.2),NumberSequenceKeypoint.new(1,1)})
		emitter.Acceleration=Vector3.new(0,1,0);table.insert(emitters,emitter)
		pcall(function() emitter.Shape=Enum.ParticleEmitterShape.Sphere;emitter.ShapeStyle=Enum.ParticleEmitterShapeStyle.Surface end)
		for index=1,6 do
			local orb=own("Part",folder,"TiagoFXOrb")
			orb.Shape,orb.Material,orb.CFrame=Enum.PartType.Ball,Enum.Material.Neon,carrier.CFrame
			local weld=own("Weld",orb);weld.Part0,weld.Part1=carrier,orb
			local angle=index*math.pi/3
			weld.C0=CFrame.new(math.cos(angle)*1.9,math.sin(angle*2)*.7,math.sin(angle)*1.9)
			table.insert(orbs,orb);table.insert(orbWelds,weld)
		end
		if state.mode=="Fire" then fire=own("Fire",carrier)
		elseif state.mode=="Aura" or state.mode=="Galaxy" then sparkles=own("Sparkles",carrier) end
		if state.mode=="Fire" then
			emitter.Texture="rbxasset://textures/particles/fire_main.dds";emitter.Acceleration=Vector3.new(0,4,0)
		elseif state.mode=="Ghost" then
			emitter.Texture="rbxasset://textures/particles/smoke_main.dds";emitter.Speed=NumberRange.new(.1,.4)
		elseif state.mode=="Electric" or state.mode=="Galaxy" then
			for index=1,6 do
				local attachment=own("Attachment",carrier,"TiagoFXOrbit_"..index)
				table.insert(attachments,attachment)
			end
			for index=1,6 do
				local beam=own("Beam",folder)
				beam.Attachment0,beam.Attachment1=attachments[index],attachments[index%6+1]
				beam.FaceCamera,beam.Segments,beam.LightEmission=true,12,1
				beam.Transparency=NumberSequence.new(.18);table.insert(beams,beam)
			end
		end
		if state.mode=="Galaxy" or state.mode=="Aura" then
			local left=own("Attachment",carrier);left.Position=Vector3.new(-.7,.4,0)
			local right=own("Attachment",carrier);right.Position=Vector3.new(.7,.4,0)
			trail=own("Trail",folder);trail.Attachment0,trail.Attachment1=left,right
			trail.Lifetime,trail.MinLength,trail.FaceCamera=.45,.1,true
			trail.Transparency=NumberSequence.new(.35,1)
			trail.WidthScale=NumberSequence.new(.6,0)
		end
		refreshColor(state.color);refreshIntensity();refreshTiles()
		if state.intensity>0 then pcall(function() emitter:Emit(math.max(4,math.round(state.intensity*.12))) end) end
	end
	local function setMode(mode)
		state.mode=Config.choice(mode,{"Off","Aura","Electric","Galaxy","Ghost","Fire"})
		if mode~="Off" then state.last=mode end
		rebuild()
	end
	local choices=card(effects,"EffectChoices",98,1)
	for index,entry in ipairs({{"Off","Aucun"},{"Aura","Aura"},{"Electric","Electric"},{"Galaxy","Galaxy"},{"Ghost","Fantome"},{"Fire","Flammes"}}) do
		local mode,title=entry[1],entry[2]
		local cell=Instance.new("Frame")
		cell.Size,cell.Position,cell.BackgroundTransparency=UDim2.new(1/3,-8,0,38),UDim2.new((index-1)%3/3,4,0,7+math.floor((index-1)/3)*44),1
		cell.Parent=choices
		local b=button(cell,title);tiles[mode]=b
		connect(b.Activated,function() setMode(mode) end)
	end
	local intensity=slider(effects,"EffectIntensity","Intensite des effets",0,100,45,3,function(value)
		state.intensity=value;refreshIntensity();refreshTiles()
	end)
	local palette=card(effects,"EffectColor",112,4)
	local updateColor=makeColorPicker(palette,8,state.color,function(color) state.color=color;refreshColor(color) end,92)
	local rainbow=button(card(effects,"EffectRainbow",34,5),"Couleur animee : OFF")
	local function setRainbow(value) state.rainbow=Config.boolean(value);rainbow.Text=state.rainbow and "Couleur animee : ON" or "Couleur animee : OFF";if not value then refreshColor(state.color) end end
	connect(rainbow.Activated,function() setRainbow(not state.rainbow) end)
	local stop=button(card(effects,"StopCharacterEffects",34,6),"Arreter tous les effets")
	connect(stop.Activated,function() setMode("Off") end)
	local test=button(card(effects,"PreviewCharacterEffect",34,7),"Voir l'effet sur mon personnage")
	connect(test.Activated,function()
		if state.intensity==0 then state.intensity=45;intensity.set(45,false);refreshIntensity() end
		if state.mode=="Off" then setMode(state.last) else refreshTiles() end
		minimize()
	end)
	local elapsed=0
	connect(RunService.RenderStepped,function(dt)
		if not rootPart then return end
		if unloaded or not rootPart.Parent then clear();return end
		elapsed=elapsed+dt
		for index,attachment in ipairs(attachments) do
			local angle=elapsed*.8+index*math.pi/3
			attachment.Position=Vector3.new(math.cos(angle)*1.9,math.sin(angle*2)*.7,math.sin(angle)*1.9)
		end
		for index,weld in ipairs(orbWelds) do
			local angle=elapsed*.8+index*math.pi/3
			weld.C0=CFrame.new(math.cos(angle)*1.9,math.sin(angle*2)*.7,math.sin(angle)*1.9)
		end
		if state.rainbow then refreshColor(Color3.fromHSV((elapsed*.06)%1,.6,1)) end
	end)
	connect(player.CharacterRemoving,clear)
	connect(player.CharacterAdded,function(character)
		task.spawn(function() character:WaitForChild("HumanoidRootPart",10);if not unloaded and player.Character==character then rebuild() end end)
	end)
	connect(gui.Destroying,clear)
	Config.bind("fx.mode",function() return state.mode end,setMode,85)
	Config.bind("fx.enabled",function() return state.mode~="Off" end,function(value) value=Config.boolean(value);setMode(value and state.last or "Off") end,86)
	Config.bind("fx.intensity",function() return state.intensity end,function(value) state.intensity=math.round(Config.number(value,0,100));intensity.set(state.intensity,false);refreshIntensity();refreshTiles() end)
	Config.bind("fx.color",function() return Config.rgb(state.color) end,function(value) updateColor(Config.color(value)) end)
	Config.bind("fx.rainbow",function() return state.rainbow end,setRainbow)
	personalControls.stopEffects=function() state.mode="Off";clear();refreshTiles() end
	refreshTiles()
	end


	do
	-- Server actions are user initiated; no automatic teleport on load.
	local TeleportService=game:GetService("TeleportService")
	local HttpService=game:GetService("HttpService")
	local MarketplaceService=game:GetService("MarketplaceService")
	local list=listFor("Server")
	heading(list,"Serveur","Ton jeu, ta session et les serveurs disponibles.")
	local info=card(list,"GameInfo",78,1)
	local icon=Instance.new("ImageLabel")
	icon.Position,icon.Size=UDim2.fromOffset(10,10),UDim2.fromOffset(58,58)
	icon.BackgroundColor3,icon.BorderSizePixel,icon.Parent=Theme.Pill,0,info
	icon.Image="rbxthumb://type=GameIcon&id="..game.GameId.."&w=150&h=150"
	corner(icon,8)
	local gameName=label(info,game.Name,14)
	gameName.Position,gameName.Size=UDim2.fromOffset(80,13),UDim2.new(1,-94,0,24)
	gameName:SetAttribute("UserText",true)
	local population=label(info,"",11,Theme.SubText)
	population.Position,population.Size=UDim2.fromOffset(80,42),UDim2.new(1,-94,0,20)
	local function updateInfo()
		population.Text=string.format("%d / %d joueurs  /  Place %s",#Players:GetPlayers(),Players.MaxPlayers,tostring(game.PlaceId))
	end
	updateInfo()
	connect(Players.PlayerAdded,updateInfo)
	connect(Players.PlayerRemoving,function() task.defer(updateInfo) end)
	task.spawn(function()
		local ok,data=pcall(function() return MarketplaceService:GetProductInfo(game.PlaceId,Enum.InfoType.Asset) end)
		if ok and not unloaded and gameName.Parent then
			gameName.Text=data.Name or game.Name
			local asset=tonumber(data.IconImageAssetId)
			if asset and asset>0 then icon.Image="rbxassetid://"..asset end
		end
	end)
	section(list,"SESSION ACTUELLE",3)
	local idCard=card(list,"CurrentJobId",40,4)
	local currentId=Instance.new("TextBox")
	currentId.BackgroundTransparency,currentId.ClearTextOnFocus,currentId.TextEditable=1,false,false
	currentId.Position,currentId.Size=UDim2.fromOffset(12,0),UDim2.new(1,-24,1,0)
	currentId.Text,currentId.TextSize,currentId.Font,currentId.TextColor3=game.JobId~="" and game.JobId or "Job ID indisponible dans Studio",11,Enum.Font.Code,Theme.SubText
	currentId.TextXAlignment,currentId.Parent=Enum.TextXAlignment.Left,idCard
	local buttons={}
	local function action(name,text,order,callback)
		local b=button(card(list,name,34,order),text)
		table.insert(buttons,b)
		connect(b.Activated,callback)
		return b
	end
	local feedback=label(list,"",11,Theme.SubText)
	feedback.Size,feedback.LayoutOrder,feedback.TextWrapped=UDim2.new(1,0,0,38),2,true
	feedback.TextTruncate=Enum.TextTruncate.None
	local busy,sequence=false,0
	local serverAlive=true
	connect(gui.Destroying,function() serverAlive=false;sequence+=1 end)
	local function setBusy(value,message)
		busy=value
		if message then feedback.Text=message end
		for _,b in ipairs(buttons) do b.Interactable=not value; b.TextTransparency=value and .5 or 0 end
	end
	local function validJobId(value)
		return #value==36 and value:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$")~=nil
	end
	local function teleport(jobId)
		if unloaded or not serverAlive then return end
		if RunService:IsStudio() or game.JobId=="" then
			setBusy(false,"Teleportation disponible dans le jeu publie, hors Studio.");return
		end
		if not validJobId(jobId) then setBusy(false,"Job ID invalide.");return end
		sequence+=1
		local ticket=sequence
		setBusy(true,"Connexion au serveur...")
		local ok,message=pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId,jobId,player) end)
		if not ok then setBusy(false,"Connexion impossible : "..tostring(message));return end
		task.delay(15,function()
			if not unloaded and serverAlive and busy and sequence==ticket then setBusy(false,"Connexion non confirmee. Tu peux reessayer.") end
		end)
	end
	connect(TeleportService.TeleportInitFailed,function(who,_,message)
		if who==player and busy then sequence+=1;setBusy(false,"Teleportation echouee : "..tostring(message)) end
	end)
	action("Rejoin","Rejoin / rejoindre ce serveur",5,function() if not busy then teleport(game.JobId) end end)
	action("CopyJobId","Copier le Job ID",6,function()
		if busy then return end
		if game.JobId=="" then feedback.Text="Job ID indisponible dans Studio";return end
		local copy=setclipboard or toclipboard or (syn and syn.write_clipboard)
		if copy then
			local ok=pcall(copy,game.JobId)
			if ok then feedback.Text="Job ID copie.";return end
		end
		currentId:CaptureFocus();currentId.SelectionStart=1;currentId.CursorPosition=#currentId.Text+1
		feedback.Text="Job ID selectionne : utilise Ctrl+C."
	end)
	section(list,"CHANGER DE SERVEUR",7)
	local function httpJson(url)
		local req=(syn and syn.request) or (http and http.request) or http_request or request
		local text
		if req then
			local response=req({Url=url,Method="GET"})
			assert(response and response.Body,"Reponse HTTP vide")
			local statusCode=tonumber(response.StatusCode or response.Status)
			assert(not statusCode or (statusCode>=200 and statusCode<300),"HTTP "..tostring(statusCode))
			text=response.Body
		else
			local ok,value=pcall(function() return game:HttpGet(url) end)
			assert(ok,"Liste des serveurs indisponible : acces HTTP requis.")
			text=value
		end
		local data=HttpService:JSONDecode(text)
		assert(type(data)=="table" and type(data.data)=="table","Liste de serveurs invalide")
		return data
	end
	do
		-- Public server browser. Ping is reported by the API, never invented.
		section(list,"NAVIGATEUR DE SERVEURS",14)
		local browser=card(list,"ServerBrowser",492,15)
		local status=label(browser,"Actualise pour charger les serveurs publics.",10,Theme.SubText)
		status.Position,status.Size,status.TextWrapped=UDim2.fromOffset(12,8),UDim2.new(1,-24,0,32),true
		status.TextTruncate=Enum.TextTruncate.None
		status:SetAttribute("UserText",true)
		local function control(text,x,y,width)
			local b=Instance.new("TextButton")
			b.Text,b.Position,b.Size=text,UDim2.new(x,6,0,y),UDim2.new(width,-12,0,28)
			b.BackgroundColor3,b.TextColor3,b.BorderSizePixel=Theme.Pill,Theme.Text,0
			b.Font,b.TextSize,b.Parent=Enum.Font.GothamMedium,10,browser
			corner(b,6);return b
		end
		local refresh=control("Actualiser",0,46,1/3)
		local loadAll=control("Tout charger",1/3,46,1/3)
		local hideFull=control("Masquer pleins : OFF",2/3,46,1/3)
		local sortButtons={
			control("Best ping",0,82,1/3),
			control("Lowest players",1/3,82,1/3),
			control("Most players",2/3,82,1/3),
		}
		local search=Instance.new("TextBox")
		search.Position,search.Size=UDim2.fromOffset(12,118),UDim2.new(1,-24,0,28)
		search.Text,search.PlaceholderText,search.ClearTextOnFocus="","Rechercher un Job ID...",false
		search.BackgroundColor3,search.TextColor3,search.PlaceholderColor3,search.BorderSizePixel=Theme.Background,Theme.Text,Theme.SubText,0
		search.Font,search.TextSize,search.Parent=Enum.Font.Code,11,browser
		search:SetAttribute("UserText",true);corner(search,6)
		local results=Instance.new("ScrollingFrame")
		results.Name,results.Position,results.Size="ServerResults",UDim2.fromOffset(8,154),UDim2.new(1,-16,0,252)
		results.BackgroundTransparency,results.BorderSizePixel,results.ScrollBarThickness=1,0,3
		results.AutomaticCanvasSize,results.ScrollingDirection=Enum.AutomaticSize.Y,Enum.ScrollingDirection.Y
		results.CanvasSize,results.Parent=UDim2.new(),browser
		results:SetAttribute("SingleColumn",true)
		local resultLayout=Instance.new("UIListLayout")
		resultLayout.Padding,resultLayout.SortOrder,resultLayout.Parent=UDim.new(0,6),Enum.SortOrder.LayoutOrder,results
		local previous=control("<",0,416,.2)
		local pageText=label(browser,"0 / 0",11,Theme.SubText)
		pageText.Position,pageText.Size,pageText.TextXAlignment=UDim2.new(.2,0,0,416),UDim2.new(.6,0,0,28),Enum.TextXAlignment.Center
		pageText:SetAttribute("UserText",true)
		local nextButton=control(">",.8,416,.2)
		local more=control("Charger la page API suivante",0,452,1)
		local entries,seen,cursors,rows,rowConnections={},{},{},{},{}
		local cursor,loading,complete=nil,false,false
		local filterFull,sortMode,page=false,1,1
		local generation=0
		local pageSize=25
		local function clearRows()
			for _,connection in ipairs(rowConnections) do connection:Disconnect() end
			for _,row in ipairs(rows) do row:Destroy() end
			table.clear(rowConnections);table.clear(rows)
		end
		local function compare(a,b)
			local av,bv
			if sortMode==1 then av,bv=a.ping or math.huge,b.ping or math.huge
			elseif sortMode==2 then av,bv=a.playing,b.playing
			else av,bv=-a.playing,-b.playing end
			if av==bv then return a.id<b.id end
			return av<bv
		end
		local function render()
			if unloaded or not serverAlive then return end
			clearRows()
			local filtered={}
			local query=search.Text:lower():match("^%s*(.-)%s*$")
			for _,entry in ipairs(entries) do
				if (not filterFull or entry.playing<entry.maxPlayers) and (query=="" or entry.id:lower():find(query,1,true)) then table.insert(filtered,entry) end
			end
			table.sort(filtered,compare)
			local pagesCount=math.max(1,math.ceil(#filtered/pageSize))
			page=math.clamp(page,1,pagesCount)
			pageText.Text=string.format("%d / %d  -  %d serveurs",page,pagesCount,#filtered)
			for index=(page-1)*pageSize+1,math.min(page*pageSize,#filtered) do
				local entry=filtered[index]
				local row=card(results,"Server_"..entry.id,56,index)
				table.insert(rows,row)
				local details=label(row,string.format("%d / %d joueurs  |  Ping API : %s",entry.playing,entry.maxPlayers,entry.ping and string.format("%d ms",entry.ping) or "inconnu"),10)
				details.Position,details.Size=UDim2.fromOffset(10,5),UDim2.new(1,-108,0,22)
				details:SetAttribute("UserText",true)
				local id=label(row,entry.id,9,Theme.SubText)
				id.Position,id.Size=UDim2.fromOffset(10,29),UDim2.new(1,-108,0,18)
				id.Font=Enum.Font.Code;id:SetAttribute("UserText",true)
				local join=Instance.new("TextButton")
				local current=entry.id==game.JobId
				local full=entry.playing>=entry.maxPlayers
				join.Text=current and "Actuel" or (full and "Plein" or "Rejoindre")
				join.Size,join.Position=UDim2.fromOffset(86,30),UDim2.new(1,-96,0,13)
				join.Font,join.TextSize,join.BackgroundColor3,join.TextColor3=Enum.Font.GothamMedium,10,Theme.Pill,Theme.Text
				join.BorderSizePixel,join.Interactable,join.Parent=0,not current and not full,row
				corner(join,6)
				table.insert(rowConnections,join.Activated:Connect(function()
					if not busy and not current and not full then teleport(entry.id) end
				end))
			end
			results.CanvasPosition=Vector2.zero
			for index,b in ipairs(sortButtons) do b.BackgroundColor3=index==sortMode and Theme.ButtonHi or Theme.Pill end
			hideFull.Text=filterFull and "Masquer pleins : ON" or "Masquer pleins : OFF"
			loadAll.Text=loading and "Annuler" or "Tout charger"
			more.Interactable=not loading and not complete
			previous.Interactable=page>1;nextButton.Interactable=page<pagesCount
		end
		local function load(reset,all)
			if loading then return end
			if complete and not reset then return end
			if reset then entries,seen,cursors={},{},{};cursor=nil;complete=false;page=1 end
			generation=generation+1
			local ticket=generation
			loading=true;render()
			status.Text="Chargement des serveurs publics..."
			task.spawn(function()
				local failure=nil
				repeat
					local url="https://games.roblox.com/v1/games/"..game.PlaceId.."/servers/Public?sortOrder=Asc&excludeFullGames=false&limit=100"
					if cursor then url=url.."&cursor="..HttpService:UrlEncode(cursor) end
					local ok,data
					for attempt=1,3 do
						if ticket~=generation or unloaded or not serverAlive then return end
						ok,data=pcall(httpJson,url)
						if ok then break end
						if attempt<3 then task.wait(attempt*1.5) end
					end
					if ticket~=generation or unloaded or not serverAlive then return end
					if not ok then failure=tostring(data);break end
					for _,entry in ipairs(data.data) do
						local playing,maxPlayers=tonumber(entry.playing),tonumber(entry.maxPlayers)
						if type(entry.id)=="string" and validJobId(entry.id) and not seen[entry.id]
							and playing and maxPlayers and playing>=0 and maxPlayers>0 and playing==playing and maxPlayers==maxPlayers
							and playing<math.huge and maxPlayers<math.huge and playing%1==0 and maxPlayers%1==0 then
							local ping=tonumber(entry.ping)
							if not ping or ping<=0 or ping~=ping or ping==math.huge then ping=nil end
							seen[entry.id]=true
							table.insert(entries,{id=entry.id,playing=playing,maxPlayers=maxPlayers,ping=ping and math.round(ping) or nil})
						end
					end
					local nextCursor=data.nextPageCursor
					if type(nextCursor)~="string" or nextCursor=="" or cursors[nextCursor] then complete=true;cursor=nil
					else cursor=nextCursor;cursors[nextCursor]=true end
					status.Text=string.format("%d serveurs charges. Tri sur les donnees chargees; ping API.",#entries)
					render()
					if all and not complete then task.wait(1) end
				until complete or not all
				if ticket~=generation or unloaded or not serverAlive then return end
				loading=false
				status.Text=failure and ("Chargement interrompu : "..failure) or string.format("%d serveurs publics charges%s. Ping API; pas une mesure depuis ton PC.",#entries,complete and " (fin de la liste API)" or " (autres pages disponibles)")
				render()
			end)
		end
		connect(refresh.Activated,function() if not loading then load(true,false) end end)
		connect(loadAll.Activated,function()
			if loading then generation=generation+1;loading=false;status.Text="Chargement annule. Resultats conserves.";render()
			else load(false,true) end
		end)
		connect(more.Activated,function() load(false,false) end)
		connect(hideFull.Activated,function() filterFull=not filterFull;page=1;render() end)
		for index,b in ipairs(sortButtons) do connect(b.Activated,function() sortMode=index;page=1;render() end) end
		connect(search:GetPropertyChangedSignal("Text"),function() page=1;render() end)
		connect(previous.Activated,function() page=math.max(1,page-1);render() end)
		connect(nextButton.Activated,function() page=page+1;render() end)
		connect(gui.Destroying,function() generation=generation+1;clearRows() end)
		render()
	end
	local function changeServer(lowest)
		if busy then return end
		if RunService:IsStudio() then feedback.Text="Teleportation disponible dans le jeu publie, hors Studio.";return end
		setBusy(true,"Recherche de serveurs disponibles...")
		task.spawn(function()
			local ok,result=pcall(function()
				local candidates,seen,cursor={}, {}, nil
				for page=1,5 do
					if unloaded or not serverAlive then return nil end
					local url="https://games.roblox.com/v1/games/"..game.PlaceId.."/servers/Public?sortOrder="..(lowest and "Asc" or "Desc").."&excludeFullGames=true&limit=100"
					if cursor then url..="&cursor="..HttpService:UrlEncode(cursor) end
					local data=httpJson(url)
					for _,server in ipairs(data.data) do
						local playing,maxPlayers=tonumber(server.playing),tonumber(server.maxPlayers)
						if type(server.id)=="string" and validJobId(server.id) and server.id~=game.JobId and not seen[server.id]
							and playing and maxPlayers and playing<maxPlayers then
							seen[server.id]=true;table.insert(candidates,{id=server.id,playing=playing})
						end
					end
					-- Ascending results yield the lowest-population available page first.
					if #candidates>0 then break end
					cursor=data.nextPageCursor
					if type(cursor)~="string" or cursor=="" then break end
				end
				if #candidates==0 then return nil end
				if lowest then
					table.sort(candidates,function(a,b) return a.playing<b.playing end)
					return candidates[1].id
				end
				return candidates[math.random(1,#candidates)].id
			end)
			if unloaded or not serverAlive then return end
			if not ok then setBusy(false,"Recherche impossible : "..tostring(result))
			elseif not result then setBusy(false,"Aucun autre serveur public disponible.")
			else teleport(result) end
		end)
	end
	action("ServerHop","Hop / changer de serveur",8,function() changeServer(false) end)
	action("LowestServer","Lowest / serveur le moins rempli",9,function() changeServer(true) end)
	section(list,"REJOINDRE UN JOB ID",10)
	local joinCard=card(list,"JoinJobIdInput",38,11)
	local joinId=Instance.new("TextBox")
	joinId.Position,joinId.Size,joinId.BackgroundTransparency=UDim2.fromOffset(12,0),UDim2.new(1,-24,1,0),1
	joinId.Text,joinId.PlaceholderText,joinId.ClearTextOnFocus="","Colle le Job ID du serveur",false
	joinId.Font,joinId.TextSize,joinId.TextColor3,joinId.PlaceholderColor3=Enum.Font.Code,11,Theme.Text,Theme.SubText
	joinId.TextXAlignment,joinId.Parent=Enum.TextXAlignment.Left,joinCard
	local function joinEntered()
		if busy then return end
		local value=joinId.Text:match("^%s*(.-)%s*$") or ""
		teleport(value)
	end
	action("JoinJobId","Rejoindre ce Job ID",12,joinEntered)
	connect(joinId.FocusLost,function(enter) if enter then joinEntered() end end)
	end

	do
	-- Named profiles with durable executor storage and a portable JSON fallback.
	local HttpService=game:GetService("HttpService")
	Config.bind("keys.menu",function() return toggleKey.Name end,function(value)
		assert(type(value)=="string","Invalid key")
		local key=Enum.KeyCode[value];assert(key and key~=Enum.KeyCode.Unknown and key~=Enum.KeyCode.Escape,"Invalid menu key")
		toggleKey=key;menuKeyDone()
	end)
	Config.bind("keys.freecam",function() return freecamKey.Name end,function(value)
		assert(type(value)=="string","Invalid key")
		local key=Enum.KeyCode[value];assert(key and key~=Enum.KeyCode.Unknown and key~=Enum.KeyCode.Escape,"Invalid freecam key")
		freecamKey=key;refreshFreecamKeyBtn()
	end)
	section(settings,"CONFIGURATIONS",30)
	local entry=button(card(settings,"OpenConfigurations",36,31),"Gerer les configurations  >")
	local editor=Instance.new("CanvasGroup")
	editor.Name,editor.Size,editor.BackgroundTransparency,editor.Visible,editor.Parent="ConfigEditor",UDim2.fromScale(1,1),1,false,settingsPage
	local list=listFor("Configurations",editor)
	local back=button(card(list,"BackToSettings",34,-1),"< Retour aux reglages")
	heading(list,"Configurations","Sauvegarde tes options et retrouve-les rapidement.")
	local nameCard=card(list,"ConfigName",38,1)
	local nameBox=Instance.new("TextBox")
	nameBox.Position,nameBox.Size,nameBox.BackgroundTransparency=UDim2.fromOffset(12,0),UDim2.new(1,-24,1,0),1
	nameBox.Text,nameBox.PlaceholderText,nameBox.ClearTextOnFocus="","Nom de la configuration",false
	nameBox.Font,nameBox.TextSize,nameBox.TextColor3,nameBox.PlaceholderColor3=Enum.Font.GothamMedium,12,Theme.Text,Theme.SubText
	nameBox.TextXAlignment,nameBox.Parent=Enum.TextXAlignment.Left,nameCard
	local chooser=card(list,"ConfigChooser",34,2)
	local selected=label(chooser,"Aucune configuration",11,Theme.SubText)
	selected.Position,selected.Size=UDim2.fromOffset(38,0),UDim2.new(1,-76,1,0)
	selected.TextXAlignment=Enum.TextXAlignment.Center
	selected:SetAttribute("UserText",true)
	local status=label(list,"",11,Theme.SubText)
	status.Name="ConfigurationStatus"
	status.LayoutOrder,status.Size,status.TextWrapped,status.TextTruncate=3,UDim2.new(1,0,0,40),true,Enum.TextTruncate.None
	local cursor=1
	local function profileNames()
		local names={};for name in pairs(Config.profiles) do table.insert(names,name) end;table.sort(names);return names
	end
	local function refreshChooser(delta)
		local names=profileNames()
		if #names==0 then selected.Text="Aucune configuration";cursor=1;return end
		if not delta then cursor=table.find(names,nameBox.Text) or cursor end
		cursor=((cursor-1+(delta or 0)) % #names)+1
		selected.Text=names[cursor]
		if delta or nameBox.Text=="" or not Config.profiles[nameBox.Text] then nameBox.Text=names[cursor] end
	end
	for _,direction in ipairs({-1,1}) do
		local b=Instance.new("TextButton")
		b.Position,b.Size=UDim2.new(direction<0 and 0 or 1,direction<0 and 0 or -34,0,0),UDim2.fromOffset(34,34)
		b.Text,b.Font,b.TextSize,b.TextColor3,b.BackgroundTransparency,b.AutoButtonColor,b.Parent=direction<0 and "<" or ">",Enum.Font.GothamBold,14,Theme.Text,1,false,chooser
		connect(b.Activated,function() refreshChooser(direction) end)
	end
	local function profileName()
		local name=nameBox.Text:match("^%s*(.-)%s*$") or ""
		assert(name~="" and utf8.len(name) and utf8.len(name)<=32,"Nom requis (32 caracteres maximum).")
		return name
	end
	local function action(key,text,order,callback)
		local b=button(card(list,key,34,order),text)
		connect(b.Activated,function()
			local ok,message=pcall(callback)
			if not ok then status.Text=(tostring(message):gsub("^.-:%d+:%s*","")) end
		end)
	end
	action("SaveConfig","Sauvegarder",4,function()
		local name=profileName()
		local names=profileNames()
		assert(Config.profiles[name] or #names<40,"40 configurations maximum.")
		Config.profiles[name]=Config.capture()
		refreshChooser()
		status.Text=Config.persist() and "Configuration sauvegardee." or "Sauvegardee pour cette session. Exporte le JSON pour la conserver."
	end)
	action("LoadConfig","Charger",5,function()
		local name=profileName();assert(Config.profiles[name],"Configuration introuvable.")
		local applied,ignored=Config.apply(Config.profiles[name])
		status.Text=string.format("Configuration chargee : %d options / %d ignorees.",applied,ignored)
	end)
	action("DeleteConfig","Supprimer",6,function()
		local name=profileName();assert(Config.profiles[name],"Configuration introuvable.")
		Config.profiles[name]=nil;refreshChooser()
		local persisted=Config.persist()
		status.Text=persisted and "Configuration supprimee." or "Supprimee pour cette session uniquement."
	end)
	section(list,"IMPORT / EXPORT",7)
	local jsonCard=card(list,"ConfigJson",116,8)
	local json=Instance.new("TextBox")
	json.Position,json.Size,json.BackgroundTransparency=UDim2.fromOffset(10,8),UDim2.new(1,-20,1,-16),1
	json.Text,json.PlaceholderText,json.MultiLine,json.ClearTextOnFocus="","JSON de configuration",true,false
	json.Font,json.TextSize,json.TextColor3,json.PlaceholderColor3=Enum.Font.Code,10,Theme.Text,Theme.SubText
	json.TextWrapped,json.TextXAlignment,json.TextYAlignment,json.Parent=true,Enum.TextXAlignment.Left,Enum.TextYAlignment.Top,jsonCard
	action("ExportConfig","Exporter les reglages actuels",9,function()
		json.Text=HttpService:JSONEncode(Config.capture())
		local copy=setclipboard or toclipboard
		if copy and pcall(copy,json.Text) then status.Text="JSON copie." else
			json:CaptureFocus();json.SelectionStart=1;json.CursorPosition=#json.Text+1;status.Text="JSON selectionne : utilise Ctrl+C."
		end
	end)
	action("ImportConfig","Importer et appliquer le JSON",10,function()
		assert(#json.Text>0 and #json.Text<=1048576,"JSON vide ou trop volumineux.")
		local data=HttpService:JSONDecode(json.Text)
		local applied,ignored=Config.apply(data)
		status.Text=string.format("Import termine : %d options / %d ignorees.",applied,ignored)
	end)
	local function showEditor(open)
		settings.Visible,editor.Visible=not open,open
		local target=open and editor or settings
		target.Position=UDim2.fromOffset(8,0);tween(target,.18,{Position=UDim2.new()})
	end
	Config.openProfiles=function() refreshChooser();showEditor(true) end
	Config.closeProfiles=function() showEditor(false) end
	connect(entry.Activated,Config.openProfiles)
	connect(back.Activated,function() showEditor(false) end)
	connect(settingsPage:GetPropertyChangedSignal("Visible"),function() if not settingsPage.Visible then settings.Visible,editor.Visible=true,false end end)
	refreshChooser()
	end

	do
	-- Autoload stores this script locally; queued launchers always check opt-in.
	local enabled,queued,restoring=false,false,false
	local fileName="TiagoUI-autoload.lua"
	local prefsName="TiagoUI-autoload-settings.json"
	local HttpService=game:GetService("HttpService")
	local queue=queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
	section(settings,"DEMARRAGE",15)
	local row=card(settings,"Autoload",42,16)
	local caption=label(row,"Autoload apres reconnexion",11)
	caption.Position,caption.Size=UDim2.fromOffset(12,0),UDim2.new(1,-82,1,0)
	local checkbox=Instance.new("TextButton")
	checkbox.Name,checkbox.Size,checkbox.Position="AutoloadCheckbox",UDim2.fromOffset(44,22),UDim2.new(1,-56,.5,-11)
	checkbox.BackgroundColor3,checkbox.TextColor3,checkbox.BorderSizePixel=Theme.Background,Theme.Text,0
	checkbox.Text,checkbox.AutoButtonColor,checkbox.Parent="",false,row;corner(checkbox,11)
	local autoloadBorder,autoloadKnob=stroke(checkbox,Theme.BorderHi,1),makeKnob(checkbox)
	local function refreshAutoload() setSwitch(checkbox,autoloadKnob,autoloadBorder,enabled) end
	local status=label(settings,"Teleports : API de queue requise. Relance du client : dossier autoexec de l'executeur requis.",10,Theme.SubText)
	status.Size,status.LayoutOrder,status.TextWrapped=UDim2.new(1,0,0,54),17,true
	status.Name="AutoloadStatus";status.TextTruncate=Enum.TextTruncate.None;status:SetAttribute("UserText",true)
	local gate=string.format([=[
local ok,data=pcall(function() return game:GetService("HttpService"):JSONDecode(readfile(%q)) end)
if ok and data.enabled==true then
 if not game:IsLoaded() then game.Loaded:Wait() end
 local source=readfile(%q)
 local run,err=loadstring(source);assert(run,err);run()
end
]=],prefsName,fileName)
	local function persist()
		assert(type(writefile)=="function" and type(readfile)=="function" and type(loadstring)=="function","Fichiers locaux et loadstring requis")
		local data={version=1,enabled=enabled,preferences=Config.capture()}
		writefile(prefsName,HttpService:JSONEncode(data))
	end
	local function install()
		assert(type(Config.source)=="string" and #Config.source>0,"Source du script indisponible")
		local wrapper="local s="..string.format("%q",Config.source).."\nlocal env=type(getgenv)=='function' and getgenv() or _G;env.TiagoUISource=s\nlocal f,e=loadstring(s);assert(f,e);f()"
		writefile(fileName,wrapper)
		local autoexec=false
		if type(makefolder)=="function" then
			pcall(makefolder,"autoexec")
			autoexec=pcall(writefile,"autoexec/TiagoUI.lua",gate)
		end
		return autoexec
	end
	local function armQueue()
		if queued or type(queue)~="function" then return false end
		local ok=pcall(queue,gate);if ok then queued=true end;return ok
	end
	local function setAutoload(value)
		local previous=enabled
		enabled=Config.boolean(value)
		refreshAutoload()
		if restoring then return end
		local ok,message=pcall(function()
			persist()
			if enabled then
				local autoexec=install();local armed=armQueue()
				status.Text=(armed and "Relance apres teleportation prete. " or "Queue de teleportation indisponible. ")
					..(autoexec and "Autoexec cree : verifie que l'executeur utilise ce dossier." or "Reconnexion : place le lanceur dans le dossier autoexec de ton executeur.")
			else status.Text="Autoload desactive. Les lanceurs installes restent inactifs." end
		end)
		if not ok then
			enabled=previous;refreshAutoload()
			pcall(persist)
			status.Text="Modification autoload impossible : "..tostring(message)
		end
	end
	connect(checkbox.Activated,function() setAutoload(not enabled) end)
	connect(player.OnTeleport,function(teleportState)
		if enabled and teleportState==Enum.TeleportState.Started then pcall(persist);armQueue() end
	end)
	Config.bind("startup.autoload",function() return enabled end,setAutoload,90)
	Config.restoreAutoload=function()
		if type(readfile)~="function" then return end
		local ok,data=pcall(function() return HttpService:JSONDecode(readfile(prefsName)) end)
		if not ok or type(data)~="table" or data.version~=1 or data.enabled~=true then return end
		restoring=true
		if type(data.preferences)=="table" then pcall(Config.apply,data.preferences) end
		restoring=false;setAutoload(true)
	end
	refreshAutoload()
	end

	do
	-- Row-based shortcut editor, with keyboard and mouse capture.
	local keysList=listFor("Keys")
	local actions={}
	local function addAction(id,title,callback) actions[id]={title=title,run=callback} end
	addAction("Menu","Ouvrir / fermer le menu",function() if Config.shellToggle and Config.view then Config.shellToggle(not Config.view.state().open) else toggle() end end)
	addAction("Freecam","Freecam",function() setFreecam(not freecamActive) end)
	addAction("Fly","Fly",personalControls.toggleFly)
	addAction("AvatarReset","Restaurer l'avatar Roblox",function() personalControls.resetAvatar() end)
	addAction("Float","Float",function()
		local binding=Config.bindings["personal.movement.mode"]
		binding.set(binding.get()=="Float" and "Off" or "Float")
	end)
	local names={
		["utility.antiAfk"]="Anti-AFK",["utility.noclip"]="Noclip",["utility.fullbright"]="Fullbright",
		["personal.crosshair"]="Reticule central",["personal.invisibility"]="Invisibilite",
		["personal.character.infinite"]="Infinite Jump",["personal.character.walkOn"]="Vitesse personnalisee",
		["personal.character.jumpOn"]="Saut personnalise",["esp.enabled"]="ESP",["aim.enabled"]="Aimbot",
		["interface.glass"]="Style glassy",["audio.enabled"]="Son de l'interface",
	}
	for id,binding in pairs(Config.bindings) do
		local ok,value=pcall(binding.get)
		if ok and type(value)=="boolean" and id~="personal.freecam" then
			addAction(id,names[id] or id,function() binding.set(not binding.get()) end)
		end
	end
	local installShortcuts=assert(loadstring([=====[
return function(ctx)
    local Config,gui,list,input,actions,connect=ctx.Config,ctx.gui,ctx.list,ctx.input,ctx.actions,ctx.connect
    local entries,capture,openRow={},nil,nil
    local serial=0
    local rowsRestored=false
    local C={bg=Color3.fromRGB(10,10,11),card=Color3.fromRGB(21,21,23),hover=Color3.fromRGB(31,31,34),accent=Color3.fromRGB(228,228,231),text=Color3.new(1,1,1),muted=Color3.fromRGB(124,124,134)}
    local function make(class,parent,name,props)
        local o=Instance.new(class);o.Name=name
        for k,v in pairs(props or {}) do o[k]=v end
        o.Parent=parent;return o
    end
    local function button(parent,name,title,pos,size,color)
        local b=make("TextButton",parent,name,{Text=title,Position=pos,Size=size,BackgroundColor3=color or C.card,BorderSizePixel=0,AutoButtonColor=false,Font=Enum.Font.GothamMedium,TextSize=11,TextColor3=C.text,TextTruncate=Enum.TextTruncate.AtEnd,ClipsDescendants=true})
        make("UICorner",b,"Corner",{CornerRadius=UDim.new(0,6)})
        return b
    end
    for _,child in ipairs(list:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
    list.ClipsDescendants=true;list.CanvasSize=UDim2.new();list.AutomaticCanvasSize=Enum.AutomaticSize.Y
    local flow=list:FindFirstChildOfClass("UIListLayout") or make("UIListLayout",list,"Flow",{})
    flow.Padding=UDim.new(0,4);flow.SortOrder=Enum.SortOrder.LayoutOrder
    local add=button(list,"AddShortcut","+ Ajouter un raccourci",UDim2.new(),UDim2.new(1,-2,0,36),C.accent);add.LayoutOrder=0;add.TextSize=12
    local status=make("TextLabel",list,"ShortcutStatus",{Text="",Size=UDim2.new(1,-4,0,0),AutomaticSize=Enum.AutomaticSize.Y,TextSize=10,TextWrapped=true,TextColor3=C.muted,BackgroundTransparency=1,Font=Enum.Font.GothamMedium,Visible=false,LayoutOrder=1})
    local popup=make("Frame",gui,"ShortcutDropdown",{Visible=false,Size=UDim2.fromOffset(260,230),BackgroundColor3=C.bg,BorderSizePixel=0,ClipsDescendants=true,ZIndex=260})
    make("UICorner",popup,"Corner",{CornerRadius=UDim.new(0,8)})
    make("UIStroke",popup,"Border",{Color=Color3.new(1,1,1),Thickness=1,Transparency=.88})
    local options=make("ScrollingFrame",popup,"Options",{Position=UDim2.fromOffset(6,6),Size=UDim2.new(1,-12,1,-12),BackgroundTransparency=1,BorderSizePixel=0,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=2,ClipsDescendants=true,ZIndex=261})
    make("UIListLayout",options,"Flow",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
    local ordered={}
    for id,action in pairs(actions) do ordered[#ordered+1]={id=id,title=action.title} end
    table.sort(ordered,function(a,b) return a.title<b.title end)
    local function close() popup.Visible=false;openRow=nil end
    local function message(value) status.Text=value or "";status.Visible=status.Text~="" end
    local function keyToken(key) return key and key.kind..":"..key.name end
    local function validKey(key)
        if key==nil then return true end
        if type(key)~="table" or type(key.name)~="string" then return false end
        if key.kind=="KeyCode" then local code=Enum.KeyCode[key.name];return code~=nil and code~=Enum.KeyCode.Unknown and code~=Enum.KeyCode.Escape end
        return key.kind=="UserInputType" and (key.name=="MouseButton1" or key.name=="MouseButton2" or key.name=="MouseButton3")
    end
    local function refresh(row)
        local key=row.key
        local display=key and (key.kind=="UserInputType" and ({MouseButton1="Clic gauche",MouseButton2="Clic droit",MouseButton3="Molette"})[key.name] or key.name)
        row.keyButton.Text=capture==row and "Appuie..." or display and ("[ "..display.." ]") or "Aucune"
        row.actionButton.Text=(actions[row.action] and actions[row.action].title or "Choisir une action").."  v"
    end
    local function remove(row)
        if capture==row then capture=nil;Config.shortcutCapturing=false end
        if openRow==row then close() end
        for i,v in ipairs(entries) do if v==row then table.remove(entries,i);break end end
        row.root:Destroy()
    end
    local function addRow(key,action)
        assert(#entries<100,"100 raccourcis maximum")
        serial+=1
        local root=make("Frame",list,"Shortcut_"..serial,{Size=UDim2.new(1,-2,0,38),BackgroundColor3=C.card,BorderSizePixel=0,ClipsDescendants=true,LayoutOrder=serial+1})
        root:SetAttribute("ShortcutRow",true)
        make("UICorner",root,"Corner",{CornerRadius=UDim.new(0,6)})
        local row={key=key,action=action,root=root}
        row.keyButton=button(root,"CaptureKey","Aucune",UDim2.fromOffset(6,5),UDim2.fromOffset(104,28),C.hover)
        row.actionButton=button(root,"ChooseAction","Choisir une action",UDim2.fromOffset(116,5),UDim2.new(1,-152,0,28))
        row.actionButton.TextXAlignment=Enum.TextXAlignment.Left
        row.removeButton=button(root,"RemoveShortcut","×",UDim2.new(1,-30,0,7),UDim2.fromOffset(24,24))
        row.removeButton.TextSize=18;row.removeButton.TextColor3=C.muted
        connect(row.removeButton.MouseEnter,function() row.removeButton.TextColor3=Color3.fromRGB(248,113,113) end)
        connect(row.removeButton.MouseLeave,function() row.removeButton.TextColor3=C.muted end)
        connect(row.removeButton.Activated,function() remove(row) end)
        connect(row.keyButton.Activated,function()
            close();local previous=capture;capture=row;Config.shortcutCapturing=true
            if previous then refresh(previous) end
            refresh(row);message(nil)
        end)
        connect(row.actionButton.Activated,function()
            if openRow==row then close();return end
            if capture then local previous=capture;capture=nil;Config.shortcutCapturing=false;refresh(previous) end
            openRow=row
            local origin=gui.AbsolutePosition;local p=row.actionButton.AbsolutePosition-origin
            local width=math.min(280,gui.AbsoluteSize.X-16)
            local height=math.min(230,#ordered*36+12,gui.AbsoluteSize.Y-16)
            local y=p.Y+row.actionButton.AbsoluteSize.Y+4
            if y+height>gui.AbsoluteSize.Y-8 then y=math.max(8,p.Y-height-4) end
            popup.Size=UDim2.fromOffset(width,height);popup.Position=UDim2.fromOffset(math.clamp(p.X,8,math.max(8,gui.AbsoluteSize.X-width-8)),y)
            options.CanvasPosition=Vector2.zero;popup.Visible=true
        end)
        entries[#entries+1]=row;refresh(row);return row
    end
    for i,action in ipairs(ordered) do
        local option=button(options,"Action_"..i,action.title,UDim2.new(),UDim2.new(1,-4,0,32))
        option.LayoutOrder=i;option.TextXAlignment=Enum.TextXAlignment.Left;option.ZIndex=262
        make("UIPadding",option,"Inset",{PaddingLeft=UDim.new(0,8),PaddingRight=UDim.new(0,8)})
        connect(option.Activated,function() if openRow then openRow.action=action.id;refresh(openRow) end;close() end)
    end
    connect(add.Activated,function() if #entries<100 then addRow(nil,nil) end end)
    connect(list:GetPropertyChangedSignal("CanvasPosition"),close)
    local function cancelCapture() Config.shortcutCapturing=false;Config.shortcutCaptureUntil=os.clock()+.15;if capture then local row=capture;capture=nil;refresh(row) end;close() end
    connect(ctx.page:GetPropertyChangedSignal("Visible"),function() if not ctx.page.Visible then cancelCapture() end end)
    connect(input.WindowFocusReleased,cancelCapture)
    connect(input.InputBegan,function(event)
        if not popup.Visible or event.UserInputType~=Enum.UserInputType.MouseButton1 then return end
        local point=Vector2.new(event.Position.X,event.Position.Y)
        local p,size=popup.AbsolutePosition,popup.AbsoluteSize
        if point.X<p.X or point.Y<p.Y or point.X>p.X+size.X or point.Y>p.Y+size.Y then
            local b=openRow and openRow.actionButton
            local q=b and b.AbsolutePosition;local d=b and b.AbsoluteSize
            if not q or point.X<q.X or point.Y<q.Y or point.X>q.X+d.X or point.Y>q.Y+d.Y then close() end
        end
    end)
    connect(gui.Destroying,function() capture=nil;close() end)
    local function captureKey(event)
        if event.UserInputType==Enum.UserInputType.Keyboard then
            if event.KeyCode==Enum.KeyCode.Escape then local row=capture;capture=nil;Config.shortcutCapturing=false;Config.shortcutCaptureUntil=os.clock()+.15;refresh(row);return end
            if event.KeyCode==Enum.KeyCode.Unknown then return end
        end
        local key=event.UserInputType==Enum.UserInputType.Keyboard and {kind="KeyCode",name=event.KeyCode.Name} or {kind="UserInputType",name=event.UserInputType.Name}
        if not validKey(key) then return end
        for _,row in ipairs(entries) do if row~=capture and keyToken(row.key)==keyToken(key) then message("Cette touche est déjà attribuée.");return end end
        local row=capture;row.key=key;capture=nil;Config.shortcutCapturing=false;Config.shortcutCaptureUntil=os.clock()+.15;refresh(row);message(nil)
    end
    Config.shortcutInput=function(event,processed)
        if capture then captureKey(event);return true end
        if popup.Visible then return true end
        if processed or input:GetFocusedTextBox() or (Config.shortcutBlocked and Config.shortcutBlocked()) then return true end
        local key=event.UserInputType==Enum.UserInputType.Keyboard and {kind="KeyCode",name=event.KeyCode.Name} or {kind="UserInputType",name=event.UserInputType.Name}
        for _,row in ipairs(entries) do
            if row.key and keyToken(row.key)==keyToken(key) and actions[row.action] then pcall(actions[row.action].run);break end
        end
        return true
    end
    Config.bind("keys.custom",function() return {} end,function(value)
        assert(type(value)=="table","Raccourcis invalides")
        for name,action in pairs(value) do
            if actions[action] and validKey({kind="KeyCode",name=name}) then
                local found=false;for _,row in ipairs(entries) do if row.key and row.key.name==name then found=true;break end end
                if not found then addRow({kind="KeyCode",name=name},action) end
            end
        end
    end,75)
    Config.bind("keys.rows",function()
        local result={}
        for _,row in ipairs(entries) do result[#result+1]={key=row.key and {kind=row.key.kind,name=row.key.name} or nil,action=row.action} end
        return result
    end,function(value)
        assert(type(value)=="table" and #value<=100,"Raccourcis invalides")
        local seen={}
        for _,row in ipairs(value) do
            assert(type(row)=="table" and validKey(row.key) and (row.action==nil or actions[row.action]),"Raccourci invalide")
            local token=keyToken(row.key);assert(not token or not seen[token],"Touche déjà attribuée");if token then seen[token]=true end
        end
        close();capture=nil;Config.shortcutCapturing=false;rowsRestored=true
        while entries[1] do remove(entries[1]) end
        for _,row in ipairs(value) do addRow(row.key and {kind=row.key.kind,name=row.key.name} or nil,row.action) end
    end,76)
    for _,spec in ipairs({{"keys.menu","Menu"},{"keys.freecam","Freecam"},{"personal.movement.bind","Fly"}}) do
        local binding=Config.bindings[spec[1]]
        if binding then
            local setter=binding.set
            binding.set=function(value)
                setter(value)
                if not rowsRestored then for _,row in ipairs(entries) do if row.action==spec[2] then row.key={kind="KeyCode",name=value};refresh(row);break end end end
            end
        end
    end
    for _,row in ipairs(ctx.defaults) do addRow({kind="KeyCode",name=row.key},row.action) end
    Config.shortcuts={Add=addRow,Remove=remove,Rows=function() return entries end,Popup=popup,Close=cancelCapture}
    Config.shortcutNameFor=function(action) for _,row in ipairs(entries) do if row.action==action and row.key then return row.key.name end end;return "Aucune" end
    return Config.shortcuts
end

]=====],"@ShortcutEditor.lua"))()
	installShortcuts({Config=Config,gui=gui,list=keysList,page=pages.Keys,input=UserInputService,actions=actions,connect=connect,defaults={{key=toggleKey.Name,action="Menu"},{key=freecamKey.Name,action="Freecam"},{key=personalControls.flyKey.Name,action="Fly"}}})

	end

	do
		local name="Indisponible"
		local identify=identifyexecutor or getexecutorname
		if type(identify)=="function" then
			local ok,value=pcall(identify)
			if ok and type(value)=="string" and #value>0 then name=value:sub(1,64):gsub("[%c]","") end
		elseif RunService:IsStudio() then name="Roblox Studio" end
		gui:SetAttribute("ExecutorName",name)
		local executor=label(card(settings,"ExecutorInfo",42,-1),"Your executor is: "..name,11,Theme.SubText)
		executor.Position,executor.Size=UDim2.fromOffset(12,0),UDim2.new(1,-24,1,0)
		executor:SetAttribute("UserText",true)
	end

	do
	gui:SetAttribute("Theme",1)
	Config.bind("interface.theme",function() return 1 end,function(value)
		Config.choice(value,{1,2});gui:SetAttribute("Theme",1)
	end,60)
	end

	do
	-- Language selection applies to existing and newly created menu labels.
	for _, item in ipairs(settings:GetChildren()) do
		if item:IsA("GuiObject") and item.LayoutOrder >= 1 then item.LayoutOrder += 2 end
	end
	section(settings,"LANGUE",1)
	local languageCard=card(settings,"Language",40,2)
	local languageLabel=label(languageCard,"Langue de l'interface",12)
	languageLabel.Position,languageLabel.Size=UDim2.fromOffset(14,0),UDim2.new(1,-170,1,0)
	local locale="fr"
	local languageButtons={}
	for index,code in ipairs({"fr","en"}) do
		local b=Instance.new("TextButton")
		b.Name,b.Text=code,code=="fr" and "FR" or "EN"
		b.Size,b.Position,b.AnchorPoint=UDim2.fromOffset(62,30),UDim2.new(1,-(index==1 and 80 or 12),.5,0),Vector2.new(1,.5)
		b.Font,b.TextSize,b.TextColor3,b.AutoButtonColor=Enum.Font.GothamBold,11,Theme.Text,false
		b.Parent=languageCard;corner(b,7)
		languageButtons[code]=b
	end

	local translations = {
		["GENERAL"]="GENERAL",
		["RENDU"]="RENDERING",
		["INFORMATIONS"]="INFORMATION",
		["ACTIVATION"]="ACTIVATION",
		["CIBLAGE"]="TARGETING",
		["LISSAGE"]="SMOOTHING",
		["CONFIGURATIONS"]="CONFIGURATIONS",
		["Gerer les configurations  >"]="Manage configurations  >",
		["< Retour aux reglages"]="< Back to settings",
		["Configurations"]="Configurations",
		["Sauvegarde tes options et retrouve-les rapidement."]="Save your settings and restore them quickly.",
		["Nom de la configuration"]="Configuration name",
		["Aucune configuration"]="No configurations",
		["Sauvegarder"]="Save",
		["Charger"]="Load",
		["Supprimer"]="Delete",
		["IMPORT / EXPORT"]="IMPORT / EXPORT",
		["JSON de configuration"]="Configuration JSON",
		["Exporter les reglages actuels"]="Export current settings",
		["Importer et appliquer le JSON"]="Import and apply JSON",
		["Configuration sauvegardee."]="Configuration saved.",
		["Sauvegardee pour cette session. Exporte le JSON pour la conserver."]="Saved for this session. Export JSON to keep it.",
		["Configuration supprimee."]="Configuration deleted.",
		["Supprimee pour cette session uniquement."]="Deleted for this session only.",
		["JSON copie."]="JSON copied.",
		["JSON selectionne : utilise Ctrl+C."]="JSON selected: use Ctrl+C.",
		["Serveur"]="Server",
		["Ton jeu, ta session et les serveurs disponibles."]="Your game, session and available servers.",
		["SESSION ACTUELLE"]="CURRENT SESSION",
		["Job ID indisponible dans Studio"]="Job ID unavailable in Studio",
		["Rejoin / rejoindre ce serveur"]="Rejoin / reconnect to this server",
		["Copier le Job ID"]="Copy Job ID",
		["Job ID copie."]="Job ID copied.",
		["Job ID selectionne : utilise Ctrl+C."]="Job ID selected: use Ctrl+C.",
		["CHANGER DE SERVEUR"]="CHANGE SERVER",
		["Hop / changer de serveur"]="Hop / change server",
		["Lowest / serveur le moins rempli"]="Lowest / least populated server",
		["REJOINDRE UN JOB ID"]="JOIN A JOB ID",
		["Colle le Job ID du serveur"]="Paste the server Job ID",
		["Rejoindre ce Job ID"]="Join this Job ID",
		["Job ID invalide."]="Invalid Job ID.",
		["Connexion au serveur..."]="Connecting to server...",
		["Connexion non confirmee. Tu peux reessayer."]="Connection unconfirmed. You can try again.",
		["Recherche de serveurs disponibles..."]="Searching available servers...",
		["Aucun autre serveur public disponible."]="No other public server available.",
		["Teleportation disponible dans le jeu publie, hors Studio."]="Teleportation is available in the published game, outside Studio.",
		["Theme de l'interface"]="Interface theme",
		["Theme 1 / Classique"]="Theme 1 / Classic",
		["Theme 1 / Fluid Glass"]="Theme 1 / Fluid Glass",
		["Theme 2 / Classique"]="Theme 2 / Classic",
		["Theme 2 / Workspace"]="Theme 2 / Workspace",
		["Theme 2 / Control"]="Theme 2 / Control",
		["Monde"]="World",
		["Choisis un ciel et son ambiance."]="Choose a sky and its atmosphere.",
		["Ciel d'origine"]="Original sky",
		["Restaurer le ciel d'origine"]="Restore original sky",
		["Impossible d'appliquer ce ciel"]="Could not apply this sky",
		["P A N N E A U   D ' A D M I N I S T R A T I O N"] = "C O N T R O L   P A N E L",
		["Fermer et reinitialiser"] = "Close and reset",
		["Appuie…"] = "Press a key...",
		["Arrêter suivi"] = "Stop following",
		["Suivre (TP)"] = "Follow (TP)",
		["Téléporté !"] = "Teleported!",
		["Impossible"] = "Unavailable",
		["Accueil"] = "Home",
		["Jeux"] = "Games",
		["Joueurs"] = "Players",
		["Profil"] = "Profile",
		["Reglages"] = "Settings",
		["Personnel"] = "Personal",
		["Ton profil"] = "Your profile",
		["Ton compte et ton pseudo personnalise."] = "Your account and custom display name.",
		["Les commandes du menu, au meme endroit."] = "Your menu controls, in one place.",
		["PERSONNALISATION"] = "CUSTOMIZATION",
		["Personnaliser le pseudo  >"] = "Customize display name  >",
		["< Retour au profil"] = "< Back to profile",
		["Personnaliser le pseudo"] = "Customize display name",
		["Modifie le texte et sa couleur, puis applique."] = "Edit the text and color, then apply.",
		["Ton pseudo (24 caracteres max.)"] = "Your name (24 characters max.)",
		["Appliquer"] = "Apply",
		["Appliqué"] = "Applied",
		["Réinitialisé"] = "Reset",
		["Couleur du pseudo"] = "Display name color",
		["APERCU DU PSEUDO"] = "DISPLAY NAME PREVIEW",
		["Revenir au pseudo Roblox"] = "Restore Roblox display name",
		["RACCOURCI"] = "SHORTCUT",
		["Touche du menu"] = "Menu key",
		["Clique sur la touche pour la changer."] = "Click the key to change it.",
		["Appuie."] = "Press a key.",
		["AUDIO"] = "AUDIO",
		["Sons de l'interface"] = "Interface sounds",
		["Volume"] = "Volume",
		["FENETRE"] = "WINDOW",
		["Recentrer la fenetre"] = "Center the window",
		["Fermer le menu et arreter les effets"] = "Close the menu and stop effects",
		["LANGUE"] = "LANGUAGE",
		["Langue de l'interface"] = "Interface language",
		["Ta camera, ton affichage et ton personnage."] = "Your camera, display and character.",
		["PERSONNAGE"] = "CHARACTER",
		["CAMERA"] = "CAMERA",
		["AFFICHAGE"] = "DISPLAY",
		["Champ de vision de la camera"] = "Camera field of view",
		["Restaurer le champ de vision"] = "Restore camera field of view",
		["Reticule central"] = "Center crosshair",
		["DEPLACEMENT"] = "MOVEMENT",
		["Transparence du verre"] = "Glass transparency",
		["Recentrer"] = "Reset view",
		["Rotation : ON"] = "Rotation: ON",
		["Rotation : OFF"] = "Rotation: OFF",
		["Glisse pour tourner / molette pour zoomer"] = "Drag to rotate / scroll to zoom",
		["Personnages 3D / Avatar Studio  >"] = "3D characters / Avatar Studio  >",
		["Modeles 3D locaux : ton personnage reste controle normalement."] = "Local 3D models: normal character controls remain active.",
		["Restaurer mon avatar Roblox"] = "Restore my Roblox avatar",
		["Choisis une apparence. Les autres joueurs conservent ton avatar habituel."] = "Choose a look. Other players keep seeing your regular avatar.",
		["Utility"] = "Utilities",
		["Effects"] = "Effects",
		["Effets du personnage"] = "Character effects",
		["Effets"] = "Effects",
		["Des effets locaux, reglables et faciles a arreter."] = "Local effects you can adjust and stop easily.",
		["Intensite des effets"] = "Effect intensity",
		["Arreter tous les effets"] = "Stop all effects",
		["Fantome"] = "Ghost",
		["Flammes"] = "Flames",
		["Couleur animee : OFF"] = "Animated color: OFF",
		["Couleur animee : ON"] = "Animated color: ON",
		["Vitesse des animations"] = "Animation speed",
		["MODELES DU CATALOGUE ROBLOX"] = "ROBLOX CATALOG MODELS",
		["Utilitaires"] = "Utilities",
		["Session, collisions et eclairage."] = "Session, collisions and lighting.",
		["Keys"] = "Keys",
		["Clique une touche, puis l'option a lui associer."] = "Click a key, then the option to assign.",
		["Effacer l'association de cette touche"] = "Clear this key assignment",
		["APPARENCE ET WIDGET"] = "APPEARANCE AND WIDGET",
		["Transparence du verre (0 - 40 %)"] = "Glass transparency (0 - 40 %)",
		["DEMARRAGE"] = "STARTUP",
		["Autoload apres reconnexion"] = "Autoload after reconnecting",
		["Tout"] = "All",
		["Personnage"] = "Character",
		["Affichage"] = "Display",
		["Mouvement"] = "Movement",
		["Raccourci Fly"] = "Fly keybind",
		["VITESSE ET SAUT"] = "SPEED AND JUMP",
		["Modifier la vitesse de marche"] = "Override walk speed",
		["Vitesse de marche (0 - 150)"] = "Walk speed (0 - 150)",
		["Modifier la hauteur du saut"] = "Override jump height",
		["Hauteur du saut (1 - 100)"] = "Jump height (1 - 100)",
		["Restaurer vitesse et saut"] = "Restore speed and jump",
		["NAVIGATEUR DE SERVEURS"] = "SERVER BROWSER",
		["Actualiser"] = "Refresh",
		["Tout charger"] = "Load all",
		["Annuler"] = "Cancel",
		["Charger la page API suivante"] = "Load next API page",
		["Rechercher un Job ID..."] = "Search a Job ID...",
		["Masquer pleins : OFF"] = "Hide full: OFF",
		["Masquer pleins : ON"] = "Hide full: ON",
		["Rejoindre"] = "Join",
		["Actuel"] = "Current",
		["Plein"] = "Full",
		["Fly - Voler"] = "Fly - Flying",
		["Float - Rester suspendu"] = "Float - Hover in place",
		["Vitesse de vol (10 - 150)"] = "Flight speed (10 - 150)",
		["Vol : ZQSD / WASD, Espace = monter, Ctrl = descendre."] = "Fly: WASD / ZQSD, Space = up, Ctrl = down.",
		["Monter"] = "Ascend",
		["Descendre"] = "Descend",
		["Personnaliser le reticule  >"] = "Customize crosshair  >",
		["Apercu"] = "Preview",
		["Longueur des branches (px)"] = "Arm length (px)",
		["Epaisseur / taille du point (px)"] = "Thickness / dot size (px)",
		["Ecart au centre (px)"] = "Center gap (px)",
		["Opacite (%)"] = "Opacity (%)",
		["Forme du reticule"] = "Crosshair shape",
		["Couleur du reticule"] = "Crosshair color",
		["Reinitialiser le reticule"] = "Reset crosshair",
		["Croix"] = "Cross",
		["Point"] = "Dot",
		["Invisibilité"] = "Invisibility",
		["Invisibilité (serveur ?)"] = "Invisibility (server?)",
		["Freecam"] = "Free camera",
		["Activer"] = "Enable",
		["Afficher l'apercu"] = "Show preview",
		["Self (sur soi-meme)"] = "Self (your character)",
		["Box 2D"] = "2D box",
		["Skeleton"] = "Skeleton",
		["Chams"] = "Chams",
		["Nom + distance"] = "Name + distance",
		["Vie"] = "Health",
		["Barre côté"] = "Side bar",
		["Barre dessus"] = "Top bar",
		["Couleur auto"] = "Automatic color",
		["APERCU / TON PERSONNAGE"] = "PREVIEW / YOUR CHARACTER",
		["Chargement du personnage..."] = "Loading character...",
		["Personnage indisponible"] = "Character unavailable",
		["Ton avatar / couleurs et options en direct"] = "Your avatar / live colors and options",
		["ESP desactive / apercu actif"] = "ESP disabled / preview active",
		["Activer l'aimbot"] = "Enable aimbot",
		["Silent Aim / Raycast"] = "Silent Aim / Raycast",
		["Champ de visee"] = "Aim field of view",
		["Smooth"] = "Smooth",
		["Ignorer les allies"] = "Ignore teammates",
		["Afficher le cercle"] = "Show FOV circle",
		["Activation"] = "Activation",
		["Maintenir"] = "Hold",
		["Basculer"] = "Toggle",
		["Toujours"] = "Always",
		["Touche d'activation"] = "Activation key",
		["Clic droit"] = "Right click",
		["Touche / Echap"] = "Key / Escape",
		["Zone cible"] = "Target area",
		["Auto"] = "Auto",
		["Head"] = "Head",
		["Torso"] = "Torso",
		["Distance maximale"] = "Maximum distance",
		["Verifier les obstacles"] = "Check obstacles",
		["En_jeu"] = "In game",
		["Suivre"] = "Follow",
		["Spectate"] = "Spectate",
		["Téléporter"] = "Teleport",
		["Arrêter"] = "Stop",
		["Normal"] = "Normal",
		["Rien ici pour l'instant"] = "Nothing here yet",
		["Changer la couleur"] = "Change color",
	}
	local originals = setmetatable({}, {__mode="k"})
	local reverse = {}
	for french, english in pairs(translations) do reverse[english] = french end
	local function translate(source)
		if locale == "fr" then return source end
		if translations[source] then return translations[source] end
		local prefix,body,suffix=source:match("^(%s*[+%-]?%s*)(.-)(%s+[+%-v])$")
		if body and translations[body] then return prefix..translations[body]..suffix end
		local caption,state=source:match("^(.-)(%s*:%s*O[NF]+)$")
		if caption and translations[caption] then return translations[caption]..state end
		local serverCount = source:match("^(%d+) joueurs? sur le serveur$")
		if serverCount then return serverCount .. (serverCount=="1" and " player on the server" or " players on the server") end
		local count, state = source:match("^(%d+ / 24) caracteres  /  (.+)$")
		if count then
			local states = {["Modifications a appliquer"]="Unapplied changes",["Pseudo Roblox"]="Roblox display name",["Pseudo applique"]="Display name applied"}
			return count .. " characters  /  " .. (states[state] or state)
		end
		local players, characters, visible, missing, errors = source:match("^(%d+) joueurs / (%d+) personnages\n(%d+) visibles / (%d+) absents / (%d+) erreurs$")
		if players then return string.format("%s players / %s characters\n%s visible / %s missing / %s errors",players,characters,visible,missing,errors) end
		return source
	end
	local function paint(object, record)
		if not object.Parent then return end
		if object:IsA("TextBox") then
			local value=translate(record.source)
			if object.PlaceholderText~=value then object.PlaceholderText=value end
		else
			local value=translate(record.source)
			if object.Text~=value then object.Text=value end
		end
	end
	local function bindText(object)
		if originals[object] or object:GetAttribute("UserText") then return end
		if not (object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox")) then return end
		local property=object:IsA("TextBox") and "PlaceholderText" or "Text"
		local source=object[property]
		local record={source=reverse[source] or source}
		originals[object]=record
		connect(object:GetPropertyChangedSignal(property),function()
			local current=object[property]
			if current==translate(record.source) then return end
			record.source=reverse[current] or current
			paint(object,record)
		end)
		paint(object,record)
	end
	for _, object in ipairs(gui:GetDescendants()) do bindText(object) end
	connect(gui.DescendantAdded,function(object) task.defer(bindText,object) end)
	local function changeLanguage(code)
		locale=code
		gui:SetAttribute("Language",code)
		for object,record in pairs(originals) do paint(object,record) end
		for key,b in pairs(languageButtons) do
			b:SetAttribute("Selected",key==locale)
			b.BackgroundTransparency=key==locale and .85 or 1
			tween(b,.18,{BackgroundColor3=key==locale and Color3.fromRGB(228,228,231) or Theme.Pill,TextColor3=key==locale and Color3.new(1,1,1) or Theme.SubText})
		end
	end
	Config.extendTranslations=function(extra)
		for french,english in pairs(extra) do translations[french]=english;reverse[english]=french end
		changeLanguage(locale)
	end
	for code,b in pairs(languageButtons) do connect(b.Activated,function() changeLanguage(code) end) end
	changeLanguage("fr")
	Config.bind("interface.language",function() return locale end,function(value) changeLanguage(Config.choice(value,{"fr","en"})) end,70)
	end

	do
		-- A single clear order for settings; leave editor pages independent.
		local ranks={Language=12,GlassEnabled=13,GlassAmount=14,MotionSpeed=15,WidgetMetric=16,CenterWindow=17,ResetInterfaceStyle=18,
		 KeybindRow=61,OpenKeysPage=62,InterfaceSound=101,InterfaceVolume=102,Autoload=131,AutoloadStatus=132,OpenConfigurations=161,ExecutorInfo=181,Unload=190}
		local fallback=200
		for _,item in ipairs(settings:GetChildren()) do
			if item:IsA("TextLabel") and not item:GetAttribute("UserText") and item.LayoutOrder>0 then item:Destroy()
			elseif item:IsA("GuiObject") then
				if ranks[item.Name] then item.LayoutOrder=ranks[item.Name]
				elseif item.LayoutOrder~=0 then item.LayoutOrder=fallback;fallback=fallback+1 end
			end
		end
		for _,entry in ipairs({{"APPARENCE",10},{"RACCOURCIS",60},{"AUDIO",100},{"DEMARRAGE",130},{"CONFIGURATIONS",160},{"INFORMATIONS",180}}) do section(settings,entry[1],entry[2]) end
		local openKeys=button(card(settings,"OpenKeysPage",36,62),"Gérer mes raccourcis  >")
		connect(openKeys.Activated,function() selectTab("Keys",table.find(tabNames,"Keys")) end)
		settings.CanvasPosition=Vector2.zero
	end

	-- Dedicated categories keep personal movement, visual overlays and aiming separate.
	do
		for _,entry in ipairs({{"3$p","ESP"},{"41mb07","Aim"}}) do
			local content=subPages[entry[1]]
			content.Parent=pages[entry[2]]
			content.Position,content.Size,content.Visible=UDim2.new(),UDim2.fromScale(1,1),true
		end
		rows.Main.Visible=true
		footer.Visible=false
	end
	do
		local statusCard=card(settings,"LocalConfigStatus",62,164)
		local status=label(statusCard,Config.localStore.status,11)
		status.Position,status.Size=UDim2.fromOffset(12,8),UDim2.new(1,-24,1,-16)
		status.TextWrapped=true;status.TextTruncate=Enum.TextTruncate.None
		status:SetAttribute("UserText",true)
		Config.storageChanged=function(message) status.Text=message end
		local save=button(card(settings,"SaveLocalNow",36,162),"Sauvegarder sur cet appareil")
		connect(save.Activated,function() Config.flushLocal(true) end)
		local restore=button(card(settings,"RestoreLocalNow",36,163),"Restaurer la configuration locale")
		connect(restore.Activated,function()
			if not Config.restoreLocal() then Config.setStorageStatus("Aucune configuration locale valide disponible.") end
		end)
	end

	do
		-- Session tools: local telemetry, stopwatch and a single place-scoped bookmark.
		local list=listFor("Tools")
		heading(list,"Outils de session","Chronometre, reperes et informations locales.")
		local status=label(list,"Pret. Aucun envoi de donnees.",10,Theme.SubText)
		status.Name,status.Size,status.LayoutOrder="ToolsStatus",UDim2.new(1,0,0,38),1
		status.TextWrapped=true;status:SetAttribute("UserText",true)
		local function note(text) status.Text=text end
		local function action(name,text,order,callback)
			local b=button(card(list,name,36,order),text)
			b:SetAttribute("UserText",true)
			connect(b.Activated,callback)
			return b
		end
		local function info(name,height,order)
			local frame=card(list,name,height,order)
			local text=label(frame,"",11)
			text.Position,text.Size=UDim2.fromOffset(12,8),UDim2.new(1,-24,1,-16)
			text.TextWrapped,text.TextTruncate=true,Enum.TextTruncate.None
			text.TextYAlignment=Enum.TextYAlignment.Top
			text:SetAttribute("UserText",true)
			return text,frame
		end
		local function copy(text)
			if type(setclipboard)~="function" then note("Presse-papiers indisponible.");return false end
			local ok=pcall(setclipboard,text)
			note(ok and "Copie dans le presse-papiers." or "Copie impossible.")
			return ok
		end
		local function rootPart()
			local char=player.Character
			return char and char:FindFirstChild("HumanoidRootPart")
		end
		local function clock(seconds)
			seconds=math.max(0,seconds)
			local minutes=math.floor(seconds/60)
			return string.format("%02d:%02d.%02d",minutes,math.floor(seconds)%60,math.floor(seconds*100)%100)
		end
		local started=os.clock()

		section(list,"POSITION ET SESSION",20)
		local telemetry=info("SessionTelemetry",142,21)
		local frameTime,frameCount,fps,minFps,maxFps=0,0,nil,nil,nil
		local decimals=1
		local function coordinates(position)
			local format="%."..decimals.."f"
			return string.format("X "..format.."  Y "..format.."  Z "..format,position.X,position.Y,position.Z)
		end
		local precision
		local function setPrecision(value)
			local validated=Config.number(value,0,2);assert(validated%1==0,"Integer expected");decimals=validated
			if precision then precision.Text="Precision des coordonnees : "..decimals.." decimale(s)" end
		end
		precision=action("CoordinatePrecision","",22,function() setPrecision((decimals+1)%3) end)
		setPrecision(1)
		Config.bind("tools.decimals",function() return decimals end,setPrecision)
		action("CopyCoordinates","Copier mes coordonnees",23,function()
			local part=rootPart();if not part then note("Personnage indisponible.");return end
			copy(coordinates(part.Position))
		end)
		action("CopyVector","Copier la position en Vector3",24,function()
			local part=rootPart();if not part then note("Personnage indisponible.");return end
			local p=part.Position;copy(string.format("Vector3.new(%.3f, %.3f, %.3f)",p.X,p.Y,p.Z))
		end)
		action("ResetFpsStats","Reinitialiser les statistiques FPS",25,function()
			frameTime,frameCount,fps,minFps,maxFps=0,0,nil,nil,nil
			note("Statistiques FPS remises a zero.")
		end)

		section(list,"REPERE PERSONNEL",30)
		local bookmark=nil
		local markerEnabled=false
		local marker,billboardText=nil,nil
		local colors={Cyan=Color3.fromRGB(95,220,238),Rose=Color3.fromRGB(245,125,185),Or=Color3.fromRGB(245,205,95)}
		local colorName="Cyan"
		local bookmarkInfo=info("BookmarkInfo",58,31)
		local function clearMarker()
			if marker then marker:Destroy();marker=nil;billboardText=nil end
		end
		local function validHere() return bookmark and bookmark.place==game.PlaceId end
		local function bookmarkPosition() return Vector3.new(bookmark.x,bookmark.y,bookmark.z) end
		local function refreshMarker()
			clearMarker()
			if unloaded or not markerEnabled or not validHere() then return end
			marker=Instance.new("Part")
			marker.Name,marker.Anchored="TiagoPersonalBookmark",true
			marker.CanCollide,marker.CanTouch,marker.CanQuery=false,false,false
			marker.Shape,marker.Material=Enum.PartType.Ball,Enum.Material.Neon
			marker.Size,marker.Position=Vector3.new(.65,.65,.65),bookmarkPosition()
			marker.Color,marker.Parent=colors[colorName],workspace
			local board=Instance.new("BillboardGui")
			board.Name,board.Size,board.StudsOffset="BookmarkLabel",UDim2.fromOffset(190,42),Vector3.new(0,2,0)
			board.AlwaysOnTop,board.MaxDistance,board.Adornee=false,5000,marker
			board.Parent=marker
			billboardText=label(board,"REPERE",12,colors[colorName])
			billboardText.Size,billboardText.TextXAlignment=UDim2.fromScale(1,1),Enum.TextXAlignment.Center
			billboardText:SetAttribute("UserText",true)
		end
		local function setBookmark(value)
			assert(type(value)=="table","Invalid bookmark")
			if next(value)==nil then bookmark=nil;refreshMarker();return end
			local place=Config.number(value.place,1,1e16);assert(place%1==0,"Invalid place")
			local nextBookmark={place=place,x=Config.number(value.x,-1e7,1e7),y=Config.number(value.y,-1e7,1e7),z=Config.number(value.z,-1e7,1e7)}
			bookmark=nextBookmark;refreshMarker()
		end
		Config.bind("tools.bookmark",function()
			return bookmark and {place=bookmark.place,x=bookmark.x,y=bookmark.y,z=bookmark.z} or {}
		end,setBookmark)
		action("SetBookmark","Memoriser ma position actuelle",32,function()
			local part=rootPart();if not part then note("Personnage indisponible.");return end
			local p=part.Position;setBookmark({place=game.PlaceId,x=p.X,y=p.Y,z=p.Z})
			note("Position memorisee pour ce jeu et incluse dans la sauvegarde locale.")
		end)
		local markerButton
		local function setMarkerEnabled(value)
			markerEnabled=Config.boolean(value)
			if markerButton then markerButton.Text=markerEnabled and "Masquer le repere 3D" or "Afficher le repere 3D" end
			refreshMarker()
		end
		markerButton=action("ToggleBookmark","Afficher le repere 3D",33,function() setMarkerEnabled(not markerEnabled) end)
		Config.bind("tools.marker",function() return markerEnabled end,setMarkerEnabled)
		local colorButton
		local function setColor(value)
			colorName=Config.choice(value,{"Cyan","Rose","Or"})
			if colorButton then colorButton.Text="Couleur du repere : "..colorName end
			refreshMarker()
		end
		colorButton=action("BookmarkColor","Couleur du repere : Cyan",34,function()
			local names={"Cyan","Rose","Or"};setColor(names[(table.find(names,colorName) or 1)%3+1])
		end)
		Config.bind("tools.markerColor",function() return colorName end,setColor)
		action("CopyBookmark","Copier la position memorisee",35,function()
			if not bookmark then note("Aucun repere memorise.");return end
			copy("PlaceId : "..tostring(bookmark.place).."\n"..coordinates(bookmarkPosition()))
		end)
		action("ClearBookmark","Effacer mon repere",36,function() setBookmark({});note("Repere efface.") end)
		personalControls.cleanupTools=clearMarker
		connect(gui.Destroying,clearMarker)

		section(list,"JEU ET SERVEUR",40)
		local serverInfo=info("ToolsServerInfo",74,41)
		serverInfo.Text="PlaceId : "..tostring(game.PlaceId).."\nJobId : "..tostring(game.JobId or "")
		action("ToolsCopyPlace","Copier le lien du jeu",42,function() copy("https://www.roblox.com/games/"..tostring(game.PlaceId)) end)
		action("ToolsCopyServer","Copier le Job ID du serveur",43,function()
			if not game.JobId or game.JobId=="" then note("Ce serveur n'a pas de Job ID disponible.");return end
			copy(game.JobId)
		end)
		action("ToolsCopySession","Copier le resume de la session",44,function()
			local part=rootPart()
			copy(string.format("PlaceId : %s\nJobId : %s\nSession : %s\nJoueurs : %d\nPosition : %s",tostring(game.PlaceId),tostring(game.JobId or ""),clock(os.clock()-started),#Players:GetPlayers(),part and coordinates(part.Position) or "indisponible"))
		end)
		local accumulated=0
		connect(RunService.RenderStepped,function(dt)
			if unloaded then return end
			if dt>0 and dt<1 then
				frameTime,frameCount=frameTime+dt,frameCount+1
				if frameTime>=1 then
					fps=frameCount/frameTime
					minFps=minFps and math.min(minFps,fps) or fps;maxFps=maxFps and math.max(maxFps,fps) or fps
					frameTime,frameCount=0,0
				end
			end
			accumulated=accumulated+math.max(0,dt)
			if accumulated<.2 then return end;accumulated=0
			local visible=pages.Tools.Visible and main.Visible and not minimized
			if not visible and not marker then return end
			local part=rootPart()
			if billboardText and part and validHere() then
				billboardText.Text=string.format("REPERE / %.0f studs",(part.Position-bookmarkPosition()).Magnitude)
			end
			if not visible then return end
			local position=part and coordinates(part.Position) or "Personnage indisponible"
			local speed=part and part.AssemblyLinearVelocity.Magnitude or 0
			local headingText="--"
			if part then
				local forward=part.CFrame.LookVector
				local angle=math.deg(math.atan2(-forward.X,-forward.Z))%360
				local directions={"N","NO","O","SO","S","SE","E","NE"}
				headingText=string.format("%s / %.0f deg",directions[math.floor((angle+22.5)/45)%8+1],angle)
			end
			telemetry.Text=string.format("Session : %s\nFPS : %s / min %s / max %s\n%s\nVitesse : %.1f studs/s\nDirection : %s\nJoueurs : %d",clock(os.clock()-started),fps and string.format("%.0f",fps) or "--",minFps and string.format("%.0f",minFps) or "--",maxFps and string.format("%.0f",maxFps) or "--",position,speed,headingText,#Players:GetPlayers())
			if not bookmark then bookmarkInfo.Text="Aucun repere memorise."
			elseif not validHere() then bookmarkInfo.Text="Repere enregistre pour un autre jeu ("..tostring(bookmark.place)..")."
			elseif part then bookmarkInfo.Text=coordinates(bookmarkPosition())..string.format("\nDistance : %.1f studs",(part.Position-bookmarkPosition()).Magnitude)
			else bookmarkInfo.Text="Repere sauvegarde / personnage indisponible." end
		end)
	end

	-- Recovery controls and an on-demand API report; no background network requests.
	do
		local reset=button(card(settings,"ResetAllPreferences",36,165),"Reinitialiser tous les reglages")
		local undo=button(card(settings,"UndoPreferencesReset",36,166),"Annuler la derniere reinitialisation")
		undo.Parent.Visible=false
		local deadline=0
		reset:SetAttribute("UserText",true)
		connect(reset.Activated,function()
			local now=os.clock()
			if now>=deadline then
				deadline=now+5
				reset.Text="Confirmer la reinitialisation (5 s)"
				local stamp=deadline
				task.delay(5,function()
					if not unloaded and deadline==stamp then deadline=0;reset.Text="Reinitialiser tous les reglages" end
				end)
				return
			end
			deadline=0;reset.Text="Reinitialiser tous les reglages"
			local ok,message=Config.resetDefaults()
			Config.setStorageStatus(message)
			undo.Parent.Visible=ok or Config.beforeReset~=nil
		end)
		connect(undo.Activated,function()
			local ok,message=Config.undoReset()
			Config.setStorageStatus(message)
			if ok then undo.Parent.Visible=false end
		end)
		local report=label(card(settings,"LocalDiagnostics",190,182),Config.capabilities(),10)
		report.Position,report.Size=UDim2.fromOffset(12,8),UDim2.new(1,-24,1,-16)
		report.TextWrapped,report.TextTruncate=true,Enum.TextTruncate.None
		report.TextYAlignment=Enum.TextYAlignment.Top
		report:SetAttribute("UserText",true)
		local refresh=button(card(settings,"RefreshDiagnostics",36,183),"Actualiser le diagnostic")
		connect(refresh.Activated,function() report.Text=Config.capabilities() end)
		local copy=button(card(settings,"CopyDiagnostics",36,184),"Copier le diagnostic")
		connect(copy.Activated,function()
			if type(setclipboard)~="function" then Config.setStorageStatus("Presse-papiers indisponible.");return end
			local ok=pcall(setclipboard,Config.capabilities())
			Config.setStorageStatus(ok and "Diagnostic copie dans le presse-papiers." or "Copie du diagnostic impossible.")
		end)
	end

	do
	-- Workspace commands share the preference registry with profiles and shortcuts.
	Config.history={};Config.historyRevision=0
	Config.optionTitles={}
	function Config.notify(message,kind)
		message=tostring(message):sub(1,700)
		local previous=Config.history[#Config.history]
		if previous and previous.message==message and os.clock()-previous.clock<2 then return end
		Config.history[#Config.history+1]={message=message,kind=kind or "info",clock=os.clock(),time=os.date("%H:%M:%S")}
		if #Config.history>100 then table.remove(Config.history,1) end
		Config.historyRevision=Config.historyRevision+1
	end
	local storageStatus=Config.setStorageStatus
	Config.setStorageStatus=function(message)
		storageStatus(message)
		Config.notify(message,message:lower():find("impossible",1,true) and "warning" or "info")
	end
	local keyNames={["keys.menu"]="Menu",["keys.freecam"]="Freecam",["personal.movement.bind"]="Fly",["aim.binding"]="Aim"}
	function Config.validateKeySnapshot(proposed)
		local used={}
		local function value(key)
			if proposed[key]~=nil then return proposed[key] end
			local binding=Config.bindings[key];return binding and binding.get()
		end
		local function claim(name,title)
			if not name then return true end
			if used[name] then return false,"Conflit : "..name.." est utilise par "..used[name].." et "..title.."." end
			used[name]=title;return true
		end
		for _,key in ipairs({"keys.menu","keys.freecam","personal.movement.bind","aim.binding"}) do
			local v=value(key)
			local name=key=="aim.binding" and type(v)=="table" and v.kind=="KeyCode" and v.name or (key~="aim.binding" and type(v)=="string" and v or nil)
			local ok,message=claim(name,keyNames[key]);if not ok then return false,message end
		end
		local custom=value("keys.custom")
		if type(custom)=="table" then
			for name,action in pairs(custom) do
				local ok,message=claim(name,tostring(action));if not ok then return false,message end
			end
		end
		return true
	end
	function Config.checkKeyAssignment(key,value)
		if not keyNames[key] and key~="keys.custom" then return true end
		if Config.keyPlan then return true end
		return Config.validateKeySnapshot({[key]=value})
	end
	function Config.tryKey(key,value)
		local ok,message=pcall(Config.bindings[key].set,value)
		if not ok then Config.setStorageStatus(tostring(message));return false end
		Config.notify("Raccourci modifie : "..(keyNames[key] or key));return true
	end
	Config.features={
		{"aim.enabled","Aim",false},{"aim.silent","Silent Aim",false},{"esp.enabled","ESP",false},{"esp.preview","Apercu ESP",false},
		{"personal.movement.mode","Mouvement","Off"},{"personal.freecam","Freecam",false},
		{"personal.invisibility","Fantôme / invisibilité",false},{"utility.noclip","Noclip",false},
		{"utility.antiAfk","Anti-AFK",false},{"utility.fullbright","Fullbright",false},
		{"personal.character.walkOn","Vitesse personnalisee",false},{"personal.character.jumpOn","Saut personnalise",false},
		{"personal.character.infinite","Infinite Jump",false},{"personal.crosshair","Reticule",false},
		{"fx.mode","Effets","Off"},{"profile.avatarSkin","Skin","Default"},{"profile.nickname","Pseudo personnalise",""},
		{"tools.marker","Repere 3D",false},{"startup.autoload","Autoload",false},{"world.sky","Ciel personnalise",""},
	}
	function Config.activeFeatures()
		local list={}
		for _,entry in ipairs(Config.features) do
			local binding=Config.bindings[entry[1]]
			if binding then
				local ok,value=pcall(binding.get)
				if ok and value~=entry[3] then list[#list+1]=entry[2]..(type(value)=="string" and " / "..value or "") end
			end
		end
		return list
	end
	function Config.disableAll()
		local ignored=0
		for _,entry in ipairs(Config.features) do
			local b=Config.bindings[entry[1]]
			if b then
				local read,current=pcall(b.get)
				if not read then ignored=ignored+1 elseif current~=entry[3] then
					local ok=pcall(b.set,entry[3]);local checked,after=pcall(b.get)
					if not ok or not checked or after~=entry[3] then ignored=ignored+1 end
				end
			end
		end
		pcall(stopSpectate);pcall(stopFollow);pcall(personalControls.resetAvatar)
		if Config.defaults and Config.bindings["personal.fov"] then pcall(Config.bindings["personal.fov"].set,Config.defaults.values["personal.fov"]) end
		Config.flushLocal(true)
		Config.notify(ignored==0 and "Fonctions desactivees." or ("Desactivation terminee / "..ignored.." erreurs."),ignored>0 and "warning" or "info")
		return ignored
	end
	Config.categoryGroups={
		{"Aim",{"aim."}},{"ESP",{"esp."}},{"Personnel",{"personal."}},
		{"Monde",{"world."}},{"Utilitaires",{"utility."}},{"Effets",{"fx."}},
		{"Profil",{"profile."}},{"Interface",{"interface."}},{"Raccourcis",{"keys."}},
		{"Audio",{"audio."}},{"Outils",{"tools."}},{"Demarrage",{"startup."}},
	}
	function Config.resetCategory(name)
		assert(Config.defaults,"Reglages initiaux indisponibles")
		local prefixes
		for _,entry in ipairs(Config.categoryGroups) do if entry[1]==name then prefixes=entry[2] end end
		assert(prefixes,"Categorie inconnue")
		local values={}
		for key,value in pairs(Config.defaults.values) do
			for _,prefix in ipairs(prefixes) do if key:sub(1,#prefix)==prefix then values[key]=value end end
		end
		local count,ignored=Config.apply({version=1,values=values})
		Config.flushLocal(true);Config.notify(string.format("%s reinitialise : %d options, %d ignorees.",name,count,ignored))
		return count,ignored
	end
	local watched=setmetatable({}, {__mode="k"})
	local function watch(object)
		if watched[object] or not object:IsA("TextLabel") or not object.Name:lower():find("status",1,true) then return end
		watched[object]=true
		connect(object:GetPropertyChangedSignal("Text"),function()
			local text=object.Text;local lower=text:lower()
			if lower:find("impossible",1,true) or lower:find("erreur",1,true) or lower:find("indisponible",1,true) or lower:find("conflit",1,true) or lower:find("refuse",1,true) then Config.notify(text,"warning") end
		end)
	end
	for _,object in ipairs(main:GetDescendants()) do watch(object) end
	connect(main.DescendantAdded,watch)
	end

	do
	local enabled,side=true,"Droite"
	local show=button(card(settings,"ActiveHUDEnabled",36,23),"Barre du haut : ON")
	local function setEnabled(value)
		enabled=Config.boolean(value);show.Text=enabled and "Barre du haut : ON" or "Barre du haut : OFF"
	end
	connect(show.Activated,function() Config.bindings["interface.activeHUD"].set(not enabled) end)
	Config.bind("interface.activeHUD",function() return enabled end,setEnabled)
	Config.bind("interface.activeHUDSide",function() return side end,function(value) side=Config.choice(value,{"Gauche","Droite"}) end)
	connect(button(card(settings,"DisableEveryFeature",38,25),"Desactiver toutes les fonctions").Activated,Config.disableAll)
	local last,elapsed={},0
	connect(RunService.Heartbeat,function(dt)
		elapsed+=dt;if elapsed<.4 or unloaded then return end;elapsed=0
		for key,binding in pairs(Config.bindings) do
			local ok,value=pcall(binding.get)
			if ok and type(value)=="boolean" then
				if last[key]~=nil and last[key]~=value then
					Config.notify((Config.optionTitles[key] or key:gsub("%."," / "))..(value and " : activé" or " : désactivé"))
				end
				last[key]=value
			end
		end
	end)
	end

	do
	-- Window scale and resize preserve viewport fitting and theme-specific dimensions.
	local sizeSlider=slider(settings,"InterfaceScale","Taille de l'interface",65,135,100,19,function(v)
		gui:SetAttribute("InterfaceScale",v/100);refreshWindowFit()
	end)
	Config.bind("interface.scale",function() return gui:GetAttribute("InterfaceScale") or 1 end,function(v)
		v=Config.number(v,.65,1.35);gui:SetAttribute("InterfaceScale",v);sizeSlider.set(v*100,false);refreshWindowFit()
	end)
	Config.applyDimensions=function()
		local theme=gui:GetAttribute("Theme") or 1
		local custom=Config.windowDimensions[tostring(theme)]
		WIDTH,HEIGHT=custom and custom.width or (theme==2 and 600 or 780),custom and custom.height or (theme==2 and 680 or 650)
		main.Size=UDim2.fromOffset(WIDTH,HEIGHT);refreshInterfaceLayout();refreshWindowFit()
	end
	Config.bind("interface.dimensions",function()
		local result={};for k,v in pairs(Config.windowDimensions) do result[k]={width=v.width,height=v.height} end;return result
	end,function(value)
		assert(type(value)=="table","Dimensions invalides")
		local nextSizes={}
		for key,entry in pairs(value) do
			assert((key=="1" or key=="2") and type(entry)=="table","Theme invalide")
			nextSizes[key]={width=Config.number(entry.width,540,1280),height=Config.number(entry.height,480,950)}
		end
		Config.windowDimensions=nextSizes;Config.applyDimensions()
	end,64)
	local grip=Instance.new("TextButton")
	grip.Name,grip.Text,grip.Size,grip.Position="WindowResizeGrip","//",UDim2.fromOffset(28,25),UDim2.new(1,-30,1,-28)
	grip.BackgroundTransparency,grip.TextColor3,grip.Font,grip.TextSize,grip.ZIndex,grip.Parent=1,Theme.SubText,Enum.Font.GothamBold,15,30,main
	grip:SetAttribute("UserText",true)
	local dragging=nil
	local function finish()
		if not dragging then return end
		dragging=nil;gui:SetAttribute("Resizing",false);refreshWindowFit()
	end
	connect(grip.InputBegan,function(input)
		if input.UserInputType~=Enum.UserInputType.MouseButton1 and input.UserInputType~=Enum.UserInputType.Touch then return end
		dragging={input=input,origin=input.Position,width=WIDTH,height=HEIGHT,ratio=math.max(.1,scale.Scale),position=main.Position}
		gui:SetAttribute("Resizing",true)
	end)
	connect(UserInputService.InputChanged,function(input)
		local d=dragging;if not d then return end
		if input~=d.input and not (d.input.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement) then return end
		local delta=input.Position-d.origin
		local width,height=math.clamp(d.width+delta.X/d.ratio,540,1280),math.clamp(d.height+delta.Y/d.ratio,480,950)
		main.Position=UDim2.new(d.position.X.Scale,d.position.X.Offset+(width-d.width)*d.ratio/2,d.position.Y.Scale,d.position.Y.Offset+(height-d.height)*d.ratio/2)
		Config.windowDimensions[tostring(gui:GetAttribute("Theme") or 1)]={width=width,height=height};Config.applyDimensions()
	end)
	connect(UserInputService.InputEnded,function(input) if dragging and (input==dragging.input or input.UserInputType==Enum.UserInputType.MouseButton1) then finish() end end)
	connect(UserInputService.WindowFocusReleased,finish)
	connect(gui.Destroying,finish)
	local reset=button(card(settings,"ResetWindowDimensions",36,20),"Retablir la taille de la fenetre")
	connect(reset.Activated,function()
		Config.windowDimensions={};Config.bindings["interface.scale"].set(1);Config.applyDimensions()
	end)
	end

	do
	-- Category resets and notification history are reachable from settings.
	local group,index,deadline="Aim",1,0
	local choose=button(card(settings,"ChooseResetCategory",36,167),"Categorie a reinitialiser : Aim")
	local reset=button(card(settings,"ResetSelectedCategory",36,168),"Reinitialiser cette categorie")
	connect(choose.Activated,function()
		index=index%#Config.categoryGroups+1;group=Config.categoryGroups[index][1];deadline=0
		choose.Text="Categorie a reinitialiser : "..group;reset.Text="Reinitialiser cette categorie"
	end)
	connect(reset.Activated,function()
		if os.clock()>=deadline then
			deadline=os.clock()+5;reset.Text="Confirmer : "..group.." (5 s)"
			local stamp=deadline;task.delay(5,function() if not unloaded and deadline==stamp then deadline=0;reset.Text="Reinitialiser cette categorie" end end);return
		end
		deadline=0;reset.Text="Reinitialiser cette categorie"
		local ok,message=pcall(Config.resetCategory,group)
		if not ok then Config.setStorageStatus(tostring(message)) end
	end)
	local export=button(card(settings,"OpenPortableConfig",36,169),"Import / export de configuration par texte  >")
	connect(export.Activated,Config.openProfiles)
	local history=Instance.new("CanvasGroup")
	history.Name,history.Size,history.BackgroundTransparency,history.Visible,history.Parent="NotificationHistory",UDim2.fromScale(1,1),1,false,settingsPage
	local list=listFor("Historique",history)
	heading(list,"Historique","100 derniers evenements de cette session.")
	local back=button(card(list,"CloseHistory",36,-1),"< Retour aux reglages")
	local clear=button(card(list,"ClearHistory",36,1),"Effacer l'historique")
	local rows={};local revision=-1
	local function render()
		if revision==Config.historyRevision then return end;revision=Config.historyRevision
		for _,row in ipairs(rows) do row:Destroy() end;rows={}
		for i=#Config.history,1,-1 do
			local event=Config.history[i]
			local row=card(list,"HistoryEvent",72,#Config.history-i+3);rows[#rows+1]=row
			local text=label(row,event.time.." / "..event.kind.."\n"..event.message,10)
			text.Position,text.Size,text.TextWrapped=UDim2.fromOffset(10,6),UDim2.new(1,-20,1,-12),true
			text.TextTruncate=Enum.TextTruncate.None;text:SetAttribute("UserText",true)
		end
	end
	local open=button(card(settings,"OpenNotificationHistory",36,185),"Historique des notifications  >")
	connect(open.Activated,function() Config.closeProfiles();settings.Visible=false;history.Visible=true;render() end)
	connect(back.Activated,function() history.Visible=false;settings.Visible=true end)
	connect(clear.Activated,function() Config.history={};Config.historyRevision=Config.historyRevision+1;render() end)
	connect(pages.Menu:GetPropertyChangedSignal("Visible"),function() if not pages.Menu.Visible then history.Visible=false;settings.Visible=true end end)
	local elapsed=0
	connect(RunService.Heartbeat,function(dt) elapsed=elapsed+dt;if elapsed>=.6 then elapsed=0;if history.Visible then render() end end end)
	end

	do
	-- Search indexes option cards once per opening, excluding dynamic server/player lists.
	local modal=Instance.new("Frame")
	modal.Name,modal.AnchorPoint,modal.Position,modal.Size="GlobalOptionSearch",Vector2.new(.5,.5),UDim2.fromScale(.5,.5),UDim2.new(.8,0,.75,0)
	modal.BackgroundColor3,modal.BorderSizePixel,modal.ZIndex,modal.Visible,modal.Parent=Theme.Background,0,90,false,gui
	corner(modal,12);stroke(modal,Theme.BorderHi,1)
	local box=Instance.new("TextBox")
	box.Name,box.Position,box.Size="GlobalSearchInput",UDim2.fromOffset(12,12),UDim2.new(1,-62,0,36)
	box.Text,box.PlaceholderText,box.ClearTextOnFocus="","Rechercher une option : vitesse, silent, couleur...",false
	box.Font,box.TextSize,box.TextColor3,box.BackgroundColor3,box.ZIndex,box.Parent=Enum.Font.GothamMedium,12,Theme.Text,Theme.Button,92,modal
	corner(box,8)
	local close=Instance.new("TextButton")
	close.Text,close.Position,close.Size,close.BackgroundTransparency,close.TextColor3,close.ZIndex,close.Parent="X",UDim2.new(1,-44,0,12),UDim2.fromOffset(32,36),1,Theme.Text,93,modal
	local results=Instance.new("ScrollingFrame")
	results.Name,results.Position,results.Size="GlobalSearchResults",UDim2.fromOffset(12,58),UDim2.new(1,-24,1,-70)
	results.BackgroundTransparency,results.BorderSizePixel,results.ScrollBarThickness,results.AutomaticCanvasSize,results.CanvasSize,results.ZIndex,results.Parent=1,0,3,Enum.AutomaticSize.Y,UDim2.new(),91,modal
	local layout=Instance.new("UIListLayout");layout.Padding,layout.SortOrder,layout.Parent=UDim.new(0,7),Enum.SortOrder.LayoutOrder,results
	local index,resultRows={},{}
	local function normalize(text)
		text=text:lower();for a,b in pairs({["é"]="e",["è"]="e",["ê"]="e",["à"]="a",["î"]="i",["ô"]="o",["ù"]="u",["ç"]="c"}) do text=text:gsub(a,b) end;return text
	end
	Config.normalizeSearch=normalize
	local explanations={
		SaveConfig="Enregistre les reglages sous le nom saisi dans tes configurations.",LoadConfig="Applique la configuration selectionnee. Les conflits de touches sont refuses.",DeleteConfig="Supprime la configuration nommee selectionnee.",
		ImportConfig="Applique le JSON saisi. Les donnees trop volumineuses ou incompatibles sont refusees.",ExportConfig="Prepare le JSON de tes reglages et le copie, ou le selectionne pour Ctrl+C.",
		SetBookmark="Memorise ta position pour ce jeu. Le repere est conserve dans la configuration locale.",ToggleBookmark="Affiche ou masque un marqueur local a la position memorisee.",
		enabled="Active ou desactive cette fonction.",silent="Redirige les rayons compatibles sans deplacer la camera.",silentMethod="Choisit les API de rayons utilisees. Auto couvre Raycast et les anciennes API Ray.",
		radius="Distance maximale entre une cible et le centre de l'ecran, en pixels.",smooth="Adoucit la rotation de camera vers la cible.",wallCheck="Ecarte les cibles masquees par les obstacles.",teamCheck="Ecarte les joueurs de la meme equipe.",
		binding="Touche d'activation du ciblage. Les conflits sont refuses.",mode="Maintenir : garder la touche appuyee. Basculer : un appui active, un autre arrete.",
		InterfaceScale="Agrandit ou reduit le menu. La taille reste limitee par l'ecran.",WindowResizeGrip="Glisse ce coin pour redimensionner la fenetre. Chaque theme conserve sa taille.",
		GlassAmount="Regle la transparence des panneaux.",DisableEveryFeature="Arrete les fonctions de jeu, effets, skins et autoload. Le menu reste accessible.",
		ActiveHUDEnabled="Affiche les fonctions actives dans un panneau independant du menu.",ActiveHUDCorner="Place le panneau en haut a gauche ou a droite.",
		OpenPortableConfig="Ouvre l'editeur JSON pour copier ou importer tes reglages.",ResetSelectedCategory="Retablit seulement les valeurs initiales de la categorie choisie. Deux clics sont requis.",
		Autoload="Prepare la relance apres teleportation ou reconnexion si l'executeur le permet.",
	}
	local function caption(row)
		for _,item in ipairs(row:GetDescendants()) do
			if (item:IsA("TextLabel") or item:IsA("TextButton")) and item.Text~="" and #item.Text>2 then return item.Text:sub(1,100) end
		end
		return row.Name
	end
	local function build()
		index={}
		for _,name in ipairs(tabNames) do
			for _,row in ipairs(pages[name]:GetDescendants()) do
				if row:IsA("Frame") and row.Parent and row.Parent:IsA("ScrollingFrame") and not row.Name:find("^Server_") and row.Name~="HistoryEvent" then
					local text=caption(row);local key=row:GetAttribute("ConfigKey")
					local entry={row=row,page=name,title=text,search=normalize(text.." "..row.Name:gsub("(%l)(%u)","%1 %2").." "..(key or ""))}
					index[#index+1]=entry
					if key and (name=="Aim" or name=="ESP") then Config.optionTitles[name:lower().."."..key]=text end
					row:SetAttribute("OptionTooltip",explanations[key] or explanations[row.Name] or ("Option de "..tabButtons[name].Text.." : "..text..". Les reglages de configuration sont sauvegardes automatiquement."))
				end
			end
		end
	end
	local function hide() modal.Visible=false;box:ReleaseFocus() end
	local function jump(entry)
		hide()
		if entry.reveal then
			if entry.row.Parent then local ok,err=pcall(entry.reveal);if not ok and Config.notify then Config.notify(tostring(err):sub(1,120)) end end
			return
		end
		if Config.revealOption then Config.revealOption(entry.row) end
		if not entry.row.Parent then return end
		selectTab(entry.page,table.find(tabNames,entry.page))
		if entry.page=="Scripts" then
			local surface=Config.gameScriptsSurface
			if surface and surface.list then surface.list.CanvasPosition=Vector2.zero end
		end
		if entry.page=="Main" then
			if Config.revealPersonalRow then Config.revealPersonalRow(entry.row) elseif Config.showAllPersonal then Config.showAllPersonal() end
		end
		if entry.page=="Menu" then
			local editor=pages.Menu:FindFirstChild("ConfigEditor")
			if editor and entry.row:IsDescendantOf(editor) then Config.openProfiles() else Config.closeProfiles() end
		end
		if entry.page=="Aim" and Config.openAimCategory then
			local key=entry.row:GetAttribute("ConfigKey")
			local rank=entry.row.LayoutOrder
			Config.openAimCategory((key=="silent" or key=="silentMethod" or rank>=40) and "Silent Aim" or (rank>=10 and rank<20 or rank>=30 and rank<40) and "Ciblage" or "Camera")
		end
		task.delay(.25,function()
			if unloaded or not entry.row.Parent then return end
			local scroll=entry.row.Parent
			if scroll:IsA("ScrollingFrame") and scroll.AbsoluteSize.Y>0 then
				local ratio=math.max(.1,scale.Scale)
				local y=scroll.CanvasPosition.Y+(entry.row.AbsolutePosition.Y-scroll.AbsolutePosition.Y)/ratio-8
				local maxY=math.max(0,scroll.AbsoluteCanvasSize.Y-scroll.AbsoluteSize.Y/ratio)
				tween(scroll,.25,{CanvasPosition=Vector2.new(0,math.clamp(y,0,maxY))})
			end
			local highlight=stroke(entry.row,Color3.fromRGB(100,220,235),2)
			tween(highlight,1,{Transparency=1});task.delay(1.1,function() highlight:Destroy() end)
		end)
	end
	Config.jumpToOption=jump
	local function render()
		for _,row in ipairs(resultRows) do row:Destroy() end;resultRows={}
		local query=normalize(box.Text:sub(1,100)):match("^%s*(.-)%s*$")
		local found=0
		for _,entry in ipairs(index) do
			if query=="" or entry.search:find(query,1,true) then
				found=found+1;if found>60 then break end
				local b=Instance.new("TextButton")
				b.Name,b.Text="SearchResult",(tabButtons[entry.page] and tabButtons[entry.page].Text or entry.page).."  >  "..entry.title
				b.Size,b.BackgroundColor3,b.BorderSizePixel,b.TextColor3=UDim2.new(1,-6,0,42),Theme.Button,0,Theme.Text
				b.TextSize,b.Font,b.TextWrapped,b.ZIndex,b.LayoutOrder,b.Parent=11,Enum.Font.GothamMedium,true,92,found,results
				corner(b,7);resultRows[#resultRows+1]=b
				b.Activated:Once(function() jump(entry) end)
			end
		end
		if found==0 then
			local text=label(results,"Aucune option trouvee.",12);text.Size,text.ZIndex=UDim2.new(1,0,0,40),92;resultRows[#resultRows+1]=text
		end
		results.CanvasPosition=Vector2.zero
	end
	Config.openSearch=function()
		if Config.hideTooltip then Config.hideTooltip() end;build();modal.BackgroundColor3=Theme.Background;modal.Visible=true;box.Text="";render();box:CaptureFocus()
	end
	Config.searchEntries=function() build();return index end
	connect(box:GetPropertyChangedSignal("Text"),render)
	connect(close.Activated,hide)
	connect(UserInputService.InputBegan,function(input) if modal.Visible and input.KeyCode==Enum.KeyCode.Escape then hide() end end)
	local open=button(card(settings,"OpenGlobalSearch",36,21),"Rechercher dans toutes les options  >")
	connect(open.Activated,Config.openSearch)
	local shortcut=Instance.new("TextButton")
	shortcut.Name,shortcut.Text,shortcut.Size,shortcut.Position="QuickOptionSearch","Rechercher",UDim2.fromOffset(90,26),UDim2.new(1,-146,0,17)
	shortcut.BackgroundColor3,shortcut.TextColor3,shortcut.Font,shortcut.TextSize,shortcut.ZIndex,shortcut.Parent=Theme.Button,Theme.Text,Enum.Font.GothamMedium,10,23,main
	corner(shortcut,7);connect(shortcut.Activated,Config.openSearch)
	-- Tooltips use one shared surface; hover listeners are registered only once per card.
	local tip=Instance.new("TextLabel")
	tip.Name,tip.Size,tip.BackgroundColor3,tip.TextColor3,tip.TextSize,tip.Font="OptionTooltip",UDim2.fromOffset(290,84),Theme.Background,Theme.Text,11,Enum.Font.GothamMedium
	tip.TextWrapped,tip.Visible,tip.ZIndex,tip.Parent=true,false,110,gui;corner(tip,8);stroke(tip,Theme.BorderHi,1)
	local pad=Instance.new("UIPadding");pad.PaddingLeft,pad.PaddingRight,pad.PaddingTop,pad.PaddingBottom=UDim.new(0,10),UDim.new(0,10),UDim.new(0,8),UDim.new(0,8);pad.Parent=tip
	local tooltipEnabled=true;local revision=0
	Config.hideTooltip=function() revision=revision+1;tip.Visible=false end
	connect(main:GetPropertyChangedSignal("Visible"),Config.hideTooltip)
	local wired=setmetatable({}, {__mode="k"})
	local function attach(row)
		if wired[row] or not row:IsA("GuiObject") then return end;wired[row]=true
		connect(row.MouseEnter,function()
			revision=revision+1;local token=revision
			task.delay(.5,function()
				if unloaded or minimized or not main.Visible or not tooltipEnabled or revision~=token or not row.Parent or modal.Visible then return end
				local description=row:GetAttribute("OptionTooltip");if not description then return end
				local mouse=UserInputService:GetMouseLocation();local viewport=gui.AbsoluteSize
				tip.Text=description;tip.Size=UDim2.fromOffset(math.min(290,math.max(120,viewport.X-20)),84)
				tip.Position=UDim2.fromOffset(math.clamp(mouse.X+14,8,math.max(8,viewport.X-tip.Size.X.Offset-8)),math.clamp(mouse.Y+16,8,math.max(8,viewport.Y-92)))
				tip.BackgroundColor3,tip.TextColor3,tip.Visible=Theme.Background,Theme.Text,true
			end)
		end)
		connect(row.MouseLeave,function() revision=revision+1;tip.Visible=false end)
	end
	build();for _,entry in ipairs(index) do attach(entry.row) end
	local resize=main:FindFirstChild("WindowResizeGrip")
	if resize then resize:SetAttribute("OptionTooltip",explanations.WindowResizeGrip);attach(resize) end
	local tips=button(card(settings,"TooltipsEnabled",36,22),"Infobulles : ON")
	Config.bind("interface.tooltips",function() return tooltipEnabled end,function(v)
		tooltipEnabled=Config.boolean(v);tips.Text=tooltipEnabled and "Infobulles : ON" or "Infobulles : OFF";revision=revision+1;tip.Visible=false
	end)
	connect(tips.Activated,function() Config.bindings["interface.tooltips"].set(not tooltipEnabled) end)
	end

	do
	-- TIAGO / Dock. The view owns navigation; existing bindings own game state.
	local C={bg=Color3.fromRGB(10,10,11),sub=Color3.fromRGB(21,21,23),surface=Color3.fromRGB(21,21,23),hover=Color3.fromRGB(31,31,34),line=Color3.fromRGB(40,40,45),subtle=Color3.fromRGB(27,27,31),text=Color3.fromRGB(244,244,245),secondary=Color3.fromRGB(196,196,202),muted=Color3.fromRGB(124,124,134),accent=Color3.fromRGB(228,228,231),tint=Color3.fromRGB(31,31,34),green=Color3.fromRGB(196,196,202)}
	Theme.Background,Theme.Element,Theme.Button,Theme.ButtonHi=C.bg,C.surface,C.surface,C.hover
	Theme.Text,Theme.SubText,Theme.Border,Theme.BorderHi,Theme.Pill=C.text,C.secondary,C.line,C.accent,C.tint
	gui.DisplayOrder=2147483647
	-- Executor overlays and game menus share a predictable display layer.
	if not RunService:IsStudio() then pcall(function() gui.Parent=game:GetService("CoreGui") end) end
	-- Local inspection is available wherever this client interface runs.
	Config.canInspectExperience=function()
		return RunService:IsClient() and player ~= nil
	end
	local View={page="Home",dockRight=false,open=true,expanded=false,pinned=false,islandOpen=false,revision=0,started=os.clock(),last={Main="Main",ESP="ESP",Jeux="World",Utility="Utility",Menu="Menu"}}
	local groups={
        {id="Home",title="Recherche",icon="search",pages={"Home"}},
        {id="Main",title="Personnel",icon="user",pages={"Main"}},
        {id="Player",title="Joueurs",icon="people",pages={"Player"}},
        {id="Jeux",title="Session",icon="globe",pages={"World","Server"}},
        {id="Combat",title="Combat",icon="target",pages={"Aim"}},
        {id="ESP",title="Visuels",icon="eye",pages={"ESP","Effects"}},
        {id="Utility",title="Outils",icon="grid",pages={"Utility"}},
        {id="Library",title="Bibliothèque",icon="books",pages={"Scripts","Music"}},
        {id="Menu",title="Réglages",icon="settings",pages={"Menu","Keys"}},
    }
    if Config.canInspectExperience() then for _,group in ipairs(groups) do if group.id=="ESP" then table.insert(group.pages,3,"Inspection");break end end end
    local names={Inspection="Inspection",Music="Musique",Scripts="Scripts",Home="Accueil",Main="Personnage",Keys="Raccourcis",ESP="ESP",Aim="Combat",Effects="Effets",Jeux="Jeux",World="Monde",Server="Serveurs",Player="Joueurs",Utility="Outils",Tools="Outils",Menu="Réglages",Profil="Profil"}
	local owner={Profil=1}
	for i,g in ipairs(groups) do for _,name in ipairs(g.pages) do owner[name]=i end end
	for name,b in pairs(tabButtons) do b.Text=names[name] or name end
	local function make(class,parent,name,props)
		local obj=Instance.new(class);obj.Name=name
		for key,value in pairs(props or {}) do obj[key]=value end
		obj.Parent=parent;return obj
	end
	local function frame(parent,name,size,pos,color,radius)
		local f=make("Frame",parent,name,{Size=size,Position=pos or UDim2.new(),BackgroundColor3=color or C.surface,BorderSizePixel=0})
		if radius then corner(f,math.min(radius,10)) end;return f
	end
	local function text(parent,name,value,size,pos,dim,color)
		return make("TextLabel",parent,name,{Text=value,Font=Enum.Font.GothamMedium,TextSize=size or 12,TextColor3=color or C.text,BackgroundTransparency=1,Position=pos or UDim2.new(),Size=dim or UDim2.new(1,0,0,22),TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd})
	end
    local function press(parent,name,value,size,pos,callback)
        local b=make("TextButton",parent,name,{Text=value,Size=size,Position=pos or UDim2.new(),Font=Enum.Font.GothamMedium,TextSize=12,TextColor3=C.text,BackgroundColor3=C.surface,AutoButtonColor=false,BorderSizePixel=0})
        corner(b,6)
        local hovered=false
        local resting=C.surface
        local hoverTween
        local function selected()
            local checked=b:GetAttribute("Checked")
            if checked~=nil then return checked end
            return b:GetAttribute("Selected")
        end
        local function paint()
            resting=b:GetAttribute("SubCard") and (C.sub or C.surface) or C.surface
            if hoverTween then hoverTween:Cancel() end
            local active=selected()==true
            local flat=b:GetAttribute("ChromeItem")==true
            local danger=b:GetAttribute("Danger")==true and hovered
            local color=active and C.accent or danger and Color3.fromRGB(239,68,68) or flat and Color3.new(1,1,1) or hovered and C.hover or resting
            local alpha=flat and (active and .85 or hovered and .95 or 1) or (active and .85 or 0)
            local ink=danger and Color3.fromRGB(248,113,113) or (active or hovered) and C.text or flat and C.muted or C.text
            if b:GetAttribute("SolidAccent") then color=C.accent;alpha=0;ink=C.bg end
            if b:GetAttribute("Disabled") then color=C.hover;alpha=0;ink=C.muted end
            hoverTween=tween(b,.14,{BackgroundColor3=color,BackgroundTransparency=alpha,TextColor3=ink})
            local glyph=b:FindFirstChild("Icon")
            if glyph then for _,part in ipairs(glyph:GetDescendants()) do
                if part:IsA("ImageLabel") then tween(part,.14,{ImageColor3=ink})
                elseif part:IsA("Frame") then tween(part,.14,{BackgroundColor3=ink}) end
            end end
        end
        connect(b.MouseEnter,function()
            if not hovered and not selected() and not b:GetAttribute("ChromeItem") then resting=b.BackgroundColor3 end
            hovered=true;paint()
        end)
        connect(b.MouseLeave,function() hovered=false;paint() end)
        connect(b:GetAttributeChangedSignal("Checked"),paint)
        connect(b:GetAttributeChangedSignal("Selected"),paint)
        connect(b:GetAttributeChangedSignal("SubCard"),paint)
        connect(b:GetAttributeChangedSignal("ChromeItem"),paint)
        connect(b:GetAttributeChangedSignal("SolidAccent"),paint)
        connect(b:GetAttributeChangedSignal("Disabled"),paint)
        if callback then connect(b.Activated,function() if os.clock()<(View.suppressClick or 0) then return end;callback() end) end
        return b
    end
	local function avatar(parent,name,size,pos)
		local a=make("ImageLabel",parent,name,{Image="rbxthumb://type=AvatarHeadShot&id="..player.UserId.."&w=150&h=150",Size=UDim2.fromOffset(size,size),Position=pos,BackgroundColor3=C.tint,BorderSizePixel=0})
		corner(a,math.min(10,math.floor(size/2)));return a
	end
	local atlas={
        home={16898613509,869,453},user={16898613869,967,563},eye={16898613869,563,967},
        globe={16898613777,771,0},grid={16898613699,967,759},settings={16898613777,771,257},
        search={16898613777,404,918},
    }
    local function icon(parent,name,key,pos)
        local spec=atlas[key] or atlas.grid
        local root=frame(parent,name,UDim2.fromOffset(16,16),pos,C.surface);root.BackgroundTransparency=1
        make("UIAspectRatioConstraint",root,"SquareIcon",{AspectRatio=1})
        if key=="stop" then frame(root,"Glyph",UDim2.fromOffset(10,10),UDim2.fromOffset(3,3),C.muted,1);return root end
        if key=="target" then
            for _,p in ipairs({{1,7,4,2},{11,7,4,2},{7,1,2,4},{7,11,2,4},{7,7,2,2}}) do
                frame(root,"Glyph",UDim2.fromOffset(p[3],p[4]),UDim2.fromOffset(p[1],p[2]),C.muted,1)
            end
            return root
        end
        if key=="books" or key=="people" then
            local function shape(x,y,w,h,r,angle)
                local part=frame(root,"Glyph",UDim2.fromScale(w/24,h/24),UDim2.fromScale(x/24,y/24),C.muted,r)
                part.Rotation=angle or 0
            end
            if key=="books" then
                shape(3,5,4,15,1);shape(9,5,4,15,1);shape(16,6,4,14,1,-14)
            else
                shape(5,3,7,7,4);shape(2,12,13,7,4)
                shape(15,6,5,5,3);shape(16,13,6,6,3)
            end
            return root
        end
        make("ImageLabel",root,"Glyph",{Image="rbxassetid://"..spec[1],ImageRectOffset=Vector2.new(spec[2],spec[3]),ImageRectSize=Vector2.new(48,48),Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ImageColor3=C.muted})
        return root
    end
	local function skin(root)
		for _,o in ipairs(root:GetDescendants()) do
			if o:IsA("GuiObject") and o:GetAttribute("GlassSurface") then o.BackgroundColor3=C.surface;o.BackgroundTransparency=.05 end
			if o:IsA("UIStroke") and o.Thickness<=1 then o.Color=C.line;o.Transparency=.3 end
		end
	end
	skin(pageHolder)
	-- Retire the earlier chrome completely. Option controls retain their callbacks.
	local retired=make("Folder",main,"RetiredChrome")
	for _,o in ipairs(main:GetChildren()) do
		if o:IsA("GuiObject") and o~=pageHolder then o.Visible=false;o.Parent=retired end
	end
	main.BackgroundColor3,main.BackgroundTransparency,main.ClipsDescendants=C.bg,.26,true
	mainStrokeGradient.Color=ColorSequence.new(Color3.new(1,1,1))
	main.AnchorPoint=Vector2.new(0,.5)
	mini.Visible=false
	local panelHeader=frame(main,"DockPanelHeader",UDim2.new(1,0,0,38),UDim2.new(),C.bg)
	panelHeader.BackgroundTransparency=1
	local eyebrow=text(panelHeader,"Brand","",11,UDim2.fromOffset(22,12),UDim2.new(1,-128,0,18),C.accent)
	local title=text(panelHeader,"PanelTitle","Profil",15,UDim2.fromOffset(12,0),UDim2.new(1,-84,0,38))
    eyebrow.Visible=false
	title.Font=Enum.Font.GothamBold
	local close=press(panelHeader,"ClosePanel","×",UDim2.fromOffset(24,24),UDim2.new(1,-32,0,7),function() Config.shellToggle(false) end)
	close.Text="×";close.TextSize=18;close:SetAttribute("ChromeItem",true)
	local headerSearch=press(panelHeader,"SearchOptions","",UDim2.fromOffset(24,24),UDim2.new(1,-60,0,7),function() Config.openSearch() end)
    headerSearch:SetAttribute("ChromeItem",true)
	icon(headerSearch,"SearchIcon","search",UDim2.fromOffset(4,4))
	local divider=frame(main,"PanelDivider",UDim2.new(1,-24,0,1),UDim2.fromOffset(12,38),C.line)
	local tabs=frame(main,"ContextTabs",UDim2.new(1,-24,0,28),UDim2.fromOffset(12,46),C.surface,6)
	local tabViews={}
    for _,group in ipairs(groups) do
        if #group.pages>1 then
            for _,name in ipairs(group.pages) do
                local b=press(tabs,"Tab_"..name,names[name],UDim2.new(),UDim2.new(),function() selectTab(name,table.find(tabNames,name)) end)
                b.TextSize=12
                tabViews[name]=b
            end
        end
    end
    local dock=frame(gui,"TiagoDock",UDim2.fromOffset(44,0),UDim2.new(0,16,.5,0),C.bg,8)
    dock.AutomaticSize=Enum.AutomaticSize.Y
    dock.AnchorPoint=Vector2.new(0,.5);dock.ClipsDescendants=true;dock.BackgroundTransparency=.14;dock.ZIndex=35
    stroke(dock,Color3.new(1,1,1),1).Transparency=.88
    make("UIGradient",dock,"ShellGradient",{Color=ColorSequence.new(Color3.new(1,1,1),Color3.fromRGB(230,230,230)),Rotation=90})
    local dockScale=make("UIScale",dock,"ResponsiveScale",{Scale=1})
    local dockTitle=text(dock,"DockWordmark","& HUB",12,UDim2.fromOffset(14,9),UDim2.fromOffset(120,26))
    dockTitle.Font=Enum.Font.GothamBold
    local logoButton=press(dock,"DockLogo","",UDim2.fromOffset(28,28),UDim2.fromOffset(8,8),function() selectTab("Profil") end)
    logoButton:SetAttribute("ChromeItem",true);logoButton.Visible=false
    local dockHeaderDivider=frame(dock,"HeaderDivider",UDim2.new(1,-16,0,1),UDim2.fromOffset(8,40),C.line)
    dockHeaderDivider.BackgroundTransparency=.92
    local dockNav=make("Frame",dock,"Navigation",{Position=UDim2.fromOffset(6,48),Size=UDim2.new(1,-12,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,BorderSizePixel=0})
    make("UIListLayout",dockNav,"Flow",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
    local dockButtons={}
    for i,g in ipairs(groups) do
        local b=press(dockNav,"Dock_"..g.id,"",UDim2.new(1,0,0,32),UDim2.new(),function()
            if g.id=="Home" then Config.openSearch();return end
            local destination=View.last[g.id] or g.pages[1]
            if View.open and owner[View.page]==i then Config.shellToggle(false) else selectTab(destination,table.find(tabNames,destination)) end
        end)
        b.LayoutOrder=i;b:SetAttribute("ChromeItem",true);b.BackgroundTransparency=1
        local glyph=icon(b,"Icon",g.icon,UDim2.fromOffset(8,8))
        local caption=text(b,"Caption",g.title,12,UDim2.fromOffset(34,0),UDim2.new(1,-42,0,32),C.muted)
        local mark=frame(b,"ActiveDot",UDim2.fromOffset(3,16),UDim2.fromOffset(0,8),C.accent,1)
        mark.Visible=false
        dockButtons[i]={button=b,glyph=glyph,mark=mark,caption=caption}
    end
    local accountDivider=frame(dock,"AccountDivider",UDim2.new(1,-16,0,1),UDim2.fromOffset(8,58+#dockButtons*36),C.line)
    accountDivider.BackgroundTransparency=.92
    local profileButton=press(dock,"DockProfile","",UDim2.new(1,-12,0,38),UDim2.fromOffset(6,66+#dockButtons*36),function() selectTab("Profil",table.find(tabNames,"Profil")) end)
    profileButton:SetAttribute("ChromeItem",true);profileButton.BackgroundTransparency=1
    avatar(profileButton,"Avatar",26,UDim2.fromOffset(3,6))
    local dockName=text(profileButton,"ProfileName",player.DisplayName,11,UDim2.fromOffset(38,1),UDim2.new(1,-44,0,19))
    text(profileButton,"ProfileUsername","@"..player.Name,10,UDim2.fromOffset(38,19),UDim2.new(1,-44,0,17),C.muted)
    local expand=press(dock,"DockExpand","<",UDim2.fromOffset(28,26),UDim2.fromOffset(8,9),function() View.pinned=not View.pinned;View.expanded=View.pinned;refreshInterfaceLayout() end)
    expand:SetAttribute("ChromeItem",true);expand.TextColor3=C.muted;expand.TextSize=16;expand.BackgroundTransparency=1
    do
        local function fitDockContent()
            if gui:GetAttribute("DockOrientation")=="Horizontal" then return end
            local navHeight=dockNav.AbsoluteSize.Y/math.max(.001,dockScale.Scale)
            accountDivider.Position=UDim2.fromOffset(8,56+navHeight)
            profileButton.Position=UDim2.fromOffset(6,64+navHeight)
        end
        connect(dockNav:GetPropertyChangedSignal("AbsoluteSize"),fitDockContent)
        connect(dockScale:GetPropertyChangedSignal("Scale"),fitDockContent)
        make("UIPadding",dock,"OuterInset",{PaddingBottom=UDim.new(0,6)})
        Config.fitDockContent=fitDockContent
    end
    -- Dock expansion is explicit: hovering never changes window geometry.
	local function newPage(name)
		local root=make("Frame",pageHolder,name,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Visible=false})
		local list=make("ScrollingFrame",root,"Content",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=2,ScrollBarImageColor3=C.accent,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y})
		make("UIPadding",list,"Spacing",{PaddingRight=UDim.new(0,6),PaddingBottom=UDim.new(0,14)})
		make("UIListLayout",list,"Flow",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
		return root,list
	end
	local home,homeList=newPage("HomeV3")
	local profileView,profileList=newPage("ProfileV3")
	local function tile(list,name,height,order)
		local f=frame(list,name,UDim2.new(1,-4,0,height),UDim2.new(),C.surface,15);f.LayoutOrder=order
		stroke(f,C.line,1).Transparency=.55;return f
	end
	local welcome=tile(homeList,"Welcome",128,1)
	make("UIGradient",welcome,"WelcomeGradient",{Color=ColorSequence.new(Color3.fromRGB(36,28,54),C.surface),Rotation=20})
	avatar(welcome,"Avatar",64,UDim2.fromOffset(20,25))
	local greeting=text(welcome,"Greeting","Bienvenue, "..player.DisplayName,21,UDim2.fromOffset(103,23),UDim2.new(1,-121,0,31))
	greeting.Font=Enum.Font.GothamBold
	text(welcome,"Username","@"..player.Name,12,UDim2.fromOffset(104,59),UDim2.new(1,-124,0,22),C.muted)
	local sessionLabel=text(welcome,"SessionLine","Ta session est prete.",10,UDim2.fromOffset(104,86),UDim2.new(1,-124,0,20),C.accent)
	local metrics=tile(homeList,"SessionMetrics",74,2)
	local metricValues={}
	for i,labelName in ipairs({"FPS","LATENCE","EN LIGNE"}) do
		local x=(i-1)/3
		text(metrics,"MetricLabel"..i,labelName,9,UDim2.new(x,18,0,13),UDim2.new(1/3,-26,0,17),C.muted)
		metricValues[i]=text(metrics,"MetricValue"..i,"--",20,UDim2.new(x,18,0,33),UDim2.new(1/3,-26,0,28))
	end
	local quick=tile(homeList,"QuickAccess",120,3)
	text(quick,"Title","A portee de main",13,UDim2.fromOffset(18,13),UDim2.new(1,-36,0,22))
	for i,entry in ipairs({{"Main","Personnage","user"},{"Server","Serveurs","globe"},{"Profil","Mon profil","user"}}) do
		local b=press(quick,"Quick_"..entry[1],entry[2],UDim2.new(1/3,-16,0,48),UDim2.new((i-1)/3,12,0,53),function() selectTab(entry[1],table.find(tabNames,entry[1])) end)
		b.BackgroundColor3=C.bg;b.TextSize=11
	end
	local active=tile(homeList,"Activity",88,4)
	text(active,"Title","Fonctions actives",12,UDim2.fromOffset(18,13),UDim2.new(1,-36,0,20))
	local activeText=text(active,"ActiveFeatures","Aucune fonction active",11,UDim2.fromOffset(18,41),UDim2.new(1,-36,0,34),C.muted)
	activeText.TextWrapped=true;activeText.TextTruncate=Enum.TextTruncate.None
	local help=tile(homeList,"MenuHint",45,5)
	local menuHint=text(help,"Hint","RightShift : ouvrir / fermer  ·  Ctrl + K : rechercher",10,UDim2.fromOffset(16,0),UDim2.new(1,-32,1,0),C.muted)
	-- The profile is a dedicated view, with real identity separate from the local nickname.
	local identity=tile(profileList,"IdentityCard",174,1)
	make("UIGradient",identity,"ProfileGradient",{Color=ColorSequence.new(Color3.fromRGB(43,31,65),C.surface),Rotation=40})
	avatar(identity,"Portrait",80,UDim2.fromOffset(22,25))
	local profileName=text(identity,"DisplayName",player.DisplayName,24,UDim2.fromOffset(122,26),UDim2.new(1,-144,0,34))
	profileName.Font=Enum.Font.GothamBold
	text(identity,"Username","@"..player.Name,12,UDim2.fromOffset(123,68),UDim2.new(1,-145,0,24),C.muted)
	local identityBadge=frame(identity,"IdentityBadge",UDim2.fromOffset(112,25),UDim2.fromOffset(123,105),C.tint,8)
	text(identityBadge,"Badge","PROFIL TIAGO",9,UDim2.fromOffset(12,0),UDim2.new(1,-20,1,0),C.accent)
	text(identity,"UserId","ID ROBLOX  /  "..player.UserId,9,UDim2.fromOffset(23,141),UDim2.new(1,-46,0,19),C.muted)
	local nickname=tile(profileList,"NicknameEditor",155,2)
	text(nickname,"Title","Ton pseudo personnalise",13,UDim2.fromOffset(18,14),UDim2.new(1,-36,0,24))
	text(nickname,"Hint","Affiche localement. Ton compte Roblox garde son nom.",10,UDim2.fromOffset(18,43),UDim2.new(1,-36,0,20),C.muted)
	local nickBox=make("TextBox",nickname,"NicknameInput",{Text=customNick,PlaceholderText=player.DisplayName,ClearTextOnFocus=false,Size=UDim2.new(1,-142,0,38),Position=UDim2.fromOffset(18,75),Font=Enum.Font.GothamMedium,TextSize=13,TextColor3=C.text,PlaceholderColor3=C.muted,BackgroundColor3=C.bg,BorderSizePixel=0,TextXAlignment=Enum.TextXAlignment.Left})
	corner(nickBox,9);make("UIPadding",nickBox,"Inset",{PaddingLeft=UDim.new(0,12),PaddingRight=UDim.new(0,8)})
	local nicknameStatus=text(nickname,"Validation","24 caracteres maximum",10,UDim2.fromOffset(18,123),UDim2.new(1,-36,0,20),C.muted)
	local function applyNickname()
		local value=nickBox.Text:match("^%s*(.-)%s*$") or ""
		local length=utf8.len(value)
		if not length or length>24 then nicknameStatus.Text="Utilise 24 caracteres maximum.";nicknameStatus.TextColor3=Color3.fromRGB(245,143,153);return end
		local ok,err=pcall(Config.bindings["profile.nickname"].set,value)
		nicknameStatus.Text=ok and "Pseudo local applique." or tostring(err):sub(1,90)
		nicknameStatus.TextColor3=ok and C.green or C.muted
		if ok then Config.notify("Ton profil a ete mis a jour.") end
	end
	press(nickname,"ApplyNickname","Appliquer",UDim2.fromOffset(94,38),UDim2.new(1,-112,0,75),applyNickname)
	connect(nickBox.FocusLost,function(enter) if enter then applyNickname() end end)
	connect(nickBox:GetPropertyChangedSignal("Text"),function() nicknameStatus.Text=tostring(utf8.len(nickBox.Text) or #nickBox.Text).." / 24 caracteres";nicknameStatus.TextColor3=C.muted end)
	local palette=tile(profileList,"ProfileColor",103,3)
	text(palette,"Title","Couleur du pseudo",12,UDim2.fromOffset(18,13),UDim2.new(1,-36,0,22))
	local colorButtons={}
	for i,color in ipairs({C.accent,Color3.fromRGB(112,191,255),Color3.fromRGB(107,219,179),Color3.fromRGB(246,192,109),Color3.fromRGB(242,139,182),C.text}) do
		local b=press(palette,"Color_"..i,"",UDim2.fromOffset(28,28),UDim2.fromOffset(18+(i-1)*42,53),function() Config.bindings["profile.color"].set(Config.rgb(color)) end)
		b.BackgroundColor3=color;corner(b,14)
		connect(b.MouseLeave,function() b.BackgroundColor3=color end)
		colorButtons[#colorButtons+1]=b
	end
	local preview=tile(profileList,"ProfilePreview",85,4)
	text(preview,"Caption","APERCU EN DIRECT",9,UDim2.fromOffset(18,13),UDim2.new(1,-36,0,18),C.muted)
	local nicknamePreview=text(preview,"Preview",player.DisplayName,22,UDim2.fromOffset(18,38),UDim2.new(1,-36,0,32),customColor)
	press(profileList,"ResetNickname","Retablir mon pseudo Roblox",UDim2.new(1,-4,0,38),UDim2.new(),function() Config.bindings["profile.nickname"].set("");nickBox.Text="" end).LayoutOrder=5
	press(profileList,"AvatarOptions","Personnaliser mon personnage  >",UDim2.new(1,-4,0,38),UDim2.new(),function() selectTab("Jeux",table.find(tabNames,"Jeux")) end).LayoutOrder=6
	-- Settings have a compact overview; each section reveals its own controls.
	local sectionTitles={APPARENCE="Apparence",RACCOURCIS="Raccourcis",AUDIO="Audio",DEMARRAGE="Demarrage",CONFIGURATIONS="Configurations",INFORMATIONS="Informations et diagnostic"}
	local folded,sorted={},{}
	for _,o in ipairs(settings:GetChildren()) do if o:IsA("GuiObject") then sorted[#sorted+1]=o end end
	table.sort(sorted,function(a,b) return a.LayoutOrder<b.LayoutOrder end)
	local currentSection,changing
	local function fold(s)
		changing=true;for row,visible in pairs(s.rows) do if row.Parent then row.Visible=s.open and visible end end
		s.button.Text=(s.open and "-   " or "+   ")..s.title;changing=false
	end
	for _,o in ipairs(sorted) do
		if o:IsA("TextLabel") and sectionTitles[o.Text] then
			local b=press(settings,"Section_"..o.Text,"",UDim2.new(1,-8,0,42),UDim2.new())
			b.LayoutOrder=o.LayoutOrder;b.TextXAlignment=Enum.TextXAlignment.Left
			make("UIPadding",b,"Inset",{PaddingLeft=UDim.new(0,15)})
			local section={title=sectionTitles[o.Text],rows={},button=b,open=#folded==0};folded[#folded+1]=section;currentSection=section
			connect(b.Activated,function() section.open=not section.open;fold(section) end);o:Destroy()
		elseif currentSection then
			local section=currentSection;section.rows[o]=o.Visible
			connect(o:GetPropertyChangedSignal("Visible"),function()
				local expected=section.open and section.rows[o] or false
				if o.Parent~=settings or changing or o.Visible==expected then return end
				section.rows[o]=o.Visible
				if not section.open and o.Visible then fold(section) end
			end)
		end
	end
	for _,s in ipairs(folded) do fold(s) end
	-- Keep lower frequency pages tidy with the existing contextual controls.
    gui.IgnoreGuiInset=true
    local island=frame(gui,"TiagoIsland",UDim2.fromOffset(0,38),UDim2.new(.5,0,0,8),C.bg,8)
    island.AutomaticSize=Enum.AutomaticSize.X;island.AnchorPoint=Vector2.new(.5,0)
    island.ClipsDescendants=false;island.ZIndex=45;island.BackgroundTransparency=.14
    stroke(island,Color3.new(1,1,1),1).Transparency=.88
    make("UIGradient",island,"ShellGradient",{Color=ColorSequence.new(Color3.new(1,1,1),Color3.fromRGB(230,230,230)),Rotation=90})
    make("UIPadding",island,"Inset",{PaddingLeft=UDim.new(0,12),PaddingRight=UDim.new(0,12),PaddingTop=UDim.new(0,6),PaddingBottom=UDim.new(0,6)})
    make("UIListLayout",island,"Flow",{FillDirection=Enum.FillDirection.Horizontal,VerticalAlignment=Enum.VerticalAlignment.Center,Padding=UDim.new(0,10),SortOrder=Enum.SortOrder.LayoutOrder})
    local islandScale=make("UIScale",island,"ResponsiveScale",{Scale=1})
    local islandStats,islandPing=(function()
        local brand=frame(island,"Identity",UDim2.fromOffset(0,26),UDim2.new(),C.bg)
        brand.AutomaticSize=Enum.AutomaticSize.X;brand.BackgroundTransparency=1;brand.LayoutOrder=1
        make("UIListLayout",brand,"Flow",{FillDirection=Enum.FillDirection.Horizontal,VerticalAlignment=Enum.VerticalAlignment.Center,Padding=UDim.new(0,6),SortOrder=Enum.SortOrder.LayoutOrder})
        frame(brand,"LiveDot",UDim2.fromOffset(6,6),UDim2.new(),C.green,3).LayoutOrder=1
        local word=text(brand,"Brand","& HUB",13,UDim2.new(),UDim2.fromOffset(0,26));word.Font=Enum.Font.GothamBold;word.AutomaticSize=Enum.AutomaticSize.X;word.LayoutOrder=2
        local function separator(name,order)
            local line=frame(island,name,UDim2.fromOffset(1,16),UDim2.new(),C.line)
            line.BackgroundTransparency=.88;line.LayoutOrder=order
        end
        local function metric(name,value,order)
            local badge=frame(island,name,UDim2.fromOffset(0,24),UDim2.new(),C.surface,4)
            badge.AutomaticSize=Enum.AutomaticSize.X;badge.LayoutOrder=order
            make("UIPadding",badge,"Inset",{PaddingLeft=UDim.new(0,7),PaddingRight=UDim.new(0,7)})
            local label=text(badge,"Value",value,11,UDim2.new(),UDim2.fromOffset(0,24),C.secondary)
            label.Font=Enum.Font.Code;label.AutomaticSize=Enum.AutomaticSize.X
            return label
        end
        separator("StatsDivider",2)
        local fps=metric("FPSBadge","-- FPS",3)
        local ping=metric("PingBadge","-- ms",4)
        separator("ActionsDivider",5)
        for i,entry in ipairs({
            {"Profil","user",function() selectTab("Profil",table.find(tabNames,"Profil")) end},
            {"Recherche","search",function() Config.openSearch() end},
            {"Arrêter","stop",function() Config.disableAll() end},
            {"Unload","stop",unload},
        }) do
            local b=press(island,"Action_"..i,"",UDim2.fromOffset(0,26),UDim2.new(),entry[3])
            b.AutomaticSize=Enum.AutomaticSize.X;b.LayoutOrder=5+i
            b:SetAttribute("ChromeItem",true);b:SetAttribute("Danger",i==3 or i==4);b.BackgroundTransparency=1
            if i==4 then b.Name="UnloadHub" end
            make("UIPadding",b,"Inset",{PaddingLeft=UDim.new(0,6),PaddingRight=UDim.new(0,6)})
            make("UIListLayout",b,"Flow",{FillDirection=Enum.FillDirection.Horizontal,VerticalAlignment=Enum.VerticalAlignment.Center,Padding=UDim.new(0,5),SortOrder=Enum.SortOrder.LayoutOrder})
            icon(b,"Icon",entry[2],UDim2.new()).LayoutOrder=1
            local caption=text(b,"Caption",entry[1],12,UDim2.new(),UDim2.fromOffset(0,26),C.muted)
            caption.AutomaticSize=Enum.AutomaticSize.X;caption.LayoutOrder=2
            connect(b:GetPropertyChangedSignal("TextColor3"),function() caption.TextColor3=b.TextColor3 end)
        end
        return fps,ping
    end)()
    do
        local function fitHUD()
            local width=island.AbsoluteSize.X/math.max(.001,islandScale.Scale)
            if width<1 then return end
            local fit=math.min(1,math.max(.25,(gui.AbsoluteSize.X-16)/width))
            if math.abs(islandScale.Scale-fit)>.001 then islandScale.Scale=fit end
        end
        Config.fitHUD=fitHUD
        connect(island:GetPropertyChangedSignal("AbsoluteSize"),fitHUD)
        connect(gui:GetPropertyChangedSignal("AbsoluteSize"),fitHUD)
    end
	-- Profile overview: identity, live avatar, server, then online friends.
	identity.Size=UDim2.new(1,-4,0,234)
	identity.Portrait:Destroy()
	profileName.Position,profileName.Size=UDim2.fromOffset(168,25),UDim2.new(1,-186,0,32)
	identity.Username.Position=UDim2.fromOffset(169,65)
	identity.Username.Size=UDim2.new(1,-187,0,22)
	identity.IdentityBadge:Destroy();identity.UserId:Destroy()
	local viewport=make("ViewportFrame",identity,"Avatar3D",{Position=UDim2.fromOffset(8,8),Size=UDim2.fromOffset(148,162),BackgroundTransparency=1,Ambient=Color3.fromRGB(205,205,225),LightColor=Color3.fromRGB(255,244,234),LightDirection=Vector3.new(-1,-1,-1),Active=true})
	local camera=make("Camera",viewport,"Camera",{FieldOfView=35});viewport.CurrentCamera=camera
	local world=make("WorldModel",viewport,"AvatarWorld")
	local installOrbit=assert(loadstring([=====[
return function(ctx)
    local view,world,camera=ctx.viewport,ctx.world,ctx.camera
    local input,run,connect=ctx.input,ctx.run,ctx.connect
    local alive,revision=true,0
    local model,info,pointer,last
    local yaw,pitch,targetYaw,targetPitch=0,0,0,0
    local velocity=Vector2.zero
    local zoom,targetZoom=1,1
    local lastMove=0
    local function release() pointer,last=nil,nil end
    local function move(dx,dy,dt)
        local delta=Vector2.new(dx*.008,-dy*.008)
        targetYaw+=delta.X;targetPitch=math.clamp(targetPitch+delta.Y,-math.rad(75),math.rad(75))
        velocity=delta/math.max(dt or 1/60,1/240)
        if velocity.Magnitude>9 then velocity=velocity.Unit*9 end
    end
    local function rebuild()
        revision+=1;local token=revision
        task.spawn(function()
            local source=ctx.player.Character
            if not source then return end
            local previous=source.Archivable;source.Archivable=true
            local ok,clone=pcall(function() return source:Clone() end);source.Archivable=previous
            if not ok or not clone then return end
            if not alive or token~=revision then clone:Destroy();return end
            local success,result=pcall(ctx.normalize,clone)
            if not success then clone:Destroy();return end
            if model then model:Destroy() end
            clone.Parent=world;model,info=clone,result
            local aspect=math.max(view.AbsoluteSize.X,1)/math.max(view.AbsoluteSize.Y,1)
            info.distance=math.max(info.size.Y,info.size.X/aspect)/(2*math.tan(math.rad(camera.FieldOfView/2)))*1.12
        end)
    end
    connect(view.InputBegan,function(event)
        if event.UserInputType==Enum.UserInputType.MouseButton1 or event.UserInputType==Enum.UserInputType.Touch then
            pointer,last=event,event.Position;velocity=Vector2.zero;lastMove=os.clock()
        end
    end)
    connect(input.InputChanged,function(event)
        if not pointer or not last then return end
        if event==pointer or (pointer.UserInputType==Enum.UserInputType.MouseButton1 and event.UserInputType==Enum.UserInputType.MouseMovement) then
            local now=os.clock();local delta=event.Position-last;last=event.Position
            move(delta.X,delta.Y,now-lastMove);lastMove=now
        end
    end)
    connect(input.InputEnded,function(event) if event==pointer then release() end end)
    connect(input.WindowFocusReleased,release)
    connect(view.InputChanged,function(event)
        if event.UserInputType==Enum.UserInputType.MouseWheel then targetZoom=math.clamp(targetZoom*math.exp(-event.Position.Z*.12),.55,1.8) end
    end)
    connect(run.RenderStepped,function(dt)
        if not alive or not model or not info then return end
        if ctx.visible and not ctx.visible() then release();velocity=Vector2.zero;return end
        dt=math.min(dt,.05)
        if not pointer then
            targetYaw+=velocity.X*dt
            local nextPitch=math.clamp(targetPitch+velocity.Y*dt,-math.rad(75),math.rad(75))
            if nextPitch==targetPitch then velocity=Vector2.new(velocity.X,0) end
            targetPitch=nextPitch;velocity*=math.exp(-9*dt)
        end
        local alpha=1-math.exp(-18*dt)
        yaw+=(targetYaw-yaw)*alpha;pitch+=(targetPitch-pitch)*alpha;zoom+=(targetZoom-zoom)*alpha
        local direction=Vector3.new(math.sin(yaw)*math.cos(pitch),math.sin(pitch),-math.cos(yaw)*math.cos(pitch))
        camera.CFrame=CFrame.lookAt(info.focus+direction*math.max(3,info.distance)*zoom,info.focus)
    end)
    connect(ctx.player.CharacterAdded,rebuild)
    connect(ctx.gui:GetAttributeChangedSignal("AvatarSkinRevision"),rebuild)
    local function stop() if not alive then return end;alive=false;revision+=1;release();if model then model:Destroy() end end
    connect(ctx.gui.Destroying,stop)
    rebuild()
    return {Stop=stop,Move=move,Zoom=function(steps) targetZoom=math.clamp(targetZoom*math.exp(-steps*.12),.55,1.8) end,State=function() return {yaw=yaw,pitch=pitch,targetPitch=targetPitch,zoom=zoom,targetZoom=targetZoom,model=model,info=info} end}
end

]=====],"@AvatarOrbit.lua"))()
	Config.profileOrbit=installOrbit({viewport=viewport,world=world,camera=camera,player=player,gui=gui,input=UserInputService,run=RunService,connect=connect,normalize=Config.normalizePreviewAvatar,visible=function() return View.open and View.page=="Profil" end})
	text(identity,"RotateHint","Glisse : rotation · Molette : zoom",9,UDim2.fromOffset(12,164),UDim2.fromOffset(150,18),C.muted)
	local function copy(value)
		if type(setclipboard)=="function" then setclipboard(value);Config.notify("Copie dans le presse-papiers.") else Config.notify("Presse-papiers indisponible.","warning") end
	end
	press(identity,"CopyUserId","Copier ID",UDim2.new(.5,-98,0,30),UDim2.fromOffset(168,101),function() copy(tostring(player.UserId)) end).TextSize=10
	press(identity,"CopyProfileLink","Lien du profil",UDim2.new(.5,-98,0,30),UDim2.new(.5,82,0,101),function() copy("https://www.roblox.com/users/"..player.UserId.."/profile") end).TextSize=10
	local friendCount=text(identity,"FriendCount","--",17,UDim2.new(.68,0,0,184),UDim2.new(.32,-15,0,25))
	text(identity,"Age",tostring(player.AccountAge),17,UDim2.fromOffset(20,184),UDim2.new(.33,-24,0,25))
	text(identity,"AgeLabel","Jours sur Roblox",9,UDim2.fromOffset(20,211),UDim2.new(.33,-24,0,16),C.muted)
	text(identity,"Joined",os.date("%m / %Y",os.time()-player.AccountAge*86400),17,UDim2.new(.35,0,0,184),UDim2.new(.3,0,0,25))
	text(identity,"JoinedLabel","Depuis (env.)",9,UDim2.new(.35,0,0,211),UDim2.new(.3,0,0,16),C.muted)
	text(identity,"FriendsLabel","Amis",9,UDim2.new(.68,0,0,211),UDim2.new(.32,-15,0,16),C.muted)
	task.spawn(function()
		local ok,count=pcall(function() local pages=Players:GetFriendsAsync(player.UserId);local n=0 for _=1,20 do n+=#pages:GetCurrentPage();if pages.IsFinished then return n end;pages:AdvanceToNextPageAsync() end;return nil end)
		if not unloaded and ok and count then friendCount.Text=tostring(count) end
	end)
	local gameCard=tile(profileList,"CurrentGame",146,2)
	text(gameCard,"Caption","CETTE SESSION",9,UDim2.fromOffset(18,12),UDim2.new(1,-36,0,18),C.muted)
	local gameTitle=text(gameCard,"GameTitle","Jeu #"..game.PlaceId,14,UDim2.fromOffset(18,36),UDim2.new(1,-36,0,23))
	local gameStats=text(gameCard,"GameStats","",11,UDim2.fromOffset(18,68),UDim2.new(1,-36,0,20),C.muted)
	task.spawn(function() local ok,info=pcall(function() return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId) end);if ok and not unloaded then gameTitle.Text=info.Name end end)
	press(gameCard,"Rejoin","Rejoindre",UDim2.new(1/3,-14,0,32),UDim2.fromOffset(12,101),function() game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId,game.JobId,player) end).TextSize=10
	press(gameCard,"CopyJob","Job ID",UDim2.new(1/3,-14,0,32),UDim2.new(1/3,5,0,101),function() copy(game.JobId) end).TextSize=10
	press(gameCard,"CopyServer","Lien serveur",UDim2.new(1/3,-14,0,32),UDim2.new(2/3,0,0,101),function() copy("https://www.roblox.com/games/start?placeId="..game.PlaceId.."&gameInstanceId="..game.JobId) end).TextSize=10
	local friendsCard=tile(profileList,"OnlineFriends",80,3)
	local friendsTitle=text(friendsCard,"Title","AMIS EN LIGNE",10,UDim2.fromOffset(18,12),UDim2.new(1,-136,0,22))
	local friendsStatus=text(friendsCard,"Status","Chargement...",10,UDim2.fromOffset(18,44),UDim2.new(1,-36,0,23),C.muted)
	local friendRows,friendData,friendBusy,lastFriends={},{},false,-math.huge
	local joinBusy=false
	local TS=game:GetService("TeleportService")
	local function joinFriend(friend)
		if joinBusy then return end
		local id=tonumber(friend.VisitorId);if not id then return end
		if Players:GetPlayerByUserId(id) then Config.notify("Cet ami est deja dans ton serveur.");return end
		joinBusy=true;Config.notify("Recherche de la session de "..(friend.DisplayName or friend.UserName).."...")
		task.spawn(function()
			local ok,err=pcall(function()
				local place,job=tonumber(friend.PlaceId),friend.GameId
				if not place or not job or job=="" then
					local current,message,placeId,jobId=TS:GetPlayerPlaceInstanceAsync(id)
				assert(tonumber(placeId) and type(jobId)=="string" and #jobId>0,"Session masquee ou indisponible.")
					place,job=placeId,jobId
				end
				TS:TeleportToPlaceInstance(place,job,player)
			end)
			joinBusy=false;if not ok then Config.notify("Impossible de rejoindre cet ami. Session privee, masquee ou terminee.","warning") end
		end)
	end
	connect(TS.TeleportInitFailed,function(who,result,message) if who==player then joinBusy=false;Config.notify("Teleportation refusee : "..tostring(message):sub(1,100),"warning") end end)
	local function renderFriends(query)
		for _,r in ipairs(friendRows) do r:Destroy() end;friendRows={}
		local n=0;query=(query or ""):lower()
		for _,friend in ipairs(friendData) do
			local display=friend.DisplayName or friend.UserName or "Ami"
			if (display.." "..(friend.UserName or "")):lower():find(query,1,true) then
				n+=1
				local row=frame(friendsCard,"Friend_"..tostring(friend.VisitorId),UDim2.new(1,-24,0,54),UDim2.fromOffset(12,47+(n-1)*60),C.bg,10)
				friendRows[#friendRows+1]=row
				local a=avatar(row,"Avatar",34,UDim2.fromOffset(8,10));a.Image="rbxthumb://type=AvatarHeadShot&id="..friend.VisitorId.."&w=150&h=150"
				text(row,"DisplayName",display,12,UDim2.fromOffset(52,7),UDim2.new(1,-163,0,21))
				local same=Players:GetPlayerByUserId(friend.VisitorId)~=nil
				text(row,"Presence",same and "Dans ton serveur" or (friend.LastLocation~="" and friend.LastLocation or "En ligne · session selon confidentialite"),9,UDim2.fromOffset(52,29),UDim2.new(1,-163,0,17),C.muted)
				local location=tostring(friend.LastLocation or ""):lower()
				local unavailable=location=="studio" or location=="website" or location=="site web"
				local b=press(row,"JoinFriend",same and "Deja ici" or unavailable and "Indisponible" or "Rejoindre",UDim2.fromOffset(88,30),UDim2.new(1,-98,0,12),function() if not same and not unavailable then joinFriend(friend) end end)
				b.TextSize=10;b.Active=not same and not unavailable
				if unavailable then b.TextColor3=C.muted end
			end
		end
		friendsCard.Size=UDim2.new(1,-4,0,math.max(82,53+n*60))
		friendsStatus.Visible=n==0
		friendsStatus.Text=#friendData==0 and "Aucun ami visible en ligne." or "Aucun ami correspondant."
		friendsTitle.Text="AMIS EN LIGNE  /  "..#friendData
	end
	local function refreshFriends(force)
		if friendBusy or os.clock()-lastFriends<2 or (not force and os.clock()-lastFriends<30) then return end
		friendBusy=true;lastFriends=os.clock()
		task.spawn(function()
			local ok,data=pcall(function() return player:GetFriendsOnline(200) end)
			if unloaded then return end;friendBusy=false
			if ok and type(data)=="table" then
				friendData=data;table.sort(friendData,function(a,b) return (a.DisplayName or a.UserName or "")<(b.DisplayName or b.UserName or "") end);renderFriends()
			else friendsStatus.Text="Liste indisponible. Clique sur Actualiser.";friendsStatus.Visible=true end
		end)
	end
	press(friendsCard,"RefreshFriends","Actualiser",UDim2.fromOffset(88,25),UDim2.new(1,-104,0,10),function() refreshFriends(true) end).TextSize=10
	refreshFriends(true)
	-- Nickname editing is secondary; the profile overview remains the default.
	local customPanel=frame(profileList,"Customization",UDim2.new(1,-4,0,430),UDim2.new(),C.bg)
	customPanel.BackgroundTransparency=1;customPanel.LayoutOrder=6;customPanel.Visible=false
	make("UIListLayout",customPanel,"Flow",{Padding=UDim.new(0,10),SortOrder=Enum.SortOrder.LayoutOrder})
	for i,row in ipairs({nickname,palette,preview}) do row.Parent=customPanel;row.LayoutOrder=i end
	for _,row in ipairs(profileList:GetChildren()) do if row.Name=="ResetNickname" or row.Name=="AvatarOptions" then row.Visible=false end end
	press(profileList,"CustomizeProfile","Personnaliser mon pseudo et ma couleur",UDim2.new(1,-4,0,36),UDim2.new(),function() customPanel.Visible=not customPanel.Visible end).LayoutOrder=5
	-- One keyboard-first option palette replaces the older result modal.
	local legacyModal=gui:FindFirstChild("GlobalOptionSearch");if legacyModal then legacyModal.Visible=false end
	local overlay=frame(gui,"OptionPalette",UDim2.fromScale(1,1),UDim2.new(),Color3.new(0,0,0));overlay.BackgroundTransparency=.45;overlay.Visible=false;overlay.ZIndex=200
	local paletteWindow=frame(overlay,"Window",UDim2.fromOffset(430,470),UDim2.fromScale(.5,.4),C.bg,8);paletteWindow.AnchorPoint=Vector2.new(.5,.5);paletteWindow.ZIndex=201;stroke(paletteWindow,C.line,1)
	local paletteScale=make("UIScale",paletteWindow,"Fit",{Scale=1})
	text(paletteWindow,"Title","Rechercher une option",15,UDim2.fromOffset(12,0),UDim2.new(1,-54,0,38))
	local searchBox=make("TextBox",paletteWindow,"SearchInput",{Text="",PlaceholderText="Vitesse, camera, ESP, volume...",ClearTextOnFocus=false,Position=UDim2.fromOffset(12,44),Size=UDim2.new(1,-24,0,32),Font=Enum.Font.GothamMedium,TextSize=14,TextColor3=C.text,PlaceholderColor3=C.muted,TextXAlignment=Enum.TextXAlignment.Left,BackgroundColor3=C.surface,BorderSizePixel=0})
	corner(searchBox,10);make("UIPadding",searchBox,"Inset",{PaddingLeft=UDim.new(0,14)})
	local resultList=make("ScrollingFrame",paletteWindow,"Results",{Position=UDim2.fromOffset(12,84),Size=UDim2.new(1,-24,1,-116),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=2,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y})
	make("UIListLayout",resultList,"Flow",{Padding=UDim.new(0,6),SortOrder=Enum.SortOrder.LayoutOrder})
	text(paletteWindow,"Hint","F2 / Ctrl + K   ·   Fleches pour choisir   ·   Entree   ·   Echap",10,UDim2.new(0,20,1,-31),UDim2.new(1,-40,0,20),C.muted)
	local results,selection,entries={},1,{}
	local function hidePalette() overlay.Visible=false;searchBox:ReleaseFocus() end
	press(paletteWindow,"CloseSearch","×",UDim2.fromOffset(24,24),UDim2.new(1,-32,0,7),hidePalette)
	local function pick(entry)
		hidePalette()
		if entry.page=="Profil" then customPanel.Visible=true end
		if Config.jumpToOption then Config.jumpToOption(entry) else selectTab(entry.page,table.find(tabNames,entry.page)) end
	end
	local function highlight()
		for i,r in ipairs(results) do r.button.BackgroundColor3=i==selection and C.tint or C.surface end
		if results[selection] then resultList.CanvasPosition=Vector2.new(0,math.max(0,(selection-1)*40-resultList.AbsoluteSize.Y/2)) end
	end
	local function findOptions()
		for _,r in ipairs(results) do r.button:Destroy() end;results={};selection=1
		local q=Config.normalizeSearch(searchBox.Text):match("^%s*(.-)%s*$");local seen={}
		for _,entry in ipairs(entries) do
			local key=entry.id or entry.page.."/"..tostring(entry.row:GetAttribute("ConfigKey") or entry.title)
			if not seen[key] and (q=="" or entry.search:find(q,1,true) or entry.title:lower():find(q,1,true)) then
				seen[key]=true
				local b=press(resultList,"OptionResult","",UDim2.new(1,-4,0,36),UDim2.new(),function() pick(entry) end)
				b.LayoutOrder=#results+1
				text(b,"OptionName",entry.title,12,UDim2.fromOffset(10,2),UDim2.new(1,-20,0,18))
				text(b,"Category",entry.category or names[entry.page] or entry.page,10,UDim2.fromOffset(10,19),UDim2.new(1,-20,0,14),C.muted)
				results[#results+1]={button=b,entry=entry};if #results>=40 then break end
			end
		end
		if #results==0 then local b=text(resultList,"NoResults","Aucune option trouvee.",12,UDim2.new(),UDim2.new(1,0,0,50),C.muted);results[1]={button=b} end
		highlight()
	end
	Config.openSearch=function()
		if Config.hideTooltip then Config.hideTooltip() end
		entries=Config.searchEntries();searchBox.Text="";findOptions();overlay.Visible=true
		paletteScale.Scale=math.min(1,(gui.AbsoluteSize.X-24)/430,(gui.AbsoluteSize.Y-24)/470)
		paletteWindow.Position=UDim2.fromScale(.5,.43);tween(paletteWindow,.25,{Position=UDim2.fromScale(.5,.4)})
		searchBox:CaptureFocus()
	end
	connect(searchBox:GetPropertyChangedSignal("Text"),findOptions)
	connect(UserInputService.InputBegan,function(input,processed)
    if Config.shortcutCapturing or os.clock()<(Config.shortcutCaptureUntil or 0) then return end
		if overlay.Visible then
			if input.KeyCode==Enum.KeyCode.Escape then hidePalette()
			elseif input.KeyCode==Enum.KeyCode.Down then selection=math.min(#results,selection+1);highlight()
			elseif input.KeyCode==Enum.KeyCode.Up then selection=math.max(1,selection-1);highlight()
			elseif input.KeyCode==Enum.KeyCode.Return and results[selection] and results[selection].entry then pick(results[selection].entry) end
		elseif not processed and not UserInputService:GetFocusedTextBox() and input.KeyCode==Enum.KeyCode.F2 then Config.openSearch() end
	end)
	local updateElapsed=0
	connect(RunService.Heartbeat,function(dt)
		updateElapsed+=dt;if updateElapsed<1 then return end;updateElapsed=0
		if View.open and View.page=="Profil" then
			gameStats.Text=#Players:GetPlayers().." / "..Players.MaxPlayers.." joueurs   ·   "..math.floor((os.clock()-View.started)/60).." min dans cette session"
			refreshFriends(false)
		end
	end)

	local legacySelect=selectTab
	local repaint
	Config.shellToggle=function(show)
		View.open=show;minimized=not show;mini.Visible=false;View.revision+=1;local revision=View.revision
		if show then
			Config.cancelPositionTween(main)
			main.Visible=true;main.GroupTransparency=.12
			refreshInterfaceLayout();if Config.placeShell then Config.placeShell() end
			tween(main,.24,{GroupTransparency=0})
		else
			tween(main,.18,{GroupTransparency=1})
			task.delay(.2,function() if not unloaded and revision==View.revision and not View.open then main.Visible=false end end)
		end
		if repaint then repaint() end
	end
	selectTab=function(name,index)
		if name=="Tools" then name="Utility" elseif name=="Jeux" then name="World" elseif name=="Combat" then name="Aim" end
		name=name or "Home";if name=="Home" then name="Profil" end;if not names[name] then return end
		View.page=name
		local group=groups[owner[name] or 1];View.last[group.id]=name
		local actual=name=="Home" and "Main" or name
		legacySelect(actual,index or table.find(tabNames,actual) or 1)
		for key,page in pairs(pages) do page.Visible=key==name and name~="Profil" end
		home.Visible,profileView.Visible=name=="Home",name=="Profil"
		if name=="Profil" then nickBox.Text=customNick end
		Config.shellToggle(true);refreshInterfaceLayout()
	end
	repaint=function()
		local name=View.page
		local group=groups[owner[name] or 1]
		title.Text=names[name] or name
		eyebrow.Visible=false
		local showTabs=#group.pages>1 and name~="Profil"
		tabs.Visible=showTabs
		for key,b in pairs(tabViews) do
			local index=table.find(group.pages,key)
			b.Visible=showTabs and index~=nil
			if index then b.Size,b.Position=UDim2.new(1/#group.pages,-6,1,-6),UDim2.new((index-1)/#group.pages,3,0,3) end
			b:SetAttribute("ChromeItem",true);b:SetAttribute("Selected",key==name);b.BackgroundTransparency=key==name and .85 or 1;b.BackgroundColor3=key==name and C.accent or Color3.new(1,1,1);b.TextColor3=key==name and C.text or C.muted
		end
		divider.Position=UDim2.fromOffset(12,38)
		local y=showTabs and 82 or 46
		pageHolder.Position,pageHolder.Size=UDim2.fromOffset(12,y),UDim2.new(1,-24,1,-y-10)
		for i,entry in ipairs(dockButtons) do
			local active=View.open and owner[name]==i and name~="Profil"
			entry.mark.Visible=active;entry.button:SetAttribute("Selected",active);entry.button.BackgroundTransparency=active and .85 or 1
			entry.button.BackgroundColor3=active and C.accent or Color3.new(1,1,1)
			entry.caption.TextColor3=active and C.text or C.muted
			for _,part in ipairs(entry.glyph:GetChildren()) do
                local color=active and C.text or C.muted
                if part:IsA("ImageLabel") then part.ImageColor3=color elseif part:IsA("Frame") then part.BackgroundColor3=color end
            end
		end
	end
	refreshInterfaceLayout=function()
		if unloaded then return end
		Theme.Background,Theme.Element,Theme.Button,Theme.ButtonHi=C.bg,C.surface,C.surface,C.hover
		Theme.Text,Theme.SubText,Theme.Border,Theme.BorderHi,Theme.Pill=C.text,C.secondary,C.line,C.accent,C.tint
		gui:SetAttribute("NavigationRail",true);gui:SetAttribute("UseColumns",false)
		-- Legacy theme callbacks cannot reintroduce the old navigation.
		for _,o in ipairs(retired:GetChildren()) do if o:IsA("GuiObject") then o.Visible=false end end
		mini.Visible=false;minBtn.Visible=false;banner.Visible=false;footer.Visible=false;tabBar.Visible=false;main.BackgroundColor3=C.bg
		local dockWidth=View.expanded and 195 or 44
		dockTitle.Visible=View.expanded;dockName.Visible=View.expanded
		local username=profileButton:FindFirstChild("ProfileUsername");if username then username.Visible=View.expanded end
		for _,entry in ipairs(dockButtons) do entry.caption.Visible=View.expanded end
		tween(dock,.22,{Size=UDim2.fromOffset(dockWidth,0)})
        expand.Position=UDim2.fromOffset(View.expanded and 159 or 8,9)
		expand.Text=View.expanded and "›" or "‹"
		-- The final shell layout owns window placement.
		if repaint then repaint() end
	end
	refreshWindowFit=function()
		if unloaded then return end
		local viewport=gui.AbsoluteSize
		if viewport.X<1 or viewport.Y<1 then return end
		local preferred=gui:GetAttribute("InterfaceScale") or 1
		local width=430
		local height=470
		WIDTH,HEIGHT=width,height
		local fit=math.max(.25,math.min(1,preferred,(viewport.X-100)/width,(viewport.Y-44)/height))
		scale.Scale=fit;main.Size=UDim2.fromOffset(width,height)
		local dockHeight=math.max(1,dock.AbsoluteSize.Y/math.max(.001,dockScale.Scale))
		local dockFit=math.min(1,math.max(.25,(viewport.Y-24)/dockHeight))
		dockScale.Scale=dockFit;if Config.fitHUD then Config.fitHUD() end
		refreshInterfaceLayout()
	end
	connect(gui:GetPropertyChangedSignal("AbsoluteSize"),refreshWindowFit)
	connect(gui:GetAttributeChangedSignal("InterfaceScale"),refreshWindowFit)
	connect(gui:GetAttributeChangedSignal("Theme"),function() task.defer(refreshWindowFit) end)
	local resize=retired:FindFirstChild("WindowResizeGrip");if resize then resize.Visible=false end
	Config.revealOption=function(row)
		for _,s in ipairs(folded) do
			for member in pairs(s.rows) do if row==member or row:IsDescendantOf(member) then s.open=true;fold(s);return end end
		end
	end
	local hudBinding=Config.bindings["interface.activeHUD"]
	if hudBinding then
		local get,set=hudBinding.get,hudBinding.set
		hudBinding.set=function(value) set(value);island.Visible=value end
		island.Visible=get()
	end
	for _,key in ipairs({"ActiveHUDCorner","WidgetMetric"}) do
		local control=settings:FindFirstChild(key)
		if control then control.Visible=false;for _,s in ipairs(folded) do s.rows[control]=false end end
	end
	connect(UserInputService.InputBegan,function(input,processed)
    if Config.shortcutCapturing or os.clock()<(Config.shortcutCaptureUntil or 0) then return end
		if unloaded or listeningTarget then return end
		if input.KeyCode==Enum.KeyCode.K and (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then Config.openSearch()
		elseif not processed and input.KeyCode==Enum.KeyCode.Escape and not UserInputService:GetFocusedTextBox() then Config.shellToggle(false) end
	end)
	Config.refreshIdentity=function()
		local nick=customNick~="" and customNick or player.DisplayName
		local username="@"..(customNick~="" and customNick or player.Name)
		greeting.Text="Bienvenue, "..nick;profileName.Text=nick;dockName.Text=nick
		nicknamePreview.Text,nicknamePreview.TextColor3=nick,customColor
		for _,root in ipairs({profileButton,identity,welcome}) do
			local field=root:FindFirstChild("ProfileUsername") or root:FindFirstChild("Username")
			if field then field.Text=username end
		end
	end
	Config.refreshIdentity()
	local fpsTime,fpsFrames,statsTime=0,0,0
	connect(RunService.RenderStepped,function(dt)
		if unloaded then return end
		fpsTime+=dt;fpsFrames+=1;statsTime+=dt
		if statsTime<.5 then return end;statsTime=0
		local fps=math.round(fpsFrames/math.max(.001,fpsTime));fpsTime,fpsFrames=0,0
		local ok,ping=pcall(function() return player:GetNetworkPing()*1000 end)
		local pingText=ok and (math.round(ping).." ms") or "-- ms"
		islandStats.Text=fps.." FPS";islandPing.Text=pingText
		if View.open then
			metricValues[1].Text,metricValues[2].Text,metricValues[3].Text=tostring(fps),pingText,tostring(#Players:GetPlayers())
			Config.refreshIdentity()
			local minutes=math.floor((os.clock()-View.started)/60)
			sessionLabel.Text="SESSION EN COURS  /  "..minutes.." min"
			menuHint.Text=(Config.shortcutNameFor and Config.shortcutNameFor("Menu") or toggleKey.Name).." : menu   ·   F2 / Ctrl + K : rechercher"
			local features=Config.activeFeatures and Config.activeFeatures() or {}
			activeText.Text=#features==0 and "Aucune fonction active. Tout est pret." or table.concat(features,"  ·  ")
		end
	end)
	do
	-- Glass surfaces retain readable text; no scene lighting changes are required.
	local function glass(o,amount)
		o.BackgroundTransparency=amount
		local edge=o:FindFirstChildOfClass("UIStroke") or stroke(o,Color3.fromRGB(40,40,45),1)
		edge.Color=Color3.fromRGB(40,40,45);edge.Transparency=.78
	end
	glass(main,.14);glass(dock,.14);glass(island,.14)
	for _,root in ipairs({pageHolder,panelHeader}) do for _,o in ipairs(root:GetDescendants()) do
		if o:IsA("Frame") and o.BackgroundTransparency<.95 then glass(o,.28) end
	end end
	-- Removed options are also omitted from the searchable index.
	local removed=setmetatable({},{__mode="k"})
	local function removeControl(o)
		if not o then return end
		removed[o]=true;o.Visible=false
		connect(o:GetPropertyChangedSignal("Visible"),function() if o.Visible then o.Visible=false end end)
	end
	gameCard.Parent=pages.Server:FindFirstChildOfClass("ScrollingFrame") or pages.Server
	gameCard.LayoutOrder=-1
	removeControl(gui:FindFirstChild("FreecamKeyBtn",true))
	for _,o in ipairs(pages.Tools:GetDescendants()) do
		if o:IsA("GuiObject") and o.Parent:IsA("ScrollingFrame") and (o.LayoutOrder>=20 or o.Name=="ToolsStatus") then removeControl(o) end
	end
	-- Keyboard configuration has one home: Settings > Shortcuts.
	for _,root in ipairs({pages.Main,pages.Profil}) do for _,o in ipairs(root:GetDescendants()) do
		if o:IsA("Frame") and (o.Name:lower():find("keybind") or o.Name=="FlyKeybind" or o.Name=="FreecamKey") then removeControl(o) end
	end end
	local originalEntries=Config.searchEntries
	Config.searchEntries=function()
		local filtered={}
		for _,entry in ipairs(originalEntries()) do
			local p=entry.row;local hidden=entry.page=="Jeux" or entry.page=="Player"
			while p and not hidden do if removed[p] then hidden=true end;p=p.Parent end
			if not hidden and entry.row.LayoutOrder>0 then filtered[#filtered+1]=entry end
		end
		return filtered
	end
	-- Numeric character controls use the same validated bindings as before.
	for _,spec in ipairs({{"Character_walk","personal.character.walk",0,150,"Vitesse de marche","personal.character.walkOn"},{"Character_height","personal.character.height",1,100,"Hauteur du saut","personal.character.jumpOn"}}) do
		local old=pages.Main:FindFirstChild(spec[1],true);local binding=Config.bindings[spec[2]]
		if old and binding then
			local parent,order=old.Parent,old.LayoutOrder;removeControl(old)
			local activation=Config.bindings[spec[6]]
			local control=slider(parent,"Slider_"..spec[1],spec[5],spec[3],spec[4],binding.get(),order,function(value)
				if activation and activation.get() then binding.set(value) end
			end)
			if Config.registerPersonalRow then Config.registerPersonalRow(control.row,"Mouvement") end
			local function refreshEnabled()
				local enabled=activation and activation.get() or false
				control.setEnabled(enabled)
				if Config.setPersonalRowVisible then Config.setPersonalRowVisible(control.row,enabled) else control.row.Visible=enabled end
			end
			if activation then
				local activate=activation.set
				activation.set=function(value) activate(value);refreshEnabled() end
			end
			local previousRefresh=Config.refreshCharacterSliders
			Config.refreshCharacterSliders=function() if previousRefresh then previousRefresh() end;refreshEnabled() end
			refreshEnabled()
			for _,x in ipairs(control.row:GetDescendants()) do if x:IsA("TextLabel") and x:GetAttribute("UserText") then
				local updating=false
				connect(x:GetPropertyChangedSignal("Text"),function() if not updating then updating=true;x.Text=tostring(binding.get());updating=false end end)
				x.Text=tostring(binding.get())
			end end
			local set=binding.set;binding.set=function(value) set(value);control.set(binding.get(),false) end
			glass(control.row,.28)
		end
	end
-- Compact player cards. Every local change has a matching restoration path.
local playersView,playersList=newPage("PlayersV14")
Config.playerCardsSurface={root=playersView,list=playersList}
do (function()
    local hidden,buttons={},{}
    local hiddenSession,hiddenSaved,remember={},{},{}
    local attached,pose,sittingHumanoid,originalSit,originalRotate
    local observing,following
    local recent={}
    local contacts
    local manualFriends={}
    local expanded
    local paintStates=function() end
    local categories={"Portage","Assises","Duo","Acrobaties"}
    local poses={
        {id="backpack",label="Sac à dos",category="Portage",x=0,y=.65,z=1.9,sit=true,yaw=180},
        {id="piggyback",label="À califourchon",category="Portage",x=0,y=1.15,z=1.65,sit=true},
        {id="front",label="Porté devant",category="Portage",x=0,y=.5,z=-1.9,sit=true,yaw=180},
        {id="shoulderLeft",label="Épaule gauche",category="Portage",x=-1.1,y=1.5,z=0,sit=true},
        {id="shoulderRight",label="Épaule droite",category="Portage",x=1.1,y=1.5,z=0,sit=true},
        {id="head",label="Sur la tête",category="Assises",x=0,y=1.4,z=0,sit=true,head=true},
        {id="shoulders",label="Sur les épaules",category="Assises",x=0,y=1.9,z=.15,sit=true},
        {id="seatLeft",label="Assis à gauche",category="Assises",x=-2,y=-.6,z=0,sit=true},
        {id="seatRight",label="Assis à droite",category="Assises",x=2,y=-.6,z=0,sit=true},
        {id="seatBack",label="Dos à dos assis",category="Assises",x=0,y=-.5,z=1.9,sit=true,yaw=180},
        {id="side",label="À droite",category="Duo",x=2,y=0,z=0,sit=false},
        {id="left",label="À gauche",category="Duo",x=-2,y=0,z=0,sit=false},
        {id="behind",label="Derrière",category="Duo",x=0,y=0,z=2.2,sit=false},
        {id="face",label="Face à face",category="Duo",x=0,y=0,z=-2.2,sit=false,yaw=180},
        {id="backToBack",label="Dos à dos",category="Duo",x=0,y=0,z=1.9,sit=false,yaw=180},
        {id="handstand",label="Poirier",category="Acrobaties",x=0,y=2.5,z=0,sit=false,head=true,roll=180},
        {id="plank",label="Planche",category="Acrobaties",x=0,y=2,z=0,sit=false,head=true,pitch=90},
        {id="flying",label="Envol",category="Acrobaties",x=0,y=1.8,z=2.5,sit=false,pitch=90},
        {id="balanceLeft",label="Équilibre gauche",category="Acrobaties",x=-1.7,y=2,z=0,sit=false,roll=-45},
        {id="balanceRight",label="Équilibre droite",category="Acrobaties",x=1.7,y=2,z=0,sit=false,roll=45},
    }
    local poseById={};for _,spec in ipairs(poses) do poseById[spec.id]=spec end
    local function isHidden(plr) local id=tostring(plr.UserId);return hiddenSaved[id]==true or hiddenSession[id]==true end
    local function stopPose()
        attached=nil;pose=nil
        if contacts then contacts:Destroy();contacts=nil end
        if sittingHumanoid and sittingHumanoid.Parent then sittingHumanoid.Sit=originalSit;sittingHumanoid.AutoRotate=originalRotate end
        sittingHumanoid=nil
        paintStates()
    end
    local function restoreHidden(plr)
        local state=hidden[plr];if not state then return end
        hidden[plr]=nil
        for _,connection in ipairs(state.connections) do connection:Disconnect() end
        for obj,connection in pairs(state.watches) do connection:Disconnect() end
        for obj,value in pairs(state.values) do
            if obj.LocalTransparencyModifier==1 then obj.LocalTransparencyModifier=value end
        end
    end
    local function applyHidden(plr)
        local previous=hidden[plr]
        if previous and previous.character~=plr.Character then restoreHidden(plr) end
        if hidden[plr] or plr==player or not plr.Character or not isHidden(plr) then return end
        local state={values={},watches={},connections={},character=plr.Character};hidden[plr]=state
        local function hide(obj)
            if not obj:IsA("BasePart") or state.values[obj]~=nil then return end
            state.values[obj]=obj.LocalTransparencyModifier
            state.watches[obj]=obj:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(function()
                if hidden[plr]==state and state.values[obj]~=nil and obj.LocalTransparencyModifier~=1 then obj.LocalTransparencyModifier=1 end
            end)
            obj.LocalTransparencyModifier=1
        end
        local function remove(obj)
            local value=state.values[obj];if value==nil then return end
            state.watches[obj]:Disconnect();state.watches[obj]=nil;state.values[obj]=nil
            if obj.LocalTransparencyModifier==1 then obj.LocalTransparencyModifier=value end
        end
        for _,obj in ipairs(plr.Character:GetDescendants()) do hide(obj) end
        table.insert(state.connections,plr.Character.DescendantAdded:Connect(hide))
        table.insert(state.connections,plr.Character.DescendantRemoving:Connect(remove))
    end
    local hiddenRender="TiagoHidden_"..game:GetService("HttpService"):GenerateGUID(false)
    RunService:BindToRenderStep(hiddenRender,Enum.RenderPriority.Camera.Value+1,function()
        for _,state in pairs(hidden) do
            for obj in pairs(state.values) do if obj.LocalTransparencyModifier~=1 then obj.LocalTransparencyModifier=1 end end
        end
    end)
    local function persistHidden()
        if Config.localStore and Config.localStore.ready then Config.flushLocal(true) end
    end
    local function hidePlayer(plr)
        if plr==player then return end
        local id=tostring(plr.UserId)
        if isHidden(plr) then hiddenSaved[id]=nil;hiddenSession[id]=nil;restoreHidden(plr)
        elseif remember[id] then hiddenSaved[id]=true;applyHidden(plr)
        else hiddenSession[id]=true;applyHidden(plr) end
        persistHidden();paintStates()
    end
    Config.bind("players.hiddenSaved",function() return table.clone(hiddenSaved) end,function(value)
        assert(type(value)=="table","Liste de joueurs attendue")
        local validated={};local count=0
        for id,enabled in pairs(value) do
            assert(type(id)=="string" and id:match("^%d+$") and type(enabled)=="boolean","Joueur invalide")
            count=count+1;assert(count<=1000,"Trop de joueurs mémorisés")
            if enabled and id~=tostring(player.UserId) then validated[id]=true end
        end
        hiddenSaved=validated
        for _,plr in ipairs(Players:GetPlayers()) do
            local id=tostring(plr.UserId)
            remember[id]=hiddenSaved[id]==true
            if isHidden(plr) then applyHidden(plr) else restoreHidden(plr) end
        end
        paintStates()
    end,100)
    local function startPose(plr,kind)
        if attached==plr and pose==kind then
            local entry=buttons[plr];if entry then entry.chosen[poseById[kind].category]=nil end
            stopPose();return
        end
        stopPose();stopFollow()
        if plr==player then return end
        local character=player.Character
        local hum=character and character:FindFirstChildOfClass("Humanoid")
        if not hum or not plr.Character then return end
        contacts=Instance.new("Folder");contacts.Name="PoseContacts";contacts.Parent=character
        for _,ownPart in ipairs(character:GetChildren()) do
            if ownPart:IsA("BasePart") and ownPart.CanCollide then
                for _,targetPart in ipairs(plr.Character:GetChildren()) do
                    if targetPart:IsA("BasePart") and targetPart.CanCollide then
                        local contact=Instance.new("NoCollisionConstraint")
                        contact.Part0=ownPart;contact.Part1=targetPart;contact.Parent=contacts
                    end
                end
            end
        end
        attached,pose,sittingHumanoid,originalSit,originalRotate=plr,kind,hum,hum.Sit,hum.AutoRotate
        local entry=buttons[plr]
        if entry then entry.chosen[poseById[kind].category]=kind end
        paintStates()
    end
    connect(RunService.PreSimulation,function()
        if not attached then return end
        local character=player.Character
        local root=character and character:FindFirstChild("HumanoidRootPart")
        local target=attached.Character
        local spec=poseById[pose]
        local anchor=target and target:FindFirstChild(spec.head and "Head" or "HumanoidRootPart")
        local targetHumanoid=target and target:FindFirstChildOfClass("Humanoid")
        if not root or root.Anchored or not anchor or not targetHumanoid or targetHumanoid.Health<=0 or not sittingHumanoid or sittingHumanoid.Health<=0 or attached.Parent~=Players then stopPose();return end
        sittingHumanoid.Sit=spec.sit;sittingHumanoid.AutoRotate=false
        local bodyScale=math.max(.65,anchor.Size.Y/2)
        local y=spec.head and (anchor.Size.Y/2+spec.y) or spec.y*bodyScale
        root.CFrame=anchor.CFrame*CFrame.new(spec.x*bodyScale,y,spec.z*math.max(1,anchor.Size.Z))*CFrame.Angles(math.rad(spec.pitch or 0),math.rad(spec.yaw or 0),math.rad(spec.roll or 0))
        root.AssemblyLinearVelocity=anchor.AssemblyLinearVelocity
        root.AssemblyAngularVelocity=Vector3.zero
    end)
    connect(player.CharacterRemoving,stopPose)
    playersList.Position=UDim2.fromOffset(0,80);playersList.Size=UDim2.new(1,0,1,-80);playersList.Flow.Padding=UDim.new(0,8)
    local search=make("TextBox",playersView,"PlayerSearch",{Text="",PlaceholderText="Rechercher un joueur…",ClearTextOnFocus=false,TextXAlignment=Enum.TextXAlignment.Left,Size=UDim2.new(1,-6,0,34),BackgroundColor3=C.surface,BackgroundTransparency=.1,BorderSizePixel=0,TextColor3=C.text,PlaceholderColor3=C.muted,Font=Enum.Font.GothamMedium,TextSize=12})
    corner(search,17);make("UIPadding",search,"Inset",{PaddingLeft=UDim.new(0,34),PaddingRight=UDim.new(0,12)});icon(playersView,"Search","search",UDim2.fromOffset(9,6)).Size=UDim2.fromOffset(20,20)
    local status=text(playersList,"Status","",11,UDim2.new(),UDim2.new(1,-6,0,30),C.muted);status.LayoutOrder=100000
    local function report(message) status.Text=message end
    local friendsOnly=false
    local sortMode="Nom"
    local maxDistance=nil
    local friends,pendingFriends={},{}
    local filter
    local filters=frame(playersView,"PlayerFilters",UDim2.new(1,-6,0,28),UDim2.fromOffset(0,42),C.surface);filters.BackgroundTransparency=1
    local friendButton=press(filters,"FriendsOnly","Amis : OFF",UDim2.new(.28,-4,1,0),UDim2.new(),function()
        friendsOnly=not friendsOnly;filter()
    end);friendButton.TextSize=10
    local sortButton=press(filters,"PlayerSort","Tri : Nom",UDim2.new(.36,-4,1,0),UDim2.new(.28,0,0,0),function()
        local modes={"Nom","Proches","Éloignés"};sortMode=modes[(table.find(modes,sortMode) or 1)%#modes+1];filter()
    end);sortButton.TextSize=10
    local distanceBox=make("TextBox",filters,"MaxDistance",{Text="",PlaceholderText="Max studs",ClearTextOnFocus=false,Position=UDim2.new(.64,0,0,0),Size=UDim2.new(.36,0,1,0),Font=Enum.Font.GothamMedium,TextSize=10,TextColor3=C.text,PlaceholderColor3=C.muted,BackgroundColor3=C.surface,BorderSizePixel=0});corner(distanceBox,8)
    connect(distanceBox.FocusLost,function()
        local value=distanceBox.Text:match("^%s*(.-)%s*$")
        if value=="" then maxDistance=nil
        else local number=tonumber(value)
            if number and number==number and number>=0 and number<=100000 then maxDistance=number else distanceBox.Text=maxDistance and tostring(maxDistance) or "" end
        end
        filter()
    end)
    local function checkFriend(plr)
        if friends[plr]~=nil or pendingFriends[plr] then return end
        if plr==player then friends[plr]=false;return end
        pendingFriends[plr]=true
        task.spawn(function()
            local ok,value=pcall(function() return player:IsFriendsWithAsync(plr.UserId) end)
            if not ok then ok,value=pcall(player.IsFriendsWith,player,plr.UserId) end
            pendingFriends[plr]=nil
            if not buttons[plr] then friends[plr]=nil;return end
            friends[plr]=ok and value==true or false
            if gui.Parent and buttons[plr] and buttons[plr].root.Parent then filter() end
        end)
    end

    local function flash(plr,kind)
        local token={kind=kind};recent[plr]=token
        task.delay(1.5,function() if recent[plr]==token then recent[plr]=nil;paintStates() end end)
    end
    local oldStopFollow,oldStopSpectate=stopFollow,stopSpectate
    stopFollow=function() oldStopFollow();following=nil;paintStates() end
    stopSpectate=function() oldStopSpectate();observing=nil;paintStates() end
    local function action(plr,kind)
        if kind=="contact" then
            local id=tostring(plr.UserId);manualFriends[id]=not manualFriends[id] or nil;filter();paintStates();return
        end
        if kind=="outfit" then if Config.outfitPreview then Config.outfitPreview.Open(plr) end;return end
        if plr.Parent~=Players then report("Ce joueur a quitté la session.");return end
        if plr==player and kind~="avatar" and kind~="stop" and kind~="spectate" and kind~="scope" then report("Choisis un autre joueur.");return end
        if kind=="follow" or kind=="spectate" then
            local character=plr.Character;local hum=character and character:FindFirstChildOfClass("Humanoid")
            if not hum or hum.Health<=0 then report("Personnage indisponible.");return end
        end
        if kind=="avatar" then
            local ok=pcall(function() game:GetService("GuiService"):InspectPlayerFromUserId(plr.UserId) end)
            if ok then flash(plr,"avatar") else report("L’inspection d’avatar est indisponible dans cette session.") end
        elseif kind=="hide" then hidePlayer(plr)
        elseif poseById[kind] then startPose(plr,kind)
        elseif kind=="stop" then stopPose();stopSpectate();stopFollow();observing=nil;following=nil;report("Pose et observation arrêtées.")
        elseif kind=="scope" then
            local id=tostring(plr.UserId);remember[id]=not remember[id]
            if isHidden(plr) then
                hiddenSaved[id]=remember[id] and true or nil;hiddenSession[id]=not remember[id] and true or nil;persistHidden()
            end
        elseif kind=="spectate" and observing==plr then stopSpectate();observing=nil
        elseif kind=="follow" and following==plr then stopFollow();following=nil
        else
            if kind=="follow" or kind=="teleport" then stopPose() end
            local ok,result=pcall(Config.playerActions[kind],plr)
            if not ok or result==false then report("Personnage indisponible.")
            elseif kind=="spectate" then observing=plr
            elseif kind=="follow" then following=plr
            elseif kind=="teleport" then flash(plr,"teleport");report("TP effectué.") end
        end
        paintStates()
    end
    local function paintExpansion()
        for plr,entry in pairs(buttons) do
            local open=expanded==plr
            entry.detail.Visible=open;entry.root.Size=UDim2.new(1,-6,0,open and 377 or 132)
            entry.more.Text=open and "-" or "+"
            for id,b in pairs(entry.poses) do b.Visible=poseById[id].category==entry.category end
        end
    end
    local function toggleExpanded(plr)
        if expanded==plr then expanded=nil else expanded=plr end
        paintExpansion();paintStates()
    end
    paintStates=function()
        for plr,entry in pairs(buttons) do
            local active={hide=isHidden(plr),spectate=observing==plr,follow=following==plr,avatar=recent[plr] and recent[plr].kind=="avatar",teleport=recent[plr] and recent[plr].kind=="teleport",poses=expanded==plr,contact=manualFriends[tostring(plr.UserId)]==true}
            for kind,b in pairs(entry.quick) do
                local enabled=active[kind]==true
                b:SetAttribute("Checked",enabled);b.BackgroundColor3=enabled and C.tint or C.sub or C.surface;b.TextColor3=enabled and C.accent or C.muted
                b.Glyph.ImageColor3=enabled and C.accent or C.muted
                local caption=entry.labels[kind]
                caption.Text=(kind=="hide" and (enabled and "Masqué" or "Visible") or (kind=="avatar" and enabled and "Ouvert") or (kind=="teleport" and enabled and "Fait") or b:GetAttribute("ActionLabel"))
                caption.TextColor3=enabled and C.accent or C.muted
            end
            for kind,b in pairs(entry.poses) do
                local enabled=attached==plr and pose==kind
                local chosen=entry.chosen[poseById[kind].category]==kind
                b:SetAttribute("Checked",enabled);b:SetAttribute("Chosen",chosen)
                b.Text=(enabled and "ON  " or chosen and "Choisi  " or "OFF  ")..poseById[kind].label
                b.BackgroundColor3=enabled and C.tint or C.surface;b.TextColor3=enabled and C.accent or C.text
            end
            for name,b in pairs(entry.categoryButtons) do
                b:SetAttribute("Selected",entry.category==name);b.BackgroundColor3=entry.category==name and C.tint or C.surface
                b.TextColor3=entry.category==name and C.accent or C.muted
            end
            local saved=remember[tostring(plr.UserId)]==true
            entry.scope.Text="Masquage : "..(saved and "Mémorisé" or "Session").."   >"
            entry.scope:SetAttribute("Checked",saved)
        end
    end
    filter=function()
        local query=search.Text:lower():match("^%s*(.-)%s*$");local count=0
        local ownRoot=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        local ordered={}
        for plr,entry in pairs(buttons) do
            local root=plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            entry.distance=ownRoot and root and (ownRoot.Position-root.Position).Magnitude or nil
            entry.distanceLabel.Text=entry.distance and (math.floor(entry.distance+.5).." st") or "—"
            local named=(plr.DisplayName.." @"..plr.Name):lower():find(query,1,true)~=nil
            local isFriend=friends[plr]==true or manualFriends[tostring(plr.UserId)]==true
            entry.friendTag.Visible=isFriend
            local friend=not friendsOnly or isFriend
            local near=maxDistance==nil or (entry.distance~=nil and entry.distance<=maxDistance)
            entry.root.Visible=named and friend and near
            if entry.root.Visible then count=count+1 end
            ordered[#ordered+1]={player=plr,entry=entry}
        end
        table.sort(ordered,function(a,b)
            if sortMode~="Nom" then
                local left,right=a.entry.distance,b.entry.distance
                if left==nil and right~=nil then return false end
                if right==nil and left~=nil then return true end
                if left~=right then if sortMode=="Proches" then return left<right else return left>right end end
            end
            local left,right=a.player.DisplayName:lower(),b.player.DisplayName:lower()
            if left==right then return a.player.UserId<b.player.UserId end
            return left<right
        end)
        for i,item in ipairs(ordered) do item.entry.root.LayoutOrder=i end
        friendButton.Text=friendsOnly and "Amis : ON" or "Amis : OFF";friendButton:SetAttribute("Checked",friendsOnly)
        sortButton.Text="Tri : "..sortMode
        report(count==0 and (friendsOnly and next(pendingFriends) and "Vérification des amis…" or "Aucun joueur trouvé.") or "")
    end

    local function render()
        local list=Players:GetPlayers()
        table.sort(list,function(a,b) if a.DisplayName==b.DisplayName then return a.UserId<b.UserId end;return a.DisplayName:lower()<b.DisplayName:lower() end)
        for i,plr in ipairs(list) do
            local entry=buttons[plr]
            if not entry then
                local row=tile(playersList,"Player_"..plr.UserId,132,i);row.BackgroundTransparency=.08;corner(row,14)
                local portrait=avatar(row,"Avatar",34,UDim2.fromOffset(12,10));portrait.Image="rbxthumb://type=AvatarHeadShot&id="..plr.UserId.."&w=150&h=150"
                local display=text(row,"Display",plr.DisplayName,13,UDim2.fromOffset(56,9),UDim2.new(1,-94,0,21));display.Font=Enum.Font.GothamBold;display:SetAttribute("UserText",true)
                local username=text(row,"Username","@"..plr.Name,11,UDim2.fromOffset(56,30),UDim2.new(1,-190,0,18),C.muted);username:SetAttribute("UserText",true)
                local more=press(row,"More","+",UDim2.fromOffset(26,24),UDim2.new(1,-36,0,8),function() toggleExpanded(plr) end)
                local detail=frame(row,"Actions",UDim2.new(1,-24,0,239),UDim2.fromOffset(12,133),C.surface);detail.BackgroundTransparency=1;detail.Visible=false
                entry={root=row,detail=detail,more=more,quick={},labels={},poses={},category="Portage",categoryButtons={},chosen={}};buttons[plr]=entry
                entry.friendTag=text(row,"FriendTag","[AMI]",10,UDim2.new(1,-126,0,31),UDim2.fromOffset(40,18),Color3.fromRGB(34,197,94));entry.friendTag.Visible=false
                entry.distanceLabel=text(row,"PlayerDistance","—",10,UDim2.new(1,-78,0,34),UDim2.fromOffset(64,16),C.muted)
                entry.distanceLabel.TextXAlignment=Enum.TextXAlignment.Right
                entry.scope=press(detail,"HideScope","",UDim2.new(1,0,0,30),UDim2.new(),function() action(plr,"scope") end)
                entry.scope.TextSize=11
                local stop=press(detail,"Stop","Arrêter les actions",UDim2.new(1,0,0,28),UDim2.fromOffset(0,207),function() action(plr,"stop") end);stop.TextSize=11
                local quick=frame(row,"QuickActions",UDim2.new(1,-24,0,60),UDim2.fromOffset(12,58),C.sub or C.surface);quick.BackgroundTransparency=1
                make("UIGridLayout",quick,"ActionGrid",{CellSize=UDim2.new(.25,-3,0,28),CellPadding=UDim2.fromOffset(4,4),FillDirectionMaxCells=4,SortOrder=Enum.SortOrder.LayoutOrder})
                for n,spec in ipairs({{10723346959,"Observer","spectate"},{10734886004,"TP","teleport"},{10747382750,"Suivre","follow"},{10709762327,"Poses","poses"},{10734952036,"Avatar","avatar"},{10734952036,"Tenue","outfit"},{10723346871,"Visible","hide"},{10734952036,"Ami","contact"}}) do
                    local actionKey=spec[3]
                    local b=press(quick,"Action_"..actionKey,"",UDim2.fromOffset(0,28),UDim2.new(),function()
                        if actionKey=="poses" then toggleExpanded(plr) else action(plr,actionKey) end
                    end);b.LayoutOrder=n;b:SetAttribute("SubCard",true);b.BackgroundColor3=C.sub or C.surface;b.TextSize=11;corner(b,6);b:SetAttribute("Tooltip",spec[2]);b:SetAttribute("ActionLabel",spec[2])
                    make("ImageLabel",b,"Glyph",{Image="rbxassetid://"..spec[1],Size=UDim2.fromOffset(14,14),AnchorPoint=Vector2.new(0,.5),Position=UDim2.new(0,6,.5,0),BackgroundTransparency=1,ImageColor3=C.muted})
                    entry.quick[actionKey]=b
                    local caption=text(b,"Label_"..actionKey,spec[2],9,UDim2.fromOffset(23,0),UDim2.new(1,-26,1,0),C.muted);caption.TextXAlignment=Enum.TextXAlignment.Left;entry.labels[actionKey]=caption
                end
                for n,name in ipairs(categories) do
                    local b=press(detail,"Category_"..n,name,UDim2.new(.25,-3,0,28),UDim2.new((n-1)*.25,0,0,40),function()
                        entry.category=name;paintExpansion();paintStates()
                    end)
                    b.TextSize=10;entry.categoryButtons[name]=b
                end
                local categoryIndex={}
                for _,spec in ipairs(poses) do
                    local n=categoryIndex[spec.category] or 0;categoryIndex[spec.category]=n+1
                    local b=press(detail,"Pose_"..spec.id,"",UDim2.new(.5,-4,0,36),UDim2.new(n%2*.5,0,0,79+math.floor(n/2)*40),function() action(plr,spec.id) end)
                    b.TextSize=10;entry.poses[spec.id]=b
                end
                connect(plr.CharacterRemoving,function() restoreHidden(plr);if attached==plr then stopPose() end end)
                connect(plr.CharacterAdded,function() applyHidden(plr);paintStates() end)
                local id=tostring(plr.UserId);if hiddenSaved[id] then remember[id]=true end
                applyHidden(plr)
            end
            entry.root.LayoutOrder=i;entry.root.Display.Text=plr.DisplayName
            checkFriend(plr)
        end
        filter();paintExpansion();paintStates()
    end
    connect(search:GetPropertyChangedSignal("Text"),function() playersList.CanvasPosition=Vector2.zero;filter() end)
    connect(Players.PlayerAdded,render)
    connect(Players.PlayerRemoving,function(plr)
        restoreHidden(plr);if attached==plr then stopPose() end
        if buttons[plr] then buttons[plr].root:Destroy();buttons[plr]=nil end
        if observing==plr then stopSpectate();observing=nil end
        if following==plr then stopFollow();following=nil end
        friends[plr]=nil;pendingFriends[plr]=nil
        if expanded==plr then expanded=nil end;filter();paintStates()
    end)
    local filterElapsed=0
    connect(RunService.Heartbeat,function(dt)
        filterElapsed=filterElapsed+dt
        if filterElapsed<.75 then return end;filterElapsed=0
        if View.open and View.page=="Player" then filter() end
    end)
    local cleanup=personalControls.cleanupTools
    personalControls.cleanupTools=function()
        stopPose();RunService:UnbindFromRenderStep(hiddenRender);for plr in pairs(hidden) do restoreHidden(plr) end;cleanup()
    end
    connect(gui.Destroying,function() stopPose();RunService:UnbindFromRenderStep(hiddenRender);for plr in pairs(hidden) do restoreHidden(plr) end end)
    Config.bind("players.localFriends",function() return table.clone(manualFriends) end,function(value)
        assert(type(value)=="table","Liste d'amis locale invalide.")
        local nextFriends,count={},0
        for id,enabled in pairs(value) do
            count+=1;assert(count<=200 and type(id)=="string" and #id<=16 and id:match("^%d+$") and type(enabled)=="boolean","Ami local invalide.")
            if enabled then nextFriends[id]=true end
        end
        manualFriends=nextFriends;filter();paintStates()
    end)
    Config.playerCardsSurface.stopActions=function() stopPose();stopFollow();stopSpectate() end
    render()
end)() end

	-- Game-aware library.
	local scriptsView,scriptsList=newPage("GameScriptsV5")
	do
	local scriptsInfo=tile(scriptsList,"ScriptsInfo",92,0);glass(scriptsInfo,.25)
	text(scriptsInfo,"Eyebrow","TA BIBLIOTHEQUE",9,UDim2.fromOffset(18,12),UDim2.new(1,-36,0,18),C.accent)
	text(scriptsInfo,"Title","Scripts pour ta session",17,UDim2.fromOffset(18,32),UDim2.new(1,-36,0,26))
	local scriptsStatus=text(scriptsInfo,"Status","Recherche des scripts compatibles...",10,UDim2.fromOffset(18,63),UDim2.new(1,-36,0,20),C.muted)
	local registryRows={};local scriptCleanups={};local libraryRevision=0
	Config.gameScriptsSurface={list=scriptsList,cleanups=scriptCleanups}
	do
	local previousScriptSearch=Config.searchEntries
	local personalSearchProviders={}
	Config.registerScriptSearch=function(id,provider)
		assert(type(id)=="string" and type(provider)=="function","Source de recherche invalide")
		personalSearchProviders[id]=provider
		return function() if personalSearchProviders[id]==provider then personalSearchProviders[id]=nil end end
	end
	Config.searchEntries=function()
		local entries=previousScriptSearch()
		for _,row in ipairs(registryRows) do
			if row.Parent and row:GetAttribute("PersonalScript") then
				entries[#entries+1]={row=row,page="Scripts",title=row:GetAttribute("SearchTitle"),search=row:GetAttribute("SearchText")}
			end
		end
		for scriptId,provider in pairs(personalSearchProviders) do
			local ok,options=pcall(provider)
			if ok and type(options)=="table" then
				for i,option in ipairs(options) do
					if option.row and option.row.Parent and type(option.title)=="string" and type(option.reveal)=="function" then
						entries[#entries+1]={id=scriptId..":"..i,row=option.row,page="Scripts",title=option.title,category=option.category or scriptId,search=Config.normalizeSearch(option.title.." "..(option.search or "").." "..scriptId),reveal=option.reveal}
					end
				end
			end
		end
		return entries
	end
	end
    Config.bundledGameScripts=assert(loadstring([=======[
-- Built by Olivia — https://discord.gg/ojailbreaks
-- & HUB : catalogue personnel.
local function launch(context)
return (function(...)
-- Built by Olivia — https://discord.gg/ojailbreaks
-- TIAGO Blox Fruits / adaptive client / 2026-12-10
-- Standalone executor script. No downloaded code or account-specific identifiers.
-- Does not unlock seas, quest prerequisites, raids, purchases or server permissions.
local launchContext=...
if type(launchContext)~="table" then launchContext=nil end
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local Http=game:GetService("HttpService")
local TS=game:GetService("TeleportService")
local Tween=game:GetService("TweenService")
local started=os.clock()
while not game:IsLoaded() and os.clock()-started<30 do task.wait(.1) end
assert(game.GameId==994732206,"Ce script est reserve a Blox Fruits.")
local player=Players.LocalPlayer
assert(player,"Client Roblox requis.")
local env=type(getgenv)=="function" and getgenv() or _G
if env.TiagoBlox and type(env.TiagoBlox.Destroy)=="function" then env.TiagoBlox.Destroy() end
local C={orientation="Vertical",opacity=68,farm=false,weapon="Melee",quest="Auto",haki=true,hitAssist=true,stats=false,stat="Melee",batch=3,speed=220,height=5,attackDelay=.4,lowHealth=20,esp=false,light=false}
local defaults=table.clone(C)
local path="TiagoBlox-settings-v1.json"
local alive=true
local cons,workers,collision,lights,markers={},{},{},{},{}
local catalogue,islands={},{}
local guide,quests,guideState,combat,hitRemote
local quest,activeQuest,target,moveGoal,moveLook,velocity
local suspended=false
local deathTimes={}
local status="Initialisation..."
local lastError=""
local kills,completed,initialLevel=0,0,0
local lastQuestCall,lastAttack,lastHaki,lastStats,lastScan,lastRefresh=0,0,0,0,0,0
local lastTarget,lastTargetHealth,lastDamageTime
local progressUID,progressCount
local skipUntil={}
local gui,rootPanel,body,statusLabel,profileLabel,questLabel,footer
local pages,updateControls={},{}
local API={version=1}
env.TiagoBlox=API
local function connect(signal,fn) local c=signal:Connect(fn);cons[#cons+1]=c;return c end
local function spawn(fn) local t=task.spawn(fn);workers[#workers+1]=t;return t end
local function data(name)
    local d=player:FindFirstChild("Data");local v=d and d:FindFirstChild(name)
    return v and v:IsA("ValueBase") and v.Value or nil
end
local function character()
    local c=player.Character;local h=c and c:FindFirstChildOfClass("Humanoid");local r=c and c:FindFirstChild("HumanoidRootPart")
    if h and r and h.Health>0 then return c,h,r end
end
local function norm(s) return (tostring(s):gsub("%s*%[.-%]",""):lower():gsub("[^%w]","")) end
local function position(x)
    if typeof(x)=="Vector3" then return x end
    if typeof(x)=="CFrame" then return x.Position end
    if typeof(x)=="Instance" then
        if x:IsA("BasePart") then return x.Position end
        if x:IsA("Model") then return x:GetPivot().Position end
    end
end
local function message(s) status=tostring(s) end
local function restoreCollision()
    for p,v in pairs(collision) do if p.Parent then pcall(function() p.CanCollide=v end) end end
    table.clear(collision)
end
local function cancelMotion()
    moveGoal=nil;moveLook=nil
    if velocity then velocity:Destroy();velocity=nil end
    restoreCollision()
    local _,_,r=character();if r then r.AssemblyLinearVelocity=Vector3.zero end
end
local function stopFarm(text)
    C.farm=false;suspended=false;target=nil;cancelMotion()
    message(text or "Arrete.")
    for _,f in ipairs(updateControls) do f() end
end
local function save()
    if type(writefile)~="function" then return false,"Sauvegarde fichier indisponible." end
    local copy=table.clone(C);copy.farm=false;copy.stats=false
    local ok,err=pcall(writefile,path,Http:JSONEncode({version=1,settings=copy}))
    return ok,err
end
do
    if type(isfile)=="function" and type(readfile)=="function" then
        pcall(function()
            if not isfile(path) then return end
            local raw=readfile(path);assert(#raw<16384)
            local v=Http:JSONDecode(raw);assert(v.version==1 and type(v.settings)=="table")
            for k,default in pairs(defaults) do local x=v.settings[k];if type(x)==type(default) and k~="farm" and k~="stats" then C[k]=x end end
        end)
    end
    local function bounded(k,a,b) local v=C[k];C[k]=type(v)=="number" and v==v and math.clamp(v,a,b) or defaults[k] end
    bounded("opacity",35,100);if C.orientation~="Vertical" and C.orientation~="Horizontal" then C.orientation="Vertical" end;bounded("speed",60,300);bounded("height",0,10);bounded("attackDelay",.25,2);bounded("lowHealth",0,60);bounded("batch",1,100)
    if not table.find({"Melee","Sword","Blox Fruit","Gun","Defense"},C.stat) then C.stat="Melee" end
end
local remote=RS:WaitForChild("Remotes",12)
remote=remote and remote:FindFirstChild("CommF_")
local remoteBusy=false
local function command(...)
    if not remote or not remote:IsA("RemoteFunction") then return false,"CommF_ indisponible." end
    if remoteBusy then return false,"Commande precedente en attente." end
    remoteBusy=true
    local args=table.pack(...);local done=false;local result
    local thread=task.spawn(function() result=table.pack(pcall(remote.InvokeServer,remote,table.unpack(args,1,args.n)));done=true;remoteBusy=false end)
    local deadline=os.clock()+8
    while alive and not done and os.clock()<deadline do task.wait(.05) end
    if not done then pcall(task.cancel,thread);remoteBusy=false;return false,"Le serveur ne repond pas (8 s)." end
    return table.unpack(result,1,result.n)
end
local function requireBounded(module)
    if not module then return nil,"Module absent." end
    local done,ok,value=false,false,nil
    local t=task.spawn(function() ok,value=pcall(require,module);done=true end)
    local deadline=os.clock()+8
    while alive and not done and os.clock()<deadline do task.wait(.05) end
    if not done then pcall(task.cancel,t);return nil,"Chargement du module trop long." end
    return ok and value or nil,not ok and tostring(value) or nil
end
local function spawnParts()
    local o=workspace:FindFirstChild("_WorldOrigin");local s=o and o:FindFirstChild("EnemySpawns")
    return s and s:GetChildren() or {}
end
local function seaNumber()
    local minimum=math.huge
    if guide and guide.Data then for _,n in pairs(guide.Data.NPCList or {}) do for _,l in pairs(n.Levels or {}) do minimum=math.min(minimum,tonumber(l) or math.huge) end end end
    if minimum<700 then return 1 elseif minimum<1500 then return 2 elseif minimum<math.huge then return 3 end
    local places={[2753915549]=1,[4442272183]=2,[7449423635]=3,[100117331123089]=3}
    return places[game.PlaceId]
end
local function rebuild()
    local spawns={}
    for _,s in ipairs(spawnParts()) do local p=position(s);if p then local k=norm(s.Name);spawns[k]=spawns[k] or {};table.insert(spawns[k],p) end end
    local result={}
    if type(quests)=="table" and guide and guide.Data then
        for id,rows in pairs(quests) do if type(rows)=="table" and id~="CitizenQuest" and id~="BartiloQuest" then
            for index,q in pairs(rows) do if type(q)=="table" and type(q.Task)=="table" and tonumber(q.LevelReq) and tonumber(index) then
                for enemy,count in pairs(q.Task) do
                    local list=spawns[norm(enemy)]
                    if tonumber(count) and count>1 and list and #list>0 then
                        local giver,bestDistance
                        for _,npc in pairs(guide.Data.NPCList or {}) do
                            local p=position(npc.Position)
                            if p and table.find(npc.Levels or {},q.LevelReq) then
                                local distance=math.huge;for _,s in ipairs(list) do distance=math.min(distance,(p-s).Magnitude) end
                                if not bestDistance or distance<bestDistance then giver=npc;bestDistance=distance end
                            end
                        end
                        if giver then result[#result+1]={key=tostring(id)..":"..index,id=id,index=tonumber(index),level=q.LevelReq,enemy=enemy,count=count,giver=position(giver.Position),npc=giver.NPCName,spawns=list} end
                    end
                end
            end end
        end end
    end
    table.sort(result,function(a,b) if a.level==b.level then return a.key<b.key end;return a.level<b.level end)
    catalogue=result
    return #result
end
local function selectQuest(level,mode)
    local best
    for _,q in ipairs(catalogue) do
        if q.level<=level then
            if mode and mode~="Auto" and q.key==mode then return q end
            if not best or q.level>best.level then best=q end
        end
    end
    if mode and mode~="Auto" then return nil end
    return best
end
local function nearestSpawn(q,from)
    local best,d
    for _,p in ipairs(q.spawns) do local n=(from-p).Magnitude;if not d or n<d then best=p;d=n end end
    return best
end
local function refreshIslands()
    local result={};local seen={}
    local function add(name,p)
        if not p then return end
        local key=name..":"..math.floor(p.X/200)..":"..math.floor(p.Z/200)
        if seen[key] then return end;seen[key]=true
        result[#result+1]={name=name,position=p}
    end
    -- Quest NPCs are standable arrival points; map location centers can be under terrain.
    if guide and guide.Data then for _,npc in pairs(guide.Data.NPCList or {}) do add(npc.NPCName,position(npc.Position)) end end
    local map=workspace:FindFirstChild("Map")
    if map then
        for _,name in ipairs({"SpawnPoint","Spawn","SpawnLocation","HomePoint"}) do
            for _,v in ipairs(map:GetDescendants()) do if v.Name==name and v:IsA("BasePart") then local ancestor=v:FindFirstAncestorOfClass("Model");add(ancestor and ancestor.Name or v.Name,v.Position) end end
        end
    end
    local origin=workspace:FindFirstChild("_WorldOrigin");local loc=origin and origin:FindFirstChild("Locations")
    if loc then
        local opts=RaycastParams.new();opts.FilterType=Enum.RaycastFilterType.Include;opts.FilterDescendantsInstances=map and {map} or {}
        for _,v in ipairs(loc:GetChildren()) do if v:IsA("BasePart") and v.Name~="Sea" and not v.Name:find("Trial") then
            local p=v.Position
            local hit=workspace:Raycast(p+Vector3.new(0,500,0),Vector3.new(0,-1000,0),opts)
            if hit then add(v.Name,hit.Position+Vector3.new(0,4,0)) end
        end end
    end
    table.sort(result,function(a,b) return a.name<b.name end);islands=result
end
local function go(p,look) moveGoal=p;moveLook=look end
local function allTools()
    local result={}
    for _,container in ipairs({player:FindFirstChild("Backpack"),player.Character}) do if container then for _,v in ipairs(container:GetChildren()) do if v:IsA("Tool") and table.find({"Melee","Sword","Gun","Blox Fruit"},v.ToolTip) then result[#result+1]=v end end end end
    table.sort(result,function(a,b) return a.Name<b.Name end);return result
end
local function equipped()
    local c,h=character();if not c then return end
    local tools=allTools();local choice
    for _,t in ipairs(tools) do if t.Name==C.weapon then choice=t;break end end
    if not choice then for _,t in ipairs(tools) do if t.ToolTip==C.weapon then choice=t;break end end end
    if choice and choice.Parent~=c then h:EquipTool(choice) end
    return choice
end
local function questUI()
    -- The game's quest state uses stable enemy identifiers, independent of UI locale.
    if guideState and guideState.Data then
        local current=guideState.Data.QuestData
        if type(current)=="table" and type(current.Info)=="table" then
            local names={};for name in pairs(current.Info.Task or {}) do names[#names+1]=name end
            return true,table.concat(names," "),current
        end
        if current==false or current==nil then return false,"" end
    end
    local pg=player:FindFirstChildOfClass("PlayerGui");local main=pg and pg:FindFirstChild("Main")
    local q=main and main:FindFirstChild("Quest")
    if not q and pg then
        local hud=pg:FindFirstChild("HUDRoot");q=hud and hud:FindFirstChild("QuestWindow",true)
    end
    if not q then return false,"" end
    local text=""
    for _,v in ipairs(q:GetDescendants()) do if v:IsA("TextLabel") then text=text.." "..v.Text end end
    local visible=q:IsA("GuiObject") and q.Visible
    local ancestor=q.Parent
    while visible and ancestor and ancestor~=pg do
        if ancestor:IsA("GuiObject") and not ancestor.Visible then visible=false end
        if ancestor:IsA("ScreenGui") and not ancestor.Enabled then visible=false end
        ancestor=ancestor.Parent
    end
    return visible,text
end
local function findEnemy(q,from)
    local enemies=workspace:FindFirstChild("Enemies");if not enemies then return end
    local best,d
    for _,v in ipairs(enemies:GetChildren()) do
        if v:IsA("Model") and norm(v.Name)==norm(q.enemy) and (skipUntil[v] or 0)<os.clock() then
            local h=v:FindFirstChildOfClass("Humanoid");local p=v:FindFirstChild("HumanoidRootPart") or v.PrimaryPart
            if h and p and h.Health>0 then local n=(from-p.Position).Magnitude;if not d or n<d then best=v;d=n end end
        end
    end
    return best
end
local function farmStep()
    if not C.farm then return end
    local c,h,r=character()
    if not c then cancelMotion();message("Reprise apres reapparition...");return end
    local ratio=h.Health/math.max(1,h.MaxHealth)*100
    if ratio<=C.lowHealth then suspended=true end
    if suspended then
        target=nil;moveLook=nil
        if ratio<math.min(100,C.lowHealth+30) then
            local refuge=activeQuest or selectQuest(tonumber(data("Level")) or 1,C.quest)
            if refuge then go(refuge.giver+Vector3.new(0,20,0)) end
            message("Pause soin : "..math.floor(ratio).." % / retour au PNJ");return
        end
        suspended=false
    end
    local q=selectQuest(tonumber(data("Level")) or 1,C.quest)
    quest=q
    if not q then stopFarm("Aucune quete compatible chargee. Actualise le catalogue.");return end
    local visible,text,record=questUI()
    if record then
        local count=0;for _,v in pairs(record.Progress or {}) do if type(v)=="number" then count+=v end end
        if record.UID==progressUID then kills+=math.max(0,count-(progressCount or 0)) end
        progressUID=record.UID;progressCount=count
    end
    if activeQuest and visible and not norm(text):find(norm(activeQuest.enemy),1,true) then
        stopFarm("Une autre quete est active : abandonne-la ou termine-la, puis relance.");return
    end
    if not visible then
        if activeQuest then completed+=1;activeQuest=nil end
        go(q.giver+Vector3.new(0,2,3));message("Quete : "..q.enemy.." / trajet vers le PNJ")
        if (r.Position-q.giver).Magnitude<12 and os.clock()-lastQuestCall>3 then
            lastQuestCall=os.clock()
            local ok,err=command("StartQuest",q.id,q.index)
            if not alive or not C.farm then return end
            if not ok then message("Quete refusee : "..tostring(err));return end
            task.wait(.6)
            local shown,content=questUI()
            if shown and norm(content):find(norm(q.enemy),1,true) then activeQuest=q else message("Attente de validation de la quete par le serveur.") end
        end
        return
    end
    if not activeQuest then
        for _,candidate in ipairs(catalogue) do if norm(text):find(norm(candidate.enemy),1,true) and candidate.level<=(tonumber(data("Level")) or 1) then activeQuest=candidate;break end end
        if not activeQuest then stopFarm("Quete active non reconnue. Termine-la ou abandonne-la avant le farm.");return end
    end
    q=activeQuest
    local e=findEnemy(q,r.Position);target=e
    if not e then
        lastTarget=nil
        local s=nearestSpawn(q,r.Position);if s then go(s+Vector3.new(0,5,0)) end
        message("Attente des ennemis : "..q.enemy);return
    end
    local eh=e:FindFirstChildOfClass("Humanoid");local er=e:FindFirstChild("HumanoidRootPart") or e.PrimaryPart
    if e~=lastTarget then lastTarget=e;lastTargetHealth=eh.Health;lastDamageTime=os.clock() end
    if eh.Health<lastTargetHealth then lastDamageTime=os.clock();lastTargetHealth=eh.Health end
    local dest=er.Position+Vector3.new(0,C.height,3)
    go(dest,er.Position)
    message("Combat : "..q.enemy.." / "..math.ceil(eh.Health).." PV")
    if (r.Position-er.Position).Magnitude>14 then lastDamageTime=os.clock();return end
    if os.clock()-lastDamageTime>22 then
        stopFarm("Aucun degat confirme depuis 22 s. Essaie une autre arme ou verifie le combat manuellement.");return
    end
    local tool=equipped()
    if not tool then stopFarm("Aucune arme compatible : choisis Melee ou une arme disponible.");return end
    if C.haki and not c:FindFirstChild("HasBuso") and os.clock()-lastHaki>10 then lastHaki=os.clock();command("Buso");if not C.farm or not alive then return end end
    if os.clock()-lastAttack>=C.attackDelay then
        lastAttack=os.clock()
        if combat and type(combat.Attack)=="function" and (tool.ToolTip=="Melee" or tool.ToolTip=="Sword") then
            combat:Attack(tool)
            if C.hitAssist and hitRemote then
                task.delay(.12,function()
                    local _,_,part=character()
                    if alive and C.farm and e.Parent and er.Parent and part and (part.Position-er.Position).Magnitude<=14 then
                        hitRemote:FireServer(er,{})
                    end
                end)
            end
        else
            tool:Activate()
            task.delay(.08,function() pcall(function() tool:Deactivate() end) end)
        end
    end
end
local function statStep()
    if not C.stats or os.clock()-lastStats<1.5 then return end
    local n=math.min(math.floor(C.batch),tonumber(data("Points")) or 0)
    if n<=0 then return end
    local serverStat=C.stat=="Blox Fruit" and "Demon Fruit" or C.stat
    lastStats=os.clock();local ok,err=command("AddPoint",serverStat,n)
    if not ok then C.stats=false;message("Stats arretees : "..tostring(err)) end
end
local function setLight(on)
    local lighting=game:GetService("Lighting")
    if on then
        if next(lights)==nil then lights={Brightness=lighting.Brightness,ClockTime=lighting.ClockTime,Ambient=lighting.Ambient,FogEnd=lighting.FogEnd} end
        lighting.Brightness=2;lighting.ClockTime=14;lighting.Ambient=Color3.fromRGB(180,180,180);lighting.FogEnd=100000
    else for k,v in pairs(lights) do lighting[k]=v end;table.clear(lights) end
end
local function clearMarkers() for _,x in ipairs(markers) do x:Destroy() end;table.clear(markers) end
local function refreshESP()
    clearMarkers();if not C.esp then return end
    local npcs=workspace:FindFirstChild("NPCs");if not npcs then return end
    for _,n in ipairs(npcs:GetChildren()) do if n:IsA("Model") and (n.Name:find("Quest") or n.Name:find("Dealer")) then
        local h=Instance.new("Highlight");h.Name="TiagoBloxMarker";h.Adornee=n;h.FillColor=Color3.fromRGB(228,228,231);h.FillTransparency=.8;h.OutlineTransparency=.1;h.Parent=gui;markers[#markers+1]=h
    end end
end
local palette={bg=Color3.fromRGB(10,10,11),card=Color3.fromRGB(21,21,23),hover=Color3.fromRGB(31,31,34),line=Color3.fromRGB(40,40,45),text=Color3.fromRGB(244,244,245),muted=Color3.fromRGB(124,124,134),accent=Color3.fromRGB(228,228,231),tint=Color3.fromRGB(31,31,34),green=Color3.fromRGB(105,218,165)}
if launchContext and type(launchContext.theme)=="table" then
    for k in pairs(palette) do if typeof(launchContext.theme[k])=="Color3" then palette[k]=launchContext.theme[k] end end
end
local panel,dock,pageTitle,pageHint,searchBox
local dockItems={}
local activePage="Accueil"
local expanded,pinned=false,false
local function make(class,parent,props)
    local x=Instance.new(class);for k,v in pairs(props or {}) do x[k]=v end;x.Parent=parent;return x
end
local function round(x,r) make("UICorner",x,{CornerRadius=UDim.new(0,r or 10)}) end
local function edge(x,color,alpha) return make("UIStroke",x,{Color=color or palette.line,Thickness=1,Transparency=alpha or .55,ApplyStrokeMode=Enum.ApplyStrokeMode.Border}) end
local function motion(x,t,props) if x and x.Parent then Tween:Create(x,TweenInfo.new(t,Enum.EasingStyle.Quint,Enum.EasingDirection.Out),props):Play() end end
local function label(parent,text,height)
    return make("TextLabel",parent,{Size=UDim2.new(1,0,0,height or 28),BackgroundTransparency=1,Text=text,TextColor3=palette.text,Font=Enum.Font.GothamMedium,TextSize=12,TextXAlignment=Enum.TextXAlignment.Left,TextWrapped=true})
end
local function atText(parent,name,text,size,pos,dim,color)
    local t=label(parent,text,dim.Y.Offset);t.Name=name;t.Position=pos;t.Size=dim;t.TextSize=size;t.TextColor3=color or palette.text;return t
end
local function surface(parent,name,height,order)
    local f=make("Frame",parent,{Name=name,LayoutOrder=order or 0,Size=UDim2.new(1,0,0,height),BackgroundColor3=palette.card,BackgroundTransparency=1-C.opacity/100,BorderSizePixel=0})
    round(f,15);edge(f);return f
end
local function monogram(parent,pos)
    local t=make("Frame",parent,{Name="TiagoMonogram",Size=UDim2.fromOffset(23,23),Position=pos,BackgroundTransparency=1})
    make("TextLabel",t,{Name="Ampersand",Text="&",Font=Enum.Font.GothamBold,TextSize=25,TextColor3=palette.accent,BackgroundTransparency=1,Size=UDim2.fromScale(1,1)})
    return t
end
local atlas={home={16898613509,869,453},user={16898613869,967,563},eye={16898613869,563,967},globe={16898613777,771,0},grid={16898613699,967,759},settings={16898613777,771,257},search={16898613777,404,918}}
local function glyph(parent,key,pos)
    local spec=atlas[key] or atlas.grid
    return make("ImageLabel",parent,{Name="Glyph",Image="rbxassetid://"..spec[1],ImageRectOffset=Vector2.new(spec[2],spec[3]),ImageRectSize=Vector2.new(48,48),Size=UDim2.fromOffset(22,22),Position=pos,BackgroundTransparency=1,ImageColor3=palette.muted})
end
local order=0
local function button(parent,text,fn,description)
    order+=1
    local x=make("TextButton",parent,{Name="Action",LayoutOrder=order,Size=UDim2.new(1,0,0,description and 66 or 46),BackgroundColor3=palette.card,BackgroundTransparency=.05,TextColor3=palette.text,Text=text,TextXAlignment=Enum.TextXAlignment.Left,Font=Enum.Font.GothamMedium,TextSize=12,AutoButtonColor=false,BorderSizePixel=0})
    x:SetAttribute("SearchText",text.." "..(description or ""));round(x,12)
    make("UIPadding",x,{PaddingLeft=UDim.new(0,16),PaddingRight=UDim.new(0,16)})
    local outline=edge(x);local scale=make("UIScale",x,{Scale=1})
    if description then
        x.Text="";atText(x,"Title",text,12,UDim2.fromOffset(0,9),UDim2.new(1,-25,0,22))
        atText(x,"Description",description,10,UDim2.fromOffset(0,33),UDim2.new(1,-25,0,22),palette.muted)
    end
    connect(x.MouseEnter,function() motion(x,.16,{BackgroundColor3=palette.hover});motion(outline,.16,{Color=palette.accent,Transparency=.5}) end)
    connect(x.MouseLeave,function() motion(x,.18,{BackgroundColor3=palette.card});motion(outline,.18,{Color=palette.line,Transparency=.55});motion(scale,.15,{Scale=1}) end)
    connect(x.MouseButton1Down,function() motion(scale,.09,{Scale=.985}) end)
    connect(x.MouseButton1Up,function() motion(scale,.16,{Scale=1}) end)
    connect(x.Activated,function() spawn(function() local ok,err=pcall(fn);if not ok and alive then lastError=tostring(err);message("Erreur : "..lastError:sub(1,140)) end end) end)
    return x
end
local function toggle(parent,text,key,changed)
    local b=button(parent,text,function() C[key]=not C[key];if changed then changed(C[key]) end;for _,f in ipairs(updateControls) do f() end;save() end)
    local track=make("Frame",b,{Name="Switch",Size=UDim2.fromOffset(36,20),Position=UDim2.new(1,-38,.5,-10),BackgroundColor3=palette.hover,BorderSizePixel=0});round(track,10)
    local knob=make("Frame",track,{Name="Knob",Size=UDim2.fromOffset(14,14),Position=UDim2.fromOffset(3,3),BackgroundColor3=palette.text,BorderSizePixel=0});round(knob,7)
    local function refresh()
        if not b.Parent then return end
        b:SetAttribute("Enabled",C[key]);motion(track,.2,{BackgroundColor3=C[key] and palette.accent or palette.hover});motion(knob,.2,{Position=UDim2.fromOffset(C[key] and 19 or 3,3)})
    end
    updateControls[#updateControls+1]=refresh;refresh();return b
end
local function cycle(parent,title,key,values,changed)
    local valueLabel
    local b=button(parent,title,function()
        local list=type(values)=="function" and values() or values
        if #list==0 then message("Aucune valeur disponible.");return end
        C[key]=list[((table.find(list,C[key]) or 0)%#list)+1];valueLabel.Text=tostring(C[key]).."  >";if changed then changed(C[key]) end;save()
    end)
    valueLabel=atText(b,"Value",tostring(C[key]).."  >",11,UDim2.new(.58,0,0,0),UDim2.new(.42,-2,1,0),palette.accent)
    valueLabel.TextXAlignment=Enum.TextXAlignment.Right;valueLabel.TextTruncate=Enum.TextTruncate.AtEnd;valueLabel.TextWrapped=false
    return b
end
local function page(name)
    local p=make("ScrollingFrame",body,{Name=name,Size=UDim2.fromScale(1,1),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=2,ScrollBarImageColor3=palette.accent,AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new(),Visible=false})
    make("UIListLayout",p,{Padding=UDim.new(0,10),SortOrder=Enum.SortOrder.LayoutOrder})
    make("UIPadding",p,{PaddingRight=UDim.new(0,7),PaddingBottom=UDim.new(0,14)})
    pages[name]=p;return p
end
local hints={Accueil="Ta progression et les informations de ta session.",Farm="Configure le farm selon ton personnage.",Quetes="Choisis un objectif ou laisse le niveau decider.",Iles="Retrouve les destinations de ta mer.",Stats="Repartis les points disponibles de ton personnage.",Reglages="Personnalise ton espace et tes raccourcis."}
local function filterPage()
    local p=pages[activePage];if not p then return end
    local query=searchBox and searchBox.Text:lower() or ""
    for _,v in ipairs(p:GetChildren()) do if v:IsA("GuiObject") then
        local text=v:GetAttribute("SearchText")
        v.Visible=query=="" or text~=nil and text:lower():find(query,1,true)~=nil
    end end
end
local function show(name)
    activePage=name
    for k,p in pairs(pages) do p.Visible=k==name end
    if pageTitle then pageTitle.Text=name end;if pageHint then pageHint.Text=hints[name] or "" end
    if searchBox then searchBox.Text="" end
    for k,item in pairs(dockItems) do
        item.mark.Visible=k==name;motion(item.icon,.18,{ImageColor3=k==name and palette.accent or palette.muted});item.button.BackgroundColor3=k==name and palette.tint or palette.bg
    end
    if pages[name] then pages[name].CanvasPosition=Vector2.zero end
end
local function rebuildLists()
    for _,name in ipairs({"Quetes","Iles"}) do local p=pages[name];for _,v in ipairs(p:GetChildren()) do if v:IsA("GuiObject") then v:Destroy() end end end
    label(pages.Quetes,"QUETES DE TA MER",22).TextColor3=palette.accent
    button(pages.Quetes,"Selection automatique selon mon niveau",function() C.quest="Auto";stopFarm("Quete automatique selectionnee.");save() end,"Le prochain objectif suit la progression de ton personnage.")
    for _,q in ipairs(catalogue) do local entry=q
        local b=button(pages.Quetes,q.enemy,function()
            if entry.level>(tonumber(data("Level")) or 1) then message("Niveau insuffisant : "..entry.level);return end
            C.quest=entry.key;stopFarm("Quete selectionnee : "..entry.enemy);save()
        end,"Niveau "..q.level.."  /  "..q.npc)
        b.Name="Quest_"..q.key;b:SetAttribute("QuestLevel",q.level)
    end
    label(pages.Iles,"DESTINATIONS DISPONIBLES",22).TextColor3=palette.accent
    button(pages.Iles,"Annuler le trajet",function() stopFarm("Trajet annule.") end)
    for _,island in ipairs(islands) do local entry=island
        button(pages.Iles,entry.name,function() stopFarm();go(entry.position+Vector3.new(0,3,0));message("Trajet : "..entry.name) end,"Mer actuelle  /  lancer le trajet  >")
    end
end
local function buildUI()
    gui=make("ScreenGui",player:WaitForChild("PlayerGui",12),{Name="TiagoBloxFruits",ResetOnSpawn=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling,DisplayOrder=2147483647,IgnoreGuiInset=false})
    gui:SetAttribute("InterfaceVersion",7);gui:SetAttribute("Style","TiagoControlSpace")
    if not Run:IsStudio() then pcall(function() gui.Parent=game:GetService("CoreGui") end) end
    rootPanel=make("Frame",gui,{Name="Window",Size=UDim2.fromOffset(820,560),Position=UDim2.new(.5,-410,.5,-280),BackgroundTransparency=1,BorderSizePixel=0})
    panel=make("Frame",rootPanel,{Name="TiagoPanel",Size=UDim2.new(1,-72,1,0),BackgroundColor3=palette.bg,BackgroundTransparency=1-C.opacity/100,BorderSizePixel=0,ClipsDescendants=true});round(panel,20);edge(panel,palette.line,.25)
    local header=make("Frame",panel,{Name="Header",Size=UDim2.new(1,0,0,126),BackgroundTransparency=1,Active=true})
    atText(header,"Brand","& HUB  /  CONTROL SPACE",9,UDim2.fromOffset(24,18),UDim2.new(1,-160,0,16),palette.accent)
    pageTitle=atText(header,"PageTitle","Accueil",23,UDim2.fromOffset(24,43),UDim2.new(1,-150,0,30));pageTitle.Font=Enum.Font.GothamBold
    pageHint=atText(header,"PageHint",hints.Accueil,11,UDim2.fromOffset(24,79),UDim2.new(1,-48,0,22),palette.muted)
    local function small(text,x,fn) local b=button(header,text,fn);b.Size=UDim2.fromOffset(32,32);b.Position=UDim2.new(1,x,0,24);b.TextXAlignment=Enum.TextXAlignment.Center;for _,v in ipairs(b:GetChildren()) do if v:IsA("UIPadding") then v:Destroy() end end;return b end
    small("X",-56,function() API.Destroy() end)
    small("-",-96,function() rootPanel.Visible=false end)
    local search=small("",-136,function() searchBox.Visible=not searchBox.Visible;if searchBox.Visible then searchBox:CaptureFocus() else searchBox.Text="" end end);glyph(search,"search",UDim2.fromOffset(5,5))
    local line=make("Frame",panel,{Position=UDim2.fromOffset(24,117),Size=UDim2.new(1,-48,0,1),BackgroundColor3=palette.line,BorderSizePixel=0})
    searchBox=make("TextBox",header,{Name="OptionSearch",Position=UDim2.fromOffset(24,73),Size=UDim2.new(1,-48,0,31),BackgroundColor3=palette.card,Text="",PlaceholderText="Rechercher dans cette categorie...",TextColor3=palette.text,PlaceholderColor3=palette.muted,Font=Enum.Font.GothamMedium,TextSize=11,ClearTextOnFocus=false,Visible=false});round(searchBox,8)
    make("UIPadding",searchBox,{PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,10)})
    connect(searchBox:GetPropertyChangedSignal("Text"),filterPage)
    body=make("Frame",panel,{Name="Pages",Position=UDim2.fromOffset(24,134),Size=UDim2.new(1,-48,1,-185),BackgroundTransparency=1})
    dock=make("Frame",rootPanel,{Name="TiagoDock",Position=UDim2.new(1,-48,0,0),Size=UDim2.new(0,48,1,0),BackgroundColor3=palette.bg,BackgroundTransparency=1-C.opacity/100,ClipsDescendants=true,BorderSizePixel=0});round(dock,26);edge(dock,palette.line,.15)
    local logo=button(dock,"",function() show("Accueil") end);logo.Name="DockLogo";logo.Size=UDim2.fromOffset(32,32);logo.Position=UDim2.fromOffset(8,16);logo:FindFirstChildOfClass("UIPadding"):Destroy();monogram(logo,UDim2.fromOffset(4,4))
    atText(dock,"Wordmark","& HUB",12,UDim2.fromOffset(68,20),UDim2.fromOffset(95,24)).Font=Enum.Font.GothamBold
    local tabs={{"Accueil","home"},{"Farm","user"},{"Quetes","grid"},{"Iles","globe"},{"Stats","eye"},{"Reglages","settings"}}
    for i,item in ipairs(tabs) do
        local name=item[1];page(name)
        local b=button(dock,"",function() show(name) end);b.Name="Dock_"..name;b.Size=UDim2.new(1,-12,0,40);b.Position=UDim2.fromOffset(6,66+(i-1)*47);b.BackgroundTransparency=0
        local icon=glyph(b,item[2],UDim2.fromOffset(-8,9));local caption=atText(b,"Caption",name,12,UDim2.fromOffset(45,0),UDim2.fromOffset(105,40))
        local mark=make("Frame",b,{Name="ActiveDot",Position=UDim2.fromOffset(-16,13),Size=UDim2.fromOffset(3,14),BackgroundColor3=palette.accent,BorderSizePixel=0});round(mark,2)
        dockItems[name]={button=b,icon=icon,caption=caption,mark=mark}
    end
    local stop=button(dock,"",function() API.Stop();message("Tous les automatismes sont arretes.") end);stop.Name="EmergencyStop";stop.Size=UDim2.new(1,-12,0,36);stop.Position=UDim2.fromOffset(6,365)
    local stopIcon=make("Frame",stop,{Name="StopIcon",Size=UDim2.fromOffset(10,10),Position=UDim2.fromOffset(-3,13),BackgroundColor3=Color3.fromRGB(234,146,164),BorderSizePixel=0});round(stopIcon,3)
    atText(stop,"Caption","Arreter",11,UDim2.fromOffset(45,0),UDim2.fromOffset(105,36),palette.muted)
    make("Frame",dock,{Position=UDim2.fromOffset(12,419),Size=UDim2.new(1,-24,0,1),BackgroundColor3=palette.line,BorderSizePixel=0})
    local avatar=make("ImageLabel",dock,{Name="Avatar",Image="rbxthumb://type=AvatarHeadShot&id="..player.UserId.."&w=150&h=150",Size=UDim2.fromOffset(28,28),Position=UDim2.fromOffset(10,438),BackgroundColor3=palette.tint,BorderSizePixel=0});round(avatar,14)
    atText(dock,"DisplayName",player.DisplayName,11,UDim2.fromOffset(68,434),UDim2.fromOffset(98,20))
    atText(dock,"GameName","Blox Fruits",9,UDim2.fromOffset(68,455),UDim2.fromOffset(98,17),palette.muted)
    local function syncDockLabels()
        local showLabels=C.orientation~="Horizontal" and dock.Size.X.Offset>=150
        for _,v in ipairs(dock:GetDescendants()) do
            if v:IsA("TextLabel") then
                v.Visible=showLabels;v.TextWrapped=false;v.TextTruncate=Enum.TextTruncate.AtEnd
            end
        end
    end
    connect(dock:GetPropertyChangedSignal("Size"),syncDockLabels)
    syncDockLabels()
    local function layoutDock(on)
        expanded=on
        local horizontal=C.orientation=="Horizontal"
        local logo=dock:FindFirstChild("DockLogo")
        local pin=dock:FindFirstChild("DockExpand")
        local avatar=dock:FindFirstChild("Avatar")
        local stop=dock:FindFirstChild("EmergencyStop")
        if horizontal then
            dock.AnchorPoint=Vector2.new(.5,1)
            motion(dock,.25,{Size=UDim2.fromOffset(416,48),Position=UDim2.new(.5,0,1,0)})
            motion(panel,.25,{Size=UDim2.new(1,0,1,-72)})
            logo.Position=UDim2.fromOffset(8,8)
            for i,name in ipairs({"Accueil","Farm","Quetes","Iles","Stats","Reglages"}) do
                local item=dockItems[name];item.button.Size=UDim2.fromOffset(36,36);item.button.Position=UDim2.fromOffset(52+(i-1)*44,6)
            end
            stop.Size=UDim2.fromOffset(36,36);stop.Position=UDim2.fromOffset(322,6)
            avatar.Position=UDim2.fromOffset(376,10)
        else
            dock.AnchorPoint=Vector2.new(0,0)
            local w=on and 176 or 48
            motion(dock,.25,{Size=UDim2.new(0,w,1,0),Position=UDim2.new(1,-w,0,0)})
            motion(panel,.25,{Size=UDim2.new(1,-w-24,1,0)})
            logo.Position=UDim2.fromOffset(8,16)
            for i,name in ipairs({"Accueil","Farm","Quetes","Iles","Stats","Reglages"}) do
                local item=dockItems[name];item.button.Size=UDim2.new(1,-12,0,40);item.button.Position=UDim2.fromOffset(6,66+(i-1)*47)
            end
            stop.Size=UDim2.new(1,-12,0,36);stop.Position=UDim2.fromOffset(6,365)
            avatar.Position=UDim2.fromOffset(10,438)
        end
        if pin then pin.Visible=not horizontal end
        rootPanel:SetAttribute("DockOrientation",C.orientation)
        syncDockLabels()
    end
    local pin=button(dock,"<",function() pinned=not pinned;layoutDock(pinned) end);pin.Name="DockExpand";pin.Size=UDim2.new(1,-16,0,28);pin.Position=UDim2.new(0,8,1,-40);pin.TextXAlignment=Enum.TextXAlignment.Center;pin:FindFirstChildOfClass("UIPadding"):Destroy()
    local hoverVersion=0
    connect(dock.MouseEnter,function() hoverVersion+=1;layoutDock(true) end)
    connect(dock.MouseLeave,function() hoverVersion+=1;local token=hoverVersion;task.delay(.3,function() if alive and token==hoverVersion and not pinned then layoutDock(false) end end) end)
    local welcome=surface(pages.Accueil,"Welcome",132,0)
    make("UIGradient",welcome,{Color=ColorSequence.new(Color3.fromRGB(36,28,54),palette.card),Rotation=20})
    local portrait=make("ImageLabel",welcome,{Size=UDim2.fromOffset(58,58),Position=UDim2.fromOffset(18,21),Image=avatar.Image,BackgroundColor3=palette.tint,BorderSizePixel=0});round(portrait,29)
    atText(welcome,"Greeting","Bienvenue, "..player.DisplayName,19,UDim2.fromOffset(92,16),UDim2.new(1,-112,0,30)).Font=Enum.Font.GothamBold
    profileLabel=atText(welcome,"Profile","Chargement du profil...",11,UDim2.fromOffset(94,51),UDim2.new(1,-112,0,67),palette.muted)
    local objective=surface(pages.Accueil,"CurrentQuest",106,1)
    atText(objective,"Eyebrow","TON OBJECTIF",9,UDim2.fromOffset(18,12),UDim2.new(1,-36,0,18),palette.accent)
    questLabel=atText(objective,"Quest","Catalogue en cours...",12,UDim2.fromOffset(18,34),UDim2.new(1,-36,0,59))
    local live=surface(pages.Accueil,"SessionStatus",77,2)
    local dot=make("Frame",live,{Position=UDim2.fromOffset(18,21),Size=UDim2.fromOffset(6,6),BackgroundColor3=palette.green,BorderSizePixel=0});round(dot,3)
    statusLabel=atText(live,"Status","En attente.",11,UDim2.fromOffset(34,12),UDim2.new(1,-52,0,53),palette.muted)
    button(pages.Accueil,"Configurer le farm  >",function() show("Farm") end)
    toggle(pages.Farm,"Auto farm du niveau","farm",function(on) if not on then stopFarm();return end;if #catalogue==0 then stopFarm("Catalogue non charge.");return end;message("Farm actif.") end)
    cycle(pages.Farm,"Arme","weapon",function() local list={"Melee","Sword","Blox Fruit","Gun"};for _,t in ipairs(allTools()) do table.insert(list,t.Name) end;return list end)
    toggle(pages.Farm,"Haki armement automatique","haki")
    toggle(pages.Farm,"Detection assistee des coups","hitAssist")
    cycle(pages.Farm,"Hauteur de combat","height",{0,2,3,5,7})
    cycle(pages.Farm,"Intervalle attaques (s)","attackDelay",{.25,.4,.6,.8,1})
    cycle(pages.Farm,"Pause soin sous (%)","lowHealth",{0,15,20,30,40,50})
    button(pages.Farm,"Abandonner la quete actuelle",function() stopFarm();local ok,err=command("AbandonQuest");if ok then activeQuest=nil;message("Demande d'abandon envoyee.") else message(err) end end)
    toggle(pages.Stats,"Distribution automatique","stats")
    cycle(pages.Stats,"Statistique","stat",{"Melee","Defense","Sword","Gun","Blox Fruit"})
    cycle(pages.Stats,"Points par attribution","batch",{1,3,5,10,25,100})
    label(pages.Stats,"L'activation depense les points disponibles dans la statistique choisie.",42).TextColor3=palette.muted
    cycle(pages.Reglages,"Disposition du dock","orientation",{"Vertical","Horizontal"},function() layoutDock(pinned) end)
    cycle(pages.Reglages,"Opacite (%)","opacity",{50,60,68,75,82,90},function() panel.BackgroundTransparency=1-C.opacity/100;dock.BackgroundTransparency=1-C.opacity/100 end)
    cycle(pages.Reglages,"Vitesse du trajet","speed",{80,120,180,220,260,300})
    toggle(pages.Reglages,"Reperes des PNJ et marchands","esp",refreshESP)
    toggle(pages.Reglages,"Eclairage clair local","light",setLight)
    button(pages.Reglages,"Actualiser quetes et iles",function() stopFarm();rebuild();refreshIslands();rebuildLists();message("Catalogue actualise : "..#catalogue.." quetes.") end)
    button(pages.Reglages,"Sauvegarder mes reglages",function() local ok,err=save();message(ok and "Reglages sauvegardes." or tostring(err)) end)
    button(pages.Reglages,"Rejoindre ce serveur",function() stopFarm();TS:TeleportToPlaceInstance(game.PlaceId,game.JobId,player) end)
    for sea,cmd in ipairs({"TravelMain","TravelDressrosa","TravelZou"}) do local number,travel=sea,cmd
        button(pages.Reglages,"Voyager en mer "..number,function() stopFarm();local ok,result=command(travel);message(ok and ("Voyage demande au serveur : mer "..number) or tostring(result)) end,"Disponible si cette mer est deja debloquee.")
    end
    footer=atText(panel,"SessionFooter","INITIALISATION",10,UDim2.new(0,24,1,-37),UDim2.new(1,-48,0,24),palette.muted);footer.TextTruncate=Enum.TextTruncate.AtEnd;footer.TextWrapped=false
    local reopen=button(gui,"",function() rootPanel.Visible=not rootPanel.Visible end);reopen.Name="Reopen";reopen.Size=UDim2.fromOffset(44,44);reopen.Position=UDim2.new(1,-60,1,-64);reopen:FindFirstChildOfClass("UIPadding"):Destroy();round(reopen,16);monogram(reopen,UDim2.fromOffset(10,10))
    local scale=make("UIScale",rootPanel,{Scale=1})
    local function fit()
        local camera=workspace.CurrentCamera;if not camera then return end
        local v=camera.ViewportSize;scale.Scale=math.min(1,math.max(.25,(v.X-24)/820),math.max(.25,(v.Y-60)/560))
    end
    fit();local camera=workspace.CurrentCamera;if camera then connect(camera:GetPropertyChangedSignal("ViewportSize"),fit) end
    local dragging,origin,pointer
    connect(header.InputBegan,function(i) if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then dragging=i;origin=rootPanel.Position;pointer=i.Position end end)
    connect(Input.InputChanged,function(i) if dragging and (i.UserInputType==Enum.UserInputType.MouseMovement or i==dragging) then
        local d=i.Position-pointer;local cam=workspace.CurrentCamera;local v=cam and cam.ViewportSize or Vector2.new(1920,1080)
        local x=origin.X.Scale*v.X+origin.X.Offset+d.X;local y=origin.Y.Scale*v.Y+origin.Y.Offset+d.Y
        rootPanel.Position=UDim2.fromOffset(math.clamp(x,8,math.max(8,v.X-rootPanel.AbsoluteSize.X-8)),math.clamp(y,8,math.max(8,v.Y-rootPanel.AbsoluteSize.Y-8)))
    end end)
    connect(Input.InputEnded,function(i) if i==dragging then dragging=nil end end)
    connect(Input.InputBegan,function(i,processed)
        if processed or Input:GetFocusedTextBox() then return end
        if i.KeyCode==Enum.KeyCode.RightShift then rootPanel.Visible=not rootPanel.Visible end
        if i.KeyCode==Enum.KeyCode.Insert then API.Stop() end
    end)
    show("Accueil");layoutDock(false)
    if launchContext and launchContext.host and type(launchContext.host.close)=="function" then pcall(launchContext.host.close) end
end

function API.Destroy()
    if not alive then return end
    if API.searchCleanup then pcall(API.searchCleanup);API.searchCleanup=nil end
    alive=false;C.farm=false;C.stats=false;cancelMotion();clearMarkers();setLight(false)
    for _,c in ipairs(cons) do c:Disconnect() end
    for _,t in ipairs(workers) do if t~=coroutine.running() then pcall(task.cancel,t) end end
    if gui then gui:Destroy() end
    if env.TiagoBlox==API then env.TiagoBlox=nil end
    if launchContext and launchContext.host and launchContext.host.gui and launchContext.host.gui.Parent then pcall(launchContext.host.open,"Scripts") end
end
API.Stop=function() stopFarm();C.stats=false;for _,f in ipairs(updateControls) do f() end end
API.SetFarm=function(on) C.farm=on==true;if not C.farm then stopFarm() end;for _,f in ipairs(updateControls) do f() end end
API.SetWeapon=function(name) assert(type(name)=="string");C.weapon=name end
API.SetQuest=function(key)
    assert(type(key)=="string");stopFarm();C.quest=key;activeQuest=nil
end
API.TravelTo=function(name)
    for _,v in ipairs(islands) do if v.name==name then stopFarm();go(v.position+Vector3.new(0,3,0));return true end end
    return false,"Destination absente dans cette mer."
end
API.GetState=function()
    local q=selectQuest(tonumber(data("Level")) or 1,C.quest)
    return {alive=alive,orientation=C.orientation,sea=seaNumber(),level=data("Level"),farm=C.farm,stats=C.stats,quest=q and {id=q.id,index=q.index,enemy=q.enemy,level=q.level} or nil,catalogue=#catalogue,islands=#islands,status=status,error=lastError,kills=kills,completed=completed,moving=moveGoal~=nil}
end
API.PreviewLevel=function(level) local q=selectQuest(level,"Auto");return q and {id=q.id,index=q.index,enemy=q.enemy,level=q.level} or nil end
API.GetCatalogue=function() local rows={};for _,q in ipairs(catalogue) do rows[#rows+1]={id=q.id,index=q.index,level=q.level,enemy=q.enemy,npc=q.npc,spawns=#q.spawns} end;return rows end
buildUI()
if launchContext and launchContext.host and type(launchContext.host.registerSearch)=="function" then
    API.searchCleanup=launchContext.host.registerSearch("tiago.bloxfruits",function()
        local entries={}
        if not alive or not gui.Parent then return entries end
        for pageName,pageRoot in pairs(pages) do
            for _,row in ipairs(pageRoot:GetChildren()) do
                local terms=row:GetAttribute("SearchText")
                if row:IsA("GuiObject") and type(terms)=="string" then
                    local titleLabel=row:FindFirstChild("Title")
                    local title=titleLabel and titleLabel.Text or row:IsA("TextButton") and row.Text or terms
                    local target,targetPage=row,pageName
                    entries[#entries+1]={row=target,title=title,search=terms,category="Blox Fruits / "..pageName,reveal=function()
                        if not alive or not target.Parent then return end
                        gui.Enabled=true;rootPanel.Visible=true;show(targetPage)
                        task.defer(function()
                            if not alive or not target.Parent then return end
                            local scroll=pages[targetPage]
                            local ratio=1
                            local scaleObject=rootPanel:FindFirstChildOfClass("UIScale")
                            if scaleObject then ratio=math.max(.1,scaleObject.Scale) end
                            local y=scroll.CanvasPosition.Y+(target.AbsolutePosition.Y-scroll.AbsolutePosition.Y)/ratio-8
                            scroll.CanvasPosition=Vector2.new(0,math.max(0,y))
                        end)
                    end}
                end
            end
        end
        return entries
    end)
end
connect(gui.Destroying,function() if alive then API.Destroy() end end)
connect(player.CharacterAdded,function()
    activeQuest=nil;target=nil;cancelMotion()
    if C.farm then
        local now=os.clock();table.insert(deathTimes,now)
        while deathTimes[1] and now-deathTimes[1]>90 do table.remove(deathTimes,1) end
        if #deathTimes>=3 then stopFarm("3 reapparitions en 90 s : farm arrete. Verifie le trajet ou choisis une autre quete.");return end
    end
    message("Personnage recharge ; reprise si farm actif.")
end)
connect(Run.Heartbeat,function(dt)
    if not alive then return end
    local c,_,r=character()
    if not c then return end
    local holding=moveGoal~=nil or C.farm
    if not holding then if velocity or next(collision) then cancelMotion() end;return end
    if not velocity or velocity.Parent~=r then if velocity then velocity:Destroy() end;velocity=Instance.new("BodyVelocity");velocity.Name="TiagoBloxHold";velocity.MaxForce=Vector3.new(1e6,1e6,1e6);velocity.Velocity=Vector3.zero;velocity.Parent=r end
    for _,p in ipairs(c:GetDescendants()) do if p:IsA("BasePart") then if collision[p]==nil then collision[p]=p.CanCollide end;p.CanCollide=false end end
    if moveGoal then
        local endpoint=moveGoal
        local horizontal=Vector3.new(endpoint.X-r.Position.X,0,endpoint.Z-r.Position.Z).Magnitude
        -- Crossing the sea diagonally can immerse a fruit user. Cruise above water,
        -- then arrive inside the destination zone rather than swimming down to it.
        if horizontal>55 and not target and not (endpoint.Y< -150 and r.Position.Y< -150) then
            endpoint=Vector3.new(endpoint.X,math.max(130,r.Position.Y,endpoint.Y),endpoint.Z)
            if r.Position.Y<100 then endpoint=Vector3.new(r.Position.X,130,r.Position.Z) end
        end
        local delta=endpoint-r.Position;local d=delta.Magnitude
        local p
        if not target and r.Position.Y< -150 and moveGoal.Y> -150 then
            p=Vector3.new(r.Position.X,math.max(130,moveGoal.Y),r.Position.Z)
        elseif not target and horizontal<=55 and moveGoal.Y< -150 and math.abs(delta.Y)>300 then
            p=moveGoal
        else p=d<.05 and endpoint or r.Position+delta.Unit*math.min(d,C.speed*math.min(dt,.1)) end
        if moveLook and (moveLook-p).Magnitude>.05 then r.CFrame=CFrame.lookAt(p,moveLook) else r.CFrame=CFrame.new(p)*r.CFrame.Rotation end
        r.AssemblyLinearVelocity=Vector3.zero
        if (r.Position-moveGoal).Magnitude<2 then moveGoal=nil;if not C.farm then cancelMotion();message("Arrivee.") end end
    end
end)
spawn(function()
    quests=select(1,requireBounded(RS:FindFirstChild("Quests")))
    guide=select(1,requireBounded(RS:FindFirstChild("GuideModule")))
    local guideModule=RS:FindFirstChild("GuideModule")
    guideState=select(1,requireBounded(guideModule and guideModule:FindFirstChild("GuideData")))
    local controllers=RS:FindFirstChild("Controllers")
    combat=select(1,requireBounded(controllers and controllers:FindFirstChild("CombatController")))
    local modules=RS:FindFirstChild("Modules");local net=modules and modules:FindFirstChild("Net")
    local candidate=net and net:FindFirstChild("RE/RegisterHit")
    hitRemote=candidate and candidate:IsA("RemoteEvent") and candidate or nil
    if not alive then return end
    local deadline=os.clock()+20
    while guide and guide.Data and not next(guide.Data.NPCList or {}) and os.clock()<deadline do task.wait(.2) end
    if not alive then return end
    rebuild();refreshIslands();rebuildLists();setLight(C.light);refreshESP()
    initialLevel=tonumber(data("Level")) or 1
    message(#catalogue>0 and "Pret. Choisis tes options puis active le farm." or "Donnees de quetes indisponibles. Reessaie Actualiser.")
    while alive do
        local ok,err=pcall(farmStep)
        if not ok then lastError=tostring(err);stopFarm("Farm arrete : "..lastError:sub(1,120)) end
        if alive then local statOK,statErr=pcall(statStep);if not statOK then C.stats=false;lastError=tostring(statErr);message("Stats arretees : "..lastError:sub(1,120)) end end
        task.wait(.15)
    end
end)
spawn(function()
    while alive do
        task.wait(.5);if not alive then break end
        local s=API.GetState();local q=s.quest
        profileLabel.Text=string.format("%s  /  Mer %s\nNiveau %s (+%d)  /  Points : %s\nBeli : %s  /  Fragments : %s",player.DisplayName,tostring(s.sea or "?"),tostring(s.level or "?"),math.max(0,(tonumber(s.level) or initialLevel)-initialLevel),tostring(data("Points") or 0),tostring(data("Beli") or 0),tostring(data("Fragments") or 0))
        questLabel.Text=string.format("%d quetes de combat / %d destinations\nObjectif : %s\nQuetes terminees dans cette session : %d",#catalogue,#islands,q and (q.enemy.." / niv. "..q.level) or "aucun",completed)
        statusLabel.Text=status;footer.Text=(C.farm and "FARM ON  /  " or "PRET  /  ")..status
        if os.clock()-lastRefresh>12 then lastRefresh=os.clock();if C.esp then refreshESP() end end
        if os.clock()-lastScan>45 and not C.farm then lastScan=os.clock();rebuild() end
    end
end)
return API.Destroy

end)(context)
end
local entry={id="tiago.bloxfruits",name="Blox Fruits",gameName="Blox Fruits",iconUniverseId=994732206,universeIds={994732206},description="Farm adaptatif, quetes, iles et progression. Interface & HUB.",searchTerms="Selection automatique selon mon niveau Annuler le trajet Configurer le farm  > Auto farm du niveau Arme Haki armement automatique Detection assistee des coups Hauteur de combat Intervalle attaques (s) Pause soin sous (%) Abandonner la quete actuelle Distribution automatique Statistique Points par attribution Disposition du dock Opacite (%) Vitesse du trajet Reperes des PNJ et marchands Eclairage clair local Actualiser quetes et iles Sauvegarder mes reglages Rejoindre ce serveur Voyager en mer ",run=launch}
return {version=1,games={},universes={[994732206]={entry}},scripts={entry}}

]=======],"@TiagoGameScripts.lua"))()
    Config.builtinGameScripts={{id="tiago.catalogavatar",name="Catalog Avatar",gameName="Catalog Avatar Creator",iconUniverseId=2711375305,universeIds={2711375305},description="Avatar visible : aperçu 3D, copie locale, restauration et IDs des objets.",searchTerms="avatar visible copier tenue publique aperçu inspecter restaurer IDs accessoires",run=assert(loadstring([=====[
-- Catalog Avatar Creator: public in-session appearance tools.
return function(context)
    local Players=game:GetService("Players")
    local Input=game:GetService("UserInputService")
    local Run=game:GetService("RunService")
    local player=Players.LocalPlayer
    local host=context.host or {}
    local theme=context.theme or {}
    local color={bg=theme.bg or Color3.fromRGB(13,14,20),surface=theme.surface or Color3.fromRGB(26,27,36),text=theme.text or Color3.fromRGB(244,243,250),muted=theme.muted or Color3.fromRGB(169,168,188),accent=theme.accent or Color3.fromRGB(228,228,231)}
    local previous=player.PlayerGui:FindFirstChild("TiagoCatalogAvatar")
    if previous then previous:Destroy() end
    local gui=Instance.new("ScreenGui");gui.Name="TiagoCatalogAvatar";gui.ResetOnSpawn=false;gui.DisplayOrder=2147483646;gui.Parent=player.PlayerGui
    local alive=true;local revision=0;local selected=nil;local previewModel=nil;local description=nil
    local connections={};local itemIds={}
    local function connect(signal,fn) local c=signal:Connect(fn);connections[#connections+1]=c;return c end
    local function make(class,parent,name,properties)
        local object=Instance.new(class);object.Name=name
        for key,value in pairs(properties or {}) do object[key]=value end
        object.Parent=parent;return object
    end
    local function round(object,radius) make("UICorner",object,"Corner",{CornerRadius=UDim.new(0,radius)}) end
    local function label(parent,name,value,size,position,dimensions)
        return make("TextLabel",parent,name,{Text=value,Font=Enum.Font.GothamMedium,TextSize=size,TextColor3=color.text,TextXAlignment=Enum.TextXAlignment.Left,BackgroundTransparency=1,Position=position,Size=dimensions,TextTruncate=Enum.TextTruncate.AtEnd})
    end
    local panel=make("Frame",gui,"Panel",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(430,668),BackgroundColor3=color.bg,BorderSizePixel=0});round(panel,16)
    local scale=make("UIScale",panel,"Fit",{Scale=1})
    make("UIStroke",panel,"Border",{Color=color.accent,Thickness=1,Transparency=.6})
    label(panel,"Title","Catalog Avatar",21,UDim2.fromOffset(18,16),UDim2.new(1,-74,0,28))
    label(panel,"Subtitle","Avatar visible · repli local si le jeu refuse le port",11,UDim2.fromOffset(18,46),UDim2.new(1,-36,0,20)).TextColor3=color.muted
    local status=label(panel,"Status","Choisis un joueur pour charger son avatar.",11,UDim2.new(0,18,1,-46),UDim2.new(1,-36,0,34));status.TextWrapped=true
    local function report(message) if alive then status.Text=message end end
    local function button(parent,name,text,pos,size,callback)
        local b=make("TextButton",parent,name,{Text=text,Position=pos,Size=size,Font=Enum.Font.GothamMedium,TextSize=12,TextColor3=color.text,BackgroundColor3=color.surface,BorderSizePixel=0,AutoButtonColor=false});round(b,9)
        connect(b.Activated,callback);return b
    end
    button(panel,"Close","×",UDim2.new(1,-46,0,16),UDim2.fromOffset(28,28),function() gui:Destroy() end)
    local view=make("ViewportFrame",panel,"AvatarPreview",{Position=UDim2.fromOffset(18,80),Size=UDim2.new(1,-36,0,246),BackgroundColor3=color.surface,BackgroundTransparency=0,BorderSizePixel=0,Ambient=Color3.fromRGB(190,190,200),LightColor=Color3.new(1,1,1),LightDirection=Vector3.new(-1,-1,-1)});round(view,12)
    local world=make("WorldModel",view,"World",{})
    local camera=make("Camera",view,"Camera",{FieldOfView=35});view.CurrentCamera=camera
    local orbit={yaw=0,pitch=math.rad(7),zoom=1,focus=Vector3.zero,distance=10,dirty=false}
    local orbitPointer=nil
    local orbitLast=nil
    local function updateCamera()
        if not previewModel then return end
        local direction=Vector3.new(math.sin(orbit.yaw)*math.cos(orbit.pitch),math.sin(orbit.pitch),-math.cos(orbit.yaw)*math.cos(orbit.pitch))
        camera.CFrame=CFrame.lookAt(orbit.focus+direction*orbit.distance*orbit.zoom,orbit.focus)
        orbit.dirty=false
    end
    local function zoomBy(amount)
        orbit.zoom=math.clamp(orbit.zoom+amount,.55,2.2);updateCamera()
    end
    local previewControls=make("Frame",panel,"PreviewControls",{Position=UDim2.new(1,-124,0,92),Size=UDim2.fromOffset(104,28),BackgroundTransparency=1,ZIndex=2,Active=true})
    button(previewControls,"ZoomOut","-",UDim2.new(),UDim2.fromOffset(28,28),function() zoomBy(.15) end)
    button(previewControls,"ZoomIn","+",UDim2.fromOffset(36,0),UDim2.fromOffset(28,28),function() zoomBy(-.15) end)
    button(previewControls,"ResetView","↺",UDim2.fromOffset(72,0),UDim2.fromOffset(28,28),function() orbit.yaw=0;orbit.pitch=math.rad(7);orbit.zoom=1;updateCamera() end)
    view.Active=true
    connect(view.InputBegan,function(input)
        if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then orbitPointer=input;orbitLast=input.Position end
    end)
    connect(view.InputChanged,function(input)
        if input.UserInputType==Enum.UserInputType.MouseWheel then zoomBy(-input.Position.Z*.1) end
    end)
    connect(Input.InputChanged,function(input)
        if not orbitPointer then return end
        if input==orbitPointer or (orbitPointer.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement) then
            local delta=input.Position-orbitLast;orbitLast=input.Position
            orbit.yaw=orbit.yaw-delta.X*.012;orbit.pitch=math.clamp(orbit.pitch+delta.Y*.01,-1.1,1.1);orbit.dirty=true
        end
    end)
    connect(Input.InputEnded,function(input)
        if orbitPointer and (input==orbitPointer or (orbitPointer.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseButton1)) then orbitPointer=nil end
    end)
    connect(Input.WindowFocusReleased,function() orbitPointer=nil end)
    connect(Run.RenderStepped,function() if orbit.dirty then updateCamera() end end)

    local selectedLabel=label(panel,"Selected","Aucun joueur sélectionné",13,UDim2.fromOffset(18,332),UDim2.new(1,-36,0,24))
    local search=make("TextBox",panel,"PlayerSearch",{Text="",PlaceholderText="Nom ou @pseudo dans le serveur",ClearTextOnFocus=false,TextXAlignment=Enum.TextXAlignment.Left,Position=UDim2.fromOffset(18,362),Size=UDim2.new(1,-36,0,32),BackgroundColor3=color.surface,TextColor3=color.text,PlaceholderColor3=color.muted,Font=Enum.Font.GothamMedium,TextSize=12,BorderSizePixel=0});round(search,9)
    make("UIPadding",search,"Inset",{PaddingLeft=UDim.new(0,12),PaddingRight=UDim.new(0,12)})
    local list=make("ScrollingFrame",panel,"PlayerList",{Position=UDim2.fromOffset(18,402),Size=UDim2.new(1,-36,0,92),CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=3,ScrollBarImageColor3=color.accent})
    make("UIListLayout",list,"Flow",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
    local function clearPreview()
        if previewModel then previewModel:Destroy();previewModel=nil end
        if description then description:Destroy();description=nil end
        itemIds={}
    end
    local function loadAvatar(plr,applyCopy)
        revision=revision+1;local token=revision
        clearPreview();selected=plr;selectedLabel.Text=plr.DisplayName.."  @"..plr.Name;report("Chargement de l’avatar affiché…")
        task.spawn(function()
            local desc,model
            local ok,err=pcall(function()
                assert(plr.Parent==Players,"Le joueur a quitté la session.")
                local character=plr.Character
                assert(character and character:FindFirstChild("HumanoidRootPart"),"Le personnage est indisponible.")
                local previous=character.Archivable;character.Archivable=true
                local cloned,value=pcall(character.Clone,character)
                character.Archivable=previous
                assert(cloned and value,"La copie de l’avatar est indisponible.")
                model=value
                for _,object in ipairs(model:GetDescendants()) do
                    if object:IsA("LuaSourceContainer") or object:IsA("Tool") or object:IsA("BillboardGui") or object:IsA("SurfaceGui") then object:Destroy()
                    elseif object:IsA("BasePart") then
                        object.Anchored=true;object.CanCollide=false;object.CanTouch=false;object.CanQuery=false
                        if object:GetAttribute("TiagoCostumeHidden") then object.Transparency=1 end
                        object.LocalTransparencyModifier=0
                    end
                end
                local humanoid=character:FindFirstChildOfClass("Humanoid")
                if humanoid then local got,value=pcall(humanoid.GetAppliedDescription,humanoid);if got then desc=value end end
            end)
            if not alive or token~=revision then if desc then desc:Destroy() end;if model then model:Destroy() end;return end
            if not ok then if desc then desc:Destroy() end;if model then model:Destroy() end;report(tostring(err):sub(1,130));return end
            description=desc;previewModel=model
            model.Parent=world;model:PivotTo(CFrame.new())
            local center,extent=model:GetBoundingBox()
            orbit.focus=center.Position;orbit.distance=math.max(extent.Y,extent.X)*1.8;updateCamera()
            local seen={}
            local function add(id) id=tonumber(id);if id and id>0 and not seen[id] then seen[id]=true;itemIds[#itemIds+1]=tostring(id) end end
            if desc then
                -- Optional public appearance metadata must never block the visible copy.
                local got,accessories=pcall(desc.GetAccessories,desc,true)
                if got and type(accessories)=="table" then
                    for _,accessory in ipairs(accessories) do add(accessory.AssetId) end
                end
                for _,key in ipairs({"Shirt","Pants","GraphicTShirt","Face","Head","Torso","LeftArm","RightArm","LeftLeg","RightLeg"}) do
                    local readable,value=pcall(function() return desc[key] end)
                    if readable then add(value) end
                end
            end
            if applyCopy then
                local copied,message=pcall(host.applyPublicAvatarModel,model)
                report(copied and "Avatar visible copié localement : toi seul vois ce changement." or tostring(message):sub(1,130))
            else report("Aperçu de l’apparence actuellement affichée. Copier sur moi applique cette tenue localement.") end
        end)
    end
    local rows={}
    local empty=label(list,"NoPlayers","Aucun joueur trouvé",12,UDim2.new(),UDim2.new(1,-6,0,32));empty.LayoutOrder=10000;empty.Visible=false
    local function filterPlayers()
        local query=search.Text:lower():match("^%s*(.-)%s*$");local count=0
        for plr,row in pairs(rows) do
            row.Visible=(plr.DisplayName.." @"..plr.Name):lower():find(query,1,true)~=nil
            if row.Visible then count=count+1 end
        end
        empty.Visible=count==0
    end
    local function renderPlayers()
        if not alive then return end
        for _,row in pairs(rows) do row:Destroy() end;rows={}
        local players=Players:GetPlayers();table.sort(players,function(a,b) return a.Name:lower()<b.Name:lower() end)
        for i,plr in ipairs(players) do
            local b=button(list,"Player_"..plr.UserId,plr.DisplayName.."  @"..plr.Name,UDim2.new(),UDim2.new(1,-6,0,32),function() loadAvatar(plr) end)
            b.LayoutOrder=i;b.TextXAlignment=Enum.TextXAlignment.Left
            make("UIPadding",b,"Inset",{PaddingLeft=UDim.new(0,10)});rows[plr]=b
        end
        filterPlayers()
    end
    connect(search:GetPropertyChangedSignal("Text"),function() list.CanvasPosition=Vector2.zero;filterPlayers() end)
    local function localWear(plr)
        if not alive then return end
        if type(host.applyPublicAvatarModel)~="function" then
            report("Copie locale indisponible : relance la dernière version du menu.")
            return
        end
        loadAvatar(plr,true)
    end
    local nativeBusy=false
    local function nativeWear(plr)
        if nativeBusy then report("Une demande est déjà en cours.");return end
        local function findButton()
            local screen=player.PlayerGui:FindFirstChild("ViewPlayer")
            local main=screen and screen:FindFirstChild("Main")
            local menu=main and main:FindFirstChild("Menu")
            local top=menu and menu:FindFirstChild("TopBar")
            local name=top and top:FindFirstChild("PlayerName")
            local list=menu and menu:FindFirstChild("ScrollingFrame")
            local button=list and list:FindFirstChild("WearOutfit")
            if not name or not button or not button:IsA("GuiButton") or not button.Active then return nil end
            local username=name.Text:gsub("<.->",""):gsub("^%s*@?",""):gsub("%s*$",""):lower()
            if username~=plr.Name:lower() then return nil end
            local object=button
            while object and object~=player.PlayerGui do
                if object:IsA("GuiObject") and not object.Visible then return nil end
                if object:IsA("ScreenGui") and not object.Enabled then return nil end
                object=object.Parent
            end
            if button.AbsoluteSize.X<1 or button.AbsoluteSize.Y<1 then return nil end
            return button
        end
        if not findButton() then localWear(plr);return end
        nativeBusy=true
        task.spawn(function()
            local enabled=gui.Enabled
            local menuGui=host.gui
            local menuEnabled=menuGui and menuGui.Parent and menuGui.Enabled
            gui.Enabled=false
            if menuEnabled then menuGui.Enabled=false end
            local ok,err=pcall(function()
                game:GetService("RunService").RenderStepped:Wait()
                assert(alive and plr.Parent==Players,"Le joueur ou la fenêtre est indisponible.")
                local button=findButton();assert(button,"La fiche du joueur a changé.")
                local center=button.AbsolutePosition+button.AbsoluteSize/2
                local objects=player.PlayerGui:GetGuiObjectsAtPosition(center.X,center.Y)
                assert(objects[1] and (objects[1]==button or objects[1]:IsDescendantOf(button)),"La fiche est recouverte par une autre fenêtre.")
                local input=game:GetService("VirtualInputManager")
                local screen=button:FindFirstAncestorWhichIsA("ScreenGui")
                local inset=screen and not screen.IgnoreGuiInset and game:GetService("GuiService"):GetGuiInset() or Vector2.zero
                input:SendMouseButtonEvent(center.X+inset.X,center.Y+inset.Y,0,true,game,0)
                game:GetService("RunService").RenderStepped:Wait()
                input:SendMouseButtonEvent(center.X+inset.X,center.Y+inset.Y,0,false,game,0)
            end)
            if gui.Parent then gui.Enabled=enabled end
            if menuEnabled and menuGui.Parent then menuGui.Enabled=menuEnabled end
            nativeBusy=false
            if ok then
                if type(host.restoreAvatar)=="function" then pcall(host.restoreAvatar) end
                report("Action Wear Outfit demandée au jeu. Si elle est refusée, utilise Copie locale.")
            else
                localWear(plr)
            end
        end)
    end

    local copy=button(panel,"CopyVisibleAvatar","Copie locale",UDim2.fromOffset(18,546),UDim2.new(.5,-23,0,32),function()
        if not selected then report("Choisis un joueur.");return end
        localWear(selected)
    end)
    button(panel,"RestoreAvatar","Restaurer",UDim2.new(.5,5,0,546),UDim2.new(.5,-23,0,32),function()
        if type(host.restoreAvatar)=="function" then local ok=pcall(host.restoreAvatar);report(ok and "Avatar Roblox restauré." or "Restauration indisponible.") end
    end)
    button(panel,"InspectAvatar","Inspecter",UDim2.fromOffset(18,586),UDim2.new(.5,-23,0,28),function()
        if not selected then report("Choisis un joueur.");return end
        local ok=pcall(function() game:GetService("GuiService"):InspectPlayerFromUserId(selected.UserId) end)
        if not ok then report("Inspection indisponible.") end
    end)
    button(panel,"CopyItemIds","Copier les IDs",UDim2.new(.5,5,0,586),UDim2.new(.5,-23,0,28),function()
        if #itemIds==0 then report("Les IDs sont indisponibles ; la copie visible reste utilisable.");return end
        if type(setclipboard)~="function" then report("Presse-papiers indisponible.");return end
        local ok=pcall(setclipboard,table.concat(itemIds,", "));report(ok and "IDs copiés." or "Copie impossible.")
    end)
    local wear=button(panel,"WearInGame","Porter / copie locale",UDim2.fromOffset(18,506),UDim2.new(1,-36,0,32),function()
        if not selected then report("Choisis un joueur.");return end
        nativeWear(selected)
    end)
    wear.BackgroundColor3=color.accent;wear.TextColor3=Color3.fromRGB(20,15,30)
    local drag=nil
    local function clampCenter(center)
        local size=gui.AbsoluteSize;local half=panel.AbsoluteSize/2
        return Vector2.new(math.clamp(center.X,half.X+8,math.max(half.X+8,size.X-half.X-8)),math.clamp(center.Y,half.Y+8,math.max(half.Y+8,size.Y-half.Y-8)))
    end
    local function moveDrag()
        if not drag then return end
        local center=clampCenter(drag.origin+Vector2.new(drag.latest.X-drag.start.X,drag.latest.Y-drag.start.Y))
        panel.Position=UDim2.fromOffset(center.X,center.Y)
    end
    local grip=make("TextButton",panel,"DragHeader",{Text="",BackgroundTransparency=1,AutoButtonColor=false,Size=UDim2.new(1,-58,0,70),ZIndex=2})
    connect(grip.InputBegan,function(input)
        if input.UserInputType~=Enum.UserInputType.MouseButton1 and input.UserInputType~=Enum.UserInputType.Touch then return end
        local center=panel.AbsolutePosition+panel.AbsoluteSize/2-gui.AbsolutePosition
        drag={input=input,start=input.Position,latest=input.Position,origin=center}
    end)
    connect(Input.InputChanged,function(input)
        if drag and (input==drag.input or (drag.input.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement)) then drag.latest=input.Position end
    end)
    connect(Run.RenderStepped,moveDrag)
    connect(Input.InputEnded,function(input)
        if drag and (input==drag.input or (drag.input.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseButton1)) then moveDrag();drag=nil end
    end)
    connect(Input.WindowFocusReleased,function() drag=nil end)
    local function fit()
        local size=gui.AbsoluteSize;scale.Scale=math.max(.25,math.min(1,(size.X-28)/430,(size.Y-28)/668))
        local pos=panel.Position
        local center=clampCenter(Vector2.new(pos.X.Scale*size.X+pos.X.Offset,pos.Y.Scale*size.Y+pos.Y.Offset))
        panel.Position=UDim2.fromOffset(center.X,center.Y)
    end
    connect(gui:GetPropertyChangedSignal("AbsoluteSize"),fit)
    connect(Players.PlayerAdded,renderPlayers)
    connect(Players.PlayerRemoving,function(plr) if selected==plr then revision=revision+1;selected=nil;clearPreview();selectedLabel.Text="Joueur parti" end;task.defer(renderPlayers) end)
    connect(gui.Destroying,function()
        alive=false;revision=revision+1;drag=nil;orbitPointer=nil;clearPreview()
        for _,connection in ipairs(connections) do connection:Disconnect() end
    end)
    renderPlayers();fit();loadAvatar(player)
    return function() if alive then gui:Destroy() end end
end

]=====],"@TiagoCatalogAvatar.lua"))()}}
	local function loadRegistry()
		libraryRevision+=1;local revision=libraryRevision
		for _,r in ipairs(registryRows) do r:Destroy() end;registryRows={}
		local registry={version=1,games={}}
        local registryError=false
		if type(readfile)=="function" and type(isfile)=="function" and isfile("TiagoGameScripts.lua") then
			local ok,data=pcall(function() local source=readfile("TiagoGameScripts.lua");assert(#source<1048576,"Registre trop volumineux");return assert(loadstring(source,"@TiagoGameScripts.lua"))() end)
            if ok and type(data)=="table" and data.version==1 and type(data.games)=="table" then registry=data else registryError=true end
		end
		local entries,seen={},{}
		local function includes(ids,id)
			if type(ids)~="table" then return false end
			for k,v in pairs(ids) do if tostring(v)==tostring(id) or v==true and tostring(k)==tostring(id) then return true end end
			return false
		end
		local function add(items,matched)
			if type(items)~="table" then return end
			for _,item in ipairs(items) do if type(item)=="table" and type(item.name)=="string" and type(item.run)=="function" then
				local key=item.id or item
				local compatible=matched or includes(item.universeIds,game.GameId) or includes(item.placeIds,game.PlaceId) or item.universal==true
				if not seen[key] then
					local row={entry=item,matched=compatible,universal=item.universal==true};seen[key]=row;entries[#entries+1]=row
				elseif compatible then seen[key].matched=true end
			end end
		end
		add(Config.builtinGameScripts,false)
        add(Config.bundledGameScripts.scripts,false)
		add(registry.games[tostring(game.PlaceId)] or registry.games[game.PlaceId],true)
		if type(registry.universes)=="table" then add(registry.universes[tostring(game.GameId)] or registry.universes[game.GameId],true) end
		add(registry.scripts,false)
		table.sort(entries,function(a,b)
			if a.matched~=b.matched then return a.matched end
			if a.universal~=b.universal then return not a.universal end
			return a.entry.name:lower()<b.entry.name:lower()
		end)
		local compatibleCount=0
		for n,item in ipairs(entries) do
			local entry=item.entry;local featured=item.matched
			if item.matched then compatibleCount+=1 end
			local row=tile(scriptsList,"GameScript_"..n,featured and 172 or 158,n)
			row:SetAttribute("PersonalScript",true)
			row:SetAttribute("SearchTitle",entry.name)
			local searchText=table.concat({entry.name,tostring(entry.id or ""),tostring(entry.gameName or ""),tostring(entry.description or ""),type(entry.searchTerms)=="string" and entry.searchTerms or ""}," "):lower()
			for a,b in pairs({["é"]="e",["è"]="e",["ê"]="e",["à"]="a",["î"]="i",["ô"]="o",["ù"]="u",["ç"]="c"}) do searchText=searchText:gsub(a,b) end
			row:SetAttribute("SearchText",searchText)
			registryRows[#registryRows+1]=row;row:SetAttribute("ScriptId",tostring(entry.id or entry.name));row:SetAttribute("ForCurrentGame",featured);row:SetAttribute("Compatible",item.matched)
			glass(row,.22)
			if featured then
				row.BackgroundColor3=C.tint
				make("UIGradient",row,"FeaturedGradient",{Color=ColorSequence.new(C.tint,C.surface),Rotation=18})
				local border=row:FindFirstChildOfClass("UIStroke");if border then border.Color=C.accent;border.Transparency=.38 end
			end
			local tag=frame(row,"CompatibilityBadge",UDim2.fromOffset(featured and 122 or 110,23),UDim2.fromOffset(16,14),featured and C.accent or C.bg,7)
			text(tag,"Label",featured and "POUR CE JEU" or item.universal and "TOUS LES JEUX" or "AUTRE JEU",9,UDim2.fromOffset(9,0),UDim2.new(1,-18,1,0),featured and C.text or C.muted)
			if featured then text(row,"Recommendation","Recommande pour ta session",9,UDim2.fromOffset(150,16),UDim2.new(1,-168,0,18),C.muted) end
			local title=text(row,"Title",entry.name,featured and 19 or 15,UDim2.fromOffset(18,48),UDim2.new(1,-100,0,27));title.Font=Enum.Font.GothamBold
			local description=text(row,"Description",tostring(entry.description or "Script ajoute a ta bibliotheque."),10,UDim2.fromOffset(18,80),UDim2.new(1,-36,0,22),C.muted)
			description.TextWrapped=true;description.TextTruncate=Enum.TextTruncate.AtEnd
			local iconId=tonumber(entry.iconUniverseId) or (type(entry.universeIds)=="table" and tonumber(entry.universeIds[1])) or (featured and game.GameId)
			if iconId then make("ImageLabel",row,"GameIcon",{Image="rbxthumb://type=GameIcon&id="..iconId.."&w=150&h=150",Size=UDim2.fromOffset(42,42),Position=UDim2.new(1,-60,0,47),BackgroundColor3=C.bg,BorderSizePixel=0});corner(row.GameIcon,10) end
			local busy=false
			local launch
			launch=press(row,"RunScript",item.matched and "Lancer le script  >" or "Disponible sur "..tostring(entry.gameName or "son jeu"),UDim2.new(1,-36,0,34),UDim2.new(0,18,1,-48),function()
				if busy or not item.matched then return end;busy=true;launch.Text="Ouverture..."
				task.spawn(function()
					local ok,result=pcall(entry.run,{player=player,notify=Config.notify,theme=C,host=Config.view})
					busy=false
					if launch.Parent and revision==libraryRevision then launch.Text="Lancer le script  >" end
					if ok and type(result)=="function" then scriptCleanups[#scriptCleanups+1]=result end
					if not unloaded then Config.notify(ok and (entry.name.." ouvert.") or ("Erreur : "..tostring(result):sub(1,100)),ok and "info" or "warning") end
				end)
			end)
			launch.BackgroundColor3=featured and C.accent or C.bg;launch.Active=item.matched;launch.AutoButtonColor=false
			if not item.matched then launch.TextColor3=C.muted end
			if featured then
				text(row,"Footer",tostring(entry.gameName or "Jeu actuel").."  /  Detecte automatiquement",9,UDim2.fromOffset(18,104),UDim2.new(1,-36,0,18),C.muted)
			end
		end
		scriptsStatus.Text=#entries==0 and "Aucun script ajoute. Actualise apres avoir ajoute un registre." or (compatibleCount.." script(s) compatibles avec ton jeu  /  "..#entries.." dans ta bibliotheque")
        if registryError then scriptsStatus.Text=scriptsStatus.Text.." · Registre externe invalide" end
		if #entries==0 then
			local empty=tile(scriptsList,"EmptyLibrary",74,1);registryRows[#registryRows+1]=empty
			text(empty,"Message","Tes scripts apparaitront ici une fois ajoutes.",11,UDim2.fromOffset(18,15),UDim2.new(1,-36,0,44),C.muted)
		end
	end
	press(scriptsInfo,"ReloadGameScripts","Actualiser",UDim2.fromOffset(84,28),UDim2.new(1,-86,0,8),loadRegistry).TextSize=11
	press(scriptsList,"StopGameScripts","Arreter les scripts lances",UDim2.new(1,-4,0,36),UDim2.new(),function() for _,cleanup in ipairs(scriptCleanups) do pcall(cleanup) end;table.clear(scriptCleanups) end).LayoutOrder=10001
	loadRegistry()
	local oldCleanup=personalControls.cleanupTools
	personalControls.cleanupTools=function() for _,cleanup in ipairs(scriptCleanups) do pcall(cleanup) end;table.clear(scriptCleanups);oldCleanup() end
	local existingSelect=selectTab
	selectTab=function(name,index)
		if name=="Tools" then name="Utility" elseif name=="Jeux" then name="World" elseif name=="Combat" then name="Aim" end
		local actual=(name=="Scripts" or name=="Music") and "Utility" or name
		existingSelect(actual,index)
		View.page=name or View.page
		if name=="Scripts" or name=="Music" then View.last.Library=name end
		playersView.Visible=name=="Player";scriptsView.Visible=name=="Scripts"
		if name=="Player" then pages.Player.Visible=false end
		if name=="Scripts" then pages.Utility.Visible=false end
		for key,root in pairs(Config.extensionViews or {}) do root.Visible=name==key end
		if Config.extensionViews and Config.extensionViews[name] then pages.Utility.Visible=false end
		if Config.hubModules then Config.hubModules.OnPage(name) end
		refreshInterfaceLayout()
	end
	end
	do
	-- Drag positions follow the last pointer sample, once per rendered frame.
	local activeDrag=nil
	local function clampPosition(root,x,y)
		local size=gui.AbsoluteSize;local extent=root.AbsoluteSize;local anchor=root.AnchorPoint
		x=math.clamp(x,8+extent.X*anchor.X,math.max(8+extent.X*anchor.X,size.X-8-extent.X*(1-anchor.X)))
		y=math.clamp(y,8+extent.Y*anchor.Y,math.max(8+extent.Y*anchor.Y,size.Y-8-extent.Y*(1-anchor.Y)))
		return Vector2.new(x/size.X,y/size.Y)
	end
    local function renderDrag()
        local drag=activeDrag
        if not drag or not drag.root.Parent then return end
        local delta=drag.latest-drag.start
        if delta.Magnitude>4 then View.suppressClick=os.clock()+.3 end
        local point=drag.origin+Vector2.new(delta.X,delta.Y)
        if drag.root==dock then
            Config.cancelPositionTween(dock)
            dock.Position=UDim2.fromOffset(point.X,point.Y)
        else
            local ratio=clampPosition(drag.root,point.X,point.Y)
            View[drag.key]=ratio;drag.root.Position=UDim2.fromScale(ratio.X,ratio.Y)
        end
        if Config.paintShadow then Config.paintShadow() end
    end
    local function snapDock()
        local viewport=gui.AbsoluteSize
        if viewport.X<1 or viewport.Y<1 then return end
        local topLeft=dock.AbsolutePosition-gui.AbsolutePosition
        local extent=dock.AbsoluteSize
        local center=topLeft+extent/2
        local horizontal=gui:GetAttribute("DockOrientation")=="Horizontal"
        dock.AnchorPoint=horizontal and Vector2.new(.5,1) or Vector2.new(0,.5)
        local point=horizontal and Vector2.new(math.clamp(center.X,8+extent.X/2,math.max(8+extent.X/2,viewport.X-8-extent.X/2)),viewport.Y-16)
            or Vector2.new(16,math.clamp(center.Y,8+extent.Y/2,math.max(8+extent.Y/2,viewport.Y-8-extent.Y/2)))
        View.dockRight=false;View.dockEdge=horizontal and "Bottom" or "Left";View.panelPosition=nil
        dock:SetAttribute("SnappedEdge",View.dockEdge)
        Config.cancelPositionTween(dock)
        dock.Position=UDim2.fromOffset(point.X,point.Y)
        View.dockPosition=Vector2.new(point.X/viewport.X,point.Y/viewport.Y)
        View.dockSnapping=false
        refreshInterfaceLayout()
    end
    local function finishDrag(commit)
        local drag=activeDrag
        if not drag then return end
        renderDrag()
        activeDrag=nil;View.dragging=false;Config.draggingRoot=nil
        gui:SetAttribute("InterfaceDragging",false)
        if commit and drag.root==dock then snapDock();return end
        if drag.root==dock then
            local point=dock.AbsolutePosition-gui.AbsolutePosition+dock.AbsoluteSize* dock.AnchorPoint
            local ratio=clampPosition(dock,point.X,point.Y)
            dock.Position=UDim2.fromScale(ratio.X,ratio.Y)
            View.dockRight=false;View.dockPosition=ratio
        end
        if commit then refreshInterfaceLayout() end
    end
    local function beginDrag(root,key,input)
        if input.UserInputType~=Enum.UserInputType.MouseButton1 and input.UserInputType~=Enum.UserInputType.Touch then return end
        finishDrag(false)
        View.dockSnapRevision=(View.dockSnapRevision or 0)+1;View.dockSnapping=false
        Config.cancelPositionTween(main);Config.cancelPositionTween(dock)
        local size=gui.AbsoluteSize
        local origin
        View.dragging=true;Config.draggingRoot=root;gui:SetAttribute("InterfaceDragging",true)
        origin=root.AbsolutePosition-gui.AbsolutePosition+root.AbsoluteSize*root.AnchorPoint
        root.Position=UDim2.fromOffset(origin.X,origin.Y)
        if key=="dockPosition" then View.dockEdge="";dock:SetAttribute("SnappedEdge","") end
        activeDrag={root=root,key=key,input=input,start=input.Position,latest=input.Position,origin=origin}
    end
	local function updateDrag(input)
		local drag=activeDrag
		if not drag then return end
		if input==drag.input or (drag.input.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement) then drag.latest=input.Position end
	end
	local function dragHandle(root,handle,key)
		handle.Active=true
		connect(handle.InputBegan,function(input) beginDrag(root,key,input) end)
	end
	local grip=frame(dock,"DragGrip",UDim2.new(1,-12,0,14),UDim2.fromOffset(6,0),C.bg);grip.BackgroundTransparency=1
	local line=frame(grip,"GripLine",UDim2.fromOffset(16,3),UDim2.new(.5,-8,0,6),C.muted,2);line.BackgroundTransparency=.45
	local headerDrag=frame(panelHeader,"DragHeader",UDim2.new(1,-72,0,38),UDim2.new(),C.bg);headerDrag.BackgroundTransparency=1;headerDrag.ZIndex=10
	dragHandle(dock,grip,"dockPosition");dragHandle(dock,logoButton,"dockPosition");dragHandle(dock,dockTitle,"dockPosition");dragHandle(main,headerDrag,"panelPosition")
	connect(UserInputService.InputChanged,updateDrag)
	connect(RunService.RenderStepped,renderDrag)
	connect(UserInputService.InputEnded,function(input)
		if activeDrag and input==activeDrag.input then finishDrag(true) end
	end)
	connect(UserInputService.WindowFocusReleased,function() finishDrag(false) end)
	connect(gui.Destroying,function() finishDrag(false) end)
    local function alignedDockPosition(position)
        local viewport=gui.AbsoluteSize;local x,y=position.X*viewport.X,position.Y*viewport.Y
        local edge=View.dockEdge or ""
        if edge=="" then return clampPosition(dock,x,y) end
        local horizontal=gui:GetAttribute("DockOrientation")=="Horizontal"
        local width=(horizontal and (100+#dockButtons*36) or (View.expanded and 195 or 44))*dockScale.Scale
        local height=dock.AbsoluteSize.Y
        local anchor=dock.AnchorPoint
        if edge:find("Left",1,true) then x=16+width*anchor.X elseif edge:find("Right",1,true) then x=viewport.X-12-width*(1-anchor.X) end
        if edge=="Left" or edge=="Right" then return Vector2.new(x/viewport.X,y/viewport.Y) end
        if edge:find("Top",1,true) then y=8+height*anchor.Y elseif edge:find("Bottom",1,true) then y=viewport.Y-8-height*(1-anchor.Y) end
        x=math.clamp(x,8+width*anchor.X,math.max(8+width*anchor.X,viewport.X-8-width*(1-anchor.X)))
        y=math.clamp(y,8+height*anchor.Y,math.max(8+height*anchor.Y,viewport.Y-8-height*(1-anchor.Y)))
        return Vector2.new(x/viewport.X,y/viewport.Y)
    end
	local baseLayout=refreshInterfaceLayout
	refreshInterfaceLayout=function()
		if View.dragging or View.dockSnapping then return end
		baseLayout()
		local size=gui.AbsoluteSize
		if View.dockPosition then
			local p=alignedDockPosition(View.dockPosition);View.dockPosition=p;dock.Position=UDim2.fromScale(p.X,p.Y)
		end
		-- The final shell layout resolves relative and user-dragged positions.
		main.BackgroundTransparency=.16;dock.BackgroundTransparency=.14
	end
	for _,key in ipairs({"dockPosition","panelPosition"}) do
		Config.bind("interface."..key,function() local p=View[key];return p and {x=p.X,y=p.Y,edge=key=="dockPosition" and View.dockEdge or nil,layout=2} or {} end,function(value)
			assert(type(value)=="table","Position attendue")
            if key=="dockPosition" then View.dockEdge=Config.choice(value.edge or "",{"","Left","Right","Top","Bottom","LeftTop","LeftBottom","RightTop","RightBottom"}) end
			View[key]=value.layout==2 and value.x and Vector2.new(Config.number(value.x,0,1),Config.number(value.y,0,1)) or nil
            if key=="dockPosition" and value.layout~=2 then View.dockEdge="Left" end
            refreshInterfaceLayout()
		end,95)
	end
	press(settings,"ResetPanelPositions","Recentrer la barre et le panneau",UDim2.new(1,-8,0,36),UDim2.new(),function() View.dockPosition=nil;View.dockEdge="Left";View.panelPosition=nil;Config.cancelPositionTween(dock);dock.Position=UDim2.new(0,16,.5,0);refreshInterfaceLayout() end).LayoutOrder=19
	end

	end
	do
	local opacity,shadowEnabled=90,false
	local function paintOpacity()
		local alpha=1-opacity/100
		for _,o in ipairs(gui:GetDescendants()) do
			if o:IsA("GuiObject") then
				local surface=o==main or o==dock or o==island or o==paletteWindow or o:GetAttribute("GlassSurface")
				if not surface and o:IsA("Frame") and o.Parent and o.Parent:IsA("ScrollingFrame") and o.BackgroundTransparency<.95 then surface=true end
				if surface then o.BackgroundTransparency=alpha end
			end
		end
	end
	Config.paintShadow=function()
		local show=shadowEnabled and main.Visible and main.GroupTransparency<.99 and gui.Enabled
		local size=main.AbsoluteSize
		local center=main.AbsolutePosition-gui.AbsolutePosition+size/2
		for _,layer in ipairs(glowLayers) do
			layer.frame.Visible=show
			if show then
				layer.frame.AnchorPoint=Vector2.new(.5,.5)
				layer.frame.Position=UDim2.fromOffset(center.X,center.Y)
				layer.frame.Size=UDim2.fromOffset(size.X+layer.pad*2,size.Y+layer.pad*2)
				layer.frame.BackgroundTransparency=1-(1-layer.base)*(1-main.GroupTransparency)*.6
			end
		end
	end
	Config.paintShadow()
	local opacitySlider=slider(settings,"InterfaceOpacity","Opacite de l'interface",35,100,opacity,18,function(v) opacity=v;paintOpacity() end)
	Config.bind("interface.opacity",function() return opacity end,function(v) opacity=Config.number(v,35,100);opacitySlider.set(opacity,false);paintOpacity() end,110)
	local shadowButton=press(settings,"InterfaceShadow","Ombre du panneau : OFF",UDim2.new(1,-8,0,36),UDim2.new(),function()
		Config.bindings["interface.shadow"].set(not shadowEnabled)
	end);shadowButton.LayoutOrder=19
	Config.bind("interface.shadow",function() return shadowEnabled end,function(v)
		shadowEnabled=Config.boolean(v);gui:SetAttribute("ShadowEnabled",shadowEnabled);shadowButton.Text=shadowEnabled and "Ombre du panneau : ON" or "Ombre du panneau : OFF";Config.paintShadow()
	end,110)
	for _,key in ipairs({"GlassAmount","GlassEnabled"}) do
		local old=settings:FindFirstChild(key)
		if old then old.Visible=false;for _,s in ipairs(folded) do s.rows[old]=false end end
	end
	local layout=refreshInterfaceLayout
	refreshInterfaceLayout=function() layout();paintOpacity();Config.paintShadow() end
	paintOpacity()
	-- The primary brand is an original T monogram; image asset upgrades it when available.
	for _,o in ipairs(logoButton:GetChildren()) do if o.Name=="BrandMark" or o.Name=="Signature" then o:Destroy() end end
	local mark=frame(logoButton,"TiagoMonogram",UDim2.fromOffset(23,23),UDim2.fromOffset(5,5),C.bg);mark.BackgroundTransparency=1
	frame(mark,"Crown",UDim2.fromOffset(23,6),UDim2.fromOffset(0,0),C.accent,2)
	frame(mark,"Stem",UDim2.fromOffset(7,17),UDim2.fromOffset(8,5),C.accent,2)
	frame(mark,"Highlight",UDim2.fromOffset(7,2),UDim2.fromOffset(8,6),Color3.fromRGB(205,187,255),1)

	end

	-- A small public view API supports inspection and clean lifecycle verification.
	Config.view={version=22,gui=gui,registerSearch=Config.registerScriptSearch,applyPublicAvatarModel=Config.applyPublicAvatarModel,restoreAvatar=function() personalControls.resetAvatar() end,open=function(name) selectTab(name or "Home",table.find(tabNames,name or "Main")) end,close=function() Config.shellToggle(false) end,state=function() return {page=View.page,open=View.open,expanded=View.expanded,dockRight=View.dockRight} end}
	gui:SetAttribute("InterfaceVersion",22)
	local environment=type(getgenv)=="function" and getgenv() or _G
	environment.TiagoUI=Config.view
	-- HubExtensionsInstaller: embedded so autoload includes every module.
	local installHub=assert(loadstring([======[
-- Built by Olivia — https://discord.gg/ojailbreaks
-- & HUB: layout, public catalogues, local music player and microphone controls.
return function(ctx)
    local Config,C,View=ctx.Config,ctx.C,ctx.View
    local gui,main,dock=ctx.gui,ctx.main,ctx.dock
    local make,text,press,tile=ctx.make,ctx.text,ctx.press,ctx.tile
    local connect=ctx.connect
    local Http=game:GetService("HttpService")
    local Players=game:GetService("Players")
    local SoundService=game:GetService("SoundService")
    local Input=game:GetService("UserInputService")
    local player=Players.LocalPlayer
    local alive=true
    local M={version=9,orientation="Vertical"}
    local revision=0
    local apiKey="rsc_live_DfXUdHcxxbbNpFSnKlLaN1S0QageBYFP"
    local credentialFile="Hub-private.json"
    local function validKey(value)
        return type(value)=="string" and #value>=16 and #value<=256 and value:match("^rsc_live_[%w_%-]+$")~=nil
    end
    if type(readfile)=="function" then pcall(function()
        local raw=readfile(credentialFile);assert(#raw<4096)
        local data=Http:JSONDecode(raw)
        if type(data)=="table" and data.version==1 and validKey(data.rscriptsApiKey) then apiKey=data.rscriptsApiKey end
    end) end
    local catalog={provider="ScriptBlox",page=1,totalPages=1,query="",mode="Tous les jeux",keyless=false,expanded=true,rows={},items={},loaded=false,busy=false}
    local music={items={},index=0,provider="Roblox",shuffle=false,loop=false,volume=.35,status="Ajoute un audio Roblox ou un lien musical."}
    local playlistFile="Hub-playlist-v1.json"
    local sound=Instance.new("Sound");sound.Name="HubLocalMusic";sound.Volume=music.volume;sound.Parent=SoundService
    local function notify(s) if alive and Config.notify then Config.notify(tostring(s),"info") end end
    local function short(v,n) return tostring(v or ""):gsub("<[^>]*>",""):sub(1,n or 160) end
    local function errorText(v) return short(tostring(v):gsub("^.-:%d+:%s*",""),200) end
    local function host(url) return type(url)=="string" and url:match("^https://([^/%?#]+)") end
    local function allowedHost(url,domains)
        local h=host(url);if not h or h:find("@",1,true) or h:find(":",1,true) then return false end
        h=h:lower();for _,d in ipairs(domains) do if h==d or h:sub(-#d-1)=="."..d then return true end end;return false
    end
    local function external(url)
        assert(allowedHost(url,{"youtube.com","youtu.be","spotify.com","soundcloud.com","scriptblox.com","rscripts.net","roblox.com"}),"Lien non reconnu.")
        local ok=pcall(function() game:GetService("GuiService"):OpenBrowserWindow(url) end)
        if not ok then
            if type(setclipboard)=="function" then setclipboard(url);notify("Lien copie : ouvre-le dans ton navigateur.")
            else notify("Ouverture du navigateur indisponible : "..url) end
        end
        return ok
    end
    local function requestText(url,headers)
        assert(allowedHost(url,{"scriptblox.com","rscripts.net"}),"Source HTTP non reconnue.")
        local req=request or http_request or (syn and syn.request) or (http and http.request)
        local done,result=false,nil
        local thread=task.spawn(function()
            result=table.pack(pcall(function()
                if type(req)=="function" then
                    local response=req({Url=url,Method="GET",Headers=headers or {Accept="application/json"},Timeout=15})
                    assert(type(response)=="table","Reponse HTTP absente.")
                    local code=tonumber(response.StatusCode or response.Status) or 0
                    assert(code>=200 and code<300,"HTTP "..code..(code==401 and " : cle RScripts requise ou invalide." or code==429 and " : patiente avant de rechercher." or ""))
                    assert(type(response.Body)=="string" and #response.Body<=2097152,"Reponse trop volumineuse.")
                    return response.Body
                end
                assert(not headers or not headers.Authorization,"Requetes HTTP avec en-tetes indisponibles.")
                local body=game:HttpGet(url);assert(#body<=2097152,"Reponse trop volumineuse.");return body
            end));done=true
        end)
        local deadline=os.clock()+16
        while alive and not done and os.clock()<deadline do task.wait(.05) end
        if not done then pcall(task.cancel,thread);error("Le site ne repond pas (16 s).") end
        assert(result[1],tostring(result[2]));return result[2]
    end
    local function json(url,headers) local value=Http:JSONDecode(requestText(url,headers));assert(type(value)=="table","JSON invalide.");return value end
    local function field(parent,name,placeholder,pos,size)
        local box=make("TextBox",parent,name,{PlaceholderText=placeholder,Text="",Position=pos,Size=size,BackgroundColor3=C.bg,TextColor3=C.text,PlaceholderColor3=C.muted,Font=Enum.Font.GothamMedium,TextSize=11,ClearTextOnFocus=false,BorderSizePixel=0})
        ctx.corner(box,9);make("UIPadding",box,"Padding",{PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,10)})
        return box
    end
    local function orientationLayout()
        if not alive or View.dragging or View.dockSnapping then return end
        local horizontal=M.orientation=="Horizontal"
        local count=#ctx.dockButtons
        local profile=dock:FindFirstChild("DockProfile")
        local divider=dock:FindFirstChild("AccountDivider")
        local headerDivider=dock:FindFirstChild("HeaderDivider")
        local expand=dock:FindFirstChild("DockExpand")
        local logo=dock:FindFirstChild("DockLogo")
        local wordmark=dock:FindFirstChild("DockWordmark")
        local grip=dock:FindFirstChild("DragGrip")
        local nav=dock:FindFirstChild("Navigation")
        local flow=nav:FindFirstChildOfClass("UIListLayout")
        gui:SetAttribute("DockOrientation",M.orientation)
        flow.FillDirection=horizontal and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical
        nav.AutomaticSize=horizontal and Enum.AutomaticSize.X or Enum.AutomaticSize.Y
        dock.AutomaticSize=horizontal and Enum.AutomaticSize.None or Enum.AutomaticSize.Y
        if headerDivider then headerDivider.Visible=not horizontal end
        if logo then logo.Visible=horizontal end
        if grip then
            grip.Size=UDim2.new(1,-8,0,8);grip.Position=UDim2.fromOffset(4,0)
            local line=grip:FindFirstChild("GripLine");if line then line.Visible=false end
        end
        if horizontal then
            local width=100+count*36
            dock.AnchorPoint=Vector2.new(.5,1)
            if Config.cancelPositionTween then Config.cancelPositionTween(dock) end
            dock.Position=View.dockPosition and UDim2.fromScale(View.dockPosition.X,View.dockPosition.Y) or UDim2.new(.5,0,1,-16)
            ctx.tween(dock,.22,{Size=UDim2.fromOffset(width,44)})
            logo.Position=UDim2.fromOffset(8,8)
            nav.Position=UDim2.fromOffset(44,6);nav.Size=UDim2.fromOffset(count*36-4,32)
            for _,entry in ipairs(ctx.dockButtons) do
                entry.button.Size=UDim2.fromOffset(32,32)
                entry.caption.Visible=false;entry.glyph.Position=UDim2.fromOffset(8,8)
                entry.mark.Size=UDim2.fromOffset(16,3);entry.mark.Position=UDim2.fromOffset(8,29)
            end
            if wordmark then wordmark.Visible=false end
            if divider then divider.Position=UDim2.fromOffset(width-46,10);divider.Size=UDim2.fromOffset(1,24) end
            if profile then
                profile.Position=UDim2.fromOffset(width-38,3);profile.Size=UDim2.fromOffset(32,38)
                for _,v in ipairs(profile:GetChildren()) do if v:IsA("TextLabel") then v.Visible=false elseif v:IsA("ImageLabel") then v.Position=UDim2.fromOffset(3,6) end end
            end
            if expand then expand.Visible=false end
            local viewport=gui.AbsoluteSize
            ctx.scale.Scale=math.min(ctx.scale.Scale,math.max(.25,(viewport.Y-102)/math.max(1,main.Size.Y.Offset)))
            -- Horizontal docking is positioned by the final shell layout.
        else
            local width=View.expanded and 195 or 44
            dock.AnchorPoint=Vector2.new(0,.5);View.dockRight=false
            if Config.cancelPositionTween then Config.cancelPositionTween(dock) end
            dock.Position=View.dockPosition and UDim2.fromScale(View.dockPosition.X,View.dockPosition.Y) or UDim2.new(0,16,.5,0)
            ctx.tween(dock,.22,{Size=UDim2.fromOffset(width,0)})
            nav.Position=UDim2.fromOffset(6,48);nav.Size=UDim2.new(1,-12,0,0)
            for _,entry in ipairs(ctx.dockButtons) do
                entry.button.Size=UDim2.new(1,0,0,32)
                entry.caption.Visible=View.expanded;entry.glyph.Position=UDim2.fromOffset(8,8)
                entry.mark.Size=UDim2.fromOffset(3,16);entry.mark.Position=UDim2.fromOffset(0,8)
            end
            if wordmark then wordmark.Visible=View.expanded end
            if divider then divider.Size=UDim2.new(1,-16,0,1) end
            if profile then
                profile.Size=UDim2.new(1,-12,0,38)
                for _,v in ipairs(profile:GetChildren()) do if v:IsA("TextLabel") then v.Visible=View.expanded elseif v:IsA("ImageLabel") then v.Position=UDim2.fromOffset(3,6) end end
            end
            if expand then expand.Visible=true;expand.Size=UDim2.fromOffset(28,26);expand.Position=UDim2.fromOffset(View.expanded and 159 or 8,9) end
            if Config.fitDockContent then Config.fitDockContent() end
            -- Window placement follows the measured sidebar rectangle.
        end
    end
    ctx.layoutHook(orientationLayout)
    local orientationButton=press(ctx.settings,"HubOrientation","Dock : vertical",UDim2.new(1,-8,0,36),UDim2.new(),function()
        Config.bindings["interface.orientation"].set(M.orientation=="Vertical" and "Horizontal" or "Vertical")
    end);orientationButton.LayoutOrder=20
    Config.bind("interface.orientation",function() return M.orientation end,function(value)
        assert(value=="Vertical" or value=="Horizontal","Disposition inconnue.")
        if M.orientation~=value then View.dockPosition=nil;View.panelPosition=nil;View.dockEdge="" end
        M.orientation=value
        orientationButton.Text=value=="Horizontal" and "Dock : horizontal" or "Dock : vertical"
        ctx.refreshFit();orientationLayout()
    end,94)
    local styleRevision=0
    Config.bind("interface.hubStyleRevision",function() return styleRevision end,function(v) styleRevision=Config.number(v,0,3) end,115)
    Config.hubMigration=function()
        if styleRevision<3 then
            local opacity=Config.bindings["interface.opacity"];if opacity then opacity.set(90) end
            styleRevision=3
        end
    end
    local auto=press(ctx.settings,"HubAutoload","Chargement automatique",UDim2.new(1,-8,0,36),UDim2.new(),function()
        local b=Config.bindings["startup.autoload"];if b then b.set(not b.get());notify(b.get() and "Autoload active pour les prochaines sessions prises en charge." or "Autoload desactive.") end
    end);auto.LayoutOrder=21
    local function autoText() local b=Config.bindings["startup.autoload"];auto.Text="Autoload : "..(b and b.get() and "ON" or "OFF") end
    local autoBinding=Config.bindings["startup.autoload"]
    if autoBinding then local setter=autoBinding.set;autoBinding.set=function(v) setter(v);autoText() end end;autoText()
    do
        local logo=dock:FindFirstChild("DockLogo")
        if logo then
            for _,name in ipairs({"TiagoMonogram","TiagoLogo","BrandMark","Signature"}) do local v=logo:FindFirstChild(name);if v then v:Destroy() end end
            local a=text(logo,"HubAmpersand","&",24,UDim2.new(),UDim2.fromScale(1,1),C.accent);a.Font=Enum.Font.GothamBold;a.TextXAlignment=Enum.TextXAlignment.Center
        end
    end
    -- Public catalogues are read-only until the user previews and launches one result.
    local header=tile(ctx.scriptsList,"OnlineCatalogHeader",150,20000)
    local catalogAccent=C.tint
    local catalogHeading=text(header,"Eyebrow","SCRIPTS",11,UDim2.fromOffset(10,4),UDim2.new(1,-44,0,20),C.text)
    catalogHeading.TextXAlignment=Enum.TextXAlignment.Center;catalogHeading.Font=Enum.Font.GothamBold
    local collapse=make("TextButton",header,"CatalogCollapseToggle",{Text=">",Font=Enum.Font.GothamBold,TextSize=15,TextColor3=C.text,Size=UDim2.fromOffset(28,28),Position=UDim2.new(1,-40,0,6),BackgroundTransparency=1,BorderSizePixel=0,AutoButtonColor=false,Rotation=90})
    local tabBar=make("Frame",header,"ProviderTabs",{Position=UDim2.fromOffset(10,28),Size=UDim2.new(1,-20,0,26),BackgroundColor3=C.bg,BorderSizePixel=0});ctx.corner(tabBar,9)
    local provider=press(tabBar,"CatalogProvider","ScriptBlox",UDim2.new(.5,-3,1,-4),UDim2.fromOffset(2,2),nil);provider.TextSize=10
    local rsProvider=press(tabBar,"RscriptsTab","Rscripts",UDim2.new(.5,-3,1,-4),UDim2.new(.5,1,0,2),nil);rsProvider.TextSize=10
    local query=field(header,"CatalogQuery","Rechercher des scripts...",UDim2.fromOffset(10,60),UDim2.new(1,-20,0,28))
    query.Padding.PaddingRight=UDim.new(0,37)
    local search=press(header,"CatalogSearch",">",UDim2.fromOffset(28,26),UDim2.new(1,-40,0,61),nil);search.TextSize=16;search.BackgroundTransparency=1
    local function filterSwitch(name,caption,pos)
        local button=make("TextButton",header,name,{Text="",Position=pos,Size=UDim2.new(.5,-14,0,28),BackgroundColor3=C.bg,BorderSizePixel=0,AutoButtonColor=false})
        ctx.corner(button,10)
        local label=text(button,"Label",caption,11,UDim2.fromOffset(10,0),UDim2.new(1,-64,1,0),C.text)
        label.Font=Enum.Font.GothamMedium
        local track=make("Frame",button,"Track",{Position=UDim2.new(1,-48,.5,-11),Size=UDim2.fromOffset(38,22),BackgroundColor3=Color3.fromRGB(66,66,77),BorderSizePixel=0});ctx.corner(track,11)
        local knob=make("Frame",track,"Knob",{Position=UDim2.fromOffset(3,3),Size=UDim2.fromOffset(16,16),BackgroundColor3=Color3.fromRGB(255,255,255),BorderSizePixel=0});ctx.corner(knob,8)
        local function refresh(enabled)
            button:SetAttribute("Checked",enabled)
            ctx.tween(track,.16,{BackgroundColor3=enabled and Color3.fromRGB(228,228,231) or Color3.fromRGB(66,66,77)})
            ctx.tween(knob,.16,{Position=UDim2.fromOffset(enabled and 19 or 3,3)})
        end
        return button,refresh
    end
    local keylessButton,refreshKeyless=filterSwitch("CatalogKeyless","Keyless",UDim2.fromOffset(10,94))
    local filter,refreshGameFilter=filterSwitch("CatalogGameFilter","Jeu actuel",UDim2.new(.5,4,0,94))
    local keyBox=field(header,"RscriptsApiKey","Cle API RScripts",UDim2.fromOffset(10,128),UDim2.new(1,-144,0,28));keyBox.Visible=false
    local getKey=press(header,"GetRscriptsKey","Obtenir une cle",UDim2.fromOffset(118,28),UDim2.new(1,-128,0,128),function() external("https://rscripts.net/dashboard/api") end);getKey.TextSize=10;getKey.Visible=false
    local catalogStatus=text(header,"CatalogStatus","Choisis une source ou recherche un script.",10,UDim2.fromOffset(10,128),UDim2.new(1,-20,0,18),C.muted)
    local pagination
    local function refreshCatalogHeader()
        local missing=catalog.provider=="RScripts" and apiKey==""
        header.Size=UDim2.new(1,-4,0,catalog.expanded and (missing and 184 or 150) or 36)
        header:SetAttribute("Expanded",catalog.expanded)
        ctx.tween(collapse,.14,{Rotation=catalog.expanded and 90 or 0})
        for _,control in ipairs({tabBar,query,search,keylessButton,filter,catalogStatus}) do control.Visible=catalog.expanded end
        keyBox.Visible=catalog.expanded and missing;getKey.Visible=catalog.expanded and missing
        if pagination then pagination.Visible=catalog.expanded end
        for _,row in ipairs(catalog.rows) do row.Visible=catalog.expanded end
        catalogStatus.Position=UDim2.fromOffset(10,missing and 160 or 128)
        ctx.tween(provider,.12,{BackgroundColor3=catalog.provider=="ScriptBlox" and catalogAccent or C.bg})
        ctx.tween(rsProvider,.12,{BackgroundColor3=catalog.provider=="RScripts" and catalogAccent or C.bg})
        refreshKeyless(catalog.keyless)
        refreshGameFilter(catalog.mode=="Jeu actuel")
        header:SetAttribute("ApiKeyConfigured",apiKey~="")
    end
    refreshCatalogHeader()
    connect(provider.MouseLeave,refreshCatalogHeader)
    connect(rsProvider.MouseLeave,refreshCatalogHeader)
    pagination=tile(ctx.scriptsList,"CatalogPagination",45,21000)
    local prev=press(pagination,"PreviousPage","<",UDim2.fromOffset(44,29),UDim2.fromOffset(10,8),nil)
    local pageLabel=text(pagination,"Page","Page 1",11,UDim2.fromOffset(62,8),UDim2.new(1,-124,0,29),C.muted);pageLabel.TextXAlignment=Enum.TextXAlignment.Center
    local nextPage=press(pagination,"NextPage",">",UDim2.fromOffset(44,29),UDim2.new(1,-54,0,8),nil)

    local modal=make("Frame",gui,"HubScriptPreview",{Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(),BackgroundTransparency=.35,Visible=false,ZIndex=130,Active=true})
    local preview=make("Frame",modal,"PreviewPanel",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.new(.8,0,.8,0),BackgroundColor3=C.bg,BorderSizePixel=0,ZIndex=131});ctx.corner(preview,16)
    local previewTitle=text(preview,"Title","Apercu du script",16,UDim2.fromOffset(18,12),UDim2.new(1,-36,0,26));previewTitle.ZIndex=132
    local previewSource=make("ScrollingFrame",preview,"CodeScroll",{Position=UDim2.fromOffset(18,48),Size=UDim2.new(1,-36,1,-114),BackgroundColor3=C.surface,BorderSizePixel=0,ScrollBarThickness=4,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ZIndex=132});ctx.corner(previewSource,8)
    local codeBox=make("TextBox",previewSource,"Code",{Size=UDim2.new(1,-20,0,200),Position=UDim2.fromOffset(10,8),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,Text="",TextEditable=false,MultiLine=true,ClearTextOnFocus=false,Font=Enum.Font.Code,TextSize=11,TextColor3=C.text,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,TextWrapped=true,ZIndex=133})
    local previewCode,previewItem=nil,nil
    local function modalButton(name,caption,x,fn)
        local b=press(preview,name,caption,UDim2.new(.25,-12,0,34),UDim2.new(x,9,1,-49),fn);b.ZIndex=134;return b
    end
    local runButton=modalButton("LaunchExternalScript","Lancer",0,function()
        if type(previewCode)~="string" or #previewCode==0 then return end
        local fn,err=loadstring(previewCode,"@"..catalog.provider.."/"..short(previewItem and previewItem.title,60));if not fn then notify("Compilation impossible : "..tostring(err));return end
        modal.Visible=false
        task.spawn(function() local ok,result=pcall(fn);if not ok then notify("Erreur du script : "..short(result)) elseif type(result)=="function" then ctx.externalCleanups[#ctx.externalCleanups+1]=result end end)
    end);runButton.BackgroundColor3=C.accent
    modalButton("CopyExternalScript","Copier",.25,function() if previewCode and type(setclipboard)=="function" then setclipboard(previewCode);notify("Code copie.") end end)
    modalButton("OpenScriptPage","Page du script",.5,function() if previewItem then external(previewItem.url) end end)
    modalButton("ClosePreview","Fermer",.75,function() modal.Visible=false end)
    local function normalize(data,providerName)
        local rows,total
        if providerName=="ScriptBlox" then
            assert(type(data.result)=="table" and type(data.result.scripts)=="table",short(data.message or "Reponse ScriptBlox invalide."))
            rows=data.result.scripts;total=data.result.totalPages
        else
            assert(data.success~=false,type(data.error)=="table" and short(data.error.message) or "Reponse RScripts refusee.")
            rows=type(data.data)=="table" and (data.data.scripts or data.data) or {};total=data.meta and data.meta.totalPages
        end
        local result={}
        for _,v in ipairs(rows) do if type(v)=="table" and type(v.title)=="string" and #result<20 then
            local gameInfo=type(v.game)=="table" and v.game or {}
            local slug=tostring(v.slug or v._id or v.id or ""):sub(1,200)
            local image=v.imageUrl or v.image or gameInfo.imageUrl or gameInfo.thumbnailUrl
            if type(image)=="string" and image:sub(1,1)=="/" then image=(providerName=="ScriptBlox" and "https://scriptblox.com" or "https://rscripts.net")..image end
            if type(image)~="string" or not allowedHost(image,{"scriptblox.com","rscripts.net"}) then image=nil end
            result[#result+1]={provider=providerName,id=tostring(v._id or v.id or slug),image=image,views=tonumber(v.views) or 0,universal=v.isUniversal==true or gameInfo.gameId==-1,updated=v.updatedAt or v.lastUpdatedAt or v.lastUpdate or v.createdAt,isUpdate=v.updatedAt~=nil or v.lastUpdatedAt~=nil or v.lastUpdate~=nil,title=short(v.title,100),game=short(gameInfo.name or gameInfo.title or (v.isUniversal and "Tous les jeux" or "Jeu non precise"),70),key=v.key==true or v.isKeySystem==true,verified=v.verified==true or type(v.creator)=="table" and v.creator.isVerified==true,source=type(v.script)=="string" and v.script or nil,raw=type(v.rawScript)=="string" and v.rawScript or nil,slug=slug,url=providerName=="ScriptBlox" and "https://scriptblox.com/script/"..Http:UrlEncode(slug) or "https://rscripts.net/script/"..Http:UrlEncode(slug)}
        end end
        return result,math.clamp(tonumber(total) or 1,1,providerName=="RScripts" and 200 or 50000)
    end
    local function fetchSource(item)
        local source=item.source
        if not source or source=="" then
            if item.provider=="RScripts" then
                assert(apiKey~="","Cle API RScripts requise.")
                local d=json("https://api.rscripts.net/v1/scripts/"..Http:UrlEncode(item.slug),{Authorization="Bearer "..apiKey,Accept="application/json"})
                source=type(d.data)=="table" and d.data.script or nil
                if not source and item.raw and allowedHost(item.raw,{"rscripts.net"}) then source=requestText(item.raw) end
            else
                local d=json("https://scriptblox.com/api/script/"..Http:UrlEncode(item.slug));source=d.script and d.script.script or d.result and d.result.script
            end
        end
        assert(type(source)=="string" and #source>0 and #source<=1048576,"Code indisponible ou trop volumineux.")
        item.source=source;return source
    end
    local function previewEntry(item)
        catalogStatus.Text="Chargement de l'apercu..."
        task.spawn(function()
            local ok,result=pcall(fetchSource,item)
            if not alive then return end
            if not ok then catalogStatus.Text=errorText(result);return end
            previewCode=result;previewItem=item;previewTitle.Text=item.title;codeBox.Text=result:sub(1,80000);previewSource.CanvasPosition=Vector2.zero;modal.Visible=true
            catalogStatus.Text="Apercu ouvert. Aucun script lance automatiquement."
        end)
    end
    local thumbCache,thumbCount,thumbBusy={},0,0
    local function thumbnail(entry,image,token)
        if not entry.image then return end
        task.spawn(function()
            while alive and token==revision and thumbBusy>=4 do task.wait(.08) end
            if not alive or token~=revision or not image.Parent then return end
            local cached=thumbCache[entry.image]
            if cached then image.Image=cached;image.Visible=true;return end
            local asset=getcustomasset or getsynasset
            if type(asset)~="function" or type(writefile)~="function" or thumbCount>=80 then return end
            thumbBusy+=1
            local ok,result=pcall(function()
                assert(allowedHost(entry.image,{"scriptblox.com","rscripts.net"}),"Miniature non reconnue.")
                if type(makefolder)=="function" then pcall(makefolder,"Hub-thumbnails") end
                local name=(entry.provider.."-"..entry.id):gsub("[^%w_%-]",""):sub(1,80)
                local urlPath=entry.image:match("^https://[^/]+(/[^?#]*)") or ""
                local ext=urlPath:match("%.([%w]+)$") or "webp"
                if not table.find({"png","jpg","jpeg","webp"},ext:lower()) then ext="webp" end
                local path="Hub-thumbnails/"..name.."."..ext:lower()
                if type(isfile)~="function" or not isfile(path) then
                    local body=requestText(entry.image,{Accept="image/*"})
                    assert(#body>16,"Miniature vide.");writefile(path,body)
                end
                return asset(path)
            end)
            thumbBusy=math.max(0,thumbBusy-1)
            if ok and type(result)=="string" then
                thumbCache[entry.image]=result;thumbCount+=1
                if alive and token==revision and image.Parent then image.Image=result;image.Visible=true end
            end
        end)
    end
    local function compactViews(value)
        local n=math.max(0,tonumber(value) or 0)
        if n>=1000000 then return string.format("%.1fM",n/1000000) elseif n>=1000 then return string.format("%.1fK",n/1000) end
        return tostring(math.floor(n))
    end
    local function relativeDate(entry)
        if not entry.updated then return "Date non precisee" end
        local ok,date=pcall(DateTime.fromIsoDate,entry.updated)
        if not ok then return "Date non precisee" end
        local days=math.max(0,math.floor((os.time()-date.UnixTimestamp)/86400))
        return (entry.isUpdate and "Mis a jour " or "Ajoute ")..(days==0 and "aujourd'hui" or "il y a "..days.." j")
    end
    local function badge(parent,name,value,x,width,color)
        local b=make("Frame",parent,name,{Position=UDim2.fromOffset(x,10),Size=UDim2.fromOffset(width,20),BackgroundColor3=Color3.fromRGB(8,9,13),BackgroundTransparency=.12,BorderSizePixel=0,ZIndex=4});ctx.corner(b,8)
        make("UIStroke",b,"Border",{Color=color,Transparency=.55,Thickness=1})
        local t=text(b,"Text",value,8,UDim2.new(),UDim2.fromScale(1,1),color);t.TextXAlignment=Enum.TextXAlignment.Center;t.Font=Enum.Font.GothamBold;t.ZIndex=5
        return b
    end
    local function runExternal(entry)
        catalogStatus.Text="Preparation de "..entry.title.."..."
        task.spawn(function()
            local ok,source=pcall(fetchSource,entry)
            if not alive then return end
            if not ok then catalogStatus.Text=errorText(source);return end
            local fn,err=loadstring(source,"@"..entry.provider.."/"..short(entry.title,60))
            if not fn then catalogStatus.Text="Compilation impossible : "..errorText(err);return end
            catalogStatus.Text="Lancement demande : "..entry.title
            task.spawn(function()
                local success,result=pcall(fn)
                if not success then notify("Erreur du script : "..errorText(result)) elseif type(result)=="function" then ctx.externalCleanups[#ctx.externalCleanups+1]=result end
            end)
        end)
    end
    local function renderCatalogCard(entry,index,token)
        local row=tile(ctx.scriptsList,"OnlineScript_"..index,226,20010+index);catalog.rows[#catalog.rows+1]=row
        row.Visible=catalog.expanded
        row.BackgroundColor3=Color3.fromRGB(19,18,23);row.BackgroundTransparency=.05;row:SetAttribute("CatalogId",entry.id)
        local banner=make("TextButton",row,"Banner",{Position=UDim2.fromOffset(5,5),Size=UDim2.new(1,-10,0,151),BackgroundColor3=C.bg,Text="",BorderSizePixel=0,AutoButtonColor=false,ClipsDescendants=true});ctx.corner(banner,12)
        local fallback=text(banner,"Fallback","& HUB",38,UDim2.new(),UDim2.fromScale(1,1),C.accent);fallback.Font=Enum.Font.GothamBold;fallback.TextXAlignment=Enum.TextXAlignment.Center
        local image=make("ImageLabel",banner,"Thumbnail",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Image="",Visible=false,ScaleType=Enum.ScaleType.Crop,ZIndex=2})
        local shade=make("Frame",banner,"Shade",{Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(),BorderSizePixel=0,ZIndex=3})
        make("UIGradient",shade,"Fade",{Rotation=90,Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.82),NumberSequenceKeypoint.new(.45,.7),NumberSequenceKeypoint.new(1,.02)})})
        local x=9
        if entry.verified then badge(banner,"Verified","VERIFIED",x,66,Color3.fromRGB(97,210,231));x+=72 end
        badge(banner,"KeySystem",entry.key and "KEY" or "KEYLESS",x,entry.key and 42 or 62,entry.key and Color3.fromRGB(230,205,101) or Color3.fromRGB(107,222,174))
        local views=badge(banner,"Views",compactViews(entry.views),0,58,C.muted);views.Position=UDim2.new(1,-67,0,10)
        local title=text(banner,"Title",entry.title,13,UDim2.fromOffset(11,104),UDim2.new(1,-22,0,25),C.text);title.Font=Enum.Font.GothamBold;title.ZIndex=4
        local gameLabel=text(banner,"Game",entry.universal and "Universal" or entry.game,9,UDim2.fromOffset(11,129),UDim2.new(1,-22,0,16),C.muted);gameLabel.ZIndex=4
        text(row,"Source",entry.provider,11,UDim2.fromOffset(15,166),UDim2.new(1,-195,0,20),C.text).Font=Enum.Font.GothamBold
        text(row,"Updated",relativeDate(entry),9,UDim2.fromOffset(15,190),UDim2.new(1,-195,0,18),C.muted)
        local copy=press(row,"CopyScript","Copier",UDim2.fromOffset(72,32),UDim2.new(1,-172,0,176),function()
            task.spawn(function()
                local ok,source=pcall(fetchSource,entry);if not alive then return end
                if not ok then catalogStatus.Text=errorText(source);return end
                if type(setclipboard)=="function" then setclipboard(source);catalogStatus.Text="Code copie : "..entry.title else catalogStatus.Text="Presse-papiers indisponible." end
            end)
        end);copy.TextSize=10;copy.BackgroundColor3=C.bg;ctx.corner(copy,16)
        local execute=make("TextButton",row,"ExecuteScript",{Text="Executer",Size=UDim2.fromOffset(90,36),Position=UDim2.new(1,-100,0,174),Font=Enum.Font.GothamBold,TextSize=12,TextColor3=Color3.fromRGB(255,255,255),TextTransparency=0,BackgroundColor3=Color3.fromRGB(109,40,217),BackgroundTransparency=0,BorderSizePixel=0,AutoButtonColor=false,ZIndex=6});ctx.corner(execute,12)
        make("UIStroke",execute,"ContrastBorder",{Color=Color3.fromRGB(187,157,255),Transparency=.35,Thickness=1,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
        copy.Position=UDim2.new(1,-180,0,176)
        connect(execute.Activated,function() if os.clock()<(View.suppressClick or 0) then return end;runExternal(entry) end)
        connect(execute.MouseEnter,function() ctx.tween(execute,.12,{BackgroundColor3=Color3.fromRGB(228,228,231)}) end)
        connect(execute.MouseLeave,function() ctx.tween(execute,.12,{BackgroundColor3=Color3.fromRGB(109,40,217)}) end)
        connect(execute.MouseButton1Down,function() ctx.tween(execute,.08,{BackgroundColor3=Color3.fromRGB(91,33,182)}) end)
        connect(execute.MouseButton1Up,function() ctx.tween(execute,.12,{BackgroundColor3=Color3.fromRGB(228,228,231)}) end)
        connect(banner.Activated,function() previewEntry(entry) end)
        thumbnail(entry,image,token)
        return row
    end

    local function loadCatalog()
        revision+=1;local token=revision
        catalog.query=query.Text:sub(1,100);catalog.busy=true;catalog.loaded=true
        catalogStatus.Text="Chargement "..catalog.provider.."..."
        local providerName,page,mode,keyless=catalog.provider,catalog.page,catalog.mode,catalog.keyless
        task.spawn(function()
            local ok,items,total=pcall(function()
                local url,headers
                local place=game.GameId==994732206 and 2753915549 or game.PlaceId
                if providerName=="ScriptBlox" then
                    url="https://scriptblox.com/api/script/"..(catalog.query~="" and "search?q="..Http:UrlEncode(catalog.query).."&" or "fetch?").."page="..page.."&max=20&mode=free&patched=0&sortBy=views&order=desc"
                else
                    assert(apiKey~="","RScripts demande ta cle API. Colle-la dans le champ ou ouvre rscripts.net/dashboard/api.")
                    url="https://api.rscripts.net/v1/scripts?page="..page.."&limit=20&sort=most-views&freeOnly=true"
                    if catalog.query~="" then url=url.."&q="..Http:UrlEncode(catalog.query) end
                    headers={Authorization="Bearer "..apiKey,Accept="application/json"}
                end
                if mode=="Jeu actuel" then url=url.."&placeId="..place end
                if mode=="Universel" and providerName=="ScriptBlox" then url=url.."&universal=1" end
                if keyless then url=url..(providerName=="ScriptBlox" and "&key=0" or "&noKeySystem=true") end
                return normalize(json(url,headers),providerName)
            end)
            if not alive or token~=revision then return end
            catalog.busy=false
            for _,r in ipairs(catalog.rows) do r:Destroy() end;catalog.rows={};catalog.items={}
            if not ok then catalogStatus.Text=errorText(items);pageLabel.Text="Page "..page;return end
            catalog.items=items;catalog.totalPages=total
            for i,item in ipairs(items) do renderCatalogCard(item,i,token) end
            catalogStatus.Text=#items==0 and "Aucun resultat. Essaie Tous les jeux ou une autre recherche." or (#items.." resultats / "..providerName)
            pageLabel.Text="Page "..page.." / "..total
        end)
    end
    local function setCatalogExpanded(value)
        catalog.expanded=Config.boolean(value)
        if not catalog.expanded then query:ReleaseFocus();keyBox:ReleaseFocus() end
        refreshCatalogHeader()
        if catalog.expanded and not catalog.loaded then loadCatalog() end
    end
    Config.bind("interface.onlineCatalogExpanded",function() return catalog.expanded end,setCatalogExpanded,97)
    connect(collapse.Activated,function() setCatalogExpanded(not catalog.expanded) end)
    local function setProvider(name)
        assert(name=="ScriptBlox" or name=="RScripts","Catalogue inconnu.")
        catalog.provider=name
        catalog.page=1;refreshCatalogHeader();loadCatalog()
    end
    connect(provider.Activated,function() setProvider("ScriptBlox") end)
    connect(rsProvider.Activated,function() setProvider("RScripts") end)
    connect(filter.Activated,function()
        catalog.mode=catalog.mode=="Jeu actuel" and "Tous les jeux" or "Jeu actuel"
        catalog.page=1;refreshCatalogHeader();loadCatalog()
    end)
    connect(keylessButton.Activated,function() catalog.keyless=not catalog.keyless;catalog.page=1;refreshCatalogHeader();loadCatalog() end)
    connect(search.Activated,function() catalog.page=1;loadCatalog() end)
    connect(query.FocusLost,function(enter) if enter then catalog.page=1;loadCatalog() end end)
    connect(keyBox.FocusLost,function()
        local value=keyBox.Text:gsub("%s","");keyBox.Text=""
        if value=="" then return end
        if not validKey(value) then catalogStatus.Text="Format de cle API invalide.";return end
        apiKey=value
        local saved=type(writefile)=="function" and pcall(writefile,credentialFile,Http:JSONEncode({version=1,rscriptsApiKey=value}))
        keyBox.PlaceholderText=saved and "Cle locale configuree" or "Cle gardee pour cette session"
        refreshCatalogHeader();if catalog.provider=="RScripts" then loadCatalog() end
    end)
    connect(prev.Activated,function() if catalog.page>1 and not catalog.busy then catalog.page-=1;loadCatalog() end end)
    connect(nextPage.Activated,function() if catalog.page<catalog.totalPages and not catalog.busy then catalog.page+=1;loadCatalog() end end)
    -- Local Roblox audio player: scrolling playlist and fixed compact controls.
    local musicRoot,musicList=ctx.newPage("HubMusicV2")
    Config.extensionViews=Config.extensionViews or {};Config.extensionViews.Music=musicRoot
    local installMusic=assert(loadstring([=====[
return function(ctx)
    local Config,C,make,text,press=ctx.Config,ctx.C,ctx.make,ctx.text,ctx.press
    local sound,root,list=ctx.sound,ctx.root,ctx.list
    local alive=true
    local connections,jobs={},{}
    local function connect(signal,fn) local c=ctx.connect(signal,fn);connections[#connections+1]=c;return c end
    local state={items={},index=0,volume=.35,speed=1,loop=false,playState="stopped"}
    local revision=0
    local loading=true
    local searchResults={}
    local searchBusy,lastSearch=false,-math.huge
    local function clean(value,max) return tostring(value or ""):gsub("[%c]"," "):sub(1,max or 120) end
    local function time(value) local n=math.floor(math.max(0,value or 0));return string.format("%d:%02d",math.floor(n/60),n%60) end
    local function frame(parent,name,size,pos)
        local f=make("Frame",parent,name,{Size=size,Position=pos or UDim2.new(),BackgroundColor3=C.surface,BackgroundTransparency=.03,BorderSizePixel=0,ClipsDescendants=true})
        make("UICorner",f,"Corner",{CornerRadius=UDim.new(0,6)});return f
    end
    list.Position=UDim2.new();list.Size=UDim2.new(1,0,1,-224);list.ClipsDescendants=true
    local flow=list:FindFirstChildOfClass("UIListLayout");if flow then flow.Padding=UDim.new(0,4) end
    local inputRow=frame(list,"MusicAddRow",UDim2.new(1,-4,0,36));inputRow.LayoutOrder=1
    local input=make("TextBox",inputRow,"AudioInput",{Text="",PlaceholderText="ID audio Roblox ou nom…",ClearTextOnFocus=false,Position=UDim2.fromOffset(8,3),Size=UDim2.new(1,-126,0,30),BackgroundTransparency=1,BorderSizePixel=0,Font=Enum.Font.GothamMedium,TextSize=11,TextColor3=C.text,PlaceholderColor3=C.muted,TextXAlignment=Enum.TextXAlignment.Left})
    local addButton=press(inputRow,"AddPlay","Ajouter / Lire",UDim2.fromOffset(108,28),UDim2.new(1,-114,0,4),nil);addButton.TextSize=11;addButton:SetAttribute("SolidAccent",true)
    local now=frame(list,"NowPlaying",UDim2.new(1,-4,0,56));now.LayoutOrder=2;now:SetAttribute("DenseCard",true)
    local title=text(now,"Title","Aucune piste en lecture",12,UDim2.fromOffset(10,4),UDim2.new(1,-20,0,20));title.Font=Enum.Font.GothamBold
    local status=text(now,"Status","Choisis une piste ou colle un ID audio Roblox.",10,UDim2.fromOffset(10,25),UDim2.new(1,-20,0,28),C.muted);status.TextWrapped=true
    local function message(value) status.Text=clean(value,240);status:SetAttribute("OptionTooltip",status.Text) end
    local resultBox=frame(list,"AudioSearchResults",UDim2.new(1,-4,0,0));resultBox.LayoutOrder=3;resultBox.AutomaticSize=Enum.AutomaticSize.Y;resultBox.Visible=false
    make("UIListLayout",resultBox,"Flow",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
    local playlist=frame(list,"MusicPlaylist",UDim2.new(1,-4,0,0));playlist.LayoutOrder=4;playlist.AutomaticSize=Enum.AutomaticSize.Y
    make("UIListLayout",playlist,"Flow",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
    local controls=frame(root,"MusicControls",UDim2.new(1,-4,0,216),UDim2.new(0,0,1,-216));controls.BackgroundTransparency=1
    local playButton=press(controls,"PlayPause","Lecture",UDim2.new(1/3,-4,0,36),UDim2.new(),nil)
    local stopButton=press(controls,"Stop","Stop",UDim2.new(1/3,-4,0,36),UDim2.new(1/3,2,0,0),nil)
    local loopButton=press(controls,"Loop","Boucle : OFF",UDim2.new(1/3,-4,0,36),UDim2.new(2/3,4,0,0),nil)
    local seek=make("TextButton",controls,"Seek",{Text="",Size=UDim2.new(1,-14,0,18),Position=UDim2.fromOffset(7,42),BackgroundTransparency=1,BorderSizePixel=0,AutoButtonColor=false})
    local rail=frame(seek,"Track",UDim2.new(1,0,0,6),UDim2.new(0,0,.5,-3));rail.BackgroundColor3=Color3.fromRGB(40,40,45);rail.ClipsDescendants=false;rail:SetAttribute("SliderTrack",true)
    local progress=frame(rail,"Fill",UDim2.fromScale(0,1));progress.BackgroundColor3=C.accent
    local elapsed=text(controls,"Elapsed","0:00",10,UDim2.fromOffset(7,62),UDim2.fromOffset(72,18),C.muted)
    local duration=text(controls,"Duration","0:00",10,UDim2.new(1,-79,0,62),UDim2.fromOffset(72,18),C.muted);duration.TextXAlignment=Enum.TextXAlignment.Right
    local sliderRows={}
    local function slider(name,caption,y,low,high,step,initial,onChange)
        local f=frame(controls,name,UDim2.new(1,0,0,64),UDim2.fromOffset(0,y));sliderRows[name]=f
        text(f,"Title",caption,11,UDim2.fromOffset(14,7),UDim2.new(1,-88,0,20))
        local value=text(f,"Value","",11,UDim2.new(1,-70,0,7),UDim2.fromOffset(56,20),C.muted);value.TextXAlignment=Enum.TextXAlignment.Right
        local hit=make("TextButton",f,"SliderInput",{Text="",Position=UDim2.fromOffset(14,29),Size=UDim2.new(1,-28,0,28),BackgroundTransparency=1,BorderSizePixel=0,AutoButtonColor=false})
        local track=frame(hit,"Track",UDim2.new(1,0,0,6),UDim2.new(0,0,.5,-3));track:SetAttribute("SliderTrack",true);track.ClipsDescendants=false;track.BackgroundColor3=Color3.fromRGB(40,40,45)
        local fill=frame(track,"Fill",UDim2.fromScale(0,1));fill.BackgroundColor3=C.accent
        local knob=frame(track,"SliderKnob",UDim2.fromOffset(14,14));knob.AnchorPoint=Vector2.new(.5,.5);knob.BackgroundColor3=C.text;knob:FindFirstChildOfClass("UICorner").CornerRadius=UDim.new(0,7)
        local pointer
        local function set(v)
            v=math.clamp(math.round(Config.number(v,low,high)/step)*step,low,high)
            local ratio=(v-low)/(high-low);fill.Size=UDim2.fromScale(ratio,1);knob.Position=UDim2.fromScale(ratio,.5)
            value.Text=name=="MusicSpeed" and string.format("%.2fx",v) or string.format("%.2f",v)
            onChange(v);return v
        end
        local function move(event) if hit.AbsoluteSize.X>0 then set(low+(high-low)*math.clamp((event.Position.X-hit.AbsolutePosition.X)/hit.AbsoluteSize.X,0,1)) end end
        connect(hit.InputBegan,function(event) if event.UserInputType==Enum.UserInputType.MouseButton1 or event.UserInputType==Enum.UserInputType.Touch then pointer=event;move(event) end end)
        connect(ctx.input.InputChanged,function(event) if pointer and (event==pointer or event.UserInputType==Enum.UserInputType.MouseMovement) then move(event) end end)
        connect(ctx.input.InputEnded,function(event) if event==pointer then pointer=nil end end)
        connect(ctx.input.WindowFocusReleased,function() pointer=nil end)
        set(initial);return set
    end
    local setVolume=slider("MusicVolume","Volume (0–10)",84,0,10,.05,state.volume,function(v) state.volume=v;sound.Volume=v end)
    local setSpeed=slider("MusicSpeed","Vitesse / Pitch",152,.5,2,.05,1,function(v) state.speed=v;sound.PlaybackSpeed=v end)
    local function setLoop(value) state.loop=Config.boolean(value);sound.Looped=state.loop;loopButton.Text=state.loop and "Boucle : ON" or "Boucle : OFF";loopButton:SetAttribute("Selected",state.loop) end
    Config.bind("music.volume",function() return state.volume end,setVolume,20)
    Config.bind("music.speed",function() return state.speed end,setSpeed,20)
    Config.bind("music.loop",function() return state.loop end,setLoop,20)
    local function parse(value)
        local v=tostring(value or ""):match("^%s*(.-)%s*$")
        assert(#v>0 and #v<=512,"Ajoute un ID ou un nom de piste.")
        local id=v:match("^(%d+)$") or v:match("^rbxassetid://(%d+)$") or v:match("^https://create%.roblox%.com/store/asset/(%d+)") or v:match("^https://www%.roblox%.com/library/(%d+)")
        if id then assert(#id<=16 and tonumber(id)>0,"ID audio invalide.");return {provider="Roblox",id=id,title="Audio #"..id} end
        assert(not v:find("://",1,true),"Utilise un ID audio Roblox ou un nom de piste.")
        return {query=clean(v,100)}
    end
    local function save()
        if loading then return end
        if type(ctx.write)=="function" then
            local payload={version=2,items={}}
            for _,item in ipairs(state.items) do payload.items[#payload.items+1]={provider="Roblox",id=item.id,title=item.title,artist=item.artist} end
            local ok=pcall(function() ctx.write(ctx.file,ctx.http:JSONEncode(payload)) end)
            if not ok then message("Lecture disponible, mais la playlist n’a pas pu être sauvegardée.") end
        end
    end
    local renderPlaylist,play
    local function stop()
        revision+=1;sound:Stop();sound.TimePosition=0;state.playState="stopped";playButton.Text="Lecture";progress.Size=UDim2.fromScale(0,1);elapsed.Text="0:00"
    end
    local function ready()
        if not alive or state.playState~="loading" or not sound.IsLoaded then return end
        state.playState="playing";playButton.Text="Pause";if not sound.IsPlaying then sound:Play() end
        message("Lecture locale · "..(state.items[state.index] and state.items[state.index].title or "Audio Roblox"))
    end
    local function loadDeadline(token)
        task.delay(ctx.loadTimeout or 10,function()
            if alive and token==revision and state.playState=="loading" then
                sound:Stop();state.playState="error";playButton.Text="Réessayer";message("Audio indisponible : privé, supprimé ou non autorisé dans cette expérience.")
            end
        end)
    end
    play=function(index)
        local item=state.items[index];if not item then return end
        stop();state.index=index;state.playState="loading";local token=revision
        title.Text=item.title;sound.SoundId="rbxassetid://"..item.id;sound.Volume=state.volume;sound.PlaybackSpeed=state.speed;sound.Looped=state.loop
        message("Chargement de l’audio autorisé dans cette expérience…");playButton.Text="Pause";sound:Play();ready()
        loadDeadline(token)
        renderPlaylist()
    end
    local function add(item,start)
        for i,v in ipairs(state.items) do if v.id==item.id then if start then play(i) end;return i end end
        assert(#state.items<100,"La playlist contient déjà 100 pistes.")
        state.items[#state.items+1]={provider="Roblox",id=item.id,title=clean(item.title,120),artist=clean(item.artist,80)}
        save();if not loading then renderPlaylist() end;if start then play(#state.items) end;return #state.items
    end
    local function remove(index)
        if state.index==index then stop();state.index=0;title.Text="Aucune piste en lecture" elseif state.index>index then state.index-=1 end
        table.remove(state.items,index);save();renderPlaylist()
    end
    renderPlaylist=function()
        for _,child in ipairs(playlist:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
        for i,item in ipairs(state.items) do
            local row=frame(playlist,"Track_"..i,UDim2.new(1,0,0,36));row.LayoutOrder=i
            local b=press(row,"Play",item.title,UDim2.new(1,-40,1,0),UDim2.new(),function() play(i) end);b.TextSize=11;b.TextXAlignment=Enum.TextXAlignment.Left;b:SetAttribute("ChromeItem",true);b:SetAttribute("Selected",state.index==i)
            make("UIPadding",b,"Inset",{PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,6)})
            local del=press(row,"Delete","×",UDim2.fromOffset(24,24),UDim2.new(1,-30,0,6),function() remove(i) end);del.TextSize=18;del:SetAttribute("ChromeItem",true);del:SetAttribute("Danger",true)
        end
    end
    local function renderResults()
        for _,child in ipairs(resultBox:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
        resultBox.Visible=#searchResults>0
        for i,item in ipairs(searchResults) do
            local b=press(resultBox,"Result_"..i,item.title.." · "..item.artist,UDim2.new(1,0,0,36),UDim2.new(),function() local ok,err=pcall(add,item,true);if ok then searchResults={};renderResults() else message(err) end end)
            b.LayoutOrder=i;b.TextSize=11;b.TextXAlignment=Enum.TextXAlignment.Left
            make("UIPadding",b,"Inset",{PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,10)})
        end
    end
    local function submit(value)
        local ok,parsed=pcall(parse,value);if not ok then message(parsed);return end
        if parsed.id then
            local added,err=pcall(add,parsed,true);if not added then message(err) end;input.Text="";return
        end
        local q=parsed.query:lower()
        for i,item in ipairs(state.items) do if item.title:lower():find(q,1,true) then play(i);return end end
        if searchBusy or os.clock()-lastSearch<2 then message("Patiente un instant avant une autre recherche.");return end
        searchBusy=true;lastSearch=os.clock();message("Recherche dans le catalogue audio Roblox…")
        local job
        job=task.defer(function()
            local success,result=pcall(ctx.searchAudio,parsed.query)
            jobs[job]=nil;searchBusy=false;if not alive then return end
            if not success then message("Recherche indisponible : colle un ID audio Roblox.");return end
            searchResults={}
            for _,item in ipairs(result or {}) do
                if #searchResults>=12 then break end
                local id=tostring(item.Id or "")
                if id:match("^%d+$") and tonumber(id)>0 then searchResults[#searchResults+1]={id=id,title=clean(item.Title or "Audio #"..id,120),artist=clean(item.Artist,80)} end
            end
            renderResults();message(#searchResults>0 and (#searchResults.." résultat(s) · clique sur un titre pour l’ajouter.") or "Aucune piste trouvée.")
        end);jobs[job]=true
    end
    connect(addButton.Activated,function() submit(input.Text) end)
    connect(input.FocusLost,function(enter) if enter then submit(input.Text) end end)
    connect(playButton.Activated,function()
        if state.playState=="playing" or state.playState=="loading" then sound:Pause();state.playState="paused";playButton.Text="Lecture"
        elseif state.playState=="paused" then sound:Resume();state.playState=sound.IsLoaded and "playing" or "loading";playButton.Text="Pause";if state.playState=="loading" then loadDeadline(revision) end
        elseif #state.items>0 then play(state.index>0 and state.index or 1) else message("Ajoute d’abord une piste.") end
    end)
    connect(stopButton.Activated,stop)
    connect(loopButton.Activated,function() setLoop(not state.loop) end)
    connect(seek.InputBegan,function(event)
        if event.UserInputType==Enum.UserInputType.MouseButton1 and sound.IsLoaded and sound.TimeLength>0 then sound.TimePosition=math.clamp((event.Position.X-seek.AbsolutePosition.X)/math.max(1,seek.AbsoluteSize.X),0,1)*sound.TimeLength end
    end)
    connect(sound.Loaded,ready)
    connect(sound.Ended,function()
        if not alive or state.loop then return end
        if state.index<#state.items then play(state.index+1) else stop() end
    end)
    local elapsedTick=0
    connect(ctx.run.Heartbeat,function(dt)
        if not alive then return end
        elapsedTick+=dt;if elapsedTick<.1 then return end;elapsedTick=0
        ready();elapsed.Text=time(sound.TimePosition);duration.Text=time(sound.TimeLength)
        progress.Size=UDim2.fromScale(sound.TimeLength>0 and math.clamp(sound.TimePosition/sound.TimeLength,0,1) or 0,1)
    end)
    local defaults={{id="1848354536",title="Relaxed Scene",artist="Themes International"},{id="9044702906",title="Time To Relax",artist="Kosinus"},{id="87430596091033",title="Deep Space",artist="Cat arch music"}}
    if type(ctx.read)=="function" then pcall(function()
        local raw=ctx.read(ctx.file);assert(type(raw)=="string" and #raw<=262144)
        local saved=ctx.http:JSONDecode(raw);assert(type(saved)=="table" and type(saved.items)=="table")
        for _,item in ipairs(saved.items) do if #state.items>=100 then break end
            if type(item)=="table" and (item.provider==nil or item.provider=="Roblox") then
                local valid,v=pcall(parse,item.id)
                if valid and v.id then v.title=clean(item.title or v.title,120);v.artist=clean(item.artist,80);add(v,false) end
            end
        end
    end) end
    if #state.items==0 then for _,item in ipairs(defaults) do add(item,false) end end
    loading=false;renderPlaylist();save()
    local specs={{inputRow,"Ajouter / lire un audio Roblox","musique id nom recherche playlist"},{playlist,"Playlist musicale","musique pistes sauvegarder"},{playButton,"Lecture / Pause","musique son audio"},{stopButton,"Arrêter la musique","musique stop audio"},{loopButton,"Boucle musicale","musique loop répéter"},{seek,"Progression musicale","musique durée avance temps"},{sliderRows.MusicVolume,"Volume musical","musique volume 0 10"},{sliderRows.MusicSpeed,"Vitesse / Pitch musical","musique vitesse pitch 0.5 2"}}
    local previousSearch=Config.searchEntries
    Config.searchEntries=function()
        local result=previousSearch()
        for i,spec in ipairs(specs) do if spec[1].Parent then
            result[#result+1]={id="music.v2."..i,row=spec[1],page="Music",title=spec[2],search=Config.normalizeSearch(spec[2].." "..spec[3]),reveal=function() ctx.openPage("Music");if spec[1]==inputRow then input:CaptureFocus() end end}
        end end
        return result
    end
    local function destroy()
        if not alive then return end
        stop();alive=false
        for _,connection in ipairs(connections) do connection:Disconnect() end
        for job in pairs(jobs) do pcall(task.cancel,job) end
    end
    connect(root.Destroying,destroy)
    return {Destroy=destroy,State=function() return state end,ParseInput=parse,Play=play,Stop=stop,Submit=submit,Remove=remove,SetVolume=setVolume,SetSpeed=setSpeed,SetLoop=setLoop,Rows={input=inputRow,playlist=playlist,controls=controls,volume=sliderRows.MusicVolume,speed=sliderRows.MusicSpeed,seek=seek},Status=status}
end

]=====],"@MusicPlayer.lua"))()
    local musicPlayer=installMusic({Config=Config,C=C,make=make,text=text,press=press,connect=connect,
        sound=sound,root=musicRoot,list=musicList,input=Input,run=game:GetService("RunService"),http=Http,
        file=playlistFile,read=readfile,write=writefile,openPage=ctx.openPage,
        searchAudio=function(query)
            local params=Instance.new("AudioSearchParams");params.SearchKeyword=query
            local ok,result=pcall(function() return game:GetService("AssetService"):SearchAudioAsync(params):GetCurrentPage() end)
            params:Destroy();if not ok then error(result) end;return result
        end})
    music=musicPlayer.State()
    local parseMusic=musicPlayer.ParseInput
    M.Music=musicPlayer
    M.OnPage=function(name) if name=="Scripts" and catalog.expanded and not catalog.loaded then loadCatalog() end end
    M.SetOrientation=function(v) Config.bindings["interface.orientation"].set(v) end
    M.ParseMusicInput=parseMusic
    M.NormalizeCatalog=normalize
    M.LoadCatalog=loadCatalog
    M.SetCatalogProvider=setProvider
    M.PreviewCatalogItem=function(index) local item=catalog.items[index];assert(item);previewEntry(item) end
    M.GetState=function() return {brand="& HUB",orientation=M.orientation,provider=catalog.provider,catalogCount=#catalog.items,catalogMode=catalog.mode,catalogExpanded=catalog.expanded,keyless=catalog.keyless,catalogBusy=catalog.busy,totalPages=catalog.totalPages,apiKeyConfigured=apiKey~="",musicItems=#music.items,musicPlaying=sound.IsPlaying,autoload=autoBinding and autoBinding.get() or false,styleRevision=styleRevision} end
    M.Destroy=function() if not alive then return end;alive=false;revision+=1;apiKey="";musicPlayer.Destroy();sound:Stop();sound:Destroy();modal:Destroy();header:Destroy();pagination:Destroy();musicRoot:Destroy();for _,r in ipairs(catalog.rows) do r:Destroy() end end
    orientationLayout()
    return M
end
]======],"@HubExtensions.lua"))()
	Config.hubModules=installHub({Config=Config,C=C,View=View,gui=gui,main=main,dock=dock,dockButtons=dockButtons,scale=scale,dockScale=dockScale,settings=settings,scriptsList=Config.gameScriptsSurface.list,make=make,text=text,press=press,tile=tile,newPage=newPage,corner=corner,tween=tween,connect=connect,externalCleanups=Config.gameScriptsSurface.cleanups,
		openPage=function(name) selectTab(name,table.find(tabNames,name)) end,
		refreshFit=function() refreshWindowFit() end,
		layoutHook=function(callback) local base=refreshInterfaceLayout;refreshInterfaceLayout=function() base();callback() end end})
	Config.view.hub=Config.hubModules
	local previousHubCleanup=personalControls.cleanupTools
	personalControls.cleanupTools=function() Config.hubModules.Destroy();previousHubCleanup() end

do
    -- Rebuild settings after extensions have registered their controls.
    local membership,visible={},{}
    for _,section in ipairs(folded) do
        for row,show in pairs(section.rows) do membership[row]=section.title;visible[row]=show end
        section.rows={};section.button.Visible=false
    end
    local late={InterfaceOpacity="Apparence",InterfaceShadow="Apparence",ResetPanelPositions="Apparence",HubOrientation="Apparence",HubAutoload="Démarrage"}
    local sections={}
    for i,spec in ipairs({{"Apparence",""},{"Raccourcis",""},{"Audio",""},{"Démarrage",""},{"Configurations",""},{"Informations et diagnostic",""}}) do
        local root=frame(settings,"Category_"..i,UDim2.new(1,-8,0,0),UDim2.new(),C.surface,12)
        root.AutomaticSize=Enum.AutomaticSize.Y;root.LayoutOrder=i*100;root.BackgroundTransparency=.12
        make("UIListLayout",root,"Flow",{Padding=UDim.new(0,0),SortOrder=Enum.SortOrder.LayoutOrder})
        local header=press(root,"Toggle",spec[2].."   "..spec[1].."    +",UDim2.new(1,0,0,36),UDim2.new(),nil)
        header.TextXAlignment=Enum.TextXAlignment.Left;header.BackgroundTransparency=1
        make("UIPadding",header,"Inset",{PaddingLeft=UDim.new(0,14)})
        local body=frame(root,"Controls",UDim2.new(1,0,0,0),UDim2.new(),C.surface)
        body.BackgroundTransparency=1;body.AutomaticSize=Enum.AutomaticSize.Y;body.LayoutOrder=1;body.Visible=false
        make("UIListLayout",body,"Flow",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
        make("UIPadding",body,"Inset",{PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,10),PaddingBottom=UDim.new(0,12)})
        connect(header.Activated,function() body.Visible=not body.Visible;header.Text=spec[2].."   "..spec[1]..(body.Visible and "    -" or "    +") end)
        sections[spec[1]]=body
    end
    for _,row in ipairs(settings:GetChildren()) do
        if row:IsA("GuiObject") and not row.Name:match("^Category_") then
            local category=late[row.Name] or membership[row]
            if category=="Demarrage" then category="Démarrage" end
            if category and sections[category] and (visible[row]==true or row.Visible) then
                row.Parent=sections[category];row.Visible=true
                if row:IsA("TextButton") then
                    row.TextXAlignment=Enum.TextXAlignment.Left
                    if not row:FindFirstChildOfClass("UIPadding") then make("UIPadding",row,"Inset",{PaddingLeft=UDim.new(0,12),PaddingRight=UDim.new(0,12)}) end
                end
            elseif row:IsA("TextLabel") or row.LayoutOrder==0 then row.Visible=false
            elseif row.Visible then row.Parent=sections["Informations et diagnostic"] end
        end
    end
    for _,body in pairs(sections) do
        local count=0
        for _,child in ipairs(body:GetChildren()) do if child:IsA("GuiObject") and child.Visible then count=count+1 end end
        body.Parent.Visible=count>0
    end
    local base=refreshInterfaceLayout
    refreshInterfaceLayout=function()
        base()
        if View.dragging then return end
        local viewport=gui.AbsoluteSize
        local width=430
        local height=470
        main.Size=UDim2.fromOffset(width,height)
        scale.Scale=math.max(.25,math.min(gui:GetAttribute("InterfaceScale") or 1,1,(viewport.X-100)/width,(viewport.Y-40)/height))
    end
end
do
    local personal=pages.Main:FindFirstChild("PersonalOptions")
    if personal then
        local antiSlide,speedOn,speed=false,false,32
        local function control(name,label,order,change)
            local b=press(personal,name,label.."   OFF",UDim2.new(1,-6,0,36),UDim2.new(),nil);b.LayoutOrder=order
            local function paint(value) b.Text=label..(value and "   ON" or "   OFF");b.TextColor3=value and C.accent or C.text end
            connect(b.Activated,change)
            if Config.registerPersonalRow then Config.registerPersonalRow(b,"Mouvement") end
            return paint
        end
        local paintAnti=control("AntiSlide","  Anti-slide",91,function() Config.bindings["personal.movement.antiSlide"].set(not antiSlide) end)
        local paintSpeed=control("CFrameSpeed",">  Vitesse CFrame",92,function() Config.bindings["personal.movement.cframeOn"].set(not speedOn) end)
        local amount=slider(personal,"CFrameSpeedAmount","Vitesse CFrame",0,120,speed,93,function(value) speed=value end)
        if Config.registerPersonalRow then Config.registerPersonalRow(amount.row,"Mouvement") end
        amount.setEnabled(false)
        Config.bind("personal.movement.antiSlide",function() return antiSlide end,function(value) antiSlide=Config.boolean(value);paintAnti(antiSlide) end)
        Config.bind("personal.movement.cframeOn",function() return speedOn end,function(value) speedOn=Config.boolean(value);paintSpeed(speedOn);amount.setEnabled(speedOn) end)
        Config.bind("personal.movement.cframeSpeed",function() return speed end,function(value) speed=Config.number(value,0,120);amount.set(speed,false) end)
        Config.features[#Config.features+1]={"personal.movement.antiSlide","Anti-slide",false}
        Config.features[#Config.features+1]={"personal.movement.cframeOn","Vitesse CFrame",false}
        connect(RunService.Heartbeat,function(dt)
            if not antiSlide and not speedOn then return end
            local character=player.Character
            local hum=character and character:FindFirstChildOfClass("Humanoid")
            local root=character and character:FindFirstChild("HumanoidRootPart")
            if not hum or not root or root.Anchored or hum.Health<=0 or hum.Sit or hum.FloorMaterial==Enum.Material.Air then return end
            local direction=hum.MoveDirection
            if antiSlide and direction.Magnitude<.01 then
                local velocity=root.AssemblyLinearVelocity
                root.AssemblyLinearVelocity=Vector3.new(0,velocity.Y,0)
            end
            if speedOn and direction.Magnitude>.01 then
                local extra=math.max(0,speed-hum.WalkSpeed)
                local offset=direction*extra*math.min(dt,.05)
                local params=RaycastParams.new()
                params.FilterType=Enum.RaycastFilterType.Exclude;params.FilterDescendantsInstances={character}
                local hit=workspace:Raycast(root.Position,offset+direction*1.5,params)
                if not hit then root.CFrame=root.CFrame+offset end
            end
        end)
    end
end

    do
        local installExtras=assert(loadstring([=====[
return function(ctx)
    local Config,C=ctx.Config,ctx.C
    local connections,jobs={},{}
    local function connect(signal,callback) local c=ctx.connect(signal,callback);connections[#connections+1]=c;return c end
    local lighting,players=ctx.lighting,ctx.players
    local make,text,press=ctx.make,ctx.text,ctx.press
    local alive=true
    local entries,known,cache,pending={}, {}, {}, {}
    local enabled,noFog,lockTime=true,false,false
    local hour=14
    local fogSaved,timeSaved=nil,nil
    local atmos=setmetatable({},{__mode="k"})
    local attributes={"IsStaff","Staff","IsAdmin","Admin","IsModerator","Moderator","IsDeveloper","Developer","IsOwner","Owner","IsHelper","IsTester"}
    local names={IsStaff="Staff",Staff="Staff",IsAdmin="Admin",Admin="Admin",IsModerator="Modérateur",Moderator="Modérateur",IsDeveloper="Développeur",Developer="Développeur",IsOwner="Propriétaire",Owner="Propriétaire",IsHelper="Helper",IsTester="Tester"}
    local watchConnections={}
    local workers=0
    local generation=0
    local toastVersion,lastSound=0,-math.huge
    local search={}
    local function row(parent,name,height,order)
        local f=make("Frame",parent,name,{Size=UDim2.new(1,-2,0,height),BackgroundColor3=C.surface,BackgroundTransparency=.03,BorderSizePixel=0,ClipsDescendants=true,LayoutOrder=order})
        make("UICorner",f,"Corner",{CornerRadius=UDim.new(0,6)})
        return f
    end
    local function heading(parent,name,value,order)
        local t=text(parent,name,value,10,UDim2.new(),UDim2.new(1,-2,0,24),C.muted)
        t.LayoutOrder=order;return t
    end
    local function index(f,page,title,terms)
        search[#search+1]={id="hub.extra."..f.Name,row=f,page=page,title=title,search=Config.normalizeSearch(title.." "..terms)}
        f:SetAttribute("OptionTooltip",title)
    end
    local function toggle(parent,name,title,order,setter)
        local f=row(parent,name,36,order)
        local b=press(f,"Toggle","",UDim2.fromScale(1,1),UDim2.new(),setter)
        b:SetAttribute("ChromeItem",true)
        local caption=text(b,"Caption",title,11,UDim2.fromOffset(10,0),UDim2.new(1,-66,1,0))
        local state=text(b,"State","OFF",10,UDim2.new(1,-48,0,0),UDim2.fromOffset(38,36),C.muted)
        state.TextXAlignment=Enum.TextXAlignment.Right
        return f,function(value)
            state.Text=value and "ON" or "OFF";state.TextColor3=value and C.accent or C.muted
            b:SetAttribute("Selected",value);caption.TextColor3=C.text
        end
    end
    heading(ctx.worldList,"AmbienceHeading","AMBIANCE & ÉCLAIRAGE",4)
    local paintFog,paintTime
    local fogRow;fogRow,paintFog=toggle(ctx.worldList,"NoFog","No Fog (Supprimer le brouillard)",5,function() Config.bindings["world.noFog"].set(not noFog) end)
    local timeRow;timeRow,paintTime=toggle(ctx.worldList,"LockTime","Verrouiller l’heure du jour",6,function() Config.bindings["world.lockTime"].set(not lockTime) end)
    local hourRow=row(ctx.worldList,"WorldHour",64,7)
    text(hourRow,"Title","Heure",11,UDim2.fromOffset(14,7),UDim2.new(1,-88,0,20))
    local hourLabel=text(hourRow,"Value","14:00",11,UDim2.new(1,-70,0,7),UDim2.fromOffset(56,20),C.muted)
    hourLabel.TextXAlignment=Enum.TextXAlignment.Right
    local hit=make("TextButton",hourRow,"SliderInput",{Text="",Position=UDim2.fromOffset(14,29),Size=UDim2.new(1,-28,0,28),BackgroundTransparency=1,BorderSizePixel=0,AutoButtonColor=false})
    local track=make("Frame",hit,"Track",{Size=UDim2.new(1,0,0,6),Position=UDim2.new(0,0,.5,-3),BackgroundColor3=Color3.fromRGB(40,40,45),BorderSizePixel=0,ClipsDescendants=false})
    track:SetAttribute("SliderTrack",true);make("UICorner",track,"Corner",{CornerRadius=UDim.new(0,3)})
    local fill=make("Frame",track,"Fill",{Size=UDim2.fromScale(14/24,1),BackgroundColor3=C.accent,BorderSizePixel=0})
    make("UICorner",fill,"Corner",{CornerRadius=UDim.new(0,3)})
    local knob=make("Frame",track,"SliderKnob",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(14/24,.5),Size=UDim2.fromOffset(14,14),BackgroundColor3=C.text,BorderSizePixel=0})
    make("UICorner",knob,"Corner",{CornerRadius=UDim.new(0,7)})
    local function saveAtmosphere(object)
        if not object:IsA("Atmosphere") then return end
        if not atmos[object] then atmos[object]={Density=object.Density,Haze=object.Haze} end
    end
    local function applyAmbience()
        if not alive then return end
        if noFog then
            if lighting.FogStart~=0 then lighting.FogStart=0 end
            if lighting.FogEnd~=100000 then lighting.FogEnd=100000 end
            for _,object in ipairs(lighting:GetChildren()) do if object:IsA("Atmosphere") then
                saveAtmosphere(object)
                if object.Density~=0 then object.Density=0 end
                if object.Haze~=0 then object.Haze=0 end
            end end
        end
        if lockTime and math.abs(lighting.ClockTime-(hour%24))>.001 then lighting.ClockTime=hour%24 end
    end
    local function setFog(value)
        value=Config.boolean(value)
        if value==noFog then paintFog(noFog);return end
        noFog=value
        if value then
            fogSaved={FogStart=lighting.FogStart,FogEnd=lighting.FogEnd}
            for _,object in ipairs(lighting:GetChildren()) do saveAtmosphere(object) end
            applyAmbience()
        else
            if fogSaved then lighting.FogStart=fogSaved.FogStart;lighting.FogEnd=fogSaved.FogEnd;fogSaved=nil end
            for object,properties in pairs(atmos) do if object.Parent then pcall(function() object.Density=properties.Density;object.Haze=properties.Haze end) end end
            table.clear(atmos)
        end
        paintFog(noFog)
    end
    local function setTime(value)
        value=Config.boolean(value)
        if value==lockTime then paintTime(lockTime);return end
        lockTime=value
        if value then timeSaved=lighting.ClockTime;applyAmbience()
        elseif timeSaved~=nil then local previous=timeSaved;timeSaved=nil;lighting.ClockTime=previous end
        paintTime(lockTime)
    end
    local function setHour(value)
        hour=math.round(Config.number(value,0,24)*4)/4
        local minutes=math.round(hour*60)
        hourLabel.Text=string.format("%02d:%02d",math.floor(minutes/60),minutes%60)
        fill.Size=UDim2.fromScale(hour/24,1);knob.Position=UDim2.fromScale(hour/24,.5)
        applyAmbience()
    end
    Config.bind("world.noFog",function() return noFog end,setFog,85)
    Config.bind("world.lockTime",function() return lockTime end,setTime,87)
    Config.bind("world.hour",function() return hour end,setHour,86)
    connect(lighting:GetPropertyChangedSignal("ClockTime"),function()
        if alive and lockTime and math.abs(lighting.ClockTime-hour%24)>.001 then timeSaved=lighting.ClockTime end
    end)
    connect(lighting.ChildAdded,function(object) if noFog then saveAtmosphere(object);applyAmbience() end end)
    local pointer,wasScrolling
    local function move(event)
        if hit.AbsoluteSize.X<=0 then return end
        setHour(24*math.clamp((event.Position.X-hit.AbsolutePosition.X)/hit.AbsoluteSize.X,0,1))
    end
    local function release()
        pointer=nil
        if wasScrolling~=nil then ctx.worldList.ScrollingEnabled=wasScrolling;wasScrolling=nil end
    end
    connect(hit.InputBegan,function(event)
        if event.UserInputType==Enum.UserInputType.MouseButton1 or event.UserInputType==Enum.UserInputType.Touch then
            pointer=event;wasScrolling=ctx.worldList.ScrollingEnabled;ctx.worldList.ScrollingEnabled=false;move(event)
        end
    end)
    connect(ctx.input.InputChanged,function(event)
        if pointer and (event==pointer or (pointer.UserInputType==Enum.UserInputType.MouseButton1 and event.UserInputType==Enum.UserInputType.MouseMovement)) then move(event) end
    end)
    connect(ctx.input.InputEnded,function(event) if event==pointer then release() end end)
    connect(ctx.input.WindowFocusReleased,release)
    index(fogRow,"World","No Fog (Supprimer le brouillard)","monde ambiance eclairage éclairage fog atmosphere densite brouillard")
    index(timeRow,"World","Verrouiller l’heure du jour","monde ambiance soleil jour nuit clocktime")
    index(hourRow,"World","Heure du jour","monde ambiance éclairage horloge 14:00")

    heading(ctx.serverList,"PublicRolesHeading","SÉCURITÉ & STAFF",30)
    local paintEnabled
    local enabledRow;enabledRow,paintEnabled=toggle(ctx.serverList,"PublicStaffDetector","Détecteur de Staff / Modos",31,function() Config.bindings["server.publicStaff"].set(not enabled) end)
    index(enabledRow,"Server","Détecteur de Staff / Modos","serveurs sécurité staff modo admin créateur groupe rôles publics alerte")
    local note=text(ctx.serverList,"PublicRoleNote","Indices publics uniquement. Un badge Vérifié/Star ne prouve pas un rôle de modération.",10,UDim2.new(),UDim2.new(1,-4,0,0),C.muted)
    note.AutomaticSize=Enum.AutomaticSize.Y;note.TextWrapped=true;note.LayoutOrder=32
    local results=make("Frame",ctx.serverList,"PublicRoleResults",{Size=UDim2.new(1,-2,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,BorderSizePixel=0,LayoutOrder=33,ClipsDescendants=true})
    make("UIListLayout",results,"Flow",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
    local status=text(ctx.serverList,"PublicRoleStatus","Vérification des rôles publics…",10,UDim2.new(),UDim2.new(1,-4,0,30),C.muted)
    status.LayoutOrder=34;status.TextWrapped=true
    local toast=make("Frame",ctx.gui,"PublicRoleToast",{AnchorPoint=Vector2.new(1,0),Position=UDim2.new(1,-12,0,64),Size=UDim2.fromOffset(300,88),BackgroundColor3=C.bg,BackgroundTransparency=.14,BorderSizePixel=0,ClipsDescendants=true,ZIndex=270,Visible=false})
    make("UICorner",toast,"Corner",{CornerRadius=UDim.new(0,8)})
    make("UIStroke",toast,"Border",{Color=C.text,Thickness=1,Transparency=.88})
    text(toast,"Title","Rôle public à vérifier",12,UDim2.fromOffset(12,8),UDim2.new(1,-24,0,20),C.accent).ZIndex=271
    local toastBody=text(toast,"Message","",11,UDim2.fromOffset(12,32),UDim2.new(1,-24,0,48))
    toastBody.TextWrapped=true;toastBody.ZIndex=271
    local noticeSound=make("Sound",ctx.gui,"PublicRoleNoticeSound",{SoundId=ctx.soundId,Volume=0})
    local function render()
        for _,child in ipairs(results:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
        local ordered={};for _,record in pairs(known) do ordered[#ordered+1]=record end
        table.sort(ordered,function(a,b) return a.name:lower()<b.name:lower() end)
        for i,record in ipairs(ordered) do
            local f=row(results,"PublicRole_"..record.id,76,i)
            local badge=text(f,"Name","@"..record.name.." · "..record.role,11,UDim2.fromOffset(10,6),UDim2.new(1,-20,0,28),C.accent)
            badge.TextWrapped=true
            local reason=text(f,"Reason",record.reason,10,UDim2.fromOffset(10,36),UDim2.new(1,-20,0,34),C.muted);reason.TextWrapped=true
        end
        local unresolved=0;for _,state in pairs(cache) do if state.error then unresolved+=1 end end
        status.Text=not enabled and "Détecteur désactivé." or (#ordered==0 and "Aucun indice public détecté." or #ordered.." profil(s) à vérifier.")
        if enabled and unresolved>0 then status.Text..=" "..unresolved.." rôle(s) indisponible(s)." end
    end
    local function classify(subject,roles)
        if ctx.creatorType==Enum.CreatorType.User and subject.UserId==ctx.creatorId then return "Créateur du jeu","Identifiant du créateur de cette expérience." end
        for _,role in ipairs(roles or {}) do
            local title=tostring(role.Name or "")
            local lower=title:lower()
            local matches=false
            for _,term in ipairs({"mod","admin","staff","dev","owner","helper","tester"}) do if lower:find(term,1,true) then matches=true;break end end
            if (tonumber(role.Rank) or 0)>=100 or matches then
                return title,(tonumber(role.Rank) or 0)>=100 and ("Groupe créateur : rang "..role.Rank.." (indice de privilège).") or "Nom du rôle public dans le groupe créateur."
            end
        end
        for _,attribute in ipairs(attributes) do if subject:GetAttribute(attribute)==true then
            return names[attribute],"Attribut déclaré par le jeu : "..attribute.." = true (non certifié)."
        end end
        return nil
    end
    local function notify(record)
        toastVersion+=1;local token=toastVersion
        toast.Size=UDim2.fromOffset(math.min(300,math.max(140,ctx.gui.AbsoluteSize.X-24)),88)
        toastBody.Text="@"..record.name.." · "..record.role.."\n"..record.reason;toast.Visible=true
        if Config.notify then Config.notify("Rôle public à vérifier : @"..record.name.." · "..record.role,"info") end
        local audio=Config.bindings["audio.enabled"]
        local volume=Config.bindings["audio.volume"]
        if audio and audio.get() and os.clock()-lastSound>2 then
            lastSound=os.clock();noticeSound.Volume=math.min(.3,(volume and volume.get() or .25)*.5);noticeSound:Play()
        end
        task.delay(4,function() if alive and token==toastVersion then toast.Visible=false end end)
    end
    local function applyRecord(subject,roles)
        if not alive or not enabled or subject.Parent~=players then return end
        local role,reason=classify(subject,roles)
        if role then
            local record={id=subject.UserId,name=subject.Name,role=role,reason=reason}
            local previous=known[subject.UserId];known[subject.UserId]=record
            if not previous or previous.role~=role or previous.reason~=reason then notify(record) end
        else known[subject.UserId]=nil end
        render()
    end
    local function inspect(subject)
        if not alive or not enabled or subject.Parent~=players then return end
        if cache[subject.UserId] then applyRecord(subject,cache[subject.UserId].roles);return end
        pending[subject]=generation
    end
    local function setEnabled(value)
        enabled=Config.boolean(value);generation+=1;table.clear(pending)
        if not enabled then table.clear(known);toastVersion+=1;toast.Visible=false
        else for _,subject in ipairs(players:GetPlayers()) do inspect(subject) end end
        paintEnabled(enabled);render()
    end
    Config.bind("server.publicStaff",function() return enabled end,setEnabled,90)
    local function watch(subject)
        local connections={};watchConnections[subject]=connections
        for _,name in ipairs(attributes) do connections[#connections+1]=connect(subject:GetAttributeChangedSignal(name),function() inspect(subject) end) end
        inspect(subject)
    end
    connect(players.PlayerAdded,watch)
    connect(players.PlayerRemoving,function(subject)
        pending[subject]=nil;known[subject.UserId]=nil;cache[subject.UserId]=nil
        for _,connection in ipairs(watchConnections[subject] or {}) do connection:Disconnect() end
        watchConnections[subject]=nil;render()
    end)
    connect(ctx.run.RenderStepped or ctx.run.Heartbeat,function()
        if alive and (noFog or lockTime) then applyAmbience() end
    end)
    local elapsed=0
    connect(ctx.run.Heartbeat,function(dt)
        if not alive then return end
        elapsed+=dt;if elapsed<.15 then return end;elapsed=0
        while enabled and workers<2 do
            local subject,token=next(pending)
            if not subject then break end
            pending[subject]=nil;workers+=1
            local job
            job=task.defer(function()
                local ok,data=true,{Roles={}}
                if ctx.creatorType==Enum.CreatorType.Group then ok,data=pcall(function() return ctx.groupService:GetRolesInGroupAsync(subject.UserId,ctx.creatorId) end) end
                workers-=1;jobs[job]=nil
                if not alive or subject.Parent~=players then return end
                local roles=ok and type(data)=="table" and type(data.Roles)=="table" and data.Roles or {}
                cache[subject.UserId]={roles=roles,error=not ok}
                if enabled and generation==token then applyRecord(subject,roles) end
            end)
            jobs[job]=true
        end
    end)
    for _,subject in ipairs(players:GetPlayers()) do watch(subject) end
    local previousSearch=Config.searchEntries
    local indexed={};for _,entry in ipairs(search) do indexed[entry.row]=true end
    Config.searchEntries=function()
        local result={}
        for _,entry in ipairs(previousSearch()) do if not indexed[entry.row] then result[#result+1]=entry end end
        for _,spec in ipairs(search) do if spec.row.Parent then
            local entry={id=spec.id,row=spec.row,page=spec.page,title=spec.title,search=spec.search}
            entry.reveal=function()
                ctx.openPage(spec.page)
                task.defer(function()
                    if not alive or not spec.row.Parent then return end
                    local list=spec.page=="World" and ctx.worldList or ctx.serverList
                    local ratio=math.max(.001,ctx.scale.Scale)
                    local y=list.CanvasPosition.Y+(spec.row.AbsolutePosition.Y-list.AbsolutePosition.Y)/ratio-8
                    list.CanvasPosition=Vector2.new(0,math.clamp(y,0,math.max(0,list.AbsoluteCanvasSize.Y-list.AbsoluteSize.Y/ratio)))
                end)
            end
            result[#result+1]=entry
        end end
        return result
    end
    Config.features[#Config.features+1]={"world.noFog","No Fog",false}
    Config.features[#Config.features+1]={"world.lockTime","Heure verrouillée",false}
    paintFog(false);paintTime(false);paintEnabled(true);render()
    local function stop()
        if not alive then return end
        release();setFog(false);setTime(false);alive=false;generation+=1;table.clear(pending)
        for _,connection in ipairs(connections) do connection:Disconnect() end
        for job in pairs(jobs) do pcall(task.cancel,job) end
        table.clear(jobs);noticeSound:Stop();toast:Destroy();noticeSound:Destroy()
    end
    connect(ctx.gui.Destroying,stop)
    return {Stop=stop,Classify=classify,State=function() return {enabled=enabled,noFog=noFog,lockTime=lockTime,hour=hour,known=known} end,Apply=applyAmbience,Rows={fog=fogRow,time=timeRow,hour=hourRow,staff=enabledRow},Inspect=inspect}
end

]=====],"@AmbiencePublicRoles.lua"))()
        local extras=installExtras({Config=Config,C=C,gui=gui,make=make,text=text,press=press,connect=connect,input=UserInputService,run=RunService,scale=scale,
            lighting=game:GetService("Lighting"),players=Players,groupService=game:GetService("GroupService"),creatorId=game.CreatorId,creatorType=game.CreatorType,soundId=HOVER_SOUND_ID,
            worldList=pages.World:FindFirstChildOfClass("ScrollingFrame"),serverList=pages.Server:FindFirstChildOfClass("ScrollingFrame"),openPage=function(name) selectTab(name,table.find(tabNames,name)) end})
        Config.ambiencePublicRoles=extras
        local cleanup=personalControls.cleanupTools
        personalControls.cleanupTools=function() extras.Stop();cleanup() end
    end

    do
        local installPresentationExtras=assert(loadstring([=====[
return function(ctx)
    local Config,C,make,text,press=ctx.Config,ctx.C,ctx.make,ctx.text,ctx.press
    local connections={}
    local function connect(signal,fn) local c=ctx.connect(signal,fn);connections[#connections+1]=c;return c end
    local alive,enabled=true,false
    local records=setmetatable({},{__mode="k"})
    local queue,cursor={},1
    local savedShadow
    local hidden=make("Folder",ctx.gui,"LowGraphicsSavedAppearance",{})
    local changed,failed=0,0
    local card=make("Frame",ctx.toolsList,"BoostFPS",{Size=UDim2.new(1,-2,0,78),BackgroundColor3=C.surface,BackgroundTransparency=.03,BorderSizePixel=0,ClipsDescendants=true,LayoutOrder=12})
    make("UICorner",card,"Corner",{CornerRadius=UDim.new(0,6)})
    local toggle=press(card,"Toggle","",UDim2.fromScale(1,1),UDim2.new(),function() Config.bindings["graphics.low"].set(not enabled) end)
    toggle:SetAttribute("ChromeItem",true)
    text(toggle,"Title","Boost FPS (Low Graphics)",12,UDim2.fromOffset(10,8),UDim2.new(1,-70,0,22))
    local stateLabel=text(toggle,"State","OFF",10,UDim2.new(1,-46,0,10),UDim2.fromOffset(36,20),C.muted)
    stateLabel.TextXAlignment=Enum.TextXAlignment.Right
    local status=text(toggle,"Status","Matériaux et effets restaurables.",10,UDim2.fromOffset(10,36),UDim2.new(1,-20,0,32),C.muted);status.TextWrapped=true
    local function supported(object)
        return object:IsA("BasePart") or object:IsA("Decal") or object:IsA("Texture") or object:IsA("ParticleEmitter") or object:IsA("Trail") or object:IsA("Beam") or object:IsA("SurfaceAppearance") or object:IsA("BlurEffect") or object:IsA("SunRaysEffect") or object:IsA("BloomEffect") or object:IsA("DepthOfFieldEffect")
    end
    local function apply(object)
        if not object.Parent or not supported(object) then return end
        local properties=records[object]
        if not properties then
            if object:IsA("BasePart") then
                properties={Material=object.Material,CastShadow=object.CastShadow}
                if object:IsA("MeshPart") then properties.TextureID=object.TextureID end
            elseif object:IsA("Decal") or object:IsA("Texture") then properties={Transparency=object.Transparency}
            elseif object:IsA("SurfaceAppearance") then properties={Parent=object.Parent}
            else properties={Enabled=object.Enabled} end
            records[object]=properties
        end
        if object:IsA("BasePart") then
            object.Material=Enum.Material.SmoothPlastic;object.CastShadow=false
            if object:IsA("MeshPart") then object.TextureID="" end
        elseif object:IsA("Decal") or object:IsA("Texture") then object.Transparency=1
        elseif object:IsA("SurfaceAppearance") then object.Parent=hidden
        else object.Enabled=false end
        changed+=1
    end
    local function restore(object)
        local properties=records[object]
        if not properties then return end
        pcall(function()
            for name,value in pairs(properties) do
                if name~="Parent" or (value and value.Parent) then object[name]=value end
            end
        end)
        records[object]=nil
    end
    local function enqueue(object) if supported(object) then queue[#queue+1]=object end end
    local function setGraphics(value)
        value=Config.boolean(value)
        if value==enabled then return end
        enabled=value;queue={};cursor=1;changed,failed=0,0
        if value then
            if savedShadow==nil then savedShadow=ctx.lighting.GlobalShadows end
            ctx.lighting.GlobalShadows=false
            for _,object in ipairs(ctx.scene:GetDescendants()) do enqueue(object) end
            for _,object in ipairs(ctx.lighting:GetDescendants()) do enqueue(object) end
            status.Text="Simplification des matériaux et effets…"
        else
            if savedShadow~=nil then ctx.lighting.GlobalShadows=savedShadow;savedShadow=nil end
            for object in pairs(records) do queue[#queue+1]=object end
            status.Text="Restauration des matériaux et effets…"
        end
        if #queue==0 then status.Text=enabled and "Mode actif · aucun objet à simplifier." or "Matériaux et effets restaurés." end
        toggle:SetAttribute("Selected",enabled);stateLabel.Text=enabled and "ON" or "OFF";stateLabel.TextColor3=enabled and C.accent or C.muted
    end
    local function step()
        if not alive or #queue==0 then return end
        local limit=math.min(#queue,cursor+199)
        while cursor<=limit do
            local object=queue[cursor];cursor+=1
            local ok=pcall(function() if enabled then apply(object) else restore(object) end end)
            if not ok then failed+=1 end
        end
        if cursor>#queue then
            queue={};cursor=1
            status.Text=enabled and ("Mode actif · "..changed.." objet(s) simplifié(s).") or "Matériaux et effets restaurés."
            if failed>0 then status.Text..=" "..failed.." objet(s) inchangé(s)." end
        end
    end
    Config.bind("graphics.low",function() return enabled end,setGraphics,105)
    connect(ctx.run.Heartbeat,step)
    connect(ctx.scene.DescendantAdded,function(object) if enabled then enqueue(object) end end)
    connect(ctx.lighting.DescendantAdded,function(object) if enabled then enqueue(object) end end)
    connect(ctx.lighting:GetPropertyChangedSignal("GlobalShadows"),function() if alive and enabled and ctx.lighting.GlobalShadows then ctx.lighting.GlobalShadows=false end end)
    Config.features[#Config.features+1]={"graphics.low","Low Graphics",false}

    local modal=make("Frame",ctx.gui,"OutfitPreviewModal",{Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(),BackgroundTransparency=.5,BorderSizePixel=0,ZIndex=280,Visible=false})
    local panel=make("Frame",modal,"OutfitPanel",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(430,470),BackgroundColor3=C.bg,BackgroundTransparency=.14,BorderSizePixel=0,ClipsDescendants=true,ZIndex=281})
    make("UICorner",panel,"Corner",{CornerRadius=UDim.new(0,8)})
    make("UIStroke",panel,"Border",{Color=C.text,Thickness=1,Transparency=.88})
    local fit=make("UIScale",panel,"Fit",{Scale=1})
    local title=text(panel,"Title","Tenue publique",15,UDim2.fromOffset(12,0),UDim2.new(1,-60,0,38));title.ZIndex=282
    local view=make("ViewportFrame",panel,"Avatar",{Position=UDim2.fromOffset(12,44),Size=UDim2.new(1,-24,0,258),BackgroundColor3=C.surface,BorderSizePixel=0,Ambient=Color3.fromRGB(200,200,200),LightColor=C.text,LightDirection=Vector3.new(-1,-1,-1),Active=true,ZIndex=282})
    make("UICorner",view,"Corner",{CornerRadius=UDim.new(0,6)})
    local world=make("WorldModel",view,"World",{})
    local camera=make("Camera",view,"Camera",{FieldOfView=35});view.CurrentCamera=camera
    local feedback=text(panel,"Feedback","Aperçu uniquement · glisser pour tourner · molette pour zoomer",10,UDim2.fromOffset(12,306),UDim2.new(1,-24,0,20),C.muted);feedback.ZIndex=282
    local codeScroll=make("ScrollingFrame",panel,"AssetList",{Position=UDim2.fromOffset(12,330),Size=UDim2.new(1,-24,0,82),BackgroundColor3=C.surface,BorderSizePixel=0,ClipsDescendants=true,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=2,ZIndex=282})
    local code=make("TextBox",codeScroll,"IDs",{Position=UDim2.fromOffset(8,6),Size=UDim2.new(1,-20,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,Text="",TextEditable=false,MultiLine=true,TextWrapped=true,ClearTextOnFocus=false,Font=Enum.Font.Code,TextSize=10,TextColor3=C.text,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,ZIndex=283})
    local revision,job,sourceModel,description,orbit=0,nil,nil,nil,nil
    local orbitConnections={}
    local copiedText=""
    local function cancelPreview()
        revision+=1
        if job then pcall(task.cancel,job);job=nil end
        for _,connection in ipairs(orbitConnections) do connection:Disconnect() end;table.clear(orbitConnections)
        if orbit then orbit.Stop();orbit=nil end
        if sourceModel then sourceModel:Destroy();sourceModel=nil end
        if description then description:Destroy();description=nil end
    end
    local function close() cancelPreview();modal.Visible=false end
    local closeButton=press(panel,"Close","×",UDim2.fromOffset(24,24),UDim2.new(1,-32,0,7),close);closeButton.TextSize=18;closeButton.ZIndex=284
    local function copy()
        if copiedText=="" then return false end
        if type(ctx.copy)=="function" then
            local ok=pcall(ctx.copy,copiedText)
            if ok then Config.notify("AssetIDs publics de la tenue copiés.","info");return true end
        end
        feedback.Text="Presse-papiers indisponible : sélectionne les IDs ci-dessous.";return false
    end
    local copyButton=press(panel,"CopyIDs","Copier les AssetIDs",UDim2.new(1,-24,0,32),UDim2.fromOffset(12,426),copy);copyButton.ZIndex=284;copyButton:SetAttribute("Disabled",true)
    local function exportAssets(desc,subject)
        local assetIDs,seen={},{}
        local function add(id,kind)
            id=tonumber(id)
            if id and id>0 and id==math.floor(id) and not seen[id] then seen[id]=true;assetIDs[#assetIDs+1]={id=id,kind=kind} end
        end
        local lines={"& HUB · Tenue publique de @"..subject.Name,"UserId: "..subject.UserId}
        for _,property in ipairs({"Shirt","Pants","Face","GraphicTShirt"}) do
            local value=tonumber(desc[property]) or 0
            lines[#lines+1]=property..": "..value
        end
        local ok,items=pcall(function() return desc:GetAccessories(true) end)
        if ok and type(items)=="table" then for _,accessory in ipairs(items) do add(accessory.AssetId,tostring(accessory.AccessoryType):gsub("Enum.AccessoryType%.","")) end end
        for _,property in ipairs({"HatAccessory","HairAccessory","FaceAccessory","NeckAccessory","ShouldersAccessory","FrontAccessory","BackAccessory","WaistAccessory","EyebrowAccessory","EyelashAccessory"}) do
            local valid,value=pcall(function() return desc[property] end)
            if valid and type(value)=="string" then for id in value:gmatch("%d+") do add(id,property) end end
        end
        table.sort(assetIDs,function(a,b) return a.id<b.id end)
        lines[#lines+1]="Accessories:"
        for _,accessory in ipairs(assetIDs) do lines[#lines+1]=accessory.kind..": "..accessory.id end
        return table.concat(lines,"\n")
    end
    local changedEvent=make("BindableEvent",modal,"PreviewCharacterChanged",{})
    local function open(subject)
        if not alive or not subject or subject.Parent~=ctx.players then return end
        cancelPreview();local token=revision
        copiedText="";code.Text="";feedback.Text="Chargement de la tenue publique…";title.Text="Tenue de @"..subject.Name
        copyButton:SetAttribute("Disabled",true);copyButton:SetAttribute("SolidAccent",false)
        fit.Scale=math.min(1,math.max(.25,(ctx.gui.AbsoluteSize.X-24)/430),math.max(.25,(ctx.gui.AbsoluteSize.Y-24)/470))
        modal.Visible=true
        job=task.defer(function()
            local success,result=pcall(function()
                local desc=ctx.players:GetHumanoidDescriptionFromUserIdAsync(subject.UserId)
                if not alive or revision~=token then desc:Destroy();return end
                description=desc;copiedText=exportAssets(desc,subject);code.Text=copiedText;codeScroll.CanvasPosition=Vector2.zero
                copyButton:SetAttribute("Disabled",false);copyButton:SetAttribute("SolidAccent",true)
                local copied=copy()
                local model=ctx.players:CreateHumanoidModelFromDescriptionAsync(desc,Enum.HumanoidRigType.R15)
                if not alive or revision~=token then model:Destroy();return end
                sourceModel=model
                orbit=ctx.orbit({viewport=view,world=world,camera=camera,player={Character=model,CharacterAdded=changedEvent.Event},gui=modal,input=ctx.input,run=ctx.run,normalize=Config.normalizePreviewAvatar,visible=function() return alive and modal.Visible end,
                    connect=function(signal,fn) local c=connect(signal,fn);orbitConnections[#orbitConnections+1]=c;return c end})
                feedback.Text=copied and "Aperçu uniquement · glisser pour tourner · molette pour zoomer" or "Aperçu prêt · sélectionne les AssetIDs pour les copier."
            end)
            if alive and revision==token then
                job=nil
                if not success then feedback.Text="Aperçu indisponible : "..tostring(result):sub(1,90) end
            end
        end)
    end
    local previousOpenSearch=Config.openSearch
    if type(previousOpenSearch)=="function" then Config.openSearch=function() if modal.Visible then close() end;previousOpenSearch() end end
    local previousSearch=Config.searchEntries
    Config.searchEntries=function()
        local result={}
        for _,entry in ipairs(previousSearch()) do if entry.row~=card then result[#result+1]=entry end end
        result[#result+1]={id="graphics.low",page="Utility",row=card,title="Boost FPS (Low Graphics)",search=Config.normalizeSearch("boost fps low graphics optimisation ombres textures particules matériaux"),reveal=function()
            ctx.openPage("Utility");task.defer(function() if alive then ctx.toolsList.CanvasPosition=Vector2.new(0,math.max(0,card.AbsolutePosition.Y-ctx.toolsList.AbsolutePosition.Y+ctx.toolsList.CanvasPosition.Y)) end end)
        end}
        local playerList=ctx.getPlayerList and ctx.getPlayerList() or ctx.playerList
        if playerList and playerList.Parent then
            for _,subject in ipairs(ctx.players:GetPlayers()) do
                local row=playerList:FindFirstChild("Player_"..subject.UserId)
                local button=row and row:FindFirstChild("Action_outfit",true)
                if button then result[#result+1]={id="outfit."..subject.UserId,page="Player",row=button,title="Tenue de @"..subject.Name,search=Config.normalizeSearch("tenue avatar accessoires vêtements vetements assetids copier "..subject.Name),reveal=function() ctx.openPage("Player");open(subject) end} end
            end
        end
        return result
    end
    local previousBlocked=Config.shortcutBlocked
    Config.shortcutBlocked=function() return modal.Visible or (previousBlocked and previousBlocked()) end
    local function stop()
        if not alive then return end
        cancelPreview();modal.Visible=false;alive=false
        for _,connection in ipairs(connections) do connection:Disconnect() end
        if savedShadow~=nil then ctx.lighting.GlobalShadows=savedShadow;savedShadow=nil end
        for object in pairs(records) do restore(object) end
        enabled=false;queue={};modal:Destroy();hidden:Destroy()
    end
    connect(ctx.gui.Destroying,stop)
    return {Stop=stop,Open=open,Close=close,ExportAssets=exportAssets,SetGraphics=setGraphics,Step=step,State=function() local count=0;for _ in pairs(records) do count+=1 end;return {enabled=enabled,stored=count,pending=math.max(0,#queue-cursor+1),previewVisible=modal.Visible,assetText=copiedText,model=sourceModel} end,Rows={boost=card},Modal=modal}
end

]=====],"@OutfitLowGraphics.lua"))()
        local additions=installPresentationExtras({Config=Config,C=C,gui=gui,make=make,text=text,press=press,connect=connect,input=UserInputService,run=RunService,scale=scale,
            lighting=game:GetService("Lighting"),scene=workspace,players=Players,toolsList=pages.Utility:FindFirstChildOfClass("ScrollingFrame"),getPlayerList=function() local surface=Config.playerCardsSurface;return surface and surface.list end,
            orbit=installOrbit,copy=type(setclipboard)=="function" and setclipboard or nil,openPage=function(name) selectTab(name,table.find(tabNames,name)) end})
        Config.outfitPreview=additions
        local cleanup=personalControls.cleanupTools
        personalControls.cleanupTools=function() additions.Stop();cleanup() end
    end

    do
        local installCameraAnimations=assert(loadstring([=====[
return function(ctx)
    local Config,C,make,text,press=ctx.Config,ctx.C,ctx.make,ctx.text,ctx.press
    local alive=true
    local connections,characterConnections={},{}
    local function connect(signal,fn) local c=ctx.connect(signal,fn);connections[#connections+1]=c;return c end
    -- Roblox's documented R15 animation packs. Default restores this character's IDs.
    local packs={
        Ninja={run=656118852,walk=656121766,jump=656117878,idle={656117400,656118341,886742569},fall=656115606,swim=656119721,swimidle=656121397,climb=656114359},
        Vampire={run=1083462077,walk=1083473930,jump=1083455352,idle={1083445855,1083450166,1088037547},fall=1083443587,swim=1083464683,swimidle=1083467779,climb=1083439238},
        Toy={run=782842708,walk=782843345,jump=782847020,idle={782841498,782845736,980952228},fall=782846423,swim=782844582,swimidle=782845186,climb=782843869},
        Levitation={run=616010382,walk=616013216,jump=616008936,idle={616006778,616008087,886862142},fall=616005863,swim=616011509,swimidle=616012453,climb=616003713},
        Zombie={run=616163682,walk=616168032,jump=616161997,idle={616158929,616160636,885545458},fall=616157476,swim=616165109,swimidle=616166655,climb=616156119},
        Astronaut={run=891636393,walk=891636393,jump=891627522,idle={891621366,891633237,1047759695},fall=891617961,swim=891639666,swimidle=891663592,climb=891609353},
        Stylish={run=616140816,walk=616146177,jump=616139451,idle={616136790,616138447,886888594},fall=616134815,swim=616143378,swimidle=616144772,climb=616133594},
    }
    local names={"Défaut","Ninja","Vampire","Toy","Levitation","Zombie","Astronaut","Stylish"}
    local chosen="Défaut"
    local character,animate,humanoid
    local originals={}
    local generation=0
    local zoom=false
    local originalMax
    local function row(name,title,order,category)
        local f=make("Frame",ctx.list,name,{Size=UDim2.new(1,-4,0,36),BackgroundColor3=C.surface,BackgroundTransparency=.03,BorderSizePixel=0,LayoutOrder=order,ClipsDescendants=true})
        make("UICorner",f,"Corner",{CornerRadius=UDim.new(0,6)})
        text(f,"Title",title,11,UDim2.fromOffset(10,0),UDim2.new(1,-148,1,0))
        if Config.registerPersonalRow then Config.registerPersonalRow(f,category) end
        return f
    end
    local packRow=row("R15AnimationPack","Pack d'animations (R15)",210,"Personnage")
    local selector=press(packRow,"SelectPack",chosen.." v",UDim2.fromOffset(124,26),UDim2.new(1,-130,0,5),nil);selector.TextSize=11
    local zoomRow=row("UnlimitedCameraZoom","Zoom illimité",211,"Camera")
    local toggle=press(zoomRow,"Toggle","OFF",UDim2.fromOffset(52,26),UDim2.new(1,-58,0,5),nil);toggle.TextSize=11
    local popup=make("Frame",ctx.gui,"AnimationPackDropdown",{Visible=false,Size=UDim2.fromOffset(240,264),BackgroundColor3=C.bg,BackgroundTransparency=.14,BorderSizePixel=0,ClipsDescendants=true,ZIndex=900})
    make("UICorner",popup,"Corner",{CornerRadius=UDim.new(0,8)})
    make("UIStroke",popup,"Outline",{Color=Color3.new(1,1,1),Transparency=.88,Thickness=1})
    make("UIPadding",popup,"Inset",{PaddingLeft=UDim.new(0,4),PaddingRight=UDim.new(0,4),PaddingTop=UDim.new(0,4),PaddingBottom=UDim.new(0,4)})
    make("UIListLayout",popup,"Flow",{Padding=UDim.new(0,0),SortOrder=Enum.SortOrder.LayoutOrder})
    local packButtons={}
    local function refreshTracks(ids)
        if not humanoid then return end
        local animator=humanoid:FindFirstChildOfClass("Animator")
        if animator then
            for _,track in ipairs(animator:GetPlayingAnimationTracks()) do
                if track.Animation and ids[track.Animation.AnimationId] then track:Stop(.12) end
            end
        end
        if animate and animate:IsA("LocalScript") and not animate.Disabled then
            animate.Disabled=true;animate.Disabled=false
        end
    end
    local function capture()
        if not animate then return end
        for _,object in ipairs(animate:GetDescendants()) do
            if object:IsA("Animation") and originals[object]==nil then originals[object]=object.AnimationId end
        end
    end
    local function restore()
        local ids={}
        for object,id in pairs(originals) do
            if object.Parent then ids[object.AnimationId]=true;object.AnimationId=id end
        end
        refreshTracks(ids)
    end
    local function apply()
        if not alive or not animate or not animate.Parent or not humanoid then return end
        capture()
        if chosen=="Défaut" then restore();return end
        if humanoid.RigType~=Enum.HumanoidRigType.R15 then
            if Config.notify then Config.notify("Les packs d'animations nécessitent un avatar R15.","info") end
            return
        end
        local ids={}
        for group,value in pairs(packs[chosen]) do
            local folder=animate:FindFirstChild(group)
            if folder then
                local animations={}
                for _,object in ipairs(folder:GetDescendants()) do if object:IsA("Animation") then animations[#animations+1]=object end end
                table.sort(animations,function(a,b) return a.Name<b.Name end)
                for index,animation in ipairs(animations) do
                    ids[animation.AnimationId]=true
                    local id=type(value)=="table" and value[math.min(index,#value)] or value
                    animation.AnimationId="rbxassetid://"..id
                end
            end
        end
        refreshTracks(ids)
    end
    local function choose(name)
        assert(name=="Défaut" or packs[name],"Pack d'animations inconnu.")
        chosen=name;selector.Text=name.." v";popup.Visible=false
        for key,b in pairs(packButtons) do b:SetAttribute("Selected",key==name) end
        apply()
    end
    local function attach(nextCharacter)
        generation+=1;local token=generation
        for _,connection in ipairs(characterConnections) do connection:Disconnect() end
        characterConnections={};character=nextCharacter;animate=nil;humanoid=nil;originals={}
        if not nextCharacter then return end
        task.defer(function()
            local nextHumanoid=nextCharacter:FindFirstChildOfClass("Humanoid") or nextCharacter:WaitForChild("Humanoid",8)
            local nextAnimate=nextCharacter:FindFirstChild("Animate") or nextCharacter:WaitForChild("Animate",8)
            if not alive or token~=generation or not nextHumanoid or not nextAnimate then return end
            humanoid,animate=nextHumanoid,nextAnimate;capture()
            if chosen~="Défaut" then apply() end
            local pending=false
            characterConnections[#characterConnections+1]=animate.DescendantAdded:Connect(function(object)
                if not object:IsA("Animation") or pending then return end
                pending=true
                task.defer(function() pending=false;if alive and token==generation then apply() end end)
            end)
        end)
    end
    local function setZoom(value)
        value=Config.boolean(value)
        if value and not zoom then originalMax=ctx.player.CameraMaxZoomDistance end
        zoom=value;toggle.Text=value and "ON" or "OFF";toggle:SetAttribute("Checked",value)
        if zoom then ctx.player.CameraMaxZoomDistance=100000
        elseif originalMax~=nil then ctx.player.CameraMaxZoomDistance=originalMax;originalMax=nil end
    end
    for i,name in ipairs(names) do
        local b=press(popup,"Pack_"..i,name,UDim2.new(1,0,0,32),UDim2.new(),function() choose(name) end)
        b.LayoutOrder=i;b.ZIndex=901;b.TextSize=12;b:SetAttribute("Selected",name==chosen);packButtons[name]=b
    end
    connect(selector.Activated,function()
        local origin=ctx.gui.AbsolutePosition
        local position=selector.AbsolutePosition-origin
        local view=ctx.gui.AbsoluteSize
        popup.Position=UDim2.fromOffset(math.clamp(position.X+selector.AbsoluteSize.X-240,4,math.max(4,view.X-244)),math.clamp(position.Y+selector.AbsoluteSize.Y+4,4,math.max(4,view.Y-268)))
        popup.Visible=not popup.Visible
    end)
    connect(toggle.Activated,function() setZoom(not zoom) end)
    connect(ctx.input.InputBegan,function(event)
        if not popup.Visible then return end
        if event.KeyCode==Enum.KeyCode.Escape then popup.Visible=false
        elseif event.UserInputType==Enum.UserInputType.MouseButton1 or event.UserInputType==Enum.UserInputType.Touch then
            local p=event.Position;local a,b=popup.AbsolutePosition,popup.AbsoluteSize;local x,y=selector.AbsolutePosition,selector.AbsoluteSize
            if not (p.X>=a.X and p.X<=a.X+b.X and p.Y>=a.Y and p.Y<=a.Y+b.Y) and not (p.X>=x.X and p.X<=x.X+y.X and p.Y>=x.Y and p.Y<=x.Y+y.Y) then popup.Visible=false end
        end
    end)
    connect(ctx.run.RenderStepped,function()
        if zoom and ctx.player.CameraMaxZoomDistance~=100000 then ctx.player.CameraMaxZoomDistance=100000 end
        if popup.Visible and (not ctx.main.Visible or not packRow.Visible or not ctx.list.Parent.Visible) then popup.Visible=false end
    end)
    connect(ctx.player.CharacterAdded,attach)
    attach(ctx.player.Character)
    Config.bind("personal.animationPack",function() return chosen end,choose,35)
    Config.bind("personal.unlimitedZoom",function() return zoom end,setZoom,35)
    if Config.features then
        Config.features[#Config.features+1]={"personal.animationPack","Animations R15","Défaut"}
        Config.features[#Config.features+1]={"personal.unlimitedZoom","Zoom illimité",false}
    end
    local previousSearch=Config.searchEntries
    Config.searchEntries=function()
        local result=previousSearch()
        for i,spec in ipairs({{packRow,"Pack d'animations R15","Personnage","ninja vampire toy levitation zombie astronaut stylish défaut animations"},{zoomRow,"Zoom caméra illimité","Camera","zoom camera distance 100000"}}) do
            if spec[1].Parent then result[#result+1]={id="personal.cosmetic."..i,row=spec[1],page="Main",title=spec[2],search=Config.normalizeSearch(spec[2].." "..spec[4]),reveal=function()
                ctx.openPage("Main");if Config.setPersonalSection then Config.setPersonalSection(spec[3]) elseif Config.showAllPersonal then Config.showAllPersonal() end
                ctx.list.CanvasPosition=Vector2.new(0,math.max(0,spec[1].AbsolutePosition.Y-ctx.list.AbsolutePosition.Y+ctx.list.CanvasPosition.Y-4))
            end} end
        end
        return result
    end
    local previousSearchOpen=Config.openSearch
    Config.openSearch=function(...) popup.Visible=false;return previousSearchOpen(...) end
    local function stop()
        if not alive then return end
        setZoom(false);restore();alive=false;generation+=1
        for _,connection in ipairs(connections) do connection:Disconnect() end
        for _,connection in ipairs(characterConnections) do connection:Disconnect() end
        popup:Destroy()
    end
    connect(ctx.gui.Destroying,stop)
    return {Stop=stop,Choose=choose,SetZoom=setZoom,Popup=popup,Rows={pack=packRow,zoom=zoomRow},Packs=packs,State=function() return {pack=chosen,zoom=zoom,originalMax=originalMax,character=character} end}
end

]=====],"@CameraAnimations.lua"))()
        local additions=installCameraAnimations({Config=Config,C=C,gui=gui,main=main,make=make,text=text,press=press,connect=connect,
            input=UserInputService,run=RunService,player=player,list=pages.Main:FindFirstChildOfClass("ScrollingFrame"),
            openPage=function(name) selectTab(name,table.find(tabNames,name)) end})
        Config.cameraAnimations=additions
        local cleanup=personalControls.cleanupTools
        personalControls.cleanupTools=function() additions.Stop();cleanup() end
    end

    -- Local Orbit and X-Ray controls, independent of the experience creator.
    if Config.canInspectExperience() then
        local inspectionRoot,inspectionList=newPage("StudioInspection")
        Config.extensionViews=Config.extensionViews or {};Config.extensionViews.Inspection=inspectionRoot
        local installInspection=assert(loadstring([=====[
-- Local Orbit and X-Ray controls for the active client.
local Run=game:GetService("RunService")
return function(ctx)
    if type(ctx.canInspect)~="function" or not ctx.canInspect() then return nil end
    local Config,C,make,text,press=ctx.Config,ctx.C,ctx.make,ctx.text,ctx.press
    local alive=true
    local connections={}
    local function connect(signal,fn) local c=ctx.connect(signal,fn);connections[#connections+1]=c;return c end
    local target,orbitState
    local radius,speed,angle=8,3,0
    local xray,opacity=false,.65
    local records,queued={},{}
    local queue,cursor={},1
    local buttons={}
    local function notify(message) if Config.notify then Config.notify(message,"info") end end
    local function card(parent,name,height,order)
        local f=make("Frame",parent,name,{Size=UDim2.new(1,-4,0,height),LayoutOrder=order or 0,BackgroundColor3=C.surface,BackgroundTransparency=.03,BorderSizePixel=0,ClipsDescendants=true})
        make("UICorner",f,"Corner",{CornerRadius=UDim.new(0,6)});return f
    end
    local function slider(parent,name,title,low,high,initial,order,change,unit)
        local row=card(parent,name,64,order);row:SetAttribute("SliderRow",true);row:SetAttribute("DenseCard",true)
        text(row,"Title",title,11,UDim2.fromOffset(14,7),UDim2.new(1,-88,0,20))
        local value=text(row,"Value","",11,UDim2.new(1,-70,0,7),UDim2.fromOffset(56,20),C.muted);value.TextXAlignment=Enum.TextXAlignment.Right;value:SetAttribute("UserText",true)
        local hit=make("TextButton",row,"SliderInput",{Text="",Position=UDim2.fromOffset(14,29),Size=UDim2.new(1,-28,0,28),BackgroundTransparency=1,BorderSizePixel=0,AutoButtonColor=false})
        local rail=make("Frame",hit,"Track",{Size=UDim2.new(1,0,0,6),Position=UDim2.new(0,0,.5,-3),BackgroundColor3=Color3.fromRGB(40,40,45),BorderSizePixel=0,ClipsDescendants=false})
        rail:SetAttribute("SliderTrack",true);make("UICorner",rail,"Corner",{CornerRadius=UDim.new(0,3)})
        local fill=make("Frame",rail,"Fill",{Size=UDim2.fromScale(0,1),BackgroundColor3=C.accent,BorderSizePixel=0});make("UICorner",fill,"Corner",{CornerRadius=UDim.new(0,3)})
        local knob=make("Frame",rail,"SliderKnob",{Size=UDim2.fromOffset(14,14),AnchorPoint=Vector2.new(.5,.5),BackgroundColor3=Color3.new(1,1,1),BorderSizePixel=0});make("UICorner",knob,"Corner",{CornerRadius=UDim.new(0,7)})
        local pointer,scroll,wasScrolling
        local function finish() pointer=nil;if scroll and scroll.Parent then scroll.ScrollingEnabled=wasScrolling end;scroll=nil end
        local function set(v)
            v=math.clamp(math.round(Config.number(v,low,high)*100)/100,low,high)
            local ratio=(v-low)/(high-low);fill.Size=UDim2.fromScale(ratio,1);knob.Position=UDim2.fromScale(ratio,.5)
            value.Text=string.format("%.2f",v)..(unit or "");change(v);return v
        end
        local function move(event) if hit.AbsoluteSize.X>0 then set(low+(high-low)*math.clamp((event.Position.X-hit.AbsolutePosition.X)/hit.AbsoluteSize.X,0,1)) end end
        connect(hit.InputBegan,function(event)
            if event.UserInputType~=Enum.UserInputType.MouseButton1 and event.UserInputType~=Enum.UserInputType.Touch then return end
            finish();pointer=event
            local ancestor=row.Parent
            while ancestor and ancestor~=ctx.gui do if ancestor:IsA("ScrollingFrame") then scroll=ancestor;wasScrolling=scroll.ScrollingEnabled;scroll.ScrollingEnabled=false;break end;ancestor=ancestor.Parent end
            move(event)
        end)
        connect(ctx.input.InputChanged,function(event) if pointer and (event==pointer or event.UserInputType==Enum.UserInputType.MouseMovement) then move(event) end end)
        connect(ctx.input.InputEnded,function(event) if event==pointer then finish() end end)
        connect(ctx.input.WindowFocusReleased,finish)
        connect(row.Destroying,finish)
        set(initial);return row,set
    end
    local bar=card(ctx.playerList,"StudioOrbitControls",92,-20);bar.Visible=false;bar:SetAttribute("DenseCard",true)
    local orbitTitle=text(bar,"Title","ORBIT",10,UDim2.fromOffset(10,0),UDim2.new(1,-90,0,22),C.muted);orbitTitle:SetAttribute("UserText",true)
    local stopButton=press(bar,"Stop","Arrêter",UDim2.fromOffset(60,22),UDim2.new(1,-68,0,0),nil);stopButton.TextSize=10
    local radiusRow,setRadius=slider(bar,"OrbitRadius","Rayon",3,25,8,1,function(v) radius=v end," st")
    radiusRow.Size=UDim2.new(.5,-8,0,64);radiusRow.Position=UDim2.fromOffset(4,24)
    local speedRow,setSpeed=slider(bar,"OrbitSpeed","Vitesse",1,10,3,2,function(v) speed=v end)
    speedRow.Size=UDim2.new(.5,-8,0,64);speedRow.Position=UDim2.new(.5,4,0,24)
    local heading=text(ctx.visualList,"InspectionHeading","INSPECTION DE MAP (X-RAY)",10,UDim2.new(),UDim2.new(1,-4,0,24),C.muted);heading.LayoutOrder=1
    local toggleRow=card(ctx.visualList,"StudioXRay",36,2)
    local toggle=press(toggleRow,"Toggle","",UDim2.fromScale(1,1),UDim2.new(),nil)
    text(toggle,"Caption","Transparence des murs (X-Ray)",11,UDim2.fromOffset(10,0),UDim2.new(1,-68,1,0))
    local state=text(toggle,"State","OFF",10,UDim2.new(1,-48,0,0),UDim2.fromOffset(38,36),C.muted)
    local opacityRow,setOpacity
    local function excluded(part)
        if not part:IsA("BasePart") or part:IsA("Terrain") or not part:IsDescendantOf(ctx.scene) then return true end
        local ancestor=part.Parent
        while ancestor and ancestor~=ctx.scene do
            if ancestor:IsA("Model") and ancestor:FindFirstChildOfClass("Humanoid") then return true end
            ancestor=ancestor.Parent
        end
        return false
    end
    local function restore(part)
        local record=records[part];if not record then return end
        records[part]=nil
        if record.connection then record.connection:Disconnect() end
        pcall(function() part.LocalTransparencyModifier=record.original end)
    end
    local function enqueue(part)
        if part:IsA("BasePart") and not part:IsA("Terrain") and not queued[part] then queue[#queue+1]=part;queued[part]=true end
    end
    local function apply(part)
        if excluded(part) then restore(part);return end
        if not records[part] then
            local record={original=part.LocalTransparencyModifier};records[part]=record
            record.connection=part.AncestryChanged:Connect(function() if not alive or not xray or excluded(part) then restore(part) end end)
        end
        part.LocalTransparencyModifier=opacity
    end
    local function setXray(value)
        if not alive then return end
        value=Config.boolean(value);if value==xray then return end
        xray=value;queue={};queued={};cursor=1
        toggle:SetAttribute("Checked",xray);state.Text=xray and "ON" or "OFF"
        if xray then for _,object in ipairs(ctx.scene:GetDescendants()) do enqueue(object) end
        else local parts={};for part in pairs(records) do parts[#parts+1]=part end;for _,part in ipairs(parts) do restore(part) end end
    end
    opacityRow,setOpacity=slider(ctx.visualList,"StudioWallOpacity","Opacité des murs",.1,.9,.65,3,function(v)
        opacity=v;if xray then for part in pairs(records) do enqueue(part) end end
    end)
    text(ctx.visualList,"StudioNote","Effets locaux : objets charges uniquement ; mouvements soumis au serveur.",10,UDim2.new(),UDim2.new(1,-4,0,36),C.muted).LayoutOrder=4
    local function paintButtons()
        for row,entry in pairs(buttons) do if row.Parent then
            local on=entry.player==target;entry.button:SetAttribute("Checked",on);entry.caption.TextColor3=on and C.accent or C.muted;entry.icon.ImageColor3=on and C.accent or C.muted
        end end
    end
    local function stopOrbit()
        target=nil
        if orbitState then
            if orbitState.humanoid.Parent then orbitState.humanoid.AutoRotate=orbitState.autoRotate end
            if orbitState.root.Parent then orbitState.root.AssemblyLinearVelocity=Vector3.zero;orbitState.root.AssemblyAngularVelocity=Vector3.zero end
        end
        orbitState=nil;bar.Visible=false;paintButtons()
    end
    local function orbit(subject)
        if not alive then return false end
        if target==subject then stopOrbit();return false end
        stopOrbit()
        if not subject or subject==ctx.player or subject.Parent~=ctx.players then return false end
        local own,other=ctx.player.Character,subject.Character
        local root=own and own:FindFirstChild("HumanoidRootPart")
        local humanoid=own and own:FindFirstChildOfClass("Humanoid")
        local targetRoot=other and other:FindFirstChild("HumanoidRootPart")
        local targetHumanoid=other and other:FindFirstChildOfClass("Humanoid")
        if not root or not humanoid or humanoid.Health<=0 or not targetRoot or (targetHumanoid and targetHumanoid.Health<=0) then notify("Personnage indisponible pour l'inspection Orbit.");return false end
        if ctx.beforeOrbit then ctx.beforeOrbit() end
        local delta=root.Position-targetRoot.Position;angle=math.atan2(delta.Z,delta.X)
        orbitState={character=own,targetCharacter=other,root=root,targetRoot=targetRoot,humanoid=humanoid,targetHumanoid=targetHumanoid,autoRotate=humanoid.AutoRotate}
        humanoid.AutoRotate=false;target=subject;bar.Visible=true;orbitTitle.Text="ORBIT / @"..subject.Name;paintButtons();return true
    end
    local function attachRow(row)
        if not row:IsA("Frame") or buttons[row] then return end
        local id=tonumber(row.Name:match("^Player_(%d+)$"));local quick=row:FindFirstChild("QuickActions")
        local subject=id and ctx.players:GetPlayerByUserId(id)
        if not quick or not subject or subject==ctx.player then return end
        local poses=quick:FindFirstChild("Action_poses");if poses then poses.Visible=false end
        local button=press(quick,"Action_orbit","",UDim2.fromOffset(0,28),UDim2.new(),function() orbit(subject) end)
        button.LayoutOrder=4;button:SetAttribute("SubCard",true);button:SetAttribute("ActionLabel","Orbit");button:SetAttribute("Tooltip","Inspection circulaire")
        local icon=make("ImageLabel",button,"Glyph",{Image="rbxassetid://10723346959",Size=UDim2.fromOffset(14,14),AnchorPoint=Vector2.new(0,.5),Position=UDim2.new(0,6,.5,0),BackgroundTransparency=1,ImageColor3=C.muted})
        local caption=text(button,"Label_orbit","Orbit",9,UDim2.fromOffset(23,0),UDim2.new(1,-26,1,0),C.muted)
        buttons[row]={player=subject,button=button,caption=caption,icon=icon}
        for _,object in ipairs(row:GetDescendants()) do
            if object:IsA("TextButton") and (object.Name=="Action_follow" or object.Name=="Action_teleport" or object.Name=="Action_spectate" or object.Name:match("^Pose_")) then connect(object.Activated,stopOrbit) end
        end
        connect(row.Destroying,function() buttons[row]=nil end)
        paintButtons()
    end
    for _,row in ipairs(ctx.playerList:GetChildren()) do attachRow(row) end
    local pendingRows,rowsQueued={},false
    connect(ctx.playerList.DescendantAdded,function(object)
        local row=object
        while row.Parent and row.Parent~=ctx.playerList do row=row.Parent end
        if row.Parent~=ctx.playerList then return end
        pendingRows[row]=true;if rowsQueued then return end;rowsQueued=true
        task.defer(function() rowsQueued=false;if not alive then return end;local batch=pendingRows;pendingRows={};for item in pairs(batch) do if item.Parent then attachRow(item) end end end)
    end)
    connect(stopButton.Activated,stopOrbit)
    connect(toggle.Activated,function() setXray(not xray) end)
    connect(ctx.players.PlayerRemoving,function(subject) if subject==target then stopOrbit() end end)
    connect(ctx.player.CharacterRemoving,stopOrbit)
    connect(ctx.scene.DescendantAdded,function(object)
        if not xray then return end
        if object:IsA("Humanoid") then
            local model=object:FindFirstAncestorOfClass("Model")
            if model then for _,part in ipairs(model:GetDescendants()) do if records[part] then restore(part) end end end
        else enqueue(object) end
    end)
    connect(ctx.scene.DescendantRemoving,function(object) if records[object] then restore(object) end end)
    local function step(dt)
        if not alive then return end
        if target and orbitState then
            local o=orbitState
            if target.Parent~=ctx.players or ctx.player.Character~=o.character or target.Character~=o.targetCharacter or not o.root.Parent or not o.targetRoot.Parent or o.humanoid.Health<=0 or (o.targetHumanoid and o.targetHumanoid.Health<=0) then stopOrbit()
            else
                angle=(angle+speed*math.clamp(dt,0,.1))%(2*math.pi)
                local center=o.targetRoot.Position
                o.root.CFrame=CFrame.new(center+Vector3.new(math.cos(angle)*radius,0,math.sin(angle)*radius),center)
                o.root.AssemblyLinearVelocity=Vector3.zero;o.root.AssemblyAngularVelocity=Vector3.zero
            end
        end
        if xray then
            local last=math.min(#queue,cursor+199)
            while cursor<=last do local part=queue[cursor];cursor+=1;queued[part]=nil;pcall(apply,part) end
            if cursor>#queue then queue={};cursor=1 end
        end
    end
    connect(Run.Heartbeat,step)
    Config.bind("studio.orbit.radius",function() return radius end,setRadius)
    Config.bind("studio.orbit.speed",function() return speed end,setSpeed)
    Config.bind("studio.xray.opacity",function() return opacity end,setOpacity)
    Config.bind("studio.xray.enabled",function() return xray end,setXray,90)
    Config.features[#Config.features+1]={"studio.xray.enabled","Inspection X-Ray",false}
    local previousDisable=Config.disableAll
    Config.disableAll=function(...) stopOrbit();setXray(false);if previousDisable then return previousDisable(...) end end
    local previousSearch=Config.searchEntries
    local function reveal(page,row)
        ctx.openPage(page)
        task.defer(function()
            if not alive or not row.Parent then return end
            local list=page=="Player" and ctx.playerList or ctx.visualList
            local scale=math.max(.001,ctx.scale.Scale)
            list.CanvasPosition=Vector2.new(0,math.max(0,list.CanvasPosition.Y+(row.AbsolutePosition.Y-list.AbsolutePosition.Y)/scale-4))
        end)
    end
    Config.searchEntries=function()
        local result=previousSearch()
        if not alive then return result end
        for row,entry in pairs(buttons) do if row.Parent then
            local subject=entry.player
            result[#result+1]={id="studio.orbit."..subject.UserId,row=entry.button,page="Player",title="Orbit / @"..subject.Name,search=Config.normalizeSearch("orbit inspection circulaire rayon vitesse "..subject.Name),reveal=function() reveal("Player",row);orbit(subject) end}
        end end
        for i,spec in ipairs({{radiusRow,"Rayon Orbit","Player","orbit rayon studs"},{speedRow,"Vitesse Orbit","Player","orbit vitesse rotation"},{toggleRow,"Transparence des murs (X-Ray)","Inspection","xray x-ray inspection map murs"},{opacityRow,"Opacité des murs","Inspection","xray transparence opacite murs"}}) do
            result[#result+1]={id="studio.inspection."..i,row=spec[1],page=spec[3],title=spec[2],search=Config.normalizeSearch(spec[2].." "..spec[4]),reveal=function()
                if spec[3]=="Player" and not target then ctx.openPage("Player");notify("Choisis Orbit sur une carte joueur pour afficher ses réglages.") else reveal(spec[3],spec[1]) end
            end}
        end
        return result
    end
    local function stop()
        if not alive then return end
        stopOrbit();setXray(false);alive=false;table.clear(pendingRows)
        for _,connection in ipairs(connections) do connection:Disconnect() end
        for row,entry in pairs(buttons) do
            if row.Parent then
                local quick=row:FindFirstChild("QuickActions");local poses=quick and quick:FindFirstChild("Action_poses")
                if poses then poses.Visible=true end
                entry.button:Destroy()
            end
        end
        table.clear(buttons);bar:Destroy()
    end
    connect(ctx.gui.Destroying,stop)
    return {Stop=stop,Orbit=orbit,StopOrbit=stopOrbit,SetXray=setXray,SetOpacity=setOpacity,SetRadius=setRadius,SetSpeed=setSpeed,Step=step,Rows={bar=bar,radius=radiusRow,speed=speedRow,xray=toggleRow,opacity=opacityRow},State=function()
        local count=0;for _ in pairs(records) do count+=1 end
        return {target=target,radius=radius,speed=speed,xray=xray,opacity=opacity,saved=count,pending=math.max(0,#queue-cursor+1)}
    end}
end

]=====],"@StudioInspection.lua"))()
        local surface=Config.playerCardsSurface
        local inspection=installInspection({Config=Config,C=C,gui=gui,make=make,text=text,press=press,connect=connect,input=UserInputService,scale=scale,canInspect=Config.canInspectExperience,
            scene=workspace,player=player,players=Players,playerList=surface.list,visualList=inspectionList,
            beforeOrbit=function() if personalControls.stopMovement then personalControls.stopMovement() end;if surface.stopActions then surface.stopActions() end end,
            openPage=function(name) selectTab(name,table.find(tabNames,name)) end})
        Config.studioInspection=inspection
        Config.runtimeInspection=inspection
        local selectBeforeInspection=selectTab
        selectTab=function(name,index)
            selectBeforeInspection(name=="Inspection" and "ESP" or name,index)
            if name=="Inspection" then
                View.page="Inspection";View.last.ESP="Inspection";pages.ESP.Visible=false
                for key,root in pairs(Config.extensionViews) do root.Visible=key=="Inspection" end
                Config.shellToggle(true);refreshInterfaceLayout()
            end
        end
        local cleanup=personalControls.cleanupTools
        personalControls.cleanupTools=function() if inspection then inspection.Stop() end;cleanup() end
    end

    -- UnifiedMenuStyleInstaller
    do
        local installStyle=assert(loadstring([=====[
-- Compact presentation for the panel, navigation and dynamic controls.
return function(ctx)
    local C,Config=ctx.C,ctx.Config
    local main,dock,island,overlay,retired=ctx.main,ctx.dock,ctx.island,ctx.overlay,ctx.retired
    local make,connect,tween=ctx.make,ctx.connect,ctx.tween
    local styled=setmetatable({},{__mode="k"})
    local shells=setmetatable({},{__mode="k"})
    local dead=false
    local preview=ctx.gui:FindFirstChild("HubScriptPreview")
    local backdrop
    local function owned(o)
        if o:IsDescendantOf(retired) then return false end
        return o==main or o==dock or o==island or o==overlay or o:IsDescendantOf(main) or o:IsDescendantOf(dock) or o:IsDescendantOf(island) or o:IsDescendantOf(overlay) or (preview and (o==preview or o:IsDescendantOf(preview)))
    end
    local function isShell(o)
        return o==main or o==dock or o==island or (o and o.Name=="PreviewPanel") or (o and o.Name=="Window" and o.Parent==overlay)
    end
    local function outline(o)
        local edge=o:FindFirstChildOfClass("UIStroke") or make("UIStroke",o,"SurfaceOutline",{})
        edge.Enabled=true;edge.Color=C.line;edge.Transparency=0;edge.Thickness=1;edge.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
        local gradient=edge:FindFirstChildOfClass("UIGradient")
        if gradient then gradient.Color=ColorSequence.new(Color3.new(1,1,1)) end
    end
    local function paintOpacity()
        local binding=Config.bindings["interface.opacity"]
        local alpha=1-(binding and binding.get() or 90)/100
        main.BackgroundColor3=C.bg;main.BackgroundTransparency=alpha
        if main:IsA("CanvasGroup") then main.GroupColor3=Color3.new(1,1,1) end
        if backdrop then backdrop.BackgroundTransparency=1 end
        for shell in pairs(shells) do if shell.Parent then
            if shell~=main then shell.BackgroundColor3=C.bg;shell.BackgroundTransparency=alpha end
            outline(shell)
        end end
    end
    local grids=setmetatable({},{__mode="k"})
    local fitQueued=false
    local queuePanelFit
    local function iconTint(root)
        for _,part in ipairs(root:GetDescendants()) do
            if part:IsA("ImageLabel") then part.ImageColor3=C.accent
            elseif part:IsA("Frame") then part.BackgroundColor3=C.accent end
        end
    end
    local function featureGrid(list)
        if grids[list] then return grids[list] end
        local grid=make("Frame",list,"FeaturedGrid",{Size=UDim2.new(1,-2,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,BorderSizePixel=0,LayoutOrder=1})
        make("UIGridLayout",grid,"Flow",{CellSize=UDim2.new(.5,-4,0,58),CellPadding=UDim2.fromOffset(8,8),FillDirectionMaxCells=2,SortOrder=Enum.SortOrder.LayoutOrder})
        local function refresh()
            local count=0
            for _,child in ipairs(grid:GetChildren()) do if child:IsA("GuiObject") and child.Visible then count+=1 end end
            grid.Visible=count>0
            if queuePanelFit then queuePanelFit() end
        end
        connect(grid.ChildAdded,function(child)
            if child:IsA("GuiObject") then connect(child:GetPropertyChangedSignal("Visible"),refresh) end
            refresh()
        end)
        connect(grid.ChildRemoved,refresh)
        grids[list]=grid
        return grid
    end
    local function compactUtility(row)
        row.Parent=featureGrid(ctx.utility);row.Size=UDim2.new(1,0,0,58);row.BackgroundColor3=C.surface
        row:SetAttribute("DenseCard",true)
        local caption=row:FindFirstChildOfClass("TextLabel")
        if caption then caption.Position=UDim2.fromOffset(10,33);caption.Size=UDim2.new(1,-20,0,18);caption.TextSize=11 end
        local toggle=row:FindFirstChildOfClass("TextButton")
        if toggle then toggle.AnchorPoint=Vector2.new(1,0);toggle.Position=UDim2.new(1,-8,0,7) end
        if row.Name=="BoostFPS" and toggle then
            toggle.Size=UDim2.fromScale(1,1);toggle.AnchorPoint=Vector2.zero;toggle.Position=UDim2.new()
            local title=toggle:FindFirstChild("Title")
            if title then title.Position=UDim2.fromOffset(10,33);title.Size=UDim2.new(1,-20,0,18);title.TextSize=11 end
            local status=toggle:FindFirstChild("Status");if status then status.Visible=false end
            local state=toggle:FindFirstChild("State");if state then state.Visible=false end
        end
        if not row:FindFirstChild("DenseIcon") then iconTint(ctx.icon(row,"DenseIcon","grid",UDim2.fromOffset(10,8))) end
    end
    local function compactGameCard(row)
        local compatible=row:GetAttribute("Compatible")==true
        row.Size=UDim2.new(1,-2,0,172);row.BackgroundColor3=C.surface;row.BackgroundTransparency=.03
        row:SetAttribute("RichCard",true)
        local gradient=row:FindFirstChild("FeaturedGradient");if gradient then gradient:Destroy() end
        for _,name in ipairs({"Recommendation","Footer","DenseIcon"}) do local item=row:FindFirstChild(name);if item then item.Visible=false end end
        local badge=row:FindFirstChild("CompatibilityBadge")
        if badge then
            badge.Visible=true;badge.Position=UDim2.fromOffset(12,10);badge.Size=UDim2.fromOffset(108,20)
            badge.BackgroundColor3=compatible and C.accent or C.hover
            badge.Label.Text=compatible and "POUR CE JEU" or "AUTRE JEU";badge.Label.TextColor3=compatible and C.bg or C.muted
        end
        local title=row:FindFirstChild("Title")
        if title then
            title.Visible=true;title.Position=UDim2.fromOffset(12,38);title.Size=UDim2.new(1,-108,0,34)
            title.TextSize=14;title.Font=Enum.Font.GothamBold;title.TextWrapped=true;title.TextYAlignment=Enum.TextYAlignment.Top
        end
        local description=row:FindFirstChild("Description")
        if description then
            description.Visible=true;description.Position=UDim2.fromOffset(12,78);description.Size=UDim2.new(1,-108,0,34)
            description.TextSize=11;description.TextWrapped=true;description.TextYAlignment=Enum.TextYAlignment.Top
        end
        local image=row:FindFirstChild("GameIcon")
        if image then
            image.Visible=true;image.Position=UDim2.new(1,-80,0,40);image.Size=UDim2.fromOffset(68,68)
            local radius=image:FindFirstChildOfClass("UICorner") or make("UICorner",image,"Corner",{})
            radius.CornerRadius=UDim.new(0,8)
        end
        local action=row:FindFirstChild("RunScript")
        if action then
            action:SetAttribute("ChromeItem",false);action:SetAttribute("SolidAccent",compatible);action:SetAttribute("Disabled",not compatible);action.TextTransparency=0;action.BackgroundTransparency=0
            action.Position=UDim2.new(0,12,1,-46);action.Size=UDim2.new(1,-24,0,34)
            action.BackgroundColor3=compatible and C.accent or C.hover;action.TextColor3=compatible and C.bg or C.muted
            action.Active=compatible;action.Selectable=compatible;action.TextSize=11
        end
    end
    local function compactOnlineCard(row)
        row.Size=UDim2.new(1,-2,0,92);row.AutomaticSize=Enum.AutomaticSize.Y;row.BackgroundColor3=C.surface;row.BackgroundTransparency=.03
        local banner=row:FindFirstChild("Banner")
        if banner then
            banner.Position=UDim2.new();banner.Size=UDim2.new(1,-98,0,0);banner.AutomaticSize=Enum.AutomaticSize.Y;banner.BackgroundTransparency=1;banner.ClipsDescendants=true
            make("UIPadding",banner,"RichInset",{PaddingBottom=UDim.new(0,12)})
            local details=make("Frame",banner,"Details",{Position=UDim2.fromOffset(84,10),Size=UDim2.new(1,-94,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,BorderSizePixel=0,ClipsDescendants=true})
            make("UIListLayout",details,"Flow",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
            for _,name in ipairs({"Shade","Verified","KeySystem","Views"}) do local child=banner:FindFirstChild(name);if child then child.Visible=false end end
            local thumbnail=banner:FindFirstChild("Thumbnail")
            if thumbnail then
                thumbnail.Position=UDim2.fromOffset(10,14);thumbnail.Size=UDim2.fromOffset(64,64);thumbnail.ScaleType=Enum.ScaleType.Crop
                local radius=thumbnail:FindFirstChildOfClass("UICorner") or make("UICorner",thumbnail,"Corner",{})
                radius.CornerRadius=UDim.new(0,8)
            end
            local fallback=banner:FindFirstChild("Fallback")
            if fallback then fallback.Position=UDim2.fromOffset(10,14);fallback.Size=UDim2.fromOffset(64,64);fallback.TextSize=14;fallback.ZIndex=1 end
            local title=banner:FindFirstChild("Title")
            if title then title.Parent=details;title.Position=UDim2.new();title.Size=UDim2.new(1,0,0,0);title.AutomaticSize=Enum.AutomaticSize.Y;title.LayoutOrder=1;title.TextSize=12;title.TextWrapped=true;title.TextTruncate=Enum.TextTruncate.None;title.TextYAlignment=Enum.TextYAlignment.Top end
            local gameLabel=banner:FindFirstChild("Game")
            if gameLabel then gameLabel.Parent=details;gameLabel.Visible=true;gameLabel.Position=UDim2.new();gameLabel.Size=UDim2.new(1,0,0,0);gameLabel.AutomaticSize=Enum.AutomaticSize.Y;gameLabel.LayoutOrder=2;gameLabel.TextSize=10;gameLabel.TextWrapped=true;gameLabel.TextTruncate=Enum.TextTruncate.None;gameLabel.TextColor3=C.muted end
        end
        for _,name in ipairs({"Source","Updated","DenseIcon"}) do local child=row:FindFirstChild(name);if child then child.Visible=false end end
        local copy=row:FindFirstChild("CopyScript")
        if copy then copy.Position=UDim2.new(1,-86,0,12);copy.Size=UDim2.fromOffset(76,28);copy.TextSize=10 end
        local run=row:FindFirstChild("ExecuteScript")
        if run then run.Position=UDim2.new(1,-86,0,50);run.Size=UDim2.fromOffset(76,28);run.TextSize=10;run.BackgroundColor3=C.accent end
    end

    local placing=false
    local function placeShell()
        if placing or dead or ctx.View.dragging then return end
        placing=true
        local viewport=ctx.gui.AbsoluteSize
        if viewport.X<1 or viewport.Y<1 then placing=false;return end
        local horizontal=ctx.gui:GetAttribute("DockOrientation")=="Horizontal"
        local dpos,dsize=dock.AbsolutePosition-ctx.gui.AbsolutePosition,dock.AbsoluteSize
        ctx.View.dockRight=false
        local arrow=dock:FindFirstChild("DockExpand")
        if arrow then arrow.Text=ctx.View.expanded and "<" or ">" end
        local preferred=ctx.gui:GetAttribute("InterfaceScale") or 1
        local reserve=main:GetAttribute("ESPPreviewWidth") or 0
        local available=horizontal and viewport.X-16 or viewport.X-dpos.X-dsize.X-20
        local fit=math.max(.15,math.min(1,preferred,available/(430+reserve),(viewport.Y-16)/470))
        ctx.scale.Scale=fit
        main.Size=UDim2.fromOffset(430,470)
        local width,height=430*fit,470*fit
        main.AnchorPoint=Vector2.new(0,.5)
        local x,y
        if ctx.View.panelPosition then
            x=ctx.View.panelPosition.X*viewport.X;y=ctx.View.panelPosition.Y*viewport.Y
        elseif horizontal then
            x=dpos.X+dsize.X/2-width/2;y=dpos.Y-12-height/2
        else
            x=dpos.X+dsize.X+12;y=dpos.Y+dsize.Y/2
        end
        x=math.clamp(x,8,math.max(8,viewport.X-8-width))
        y=math.clamp(y,8+height/2,math.max(8+height/2,viewport.Y-8-height/2))
        Config.cancelPositionTween(main)
        main.Position=UDim2.fromOffset(x,y)
        placing=false
    end
    queuePanelFit=function()
        if fitQueued or dead then return end
        fitQueued=true
        task.defer(function() fitQueued=false;if not dead then placeShell() end end)
    end
    local function compact(o)
        if o:IsA("UIListLayout") then
            if o.Parent:IsA("ScrollingFrame") or o.Parent.Name=="Controls" then o.Padding=UDim.new(0,4) end
            if o:IsDescendantOf(main) then connect(o:GetPropertyChangedSignal("AbsoluteContentSize"),queuePanelFit) end
            return
        end
        if not o:IsA("GuiObject") then return end
        if ctx.utility and (o.Name:match("^Utility_") or o.Name=="BoostFPS") and o:IsA("Frame") then compactUtility(o);return end
        if o:GetAttribute("PersonalScript") then compactGameCard(o);return end
        if o.Name:match("^OnlineScript_%d+$") then compactOnlineCard(o);return end
        if o.Name=="ScriptsInfo" then
            o.Size=UDim2.new(1,-2,0,44);o.BackgroundTransparency=1
            for _,name in ipairs({"Title","Eyebrow"}) do local item=o:FindFirstChild(name);if item then item.Visible=false end end
            local status=o:FindFirstChild("Status");if status then status.Position=UDim2.fromOffset(2,0);status.Size=UDim2.new(1,-96,1,0);status.TextSize=10;status.TextWrapped=true end
        elseif o.Name:match("^Category_%d+$") then
            o.BackgroundTransparency=1
            local toggle=o:FindFirstChild("Toggle")
            if toggle then toggle.Size=UDim2.new(1,0,0,36);toggle.TextSize=12 end
        elseif o.Parent and (o.Parent:IsA("ScrollingFrame") or o.Parent.Name=="Controls") then
            if o:IsA("Frame") and o.Name=="Frame" and o.LayoutOrder==0 and o.Size.Y.Offset==54 then o.Visible=false
            elseif not o:GetAttribute("DenseCard") and o.AutomaticSize==Enum.AutomaticSize.None and o.Size.Y.Scale==0 and o.Size.Y.Offset>36 and o.Size.Y.Offset<=60 and o.Name~="CatalogPagination" and not o:GetAttribute("ShortcutRow") and not o:GetAttribute("SliderRow") then
                o.Size=UDim2.new(o.Size.X.Scale,o.Size.X.Offset,0,36)
            end
        end
    end

    local function style(o)
        if styled[o] or not owned(o) then return end
        local ancestor=o
        while ancestor and ancestor~=ctx.gui do
            if ancestor:GetAttribute("ObsidianManaged") then return end
            ancestor=ancestor.Parent
        end
        compact(o)
        styled[o]=true
        if o:IsA("GuiObject") then
            if o:IsA("Frame") or o:IsA("CanvasGroup") or o:IsA("ScrollingFrame") then o.ClipsDescendants=not o:GetAttribute("SliderTrack") end
            local color=o.BackgroundColor3
            if color.B>color.R+.015 and color.B>color.G+.015 and math.max(color.R,color.G,color.B)<.24 and color~=C.tint and color~=C.accent and color~=C.sub then o.BackgroundColor3=C.surface end
            if o:GetAttribute("GlassSurface") and not o:GetAttribute("PersonalScript") then o.BackgroundColor3=C.surface;o.BackgroundTransparency=.03 end
        end
        if o:IsA("UIGradient") and o.Parent:IsA("GuiObject") and o.Name~="PanelAtmosphere" then o.Color=ColorSequence.new(Color3.new(1,1,1),Color3.fromRGB(235,235,235)) end
        if o:IsA("UICorner") then
            local parent=o.Parent
            local limit=(parent:IsA("GuiButton") or parent:IsA("TextBox")) and 6 or 8
            local radius=o.CornerRadius
            if not parent:GetAttribute("ComponentPill") and (radius.Scale>0 or radius.Offset>limit) then o.CornerRadius=UDim.new(0,limit) end
        elseif o:IsA("UIStroke") then
            o.Enabled=true
            o.Color=isShell(o.Parent) and C.line or C.subtle
            o.Transparency=0;o.Thickness=1
            if isShell(o.Parent) then outline(o.Parent) end
        elseif o:IsA("ScrollingFrame") then
            o.ClipsDescendants=true;o.CanvasSize=UDim2.new();o.AutomaticCanvasSize=Enum.AutomaticSize.Y
            if o.Name~="Navigation" then o.ScrollBarThickness=2;o.ScrollBarImageColor3=C.muted;o.ScrollBarImageTransparency=.5 end
        elseif o:IsA("TextBox") and o.Name~="Code" and not o.MultiLine then
            o.BackgroundColor3=C.surface;o.BackgroundTransparency=.04;o.TextColor3=C.text;o.PlaceholderColor3=C.muted
            o.Font=Enum.Font.GothamMedium
            connect(o.Focused,function() tween(o,.14,{BackgroundColor3=C.hover}) end)
            connect(o.FocusLost,function() tween(o,.14,{BackgroundColor3=C.surface}) end)
        elseif o:IsA("GuiObject") and isShell(o) then
            shells[o]=true;outline(o)
        end
    end
    local roots={main,dock,island,overlay}
    if preview then table.insert(roots,preview) end
    for _,root in ipairs(roots) do
        style(root)
        for _,object in ipairs(root:GetDescendants()) do style(object) end
    end
    local oldBackdrop=main:FindFirstChild("PanelBackdrop");if oldBackdrop then oldBackdrop:Destroy() end
    local oldGradient=main:FindFirstChild("PanelAtmosphere");if oldGradient then oldGradient:Destroy() end
    backdrop=make("Frame",main,"PanelBackdrop",{Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(1,1,1),BorderSizePixel=0,ZIndex=0,Active=false})
    make("UICorner",backdrop,"Corner",{CornerRadius=UDim.new(0,8)})
    make("UIGradient",backdrop,"PanelAtmosphere",{Color=ColorSequence.new(Color3.fromRGB(13,13,15),C.bg),Rotation=90})
    local line=main:FindFirstChild("PanelDivider")
    if line then line.BackgroundColor3=C.subtle;line.BackgroundTransparency=0 end
    local header=main:FindFirstChild("DockPanelHeader")
    if header then header.PanelTitle.TextSize=15;header.PanelTitle.TextColor3=C.text;header.Brand.Visible=false end
    local pending,queued={},false
    connect(ctx.gui.DescendantAdded,function(o)
        pending[o]=true
        if queued then return end;queued=true
        task.defer(function()
            queued=false;if dead then return end
            local batch=pending;pending={}
            for object in pairs(batch) do if object.Parent then style(object) end end
        end)
    end)
    local binding=Config.bindings["interface.opacity"]
    if binding then local set=binding.set;binding.set=function(value) set(value);paintOpacity() end end
    local layout=ctx.getLayout()
    ctx.setLayout(function() layout();paintOpacity();queuePanelFit() end)
    connect(ctx.gui.Destroying,function() dead=true;table.clear(pending) end)
    connect(dock:GetPropertyChangedSignal("AbsolutePosition"),queuePanelFit)
    connect(dock:GetPropertyChangedSignal("AbsoluteSize"),queuePanelFit)
    connect(main:GetAttributeChangedSignal("ESPPreviewWidth"),queuePanelFit)
    connect(main:GetPropertyChangedSignal("Visible"),function() if not main.Visible and Config.shortcuts then Config.shortcuts.Close() end end)
    connect(ctx.gui:GetPropertyChangedSignal("AbsoluteSize"),queuePanelFit)
    Config.placeShell=placeShell
    Config.shortcutBlocked=function() return overlay.Visible or (preview and preview.Visible) or (Config.outfitPreview and Config.outfitPreview.Modal.Visible) or (Config.cameraAnimations and Config.cameraAnimations.Popup.Visible) end
    paintOpacity();queuePanelFit()
    return {paintOpacity=paintOpacity,style=style}
end

]=====],"@MenuStyle.lua"))()
        installStyle({Config=Config,C=C,View=View,gui=gui,main=main,dock=dock,island=island,overlay=overlay,retired=retired,make=make,connect=connect,tween=tween,icon=icon,pageHolder=pageHolder,scale=scale,pages=pages,
            utility=pages.Utility:FindFirstChildOfClass("ScrollingFrame"),scriptsList=Config.gameScriptsSurface.list,
            getLayout=function() return refreshInterfaceLayout end,setLayout=function(callback) refreshInterfaceLayout=callback end})
    end
    do
        local installComponents=assert(loadstring([=====[
-- Shared presentation adapters. Existing controls retain their input handlers.
return function(ctx)
    local C,Config,make=ctx.C,ctx.Config,ctx.make
    local alive=true
    local connections={}
    local switches,watched,sliders=setmetatable({},{__mode="k"}),setmetatable({},{__mode="k"}),setmetatable({},{__mode="k"})
    local pending,queued={},false
    local function connect(signal,fn) local c=ctx.connect(signal,fn);connections[#connections+1]=c;return c end
    local replacements={[0x25BE]="v",[0x25B6]=">",[0x25C0]="<",[0x2212]="-",[0x2192]=">",[0x2190]="<",[0x21A0]=">",[0x2197]="",[0x25C8]="",[0x25D0]="",[0x2328]="",[0x266B]="",[0x25A4]="",[0x24D8]="",[0x2606]="*",[0x2605]="*",[0x25AF]="",[0xFFFD]="",[0xD7]="x"}
    local function clean(value)
        local result=tostring(value or "")
        for code,replacement in pairs(replacements) do result=result:gsub(utf8.char(code),replacement) end
        return result
    end
    local function corner(object,radius)
        local c=object:FindFirstChildOfClass("UICorner") or make("UICorner",object,"Corner",{})
        c.CornerRadius=radius
    end
    local function labels(button)
        local state=button:FindFirstChild("State")
        local caption=button:FindFirstChild("Caption") or button:FindFirstChild("Title")
        if state and not state:IsA("TextLabel") and not state:IsA("TextButton") then state=nil end
        if caption and not caption:IsA("TextLabel") then caption=nil end
        return state,caption
    end
    local function boolText(value)
        local text=tostring(value or ""):upper():match("^%s*(.-)%s*$")
        if text=="ON" or text:match("[%s:]ON$") then return true end
        if text=="OFF" or text:match("[%s:]OFF$") then return false end
        return nil
    end
    local function isSwitch(button)
        local state=labels(button)
        return button:GetAttribute("SwitchControl") or button:GetAttribute("ComponentSwitch") or button:FindFirstChild("Knob") or boolText(button.Text)~=nil or (state and boolText(state.Text)~=nil)
    end
    local function read(button)
        local state=labels(button)
        local fromText=boolText(state and state.Text or button.Text)
        if fromText~=nil then return fromText end
        return button:GetAttribute("Checked")==true or button:GetAttribute("Selected")==true
    end
    local function switch(button)
        if switches[button] or not isSwitch(button) then return end
        local state,caption=labels(button)
        local short=button.Size.X.Scale==0 and button.Size.X.Offset<=80
        local dense=button.Parent:GetAttribute("DenseCard")==true
        local ownCaption
        if short then
            button:SetAttribute("ComponentPill",true)
            button.Size=UDim2.fromOffset(36,20)
            button.AnchorPoint=Vector2.new(1,dense and 0 or .5)
            button.Position=dense and UDim2.new(1,-8,0,8) or UDim2.new(1,-10,.5,0)
            corner(button,UDim.new(1,0))
        elseif not caption then
            ownCaption=make("TextLabel",button,"ComponentCaption",{Position=UDim2.fromOffset(12,0),Size=UDim2.new(1,-60,1,0),BackgroundTransparency=1,Font=button.Font,TextSize=button.TextSize,TextXAlignment=Enum.TextXAlignment.Left,TextColor3=C.text,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=button.ZIndex+1})
        elseif not dense then caption.Size=UDim2.new(1,-68,caption.Size.Y.Scale,caption.Size.Y.Offset) end
        button.TextTransparency=1;button:SetAttribute("ComponentSwitch",true)
        if state then state.Visible=false end
        local old=button:FindFirstChild("Knob");if old then old.Visible=false end
        local track=make("Frame",button,"ComponentSwitchTrack",{Size=short and UDim2.fromScale(1,1) or UDim2.fromOffset(36,20),AnchorPoint=short and Vector2.zero or Vector2.new(1,dense and 0 or .5),Position=short and UDim2.new() or dense and UDim2.new(1,-8,0,8) or UDim2.new(1,-10,.5,0),BorderSizePixel=0,ClipsDescendants=false,ZIndex=button.ZIndex+2})
        track:SetAttribute("ComponentPill",true);corner(track,UDim.new(1,0))
        local dot=make("Frame",track,"Thumb",{AnchorPoint=Vector2.new(0,.5),Position=UDim2.new(0,3,.5,0),Size=UDim2.fromOffset(14,14),BackgroundColor3=Color3.new(1,1,1),BorderSizePixel=0,ZIndex=track.ZIndex+1})
        corner(dot,UDim.new(1,0));dot:SetAttribute("ComponentPill",true)
        switches[button]={track=track,dot=dot}
        local current,animation
        local function paint()
            if not alive or not button.Parent then return end
            local on=read(button)
            if ownCaption then
                ownCaption.Text=clean(button.Text):gsub("%s*:?%s+O[NF]+%s*$",""):gsub("^%s*O[NF]+%s*$","")
            end
            if state then state.Visible=false end
            button.TextTransparency=1
            if short then button.BackgroundTransparency=1 end
            if current~=on then
                if animation then animation:Cancel() end
                track.BackgroundColor3=on and C.accent or Color3.fromRGB(40,40,45)
                dot.BackgroundColor3=on and C.bg or C.text
                animation=ctx.tween(dot,.16,{Position=on and UDim2.new(1,-17,.5,0) or UDim2.new(0,3,.5,0)})
                current=on
            end
        end
        connect(button:GetPropertyChangedSignal("Text"),paint)
        connect(button:GetAttributeChangedSignal("Checked"),paint)
        connect(button:GetAttributeChangedSignal("Selected"),paint)
        if state then connect(state:GetPropertyChangedSignal("Text"),paint) end
        paint()
    end
    local function slider(hit)
        local record=sliders[hit]
        if record then return end
        local rail,fill,knob
        for _,object in ipairs(hit:GetChildren()) do
            if object:IsA("Frame") and object.Size.Y.Scale==0 and object.Size.Y.Offset>=2 and object.Size.Y.Offset<=8 then
                local f,k
                for _,child in ipairs(object:GetChildren()) do if child:IsA("Frame") then
                    if child.AnchorPoint.Y==.5 and child.Size.X.Offset>=12 then k=child else f=child end
                end end
                if f and k then rail,fill,knob=object,f,k;break end
            end
        end
        if not rail then return end
        sliders[hit]={rail=rail,fill=fill,knob=knob}
        rail.Name="Track";rail:SetAttribute("SliderTrack",true);rail.ClipsDescendants=false
        rail.Size=UDim2.new(1,0,0,6);rail.Position=UDim2.new(0,0,.5,-3);rail.BackgroundColor3=Color3.fromRGB(40,40,45);corner(rail,UDim.new(0,3))
        fill.BackgroundColor3=C.accent;corner(fill,UDim.new(0,3))
        knob.Name="SliderKnob";knob.Size=UDim2.fromOffset(14,14);knob.AnchorPoint=Vector2.new(.5,.5);knob.Position=UDim2.new(knob.Position.X.Scale,knob.Position.X.Offset,.5,0);knob.BackgroundColor3=Color3.new(1,1,1);corner(knob,UDim.new(0,7))
        local row=hit.Parent
        if row.Size.Y.Scale==0 and row.Size.Y.Offset<=80 then
            row:SetAttribute("SliderRow",true);row:SetAttribute("DenseCard",true);row.Size=UDim2.new(row.Size.X.Scale,row.Size.X.Offset,0,64)
            hit.Position=UDim2.fromOffset(14,29);hit.Size=UDim2.new(1,-28,0,28)
            for _,label in ipairs(row:GetChildren()) do if label:IsA("TextLabel") then
                if label.TextXAlignment==Enum.TextXAlignment.Right then label.Position=UDim2.new(1,-104,0,7);label.Size=UDim2.fromOffset(90,20)
                else label.Position=UDim2.fromOffset(14,7);label.Size=UDim2.new(1,-124,0,20) end
            end end
        end
    end
    local function scan(object)
        if not object.Parent or not object:IsDescendantOf(ctx.main) or (ctx.retired and object:IsDescendantOf(ctx.retired)) then return end
        if object:IsA("TextButton") then switch(object);slider(object) end
        if object:IsA("ScrollingFrame") then
            object.ClipsDescendants=true;object.AutomaticCanvasSize=Enum.AutomaticSize.Y;object.CanvasSize=UDim2.new()
            local padding=object:FindFirstChildOfClass("UIPadding") or make("UIPadding",object,"ContentPadding",{})
            padding.PaddingBottom=UDim.new(0,12)
        elseif object:IsA("Frame") and object.Name=="Controls" and object:FindFirstChildOfClass("UIListLayout") then
            object.AutomaticSize=Enum.AutomaticSize.Y;object.Size=UDim2.new(object.Size.X.Scale,object.Size.X.Offset,0,0)
            local padding=object:FindFirstChildOfClass("UIPadding") or make("UIPadding",object,"ContentPadding",{})
            padding.PaddingBottom=UDim.new(0,12)
        end
        if (object:IsA("TextButton") or object:IsA("TextLabel")) and not watched[object] and object.Name~="Code" and object.Name~="Display" and object.Name~="Username" and not object:GetAttribute("UserText") then
            watched[object]=true
            local painting=false
            local function paintText()
                if painting or not object.Parent then return end
                local value=clean(object.Text)
                if value~=object.Text then painting=true;object.Text=value;painting=false end
                if object:IsA("TextButton") and not switches[object] then switch(object) end
            end
            connect(object:GetPropertyChangedSignal("Text"),paintText);paintText()
        end
    end
    local function queue(object)
        pending[object]=true
        if queued then return end;queued=true
        task.defer(function()
            queued=false;if not alive then return end
            local batch=pending;pending={}
            for item in pairs(batch) do if item.Parent then scan(item);if item.Parent:IsA("TextButton") then scan(item.Parent) end end end
        end)
    end
    for _,object in ipairs(ctx.main:GetDescendants()) do scan(object) end
    connect(ctx.main.DescendantAdded,queue)
    local function stop()
        if not alive then return end;alive=false;table.clear(pending)
        for _,connection in ipairs(connections) do connection:Disconnect() end
    end
    connect(ctx.gui.Destroying,stop)
    return {Stop=stop,Scan=scan,Clean=clean,Switches=switches,Sliders=sliders}
end

]=====],"@InterfaceComponents.lua"))()
        Config.components=installComponents({Config=Config,C=C,gui=gui,main=main,retired=retired,make=make,connect=connect,tween=tween})
        if Config.extendTranslations then Config.extendTranslations({
            ["Visibility Check"]="Visibility Check",["Couleur Visible"]="Visible Color",["Couleur Derrière un mur"]="Occluded Color",["VISIBILITE"]="VISIBILITY",["Afficher le radar"]="Show Radar",["Portée du radar"]="Radar Range",["Taille du radar"]="Radar Size",["Liste des modules actifs"]="Active Modules List",["Combat"]="Combat",["Afficher les alliés"]="Show Teammates",["Couleur Alliés"]="Team Color",["EQUIPE"]="TEAM",["Inspection"]="Inspection",["Rayon"]="Radius",["Vitesse"]="Speed",["Opacité des murs"]="Wall opacity",["Transparence des murs (X-Ray)"]="Wall transparency (X-Ray)",["Apparence"]="Appearance",["Démarrage"]="Startup",["Informations et diagnostic"]="Diagnostics",["Raccourcis"]="Shortcuts",["Caméra"]="Camera",["Personnage"]="Character",["Personnel"]="Personal",["Mouvement"]="Movement",["Affichage"]="Display",["Tout"]="All",
            ["Pack d'animations (R15)"]="Animation pack (R15)",["Zoom illimité"]="Unlimited zoom",["Défaut"]="Default",["Langue de l'interface"]="Interface language",["Musique"]="Music",["Bibliothèque"]="Library",["Recherche"]="Search",["Arrêter"]="Stop",["Lecture"]="Play",["Boucle : OFF"]="Loop: OFF",["Boucle : ON"]="Loop: ON",["Ajouter / Lire"]="Add / Play",["Vitesse / Pitch"]="Speed / Pitch",["Vitesse / Pitch musical"]="Music speed / pitch",["ID audio Roblox ou nom…"]="Roblox audio ID or name...",["Aucune piste en lecture"]="No track playing",["Volume (0-10)"]="Volume (0-10)",
            ["Amis"]="Friends",["Observer"]="Observe",["Suivre"]="Follow",["Tenue"]="Outfit",["Ami"]="Friend",["Visible"]="Visible",["Personnaliser le reticule  >"]="Customize crosshair >"
        }) end
    end
    do
        local installVisuals=assert(loadstring([=====[
-- Local visual overlays. Positions and controls use the existing preferences.
return function(ctx)
    local Config,C=ctx.Config,ctx.C
    local api=assert(Config.espVisuals,"ESP visual interface unavailable")
    local state,gui,input,run=api.State,ctx.gui,ctx.input,ctx.run
    local make,text,press=ctx.make,ctx.text,ctx.press
    local alive=true
    local connections={}
    local function connect(signal,fn)
        local connection=ctx.connect(signal,fn)
        connections[#connections+1]=connection
        return connection
    end
    local function shell(name,width,height)
        local root=make("Frame",gui,name,{Size=UDim2.fromOffset(width,height),BackgroundColor3=C.bg,BackgroundTransparency=.14,BorderSizePixel=0,Visible=false,ZIndex=60,ClipsDescendants=true})
        make("UICorner",root,"Corner",{CornerRadius=UDim.new(0,10)})
        make("UIStroke",root,"Outline",{Color=C.accent,Transparency=.68,Thickness=1})
        make("UIGradient",root,"Glass",{Color=ColorSequence.new(Color3.fromRGB(28,24,38),C.bg),Rotation=90})
        return root
    end
    local function heading(root,title)
        local handle=make("TextButton",root,"DragHeader",{Text="",AutoButtonColor=false,Size=UDim2.new(1,0,0,28),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=61})
        local label=text(handle,"Title",title,10,UDim2.fromOffset(10,0),UDim2.new(1,-20,1,0),C.muted)
        label.ZIndex=62;label.Font=Enum.Font.GothamBold
        return handle
    end
    local floating={}
    local activeDrag
    local function float(root,handle,key,default)
        local entry={root=root}
        floating[#floating+1]=entry
        local function place()
            if not alive or not root.Parent then return end
            local view,size=gui.AbsoluteSize,root.AbsoluteSize
            if view.X<1 or view.Y<1 then return end
            local point=entry.position and Vector2.new(entry.position.X*view.X,entry.position.Y*view.Y) or default(view,size)
            local x=math.clamp(point.X,8,math.max(8,view.X-size.X-8))
            local y=math.clamp(point.Y,8,math.max(8,view.Y-size.Y-8))
            root.AnchorPoint=Vector2.zero
            root.Position=UDim2.fromOffset(x,y)
        end
        entry.place=place
        Config.bind(key,function()
            local p=entry.position
            return p and {x=p.X,y=p.Y} or {}
        end,function(value)
            assert(type(value)=="table","Position attendue")
            if value.x~=nil or value.y~=nil then
                entry.position=Vector2.new(Config.number(value.x,0,1),Config.number(value.y,0,1))
            else entry.position=nil end
            place()
        end,95)
        handle.Active=true
        connect(handle.InputBegan,function(event)
            if event.UserInputType~=Enum.UserInputType.MouseButton1 and event.UserInputType~=Enum.UserInputType.Touch then return end
            activeDrag={entry=entry,input=event,origin=event.Position,position=root.AbsolutePosition-gui.AbsolutePosition,latest=event.Position}
        end)
        connect(root:GetPropertyChangedSignal("AbsoluteSize"),place)
        place()
        return entry
    end
    local function moveDrag()
        if not activeDrag then return end
        local drag=activeDrag
        local view=gui.AbsoluteSize
        if view.X<1 or view.Y<1 then return end
        local delta=drag.latest-drag.origin
        local point=drag.position+Vector2.new(delta.X,delta.Y)
        local size=drag.entry.root.AbsoluteSize
        local x=math.clamp(point.X,8,math.max(8,view.X-size.X-8))
        local y=math.clamp(point.Y,8,math.max(8,view.Y-size.Y-8))
        drag.entry.position=Vector2.new(x/view.X,y/view.Y)
        drag.entry.place()
    end
    connect(input.InputChanged,function(event)
        if not activeDrag then return end
        if event==activeDrag.input or (activeDrag.input.UserInputType==Enum.UserInputType.MouseButton1 and event.UserInputType==Enum.UserInputType.MouseMovement) then activeDrag.latest=event.Position end
    end)
    connect(input.InputEnded,function(event)
        if activeDrag and event==activeDrag.input then moveDrag();activeDrag=nil end
    end)
    connect(input.WindowFocusReleased,function() moveDrag();activeDrag=nil end)
    connect(gui:GetPropertyChangedSignal("AbsoluteSize"),function()
        for _,entry in ipairs(floating) do entry.place() end
    end)

    local function slider(name,title,key,low,high,initial,unit)
        api.SectionOrder(1)
        local row=make("Frame",api.List,name,{Size=UDim2.new(1,-8,0,64),BackgroundColor3=C.surface,BackgroundTransparency=.03,BorderSizePixel=0,LayoutOrder=api.Order(),ClipsDescendants=true})
        row:SetAttribute("SliderRow",true);row:SetAttribute("DenseCard",true);row:SetAttribute("ConfigKey",key)
        make("UICorner",row,"Corner",{CornerRadius=UDim.new(0,6)})
        text(row,"Title",title,11,UDim2.fromOffset(12,6),UDim2.new(1,-95,0,20))
        local caption=text(row,"Value","",11,UDim2.new(1,-80,0,6),UDim2.fromOffset(68,20),C.muted)
        caption.TextXAlignment=Enum.TextXAlignment.Right;caption:SetAttribute("UserText",true)
        local hit=make("TextButton",row,"SliderInput",{Size=UDim2.new(1,-24,0,28),Position=UDim2.fromOffset(12,29),Text="",BackgroundTransparency=1,BorderSizePixel=0,AutoButtonColor=false})
        local track=make("Frame",hit,"Track",{Size=UDim2.new(1,0,0,6),Position=UDim2.new(0,0,.5,-3),BackgroundColor3=C.hover,BorderSizePixel=0})
        make("UICorner",track,"Corner",{CornerRadius=UDim.new(0,3)})
        local fill=make("Frame",track,"Fill",{BackgroundColor3=C.accent,BorderSizePixel=0,Size=UDim2.new()})
        make("UICorner",fill,"Corner",{CornerRadius=UDim.new(0,3)})
        local knob=make("Frame",track,"SliderKnob",{AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(14,14),BackgroundColor3=C.text,BorderSizePixel=0})
        make("UICorner",knob,"Corner",{CornerRadius=UDim.new(0,7)})
        local pointer
        local function set(value)
            value=math.floor(Config.number(value,low,high)+.5)
            state[key]=value
            local ratio=(value-low)/(high-low)
            fill.Size=UDim2.new(ratio,0,1,0);knob.Position=UDim2.fromScale(ratio,.5)
            caption.Text=tostring(value)..(unit or "")
            if key=="radarSize" and api.ResizeRadar then api.ResizeRadar() end
        end
        local function move(event)
            if hit.AbsoluteSize.X<1 then return end
            set(low+math.clamp((event.Position.X-hit.AbsolutePosition.X)/hit.AbsoluteSize.X,0,1)*(high-low))
        end
        local function release()
            if pointer then pointer=nil;api.List.ScrollingEnabled=true end
        end
        connect(hit.InputBegan,function(event)
            if event.UserInputType==Enum.UserInputType.MouseButton1 or event.UserInputType==Enum.UserInputType.Touch then pointer=event;api.List.ScrollingEnabled=false;move(event) end
        end)
        connect(input.InputChanged,function(event)
            if pointer and (event==pointer or (pointer.UserInputType==Enum.UserInputType.MouseButton1 and event.UserInputType==Enum.UserInputType.MouseMovement)) then move(event) end
        end)
        connect(input.InputEnded,function(event) if event==pointer then release() end end)
        connect(input.WindowFocusReleased,release)
        Config.bind("esp."..key,function() return state[key] end,set,12)
        set(initial)
        return row
    end

    api.Section("RADAR")
    api.AddFeature("Afficher le radar","radar")
    local rangeRow=slider("RadarRange","Portée du radar","radarRange",50,500,200," st")
    local sizeRow=slider("RadarSize","Taille du radar","radarSize",120,300,180," px")
    Config.features[#Config.features+1]={"esp.radar","Radar",false}
    local radar=shell("TiagoRadar",200,234)
    local radarHandle=heading(radar,"RADAR")
    local plot=make("Frame",radar,"Plot",{Position=UDim2.fromOffset(10,30),Size=UDim2.fromOffset(180,180),BackgroundColor3=C.surface,BackgroundTransparency=.12,BorderSizePixel=0,ClipsDescendants=true,ZIndex=61})
    make("UICorner",plot,"Corner",{CornerRadius=UDim.new(0,8)})
    for _,spec in ipairs({{"Horizontal",UDim2.new(1,0,0,1),UDim2.fromScale(0,.5)},{"Vertical",UDim2.new(0,1,1,0),UDim2.fromScale(.5,0)}}) do
        make("Frame",plot,spec[1],{Size=spec[2],Position=spec[3],BackgroundColor3=C.muted,BackgroundTransparency=.8,BorderSizePixel=0,ZIndex=62})
    end
    local center=make("TextLabel",plot,"LocalPlayer",{Text="^",Font=Enum.Font.GothamBold,TextSize=18,TextColor3=C.accent,AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(16,16),Position=UDim2.fromScale(.5,.5),BackgroundTransparency=1,ZIndex=64})
    center:SetAttribute("UserText",true)
    local radarCaption=text(radar,"Range","",10,UDim2.new(0,10,1,-22),UDim2.new(1,-20,0,18),C.muted)
    radarCaption.ZIndex=62;radarCaption:SetAttribute("UserText",true)
    local radarFloat=float(radar,radarHandle,"esp.radarPosition",function(view,size) return Vector2.new(view.X-size.X-16,view.Y-size.Y-16) end)
    api.ResizeRadar=function()
        local size=math.max(1,math.min(state.radarSize,gui.AbsoluteSize.X-36,gui.AbsoluteSize.Y-70))
        radar.Size=UDim2.fromOffset(size+20,size+54)
        plot.Size=UDim2.fromOffset(size,size)
        radarFloat.place()
    end
    connect(gui:GetPropertyChangedSignal("AbsoluteSize"),function() api.ResizeRadar() end)
    api.ResizeRadar()
    local dots={}
    local forwardX,forwardZ=0,-1
    local function project(dx,dz,fx,fz,range,radius)
        if dx*dx+dz*dz>range*range then return nil end
        return (dx*(-fz)+dz*fx)/range*radius,-(dx*fx+dz*fz)/range*radius
    end
    local function removeDot(subject)
        if dots[subject] then dots[subject]:Destroy();dots[subject]=nil end
    end
    connect(ctx.players.PlayerRemoving,removeDot)
    local function updateRadar()
        radar.Visible=state.radar
        if not state.radar then return end
        local camera=workspace.CurrentCamera
        local own=api.Character(ctx.player)
        local origin=own and api.Root(own)
        if not camera or not origin then
            for _,dot in pairs(dots) do dot.Visible=false end
            center.Visible=false;radarCaption.Text="Personnage indisponible"
            return
        end
        center.Visible=true
        local look=camera.CFrame.LookVector
        local length=math.sqrt(look.X*look.X+look.Z*look.Z)
        if length>.0001 then forwardX,forwardZ=look.X/length,look.Z/length end
        local count=0
        local radius=math.max(1,plot.AbsoluteSize.X/2-8)
        for _,subject in ipairs(ctx.players:GetPlayers()) do
            if subject~=ctx.player then
                local dot=dots[subject]
                local character=api.Allowed(subject) and api.Character(subject) or nil
                local root=character and api.Root(character)
                local humanoid=character and character:FindFirstChildWhichIsA("Humanoid",true)
                local x,y
                if root and (not humanoid or humanoid.Health>0) then
                    local delta=root.Position-origin.Position
                    x,y=project(delta.X,delta.Z,forwardX,forwardZ,state.radarRange,radius)
                end
                if x then
                    if not dot then
                        dot=make("Frame",plot,"Player_"..subject.UserId,{Size=UDim2.fromOffset(7,7),AnchorPoint=Vector2.new(.5,.5),BorderSizePixel=0,ZIndex=63})
                        make("UICorner",dot,"Corner",{CornerRadius=UDim.new(1,0)})
                        dots[subject]=dot
                    end
                    dot.Position=UDim2.new(.5,x,.5,y)
                    dot.BackgroundColor3=api.Tint(subject,character,character:FindFirstChild("Head") or root,state.colors.name)
                    dot.Visible=true;count=count+1
                elseif dot then dot.Visible=false end
            end
        end
        radarCaption.Text=tostring(state.radarRange).." studs / "..count.." joueurs"
    end

    -- This list reports modules, excluding preview widgets and preferences.
    local function activeModules()
        local result={}
        local seen={}
        local function read(key)
            local binding=Config.bindings[key]
            if not binding then return nil end
            local ok,value=pcall(binding.get)
            if ok then return value end
        end
        for _,entry in ipairs(Config.features) do
            local key,name,disabled=entry[1],entry[2],entry[3]
            local value=read(key)
            local include=value~=nil and value~=disabled
            if type(value)=="boolean" then include=value end
            if key=="esp.preview" or key:match("^profile%.") or key:match("^startup%.") then include=false end
            if key=="aim.enabled" then name="Aimlock";include=value==true and read("aim.silent")~=true end
            if key=="aim.silent" then include=value==true and read("aim.enabled")==true end
            if include and not seen[key] then
                seen[key]=true;result[#result+1]={key=key,name=name}
            end
        end
        table.sort(result,function(a,b) return a.name<b.name end)
        return result
    end
    Config.activeModules=activeModules
    local listEnabled=false
    local activeList=shell("ActiveModulesList",220,50)
    local listHandle=heading(activeList,"OPTIONS ACTIVES")
    local body=make("ScrollingFrame",activeList,"Entries",{Position=UDim2.fromOffset(10,30),Size=UDim2.new(1,-20,1,-38),BackgroundTransparency=1,BorderSizePixel=0,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=2,ScrollBarImageColor3=C.accent,ZIndex=61})
    make("UIListLayout",body,"Flow",{Padding=UDim.new(0,3),SortOrder=Enum.SortOrder.LayoutOrder})
    local listFloat=float(activeList,listHandle,"interface.activeListPosition",function(view,size) return Vector2.new(view.X-size.X-16,64) end)
    local rows={}
    local function updateList()
        if not listEnabled then activeList.Visible=false;return end
        local modules=activeModules()
        activeList.Visible=#modules>0
        local keep={}
        for i,entry in ipairs(modules) do
            local row=rows[entry.key]
            if not row then
                row=text(body,"Module_"..entry.key,"",11,UDim2.new(),UDim2.new(1,0,0,19),C.text)
                row.ZIndex=62;row:SetAttribute("UserText",true);rows[entry.key]=row
            end
            row.Text="[ON] "..entry.name;row.LayoutOrder=i;keep[entry.key]=true
        end
        local remove={}
        for key in pairs(rows) do if not keep[key] then remove[#remove+1]=key end end
        for _,key in ipairs(remove) do rows[key]:Destroy();rows[key]=nil end
        local width=math.max(1,math.min(220,gui.AbsoluteSize.X-16))
        local height=math.min(38+#modules*22,math.max(38,gui.AbsoluteSize.Y-16))
        activeList.Size=UDim2.fromOffset(width,height)
        listFloat.place()
    end
    api.Section("HUD")
    local listRow=make("Frame",api.List,"ActiveListToggle",{Size=UDim2.new(1,-8,0,36),LayoutOrder=api.Order()+1,BackgroundColor3=C.surface,BackgroundTransparency=.03,BorderSizePixel=0})
    listRow:SetAttribute("ConfigKey","activeList")
    make("UICorner",listRow,"Corner",{CornerRadius=UDim.new(0,6)})
    text(listRow,"Title","Liste des modules actifs",11,UDim2.fromOffset(12,0),UDim2.new(1,-80,1,0),C.text)
    local listToggle=press(listRow,"Toggle","OFF",UDim2.fromOffset(52,26),UDim2.new(1,-60,0,5),nil)
    listToggle.TextSize=10
    local function setList(value)
        listEnabled=Config.boolean(value)
        listToggle.Text=listEnabled and "ON" or "OFF"
        listToggle:SetAttribute("Checked",listEnabled)
        updateList()
    end
    connect(listToggle.Activated,function() setList(not listEnabled) end)
    Config.bind("interface.activeList",function() return listEnabled end,setList,80)
    local listTime=0
    connect(run.RenderStepped,function(dt)
        if not alive then return end
        moveDrag();updateRadar()
        listTime=listTime+dt
        if listTime>=.15 then listTime=0;updateList() end
    end)
    local previousSearch=Config.searchEntries
    Config.searchEntries=function()
        local result=previousSearch()
        for _,spec in ipairs({{rangeRow,"Portée du radar"},{sizeRow,"Taille du radar"},{listRow,"Liste des modules actifs"}}) do
            local row,title=spec[1],spec[2]
            result[#result+1]={id="visuals."..row.Name,row=row,page="ESP",title=title,search=Config.normalizeSearch(title.." radar range size active list arraylist"),reveal=function()
                ctx.openPage("ESP")
                if Config.openESP then Config.openESP() end
                task.defer(function()
                    if alive and row.Parent then
                        local scale=math.max(.001,ctx.scale.Scale)
                        api.List.CanvasPosition=Vector2.new(0,math.max(0,api.List.CanvasPosition.Y+(row.AbsolutePosition.Y-api.List.AbsolutePosition.Y)/scale-8))
                    end
                end)
            end}
        end
        return result
    end
    local function stop()
        if not alive then return end
        alive=false;activeDrag=nil;state.radar=false;api.ResizeRadar=nil
        for _,connection in ipairs(connections) do connection:Disconnect() end
        radar:Destroy();activeList:Destroy();table.clear(dots);table.clear(rows)
    end
    connect(gui.Destroying,stop)
    return {Stop=stop,Radar=radar,ActiveList=activeList,Project=project,ActiveModules=activeModules}
end

]=====],"@VisualOverlays.lua"))()
        Config.visualOverlays=installVisuals({Config=Config,C=C,gui=gui,make=make,text=text,press=press,
            connect=connect,input=UserInputService,run=RunService,player=player,players=Players,scale=scale,
            openPage=function(name) selectTab(name,table.find(tabNames,name)) end})
    end
	connect(gui.Destroying,function() if environment.TiagoUI==Config.view then environment.TiagoUI=nil end end)
    -- OBSIDIAN_UPGRADE_BEGIN
    do
        local install=assert(loadstring([=====[
-- UI only: no character, camera, network or remote changes.
return function(ctx)
    local gui, main, dock, Config = ctx.gui, ctx.main, ctx.dock, ctx.Config
    local island=ctx.island or gui:FindFirstChild("TiagoIsland")
    local TweenService = game:GetService("TweenService")
    local RunService = game:GetService("RunService")
    local P = {
        bg=Color3.fromRGB(10,10,11), elevated=Color3.fromRGB(21,21,23),
        active=Color3.fromRGB(31,31,34), border=Color3.fromRGB(40,40,45),
        borderSubtle=Color3.fromRGB(27,27,31), text=Color3.fromRGB(244,244,245),
        secondary=Color3.fromRGB(196,196,202), muted=Color3.fromRGB(124,124,134),
        accent=Color3.fromRGB(228,228,231),
    }
    local alive, sequence = true, 0
    local jobs, motions, cards = {}, {}, {}
    local oldNotify, oldPersist, oldApply = Config.notify, Config.persist, Config.apply
    local function connect(signal, fn)
        local c=signal:Connect(fn);jobs[#jobs+1]=c;return c
    end
    local function make(class,parent,name,props)
        local o=Instance.new(class);o.Name=name;o:SetAttribute("ObsidianManaged",true)
        for key,value in pairs(props or {}) do o[key]=value end
        o.Parent=parent;return o
    end
    local function rounded(o,r)
        make("UICorner",o,"Corner",{CornerRadius=UDim.new(0,r)})
    end
    local function animate(o,seconds,props,style)
        local t=TweenService:Create(o,TweenInfo.new(seconds,style or Enum.EasingStyle.Quint,Enum.EasingDirection.Out),props)
        t:Play();return t
    end
    local editable
    -- A small procedural height field supplies metallic folds without downloads.
    local function texture()
        local ok,result=pcall(function()
            local n=256
            local asset=game:GetService("AssetService"):CreateEditableImage({Size=Vector2.new(n,n)})
            assert(asset,"EditableImage unavailable")
            editable=asset
            local pixels=buffer.create(n*n*4)
            for y=0,n-1 do for x=0,n-1 do
                local u,v=x/(n-1),y/(n-1)
                local warp=2.8*math.sin(v*4.8+u*1.8)+1.4*math.sin(u*6-v*2.6)
                local phase=u*12+v*7+warp
                local fold=(.5+.5*math.sin(phase))^16
                local shoulder=(.5+.5*math.sin(phase-.65))^3
                local fine=(.5+.5*math.sin(phase*2.7+.3*math.sin(v*18)))^18
                local grain=((x*73+y*151)%29)/29
                local shade=math.floor(7+shoulder*13+fold*60+fine*13+grain*1.5)
                local i=(y*n+x)*4
                buffer.writeu8(pixels,i,shade);buffer.writeu8(pixels,i+1,shade)
                buffer.writeu8(pixels,i+2,shade+1);buffer.writeu8(pixels,i+3,255)
            end end
            asset:WritePixelsBuffer(Vector2.zero,Vector2.new(n,n),pixels)
            return Content.fromObject(asset)
        end)
        return ok and result or nil
    end
    local content=not ctx.forceFallback and texture() or nil
    local backdrops={}
    local surfaceRestores={}
    local function liquid(shell)
        if not shell then return end
        local isDock=shell==dock
        local isSurface=isDock or shell==island
        shell.ClipsDescendants=true
        local surfaceName=isDock and "ObsidianDockLiquid" or "ObsidianIslandLiquid"
        local previous=shell:FindFirstChild("ObsidianLiquid") or (isSurface and shell.Parent:FindFirstChild(surfaceName))
        if previous then previous:Destroy() end
        local backdrop=shell:FindFirstChild("PanelBackdrop")
        if backdrop and backdrop:IsA("GuiObject") then
            backdrops[backdrop]=backdrop.Visible
            backdrop.Visible=false
        end
        shell.BackgroundColor3=P.bg;shell.BackgroundTransparency=.1
        local layer=make(isSurface and "CanvasGroup" or "Frame",isSurface and shell.Parent or shell,isSurface and surfaceName or "ObsidianLiquid",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,BorderSizePixel=0,ClipsDescendants=true,ZIndex=0,Active=false})
        rounded(layer,8)
        if isSurface then
            -- A sibling surface cannot change the dock's AutomaticSize or inherit its padding.
            local alpha=shell.BackgroundTransparency
            local painting=false
            local function fitBounds()
                if not alive or not layer.Parent or not shell.Parent then return end
                local factor,node=1,shell.Parent
                while node and node~=gui do
                    local scale=node:FindFirstChildOfClass("UIScale")
                    if scale then factor*=scale.Scale end
                    node=node.Parent
                end
                factor=math.max(.001,factor)
                local parentOrigin=shell.Parent:IsA("GuiObject") and shell.Parent.AbsolutePosition or gui.AbsolutePosition
                local pos=(shell.AbsolutePosition-parentOrigin)/factor
                local size=shell.AbsoluteSize/factor
                layer.Position=UDim2.fromOffset(pos.X,pos.Y)
                layer.Size=UDim2.fromOffset(size.X,size.Y)
                layer.ZIndex=math.max(0,shell.ZIndex-1)
                layer.Visible=shell.Visible
                layer.BackgroundColor3=shell.BackgroundColor3
                layer.BackgroundTransparency=alpha
                local radius=shell:FindFirstChildOfClass("UICorner")
                local ownScale=shell:FindFirstChildOfClass("UIScale")
                if radius then layer.Corner.CornerRadius=UDim.new(radius.CornerRadius.Scale,radius.CornerRadius.Offset*(ownScale and ownScale.Scale or 1)) end
            end
            surfaceRestores[#surfaceRestores+1]=function() if shell.Parent then shell.BackgroundTransparency=alpha end end
            connect(shell:GetPropertyChangedSignal("BackgroundTransparency"),function()
                if painting then return end
                alpha=shell.BackgroundTransparency
                painting=true;shell.BackgroundTransparency=1;painting=false
                fitBounds()
            end)
            for _,property in ipairs({"AbsoluteSize","AbsolutePosition","Visible","ZIndex","BackgroundColor3"}) do connect(shell:GetPropertyChangedSignal(property),fitBounds) end
            painting=true;shell.BackgroundTransparency=1;painting=false
            fitBounds()
        end
        local image=make("ImageLabel",layer,"MetallicWaves",{Size=isSurface and UDim2.fromScale(1,1) or UDim2.fromScale(1.35,1.35),Position=isSurface and UDim2.new() or UDim2.fromScale(-.16,-.16),BackgroundTransparency=1,ImageTransparency=.04,ScaleType=Enum.ScaleType.Crop,ClipsDescendants=isSurface,ZIndex=0,Active=false})
        if content then image.ImageContent=content end
        -- Gradient ribbons remain visible when editable images are unavailable.
        local ribbons=make("Frame",image,"FallbackWaves",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,ClipsDescendants=isSurface,ZIndex=0,Visible=content==nil})
        for i=1,9 do
            local band=make("Frame",ribbons,"Fold"..i,{Size=UDim2.fromScale(1.8,.14),Position=UDim2.fromScale(-.4,(i-1)/7-.15),Rotation=isSurface and 0 or -27+i*1.1,BackgroundColor3=Color3.fromRGB(85,85,91),BackgroundTransparency=.32,BorderSizePixel=0,ZIndex=0})
            rounded(band,90)
            make("UIGradient",band,"FoldShade",{Rotation=90,Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.47,.3),NumberSequenceKeypoint.new(.56,.85),NumberSequenceKeypoint.new(1,1)})})
        end
        local veil=make("Frame",layer,"Readability",{Size=UDim2.fromScale(1,1),BackgroundColor3=P.bg,BackgroundTransparency=.72,BorderSizePixel=0,ZIndex=0})
        make("UIGradient",veil,"ObsidianShade",{Color=ColorSequence.new(P.bg,P.elevated),Rotation=100,Transparency=NumberSequence.new(.12,.34)})
        local motion
        if isSurface then
            local sheen=make("UIGradient",image,"MetallicSheen",{Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(155,155,160)),ColorSequenceKeypoint.new(.5,Color3.new(1,1,1)),ColorSequenceKeypoint.new(1,Color3.fromRGB(175,175,180))}),Rotation=35,Offset=Vector2.new(-.35,0)})
            motion=TweenService:Create(sheen,TweenInfo.new(24,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),{Offset=Vector2.new(.35,0)})
        else
            motion=TweenService:Create(image,TweenInfo.new(24,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),{Position=UDim2.fromScale(-.08,-.12),Rotation=3})
        end
        motions[#motions+1]=motion;motion:Play()
        connect(shell:GetPropertyChangedSignal("Visible"),function()
            if shell.Visible then motion:Play() else motion:Pause() end
        end)
        return layer
    end
    local mainLayer=liquid(main)
    local dockLayer=liquid(dock)
    local islandLayer=liquid(island)
    local function clearBackground()
        for _,t in ipairs(motions) do t:Cancel() end
        if mainLayer then mainLayer:Destroy() end;if dockLayer then dockLayer:Destroy() end;if islandLayer then islandLayer:Destroy() end
        for backdrop,visible in pairs(backdrops) do if backdrop.Parent then backdrop.Visible=visible end end
        if editable then editable:Destroy() end
        for _,restore in ipairs(surfaceRestores) do restore() end
    end
    if ctx.backgroundOnly then
        local function stop()
            if not alive then return end;alive=false
            for _,c in ipairs(jobs) do c:Disconnect() end
            clearBackground()
        end
        connect(gui.Destroying,stop)
        return {Stop=stop,Palette=P,DockLayer=dockLayer,IslandLayer=islandLayer,TextureMode=content and "EditableImage" or "Gradient ribbons"}
    end
    local stack=make("Frame",gui,"ObsidianToasts",{AnchorPoint=Vector2.new(1,1),Position=UDim2.new(1,-20,1,-20),Size=UDim2.fromOffset(330,500),BackgroundTransparency=1,ZIndex=500,ClipsDescendants=false})
    make("UIListLayout",stack,"Stack",{Padding=UDim.new(0,10),SortOrder=Enum.SortOrder.LayoutOrder,VerticalAlignment=Enum.VerticalAlignment.Bottom,HorizontalAlignment=Enum.HorizontalAlignment.Right})
    local recent={}
    local function dismiss(card,immediate)
        if card.closing then return end
        card.closing=true
        for _,t in ipairs(card.tweens) do t:Cancel() end
        if not immediate and card.body.Parent then
            animate(card.body,.22,{Position=UDim2.fromOffset(36,0),GroupTransparency=1})
            task.delay(.23,function() if card.slot.Parent then card.slot:Destroy() end end)
        else card.slot:Destroy() end
        local index=table.find(cards,card);if index then table.remove(cards,index) end
    end
    local function fit()
        local size=gui.AbsoluteSize
        stack.Size=UDim2.fromOffset(math.min(330,math.max(120,size.X-32)),math.max(80,size.Y-40))
        local limit=math.clamp(math.floor((size.Y-40)/106),1,4)
        while #cards>limit do dismiss(cards[1],true) end
    end
    local function Notify(title,description,duration)
        if not alive or not gui.Parent then return end
        title=tostring(title or "Obsidian"):sub(1,100)
        description=tostring(description or ""):sub(1,550)
        duration=tonumber(duration) or 4
        if duration~=duration then duration=4 end
        duration=math.clamp(duration,1,20)
        local key=title.."\0"..description
        if recent[key] and os.clock()-recent[key]<.8 then return end
        recent[key]=os.clock()
        for k,clock in pairs(recent) do if os.clock()-clock>20 then recent[k]=nil end end
        sequence+=1
        local slot=make("Frame",stack,"Toast"..sequence,{Size=UDim2.new(1,0,0,96),BackgroundTransparency=1,LayoutOrder=sequence,ZIndex=500})
        local body=make("CanvasGroup",slot,"Card",{Size=UDim2.fromScale(1,1),Position=UDim2.fromOffset(64,0),BackgroundColor3=P.elevated,BorderSizePixel=0,GroupTransparency=1,ClipsDescendants=true,ZIndex=501})
        rounded(body,10)
        make("UIStroke",body,"Border",{Color=P.border,Thickness=1,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
        make("TextLabel",body,"Title",{Text=title,RichText=false,TextColor3=P.text,Font=Enum.Font.GothamBold,TextSize=12,TextXAlignment=Enum.TextXAlignment.Left,TextTruncate=Enum.TextTruncate.AtEnd,BackgroundTransparency=1,Position=UDim2.fromOffset(14,10),Size=UDim2.new(1,-48,0,20),ZIndex=502})
        make("TextLabel",body,"Description",{Text=description,RichText=false,TextColor3=P.secondary,Font=Enum.Font.GothamMedium,TextSize=11,TextWrapped=true,TextTruncate=Enum.TextTruncate.AtEnd,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,BackgroundTransparency=1,Position=UDim2.fromOffset(14,34),Size=UDim2.new(1,-28,0,44),ZIndex=502})
        local progress=make("Frame",body,"Progress",{Position=UDim2.new(0,0,1,-3),Size=UDim2.new(1,0,0,3),BackgroundColor3=P.accent,BorderSizePixel=0,ZIndex=502})
        local close=make("TextButton",body,"Dismiss",{Text="x",TextColor3=P.muted,TextSize=12,Font=Enum.Font.GothamMedium,BackgroundTransparency=1,Position=UDim2.new(1,-30,0,6),Size=UDim2.fromOffset(24,24),ZIndex=503})
        local card={slot=slot,body=body,tweens={},closing=false};cards[#cards+1]=card
        card.tweens[1]=animate(body,.32,{Position=UDim2.new(),GroupTransparency=0})
        card.tweens[2]=TweenService:Create(progress,TweenInfo.new(duration,Enum.EasingStyle.Linear),{Size=UDim2.new(0,0,0,3)})
        card.tweens[2]:Play()
        close.Activated:Once(function() dismiss(card) end)
        task.delay(duration,function() if alive then dismiss(card) end end)
        fit()
        return function() if alive then dismiss(card) end end
    end
    Config.Notify=Notify
    local environment=ctx.environment or _G
    local previousGlobal=environment.Notify
    environment.Notify=Notify
    local function notifyAdapter(message,kind)
        local revision=Config.historyRevision
        if oldNotify then oldNotify(message,kind) end
        if oldNotify and revision==Config.historyRevision then return end
        local title=(kind=="warning" or kind=="error") and "Action impossible" or "Obsidian"
        Notify(title,message,(kind=="warning" or kind=="error") and 6 or 4)
    end
    Config.notify=notifyAdapter
    local applyAdapter
    if oldApply and Config.bind then
        Config.bind("obsidian.themeRevision",function() return 1 end,function(value) assert(value==1,"Unknown Obsidian revision") end)
        applyAdapter=function(snapshot)
            if type(snapshot)=="table" and type(snapshot.values)=="table" and snapshot.values["obsidian.themeRevision"]~=1 then
                local values=table.clone(snapshot.values)
                values["interface.opacity"]=90
                values["obsidian.themeRevision"]=1
                snapshot={version=snapshot.version,values=values}
            end
            return oldApply(snapshot)
        end
        Config.apply=applyAdapter
    end
    local persistAdapter
    if oldPersist then
        persistAdapter=function(...)
            local ok,result=pcall(oldPersist,...)
            local success=ok and result==true
            Notify(success and "Configuration sauvegardée" or "Sauvegarde impossible",success and "Ton profil a été enregistré." or "Le stockage local est indisponible.",4)
            return success
        end
        Config.persist=persistAdapter
    end
    connect(gui:GetPropertyChangedSignal("AbsoluteSize"),fit)
    fit()
    local function stop()
        if not alive then return end;alive=false
        for _,c in ipairs(jobs) do c:Disconnect() end
        clearBackground()
        for i=#cards,1,-1 do dismiss(cards[i],true) end
        stack:Destroy()
        if environment.Notify==Notify then environment.Notify=previousGlobal end
        if Config.notify==notifyAdapter then Config.notify=oldNotify end
        if Config.apply==applyAdapter then Config.apply=oldApply end
        if Config.persist==persistAdapter then Config.persist=oldPersist end
        if Config.Notify==Notify then Config.Notify=nil end
    end
    connect(gui.Destroying,stop)
    return {Stop=stop,Notify=Notify,Palette=P,TextureMode=content and "EditableImage" or "Gradient ribbons"}
end

]=====],"@ObsidianPresentation.lua"))()
        Config.obsidian_presentation=install({Config=Config,gui=gui,main=main,dock=dock,environment=environment})
    end
    do
        local install=assert(loadstring([=====[
-- Local presentation only. Message bodies, identity and delivery are unchanged.
return function(ctx)
    local service=game:GetService("TextChatService")
    local player,Config=ctx.player,ctx.Config
    local originalName,originalDisplay=ctx.originalName,ctx.originalDisplay
    local connections,roots={},{}
    local watched=setmetatable({},{__mode="k"})
    local saved=setmetatable({},{__mode="k"})
    local alive,painting=true,false
    local function connect(signal,fn)
        local c=signal:Connect(fn);connections[#connections+1]=c;return c
    end
    local function escape(text)
        return (text:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;"):gsub('"',"&quot;" ):gsub("'","&apos;"))
    end
    local function replaceNames(text,nickname,rich)
        local replacement=rich and escape(nickname) or nickname
        -- Replace both names in a single pass so aliases containing a name survive.
        local needles={originalName,originalDisplay}
        if #needles[2]>#needles[1] then needles[1],needles[2]=needles[2],needles[1] end
        local function segment(s)
            local parts,pos={},1
            while pos<=#s do
                local bestFirst,bestLast
                for _,needle in ipairs(needles) do if needle~="" then
                    local first,last=s:find(needle,pos,true)
                    if first and (not bestFirst or first<bestFirst or first==bestFirst and last>bestLast) then bestFirst,bestLast=first,last end
                end end
                if not bestFirst then parts[#parts+1]=s:sub(pos);break end
                parts[#parts+1]=s:sub(pos,bestFirst-1);parts[#parts+1]=replacement;pos=bestLast+1
            end
            return table.concat(parts)
        end
        if not rich then return segment(text) end
        local out,pos={},1
        while true do
            local first,last=text:find("<[^>]*>",pos)
            if not first then out[#out+1]=segment(text:sub(pos));break end
            out[#out+1]=segment(text:sub(pos,first-1));out[#out+1]=text:sub(first,last);pos=last+1
        end
        return table.concat(out)
    end
    local function prefix(message)
        if not alive or not message.TextSource or message.TextSource.UserId~=player.UserId then return end
        local nick=ctx.getNickname()
        if nick=="" then return end
        local result=Instance.new("TextChatMessageProperties")
        result.PrefixText=replaceNames(message.PrefixText,nick,true)
        if Config.chatPrefixDecorator then
            local ok,value=pcall(Config.chatPrefixDecorator,message,result.PrefixText)
            if ok and type(value)=="string" then result.PrefixText=value end
        end
        return result
    end
    -- Roblox exposes a single write-only callback, not an RBXScriptSignal.
    -- A game's existing formatter can cooperate via Config.chatPrefixDecorator.
    local modern=service.ChatVersion==Enum.ChatVersion.TextChatService
    if modern and not ctx.testMode then
        local ok,err=pcall(function() service.OnIncomingMessage=prefix end)
        Config.chatNicknameStatus=ok and "TextChatService" or tostring(err)
    end
    local function ownMessage(item)
        local node=item
        for _=1,14 do
            if not node then break end
            local id=node:GetAttribute("UserId") or node:GetAttribute("SpeakerUserId") or node:GetAttribute("PlayerUserId")
            if tonumber(id)==player.UserId then return true end
            if node:IsA("BillboardGui") and (node.Adornee and player.Character and node.Adornee:IsDescendantOf(player.Character) or player.Character and node:IsDescendantOf(player.Character)) then return true end
            local speaker=node:FindFirstChild("SpeakerName") or node:FindFirstChild("NameButton")
            if speaker and (speaker:IsA("TextLabel") or speaker:IsA("TextButton")) then
                local state=saved[speaker]
                local raw=state and speaker.Text==state.replacement and state.original or speaker.Text
                local plain=raw:gsub("<[^>]*>",""):gsub("[%[%]:%s]","")
                if plain==originalName or plain==originalDisplay then return true end
            end
            node=node.Parent
        end
        return false
    end
    local function scope(item)
        local node=item.Parent
        for _=1,20 do
            if not node then break end
            local name=node.Name:lower()
            if name=="chat" or name=="bubblechat" or name=="chatwindow" then return true end
            if node:IsA("BillboardGui") and player.Character and (node:IsDescendantOf(player.Character) or node.Adornee and node.Adornee:IsDescendantOf(player.Character)) then return true end
            node=node.Parent
        end
        return false
    end
    local function paint(item)
        if not alive or painting or not item.Parent then return end
        local nick=ctx.getNickname()
        local state=saved[item]
        local base=state and item.Text==state.replacement and state.original or item.Text
        if nick=="" then
            if state and item.Text==state.replacement then painting=true;item.Text=state.original;painting=false end
            saved[item]=nil;return
        end
        if not scope(item) then return end
        local name=item.Name:lower()
        local speaker=name=="speakername" or name=="namebutton" or name=="playername"
        local raw=base:gsub("<[^>]*>",""):gsub("[%[%]:%s]","")
        local exact=speaker and (raw==originalName or raw==originalDisplay)
        if not exact and not ownMessage(item) then return end
        local replacement=replaceNames(base,nick,item.RichText)
        saved[item]={original=base,replacement=replacement}
        if item.Text~=replacement then painting=true;item.Text=replacement;painting=false end
    end
    local function watch(item)
        if not (item:IsA("TextLabel") or item:IsA("TextButton")) or not scope(item) or watched[item] then return end
        watched[item]=true
        connect(item:GetPropertyChangedSignal("Text"),function() paint(item) end)
        paint(item)
    end
    local function root(item)
        if not item then return end
        roots[#roots+1]=item
        for _,d in ipairs(item:GetDescendants()) do watch(d) end
        connect(item.DescendantAdded,function(d) task.defer(function() if alive and d.Parent then watch(d) end end) end)
    end
    if not ctx.testMode then
        root(player:FindFirstChildOfClass("PlayerGui"))
        root(player.Character)
        connect(player.CharacterAdded,root)
    end
    local function refresh()
        for item in pairs(watched) do if item.Parent then paint(item) end end
        for _,r in ipairs(roots) do if r.Parent then for _,d in ipairs(r:GetDescendants()) do watch(d) end end end
    end
    Config.refreshChatNickname=refresh
    local function stop()
        if not alive then return end;alive=false;painting=true
        for _,c in ipairs(connections) do c:Disconnect() end
        for item,state in pairs(saved) do if item.Parent and item.Text==state.replacement then item.Text=state.original end end
        -- Inert callback leaves the engine's original prefix untouched after unload.
        -- It avoids erasing a formatter installed later by another LocalScript.
        if Config.refreshChatNickname==refresh then Config.refreshChatNickname=nil end
    end
    connect(ctx.gui.Destroying,stop)
    return {Stop=stop,FormatPrefix=prefix,ReplaceNames=replaceNames,Refresh=refresh}
end

]=====],"@ObsidianChat.lua"))()
        Config.obsidian_chat=install({Config=Config,gui=gui,player=player,originalName=Config.originalChatName,originalDisplay=Config.originalChatDisplayName,getNickname=function() return customNick end})
    end
    do
        local install=assert(loadstring([=====[
-- Client controls for an explicitly installed, authorized experience service.
return function(ctx)
    local Config,C,gui=ctx.Config,ctx.C,ctx.gui
    local make,text,press,slider=ctx.make,ctx.text,ctx.press,ctx.slider
    local input=game:GetService("UserInputService")
    local run=game:GetService("RunService")
    local Players=game:GetService("Players")
    local player=Players.LocalPlayer
    local alive=true
    local connections,searchRows={},{}
    local service,ready,busy=nil,false,false
    local state={climb=false,spin=false,climbSpeed=25,spinSpeed=30}
    local dirty,elapsed=false,0
    local function connect(signal,fn)
        local c=signal:Connect(fn);connections[#connections+1]=c;return c
    end
    local function notice(title,body,seconds) if Config.Notify then Config.Notify(title,body,seconds) end end
    local messages={forbidden="Ce compte n'est pas autorisé par le serveur.",rate_limited="Réessaie dans un instant.",invalid_username="Entre un nom de compte Roblox valide.",unknown_user="Aucun compte ne correspond à ce pseudo.",unavailable="Session inaccessible : hors ligne, masquée, privée ou autre expérience.",teleport_failed="La téléportation a été refusée.",timeout="Le serveur ne répond pas.",missing="Installe main.lua comme Script serveur dans ton propre jeu."}
    local function invoke(action,data,callback)
        if not service or not service.Parent then callback({ok=false,code="missing"});return end
        local done=false
        task.delay(12,function() if alive and not done then done=true;callback({ok=false,code="timeout"}) end end)
        task.spawn(function()
            local ok,result=pcall(service.InvokeServer,service,action,data)
            if done or not alive then return end;done=true
            callback(ok and type(result)=="table" and result or {ok=false,code="missing"})
        end)
    end
    local function card(parent,name,height,order)
        local row=make("Frame",parent,name,{Size=UDim2.new(1,-4,0,height),LayoutOrder=order,BackgroundColor3=C.surface,BorderSizePixel=0})
        row:SetAttribute("ObsidianManaged",true)
        make("UICorner",row,"Corner",{CornerRadius=UDim.new(0,8)})
        make("UIStroke",row,"Border",{Color=C.line,Thickness=1,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
        return row
    end
    local function index(row,title,page,category)
        searchRows[#searchRows+1]={row=row,title=title,page=page,id="obsidian."..row.Name,search=Config.normalizeSearch(title.." obsidian "..(category or "")),reveal=function()
            ctx.openPage(page)
            if page=="Main" and Config.revealPersonalRow then Config.revealPersonalRow(row) end
        end}
        row:SetAttribute("OptionTooltip",title)
        if page=="Main" and Config.registerPersonalRow then Config.registerPersonalRow(row,"Mouvement") end
    end
    local movement=ctx.pages.Main:FindFirstChildOfClass("ScrollingFrame") or ctx.pages.Main
    local combat=ctx.pages.Aim:FindFirstChild("AimbotList",true) or ctx.pages.Aim:FindFirstChildWhichIsA("ScrollingFrame",true)
    assert(combat,"Combat scrolling container is unavailable")
    local status=card(movement,"ObsidianMovementStatus",52,190)
    text(status,"Title","MOUVEMENT · TON EXPÉRIENCE",11,UDim2.fromOffset(12,5),UDim2.new(1,-24,0,20))
    local statusText=text(status,"Status",messages.missing,10,UDim2.fromOffset(12,27),UDim2.new(1,-24,0,20),C.muted)
    index(status,"Service de mouvement", "Main","spider spin serveur")
    local buttons={}
    local function paint()
        for key,b in pairs(buttons) do
            local on=state[key]
            b.Text=on and "ON" or "OFF";b:SetAttribute("Checked",on)
        end
    end
    local function setFeature(key,value)
        value=Config.boolean(value)
        if value and not ready then notice("Serveur requis",messages.missing,5);paint();return end
        if state[key]==value then return end
        state[key]=value;dirty=true;paint()
        notice(key=="climb" and "Spider / Wall Climb" or "Spin",value and "Activé dans ton expérience." or "Désactivé.",3)
    end
    for i,spec in ipairs({{"climb","Spider / Wall Climb"},{"spin","Spin"}}) do
        local key,title=spec[1],spec[2]
        local row=card(movement,"Obsidian_"..key,40,190+i*3)
        text(row,"Title",title,12,UDim2.fromOffset(12,0),UDim2.new(1,-72,1,0))
        local b=press(row,"Toggle","OFF",UDim2.fromOffset(44,24),UDim2.new(1,-56,.5,-12),function() setFeature(key,not state[key]) end)
        b:SetAttribute("SwitchControl",true);buttons[key]=b
        Config.bind("obsidian."..key,function() return state[key] end,function(value) setFeature(key,value) end)
        index(row,title,"Main","wall climb spin rotation")
    end
    for _,spec in ipairs({{"climbSpeed","Climb Speed",5,60,25,194},{"spinSpeed","Spin Speed",10,100,30,197}}) do
        local key=spec[1]
        local control=slider(movement,"Obsidian_"..key,spec[2],spec[3],spec[4],spec[5],spec[6],function(value) state[key]=value;dirty=true end)
        Config.bind("obsidian."..key,function() return state[key] end,function(value)
            value=Config.number(value,spec[3],spec[4]);state[key]=value;dirty=true;control.set(value,false)
        end)
        index(control.row,spec[2],"Main","mouvement vitesse")
    end
    local function discover()
        local folder=game:GetService("ReplicatedStorage"):FindFirstChild("TiagoObsidianService")
        local endpoint=folder and folder:GetAttribute("Version")==1 and folder:FindFirstChild("Request")
        if not endpoint or not endpoint:IsA("RemoteFunction") then return end
        service=endpoint
        invoke("hello",nil,function(result)
            ready=result.ok==true and result.version==1
            statusText.Text=ready and "Serveur connecté · contrôles disponibles." or messages[result.code] or messages.missing
        end)
    end
    discover()
    connect(game:GetService("ReplicatedStorage").ChildAdded,function(child) if child.Name=="TiagoObsidianService" then task.defer(discover) end end)
    connect(run.Heartbeat,function(dt)
        elapsed+=dt
        if busy or not ready or elapsed<((dirty or state.climb) and .2 or 1) then return end
        elapsed=0
        if not dirty and not state.climb and not state.spin then return end
        busy=true;dirty=false
        local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
        local direction=humanoid and humanoid.MoveDirection or Vector3.zero
        invoke("movement",{climb=state.climb,spin=state.spin,climbSpeed=state.climbSpeed,spinSpeed=state.spinSpeed,direction=direction},function(result)
            busy=false
            if not result.ok then
                ready=false;state.climb=false;state.spin=false;paint()
                statusText.Text=messages[result.code] or messages.missing
                notice("Mouvement interrompu",statusText.Text,5)
            end
        end)
    end)
    connect(player.CharacterAdded,function() state.climb=false;state.spin=false;dirty=true;paint() end)
    -- This simulator delays two UI dots. It never changes physical replication.
    local demoOn,delayMs,demoKey,capturing=false,150,"None",false
    local demo=card(combat,"ObsidianLatencyPreview",110,210)
    demo:SetAttribute("CombatCommon",true)
    text(demo,"Title","Aperçu de latence",12,UDim2.fromOffset(12,6),UDim2.new(1,-84,0,22))
    text(demo,"Hint","Simulation visuelle locale · aucun Fake Lag réseau",10,UDim2.fromOffset(12,34),UDim2.new(1,-24,0,18),C.muted)
    local demoButton
    local function setDemo(value)
        demoOn=Config.boolean(value);demoButton.Text=demoOn and "ON" or "OFF";demoButton:SetAttribute("Checked",demoOn)
    end
    demoButton=press(demo,"Toggle","OFF",UDim2.fromOffset(44,24),UDim2.new(1,-56,0,7),function() setDemo(not demoOn) end)
    demoButton:SetAttribute("SwitchControl",true)
    local line=make("Frame",demo,"Track",{Position=UDim2.fromOffset(16,73),Size=UDim2.new(1,-32,0,2),BackgroundColor3=C.line,BorderSizePixel=0})
    local live=make("Frame",line,"Client",{Size=UDim2.fromOffset(8,8),AnchorPoint=Vector2.new(.5,.5),BackgroundColor3=C.text,BorderSizePixel=0})
    local delayed=make("Frame",line,"Delayed",{Size=UDim2.fromOffset(8,8),AnchorPoint=Vector2.new(.5,.5),BackgroundColor3=C.muted,BorderSizePixel=0})
    make("UICorner",live,"Corner",{CornerRadius=UDim.new(1,0)});make("UICorner",delayed,"Corner",{CornerRadius=UDim.new(1,0)})
    local delayControl=slider(combat,"ObsidianLatencyDelay","Délai de l'aperçu (ms)",50,500,150,211,function(value) delayMs=value end)
    delayControl.row:SetAttribute("CombatCommon",true)
    local keyRow=card(combat,"ObsidianLatencyKey",36,212)
    keyRow:SetAttribute("CombatCommon",true)
    local keyButton
    keyButton=press(keyRow,"Key","Raccourci : aucun",UDim2.fromScale(1,1),UDim2.new(),function()
        capturing=true;Config.shortcutCapturing=true;keyButton.Text="Appuie sur une touche · Échap annule"
    end)
    local function finishKey()
        capturing=false;Config.shortcutCapturing=false;Config.shortcutCaptureUntil=os.clock()+.2
        keyButton.Text="Raccourci : "..(demoKey=="None" and "aucun" or demoKey)
    end
    connect(input.InputBegan,function(event,processed)
        if capturing then
            if event.UserInputType~=Enum.UserInputType.Keyboard then return end
            if event.KeyCode~=Enum.KeyCode.Escape then demoKey=event.KeyCode==Enum.KeyCode.Backspace and "None" or event.KeyCode.Name end
            finishKey();return
        end
        if not processed and not input:GetFocusedTextBox() and not Config.shortcutCapturing and os.clock()>=(Config.shortcutCaptureUntil or 0) and demoKey~="None" and event.KeyCode.Name==demoKey then setDemo(not demoOn) end
    end)
    Config.bind("obsidian.latencyPreview",function() return demoOn end,setDemo)
    Config.bind("obsidian.latencyDelay",function() return delayMs end,function(value) delayMs=Config.number(value,50,500);delayControl.set(delayMs,false) end)
    Config.bind("obsidian.latencyKey",function() return demoKey end,function(value)
        assert(value=="None" or type(value)=="string" and Enum.KeyCode[value],"Invalid key")
        demoKey=value;finishKey()
    end)
    local clock=0
    connect(run.RenderStepped,function(dt)
        if not demoOn or not demo.Visible or not ctx.pages.Aim.Visible or not ctx.main.Visible then return end
        clock+=dt
        live.Position=UDim2.fromScale(.5+.45*math.sin(clock*2),.5)
        delayed.Position=UDim2.fromScale(.5+.45*math.sin((clock-delayMs/1000)*2),.5)
    end)
    index(demo,"Aperçu de latence","Aim","delay simulation")
    index(delayControl.row,"Délai de l'aperçu","Aim","delay ms")
    index(keyRow,"Raccourci de l'aperçu","Aim","keybind")
    -- Join lookup uses public friend presence or the installed server endpoint.
    local join=card(ctx.profileList,"ObsidianJoinUsername",128,4)
    text(join,"Title","Rejoindre un joueur par pseudo",12,UDim2.fromOffset(12,8),UDim2.new(1,-24,0,22))
    local box=make("TextBox",join,"Username",{Text="",PlaceholderText="Nom de compte Roblox",ClearTextOnFocus=false,Position=UDim2.fromOffset(12,40),Size=UDim2.new(1,-116,0,32),BackgroundColor3=C.bg,TextColor3=C.text,PlaceholderColor3=C.muted,BorderSizePixel=0,TextSize=12,Font=Enum.Font.GothamMedium,TextXAlignment=Enum.TextXAlignment.Left})
    make("UICorner",box,"Corner",{CornerRadius=UDim.new(0,6)})
    make("UIPadding",box,"Inset",{PaddingLeft=UDim.new(0,9),PaddingRight=UDim.new(0,6)})
    local joinStatus=text(join,"JoinStatus","L'accès dépend de la confidentialité Roblox.",10,UDim2.fromOffset(12,82),UDim2.new(1,-24,0,36),C.muted)
    joinStatus.TextWrapped=true
    local joining,joinSequence=false,0
    local joinButton
    local function done(result,token)
        if not alive or token~=joinSequence then return end
        joining=false;joinButton.Text="Rejoindre"
        local msg=result.code=="already_here" and "Ce joueur est déjà dans ton serveur." or result.code=="started" and "Téléportation demandée." or messages[result.code] or "Session indisponible."
        joinStatus.Text=msg;notice("Rejoindre un joueur",msg,result.ok and 4 or 6)
    end
    local function joinUser()
        if joining then return end
        local username=box.Text:match("^%s*@?(.-)%s*$") or ""
        if #username<3 or #username>20 or not username:match("^[%w_]+$") then notice("Pseudo invalide",messages.invalid_username,4);return end
        joining=true;joinSequence+=1;local token=joinSequence
        joinButton.Text="Recherche…";joinStatus.Text="Recherche d'une session accessible…"
        task.delay(14,function() if alive and joining and token==joinSequence then done({ok=false,code="timeout"},token);joinSequence+=1 end end)
        if ready then invoke("join",{username=username},function(result) done(result,token) end);return end
        task.spawn(function()
            local ok,id=pcall(Players.GetUserIdFromNameAsync,Players,username)
            if not alive or token~=joinSequence then return end
            if not ok then done({ok=false,code="unknown_user"},token);return end
            if Players:GetPlayerByUserId(id) then done({ok=true,code="already_here"},token);return end
            local got,list=pcall(player.GetFriendsOnline,player,200)
            if not alive or token~=joinSequence then return end
            if got then for _,friend in ipairs(list) do
                if friend.VisitorId==id and tonumber(friend.PlaceId) and type(friend.GameId)=="string" and friend.GameId~="" then
                    local moved=pcall(function() game:GetService("TeleportService"):TeleportToPlaceInstance(friend.PlaceId,friend.GameId,player) end)
                    done({ok=moved,code=moved and "started" or "teleport_failed"},token);return
                end
            end end
            done({ok=false,code="unavailable"},token)
        end)
    end
    joinButton=press(join,"Join","Rejoindre",UDim2.fromOffset(88,32),UDim2.new(1,-100,0,40),joinUser)
    connect(box.FocusLost,function(enter) if enter then joinUser() end end)
    connect(game:GetService("TeleportService").TeleportInitFailed,function(who,_,message)
        if who==player then joinSequence+=1;joining=false;joinButton.Text="Rejoindre";joinStatus.Text="Téléportation refusée.";notice("Téléportation refusée",tostring(message):sub(1,180),6) end
    end)
    index(join,"Rejoindre un joueur par pseudo","Profil","join username ami")
    local previousSearch=Config.searchEntries
    Config.searchEntries=function()
        local entries=previousSearch and previousSearch() or {}
        for _,entry in ipairs(searchRows) do entries[#entries+1]=entry end
        return entries
    end
    local function stop()
        if not alive then return end;alive=false
        if capturing then Config.shortcutCapturing=false end
        for _,c in ipairs(connections) do c:Disconnect() end
        if service and ready then task.spawn(function() pcall(service.InvokeServer,service,"stop") end) end
    end
    connect(gui.Destroying,stop)
    return {Stop=stop,State=state,Join=joinUser}
end

]=====],"@ObsidianControls.lua"))()
        Config.obsidian_controls=install({Config=Config,C=C,gui=gui,main=main,pages=pages,profileList=profileList,make=make,text=text,press=press,slider=slider,openPage=function(name) selectTab(name,table.find(tabNames,name)) end})
    end
    gui:SetAttribute("VisualTheme","Obsidian")
    -- OBSIDIAN_UPGRADE_END
	refreshWindowFit();selectTab("Profil")
	end

end)()

selectTab("Profil", 1)
task.defer(function() Config.startLocalPersistence(gui,player,RunService) end)
]========]
local TIAGO_BOOTSTRAP=[=======[
local payload,bootstrap=...
local environment=type(getgenv)=="function" and getgenv() or _G
local source="local TIAGO_CLIENT_SOURCE="..string.format("%q",payload).."\nlocal TIAGO_BOOTSTRAP="..string.format("%q",bootstrap).."\nreturn assert(loadstring(TIAGO_BOOTSTRAP, '@TiagoBootstrap'))(TIAGO_CLIENT_SOURCE,TIAGO_BOOTSTRAP)\n"
environment.TiagoUISource=source
local chunk,message=loadstring(payload,"@main.lua")
assert(chunk,message)
return chunk()
]=======]
return assert(loadstring(TIAGO_BOOTSTRAP,"@TiagoBootstrap"))(TIAGO_CLIENT_SOURCE,TIAGO_BOOTSTRAP)
