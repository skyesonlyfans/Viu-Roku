' Lists - user-organised local lists (production build 00017).
' Generalises build 00016's single Watch Later list into named
' lists the user creates, renames and deletes in the My Lists
' area. There is still NO native list endpoint on the service
' (favorites are a different feature - see the old store in
' build 00016 / API_SPEC.md), so lists are device-local, in the
' same registry section as the session ("viu"), under the single
' key "lists": FormatJson of an array of
'   { "name": <string>, "items": [ VideoToAA-shaped entries ] }
' newest title first inside each list, capped at 50 per list.
'
' MIGRATION: the first load that finds no "lists" key converts
' any build-00016 "watchlater" entries into a list named
' "Watch Later", so nothing Skye saved is lost. The old key is
' left untouched; the migration runs once because "lists"
' exists from then on.
'
' The data functions are PURE (they operate on the lists array
' and raw stored strings, never on the registry), so the host
' test suite can exercise them - the registry itself returns
' invalid under the host brs interpreter (the Session.brs
' limitation). Only ListsLoad/ListsSave touch the registry.

function ListsDefaultName() as string
    return "Watch Later"
end function

function ListsPerListCap() as integer
    return 50
end function

' One stored title entry, in the exact VideoToAA shape the
' poster walls and Details navigation already consume.
' Returns invalid for an item with no usable id.
'
' EPISODE entries (polish build 00018): an item whose "kind"
' is "episode" is ONE episode of a series - videoId carries
' the SERIES id, and season/episode say which episode. Its
' identity (ListsEntryKey) is series+season+episode, so an
' episode never dedupes against its own series' title entry.
function ListsEntry(item as object) as dynamic
    if type(item) <> "roAssociativeArray" then return invalid
    vid = GetIntCI(item, "videoId")
    if vid = 0 then return invalid
    if GetStrCI(item, "kind") = "episode" then
        ep = GetIntCI(item, "episode")
        if ep = 0 then return invalid
        return {
            "kind": "episode",
            "title": GetStrCI(item, "title"),
            "seriesTitle": GetStrCI(item, "seriesTitle"),
            "episodeTitle": GetStrCI(item, "episodeTitle"),
            "cover": GetStrCI(item, "cover"),
            "background": GetStrCI(item, "background"),
            "year": GetStrCI(item, "year"),
            "videoId": vid,
            "season": GetIntCI(item, "season"),
            "episode": ep,
            "isSeries": true,
            "isLive": false,
            "liveUrl": ""
        }
    end if
    return {
        "title": GetStrCI(item, "title"),
        "cover": GetStrCI(item, "cover"),
        "background": GetStrCI(item, "background"),
        "year": GetStrCI(item, "year"),
        "videoId": vid,
        "isSeries": GetBoolCI(item, "isSeries"),
        "isLive": GetBoolCI(item, "isLive"),
        "liveUrl": GetStrCI(item, "liveUrl")
    }
end function

' Build the stored entry for one episode of a series.
' seriesEntry is the series' title entry (or any AA carrying
' the series' videoId/title/cover/background); the display
' title is composed here so every surface shows it the same.
function ListsEpisodeEntry(seriesEntry as object, season as integer, episode as integer, episodeTitle as string) as dynamic
    if type(seriesEntry) <> "roAssociativeArray" then return invalid
    st = GetStrCI(seriesEntry, "title")
    label = st + "  S" + season.ToStr() + " E" + episode.ToStr()
    if episodeTitle <> "" then label = label + ": " + episodeTitle
    return ListsEntry({
        "kind": "episode",
        "videoId": GetIntCI(seriesEntry, "videoId"),
        "title": label,
        "seriesTitle": st,
        "episodeTitle": episodeTitle,
        "cover": GetStrCI(seriesEntry, "cover"),
        "background": GetStrCI(seriesEntry, "background"),
        "year": GetStrCI(seriesEntry, "year"),
        "season": season,
        "episode": episode
    })
end function

