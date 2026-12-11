local h=require("UEHelpers")
local source=debug.getinfo(1,"S").source:gsub("^@",""):gsub("\\","/")
local dir=assert(source:match("^(.*)/[Ss]cripts/[^/]+$"),"minimap folder missing")
local prefs=dofile(dir.."/Scripts/preferences.lua")
local Chart=dofile(dir.."/Scripts/chart.lua")
local Party=dofile(dir.."/Scripts/party.lua")
local Markers=dofile(dir.."/Scripts/markers.lua")
local Palette=dofile(dir.."/Scripts/palette.lua")
local payloadOK,readPayload=pcall(function() return dofile(dir.."/Scripts/marker_payload.lua")(dir) end)
if not payloadOK then
    print("[TrollheimMinimap] Marker payloads unavailable: "..tostring(readPayload).."\n")
    readPayload=function() return nil,nil end
end
Chart.palette=Palette
Chart.pageSize=prefs.pageSize
Chart.rows=prefs.rows
Chart.zoomLevels=prefs.zoom
local config=dir.."/settings.ini"
local values=prefs.load(config)
local available,api=pcall(require,"TrollheimAPI")
local shared
if available then
    local ok,result=pcall(prefs.connect,api)
    if ok then shared=result else print("[TrollheimMinimap] Settings integration: "..tostring(result).."\n") end
end
local inputs={}
for _,key in ipairs({"Focused","Toggle","MapChord","PrevPage","NextPage","Up","Down","Left","Right","Apply","Cancel"}) do
    inputs[key]=assert(package.loadlib(dir.."/Scripts/MapInput.dll",key))
