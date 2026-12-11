local Chart = {}
Chart.__index = Chart
local function xy(x,y) return {X=x,Y=y} end
local function color(r,g,b,a) return {R=r,G=g,B=b,A=a or 1} end
local gold=color(.93,.78,.48)
local cream=color(.98,.92,.75)
local sage=color(.67,.77,.64)
local function position(slot,x,y) slot:SetPosition(xy(x,y)) end
local function bounds(slot,x,y,w,h)
    position(slot,x,y)
    slot:SetSize(xy(w,h))
end
local function cdo(pkg,name) return StaticFindObject("/Script/"..pkg..".Default__"..name) end
local classes={}
local function widget(kind,outer)
    if not classes[kind] then classes[kind]=StaticFindObject("/Script/UMG."..kind) end
    return StaticConstructObject(classes[kind],outer)
end
function Chart:child(panel,kind)
    local w=widget(kind,self.pc)
    local slot=panel:AddChildToCanvas(w)
    return w,slot
end
function Chart:art(panel,name)
    local im,slot=self:child(panel,"Image")
    im:SetBrushFromTexture(self.artwork[name],false)
    return im,slot
end
function Chart:text(panel,value,size,tint,face)
    local t,slot=self:child(panel,"TextBlock")
    t:SetFont({FontObject=face or self.font,TypefaceFontName=FName("Regular"),Size=size})
    t:SetColorAndOpacity({SpecifiedColor=tint,ColorUseRule=0})
    t:SetShadowColorAndOpacity(color(.045,.065,.05,.96))
    t:SetShadowOffset(xy(1,1))
    t:SetText(FText(value))
    return t,slot
end
function Chart.new(pc,manager,dir)
    local self=setmetatable({pc=pc,pins={},artwork={}},Chart)
    self.layout=cdo("UMG","WidgetLayoutLibrary")
    self.viewport=cdo("Engine","SubsystemBlueprintLibrary"):GetEngineSubsystem(StaticFindObject("/Script/UMG.GameViewportSubsystem"))
    self.host=cdo("UMG","WidgetBlueprintLibrary"):Create(pc,StaticFindObject("/Script/UMG.UserWidget"),pc)
    assert(self.host:IsValid() and self.host.WidgetTree:IsValid(),"could not create HUD widget tree")
    self.root=widget("CanvasPanel",self.host.WidgetTree)
    self.host.WidgetTree.RootWidget=self.root
    self.host:SetVisibility(4)
    self.root:SetVisibility(4)
    local fallback=LoadAsset("/Engine/EngineFonts/Roboto.Roboto")
    local function font(path)
        local f=LoadAsset(path)
        return f and f:IsValid() and f or fallback
    end
    self.font=font("/Game/UI/Fonts/Montserrat-Medium_Font.Montserrat-Medium_Font")
    self.titleFont=font("/Game/UI/Fonts/ComorantInfant/CormorantInfant-Bold_Font.CormorantInfant-Bold_Font")
    local render=cdo("Engine","KismetRenderingLibrary")
    -- Slate keeps these textures alive through travel GC, even before their first pin appears.
    self.resources=widget("CanvasPanel",self.host.WidgetTree)
    self.root:AddChildToCanvas(self.resources)
    self.resources:SetVisibility(1)
    for _,name in ipairs({"surveyor_frame","heading","companion","settings_board","chart_paper","quest","waypoint","bearing","pin_ground"}) do
        self.artwork[name]=render:ImportFileAsTexture2D(pc,dir.."/Art/"..name..".png")
        assert(self.artwork[name]:IsValid(),"missing artwork "..name)
        self:art(self.resources,name)
    end
    self.plate,self.plateSlot=self:child(self.root,"CanvasPanel")
    self.plate:SetVisibility(3)
    self.clip,self.clipSlot=self:child(self.plate,"CanvasPanel")
    self.clip:SetClipping(1)
    local ground=self.palette.layer(self)
    self.paper,self.paperSlot=self:art(ground,"chart_paper")
    self.terrain,self.terrainSlot=self:child(ground,"Image")
    self.terrain:SetBrushFromMaterial(manager:GetMapMaterial())
    local hasSize,mapSize=pcall(function() return manager:GetMapSize() end)
    self.mapMeters=hasSize and mapSize/100 or 0
    self.scaleBar,self.scaleBarSlot=self:child(self.clip,"Image")
    self.scaleBar:SetColorAndOpacity(cream)
    self.scaleText,self.scaleTextSlot=self:text(self.clip,"",10,cream)
    self.frame,self.frameSlot=self:art(self.plate,"surveyor_frame")
    self.pointer,self.pointerSlot=self:art(self.clip,"heading")
    self.pointerSlot:SetZOrder(5)
    self.focus,self.focusSlot=self:child(self.root,"Button")
    self.focus:SetRenderOpacity(.001)
    self.focus:SetVisibility(1)
    self.board,self.boardSlot=self:child(self.root,"CanvasPanel")
    local _,back=self:art(self.board,"settings_board");bounds(back,0,0,460,325)
    local _,title=self:text(self.board,"Minimap",28,cream,self.titleFont);bounds(title,26,11,290,50)
    self.pageNumber,self.pageNumberSlot=self:text(self.board,"",14,sage)
    bounds(self.pageNumberSlot,328,22,112,26)
    self.values={};self.labels={}
    local rule,rs=self:child(self.board,"Image")
    rule:SetColorAndOpacity(color(.50,.39,.20,.88));bounds(rs,27,54,405,1)
    local glow,gs=self:child(self.board,"Image")
    glow:SetColorAndOpacity(color(.28,.35,.23,.75));self.glowSlot=gs
    for i=1,self.pageSize do
        local y=61+(i-1)*43
        local t,s=self:text(self.board,"",15,cream);bounds(s,43,y,260,35);self.labels[i]=t
        local v,vs=self:text(self.board,"",16,gold);bounds(vs,304,y,126,35);self.values[i]=v
    end
    self.selection,self.selectionSlot=self:text(self.board,">",16,gold)
    self.instructions,self.instructionsSlot=self:text(self.board,"LB / RB or PgUp / PgDn   Change page",12,sage)
    bounds(self.instructionsSlot,27,247,413,25)
    local _,apply=self:text(self.board,"A / Enter   Save       B / Esc   Cancel",12,cream)
    bounds(apply,27,277,415,25)
    self.board:SetVisibility(1)
    local sl={Anchors={Minimum=xy(0,0),Maximum=xy(1,1)},Alignment=xy(0,0),
        Offsets={Left=0,Top=0,Right=0,Bottom=0},ZOrder=15,bAutoRemoveOnWorldRemoved=true}
    assert(self.viewport:AddWidget(self.host,sl),"viewport rejected map")
    return self
