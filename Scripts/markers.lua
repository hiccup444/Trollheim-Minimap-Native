local Markers={}
Markers.__index=Markers

local function valid(o) return o and o:IsValid() end
local function tag(t) return t.TagName:ToString() end
local providerClass=StaticFindObject("/Script/VallhundGame.OL_QuestProviderComponent")
local providers={}
local function remember(o) providers[o:GetAddress()]=o end
if valid(providerClass) then pcall(NotifyOnNewObject,"/Script/VallhundGame.OL_QuestProviderComponent",remember) end
for _,o in ipairs(FindAllOf("OL_QuestProviderComponent") or {}) do remember(o) end

local visibilityBase=StaticFindObject("/Script/OLWorldMap.OL_MarkerFeature_VisibilityBase")
local kinds={}
for _,name in ipairs({"HideInFogOfWar","QuestTrackerVisibility","AddToUILegend","Icon","Area"}) do
    kinds[name]=StaticFindObject("/Script/VallhundGame.OL_MarkerFeature_"..name)
end
-- Features of a given Unreal class share their type, but their icon and
-- visibility can change. Cache the type and keep reading the actual instance.
local classKinds={}
local function featureKind(feature)
    local address=feature:GetClass():GetAddress()
    local kind=classKinds[address]
    if kind then return kind end
    for name,base in pairs(kinds) do
        if valid(base) and feature:IsA(base) then kind=name;break end
    end
    kind=kind or (valid(visibilityBase) and feature:IsA(visibilityBase) and "OtherVisibility" or "Other")
    classKinds[address]=kind
    return kind
end

local fogLibrary=StaticFindObject("/Script/OLFogOfWar.Default__OL_FogOfWarSubsystem")
local subsystemLibrary=StaticFindObject("/Script/Engine.Default__SubsystemBlueprintLibrary")
local questClass=StaticFindObject("/Script/SaltyQuestEditorRuntime.OL_QuestStateSubsystem")
local fallback="/Game/UI/Icons/Pins/New/T_MapPin_Marker_Active_UI.T_MapPin_Marker_Active_UI"
local function asset(ref)
    local path=ref:GetObjectID():GetAssetPathName():ToString()
    if path~="None" and path~="" then return path end
end

function Markers.new(chart,keyForTag,readPayload)
    return setmetatable({chart=chart,keyForTag=keyForTag,readPayload=readPayload,rows={},icons={},areas={},textures={},nextRead=0},Markers)
end