end
local function pressed(key) return inputs[key](true)==true end
local function valid(o) return o and o:IsValid() end
local function copy(t) local r={};for k,v in pairs(t) do r[k]=v end;return r end
local function default(name) return StaticFindObject("/Script/UMG.Default__"..name) end
local layerClasses={
    {"WorldMapWidget","map"},{"CharacterCustomizationScreenWidget_AS","cover"},
    {"RespawnWidget","respawn"},{"GameSettingScreen_AS","cover"},{"BackpackScreenWidget","cover"},{"EscapeMenu_AS","cover"}
}
local layers={}
for _,spec in ipairs(layerClasses) do
    local function remember(w) layers[#layers+1]={widget=w,kind=spec[2]} end
    for _,w in ipairs(FindAllOf(spec[1]) or {}) do remember(w) end
    pcall(NotifyOnNewObject,"/Script/Angelscript."..spec[1],remember)
end
local chart,manager,party,world,pc,mapScreen,covered,respawnScreen
local opened,fromMap,original,closing,oldCursor
local selected=1
local holdSince,lastToggle,lastKey,nextRepeat
local nextWorld,nextView,nextDraw=0,0,0
local loadingClass=StaticFindObject("/Script/VallhundGame.OL_LoadingPawn")
local alive=true
local gameplay=StaticFindObject("/Script/Engine.Default__GameplayStatics")
local lastFault
local function close(focusTarget)
    if not opened then return end
    if valid(pc) and valid(focusTarget) then
        focusTarget:SetUserFocus(pc)
    elseif valid(pc) then
        local ui=default("WidgetBlueprintLibrary")
        if valid(fromMap) and fromMap:IsActivated() then
            ui:SetInputMode_GameAndUIEx(pc,fromMap,0,false,true)
            fromMap:SetUserFocus(pc)
        else ui:SetInputMode_GameOnly(pc,true) end
        pc.bShowMouseCursor=oldCursor
    end
    opened,closing,fromMap,original=false,false,nil,nil
    if chart and valid(chart.root) then chart:menu(false) end
end
local function release()
    if opened and original then values=original end
    close()
    if chart then chart:remove() end
    chart,manager,party,pc,world,mapScreen=nil,nil,nil,nil,nil,nil
    covered,respawnScreen=false,nil
    holdSince,lastToggle,lastKey=nil,nil,nil
end
local function pollLayers()
    mapScreen,covered,respawnScreen=nil,false,nil
    for i=#layers,1,-1 do
        local entry=layers[i]
        if not valid(entry.widget) then table.remove(layers,i)
        elseif entry.widget:IsActivated() then
            local ownerWorld=entry.widget:GetWorld()
            if valid(ownerWorld) and ownerWorld:GetAddress()==world:GetAddress() then
                if entry.kind=="map" then mapScreen=entry.widget
                elseif entry.kind=="respawn" then respawnScreen=entry.widget
                else covered=true end
            end
        end
    end
end
local function open()
    if not chart or respawnScreen or covered and not mapScreen then return end
    prefs.sync(shared,values)
    original=copy(values)
    selected,lastKey,nextRepeat=1,"release",0
    oldCursor=pc.bShowMouseCursor
    fromMap=mapScreen
    chart:menu(true,values,selected)
    chart.root:SetVisibility(4)
    default("WidgetBlueprintLibrary"):SetInputMode_UIOnlyEx(pc,chart.focus,0,true)
    pc.bShowMouseCursor=false
    opened,closing=true,false
end
local function navigate(now)
    if not pressed("Focused") then lastKey="release";return end
    local key
    for _,k in ipairs({"Cancel","Apply","PrevPage","NextPage","Up","Down","Left","Right"}) do
        if pressed(k) then key=k;break end
    end
    if pressed("MapChord") then key="release" end
    if closing then
        if not key and not pressed("Toggle") then close() end
        return
    end
    if not key then lastKey=nil;return end
    if key=="release" or lastKey=="release" then return end
    if key==lastKey and now<nextRepeat then return end
    nextRepeat=now+(key==lastKey and .16 or .42)
    lastKey=key
    if key=="Apply" then
        local ok,err=prefs.apply(shared,config,values,original)
        if not ok then
            chart.instructions:SetText(FText("Could not save settings. Check file permissions."))
            print("[TrollheimMinimap] "..tostring(err).."\n");return
        end
        original=nil;closing=true;return
    elseif key=="Cancel" then
        values=original;chart.markers.drawnRows=nil;closing=true
    elseif key=="PrevPage" or key=="NextPage" then
        selected=prefs.pageStep(selected,key=="NextPage" and 1 or -1)
    elseif key=="Up" or key=="Down" then
        selected=(selected-1+(key=="Up" and -1 or 1))%#prefs.rows+1
    else
        local row=prefs.rows[selected]
        chart.markers.drawnRows=nil
        values[row.key]=prefs.adjust(row,values[row.key],key=="Right" and 1 or -1)
    end
    chart:resize(values)
    chart:menu(true,values,selected)
end
local function tick()
    local now=os.clock()
    if now>=nextWorld or (chart and not valid(chart.root)) then
        nextWorld=now+1
        local viewport=h.GetGameViewportClient()
        local current=valid(viewport) and viewport:GetWorld()
        local controller=valid(current) and gameplay:GetPlayerController(current,0)
        local gs=valid(current) and current.GameState
        local candidate=valid(gs) and gs.MapManager
        local state=valid(controller) and controller.PlayerState
        if valid(state) then
            local user=state.MapUserComponent
            if valid(user) then
                local top=user:GetTopMap()
                if valid(top) then candidate=top end
            end
        end
        if chart and (not valid(controller) or not valid(candidate) or not valid(current) or not valid(world) or current:GetAddress()~=world:GetAddress() or not valid(pc) or controller:GetAddress()~=pc:GetAddress() or not valid(manager) or candidate:GetAddress()~=manager:GetAddress() or not valid(chart.root) or not chart.viewport:IsWidgetAdded(chart.host)) then release() end
        if not chart and valid(current) then
            if valid(candidate) and valid(controller) and candidate:IsGenerated() and valid(candidate:GetMapMaterial()) then
                chart=Chart.new(controller,candidate,dir)
                world,pc,manager,party=current,controller,candidate,Party.new()
                chart.markers=Markers.new(chart,prefs.keyForTag,readPayload)
                nextView=0
            end
        end
    end
    if not chart then return end
    if now>=nextView then
        nextView=now+.4
        if not opened then prefs.sync(shared,values) end
        pollLayers()
        if respawnScreen and opened then
            if original then values=original end
            close(respawnScreen)
        end
    end
    local pawn=pc:K2_GetPawn()
    local playing=valid(pawn) and (not valid(loadingClass) or not pawn:IsA(loadingClass))
    local pawnAddress=playing and pawn:GetAddress() or nil
    if chart.pawnAddress~=pawnAddress then
        chart.pawnAddress=pawnAddress
        chart.worldX=nil
        chart.markers.scan,chart.markers.nextRead=nil,0
        chart.markers.rows,chart.markers.players={},{}
        party.nextRoster,nextDraw=0,0
        if opened then
            if original then values=original end
            close()
        end
    end
    local visible=playing and not respawnScreen and (opened or not covered and not mapScreen)
    if visible~=chart.visible then
        chart.root:SetVisibility(visible and 4 or 1)
        chart.visible=visible
        chart.markers.scan,chart.markers.nextRead=nil,0
    end
    local toggle=pressed("Toggle")
    local chord=(opened or mapScreen) and pressed("MapChord")
    if chord then holdSince=holdSince or now else holdSince=nil end
    local activate=toggle or holdSince and now-holdSince>=.6
    if activate and not lastToggle and playing then
        if opened then
            if not closing then
                local ok=prefs.apply(shared,config,values,original)
                if ok then original=nil;closing=true end
            end
        else open() end
    end
    lastToggle=activate
    if opened then navigate(now) end
    if not visible then chart.nextLayout=nil;return end
    if now>=(chart.nextLayout or 0) then
        chart.nextLayout=now+.4
        chart:resize(values)
        if chart.showHeading~=values.ownHeading then
            chart.pointer:SetVisibility(values.ownHeading and 4 or 1)
            chart.showHeading=values.ownHeading
        end
        Palette.update(chart,world,values.dynamicColors,now)
    end
    chart.markers:poll(manager,world,pc,values,now)
    if now<nextDraw then return end
    nextDraw=now+(pressed("Focused") and .09 or .24)
    local loc=pawn:K2_GetActorLocation()
    local x,y,z=loc.X,loc.Y,loc.Z
    local moved=x~=chart.worldX or y~=chart.worldY or z~=chart.worldZ
    if moved then
        local at=manager:GetUVPositionFromWorldLocation(loc)
        chart.uv={X=at.X,Y=at.Y}
        chart.worldX,chart.worldY,chart.worldZ=x,y,z
    end
    local uv=chart.uv
    if values.ownHeading then
        local forward=pawn:GetActorForwardVector()
        local fx,fy=forward.X,forward.Y
        if moved or fx~=chart.forwardX or fy~=chart.forwardY then
            local ahead=manager:GetUVPositionFromWorldLocation({X=x+fx*1000,Y=y+fy*1000,Z=z})
            chart.heading=math.deg(math.atan(ahead.Y-uv.Y,ahead.X-uv.X))+90
            chart.forwardX,chart.forwardY=fx,fy
        end
    else
        chart.forwardX=nil
    end
    chart:camera(uv,chart.heading or 0)
    Palette.draw(chart,now)
    chart.markers:update(values,uv)
    if values.players then party:update(chart,world.GameState,manager,pawn,uv,now)
    else chart:finishPins(0) end
end
LoopInGameThreadWithDelay(45,function()
    if not alive then return true end
    if not chart and os.clock()<nextWorld then return end
    local ok,message=pcall(tick)
    if not ok then
        local fault=tostring(message)
        if fault~=lastFault then print("[TrollheimMinimap] "..fault.."\n");lastFault=fault end
        pcall(release);nextWorld=os.clock()+5
    end
end)
ModRef.OnUnload=function() alive=false;pcall(release) end