' The identity of a stored entry, for dedupe/membership/
' removal: titles key on their id alone; episodes key on
' series id + season + episode.
function ListsEntryKey(item as object) as string
    if type(item) = "roAssociativeArray" and GetStrCI(item, "kind") = "episode" then
        return "e:" + GetIntCI(item, "videoId").ToStr() + ":" + GetIntCI(item, "season").ToStr() + ":" + GetIntCI(item, "episode").ToStr()
    end if
    return "t:" + GetIntCI(item, "videoId").ToStr()
end function

' Filter a raw parsed items array down to valid entries.
function ListsCleanItems(raw as dynamic) as object
    out = []
    if type(raw) = "roArray" then
        for each e in raw
            if out.Count() >= 50 then exit for
            entry = ListsEntry(e)
            if entry <> invalid then out.Push(entry)
        end for
    end if
    return out
end function

' Parse a stored "lists" JSON string into a cleaned lists
' array. Returns invalid when the string is empty, unparseable
' or not an array - the caller then migrates instead. Lists
' with blank names are dropped; duplicate names (case-
' insensitive) keep the first occurrence.
function ListsFromJson(raw as dynamic) as dynamic
    if not IsStrVal(raw) or raw = "" then return invalid
    parsed = ParseJsonBody(raw)
    if type(parsed) <> "roArray" then return invalid
    out = []
    for each l in parsed
        ' Store-level bounds (Eden D-3): at most 20 lists,
        ' names at most 60 chars - a corrupted store can never
        ' render unbounded cells in the My Lists view.
        if out.Count() >= 20 then exit for
        if type(l) = "roAssociativeArray" then
            name = StrTrim(GetStrCI(l, "name"))
            if name <> "" and Len(name) <= 60 and ListsFindIndex(out, name) < 0 then
                out.Push({ "name": name, "items": ListsCleanItems(GetArr(l, "items")) })
            end if
        end if
    end for
    return out
end function

function ListsToJson(lists as object) as string
    return FormatJson(lists)
end function

' Build the lists array from a build-00016 "watchlater" stored
' string (an array of VideoToAA entries). Always yields exactly
' one list named "Watch Later" (possibly empty).
function ListsMigrate(watchlaterRaw as dynamic) as object
    items = []
    if IsStrVal(watchlaterRaw) and watchlaterRaw <> "" then
        items = ListsCleanItems(ParseJsonBody(watchlaterRaw))
    end if
    return [{ "name": ListsDefaultName(), "items": items }]
end function

' The load decision, pure: given the raw stored strings for
' the "lists" and "watchlater" keys, decide the lists array
' and whether it must be written back (migration happened).
function ListsResolve(listsRaw as dynamic, watchlaterRaw as dynamic) as object
    parsed = ListsFromJson(listsRaw)
    if parsed <> invalid then return { "lists": parsed, "dirty": false }
    return { "lists": ListsMigrate(watchlaterRaw), "dirty": true }
end function

' Case-insensitive, trim-tolerant name lookup. -1 when absent.
function ListsFindIndex(lists as object, name as string) as integer
    want = LCase(StrTrim(name))
    for i = 0 to lists.Count() - 1
        if LCase(lists[i].name) = want then return i
    end for
    return -1
end function

function ListsItems(lists as object, name as string) as object
    idx = ListsFindIndex(lists, name)
    if idx < 0 then return []
    return lists[idx].items
end function

' Names of every list containing this title id (title
' entries only - an episode of the series does not count).
function ListsContains(lists as object, vid as integer) as object
    return ListsContainsKey(lists, "t:" + vid.ToStr())
end function

' Names of every list containing this exact entry (title or
' episode), by ListsEntryKey.
function ListsContainsEntry(lists as object, entry as object) as object
    if type(entry) <> "roAssociativeArray" then return []
    return ListsContainsKey(lists, ListsEntryKey(entry))
end function

function ListsContainsKey(lists as object, key as string) as object
    names = []
    if key = "t:0" then return names
    for each l in lists
        for each e in l.items
            if ListsEntryKey(e) = key then
                names.Push(l.name)
                exit for
            end if
        end for
    end for
    return names
end function

