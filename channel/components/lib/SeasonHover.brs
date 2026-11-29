' SeasonHover - the pure state machine behind the Details
' screen's season-hover episode loading (build 00026).
'
' The episode list follows the FOCUSED season, not only a
' clicked one. Three rules live here so the host suite can
' pin them without a screen:
'
' 1. Focus is a request: SeasonHoverFocus bumps a token,
'    records the focused season, and answers "cached"
'    (episodes already loaded for that season - apply
'    instantly, no new load) or "load" (fetch them via
'    the screen's existing episodes path).
' 2. Cache: SeasonHoverStore banks a season's episodes
'    under its index; re-hovering that season is served
'    from the cache and never starts another load
'    (state.loads counts the loads actually started).
' 3. Stale-response guard: a load completion may paint
'    ONLY if SeasonHoverShouldApply says its token is
'    still the latest AND its season is still the focused
'    one. A slow answer for a season the viewer has
'    already moved past is discarded, never painted over
'    the currently focused season's list.
'
' State is a plain AA, mutated in place:
'   {"token": int, "focused": int, "cache": AA, "loads": int}

function SeasonHoverNew() as object
    return { "token": 0, "focused": -1, "cache": {}, "loads": 0 }
end function

function SeasonHoverKey(seasonIdx as integer) as string
    return "s" + seasonIdx.ToStr()
end function

' Register a focus move to seasonIdx. Returns
' {"action": "cached"|"load", "token": int,
'  "episodes": array|invalid} - on "load" the caller
' fetches the episodes and completes through
' SeasonHoverStore + SeasonHoverShouldApply.
function SeasonHoverFocus(state as object, seasonIdx as integer) as object
    state.token = state.token + 1
    state.focused = seasonIdx
    key = SeasonHoverKey(seasonIdx)
    cache = state.cache
    if cache.DoesExist(key) then
        return { "action": "cached", "token": state.token, "episodes": cache[key] }
    end if
    state.loads = state.loads + 1
    return { "action": "load", "token": state.token, "episodes": invalid }
end function

' Bank one season's episodes (called by every load path,
' hover and selection alike, so either warms the other).
sub SeasonHoverStore(state as object, seasonIdx as integer, episodes as object)
    cache = state.cache
    cache[SeasonHoverKey(seasonIdx)] = episodes
    state.cache = cache
end sub

' The stale-response guard: true only for the completion
' of the LATEST request, for the CURRENTLY focused season.
function SeasonHoverShouldApply(state as object, token as integer, seasonIdx as integer) as boolean
    return token = state.token and seasonIdx = state.focused
end function
