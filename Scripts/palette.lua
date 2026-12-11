local Palette = {}
local materialPath = "/Game/TrollheimMinimap/M_MinimapNight.M_MinimapNight"

local function valid(object)
    return object and object:IsValid()
end

-- Keep only the chart paper and terrain in the effect. Symbols need the same
-- contrast at every hour, and the full map owns the shared terrain material.
function Palette.layer(chart)
    local retainer, slot = chart:child(chart.clip, "RetainerBox")
    slot:SetAnchors({Minimum={X=0,Y=0}, Maximum={X=1,Y=1}})
    slot:SetOffsets({Left=0,Top=0,Right=0,Bottom=0})
    slot:SetZOrder(-10)
    retainer:SetTextureParameter(FName("Texture"))
    retainer.RenderOnPhase = false
    retainer.RenderOnInvalidation = false
    retainer:SetRetainRendering(false)
    local canvas = StaticConstructObject(StaticFindObject("/Script/UMG.CanvasPanel"), chart.host.WidgetTree)
    retainer:SetContent(canvas)
    chart.terrainRetainer = retainer
    return canvas
end

local function hourOfDay(chart, world, now)
    if not valid(chart.clock) then
        if now < (chart.nextClockSearch or 0) then return end
        chart.nextClockSearch = now + 5
        for _, clock in ipairs(FindAllOf("OL_TimeOfDaySubsystemActor") or {}) do
            local ownerWorld = clock:GetWorld()
            if valid(ownerWorld) and ownerWorld:GetAddress() == world:GetAddress() then
                chart.clock = clock
                break
            end
        end
    end
    if valid(chart.clock) and chart.clock.HasTimeStarted then
        return (chart.clock:GetNormalizedDayTime() % 1) * 24
    end
end

local function strength(hour)
    if not hour then return 0 end
    -- Use the replicated world clock, including sleep and multiplayer time skips.
    local t = math.max(0, math.min(1, (math.abs(hour - 12) - 5) / 2))
    return t * t * (3 - 2 * t)
end

function Palette.update(chart, world, enabled, now)
    local retainer = chart.terrainRetainer
    if not valid(retainer) or chart.paletteUnavailable then return end
    local hour = enabled and hourOfDay(chart, world, now)
    local step = math.floor(strength(hour) * 64 + .5)
    if step == chart.nightStep then return end
    if step > 0 then
        if not valid(chart.nightMaterial) then
            local sys = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
            local ref = sys:Conv_SoftObjPathToSoftObjRef(sys:MakeSoftObjectPath(materialPath))
            local asset = sys:LoadAsset_Blocking(ref)
            if valid(asset) then
                retainer:SetEffectMaterial(asset)
                chart.nightMaterial = retainer:GetEffectMaterial()
            end
            if not valid(chart.nightMaterial) then
                chart.paletteUnavailable = true
                print("[TrollheimMinimap] Native map colors are active. Check the minimap containers in Content/Paks.\n")
                return
            end
        end
        if not chart.nightStep or chart.nightStep == 0 then retainer:SetRetainRendering(true) end
        chart.nightMaterial:SetScalarParameterValue(FName("Night"), step / 64)
        chart.terrainDirty = true
    elseif chart.nightStep and chart.nightStep > 0 then
        retainer:SetRetainRendering(false)
    end
    chart.nightStep = step
end

-- Fog can change while the camera is still. Refresh it once a second.
function Palette.draw(chart, now)
    if chart.nightStep and chart.nightStep > 0 and
       (chart.terrainDirty or now >= (chart.nextFogRedraw or 0)) then
        chart.terrainRetainer:RequestRender()
        chart.nextFogRedraw = now + 1
        chart.terrainDirty = false
    end
end

return Palette