' Create a list. Result AA: {ok, msg}. Names are trimmed,
' must be non-empty and unique (case-insensitive).
function ListsCreate(lists as object, name as string) as object
    n = StrTrim(name)
    if n = "" then return { "ok": false, "msg": "A list name cannot be empty." }
    if Len(n) > 60 then return { "ok": false, "msg": "List names are limited to 60 characters." }
    if lists.Count() >= 20 then return { "ok": false, "msg": "You can have at most 20 lists." }
    if ListsFindIndex(lists, n) >= 0 then return { "ok": false, "msg": "A list named '" + n + "' already exists." }
    lists.Push({ "name": n, "items": [] })
    return { "ok": true, "msg": "List created: " + n }
end function

function ListsRename(lists as object, oldName as string, newName as string) as object
    idx = ListsFindIndex(lists, oldName)
    if idx < 0 then return { "ok": false, "msg": "That list no longer exists." }
    n = StrTrim(newName)
    if n = "" then return { "ok": false, "msg": "A list name cannot be empty." }
    if Len(n) > 60 then return { "ok": false, "msg": "List names are limited to 60 characters." }
    taken = ListsFindIndex(lists, n)
    if taken >= 0 and taken <> idx then return { "ok": false, "msg": "A list named '" + n + "' already exists." }
    lists[idx].name = n
    return { "ok": true, "msg": "Renamed to: " + n }
end function

function ListsDelete(lists as object, name as string) as boolean
    idx = ListsFindIndex(lists, name)
    if idx < 0 then return false
    lists.Delete(idx)
    return true
end function

' Add a title to a list. Result AA: {ok, added, msg}. Adding
' a title already in the list is a no-op success (added=false)
' so callers can report state honestly. Newest first; beyond
' the per-list cap the oldest entries are evicted.
function ListsAddItem(lists as object, listName as string, item as object) as object
    idx = ListsFindIndex(lists, listName)
    if idx < 0 then return { "ok": false, "added": false, "msg": "That list no longer exists." }
    entry = ListsEntry(item)
    if entry = invalid then return { "ok": false, "added": false, "msg": "This title cannot be saved to a list." }
    items = lists[idx].items
    key = ListsEntryKey(entry)
    for each e in items
        if ListsEntryKey(e) = key then return { "ok": true, "added": false, "msg": "Already in " + lists[idx].name + "." }
    end for
    items.Unshift(entry)
    while items.Count() > ListsPerListCap()
        items.Pop()
    end while
    lists[idx].items = items
    return { "ok": true, "added": true, "msg": "Added to " + lists[idx].name + ": " + entry.title }
end function

function ListsRemoveItem(lists as object, listName as string, vid as integer) as boolean
    if vid = 0 then return false
    return ListsRemoveKey(lists, listName, "t:" + vid.ToStr())
end function

' Remove one exact entry (title or episode) from a list.
function ListsRemoveEntry(lists as object, listName as string, entry as object) as boolean
    if type(entry) <> "roAssociativeArray" then return false
    return ListsRemoveKey(lists, listName, ListsEntryKey(entry))
end function

function ListsRemoveKey(lists as object, listName as string, key as string) as boolean
    idx = ListsFindIndex(lists, listName)
    if idx < 0 then return false
    kept = []
    found = false
    for each e in lists[idx].items
        if ListsEntryKey(e) = key then
            found = true
        else
            kept.Push(e)
        end if
    end for
    if found then lists[idx].items = kept
    return found
end function

' --- registry wrappers (the only registry-touching code) ----

function ListsLoad() as object
    sec = CreateObject("roRegistrySection", SessionSection())
    if sec = invalid then return ListsMigrate("")
    resolved = ListsResolve(sec.Read("lists"), sec.Read("watchlater"))
    if resolved.dirty then ListsSave(resolved.lists)
    return resolved.lists
end function

function ListsSave(lists as object) as void
    sec = CreateObject("roRegistrySection", SessionSection())
    if sec = invalid then return
    sec.Write("lists", ListsToJson(lists))
    sec.Flush()
end function