end
function Chart:resize(prefs)
    local screen=self.layout:GetViewportSize(self.pc)
    local dpi=self.layout:GetViewportScale(self.pc)
    if dpi<=0 or screen.X<=1 or screen.Y<=1 then return end
    local w,h=screen.X/dpi,screen.Y/dpi
    local s=math.floor(math.min(w,h)*.25*prefs.size/100+.5)
    local margin=math.min(w,h)*.035
    local x=margin+(w-2*margin-s)*prefs.x/100
    local y=margin+(h-2*margin-s)*prefs.y/100
    local key=table.concat({w,h,s,x,y,prefs.zoom},"/")
    if key==self.layoutKey then return end
    self.layoutKey=key
    self.terrainDirty=true
    bounds(self.plateSlot,x,y,s,s)
    bounds(self.frameSlot,0,0,s,s)
    local border=math.ceil(s*.047)
    self.span=s-border*2
    bounds(self.clipSlot,border,border,self.span,self.span)
    bounds(self.paperSlot,0,0,self.span,self.span)
    self.mapPixels=self.span*self.zoomLevels[prefs.zoom]
    self.terrainSlot:SetSize(xy(self.mapPixels,self.mapPixels))
    if self.mapMeters>0 then
        local target=self.mapMeters/self.zoomLevels[prefs.zoom]*.28
        local power=10^math.floor(math.log(target,10))
        local fraction=target/power
        local meters=(fraction>=5 and 5 or fraction>=2 and 2 or 1)*power
        local length=meters*self.mapPixels/self.mapMeters
        bounds(self.scaleBarSlot,9,self.span-9,length,2)
        bounds(self.scaleTextSlot,9,self.span-29,75,21)
        self.scaleText:SetText(FText(string.format("%g m",meters)))
    end
    local marker=math.max(18,math.min(31,s*.12))
    bounds(self.pointerSlot,(self.span-marker)/2,(self.span-marker)/2,marker,marker)
    bounds(self.focusSlot,0,0,w,h)
    local panelScale=math.min(1.4,(w-24)/460,(h-24)/325)
    self.board:SetRenderTransformPivot(xy(0,0))
    self.board:SetRenderScale(xy(panelScale,panelScale))
    local bx=x+s*.5>w*.5 and margin or w-margin-460*panelScale
    bounds(self.boardSlot,bx,(h-325*panelScale)*.5,460,325)
