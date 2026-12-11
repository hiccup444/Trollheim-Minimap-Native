local function field(struct, name, className)
    if not struct or not struct:IsValid() then return end
    local found
    struct:ForEachProperty(function(property)
        if property:GetFName():ToString()==name and property:GetClass():GetFName():ToString()==className then
            found=property
            return true
        end
    end)
    return found
end

return function(dir)
    local read=assert(package.loadlib(dir.."/Scripts/MarkerPayload.dll","ReadMarkerPayload"))
    local payloads=field(StaticFindObject("/Script/OLWorldMap.OL_MapMarker"),"Payloads","ArrayProperty")
    local boxed=StaticFindObject("/Script/CoreUObject.InstancedStruct")
    local inner=payloads and payloads:GetInner()
    if not inner or not boxed:IsValid() or inner:GetClass():GetFName():ToString()~="StructProperty"
        or inner:GetStruct():GetFullName()~=boxed:GetFullName() then
        return function() end
    end
    local area=StaticFindObject("/Script/VallhundGame.OL_MarkerFeature_Area_Payload")
    local quest=StaticFindObject("/Script/VallhundGame.OL_MarkerFeature_QuestTrackerVisibility_Payload")
    local tag=StaticFindObject("/Script/GameplayTags.GameplayTag")
    local radius=field(area,"Radius","FloatProperty")
    local radiusBytes=4
    if not radius then
        radius=field(area,"Radius","DoubleProperty")
        radiusBytes=8
    end
    local questType=field(quest,"QuestType","StructProperty")
    local tagName=field(tag,"TagName","NameProperty")
    local areaType,radiusOffset=0,0
    local questStruct,nameOffset=0,0
    if radius then areaType,radiusOffset=area:GetAddress(),radius:GetOffset_Internal() end
    if questType and tagName and questType:GetStruct():GetFullName()==tag:GetFullName() then
        questStruct=quest:GetAddress()
        nameOffset=questType:GetOffset_Internal()+tagName:GetOffset_Internal()
    end
    return function(marker)
        local markerRadius,questTag
        local payloads=marker.Payloads
        for i=1,#payloads do
            local payload=payloads[i]
            local value=read(payload:GetStructAddress(),areaType,radiusOffset,radiusBytes,questStruct,nameOffset)
            if type(value)=="number" then markerRadius=value
            elseif type(value)=="string" then questTag=value end
        end
        return markerRadius,questTag
    end
end