local function add(rows,manager,location,path,key,goal,radius,area)
    local at=manager:GetUVPositionFromWorldLocation(location)
    rows[#rows+1]={x=at.X,y=at.Y,path=path,key=key,goal=goal,radius=radius,area=area}
end

function Markers:readMarker(scan,manager,marker,values)
    local key=self.keyForTag(tag(marker.CategoryTag))
    if not values[key] then return end
    if key=="players" then
        local loc=marker.Location
        scan.players[#scan.players+1]={id=marker.Handle.ID,name=marker.DisplayName:ToString(),loc={X=loc.X,Y=loc.Y,Z=loc.Z}}
        return
    end
    local goal=key=="searchAreas" and 2 or key=="questObjectives" and 3 or nil
    local path,area,radius,questTag
    if #marker.Payloads>0 then radius,questTag=self.readPayload(marker) end
    local features=marker.Features
    for j=1,#features do
        local f=features[j]
        if valid(f) then
            local kind=featureKind(f)
            if kind=="HideInFogOfWar" then
                if not valid(self.fog) or not self.fog:IsWorldPositionRevealed(marker.Location) then return end
            elseif kind=="QuestTrackerVisibility" then
                goal=3
                local needed=questTag or (f.HasDefaults and tag(f.QuestToTrack.QuestType))
                if not values.questObjectives or scan.tracked=="None" or needed~=scan.tracked then return end
            elseif kind=="Icon" then
                path=asset(f:GetIcon(false)) or asset(f:GetIcon(true))
            elseif kind=="Area" then
                area=asset(f.AreaTexture)
                if radius then radius=radius*f.TextureScaleFactor end
            elseif kind=="OtherVisibility" then return end
        end
    end
    add(scan.rows,manager,marker.Location,path or fallback,key,goal,radius,area)
end

function Markers:readProvider(scan,manager,world,pc,address)
    local p=providers[address]
    if not valid(p) or not valid(providerClass) or not p:IsA(providerClass) then providers[address]=nil;return end
    local owner=p:GetOwner()
    if not valid(owner) or owner.bHidden then return end
    local w=owner:GetWorld()
    if valid(w) and w:GetAddress()==world:GetAddress() and p:WouldTalkProgressQuest(pc) then
        local loc=owner:K2_GetActorLocation()
        if valid(self.fog) and self.fog:IsWorldPositionRevealed(loc) then
            add(scan.rows,manager,loc,"conversation","questNPCs",1)
        end
    end
end

function Markers:readSlice(manager,world,pc,values,now)
    local items=manager.Markers.Items
    local count=#items
    local scan=self.scan
    -- Removing a marker can move the last item into an already-read slot.
    -- Retry once on a changed count. Continuous edits must still reach the HUD.
    local retry=scan and scan.count~=count and not scan.retried
    if not scan or retry then
        if not valid(self.fog) then self.fog=fogLibrary:GetSubsystem(world) end
        if not valid(self.quests) then self.quests=subsystemLibrary:GetWorldSubsystem(world,questClass) end
        scan={rows={},players={},providers={},index=1,providerIndex=1,count=count,retried=retry,
            tracked=valid(self.quests) and tag(self.quests:GetCurrentlyTrackedQuest()) or "None"}
        if values.questNPCs then
            for address in pairs(providers) do scan.providers[#scan.providers+1]=address end
        end
        self.scan=scan
        self.nextRead=now+1
    end
    -- Never retain borrowed array entries across game ticks. Publish the old
    -- and new sets atomically so a partial scan cannot flicker on the HUD.
    if count~=scan.count then scan.changed=true end
    scan.count=math.min(scan.count,count)
    local deadline=os.clock()+.001
    for n=1,32 do
        if scan.index<=scan.count then
            self:readMarker(scan,manager,items[scan.index],values)
            scan.index=scan.index+1
        elseif scan.providerIndex<=#scan.providers then
            self:readProvider(scan,manager,world,pc,scan.providers[scan.providerIndex])
            scan.providerIndex=scan.providerIndex+1
        else
            self.rows,self.players,self.scan=scan.rows,scan.players,nil
            self.nextRead=scan.changed and now+.15 or math.max(self.nextRead,now+.35)
            self.error=nil
            return
        end
        if n%4==0 and os.clock()>=deadline then return end
    end
end

function Markers:poll(manager,world,pc,values,now)
    if not self.scan and now<self.nextRead then return end
    local ok,err=pcall(self.readSlice,self,manager,world,pc,values,now)
    if not ok then
        self.scan=nil
        self.nextRead=now+2
        if self.error~=tostring(err) then
            self.error=tostring(err)
            print("[TrollheimMinimap] Map markers: "..self.error.."\n")
        end
    end
end

local function place(self,pool,index,path,x,y,size,z)
    local chart=self.chart
    local pin=pool[index]
    if not pin then
        if self.newPinsLeft==0 then self.pendingPins=true;return end
        self.newPinsLeft=self.newPinsLeft-1
        local ground,groundSlot
        if pool==self.icons then
            ground,groundSlot=chart:art(chart.clip,"pin_ground")
            groundSlot:SetZOrder(0)
            ground:SetVisibility(1)
        end
        local icon,slot=chart:child(chart.clip,"Image")
        pin={icon=icon,slot=slot,ground=ground,groundSlot=groundSlot}
        pool[index]=pin
    end
    if pin.path~=path then
        local texture=chart.artwork.quest
        if path~="conversation" then
            texture=self.textures[path]
            if texture==nil then
                local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
                texture=sys:LoadAsset_Blocking(sys:Conv_SoftObjPathToSoftObjRef(sys:MakeSoftObjectPath(path)))
                if not valid(texture) then texture=chart.artwork.waypoint end
                local keep=chart:child(chart.resources,"Image")
                keep:SetBrushFromTexture(texture,false)
                self.textures[path]=texture
            end
        end
        pin.icon:SetBrushFromTexture(texture,false)
        pin.path=path
    end
    if pin.size~=size then
        pin.slot:SetSize({X=size,Y=size})
        if pin.groundSlot then pin.groundSlot:SetSize({X=size+3,Y=size+3}) end
        pin.size=size
    end
    if pin.z~=z then pin.slot:SetZOrder(z);pin.z=z end
    local left,top=x-size/2,y-size/2
    if not pin.x or math.abs(pin.x-left)+math.abs(pin.y-top)>.2 then
        pin.slot:SetPosition({X=left,Y=top})
        if pin.groundSlot then pin.groundSlot:SetPosition({X=left-1.5,Y=top-1.5}) end
        pin.x,pin.y=left,top
    end
    if pin.ground then
        local show=path~="conversation"
        if show~=pin.groundVisible then pin.ground:SetVisibility(show and 4 or 1);pin.groundVisible=show end
    end
    if not pin.visible then pin.icon:SetVisibility(4);pin.visible=true end
end

local function hide(pool,count)
    for i=count+1,pool.activeCount or 0 do
        local pin=pool[i]
        if pin.visible then
            pin.icon:SetVisibility(1)
            if pin.ground then pin.ground:SetVisibility(1);pin.groundVisible=false end
            pin.visible=false
        end
    end
    pool.activeCount=math.min(count,#pool)
end

function Markers:update(values,uv)
    local chart=self.chart
    if not chart.span then return end
    local x,y=uv.X,uv.Y
    if not self.pendingPins and self.drawnRows==self.rows and self.drawnLayout==chart.layoutKey and
       self.drawnX==x and self.drawnY==y then return end
    -- Entering a busy base can reveal hundreds of pins at once.
    self.newPinsLeft,self.pendingPins=8,false
    self.drawnRows,self.drawnLayout,self.drawnX,self.drawnY=self.rows,chart.layoutKey,x,y
    local half=chart.span/2
    local count,areaCount=0,0
    local nearest,priority,edgeX,edgeY,edgePath,angle
    for _,row in ipairs(self.rows) do
        if values[row.key] then
            local dx=(row.x-x)*chart.mapPixels
            local dy=(row.y-y)*chart.mapPixels
            local size=row.goal and 23 or 19
            if row.area and row.radius and chart.mapMeters>0 then
                local diameter=2*row.radius*chart.mapPixels/(100*chart.mapMeters)
                if diameter>0 and math.abs(dx)<half+diameter/2 and math.abs(dy)<half+diameter/2 then
                    areaCount=areaCount+1
                    place(self,self.areas,areaCount,row.area,half+dx,half+dy,diameter,-1)
                end
            end
            if math.abs(dx)<=half-size/2 and math.abs(dy)<=half-size/2 then
                count=count+1
                place(self,self.icons,count,row.path,half+dx,half+dy,size,row.goal and 3 or 1)
            elseif row.goal then
                local distance=dx*dx+dy*dy
                if not priority or row.goal>priority or (row.goal==priority and distance<nearest) then
                    nearest,edgePath,priority=distance,row.path,row.goal
                    angle=math.atan(dy,dx)
                    local k=(half-size/2-5)/math.max(math.abs(dx),math.abs(dy))
                    edgeX,edgeY=half+dx*k,half+dy*k
                end
            end
        end
    end
    if nearest then
        count=count+1
        place(self,self.icons,count,edgePath,edgeX,edgeY,23,3)
        if not self.bearing then
            self.bearing,self.bearingSlot=chart:art(chart.clip,"bearing")
            self.bearingSlot:SetSize({X=12,Y=12})
            self.bearingSlot:SetZOrder(4)
        end
        self.bearingSlot:SetPosition({X=edgeX+math.cos(angle)*10-6,Y=edgeY+math.sin(angle)*10-6})
        self.bearing:SetRenderTransformAngle(math.deg(angle)+90)
        self.bearing:SetVisibility(4)
    elseif self.bearing then self.bearing:SetVisibility(1) end
    hide(self.icons,count)
    hide(self.areas,areaCount)
end

return Markers
