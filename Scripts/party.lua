local Party={}
Party.__index=Party
local function valid(o) return o and o:IsValid() end
local identityClass=StaticFindObject("/Script/VallhundGame.OL_VaesenIdentitySubsystem")
local library=StaticFindObject("/Script/Engine.Default__SubsystemBlueprintLibrary")
local registrarClass=StaticFindObject("/Script/OLWorldMap.OL_MarkerRegistrarComponent")

function Party.new()
    return setmetatable({states={},nextRoster=0},Party)
end

function Party:readRoster(gs)
    local states={}
    gs.PlayerArray:ForEach(function(_,entry)
        local state=entry:get()
        if valid(state) and not state.bIsABot then states[#states+1]={state=state} end
    end)
    self.states=states
    if #states<=1 then return end
    if not valid(self.identity) and valid(identityClass) and valid(library) then
        self.identity=library:GetWorldSubsystem(gs,identityClass)
    end
    for _,entry in ipairs(states) do
        if valid(self.identity) then
            local id=self.identity:FindPlayerIdentity(entry.state)
            if valid(id) then entry.name=id:GetDisplayName():ToString() end
        end
        local pawn=entry.state:GetPawn()
        if valid(pawn) and valid(registrarClass) then
            local component=pawn:GetComponentByClass(registrarClass)
            if valid(component) then entry.handle=component:GetActiveHandle().ID end
        end
    end
end

function Party:update(chart,gs,manager,pawn,uv,now)
    if now>=self.nextRoster then
        self.nextRoster=now+1
        self:readRoster(gs)
    end
    if #self.states<=1 then chart:finishPins(0);return end
    local me=pawn:GetAddress()
    local count=0
    local missing
    local unresolved=0
    local function add(name,loc)
        local at=manager:GetUVPositionFromWorldLocation(loc)
        count=count+1
        chart:pin(count,name,at.X-uv.X,at.Y-uv.Y)
    end
    for _,entry in ipairs(self.states) do
        if valid(entry.state) then
            local p=entry.state:GetPawn()
            if valid(p) then
                if p:GetAddress()~=me then add(entry.name or entry.state:GetPlayerName():ToString(),p:K2_GetActorLocation()) end
            else
                if entry.name and entry.name~="" then
                    missing=missing or {}
                    missing[entry.name]=(missing[entry.name] or 0)+1
                else
                    unresolved=unresolved+1
                end
            end
        end
    end
    -- Match distant markers to players who are still in the session. Gnome
    -- names can differ from account names, and two gnomes can share a bed.
    if missing or unresolved>0 then
        local known,remaining={},{}
        for _,entry in ipairs(self.states) do
            if entry.handle and valid(entry.state) and valid(entry.state:GetPawn()) then known[entry.handle]=true end
        end
        for _,pin in ipairs(chart.markers.players or {}) do
            if not known[pin.id] then
                if missing and (missing[pin.name] or 0)>0 then
                    add(pin.name,pin.loc)
                    missing[pin.name]=missing[pin.name]-1
                elseif unresolved>0 then
                    remaining[#remaining+1]=pin
                end
            end
        end
        if #remaining==unresolved then
            for _,pin in ipairs(remaining) do add(pin.name,pin.loc) end
        end
    end
    chart:finishPins(count)
end
return Party