end
function Chart:camera(uv,angle)
    if not self.span then return end
    local x,y=self.span/2-uv.X*self.mapPixels,self.span/2-uv.Y*self.mapPixels
    if not self.lastX or math.abs(x-self.lastX)+math.abs(y-self.lastY)>.15 then
        position(self.terrainSlot,x,y)
        self.lastX,self.lastY=x,y
        self.terrainDirty=true
    end
    if not self.lastAngle or math.abs(angle-self.lastAngle)>.2 then
        self.pointer:SetRenderTransformAngle(angle)
        self.lastAngle=angle
    end
end
function Chart:pin(index,name,dx,dy)
    if not self.span then return end
    local p=self.pins[index]
    if not p then
        local icon,slot=self:art(self.clip,"companion")
        local text,textSlot=self:text(self.clip,"",10,cream)
        slot:SetZOrder(4)
        textSlot:SetZOrder(4)
        p={icon=icon,slot=slot,text=text,textSlot=textSlot}
        self.pins[index]=p
    end
    local half=self.span*.5
    local x,y=dx*self.mapPixels,dy*self.mapPixels
    local k=math.max(1,math.abs(x)/(half-11),math.abs(y)/(half-11))
    x,y=half+x/k,half+y/k
    if p.visible and p.x and math.abs(p.x-x)+math.abs(p.y-y)<.15 and p.name==name and p.edge==(k>1) then return end
    p.x,p.y,p.edge,p.visible=x,y,k>1,true
    bounds(p.slot,x-9,y-9,18,18)
    p.icon:SetVisibility(4)
    p.icon:SetRenderOpacity(k>1 and .76 or 1)
    if name~=p.name then p.text:SetText(FText(name));p.name=name end
    p.text:SetVisibility(k>1 and 1 or 4)
    bounds(p.textSlot,math.min(math.max(2,x+10),math.max(2,self.span-79)),math.min(self.span-18,y+4),78,18)
end
function Chart:finishPins(count)
    for i=count+1,#self.pins do
        local p=self.pins[i]
        if p.visible then p.icon:SetVisibility(1);p.text:SetVisibility(1);p.visible=false end
    end
end
function Chart:menu(open,prefs,selected)
    self.focus:SetVisibility(open and 0 or 1)
    self.board:SetVisibility(open and 3 or 1)
    if not open then return end
    local page=math.floor((selected-1)/self.pageSize)
    local selectedLine=(selected-1)%self.pageSize
    self.pageNumber:SetText(FText(string.format("Page %d / %d",page+1,math.ceil(#self.rows/self.pageSize))))
    bounds(self.glowSlot,19,59+selectedLine*43,422,36)
    bounds(self.selectionSlot,24,61+selectedLine*43,20,33)
    for i=1,self.pageSize do
        local row=self.rows[page*self.pageSize+i]
        self.values[i]:SetVisibility(row and 4 or 1)
        self.labels[i]:SetVisibility(row and 4 or 1)
        if row then
            local value=prefs[row.key]
            local display
            if row.kind=="boolean" then display=value and "On" or "Off"
            elseif row.key=="zoom" then display=string.format("%.1fx",self.zoomLevels[value]/self.zoomLevels[1])
            else display=value..(row.suffix or "") end
            self.values[i]:SetText(FText(display))
            self.labels[i]:SetText(FText(row.label))
            self.labels[i]:SetColorAndOpacity({SpecifiedColor=i==selectedLine+1 and gold or cream,ColorUseRule=0})
        end
    end
end
function Chart:remove()
    if self.host:IsValid() and self.viewport:IsValid() then self.viewport:RemoveWidget(self.host) end
end
return Chart
